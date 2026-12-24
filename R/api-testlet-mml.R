# ==============================================================================
# Hierarchical 1-Stage and 2-Stage Random-Testlet MML Calibration (RSM, PCM, GPCM)
# Recursive Gauss-Hermite integration. Related dimension reduction: Cai, Yang & Hansen (2011).
# ==============================================================================

.testlet_gauss_hermite <- function(n = 31L) {
  n <- as.integer(n)
  if (length(n) != 1L || is.na(n) || n < 3L || n > 243L) {
    stop("Quadrature order must be an integer between 3 and 243.", call. = FALSE)
  }
  off <- sqrt(seq_len(n - 1L))
  J <- matrix(0, n, n)
  J[cbind(seq_len(n - 1L), seq_len(n - 1L) + 1L)] <- off
  J[cbind(seq_len(n - 1L) + 1L, seq_len(n - 1L))] <- off
  roots <- eigen(J, symmetric = TRUE, only.values = TRUE)$values
  x <- (rev(roots) - roots) / 2
  # Tiny first eigenvector components can round to zero. At each root of
  # the orthonormal Hermite polynomial h_n the weight is 1/(n h_{n-1}^2).
  previous <- 1
  current <- x
  for (k in seq_len(n - 2L)) {
    next_h <- (x * current - off[k] * previous) / off[k + 1L]
    previous <- current
    current <- next_h
  }
  w <- 1 / (n * current^2)
  list(nodes = x, weights = w / sum(w))
}

# Share rules within a fit or batch, never data or parameter evaluations.
.testlet_rules <- function() {
  cache <- new.env(parent = emptyenv())
  function(n) {
    if (length(n) != 1L || is.na(n)) return(.testlet_gauss_hermite(n))
    key <- as.character(as.integer(n))
    q <- cache[[key]]
    if (is.null(q)) {
      q <- .testlet_gauss_hermite(n)
      cache[[key]] <- q
    }
    q
  }
}

.testlet_step_basis <- function(K) {
  if (K <= 1L) return(matrix(0, nrow = max(1L, K), ncol = 0L))
  qr.Q(qr(stats::contr.sum(K)))
}

# Validate before integer conversion, including in each batch column.
.testlet_valid_scores <- function(y) {
  all(is.finite(y) & abs(y) <= .Machine$integer.max & abs(y - round(y)) <= 1e-8)
}

.testlet_prepare_data <- function(data,
                                  person = "Person",
                                  testlet = NULL,
                                  facets = NULL,
                                  score = "Score",
                                  model = c("RSM", "PCM", "GPCM"),
                                  step_facet = NULL,
                                  slope_facet = NULL,
                                  slope_type = c("full_predictor", "ability_only"),
                                  rating_min = NULL,
                                  rating_max = NULL,
                                  anchors = NULL,
                                  group_anchors = NULL,
                                  facet_interactions = NULL,
                                  interaction_policy = c("strict", "observed_cells"),
                                  weight = NULL,
                                  missing = c("omit", "error"),
                                  on_unmatched_anchor = c("error", "warn"),
                                  repeated_ratings = c("review", "independent"),
                                  design_only = FALSE) {
  if (!is.character(model) || !length(model) || is.na(model[1L])) {
    stop("`model` must be one of 'RSM', 'PCM', or 'GPCM' (alias 'GMFRM').", call. = FALSE)
  }
  model_up <- toupper(trimws(model[1L]))
  if (identical(model_up, "GMFRM")) model_up <- "GPCM"
  if (!model_up %in% c("RSM", "PCM", "GPCM")) {
    stop("`model` must be one of 'RSM', 'PCM', or 'GPCM' (alias 'GMFRM').", call. = FALSE)
  }
  model <- model_up
  slope_type <- match.arg(slope_type)
  interaction_policy <- match.arg(interaction_policy)
  missing <- .mfrm_match_missing(missing, c("omit", "error"))
  on_unmatched_anchor <- match.arg(on_unmatched_anchor)
  repeated_ratings <- match.arg(repeated_ratings)
  if (!is.data.frame(data) || nrow(data) == 0L || anyDuplicated(names(data))) {
    stop("`data` must be a non-empty data.frame with unique column names.", call. = FALSE)
  }
  for (nm in list(person = person, score = score)) {
    if (!is.character(nm) || length(nm) != 1L || is.na(nm) || !nzchar(nm)) {
      stop("`person` and `score` must each name a single column in `data`.", call. = FALSE)
    }
  }
  if (!is.character(testlet) || length(testlet) < 1L || length(testlet) > 2L ||
      anyNA(testlet) || any(!nzchar(testlet)) || anyDuplicated(testlet)) {
    stop("`testlet` must name 1 column (1-stage block) or 2 columns (2-stage nested hierarchy, e.g. c('Task', 'Rater')).",
         call. = FALSE)
  }
  if (any(testlet %in% c(person, score))) {
    stop("`testlet` columns must be distinct from `person` and `score`.", call. = FALSE)
  }
  if (is.null(facets)) facets <- character(0)
  if (!is.character(facets) || anyNA(facets) || any(!nzchar(facets)) ||
      anyDuplicated(facets) || any(facets %in% c(person, score))) {
    stop("`facets` must be a character vector of distinct non-person, non-score column names.",
         call. = FALSE)
  }
  if (!is.null(weight) && (!is.character(weight) || length(weight) != 1L || is.na(weight) || !nzchar(weight))) {
    stop("`weight` must be NULL or a single numeric column name.", call. = FALSE)
  }

  if (identical(person, score))
    stop("`person` and `score` must name distinct columns.", call. = FALSE)
  if (!is.null(weight) && weight %in% c(person, testlet, facets, score))
    stop("`weight` must be distinct from identifiers and score.", call. = FALSE)
  req_cols <- unique(c(person, testlet, facets, score, weight))
  miss_cols <- setdiff(req_cols, names(data))
  if (length(miss_cols) > 0L) {
    stop("Missing required column(s) in `data`: ", paste(miss_cols, collapse = ", "), ".", call. = FALSE)
  }

  id_cols <- unique(c(person, testlet, facets))
  full_df <- as.data.frame(data, stringsAsFactors = FALSE)
  df <- full_df[, req_cols, drop = FALSE]
  bad_id <- rep(FALSE, nrow(df))
  for (ic in id_cols) {
    v <- trimws(.mfrm_id_labels(df[[ic]], ic))
    v[is.na(df[[ic]])] <- NA_character_
    bad_id <- bad_id | is.na(v) | !nzchar(v)
    df[[ic]] <- v
    full_df[[ic]] <- v
  }
  if (!is.null(dim(df[[score]]))) stop("`score` must be a vector.", call. = FALSE)
  raw_y <- .mfrm_score_values(df[[score]])
  if (any(!is.na(df[[score]]) & is.na(raw_y))) {
    stop("`score` must contain numeric integer category values.", call. = FALSE)
  }
  if (!is.null(weight) && (!is.numeric(df[[weight]]) || is.object(df[[weight]]) || !is.null(dim(df[[weight]]))))
    stop("`weight` must name a numeric vector.", call. = FALSE)
  w_vec <- if (is.null(weight)) rep(1.0, nrow(df)) else as.double(df[[weight]])
  if (any(!is.na(w_vec) & (!is.finite(w_vec) | w_vec < 0))) {
    stop("`weight` values must be finite and nonnegative.", call. = FALSE)
  }

  incomplete <- bad_id | is.na(raw_y) | is.na(w_vec) | (w_vec == 0)
  if (any(incomplete)) {
    if (missing == "error" && any(bad_id | is.na(raw_y) | is.na(w_vec))) {
      stop(sprintf("`data` contains %d incomplete row(s); set `missing = 'omit'` to drop them.",
                   sum(bad_id | is.na(raw_y) | is.na(w_vec))), call. = FALSE)
    }
    keep <- !incomplete
    df <- df[keep, , drop = FALSE]
    retained_full <- full_df[keep, , drop = FALSE]
    raw_y <- raw_y[keep]
    w_vec <- w_vec[keep]
  } else {
    keep <- rep(TRUE, nrow(df))
    retained_full <- full_df
  }
  if (design_only && !nrow(df)) stop("No complete rating rows with positive weight.", call. = FALSE)
  if (!design_only && nrow(df) < 4L) stop("At least 4 complete rating rows are required.", call. = FALSE)
  if (!.testlet_valid_scores(raw_y)) {
    stop("`score` must contain integer-valued rubric scores.", call. = FALSE)
  }
  y_int <- as.integer(round(raw_y))
  df[[score]] <- y_int
  retained_full[[score]] <- y_int

  kept_idx <- which(keep)
  dup_mask <- duplicated(df[id_cols]) | duplicated(df[id_cols], fromLast = TRUE)
  duplicate_rows <- kept_idx[dup_mask]
  if (length(duplicate_rows) > 0L && repeated_ratings == "review") {
    warning(
      sprintf("Repeated rating cells detected in %d retained rows across (%s). ",
              length(duplicate_rows), paste(id_cols, collapse = ", ")),
      "Review repeat occasions before inference (or set `repeated_ratings = 'independent'` for independent repeat occasions).",
      call. = FALSE
    )
  }
  nonunit_weights <- !is.null(weight) && any(w_vec != 1)

  if (design_only) {
    persons <- sort(unique(df[[person]]), method = "radix")
    blocks <- .testlet_blocks(df, testlet, match(df[[person]], persons))
    return(.testlet_design_result(blocks, kept_idx, which(!keep), df[[person]],
                                  duplicate_rows, nonunit_weights))
  }

  r_min <- if (is.null(rating_min)) min(y_int) else as.integer(.mfrm_validate_rating_bound(rating_min, "rating_min"))
  r_max <- if (is.null(rating_max)) max(y_int) else as.integer(.mfrm_validate_rating_bound(rating_max, "rating_max"))
  if (r_max <= r_min) stop("`rating_max` must exceed `rating_min` (at least 2 categories).", call. = FALSE)
  if (as.double(r_max) - r_min >= .Machine$integer.max)
    stop("The declared category range exceeds R's integer indexing capacity.", call. = FALSE)
  if (any(y_int < r_min | y_int > r_max)) {
    stop("Observed `score` values fall outside `[rating_min, rating_max]`.", call. = FALSE)
  }
  score_levels <- seq.int(r_min, r_max)
  K <- length(score_levels) - 1L
  y0 <- y_int - r_min

  persons <- sort(unique(df[[person]]), method = "radix")
  if (length(persons) < 2L) stop("At least 2 observed persons are required.", call. = FALSE)

  # Step-group resolution (RSM = 1 common group; PCM = levels of step_facet;
  # GPCM = optional step_facet, shared when NULL)
  if (model == "RSM") {
    if (!is.null(step_facet)) stop("`step_facet` applies only when `model = 'PCM'` or `'GPCM'`.", call. = FALSE)
    if (!is.null(slope_facet)) stop("`slope_facet` applies only when `model = 'GPCM'`.", call. = FALSE)
    step_owners <- "Common"
    row_sg0 <- rep.int(0L, nrow(df))
    slope_facet_use <- NULL
    slope_type_use <- NULL
  } else if (model == "PCM") {
    if (!is.null(slope_facet)) stop("`slope_facet` applies only when `model = 'GPCM'`.", call. = FALSE)
    if (is.null(step_facet)) {
      if (!length(facets)) stop("Supply `facets` and `step_facet` when `model = 'PCM'`.", call. = FALSE)
      step_facet <- facets[1L]
    }
    if (!is.character(step_facet) || length(step_facet) != 1L || !step_facet %in% facets) {
      stop("`step_facet` must name one of the columns in `facets`.", call. = FALSE)
    }
    step_owners <- sort(unique(df[[step_facet]]), method = "radix")
    row_sg0 <- match(df[[step_facet]], step_owners) - 1L
    slope_facet_use <- NULL
    slope_type_use <- NULL
  } else {
    if (!length(facets)) stop("Supply at least one fixed facet in `facets` when `model = 'GPCM'`.", call. = FALSE)
    if (is.null(step_facet)) {
      step_owners <- "Common"
      row_sg0 <- rep.int(0L, nrow(df))
    } else {
      if (!is.character(step_facet) || length(step_facet) != 1L || !step_facet %in% facets) {
        stop("`step_facet` must name one of the columns in `facets`.", call. = FALSE)
      }
      step_owners <- sort(unique(df[[step_facet]]), method = "radix")
      row_sg0 <- match(df[[step_facet]], step_owners) - 1L
    }
    if (is.null(slope_facet)) {
      slope_facet_use <- if (!is.null(step_facet)) step_facet else facets[length(facets)]
    } else {
      if (!is.character(slope_facet) || !length(slope_facet) || anyNA(slope_facet) || any(!nzchar(trimws(slope_facet)))) {
        stop("`slope_facet` must be a non-empty character vector naming columns in `facets`.", call. = FALSE)
      }
      slope_facet_use <- unique(trimws(slope_facet))
      if (any(!slope_facet_use %in% facets)) {
        stop("`slope_facet` must name column(s) in `facets`: ",
             paste(setdiff(slope_facet_use, facets), collapse = ", "), ".", call. = FALSE)
      }
    }
    slope_type_use <- slope_type
  }
  n_sg <- length(step_owners)

  # Fixed-facet bases, optional individual anchors, group_anchors, and facet_interactions
  facet_levels <- lapply(stats::setNames(facets, facets), function(f) sort(unique(df[[f]]), method = "radix"))
  anchor_map <- list()
  has_unmatched_anchor <- FALSE
  if (!is.null(anchors)) {
    if (!is.data.frame(anchors) || !all(c("Facet", "Level", "Anchor") %in% names(anchors))) {
      stop("`anchors` must be a data.frame with columns 'Facet', 'Level', and 'Anchor'.", call. = FALSE)
    }
    if (nrow(anchors) > 0L) {
      .mfrm_check_columns(anchors, c("Facet", "Level", "Anchor"), "anchors")
      af_col <- trimws(as.character(anchors$Facet))
      al_col <- trimws(.mfrm_id_labels(anchors$Level, "anchors$Level"))
      av_col <- .mfrm_anchor_values(anchors$Anchor, "anchors")
      if (anyNA(af_col) || any(!nzchar(af_col)) || anyNA(al_col) || any(!nzchar(al_col)) || any(!is.finite(av_col))) {
        stop("`anchors` must have non-empty 'Facet' and 'Level' strings and finite numeric 'Anchor' values.", call. = FALSE)
      }
      unknown_f <- setdiff(unique(af_col), facets)
      if (length(unknown_f) > 0L) {
        stop("Anchor table references facet(s) not in `facets`: ", paste(unknown_f, collapse = ", "), ".", call. = FALSE)
      }
      if (anyDuplicated(paste(af_col, al_col, sep = "\r")) > 0L) {
        stop("Anchor table contains duplicate (Facet, Level) entries.", call. = FALSE)
      }
      unmatched_idx <- which(!mapply(function(f, lv) lv %in% facet_levels[[f]], af_col, al_col))
      if (length(unmatched_idx) > 0L) {
        details <- vapply(unmatched_idx, function(i) {
          cands <- facet_levels[[af_col[i]]]
          nearest <- utils::head(cands[order(as.numeric(utils::adist(al_col[i], cands)))], 3L)
          paste0(af_col[i], "/", al_col[i], " (observed candidates: ", paste(nearest, collapse = ", "), ")")
        }, character(1))
        msg <- paste("Unmatched anchor in retained ratings:", paste(details, collapse = "; "))
        if (on_unmatched_anchor == "error") stop(msg, call. = FALSE)
        warning(msg, call. = FALSE)
        has_unmatched_anchor <- TRUE
      }
      for (f in facets) {
        keep_a <- which(af_col == f & (al_col %in% facet_levels[[f]]))
        if (length(keep_a) > 0L) {
          anchor_map[[f]] <- stats::setNames(av_col[keep_a], al_col[keep_a])
        }
      }
    }
  }

  group_anchors_clean <- NULL
  if (!is.null(group_anchors)) {
    if (!is.data.frame(group_anchors)) {
      stop("`group_anchors` must be a data.frame with columns 'Facet', 'Level' (or 'Element'), 'Group', and 'GroupValue' (or 'Value'/'Anchor').",
           call. = FALSE)
    }
    if (nrow(group_anchors) > 0L) {
      f_col_g <- intersect(c("Facet", "facet"), names(group_anchors))[1L]
      l_col_g <- intersect(c("Level", "level", "Element", "element"), names(group_anchors))[1L]
      g_col_g <- intersect(c("Group", "group"), names(group_anchors))[1L]
      v_col_g <- intersect(c("GroupValue", "Value", "Anchor", "value", "anchor"), names(group_anchors))[1L]
      if (is.na(f_col_g) || is.na(l_col_g) || is.na(g_col_g) || is.na(v_col_g)) {
        stop("`group_anchors` must contain columns 'Facet', 'Level' (or 'Element'), 'Group', and 'GroupValue' (or 'Value'/'Anchor').",
             call. = FALSE)
      }
      .mfrm_check_columns(group_anchors, c(f_col_g, l_col_g, g_col_g, v_col_g), "group_anchors")
      gf_col <- trimws(as.character(group_anchors[[f_col_g]]))
      gl_col <- trimws(.mfrm_id_labels(group_anchors[[l_col_g]], "group_anchors$Level"))
      gg_col <- trimws(.mfrm_id_labels(group_anchors[[g_col_g]], "group_anchors$Group"))
      gv_col <- .mfrm_anchor_values(group_anchors[[v_col_g]], "group_anchors")
      if (anyNA(gf_col) || any(!nzchar(gf_col)) || anyNA(gl_col) || any(!nzchar(gl_col)) ||
          anyNA(gg_col) || any(!nzchar(gg_col)) || any(!is.finite(gv_col))) {
        stop("`group_anchors` must have non-empty strings for 'Facet', 'Level', 'Group' and finite numeric 'GroupValue'.",
             call. = FALSE)
      }
      unknown_gf <- setdiff(unique(gf_col), facets)
      if (length(unknown_gf) > 0L) {
        stop("`group_anchors` references facet(s) not in `facets`: ", paste(unknown_gf, collapse = ", "), ".", call. = FALSE)
      }
      if (anyDuplicated(paste(gf_col, gl_col, sep = "\r")) > 0L) {
        stop("`group_anchors` contains duplicate (Facet, Level) entries.", call. = FALSE)
      }
      # Check single GroupValue per (Facet, Group) before dropping unmatched levels
      fg_keys <- paste(gf_col, gg_col, sep = "\r")
      for (fk in unique(fg_keys)) {
        vals_fk <- unique(gv_col[fg_keys == fk])
        if (length(vals_fk) != 1L) {
          stop("Each (Facet, Group) in `group_anchors` must declare a single finite `GroupValue`.", call. = FALSE)
        }
      }
      unmatched_g <- which(!mapply(function(f, lv) lv %in% facet_levels[[f]], gf_col, gl_col))
      if (length(unmatched_g) > 0L) {
        details <- vapply(unmatched_g, function(i) {
          cands <- facet_levels[[gf_col[i]]]
          nearest <- utils::head(cands[order(as.numeric(utils::adist(gl_col[i], cands)))], 3L)
          paste0(gf_col[i], "/", gl_col[i], " (observed candidates: ", paste(nearest, collapse = ", "), ")")
        }, character(1))
        msg <- paste("Unmatched group anchor in retained ratings:", paste(details, collapse = "; "))
        if (on_unmatched_anchor == "error") stop(msg, call. = FALSE)
        warning(msg, call. = FALSE)
        has_unmatched_anchor <- TRUE
      }
      keep_g <- mapply(function(f, lv) lv %in% facet_levels[[f]], gf_col, gl_col)
      if (any(keep_g)) {
        group_anchors_clean <- data.frame(
          Facet = gf_col[keep_g],
          Level = gl_col[keep_g],
          Group = gg_col[keep_g],
          GroupValue = as.double(gv_col[keep_g]),
          stringsAsFactors = FALSE
        )
      }
    }
  }

  basis_list <- list()
  offset_list <- list()
  fixed_levels_map <- list()
  group_anchored_levels <- list()
  row_fixed_off <- numeric(nrow(df))
  X_blocks <- list()
  for (f in facets) {
    lvs <- facet_levels[[f]]
    anc_f <- anchor_map[[f]]
    anc_in <- if (!is.null(anc_f)) intersect(names(anc_f), lvs) else character(0)
    g_sub <- if (!is.null(group_anchors_clean)) {
      group_anchors_clean[group_anchors_clean$Facet == f, , drop = FALSE]
    } else NULL
    if (!is.null(g_sub) && nrow(g_sub) > 0L) {
      anc_fixed_f <- as.integer(lvs %in% anc_in)
      anc_val_f <- numeric(length(lvs))
      if (length(anc_in) > 0L) anc_val_f[match(anc_in, lvs)] <- unname(anc_f[anc_in])
      ga_map <- .mfrm_build_cpp_group_anchor_map(
        levels_f = lvs,
        anchor_fixed_f = anc_fixed_f,
        anchor_val_f = anc_val_f,
        group_rows = g_sub,
        is_noncenter = TRUE,
        centering_scope = "auto"
      )
      d0_f <- as.double(ga_map$d0)
      Bf <- ga_map$B
      dimnames(Bf) <- list(lvs, if (ncol(Bf)) paste0(f, ":G", seq_len(ncol(Bf))) else character(0))
      fixed_levels_map[[f]] <- lvs[rowSums(abs(Bf)) == 0]
      group_anchored_levels[[f]] <- intersect(unique(g_sub$Level), lvs)
    } else if (length(anc_in) > 0L) {
      d0_f <- numeric(length(lvs))
      d0_f[match(anc_in, lvs)] <- unname(anc_f[anc_in])
      free_lvs <- setdiff(lvs, anc_in)
      Bf <- matrix(0, nrow = length(lvs), ncol = length(free_lvs),
                   dimnames = list(lvs, if (length(free_lvs)) paste0(f, ":", free_lvs) else character(0)))
      if (length(free_lvs) > 0L) {
        Bf[cbind(match(free_lvs, lvs), seq_along(free_lvs))] <- 1.0
      }
      fixed_levels_map[[f]] <- anc_in
      group_anchored_levels[[f]] <- character(0)
    } else {
      if (length(lvs) < 2L) {
        stop("Unanchored facet '", f, "' must have at least 2 observed levels.", call. = FALSE)
      }
      d0_f <- numeric(length(lvs))
      Bf <- qr.Q(qr(stats::contr.sum(length(lvs))))
      dimnames(Bf) <- list(lvs, paste0(f, ":C", seq_len(ncol(Bf))))
      fixed_levels_map[[f]] <- character(0)
      group_anchored_levels[[f]] <- character(0)
    }
    names(d0_f) <- lvs
    offset_list[[f]] <- d0_f
    basis_list[[f]] <- Bf
    m_f_row <- match(df[[f]], lvs)
    row_fixed_off <- row_fixed_off + d0_f[m_f_row]
    if (ncol(Bf) > 0L) {
      X_blocks[[length(X_blocks) + 1L]] <- Bf[m_f_row, , drop = FALSE]
    }
  }

  # Optional joint facet_interactions: zero-margin Kronecker (or observed-cells SVD) basis
  interaction_meta <- list()
  if (!is.null(facet_interactions)) {
    int_pairs <- if (is.character(facet_interactions) && length(facet_interactions) == 2L) {
      list(facet_interactions)
    } else if (is.list(facet_interactions)) {
      facet_interactions
    } else {
      stop("`facet_interactions` must be a length-2 character vector or list of length-2 facet name vectors.", call. = FALSE)
    }
    seen_pairs <- character(0)
    for (pr in int_pairs) {
      if (!is.character(pr) || length(pr) != 2L || anyNA(pr) || anyDuplicated(pr) || any(!pr %in% facets)) {
        stop("Each entry in `facet_interactions` must name two distinct facets in `facets`.", call. = FALSE)
      }
      pr <- as.character(pr)
      pair_key <- paste(sort(pr), collapse = "\r")
      if (pair_key %in% seen_pairs) {
        stop("Duplicate facet pair in `facet_interactions`: ", paste(pr, collapse = " x "), ".", call. = FALSE)
      }
      seen_pairs <- c(seen_pairs, pair_key)
      fa <- pr[1L]; fb <- pr[2L]
      La <- length(facet_levels[[fa]])
      Lb <- length(facet_levels[[fb]])
      if (La < 2L || Lb < 2L) {
        stop("Interaction facets must each have at least 2 observed levels: ", paste(pr, collapse = " x "), ".", call. = FALSE)
      }
      all_nms <- c(facets, names(interaction_meta))
      int_name <- .mfrm_interaction_name(pr, c(La, Lb), all_nms, interaction_meta)
      cell_levels <- as.vector(t(outer(facet_levels[[fa]], facet_levels[[fb]], paste, sep = ":")))
      cell_idx <- (match(df[[fa]], facet_levels[[fa]]) - 1L) * Lb + match(df[[fb]], facet_levels[[fb]])
      obs_counts <- numeric(La * Lb)
      rs_c <- rowsum(w_vec, cell_idx, reorder = FALSE)
      obs_counts[as.integer(rownames(rs_c))] <- as.double(rs_c)
      obs_mask <- obs_counts > 0
      if (identical(interaction_policy, "strict") && any(!obs_mask)) {
        stop(sprintf(
          "Unobserved interaction cell(s) in '%s' (%d of %d empty) under interaction_policy = 'strict'; use interaction_policy = 'observed_cells' or drop the interaction.",
          int_name, sum(!obs_mask), length(obs_mask)
        ), call. = FALSE)
      }
      if (identical(interaction_policy, "observed_cells") && any(!obs_mask)) {
        idx_obs <- which(obs_mask)
        m_obs <- length(idx_obs)
        M_obs <- matrix(0.0, m_obs, La + Lb)
        M_obs[cbind(seq_len(m_obs), ((idx_obs - 1L) %/% Lb) + 1L)] <- 1.0
        M_obs[cbind(seq_len(m_obs), La + ((idx_obs - 1L) %% Lb) + 1L)] <- 1.0
        sv_m <- svd(M_obs, nu = m_obs, nv = 0L)
        tol_m <- 1e-10 * max(1.0, if (length(sv_m$d)) sv_m$d[1L] else 0.0)
        rnk_m <- sum(sv_m$d > tol_m)
        if (m_obs > rnk_m) {
          Q_obs <- sv_m$u[, (rnk_m + 1L):m_obs, drop = FALSE]
          B_ab <- matrix(0.0, La * Lb, ncol(Q_obs))
          B_ab[idx_obs, ] <- Q_obs
        } else {
          B_ab <- matrix(0.0, La * Lb, 0L)
          warning(sprintf("No residual interaction degrees of freedom remain on observed cells of '%s' under interaction_policy = 'observed_cells'.", int_name),
                  call. = FALSE)
        }
      } else {
        B_ab <- kronecker(qr.Q(qr(stats::contr.sum(La))), qr.Q(qr(stats::contr.sum(Lb))))
      }
      storage.mode(B_ab) <- "double"
      dimnames(B_ab) <- list(cell_levels, if (ncol(B_ab)) paste0(int_name, ":I", seq_len(ncol(B_ab))) else character(0))
      if (ncol(B_ab) > 0L) {
        X_blocks[[length(X_blocks) + 1L]] <- B_ab[cell_idx, , drop = FALSE]
      }
      interaction_meta[[int_name]] <- list(
        name = int_name,
        facet_a = fa,
        facet_b = fb,
        levels_a = rep(facet_levels[[fa]], each = Lb),
        levels_b = rep(facet_levels[[fb]], times = La),
        cell_levels = cell_levels,
        q = as.integer(ncol(B_ab)),
        B = B_ab,
        policy = interaction_policy,
        observed_cells = obs_mask,
        obs_counts = obs_counts
      )
    }
  }

  X_full <- if (length(X_blocks)) do.call(cbind, X_blocks) else matrix(0.0, nrow = nrow(df), ncol = 0L)
  if (ncol(X_full) > 0L && qr(cbind(1, X_full))$rank < ncol(X_full) + 1L) {
    stop("Fixed-facet effects are collinear / aliased in the observed rating design.", call. = FALSE)
  }

  # Optional GPCM slope design matrix (geometric-mean-1 sum-to-zero per slope facet)
  slope_basis <- list()
  S_blocks <- list()
  if (identical(model, "GPCM")) {
    for (sf in slope_facet_use) {
      lvs_s <- facet_levels[[sf]]
      Ls <- length(lvs_s)
      if (Ls < 2L) {
        Bs <- matrix(0.0, nrow = Ls, ncol = 0L, dimnames = list(lvs_s, character(0)))
      } else {
        Bs <- qr.Q(qr(stats::contr.sum(Ls)))
        dimnames(Bs) <- list(lvs_s, paste0("LogSlope:", sf, ":S", seq_len(ncol(Bs))))
      }
      storage.mode(Bs) <- "double"
      slope_basis[[sf]] <- Bs
      if (ncol(Bs) > 0L) {
        S_blocks[[length(S_blocks) + 1L]] <- Bs[match(df[[sf]], lvs_s), , drop = FALSE]
      }
    }
  }
  S_full <- if (length(S_blocks)) do.call(cbind, S_blocks) else matrix(0.0, nrow = nrow(df), ncol = 0L)
  if (ncol(S_full) > 0L && qr(cbind(1, S_full))$rank < ncol(S_full) + 1L) {
    stop("Slope facets are collinear / aliased in the observed rating design.", call. = FALSE)
  }

  # Unique design cells (combining facet levels + step group)
  cell_key <- if (length(facets)) {
    do.call(paste, c(lapply(facets, function(f) match(df[[f]], facet_levels[[f]])), list(row_sg0, sep = ":")))
  } else {
    as.character(row_sg0)
  }
  u_cells <- unique(cell_key)
  row_d0 <- match(cell_key, u_cells) - 1L
  first_rows <- match(u_cells, cell_key)
  design_X <- X_full[first_rows, , drop = FALSE]
  design_off <- as.double(row_fixed_off[first_rows])
  design_sg0 <- as.integer(row_sg0[first_rows])
  design_slope_X <- S_full[first_rows, , drop = FALSE]
  storage.mode(design_slope_X) <- "double"

  # Share the exact block membership, including row order, with the design check.
  has_t2 <- length(testlet) == 2L
  p_idx <- match(df[[person]], persons)
  blocks <- .testlet_blocks(df, testlet, p_idx)
  if (length(blocks$problems)) stop(paste(blocks$problems, collapse = " "), call. = FALSE)
  sub_row_indices <- blocks$entries
  person_t1_ptr <- blocks$person_ptr
  t1_t2_ptr <- blocks$block_ptr

  # Pack entries for a vector y0_vec (extracted into helper so batch fits can swap y0 in O(N)!)
  pack_entries <- function(y0_vec) {
    nd <- nrow(design_X)
    nc <- K + 1L
    ent_counts <- integer(length(sub_row_indices))
    ent_d_list <- vector("list", length(sub_row_indices))
    ent_y_list <- vector("list", length(sub_row_indices))
    ent_w_list <- vector("list", length(sub_row_indices))
    for (b in seq_along(sub_row_indices)) {
      br <- sub_row_indices[[b]]
      if (length(br) == 1L) {
        ent_counts[b] <- 1L
        ent_d_list[[b]] <- row_d0[br]
        ent_y_list[[b]] <- y0_vec[br]
        ent_w_list[[b]] <- w_vec[br]
      } else {
        codes <- row_d0[br] + y0_vec[br] * nd
        u_c <- unique(codes)
        if (length(u_c) == length(br)) {
          ent_counts[b] <- length(br)
          ent_d_list[[b]] <- row_d0[br]
          ent_y_list[[b]] <- y0_vec[br]
          ent_w_list[[b]] <- w_vec[br]
        } else {
          m_c <- match(codes, u_c)
          w_sum <- as.double(rowsum(w_vec[br], m_c, reorder = FALSE))
          ent_counts[b] <- length(u_c)
          ent_d_list[[b]] <- as.integer(u_c %% nd)
          ent_y_list[[b]] <- as.integer(u_c %/% nd)
          ent_w_list[[b]] <- w_sum
        }
      }
    }
    list(
      t2_entry_ptr = c(0L, cumsum(ent_counts)),
      entry_design = as.integer(unlist(ent_d_list, use.names = FALSE)),
      entry_cat    = as.integer(unlist(ent_y_list, use.names = FALSE)),
      entry_weight = as.double(unlist(ent_w_list, use.names = FALSE))
    )
  }

  csr <- pack_entries(y0)
  person_nobs <- as.double(rowsum(w_vec, p_idx, reorder = TRUE))
  facet_nobs <- lapply(stats::setNames(facets, facets), function(f) {
    lvs <- facet_levels[[f]]
    idx <- match(df[[f]], lvs)
    out <- numeric(length(lvs))
    rs <- rowsum(w_vec, idx, reorder = FALSE)
    out[as.integer(rownames(rs))] <- as.double(rs)
    stats::setNames(out, lvs)
  })

  # Design connectivity, within-person conditional location rank, and step category support
  n_p_tot <- length(persons)
  f_lens <- lengths(facet_levels)
  f_offsets <- c(0L, cumsum(f_lens))
  facet_subsets <- lapply(facet_levels, function(lvs) rep.int(1L, length(lvs)))
  n_subsets <- 1L
  if (length(facets) > 0L) {
    n_nodes <- n_p_tot + sum(f_lens)
    parent <- seq_len(n_nodes)
    uf_find <- function(x) {
      r <- x
      while (parent[r] != r) r <- parent[r]
      while (parent[x] != r) {
        nxt <- parent[x]
        parent[x] <<- r
        x <- nxt
      }
      r
    }
    f_idx_list <- lapply(seq_along(facets), function(fi) {
      n_p_tot + f_offsets[fi] + match(df[[facets[fi]]], facet_levels[[fi]])
    })
    for (ri in seq_len(nrow(df))) {
      rp <- uf_find(p_idx[ri])
      for (fi in seq_along(facets)) {
        rf <- uf_find(f_idx_list[[fi]][ri])
        if (rp != rf) parent[rf] <- rp
      }
    }
    roots <- vapply(seq_len(n_nodes), uf_find, integer(1))
    u_roots <- unique(roots)
    n_subsets <- length(u_roots)
    comp_id <- match(roots, u_roots)
    for (fi in seq_along(facets)) {
      nodes_f <- n_p_tot + f_offsets[fi] + seq_len(f_lens[fi])
      facet_subsets[[fi]] <- comp_id[nodes_f]
    }
    if (n_subsets > 1L) {
      warning(sprintf(
        "Disconnected rating design detected (%d disjoint subsets across Person and active facets). Relative locations across subsets are not jointly identified without common links or anchors; inspect check_mfrm_connectivity().",
        n_subsets
      ), call. = FALSE)
    }
  }

  population_linked <- .testlet_population_linked(X_full, p_idx, w_vec)

  unobs_by_group <- lapply(seq_len(n_sg), function(g) {
    obs_g <- unique(y0[row_sg0 == (g - 1L)])
    setdiff(0:K, obs_g)
  })
  names(unobs_by_group) <- step_owners
  unobserved_step_category <- any(lengths(unobs_by_group) > 0L)

  list(
    input_rows = nrow(data),
    retained_data = retained_full,
    kept_rows = kept_idx,
    duplicate_rows = duplicate_rows,
    repeated_ratings = repeated_ratings,
    nonunit_weights = nonunit_weights,
    has_unmatched_anchor = has_unmatched_anchor,
    connectivity = list(
      connected = (n_subsets == 1L),
      n_subsets = as.integer(n_subsets),
      facet_subsets = facet_subsets
    ),
    population_linked = population_linked,
    within_person_rank_checked = TRUE,
    unobserved_step_category = unobserved_step_category,
    unobserved_categories_by_group = unobs_by_group,
    row_sg0 = row_sg0,
    person_col = person,
    testlet_cols = testlet,
    facets = facets,
    score_col = score,
    weight_col = weight,
    model = model,
    step_facet = if (!is.null(step_facet)) step_facet else NULL,
    slope_facet = slope_facet_use,
    slope_type = slope_type_use,
    slope_basis = slope_basis,
    design_slope_X = design_slope_X,
    step_owners = step_owners,
    n_step_groups = n_sg,
    score_levels = score_levels,
    rating_min = r_min,
    rating_max = r_max,
    K = K,
    step_basis = .testlet_step_basis(K),
    persons = persons,
    person_nobs = person_nobs,
    facet_levels = facet_levels,
    facet_nobs = facet_nobs,
    anchor_map = anchor_map,
    offset_list = offset_list,
    fixed_levels_map = fixed_levels_map,
    group_anchors = group_anchors_clean,
    group_anchored_levels = group_anchored_levels,
    interaction_meta = interaction_meta,
    interaction_policy = interaction_policy,
    basis = basis_list,
    design_X = design_X,
    design_offset = design_off,
    design_step_group = design_sg0,
    row_d0 = row_d0,
    w_vec = w_vec,
    y0 = y0,
    has_t2 = has_t2,
    block_design = blocks$stages,
    person_t1_ptr = person_t1_ptr,
    t1_t2_ptr = t1_t2_ptr,
    sub_row_indices = sub_row_indices,
    pack_entries = pack_entries,
    csr = csr
  )
}

# The intercept is already independent of X. Adding a mean constraint here
# can spuriously link separate panels of unequal sizes or with a partial anchor.
.testlet_population_linked <- function(X, person, w) {
  if (!ncol(X)) return(FALSE)
  means <- rowsum(w * X, person, reorder = FALSE) /
    as.double(rowsum(w, person, reorder = FALSE))
  projected <- X - means[match(person, unique(person)), , drop = FALSE]
  d <- svd(projected, nu = 0L, nv = 0L)$d
  sum(d > 1e-10 * max(1, sqrt(sum(X^2)))) < ncol(X)
}

.testlet_param_layout <- function(prep) {
  nb <- ncol(prep$design_X)
  ns_free_per_g <- ncol(prep$step_basis)
  ns_free <- prep$n_step_groups * ns_free_per_g
  ng <- if (!is.null(prep$design_slope_X)) ncol(prep$design_slope_X) else 0L
  idx_beta <- seq_len(nb)
  idx_psi <- if (ns_free > 0L) nb + seq_len(ns_free) else integer(0)
  idx_gamma <- if (ng > 0L) nb + ns_free + seq_len(ng) else integer(0)
  idx_mu <- nb + ns_free + ng + 1L
  idx_v1 <- idx_mu + 1L
  idx_v2 <- if (prep$has_t2) idx_v1 + 1L else integer(0)
  idx_vth <- (if (prep$has_t2) idx_v2 else idx_v1) + 1L
  list(
    nb = nb,
    ns_free_per_g = ns_free_per_g,
    ns_free = ns_free,
    ng = ng,
    idx_beta = idx_beta,
    idx_psi = idx_psi,
    idx_gamma = idx_gamma,
    idx_mu = idx_mu,
    idx_v1 = idx_v1,
    idx_v2 = idx_v2,
    idx_vth = idx_vth,
    n_par = idx_vth
  )
}

.testlet_eval_objective <- function(prep, lay, par, rules, gradient = TRUE, scores = TRUE) {
  beta <- if (lay$nb > 0L) par[lay$idx_beta] else numeric(0)
  if (lay$ns_free_per_g > 0L) {
    psi_mat <- matrix(par[lay$idx_psi], nrow = lay$ns_free_per_g, ncol = prep$n_step_groups)
    step_mat <- t(prep$step_basis %*% psi_mat)
  } else {
    step_mat <- matrix(0.0, nrow = prep$n_step_groups, ncol = prep$K)
  }
  gamma <- if (lay$ng > 0L) par[lay$idx_gamma] else numeric(0)
  slope_X <- if (!is.null(prep$design_slope_X)) prep$design_slope_X else matrix(0.0, nrow = nrow(prep$design_X), ncol = 0L)
  ability_only <- identical(prep$slope_type, "ability_only")
  mu <- par[lay$idx_mu]
  v1 <- max(0.0, par[lay$idx_v1])
  v2 <- if (prep$has_t2) max(0.0, par[lay$idx_v2]) else 0.0
  vth <- max(0.0, par[lay$idx_vth])

  q0 <- rules$q0
  q1 <- rules$q1
  q2 <- rules$q2
  raw <- mfrm_cpp_hier_testlet_eval(
    prep$design_X, prep$design_offset, prep$design_step_group, step_mat,
    beta, slope_X, gamma, ability_only, mu, vth, v1, v2, prep$has_t2,
    q0$nodes, q0$weights,
    q1$nodes, q1$weights,
    q2$nodes, q2$weights,
    prep$person_t1_ptr, prep$t1_t2_ptr, prep$csr$t2_entry_ptr,
    prep$csr$entry_design, prep$csr$entry_cat, prep$csr$entry_weight,
    gradient
  )
  if (!gradient) return(raw)

  # Map raw step gradients (n_sg * K) onto free centered step basis (n_sg * (K - 1))
  P <- length(prep$persons)
  ps_raw <- raw$person_scores
  g_raw <- raw$gradient
  if (scores) ps_free <- matrix(0.0, nrow = P, ncol = lay$n_par)
  g_free <- numeric(lay$n_par)

  if (lay$nb > 0L) {
    if (scores) ps_free[, lay$idx_beta] <- ps_raw[, seq_len(lay$nb), drop = FALSE]
    g_free[lay$idx_beta] <- g_raw[seq_len(lay$nb)]
  }
  if (lay$ns_free_per_g > 0L) {
    SB <- prep$step_basis
    for (g in seq_len(prep$n_step_groups)) {
      raw_cols <- lay$nb + (g - 1L) * prep$K + seq_len(prep$K)
      free_cols <- lay$nb + (g - 1L) * lay$ns_free_per_g + seq_len(lay$ns_free_per_g)
      if (scores) ps_free[, free_cols] <- ps_raw[, raw_cols, drop = FALSE] %*% SB
      g_free[free_cols] <- as.double(crossprod(SB, g_raw[raw_cols]))
    }
  }
  if (lay$ng > 0L) {
    raw_sl_cols <- lay$nb + prep$n_step_groups * prep$K + seq_len(lay$ng)
    if (scores) ps_free[, lay$idx_gamma] <- ps_raw[, raw_sl_cols, drop = FALSE]
    g_free[lay$idx_gamma] <- g_raw[raw_sl_cols]
  }
  tail_raw_start <- lay$nb + prep$n_step_groups * prep$K + lay$ng + 1L
  tail_len <- if (prep$has_t2) 4L else 3L
  tail_raw_cols <- seq.int(tail_raw_start, length.out = tail_len)
  tail_free_cols <- c(lay$idx_mu, lay$idx_v1, lay$idx_v2, lay$idx_vth)
  if (scores) ps_free[, tail_free_cols] <- ps_raw[, tail_raw_cols, drop = FALSE]
  g_free[tail_free_cols] <- g_raw[tail_raw_cols]

  raw$gradient_free <- g_free
  if (!scores) return(raw[c("loglik", "gradient_free", "person_eap", "person_psd")])
  raw$person_scores_free <- ps_free
  raw$step_mat <- step_mat
  raw
}

# Validate shared controls outside the batch error handler. A bad constraint
# is an error in the entire design, not an unsuccessful replicate.
.testlet_validate_controls <- function(testlet, fixed_population_mean, fixed_person_variance,
                                       fixed_testlet_variance, quad_points, inner_quad_points,
                                       leaf_quad_points, verify_quadrature, maxit, reltol, include_fair) {
  .mfrm_validate_numerics(quad_points, maxit, reltol)
  inner_quad_points <- .mfrm_validate_count(inner_quad_points, "inner_quad_points", lower = 3L)
  leaf_quad_points <- .mfrm_validate_count(leaf_quad_points, "leaf_quad_points", lower = 3L)
  if (!is.null(fixed_population_mean) &&
      (!is.numeric(fixed_population_mean) || !is.null(dim(fixed_population_mean)) || length(fixed_population_mean) != 1L || !is.finite(fixed_population_mean))) {
    stop("`fixed_population_mean` must be NULL or a finite scalar.", call. = FALSE)
  }
  if (!is.null(fixed_person_variance) &&
      (!is.numeric(fixed_person_variance) || !is.null(dim(fixed_person_variance)) || length(fixed_person_variance) != 1L ||
       !is.finite(fixed_person_variance) || fixed_person_variance < 0)) {
    stop("`fixed_person_variance` must be NULL or a nonnegative finite scalar.", call. = FALSE)
  }

  if (max(quad_points, inner_quad_points, leaf_quad_points) > 243L)
    stop("Quadrature orders cannot exceed 243.", call. = FALSE)
  if (!is.logical(verify_quadrature) || length(verify_quadrature) != 1L ||
      !is.null(dim(verify_quadrature)) || is.na(verify_quadrature))
    stop("`verify_quadrature` must be TRUE or FALSE.", call. = FALSE)
  if (!is.logical(include_fair) || length(include_fair) != 1L ||
      !is.null(dim(include_fair)) || is.na(include_fair))
    stop("`include_fair` must be TRUE or FALSE.", call. = FALSE)
  v <- fixed_testlet_variance
  if (!is.null(v)) {
    pair <- length(testlet) == 2L && length(v) == 2L
    if (!(is.numeric(v) || (pair && is.logical(v) && all(is.na(v)))) ||
        !is.null(dim(v)) || (!pair && length(v) != 1L) ||
        any(is.nan(v)) || any(!is.finite(v) & !(pair & is.na(v))) || any(v < 0, na.rm = TRUE))
      stop("`fixed_testlet_variance` must be a nonnegative finite scalar or, for two stages, ",
           "a pair of nonnegative finite values with NA for a free stage.", call. = FALSE)
  }
}

.testlet_solve <- function(prep,
                           quad_points = 31L,
                           inner_quad_points = 15L,
                           leaf_quad_points = inner_quad_points,
                           fixed_population_mean = NULL,
                           fixed_person_variance = NULL,
                           fixed_testlet_variance = NULL,
                           verify_quadrature = TRUE,
                           maxit = 300L,
                           reltol = 1e-8,
                           warm_start = NULL,
                           rule = .testlet_rules()) {
  lay <- .testlet_param_layout(prep)
  rules <- list(
    q0 = rule(quad_points),
    q1 = rule(inner_quad_points),
    q2 = rule(if (prep$has_t2) leaf_quad_points else 3L)
  )

  # Resolve optional fixed variance / mean specifications
  fix_mu <- fixed_population_mean
  fix_vp <- fixed_person_variance
  fixed <- if (is.null(fixed_testlet_variance)) rep(NA_real_, 2L) else rep_len(as.double(fixed_testlet_variance), 2L)
  fix_v1 <- if (!is.na(fixed[1L])) fixed[1L]
  fix_v2 <- if (prep$has_t2 && !is.na(fixed[2L])) fixed[2L]

  loc_max <- 20.0
  slope_max <- 5.0
  lower_all <- rep(-loc_max, lay$n_par)
  upper_all <- rep( loc_max, lay$n_par)
  if (lay$ng > 0L) {
    lower_all[lay$idx_gamma] <- -slope_max
    upper_all[lay$idx_gamma] <-  slope_max
  }
  var_indices <- c(lay$idx_v1, lay$idx_v2, lay$idx_vth)
  lower_all[var_indices] <- 0.0
  upper_all[var_indices] <- .testlet_variance_cap

  run_stage <- function(start_par, f_mu = fix_mu, f_v1 = fix_v1, f_v2 = fix_v2, f_vp = fix_vp,
                        grid = rules, log_variance = FALSE) {
    fixed_idx <- integer(0)
    p0 <- start_par
    if (!is.null(f_mu)) { p0[lay$idx_mu] <- f_mu; fixed_idx <- c(fixed_idx, lay$idx_mu) }
    if (!is.null(f_v1)) { p0[lay$idx_v1] <- f_v1; fixed_idx <- c(fixed_idx, lay$idx_v1) }
    if (prep$has_t2 && !is.null(f_v2)) { p0[lay$idx_v2] <- f_v2; fixed_idx <- c(fixed_idx, lay$idx_v2) }
    if (!is.null(f_vp)) { p0[lay$idx_vth] <- f_vp; fixed_idx <- c(fixed_idx, lay$idx_vth) }
    free <- setdiff(seq_len(lay$n_par), fixed_idx)
    if (!length(free)) {
      ev <- .testlet_eval_objective(prep, lay, p0, grid, gradient = TRUE)
      return(list(par = p0, value = -ev$loglik, convergence = 0L, iterations = 0L))
    }
    # Scale broad starts so that large variances can move with the locations.
    scaled <- if (log_variance) which(free %in% var_indices) else integer()
    expand_p <- function(x) {
      if (length(scaled)) x[scaled] <- pmin(.testlet_variance_cap, expm1(x[scaled]))
      z <- p0
      z[free] <- x
      z[var_indices] <- pmax(0.0, z[var_indices])
      z
    }
    last_x <- NULL
    last_ev <- NULL
    eval_cached <- function(x) {
      if (!identical(last_x, x)) {
        last_ev <<- .testlet_eval_objective(prep, lay, expand_p(x), grid, scores = FALSE)
        last_x <<- x + 0.0
      }
      last_ev
    }
    initial <- p0[free]
    upper <- upper_all[free]
    if (length(scaled)) {
      initial[scaled] <- log1p(initial[scaled])
      upper[scaled] <- log1p(upper[scaled])
    }
    opt <- stats::optim(
      initial,
      fn = function(x) -eval_cached(x)$loglik,
      gr = function(x) {
        g <- -eval_cached(x)$gradient_free[free]
        if (length(scaled)) g[scaled] <- g[scaled] * exp(x[scaled])
        g
      },
      method = "L-BFGS-B",
      lower = lower_all[free],
      upper = upper,
      control = list(maxit = as.integer(maxit), factr = 10, pgtol = min(1e-7, as.double(reltol)))
    )
    list(
      par = expand_p(opt$par),
      value = opt$value,
      convergence = opt$convergence,
      iterations = as.integer(opt$counts[[1L]] %||% NA_integer_)
    )
  }

  # Default starting vector
  init_steps <- numeric(lay$ns_free)
  if (lay$ns_free_per_g > 0L) {
    raw0 <- seq(-0.6, 0.6, length.out = prep$K)
    psi0 <- as.double(crossprod(prep$step_basis, raw0))
    init_steps <- rep(psi0, times = prep$n_step_groups)
  }
  base_start <- numeric(lay$n_par)
  if (lay$ns_free > 0L) base_start[lay$idx_psi] <- init_steps
  base_start[lay$idx_mu]  <- if (!is.null(fix_mu)) fix_mu else 0.0
  base_start[lay$idx_v1]  <- if (!is.null(fix_v1)) fix_v1 else 0.0
  if (prep$has_t2) base_start[lay$idx_v2] <- if (!is.null(fix_v2)) fix_v2 else 0.0
  base_start[lay$idx_vth] <- if (!is.null(fix_vp)) fix_vp else 1.0

  # Verified batches use the same starts regardless of replicate order.
  if (isTRUE(verify_quadrature)) warm_start <- NULL
  all_tv_fixed <- !is.null(fix_v1) && (!prep$has_t2 || !is.null(fix_v2))
  if (all_tv_fixed) {
    start_use <- if (!is.null(warm_start) && length(warm_start) == lay$n_par && all(is.finite(warm_start))) warm_start else base_start
    cand_runs <- list(fixed = run_stage(start_use))
  } else if (!is.null(warm_start) && length(warm_start) == lay$n_par && all(is.finite(warm_start))) {
    # Fast path for batch Monte Carlo: warm start + zero-testlet boundary check
    r_warm <- run_stage(warm_start)
    r_zero <- if (is.null(fix_v1) && (!prep$has_t2 || is.null(fix_v2))) {
      run_stage(base_start, f_v1 = 0.0, f_v2 = if (prep$has_t2) 0.0 else NULL)
    } else NULL
    cand_runs <- Filter(Negate(is.null), list(warm = r_warm, zero = r_zero))
  } else {
    # Multi-start boundary + interior search (matching inst/validation/testlet-rsm/fit.R discipline)
    r_zero <- run_stage(base_start,
                        f_v1 = if (is.null(fix_v1)) 0.0 else fix_v1,
                        f_v2 = if (prep$has_t2) (if (is.null(fix_v2)) 0.0 else fix_v2) else NULL)
    pos_start <- r_zero$par
    if (is.null(fix_v1)) pos_start[lay$idx_v1] <- 0.35
    if (prep$has_t2 && is.null(fix_v2)) pos_start[lay$idx_v2] <- 0.35
    if (is.null(fix_vp)) pos_start[lay$idx_vth] <- max(0.5, pos_start[lay$idx_vth])
    r_pos <- run_stage(pos_start)

    hi_start <- r_zero$par
    if (is.null(fix_v1)) hi_start[lay$idx_v1] <- 1.20
    if (prep$has_t2 && is.null(fix_v2)) hi_start[lay$idx_v2] <- 0.80
    if (is.null(fix_vp)) hi_start[lay$idx_vth] <- max(1.5, hi_start[lay$idx_vth])
    r_hi <- run_stage(hi_start)
    cand_runs <- list(zero = r_zero, positive = r_pos, larger = r_hi)
  }

  vals <- vapply(cand_runs, `[[`, numeric(1), "value")
  best_idx <- which.min(vals)
  best <- cand_runs[[best_idx]]
  refine <- function(best, rules, extra = FALSE) {
    par <- best$par

    # Clean near-zero variance boundary snapping (avoids 1e-9 finite-difference cancellation!)
    if (is.null(fix_v1) && par[lay$idx_v1] > 0 && par[lay$idx_v1] < 1e-5) {
      pol <- run_stage(par, grid = rules, f_v1 = 0.0)
      if (pol$value <= best$value + 1e-6) {
        best <- pol; par <- best$par
      }
    }
    if (prep$has_t2 && is.null(fix_v2) && par[lay$idx_v2] > 0 && par[lay$idx_v2] < 1e-5) {
      pol2 <- run_stage(par, grid = rules, f_v2 = 0.0)
      if (pol2$value <= best$value + 1e-6) {
        best <- pol2; par <- best$par
      }
    }
    if (is.null(fix_vp) && par[lay$idx_vth] > 0 && par[lay$idx_vth] < 1e-5) {
      polp <- run_stage(par, grid = rules, f_vp = 0.0)
      if (polp$value <= best$value + 1e-6) {
        best <- polp; par <- best$par
      }
    }

    ev_low <- .testlet_eval_objective(prep, lay, par, rules, gradient = TRUE)
    if (isTRUE(verify_quadrature)) {
      active_grad_idx <- function(p_vec) {
        fx <- c(
          if (!is.null(fix_mu)) lay$idx_mu,
          if (!is.null(fix_v1) || p_vec[lay$idx_v1] == 0.0) lay$idx_v1,
          if (prep$has_t2 && (!is.null(fix_v2) || p_vec[lay$idx_v2] == 0.0)) lay$idx_v2,
          if (!is.null(fix_vp) || p_vec[lay$idx_vth] == 0.0) lay$idx_vth
        )
        setdiff(seq_len(lay$n_par), fx)
      }
      # Releasing a zero variance can activate a new integration axis.
      # Allow at most one fresh refinement budget per free component.
      restarted <- integer()
      ref_step <- 0L
      repeat {
        ref_step <- ref_step + 1L
        n0 <- length(rules$q0$nodes)
        n1 <- length(rules$q1$nodes)
        n2 <- length(rules$q2$nodes)
        # At the cap use the interlaced nodes of the neighbouring even
        # rule for validation only. Never refine backwards or compare an
        # active axis with the same rule.
        check_order <- function(n, active) {
          if (!active) n else if (n == 243L) 242L else min(243L, 2L * n + 1L)
        }
        q0_hi <- check_order(n0, par[lay$idx_vth] > 0)
        q1_hi <- check_order(n1, par[lay$idx_v1] > 0)
        q2_hi <- check_order(n2, prep$has_t2 && par[lay$idx_v2] > 0)
        at_limit <- q0_hi < n0 || q1_hi < n1 || q2_hi < n2

        # After a restart, curvature and SEs need a finer grid.
        grad_tol <- if (length(restarted)) 1e-6 else 1e-4
        ag <- active_grad_idx(par)
        check_axis <- function(r_test) {
          ev_t <- .testlet_eval_objective(prep, lay, par, r_test, scores = FALSE)
          ld <- abs(ev_t$loglik - ev_low$loglik)
          gd <- if (length(ag)) max(abs(ev_t$gradient_free[ag] - ev_low$gradient_free[ag])) else 0.0
          md <- max(abs(ev_t$person_eap - ev_low$person_eap), abs(ev_t$person_psd - ev_low$person_psd))
          list(ll_diff = ld, gr_diff = gd, mm_diff = md,
               needs_refine = !is.finite(ld) || !is.finite(gd) || !is.finite(md) || ld >= 1e-5 || gd >= grad_tol || md >= 5e-4)
        }

        chk0 <- if (q0_hi != n0) check_axis(list(q0 = rule(q0_hi), q1 = rules$q1, q2 = rules$q2)) else NULL
        chk1 <- if (q1_hi != n1) check_axis(list(q0 = rules$q0, q1 = rule(q1_hi), q2 = rules$q2)) else NULL
        chk2 <- if (q2_hi != n2) check_axis(list(q0 = rules$q0, q1 = rules$q1, q2 = rule(q2_hi))) else NULL

        ref0 <- q0_hi > n0 && !is.null(chk0) && chk0$needs_refine
        ref1 <- q1_hi > n1 && !is.null(chk1) && chk1$needs_refine
        ref2 <- q2_hi > n2 && !is.null(chk2) && chk2$needs_refine

        if (ref_step < 4L && (ref0 || ref1 || ref2)) {
          if (ref0) rules$q0 <- rule(q0_hi)
          if (ref1) rules$q1 <- rule(q1_hi)
          if (ref2) rules$q2 <- rule(q2_hi)
          # Trim remote nodes only during optimization of an extra start.
          # Recheck the solution, score and moments with all nodes.
          polish <- if (extra) lapply(rules, function(q) {
            keep <- abs(q$nodes) <= 9
            list(nodes = q$nodes[keep], weights = q$weights[keep])
          }) else rules
          pol_hi <- run_stage(
            par, grid = polish, log_variance = extra,
            f_v1 = if (!is.null(fix_v1)) fix_v1 else if (par[lay$idx_v1] == 0.0) 0.0 else NULL,
            f_v2 = if (prep$has_t2) (if (!is.null(fix_v2)) fix_v2 else if (par[lay$idx_v2] == 0.0) 0.0 else NULL) else NULL,
            f_vp = if (!is.null(fix_vp)) fix_vp else if (par[lay$idx_vth] == 0.0) 0.0 else NULL
          )
          best <- pol_hi
          par <- best$par
          ev_low <- .testlet_eval_objective(prep, lay, par, rules, gradient = TRUE)
        } else {
          # Refinement holds zero variances at the boundary. Reopen a free
          # component if its score on the refined grid fails the same
          # projected-gradient check as the final fit. Recheck all axes.
          boundary <- c(
            if (is.null(fix_v1) && par[lay$idx_v1] == 0) lay$idx_v1,
            if (prep$has_t2 && is.null(fix_v2) && par[lay$idx_v2] == 0) lay$idx_v2
          )
          release <- boundary[ev_low$gradient_free[boundary] >= 5e-4]
          # A testlet can use the remaining steps on this pass. On the last
          # step it needs a new pass, even if the ability grid is at its cap.
          restart <- setdiff(c(
            if (is.null(fix_vp) && par[lay$idx_vth] == 0 &&
                ev_low$gradient_free[lay$idx_vth] >= 5e-4) lay$idx_vth,
            if (ref_step == 4L) release
          ), restarted)
          if (length(restart) || (ref_step < 4L && length(release))) {
            reopened <- run_stage(par, grid = rules)
            if (is.finite(reopened$value) && reopened$value < -ev_low$loglik) {
              if (length(restart)) {
                restarted <- c(restarted, restart)
                ref_step <- 0L
              }
              best <- reopened
              par <- best$par
              ev_low <- .testlet_eval_objective(prep, lay, par, rules, gradient = TRUE)
              next
            }
          }
          rules_hi <- list(
            q0 = if (q0_hi != n0) rule(q0_hi) else rules$q0,
            q1 = if (q1_hi != n1) rule(q1_hi) else rules$q1,
            q2 = if (q2_hi != n2) rule(q2_hi) else rules$q2
          )
          # Axis errors can cancel on the joint grid. Keep the largest
          # discrepancy. With all variances zero there is no integral.
          axes <- Filter(Negate(is.null), list(chk0, chk1, chk2))
          if (length(axes) > 1L) axes$joint <- check_axis(rules_hi)
          worst <- function(field) max(0, vapply(axes, `[[`, numeric(1), field))
          ll_diff <- worst("ll_diff")
          gr_diff <- worst("gr_diff")
          mm_diff <- worst("mm_diff")
          break
        }
      }
      quad_stable <- is.finite(ll_diff) && is.finite(gr_diff) && is.finite(mm_diff) &&
        ll_diff < 1e-4 && gr_diff < 1e-3 && mm_diff < 1e-3
    } else {
      ll_diff <- gr_diff <- mm_diff <- NA_real_
      quad_stable <- NA
      at_limit <- FALSE
    }

    list(best = best, rules = rules, ev = ev_low, stable = quad_stable, at_limit = at_limit,
         ll = ll_diff, gr = gr_diff, mm = mm_diff)
  }

  chosen <- refine(best, rules)
  if (isTRUE(verify_quadrature) && (!all_tv_fixed || is.null(fix_vp))) {
    centre <- chosen$best$par
    # A zero-person solution can win even when the interior score vanishes.
    # Test the separate nested faces as well as the joint zero-testlet start.
    starts <- list()
    if (is.null(fix_vp) && centre[lay$idx_vth] > 0)
      starts$person <- run_stage(centre, f_vp = 0)
    if (prep$has_t2) {
      if (is.null(fix_v1) && centre[lay$idx_v1] > 0)
        starts$outer <- run_stage(centre, f_v1 = 0)
      if (is.null(fix_v2) && centre[lay$idx_v2] > 0)
        starts$inner <- run_stage(centre, f_v2 = 0)
    }
    wide <- pmin(loc_max, pmax(-loc_max, 2 * centre))
    if (lay$ng > 0L) wide[lay$idx_gamma] <- centre[lay$idx_gamma]
    broad <- 0.75 * .testlet_variance_cap
    wide[var_indices] <- pmin(broad, 4 * centre[var_indices])
    wide[if (prep$has_t2) lay$idx_v2 else lay$idx_v1] <- broad
    starts$wide <- run_stage(wide, log_variance = TRUE)

    screen <- lapply(rules, function(q)
      rule(min(243L, 2L * length(q$nodes) + 1L)))
    for (trial in starts) {
      if (!is.finite(trial$value)) next
      # Skip duplicate starts and clear losses only after a second integration.
      ll <- .testlet_eval_objective(prep, lay, trial$par, screen, FALSE)$loglik
      if (is.finite(ll) && ll <= chosen$ev$loglik + 1e-5 &&
          (max(abs(trial$par - chosen$best$par)) < 1e-5 ||
           ll + abs(ll + trial$value) < chosen$ev$loglik - 1e-4)) next
      candidate <- refine(trial, rules, extra = TRUE)
      if (!is.finite(candidate$ev$loglik) || candidate$ev$loglik <= chosen$ev$loglik) next
      # Compare on a shared, higher order grid. Keep the original fit for
      # differences within the quadrature tolerance, including numerical ties.
      common <- Map(function(a, b) rule(
        min(243L, 2L * max(length(a$nodes), length(b$nodes)) + 1L)),
        chosen$rules, candidate$rules)
      score <- function(x) .testlet_eval_objective(prep, lay, x$best$par, common, FALSE)$loglik
      gain <- score(candidate) - score(chosen)
      if (is.finite(gain) && gain > 1e-4) chosen <- candidate
    }
  }
  best <- chosen$best
  par <- best$par
  ev_use <- chosen$ev
  rules <- eval_rules <- chosen$rules
  quad_stable <- chosen$stable
  ll_diff <- chosen$ll
  gr_diff <- chosen$gr
  mm_diff <- chosen$mm

  v1_bound <- is.null(fix_v1) && par[lay$idx_v1] == 0.0
  v2_bound <- prep$has_t2 && is.null(fix_v2) && par[lay$idx_v2] == 0.0
  vp_bound <- is.null(fix_vp) && par[lay$idx_vth] == 0.0

  # Interior free parameters for observed-information Hessian & person-clustered sandwich vcov
  fixed_all <- c(
    if (!is.null(fix_mu)) lay$idx_mu,
    if (!is.null(fix_v1) || v1_bound) lay$idx_v1,
    if (prep$has_t2 && (!is.null(fix_v2) || v2_bound)) lay$idx_v2,
    if (!is.null(fix_vp) || vp_bound) lay$idx_vth
  )
  free_int <- setdiff(seq_len(lay$n_par), fixed_all)

  grad_int <- if (length(free_int)) max(abs(ev_use$gradient_free[free_int])) else 0.0
  proj_grad <- max(
    grad_int,
    if (v1_bound) max(0.0, ev_use$gradient_free[lay$idx_v1]) else 0.0,
    if (v2_bound) max(0.0, ev_use$gradient_free[lay$idx_v2]) else 0.0,
    if (vp_bound) max(0.0, ev_use$gradient_free[lay$idx_vth]) else 0.0
  )
  hit_upper <- any(abs(par[c(lay$idx_beta, lay$idx_psi, if (is.null(fix_mu)) lay$idx_mu)]) >= loc_max - 1e-5) ||
    (lay$ng > 0L && any(abs(par[lay$idx_gamma]) >= slope_max - 1e-5)) ||
    (is.null(fix_v1) && .testlet_at_cap(par[lay$idx_v1])) ||
    (prep$has_t2 && is.null(fix_v2) && .testlet_at_cap(par[lay$idx_v2])) ||
    (is.null(fix_vp) && .testlet_at_cap(par[lay$idx_vth]))

  # Accept tiny L-BFGS-B line-search status codes (e.g. 51/52) when projected gradient is strictly small
  conv_ok <- (best$convergence == 0L || proj_grad < 1e-4) && !hit_upper && proj_grad < 5e-4
  num_ready <- conv_ok && isTRUE(quad_stable)

  vcov_mod <- matrix(NA_real_, lay$n_par, lay$n_par)
  vcov_sw  <- matrix(NA_real_, lay$n_par, lay$n_par)
  info_pos <- FALSE
  min_eig <- NA_real_

  if (num_ready && length(free_int) > 0L) {
    nf <- length(free_int)
    H <- matrix(0.0, nf, nf)
    for (j in seq_len(nf)) {
      idx_j <- free_int[j]
      hj <- 1e-4 * (1 + abs(par[idx_j]))
      if (idx_j %in% var_indices) hj <- min(hj, 0.25 * par[idx_j])
      step_v <- numeric(lay$n_par)
      step_v[idx_j] <- hj
      gp <- .testlet_eval_objective(prep, lay, par + step_v, eval_rules, scores = FALSE)$gradient_free[free_int]
      gm <- .testlet_eval_objective(prep, lay, par - step_v, eval_rules, scores = FALSE)$gradient_free[free_int]
      H[, j] <- -(gp - gm) / (2 * hj)
    }
    H <- 0.5 * (H + t(H))
    eigs <- if (all(is.finite(H))) eigen(H, symmetric = TRUE, only.values = TRUE)$values else NA_real_
    min_eig <- min(eigs)
    info_pos <- all(is.finite(eigs)) && min_eig > 1e-7 && (min_eig / max(eigs)) > 1e-9
    if (info_pos) {
      H_inv <- tryCatch(solve(H), error = function(e) NULL)
      if (is.matrix(H_inv)) {
        vcov_mod[free_int, free_int] <- H_inv
        ps_sub <- ev_use$person_scores_free[, free_int, drop = FALSE]
        meat <- crossprod(ps_sub)
        vcov_sw[free_int, free_int] <- H_inv %*% meat %*% H_inv
      } else {
        info_pos <- FALSE
      }
    }
  } else if (num_ready && length(free_int) == 0L) {
    info_pos <- TRUE
    min_eig <- Inf
  }

  list(
    par = par,
    lay = lay,
    ev = ev_use,
    # Count estimated parameters for nominal model dimension, including
    # free variances estimated at zero. Only interior parameters enter H.
    n_free_par = as.integer(length(free_int) + sum(v1_bound, v2_bound, vp_bound)),
    vcov_model = vcov_mod,
    vcov_sandwich = vcov_sw,
    rules = rules,
    fixed_population_mean = fix_mu,
    fixed_person_variance = fix_vp,
    fixed_testlet1_variance = fix_v1,
    fixed_testlet2_variance = fix_v2,
    checks = list(
      NumericalReady = num_ready && info_pos && !vp_bound,
      ConvergenceCode = best$convergence,
      Iterations = best$iterations,
      QuadratureAuditVersion = 1L,
      QuadratureVerified = isTRUE(verify_quadrature),
      QuadratureStable = quad_stable,
      QuadratureAtLimit = chosen$at_limit,
      OptimizerReady = conv_ok,
      LogLikDifference = ll_diff,
      GradientDifference = gr_diff,
      MomentDifference = mm_diff,
      MaxProjectedGradient = proj_grad,
      SearchBoundary = hit_upper,
      InformationPositive = info_pos,
      MinInformationEigenvalue = min_eig,
      Testlet1VarianceBoundary = v1_bound,
      Testlet2VarianceBoundary = v2_bound,
      PersonVarianceBoundary = vp_bound
    ),
    eval_quadrature = c(
      ability = as.integer(length(eval_rules$q0$nodes)),
      testlet1 = as.integer(length(eval_rules$q1$nodes)),
      testlet2 = if (prep$has_t2) as.integer(length(eval_rules$q2$nodes)) else NA_integer_
    ),
    quadrature = c(
      ability = as.integer(length(rules$q0$nodes)),
      testlet1 = as.integer(length(rules$q1$nodes)),
      testlet2 = if (prep$has_t2) as.integer(length(rules$q2$nodes)) else NA_integer_
    )
  )
}

.testlet_format_output <- function(prep, sol, elapsed_sec = NA_real_, include_fair = FALSE) {
  par <- sol$par
  lay <- sol$lay
  ev <- sol$ev
  Vm <- sol$vcov_model
  Vs <- sol$vcov_sandwich

  weak_scale_id <- FALSE
  if (identical(prep$model, "GPCM") && isTRUE(sol$checks$InformationPositive) && is.matrix(Vm)) {
    g_at <- lay$nb + lay$ns_free
    for (sf in prep$slope_facet) {
      Bs <- prep$slope_basis[[sf]]
      if (ncol(Bs) > 0L) {
        ix_g <- g_at + seq_len(ncol(Bs))
        g_at <- g_at + ncol(Bs)
        C_lg <- Bs %*% Vm[ix_g, ix_g, drop = FALSE] %*% t(Bs)
        if (any(is.finite(diag(C_lg)) & sqrt(pmax(0, diag(C_lg))) > 3.0)) {
          weak_scale_id <- TRUE
        }
      }
    }
    if (is.null(sol$fixed_person_variance) && par[lay$idx_vth] > 0 && is.finite(Vm[lay$idx_vth, lay$idx_vth])) {
      log_sd_se <- sqrt(pmax(0, Vm[lay$idx_vth, lay$idx_vth])) / (2 * par[lay$idx_vth])
      if (is.finite(log_sd_se) && log_sd_se > 3.0) weak_scale_id <- TRUE
    }
  }

  design_reasons <- c(
    if (isTRUE(prep$has_unmatched_anchor)) "unmatched_anchor",
    if (length(prep$duplicate_rows) > 0L && identical(prep$repeated_ratings, "review")) "repeated_rating_cells_require_review",
    if (isTRUE(prep$nonunit_weights)) "nonunit_observation_weights_inference_unvalidated",
    if (isTRUE(prep$population_linked)) "population_assumption_linked",
    if (!isTRUE(prep$connectivity$connected)) "disconnected_design",
    if (isTRUE(prep$unobserved_step_category)) "unobserved_step_category"
  )
  solver_reasons <- c(
    if (!(sol$checks$ConvergenceCode == 0L || sol$checks$MaxProjectedGradient < 1e-4) ||
        sol$checks$MaxProjectedGradient >= 5e-4) "optimizer_not_converged",
    if (!sol$checks$QuadratureVerified) "quadrature_not_verified"
    else if (!isTRUE(sol$checks$QuadratureStable)) {
      if (isTRUE(sol$checks$QuadratureAtLimit)) "quadrature_limit_unresolved"
      else "quadrature_sensitivity_not_stable"
    },
    if (sol$checks$QuadratureVerified && !sol$checks$InformationPositive)
      if (is.finite(sol$checks$MinInformationEigenvalue)) "information_not_positive_definite" else "information_unavailable",
    if (weak_scale_id) "scale_weakly_identified",
    if (sol$checks$PersonVarianceBoundary) "person_variance_at_boundary",
    if (sol$checks$SearchBoundary) "parameter_at_search_box_bound"
  )
  reason_codes <- unique(c(design_reasons, solver_reasons))
  ready <- isTRUE(sol$checks$NumericalReady) && length(reason_codes) == 0L
  show_point_est <- ready || (!isTRUE(prep$has_unmatched_anchor) && isTRUE(prep$connectivity$connected) &&
                              !isTRUE(prep$unobserved_step_category) && !sol$checks$SearchBoundary)

  # 1. Facets table and per-facet covariance matrices (ModelSE & SandwichSE)
  facet_rows <- list()
  cov_mod_list <- list()
  cov_sw_list <- list()
  col_at <- 0L
  for (f in prep$facets) {
    Bf <- prep$basis[[f]]
    lvs <- rownames(Bf)
    d0_f <- if (!is.null(prep$offset_list[[f]])) prep$offset_list[[f]] else {
      out_d0 <- numeric(length(lvs)); names(out_d0) <- lvs
      anc_f0 <- prep$anchor_map[[f]]
      if (!is.null(anc_f0)) {
        a0 <- intersect(names(anc_f0), lvs)
        if (length(a0)) out_d0[a0] <- anc_f0[a0]
      }
      out_d0
    }
    is_fixed_f <- if (!is.null(prep$fixed_levels_map[[f]])) {
      lvs %in% prep$fixed_levels_map[[f]]
    } else {
      anc_f0 <- prep$anchor_map[[f]]
      if (!is.null(anc_f0)) lvs %in% names(anc_f0) else rep(FALSE, length(lvs))
    }
    est_f <- as.double(d0_f[lvs])
    names(est_f) <- lvs
    if (ncol(Bf) > 0L) {
      ix <- col_at + seq_len(ncol(Bf))
      col_at <- col_at + ncol(Bf)
      est_f <- est_f + as.double(Bf %*% par[ix])
      Cf_m <- Bf %*% Vm[ix, ix, drop = FALSE] %*% t(Bf)
      Cf_s <- Bf %*% Vs[ix, ix, drop = FALSE] %*% t(Bf)
    } else {
      Cf_m <- Cf_s <- matrix(0.0, length(lvs), length(lvs))
    }
    dimnames(Cf_m) <- dimnames(Cf_s) <- list(lvs, lvs)
    if (!ready) { Cf_m[] <- NA_real_; Cf_s[] <- NA_real_ }
    cov_mod_list[[f]] <- Cf_m
    cov_sw_list[[f]] <- Cf_s
    mse <- sqrt(pmax(0, diag(Cf_m)))
    sse <- sqrt(pmax(0, diag(Cf_s)))
    if (any(is_fixed_f)) {
      mse[is_fixed_f] <- 0.0
      sse[is_fixed_f] <- 0.0
    }
    sub_ids <- prep$connectivity$facet_subsets[[f]]
    facet_rows[[length(facet_rows) + 1L]] <- data.frame(
      Facet = f,
      Level = lvs,
      Subset = as.integer(sub_ids),
      Sign = -1L,
      Anchored = is_fixed_f,
      ObsCount = as.numeric(prep$facet_nobs[[f]][lvs]),
      Estimate = if (show_point_est) as.double(est_f) else ifelse(is_fixed_f & !isTRUE(prep$has_unmatched_anchor), as.double(est_f), NA_real_),
      ModelSE = if (ready) mse else rep(NA_real_, length(lvs)),
      SandwichSE = if (ready) sse else rep(NA_real_, length(lvs)),
      stringsAsFactors = FALSE
    )
  }
  facets_df <- if (length(facet_rows)) do.call(rbind, facet_rows) else data.frame(
    Facet = character(), Level = character(), Subset = integer(), Sign = integer(), Anchored = logical(),
    ObsCount = numeric(), Estimate = numeric(), ModelSE = numeric(), SandwichSE = numeric(),
    stringsAsFactors = FALSE
  )
  rownames(facets_df) <- NULL

  # 1b. Interactions table and covariance matrices
  interactions_df <- NULL
  int_cov_mod <- list()
  int_cov_sw <- list()
  if (length(prep$interaction_meta) > 0L) {
    int_rows <- list()
    for (im in prep$interaction_meta) {
      Bi <- im$B
      clvs <- im$cell_levels
      if (ncol(Bi) > 0L) {
        ix_i <- col_at + seq_len(ncol(Bi))
        col_at <- col_at + ncol(Bi)
        est_i <- as.double(Bi %*% par[ix_i])
        Ci_m <- Bi %*% Vm[ix_i, ix_i, drop = FALSE] %*% t(Bi)
        Ci_s <- Bi %*% Vs[ix_i, ix_i, drop = FALSE] %*% t(Bi)
      } else {
        est_i <- numeric(length(clvs))
        Ci_m <- Ci_s <- matrix(0.0, length(clvs), length(clvs))
      }
      dimnames(Ci_m) <- dimnames(Ci_s) <- list(clvs, clvs)
      mse_i <- sqrt(pmax(0, diag(Ci_m)))
      sse_i <- sqrt(pmax(0, diag(Ci_s)))
      unobs_i <- !im$observed_cells
      if (identical(im$policy, "observed_cells") && any(unobs_i)) {
        est_i[unobs_i] <- mse_i[unobs_i] <- sse_i[unobs_i] <- NA_real_
        Ci_m[unobs_i, ] <- Ci_m[, unobs_i] <- NA_real_
        Ci_s[unobs_i, ] <- Ci_s[, unobs_i] <- NA_real_
      }
      if (!ready) {
        Ci_m[] <- Ci_s[] <- NA_real_
        mse_i[] <- sse_i[] <- NA_real_
        if (!show_point_est) est_i[] <- NA_real_
      }
      int_cov_mod[[im$name]] <- Ci_m
      int_cov_sw[[im$name]] <- Ci_s
      z_i <- ifelse(is.finite(mse_i) & mse_i > 0, est_i / mse_i, NA_real_)
      el_st <- ifelse(unobs_i, "unobserved", if (ready) "ready" else "review_required")
      int_rows[[length(int_rows) + 1L]] <- data.frame(
        Interaction = im$name,
        FacetA = im$facet_a,
        LevelA = im$levels_a,
        FacetB = im$facet_b,
        LevelB = im$levels_b,
        Cell = clvs,
        Estimate = est_i,
        ModelSE = mse_i,
        SandwichSE = sse_i,
        ObsCount = as.numeric(im$obs_counts),
        z = z_i,
        pValue = 2 * stats::pnorm(-abs(z_i)),
        ElementStatus = el_st,
        stringsAsFactors = FALSE
      )
    }
    interactions_df <- do.call(rbind, int_rows)
    rownames(interactions_df) <- NULL
  }

  # 2. Steps table
  step_rows <- vector("list", prep$n_step_groups)
  SB <- prep$step_basis
  for (g in seq_len(prep$n_step_groups)) {
    est_s <- as.double(ev$step_mat[g, ])
    if (lay$ns_free_per_g > 0L && ready) {
      ix_s <- lay$nb + (g - 1L) * lay$ns_free_per_g + seq_len(lay$ns_free_per_g)
      Cs_m <- SB %*% Vm[ix_s, ix_s, drop = FALSE] %*% t(SB)
      Cs_s <- SB %*% Vs[ix_s, ix_s, drop = FALSE] %*% t(SB)
      mse_s <- sqrt(pmax(0, diag(Cs_m)))
      sse_s <- sqrt(pmax(0, diag(Cs_s)))
    } else {
      mse_s <- sse_s <- rep(if (lay$ns_free_per_g == 0L && ready) 0.0 else NA_real_, prep$K)
    }
    step_rows[[g]] <- data.frame(
      StepFacet = if (!is.null(prep$step_facet)) prep$step_facet else "Common",
      ScaleLevel = prep$step_owners[g],
      Step = paste0("Step_", seq_len(prep$K)),
      StepIndex = seq_len(prep$K),
      FromCategory = prep$rating_min + seq(0L, prep$K - 1L),
      ToCategory = prep$rating_min + seq_len(prep$K),
      Estimate = est_s,
      ModelSE = mse_s,
      SandwichSE = sse_s,
      stringsAsFactors = FALSE
    )
  }
  steps_df <- do.call(rbind, step_rows)
  rownames(steps_df) <- NULL

  # 2b. GPCM slopes table and covariance matrices
  slopes_df <- NULL
  slope_cov_mod <- list()
  slope_cov_sw <- list()
  if (identical(prep$model, "GPCM") && length(prep$slope_facet) > 0L) {
    sl_rows <- list()
    g_at <- lay$nb + lay$ns_free
    for (sf in prep$slope_facet) {
      Bs <- prep$slope_basis[[sf]]
      lvs_s <- rownames(Bs)
      if (ncol(Bs) > 0L) {
        ix_g <- g_at + seq_len(ncol(Bs))
        g_at <- g_at + ncol(Bs)
        log_a <- as.double(Bs %*% par[ix_g])
        C_lg_m <- Bs %*% Vm[ix_g, ix_g, drop = FALSE] %*% t(Bs)
        C_lg_s <- Bs %*% Vs[ix_g, ix_g, drop = FALSE] %*% t(Bs)
      } else {
        log_a <- numeric(length(lvs_s))
        C_lg_m <- C_lg_s <- matrix(0.0, length(lvs_s), length(lvs_s))
      }
      a_est <- exp(log_a)
      scale_aa <- a_est %o% a_est
      Ca_m <- scale_aa * C_lg_m
      Ca_s <- scale_aa * C_lg_s
      dimnames(Ca_m) <- dimnames(Ca_s) <- list(lvs_s, lvs_s)
      lg_mse <- sqrt(pmax(0, diag(C_lg_m)))
      lg_sse <- sqrt(pmax(0, diag(C_lg_s)))
      a_mse <- a_est * lg_mse
      a_sse <- a_est * lg_sse
      if (!ready) {
        Ca_m[] <- Ca_s[] <- NA_real_
        lg_mse[] <- lg_sse[] <- a_mse[] <- a_sse[] <- NA_real_
        if (!show_point_est) {
          log_a[] <- a_est[] <- NA_real_
        }
      }
      slope_cov_mod[[sf]] <- Ca_m
      slope_cov_sw[[sf]] <- Ca_s
      sl_rows[[length(sl_rows) + 1L]] <- data.frame(
        Facet = sf,
        SlopeFacet = lvs_s,
        Level = lvs_s,
        LogEstimate = log_a,
        Estimate = a_est,
        ModelSE = a_mse,
        SandwichSE = a_sse,
        LogModelSE = lg_mse,
        LogSandwichSE = lg_sse,
        ObsCount = as.numeric(prep$facet_nobs[[sf]][lvs_s]),
        Formula = prep$slope_type,
        stringsAsFactors = FALSE
      )
    }
    slopes_df <- do.call(rbind, sl_rows)
    rownames(slopes_df) <- NULL
  }

  # 3. Variance & population table
  v_idx <- c(lay$idx_mu, lay$idx_vth, lay$idx_v1, lay$idx_v2)
  v_terms <- c(
    "PopulationMean",
    "PersonVariance",
    paste0("TestletVariance:", prep$testlet_cols[1L]),
    if (prep$has_t2) paste0("TestletVariance:", paste(prep$testlet_cols, collapse = ":"))
  )
  v_bounds <- c(
    FALSE,
    sol$checks$PersonVarianceBoundary,
    sol$checks$Testlet1VarianceBoundary,
    if (prep$has_t2) sol$checks$Testlet2VarianceBoundary
  )
  variance_df <- data.frame(
    Component = v_terms,
    Estimate = par[v_idx],
    SD = c(NA_real_, sqrt(pmax(0, par[v_idx[-1L]]))),
    ModelSE = if (ready) sqrt(pmax(0, diag(Vm)[v_idx])) else rep(NA_real_, length(v_idx)),
    SandwichSE = if (ready) sqrt(pmax(0, diag(Vs)[v_idx])) else rep(NA_real_, length(v_idx)),
    AtBoundary = v_bounds,
    stringsAsFactors = FALSE
  )
  variance_df$ModelSE[variance_df$AtBoundary] <- NA_real_
  variance_df$SandwichSE[variance_df$AtBoundary] <- NA_real_

  # 4. Person EAP and posterior SD
  eap_v <- if (ready) as.double(ev$person_eap) else rep(NA_real_, length(prep$persons))
  psd_v <- if (ready) as.double(ev$person_psd) else rep(NA_real_, length(prep$persons))
  eap_rel <- if (ready && length(eap_v) > 1L && all(is.finite(eap_v))) {
    ve <- stats::var(eap_v)
    vp <- mean(psd_v^2)
    if (ve + vp > 0) ve / (ve + vp) else NA_real_
  } else NA_real_

  person_df <- data.frame(
    Person = prep$persons,
    ObsCount = prep$person_nobs,
    Estimate = eap_v,
    SD = psd_v,
    Lower = eap_v - stats::qnorm(0.975) * psd_v,
    Upper = eap_v + stats::qnorm(0.975) * psd_v,
    stringsAsFactors = FALSE
  )

  n_free <- as.integer(sol$n_free_par)
  ll_val <- as.double(ev$loglik)
  n_p <- length(prep$persons)
  aic_val <- -2 * ll_val + 2 * n_free
  bic_val <- -2 * ll_val + log(n_p) * n_free

  out <- structure(
    list(
      model = prep$model,
      method = "MML_testlet",
      step_facet = prep$step_facet,
      slope_facet = prep$slope_facet,
      slope_type = prep$slope_type,
      testlet = prep$testlet_cols,
      block_design = prep$block_design,
      converged = sol$checks$ConvergenceCode == 0L || sol$checks$MaxProjectedGradient < 1e-4,
      iterations = sol$checks$Iterations,
      loglik = ll_val,
      aic = aic_val,
      bic = bic_val,
      n_obs = sum(prep$w_vec > 0),
      n_person = n_p,
      n_free_par = n_free,
      rating_min = prep$rating_min,
      rating_max = prep$rating_max,
      population_mean = par[lay$idx_mu],
      person_variance = par[lay$idx_vth],
      testlet_variance = stats::setNames(
        par[c(lay$idx_v1, lay$idx_v2)],
        c(prep$testlet_cols[1L], if (prep$has_t2) paste(prep$testlet_cols, collapse = ":"))
      ),
      eap_reliability = eap_rel,
      person = person_df,
      facets = facets_df,
      interactions = interactions_df,
      steps = steps_df,
      slopes = slopes_df,
      variance_components = variance_df,
      group_anchors = prep$group_anchors,
      covariance_model = cov_mod_list,
      covariance_sandwich = cov_sw_list,
      interaction_covariance_model = int_cov_mod,
      interaction_covariance_sandwich = int_cov_sw,
      slope_covariance_model = slope_cov_mod,
      slope_covariance_sandwich = slope_cov_sw,
      vcov_free_model = Vm,
      vcov_free_sandwich = Vs,
      parameters_free = par,
      layout = lay,
      checks = sol$checks,
      quadrature = sol$quadrature,
      eval_quadrature = sol$eval_quadrature,
      connectivity = prep$connectivity,
      fixed_spec = list(
        fixed_population_mean = !is.null(sol$fixed_population_mean),
        fixed_person_variance = !is.null(sol$fixed_person_variance),
        fixed_testlet1_variance = !is.null(sol$fixed_testlet1_variance),
        fixed_testlet2_variance = if (prep$has_t2) !is.null(sol$fixed_testlet2_variance) else TRUE
      ),
      readiness = list(
        ready = ready,
        status = if (ready) "ready" else "review_required",
        reason_codes = reason_codes
      ),
      prep = prep[c("input_rows", "retained_data", "kept_rows", "duplicate_rows", "repeated_ratings",
                    "nonunit_weights", "has_unmatched_anchor", "w_vec",
                    "person_col", "testlet_cols", "facets", "score_col", "weight_col",
                    "model", "step_facet", "slope_facet", "slope_type", "step_owners", "score_levels",
                    "rating_min", "rating_max", "K", "step_basis", "persons", "facet_levels",
                    "anchor_map", "offset_list", "fixed_levels_map", "group_anchors",
                    "group_anchored_levels", "interaction_meta", "interaction_policy",
                    "basis", "has_t2", "within_person_rank_checked",
                    "unobserved_categories_by_group")],
      step_mat = ev$step_mat,
      elapsed_sec = elapsed_sec
    ),
    class = "mfrm_testlet"
  )

  # Preserve the 0.4.3 person table unless the caller opts out.
  if (include_fair && ready) {
    fm <- .testlet_fair_scores(out)
    out$person$FairM <- fm$Estimate
    out$person$FairLower <- fm$Lower
    out$person$FairUpper <- fm$Upper
  } else if (include_fair) {
    out$person$FairM <- out$person$FairLower <- out$person$FairUpper <- NA_real_
  }
  out
}

.testlet_fair_scores_eval <- function(object,
                                      persons,
                                      th_eap,
                                      th_psd,
                                      obs_count = NULL,
                                      reference_plan = NULL,
                                      ci_level = 0.95,
                                      gh_order = 21L) {
  .mfrm_validate_interval_level(ci_level)
  pr <- object$prep
  if (!isTRUE(object$readiness$ready)) {
    out <- data.frame(
      Person = persons,
      Estimate = rep(NA_real_, length(persons)),
      PlugIn = rep(NA_real_, length(persons)),
      Lower = rep(NA_real_, length(persons)),
      Upper = rep(NA_real_, length(persons)),
      stringsAsFactors = FALSE
    )
    if (!is.null(obs_count)) {
      out <- cbind(out["Person"], ObsCount = as.numeric(obs_count), out[setdiff(names(out), "Person")])
    }
    return(out)
  }
  # Expected rubric score on a common reference context,
  # marginalized over new testlet realization u + h ~ N(0, v1 + v2)
  v_tot_testlet <- sum(pmax(0, object$testlet_variance))
  gh <- .testlet_gauss_hermite(gh_order)
  K <- pr$K
  k_seq <- 0:K
  s_vals <- pr$rating_min + k_seq
  n_sg <- nrow(object$step_mat)

  if (is.null(reference_plan)) {
    ref_shifts <- rep(0.0, n_sg)
    ref_sg <- seq_len(n_sg)
    ref_alpha <- rep(1.0, n_sg)
    ref_w <- rep(1 / n_sg, n_sg)
  } else {
    if (!is.data.frame(reference_plan) || !nrow(reference_plan) || anyDuplicated(names(reference_plan))) {
      stop("`reference_plan` must be NULL or a non-empty data.frame.", call. = FALSE)
    }
    req_f <- pr$facets
    if ("Weight" %in% req_f)
      stop("The reference plan reserves the column name 'Weight'.", call. = FALSE)
    if (!all(req_f %in% names(reference_plan))) {
      stop("`reference_plan` must contain columns: ", paste(req_f, collapse = ", "), ".", call. = FALSE)
    }
    w_in <- reference_plan[["Weight"]] %||% rep(1, nrow(reference_plan))
    if (!is.numeric(w_in) || !is.null(dim(w_in)) || any(!is.finite(w_in) | w_in <= 0))
      stop("`reference_plan$Weight` must be a finite positive numeric vector.", call. = FALSE)
    scaled <- w_in / max(w_in)
    ref_w <- scaled / sum(scaled)
    ref_shifts <- numeric(nrow(reference_plan))
    ref_f_vals <- list()
    for (f in req_f) {
      sub_f <- object$facets[object$facets$Facet == f, , drop = FALSE]
      f_lab <- trimws(.mfrm_id_labels(reference_plan[[f]], f))
      m_f <- match(f_lab, sub_f$Level)
      if (anyNA(m_f)) stop("Unknown level in `reference_plan` for facet '", f, "'.", call. = FALSE)
      ref_shifts <- ref_shifts + sub_f$Estimate[m_f]
      ref_f_vals[[f]] <- f_lab
    }
    if (length(pr$interaction_meta) > 0L) {
      for (im in pr$interaction_meta) {
        c_lab <- paste(ref_f_vals[[im$facet_a]], ref_f_vals[[im$facet_b]], sep = ":")
        m_c <- match(c_lab, im$cell_levels)
        if (anyNA(m_c)) stop("Unknown interaction cell in `reference_plan` for '", im$name, "'.", call. = FALSE)
        if (identical(im$policy, "observed_cells") && any(!im$observed_cells[m_c])) {
          stop("`reference_plan` hits unobserved interaction cell(s) in '", im$name, "' under interaction_policy = 'observed_cells'.", call. = FALSE)
        }
        int_sub <- object$interactions[object$interactions$Interaction == im$name, , drop = FALSE]
        ref_shifts <- ref_shifts + int_sub$Estimate[match(c_lab, int_sub$Cell)]
      }
    }
    ref_sg <- if (!is.null(pr$step_facet)) {
      match(ref_f_vals[[pr$step_facet]], pr$step_owners)
    } else rep.int(1L, nrow(reference_plan))
    if (identical(pr$model, "GPCM") && length(pr$slope_facet) > 0L) {
      ref_log_a <- numeric(nrow(reference_plan))
      for (sf in pr$slope_facet) {
        sl_sub <- object$slopes[object$slopes$Facet == sf, , drop = FALSE]
        m_s <- match(ref_f_vals[[sf]], sl_sub$Level)
        if (anyNA(m_s)) stop("Unknown slope level in `reference_plan` for facet '", sf, "'.", call. = FALSE)
        ref_log_a <- ref_log_a + sl_sub$LogEstimate[m_s]
      }
      ref_alpha <- exp(ref_log_a)
    } else {
      ref_alpha <- rep(1.0, nrow(reference_plan))
    }
  }

  cum_list <- lapply(seq_len(n_sg), function(g) c(0.0, cumsum(object$step_mat[g, ])))
  ability_only <- identical(pr$slope_type, "ability_only")

  eval_curve <- function(theta_vec) {
    n_t <- length(theta_vec)
    acc <- numeric(n_t)
    sd_u <- sqrt(v_tot_testlet)
    q_use <- if (v_tot_testlet > 0) seq_along(gh$nodes) else 1L
    w_use <- if (v_tot_testlet > 0) gh$weights else 1.0
    for (j in seq_along(ref_w)) {
      cs <- cum_list[[ref_sg[j]]]
      sh <- ref_shifts[j]
      aj <- ref_alpha[j]
      cs_mat <- matrix(cs, nrow = n_t, ncol = K + 1L, byrow = TRUE)
      cell_acc <- numeric(n_t)
      for (qi in q_use) {
        u_off <- if (v_tot_testlet > 0) sd_u * gh$nodes[qi] else 0.0
        if (ability_only) {
          eta <- aj * (theta_vec + u_off) - sh
          logits <- outer(eta, k_seq) - cs_mat
        } else {
          eta <- (theta_vec + u_off) - sh
          logits <- aj * (outer(eta, k_seq) - cs_mat)
        }
        mx <- do.call(pmax, as.data.frame(logits))
        ex <- exp(logits - mx)
        cell_acc <- cell_acc + w_use[qi] * as.double((ex / rowSums(ex)) %*% s_vals)
      }
      acc <- acc + ref_w[j] * cell_acc
    }
    acc
  }

  z_lv <- stats::qnorm((1 + ci_level) / 2)
  plugin_f <- eval_curve(th_eap)
  post_f <- numeric(length(th_eap))
  for (qi in seq_along(gh$nodes)) {
    post_f <- post_f + gh$weights[qi] * eval_curve(th_eap + th_psd * gh$nodes[qi])
  }
  lo_f <- eval_curve(th_eap - z_lv * th_psd)
  hi_f <- eval_curve(th_eap + z_lv * th_psd)

  out <- data.frame(
    Person = persons,
    Estimate = post_f,
    PlugIn = plugin_f,
    Lower = pmin(lo_f, hi_f),
    Upper = pmax(lo_f, hi_f),
    stringsAsFactors = FALSE
  )
  if (!is.null(obs_count)) {
    out <- cbind(out["Person"], ObsCount = as.numeric(obs_count), out[setdiff(names(out), "Person")])
  }
  out
}

.testlet_fair_scores <- function(object, reference_plan = NULL, ci_level = 0.95, gh_order = 21L) {
  .testlet_fair_scores_eval(
    object = object,
    persons = object$prep$persons,
    th_eap = object$person$Estimate,
    th_psd = object$person$SD,
    obs_count = NULL,
    reference_plan = reference_plan,
    ci_level = ci_level,
    gh_order = gh_order
  )
}

#' Fit a 1-Stage or 2-Stage Hierarchical Random-Testlet MFRM (RSM, PCM, or GPCM)
#'
#' Estimates a many-facet Rating Scale (`"RSM"`), Partial Credit (`"PCM"`), or
#' Generalized Partial Credit (`"GPCM"`, alias `"GMFRM"`) model by marginal
#' maximum likelihood with one nested person-block random effect
#' (`testlet = "Rater"` or `"Task"`) or a two-stage hierarchical tree of random
#' effects (`testlet = c("Task", "Rater")`), using recursive Gauss-Hermite
#' quadrature in C++. See Cai, Yang and Hansen (2011) for related dimension
#' reduction. Supports individual `anchors`, `group_anchors`, and zero-margin
#' `facet_interactions`.
#'
#' @param data Data frame of ordinal ratings.
#' @param person Column name of examinee identifiers (default `"Person"`).
#' @seealso [check_mfrm_testlet_design()] for the observed replication at each stage.
#' @param testlet Character vector of length 1 (single block within person, e.g.
#'   `"Rater"` for within-performance halo or `"Task"` for essay dependence) or
#'   length 2 (nested two-stage hierarchy within person, e.g. `c("Task", "Rater")`).
#'   Columns named in `testlet` may also appear in `facets` as fixed main effects.
#' @param facets Optional character vector of fixed-effect facet column names.
#' @param score Column name of integer rubric scores (default `"Score"`).
#' @param model `"RSM"` (shared step thresholds), `"PCM"` (step thresholds
#'   varying across `step_facet`), or `"GPCM"` (alias `"GMFRM"`; adds
#'   geometric-mean-one discrimination slopes across `slope_facet`).
#' @param step_facet Facet column owning step thresholds when `model = "PCM"`
#'   (or optionally when `model = "GPCM"`).
#' @param slope_facet Character vector of one or more columns in `facets` whose
#'   levels receive geometric-mean-one discrimination slopes when `model = "GPCM"`.
#' @param slope_type `"full_predictor"` (default; scales the entire predictor
#'   and step thresholds) or `"ability_only"` (scales latent person and testlet
#'   abilities only).
#' @param rating_min,rating_max Optional integer lower and upper rubric bounds.
#' @param anchors Optional `data.frame(Facet, Level, Anchor)` fixing facet levels.
#' @param group_anchors Optional `data.frame(Facet, Level, Group, GroupValue)`
#'   imposing group-mean anchor constraints on fixed facets.
#' @param facet_interactions Optional length-2 character vector or list of
#'   length-2 character vectors naming fixed facet pairs for zero-margin
#'   interaction terms.
#' @param interaction_policy `"strict"` (default; requires every interaction cell
#'   to be observed) or `"observed_cells"` (constructs an orthogonal residual
#'   interaction basis on observed cells only).
#' @param weight Optional column name of nonnegative observation weights.
#' @param fixed_population_mean Optional fixed examinee ability mean.
#' @param fixed_person_variance Optional fixed examinee ability variance (`>= 0`).
#' @param fixed_testlet_variance Optional fixed testlet variance (scalar or
#'   length-2 vector for 2-stage testlets; `0` recovers ordinary MML).
#' @param quad_points Integer Gauss-Hermite order for person ability (default `31L`).
#' @param inner_quad_points Integer Gauss-Hermite order for Level-1 testlet
#'   integration (default `15L`).
#' @param leaf_quad_points Integer Gauss-Hermite order for Level-2 nested
#'   sub-testlet integration when `length(testlet) == 2L` (default `inner_quad_points`).
#' @param verify_quadrature Logical; when `TRUE` (default), re-evaluates the
#'   solution at different orders on active axes (242 at the 243-node limit).
#'   A positive likelihood gradient outside tolerance at zero can trigger
#'   re-estimation of a free person or testlet variance. Fixed values are retained.
#'   Also compares starts at zero and at larger variances on a common
#'   higher-order grid. This does not guarantee a global maximum.
#'   Both fit functions withhold inference and predictions if verification is off.
#' @param maxit Maximum `L-BFGS-B` iterations per start (default `300L`).
#' @param reltol Relative convergence tolerance (default `1e-8`).
#' @param missing `"omit"` (default) drops incomplete rows; `"error"` raises an
#'   error (`"fail"` is accepted as a deprecated alias).
#' @param on_unmatched_anchor `"error"` (default) rejects anchors for levels not
#'   observed in retained ratings; `"warn"` emits a warning and withholds inference.
#' @param repeated_ratings `"review"` (default) flags duplicate rating cells
#'   across `(person, testlet, facets)` for review; `"independent"` declares them
#'   independent repeat occasions.
#' @param include_fair The default keeps the FairM columns in
#'   the person table. Set to `FALSE` to defer scoring to `predict()`.
#' @return An S3 object of class `"mfrm_testlet"`. The summary distinguishes
#'   `Converged` from `InferenceReady` and reports `variance_intervals` for
#'   the requested confidence level and standard errors. See `readiness` for
#'   fit-level review reasons and `block_design` for observed replication.
#' @export
fit_mfrm_testlet <- function(data,
                             person = "Person",
                             testlet = NULL,
                             facets = NULL,
                             score = "Score",
                             model = c("RSM", "PCM", "GPCM"),
                             step_facet = NULL,
                             rating_min = NULL,
                             rating_max = NULL,
                             anchors = NULL,
                             weight = NULL,
                             fixed_population_mean = NULL,
                             fixed_person_variance = NULL,
                             fixed_testlet_variance = NULL,
                             quad_points = 31L,
                             inner_quad_points = 15L,
                             leaf_quad_points = inner_quad_points,
                             verify_quadrature = TRUE,
                             maxit = 300L,
                             reltol = 1e-8,
                             missing = c("omit", "error"),
                             on_unmatched_anchor = c("error", "warn"),
                             repeated_ratings = c("review", "independent"),
                             include_fair = TRUE,
                             slope_facet = NULL,
                             slope_type = c("full_predictor", "ability_only"),
                             group_anchors = NULL,
                             facet_interactions = NULL,
                             interaction_policy = c("strict", "observed_cells")) {
  .testlet_validate_controls(testlet, fixed_population_mean, fixed_person_variance,
                             fixed_testlet_variance, quad_points, inner_quad_points,
                             leaf_quad_points, verify_quadrature, maxit, reltol, include_fair)
  t0 <- proc.time()[[3L]]
  missing <- .mfrm_match_missing(missing, c("omit", "error"))
  on_unmatched_anchor <- match.arg(on_unmatched_anchor)
  repeated_ratings <- match.arg(repeated_ratings)
  prep <- .testlet_prepare_data(
    data = data, person = person, testlet = testlet, facets = facets,
    score = score, model = model, step_facet = step_facet,
    slope_facet = slope_facet, slope_type = slope_type,
    rating_min = rating_min, rating_max = rating_max,
    anchors = anchors, group_anchors = group_anchors,
    facet_interactions = facet_interactions,
    interaction_policy = interaction_policy,
    weight = weight, missing = missing,
    on_unmatched_anchor = on_unmatched_anchor,
    repeated_ratings = repeated_ratings
  )
  sol <- .testlet_solve(
    prep = prep,
    quad_points = quad_points,
    inner_quad_points = inner_quad_points,
    leaf_quad_points = leaf_quad_points,
    fixed_population_mean = fixed_population_mean,
    fixed_person_variance = fixed_person_variance,
    fixed_testlet_variance = fixed_testlet_variance,
    verify_quadrature = verify_quadrature,
    maxit = maxit,
    reltol = reltol
  )
  .testlet_format_output(prep, sol, elapsed_sec = proc.time()[[3L]] - t0, include_fair = include_fair)
}

#' Batch Testlet MML Calibration Across Replicate Score Matrices
#'
#' Reuses the encoded assignment across columns. With verification off, the
#' previous fit can supply starting values. Verified fits start independently.
#'
#' @inheritParams fit_mfrm_testlet
#' @param score_matrix Integer matrix with `nrow(data)` rows and one column per
#'   replicate dataset.
#' @param FUN Optional function applied to each fit, including failures.
#' @param return_fits Keep fits by default. Choose `FALSE` without `FUN`
#'   for a compact summary by replicate.
#' @param replicate_id Unique replicate IDs in column order.
#' @param on_error Choose `"record"` to retain all-invalid batches or callback
#'   errors with one status entry per replicate.
#' @return A list of fits or function results, or a compact data frame.
#' @export
mfrm_testlet_batch_fit <- function(data,
                                   score_matrix,
                                   person = "Person",
                                   testlet = NULL,
                                   facets = NULL,
                                   score = "Score",
                                   model = c("RSM", "PCM", "GPCM"),
                                   step_facet = NULL,
                                   rating_min = NULL,
                                   rating_max = NULL,
                                   anchors = NULL,
                                   fixed_population_mean = NULL,
                                   fixed_person_variance = NULL,
                                   fixed_testlet_variance = NULL,
                                   quad_points = 31L,
                                   inner_quad_points = 15L,
                                   leaf_quad_points = inner_quad_points,
                                   verify_quadrature = TRUE,
                                   maxit = 300L,
                                   reltol = 1e-8,
                                   on_unmatched_anchor = c("error", "warn"),
                                   repeated_ratings = c("review", "independent"),
                                   include_fair = TRUE,
                                   FUN = NULL, return_fits = TRUE,
                                   replicate_id = NULL, on_error = c("stop", "record"),
                                   slope_facet = NULL,
                                   slope_type = c("full_predictor", "ability_only"),
                                   group_anchors = NULL,
                                   facet_interactions = NULL,
                                   interaction_policy = c("strict", "observed_cells")) {
  .testlet_validate_controls(testlet, fixed_population_mean, fixed_person_variance,
                             fixed_testlet_variance, quad_points, inner_quad_points,
                             leaf_quad_points, verify_quadrature, maxit, reltol, include_fair)
  record <- match.arg(on_error) == "record"
  on_unmatched_anchor <- match.arg(on_unmatched_anchor)
  repeated_ratings <- match.arg(repeated_ratings)
  if (!is.matrix(score_matrix) || is.object(score_matrix) || !is.numeric(score_matrix) ||
      nrow(score_matrix) != nrow(data) || ncol(score_matrix) < 1L) {
    stop("`score_matrix` must be an integer/numeric matrix with `nrow(data)` rows and >= 1 column.",
         call. = FALSE)
  }
  n_rep <- ncol(score_matrix)
  .mfrm_batch_design(data, score_matrix, rating_min, rating_max)
  if (length(setdiff(c(person, facets, testlet), names(data))))
    stop("Missing testlet design column(s): ", paste(setdiff(c(person, facets, testlet), names(data)), collapse = ", "), call. = FALSE)
  keys <- .mfrm_batch_keys(n_rep, colnames(score_matrix), replicate_id, FUN, return_fits)
  valid <- vapply(seq_len(n_rep), function(i) {
    y <- score_matrix[, i]
    .testlet_valid_scores(y) && (is.null(rating_min) || all(round(y) >= rating_min)) &&
      (is.null(rating_max) || all(round(y) <= rating_max))
  }, logical(1))
  if (!any(valid) && !record)
    stop("No replicate has complete integer-valued scores inside the rubric. Use `on_error = 'record'` to retain failures.", call. = FALSE)
  d0 <- as.data.frame(data, stringsAsFactors = FALSE)
  if (any(valid)) {
    d0[[score]] <- score_matrix[, which(valid)[1L]]
    if (is.null(rating_min)) rating_min <- min(round(score_matrix[, valid, drop = FALSE]))
    if (is.null(rating_max)) rating_max <- max(round(score_matrix[, valid, drop = FALSE]))
  }
  prep_base <- if (any(valid)) .testlet_prepare_data(
    data = d0, person = person, testlet = testlet, facets = facets,
    score = score, model = model, step_facet = step_facet,
    slope_facet = slope_facet, slope_type = slope_type,
    rating_min = rating_min, rating_max = rating_max,
    anchors = anchors, group_anchors = group_anchors,
    facet_interactions = facet_interactions,
    interaction_policy = interaction_policy,
    missing = "error",
    on_unmatched_anchor = on_unmatched_anchor,
    repeated_ratings = repeated_ratings
  )

  fits <- vector("list", n_rep)
  warm_par <- NULL
  rule <- .testlet_rules()
  reduce <- function(f, i) .mfrm_batch_reduce(f, i, keys$id[i], FUN, return_fits, record)

  for (b in seq_len(n_rep)) {
    t0 <- proc.time()[[3L]]
    if (!valid[b]) {
      fit <- structure(
        list(converged = FALSE, error = "Invalid or out-of-range replicate score.",
             readiness = list(ready = FALSE, status = "review_required", reason_codes = "invalid_replicate_score")),
        class = "mfrm_testlet"
      )
      fits[[b]] <- reduce(fit, b)
      next
    }
    yb <- as.integer(round(score_matrix[prep_base$kept_rows, b]))
    prep_b <- prep_base
    prep_b$y0 <- yb - prep_base$rating_min
    prep_b$retained_data[[score]] <- yb
    prep_b$csr <- prep_base$pack_entries(prep_b$y0)
    unobs_b <- lapply(seq_len(prep_base$n_step_groups), function(g) {
      setdiff(0:prep_base$K, unique(prep_b$y0[prep_base$row_sg0 == (g - 1L)]))
    })
    names(unobs_b) <- prep_base$step_owners
    prep_b$unobserved_categories_by_group <- unobs_b
    prep_b$unobserved_step_category <- any(lengths(unobs_b) > 0L)

    sol_b <- tryCatch(
      .testlet_solve(
        prep = prep_b,
        quad_points = quad_points,
        inner_quad_points = inner_quad_points,
        leaf_quad_points = leaf_quad_points,
        fixed_population_mean = fixed_population_mean,
        fixed_person_variance = fixed_person_variance,
        fixed_testlet_variance = fixed_testlet_variance,
        verify_quadrature = verify_quadrature,
        maxit = maxit,
        reltol = reltol,
        warm_start = warm_par, rule = rule
      ),
      error = identity
    )
    if (inherits(sol_b, "error")) {
      fit <- structure(
        list(converged = FALSE, error = conditionMessage(sol_b),
             readiness = list(ready = FALSE, status = "review_required", reason_codes = "solver_error")),
        class = "mfrm_testlet"
      )
    } else {
      if (!verify_quadrature && isTRUE(sol_b$checks$OptimizerReady) &&
          !sol_b$checks$PersonVarianceBoundary) warm_par <- sol_b$par
      fit <- .testlet_format_output(prep_b, sol_b, elapsed_sec = proc.time()[[3L]] - t0,
                                    include_fair = include_fair)
    }
    fits[[b]] <- reduce(fit, b)
  }
  .mfrm_batch_collect(fits, keys$id, return_fits)
}

.mfrm_testlet_contrasts <- function(fit, contrasts, facet = "Criterion", study_id = NA_character_,
                                    level = 0.95, se_type = c("model", "sandwich"), response_id = NULL, tolerance = NULL) {
  fit <- .testlet_review_saved(fit)
  .mfrm_validate_interval_level(level)
  se_type <- match.arg(se_type)
  if (!is.character(study_id) || length(study_id) != 1L) {
    stop("Supply one character study identifier.", call. = FALSE)
  }
  if (!length(facet) || length(facet) != 1L || !facet %in% fit$prep$facets) {
    stop("Choose one fitted base facet.", call. = FALSE)
  }
  labels <- names(contrasts)
  if (!is.list(contrasts) || !length(contrasts) || is.null(labels) ||
      anyNA(labels) || any(!nzchar(trimws(labels))) || anyDuplicated(labels)) {
    stop("Supply a uniquely named list of contrasts.", call. = FALSE)
  }
  tab <- fit$facets[fit$facets$Facet == facet, , drop = FALSE]
  ids <- as.character(tab$Level)
  W <- matrix(0.0, length(labels), length(ids), dimnames = list(labels, ids))
  for (i in seq_along(labels)) {
    w <- contrasts[[i]]
    if (!is.numeric(w) || !is.null(dim(w)) || !length(w) || any(!is.finite(w)) ||
        is.null(names(w)) || anyDuplicated(names(w)) || !all(names(w) %in% ids) ||
        !any(w != 0) || abs(sum(w / max(abs(w)))) > 1e-10) {
      stop("Invalid weights for ", labels[i], ". Use named fitted levels and zero-sum weights.", call. = FALSE)
    }
    W[i, names(w)] <- w
  }
  V <- if (se_type == "sandwich") fit$covariance_sandwich[[facet]] else fit$covariance_model[[facet]]
  ready <- isTRUE(fit$readiness$ready) && is.matrix(V) && all(is.finite(V)) &&
    !anyDuplicated(ids) && !anyDuplicated(rownames(V)) && !anyDuplicated(colnames(V)) &&
    setequal(ids, rownames(V)) && setequal(ids, colnames(V))
  fixed <- ids[tab$Anchored]
  support <- lapply(seq_along(labels), function(i) ids[W[i, ] != 0])
  free_sup <- lapply(support, setdiff, fixed)
  Bf_c <- fit$prep$basis[[facet]]
  is_fixed <- vapply(seq_along(labels), function(i) {
    if (is.null(Bf_c) || ncol(Bf_c) == 0L) return(TRUE)
    all(abs(as.double(W[i, ids] %*% Bf_c[ids, , drop = FALSE])) < 1e-12)
  }, logical(1))
  locs <- stats::setNames(tab$Estimate, ids)
  est <- as.double(W %*% locs)
  cov_c <- matrix(NA_real_, length(labels), length(labels), dimnames = list(labels, labels))
  if (ready) {
    cov_c <- W %*% V[ids, ids, drop = FALSE] %*% t(W)
    cov_c[is_fixed, ] <- 0.0
    cov_c[, is_fixed] <- 0.0
  }
  var_c <- diag(cov_c)
  unmatched_anc <- "unmatched_anchor" %in% fit$readiness$reason_codes
  cross_sub <- if ("Subset" %in% names(tab)) {
    vapply(seq_along(labels), function(i) {
      length(free_sup[[i]]) > 0L && length(unique(tab$Subset[match(support[[i]], ids)])) > 1L
    }, logical(1))
  } else rep(FALSE, length(labels))
  not_ready_code <- if (!isTRUE(fit$readiness$ready)) {
    paste(c("inference_not_ready", fit$readiness$reason_codes), collapse = "/")
  } else ""
  status <- character(length(labels))
  for (i in seq_along(labels)) {
    if (!unmatched_anc && is_fixed[i] && is.finite(est[i])) {
      status[i] <- "fixed_by_design"
    } else if (cross_sub[i]) {
      status[i] <- "cross_subset_link_unverified"
    } else if (!isTRUE(fit$readiness$ready)) {
      status[i] <- not_ready_code
    } else if (ready && is.finite(var_c[i]) && var_c[i] > 0) {
      status[i] <- "provided"
    } else {
      status[i] <- "nonpositive_or_unavailable_variance"
    }
  }
  est[!status %in% c("provided", "fixed_by_design")] <- NA_real_
  se <- ifelse(status == "provided", sqrt(var_c), NA_real_)
  z <- stats::qnorm((1 + level) / 2)
  d <- fit$prep$retained_data
  p_col <- fit$prep$person_col
  if (!is.null(response_id)) {
    if (length(response_id) != 1L || !response_id %in% names(d) ||
        response_id %in% c(facet, fit$prep$score_col) || !is.atomic(d[[response_id]]) || !is.null(dim(d[[response_id]]))) {
      stop("response_id must name a retained-data column.", call. = FALSE)
    }
    resp_val <- d[[response_id]]
    blank_resp <- !is.na(resp_val) & !nzchar(trimws(as.character(resp_val)))
    if (any(blank_resp)) d[[response_id]][blank_resp] <- NA
  }
  keys <- unique(c(p_col, setdiff(fit$prep$facets, facet), response_id))
  paired <- repeated <- rep(NA_integer_, length(labels))
  if (all(c(keys, facet) %in% names(d))) {
    cells <- d[stats::complete.cases(d[c(keys, facet)]), c(keys, facet), drop = FALSE]
    if (nrow(cells) > 0L) {
      groups <- do.call(paste, lapply(cells[keys], function(x) match(x, unique(x))))
      used <- split(as.character(cells[[facet]]), groups)
      paired <- vapply(support, function(s) sum(vapply(used, function(x) all(s %in% x), logical(1))), integer(1))
      repeated <- vapply(support, function(s) sum(vapply(used, function(x)
        all(s %in% x) && anyDuplicated(x[x %in% s]) > 0L, logical(1))), integer(1))
    } else {
      paired <- repeated <- integer(length(labels))
    }
  }
  w_pos_rows <- if (!is.null(fit$prep$w_vec)) fit$prep$w_vec > 0 else rep(TRUE, nrow(d))
  shared_p <- vapply(seq_along(labels), function(i) {
    pos <- ids[W[i, ] > 0]; neg <- ids[W[i, ] < 0]
    length(intersect(unique(d[[p_col]][w_pos_rows & d[[facet]] %in% pos]),
                     unique(d[[p_col]][w_pos_rows & d[[facet]] %in% neg])))
  }, integer(1))
  shared_r <- if (is.null(response_id)) rep(NA_integer_, length(labels)) else {
    vapply(seq_along(labels), function(i) {
      w_row <- W[i, as.character(d[[facet]])]
      rows_i <- which(!is.na(w_row) & w_row != 0 & w_pos_rows)
      if (!length(rows_i)) return(0L)
      known_i <- rows_i[stats::complete.cases(d[rows_i, c(p_col, response_id), drop = FALSE])]
      if (length(known_i) < length(rows_i)) return(NA_integer_)
      r_code <- paste(match(d[[p_col]][known_i], unique(d[[p_col]][known_i])),
                      match(trimws(as.character(d[[response_id]][known_i])),
                            unique(trimws(as.character(d[[response_id]][known_i])))),
                      sep = ":")
      length(intersect(unique(r_code[w_row[known_i] > 0]),
                       unique(r_code[w_row[known_i] < 0])))
    }, integer(1))
  }

  est_df <- data.frame(
    Study = rep(as.character(study_id), length(labels)),
    Facet = facet,
    Contrast = labels,
    Estimate = est,
    SE = se,
    Lower = est - z * se,
    Upper = est + z * se,
    Level = level,
    Interval = paste(se_type, "Wald"),
    Unit = if (identical(fit$slope_type, "ability_only")) "response logit" else "logit",
    FacetSign = tab$Sign[1L],
    PositiveLocation = if (tab$Sign[1L] < 0) "harder / more severe" else "easier / more lenient",
    Status = status,
    MatchedBlocks = paired,
    MatchedWithRepeat = repeated,
    SharedPersons = shared_p,
    SharedResponses = shared_r,
    JMLInformativeSharedPersons = rep(NA_integer_, length(labels)),
    LinkBasis = ifelse(status == "fixed_by_design", "fixed constraints",
      if (any(fit$facets$Anchored %in% TRUE)) "testlet population model conditional on calibration anchors" else
      "testlet population model and observed rating design"),
    stringsAsFactors = FALSE
  )
  design_df <- data.frame(
    Study = study_id, Model = fit$model, Estimator = fit$method,
    InputRows = fit$prep$input_rows %||% NA_integer_, RetainedRows = fit$n_obs, Persons = fit$n_person,
    Subsets = if (!is.null(fit$connectivity$n_subsets)) fit$connectivity$n_subsets else 1L,
    ScoreMin = fit$rating_min, ScoreMax = fit$rating_max,
    StepFacet = fit$step_facet %||% "shared",
    CenteringScope = if (length(fixed) || (is.data.frame(fit$prep$group_anchors) && nrow(fit$prep$group_anchors) > 0L)) "anchored" else "facet",
    FacetNoncentered = length(fixed) > 0L || (is.data.frame(fit$prep$group_anchors) && nrow(fit$prep$group_anchors) > 0L),
    FixedLevels = length(fixed),
    GroupAnchorRows = if (is.data.frame(fit$prep$group_anchors)) as.integer(nrow(fit$prep$group_anchors)) else 0L,
    RaterLevels = if ("Rater" %in% fit$prep$facets) length(fit$prep$facet_levels$Rater) else NA_integer_,
    PopulationMode = paste0("testlet:", paste(fit$testlet, collapse = "->")),
    CalibrationVersion = as.character(utils::packageVersion("mfrmr")),
    CovarianceBasis = if (se_type == "sandwich") "person-clustered sandwich (testlet MML)" else "observed information (testlet MML)",
    ResponseIdentifier = response_id %||% NA_character_,
    BlockIdentifiers = paste(keys, collapse = ", "),
    stringsAsFactors = FALSE
  )
  exposure <- as.data.frame(table(factor(d[[facet]], levels = ids)), stringsAsFactors = FALSE)
  names(exposure) <- c("Level", "RetainedRows")
  structure(list(
    estimates = .mfrm_contrast_output(est_df, tolerance),
    weights = W,
    covariance = cov_c,
    design = design_df,
    facet_counts = lengths(fit$prep$facet_levels),
    exposure = exposure,
    overlap = NULL,
    steps = fit$steps,
    anchors = NULL
  ), class = c("mfrm_contrasts", "list"))
}

# Match the optimizer's search limit, including when displaying a saved fit.
.testlet_variance_cap <- 16
.testlet_at_cap <- function(x) x >= .testlet_variance_cap - 1e-5

# Earlier objects could report ready without verification or after comparing
# a capped rule to itself. Work on a copy, leaving the saved fit untouched.
.testlet_review_saved <- function(x) {
  if (!isTRUE(x$readiness$ready)) return(x)
  check <- x$checks
  verified <- isTRUE(check$QuadratureVerified) && isTRUE(check$QuadratureStable)
  # The first audited 0.4.4 build recorded the distinct at-limit check
  # before it had a version field. Older verified interior rules are usable.
  audited <- identical(check$QuadratureAuditVersion, 1L) ||
    (is.null(check$QuadratureAuditVersion) && !is.null(check$QuadratureAtLimit))
  orders <- x$eval_quadrature %||% x$quadrature
  active <- c(x$person_variance, x$testlet_variance) > 0
  interior <- is.null(check$QuadratureAuditVersion) && length(active) &&
    length(orders) >= length(active) && isTRUE(all(orders[seq_along(active)][active] < 243))
  if (verified && (audited || interior)) {
    pr <- x$prep
    if (isTRUE(pr$within_person_rank_checked)) return(x)
    # Recheck the original retained assignments in pre-fix objects.
    reason <- "saved_design_requires_refit"
    d <- pr$retained_data
    if (length(pr$person_col) && all(c(pr$person_col, pr$facets) %in% names(d)) &&
        length(pr$w_vec) == nrow(d) && nrow(d) == x$n_obs &&
        all(pr$facets %in% names(pr$basis))) {
      if (!length(pr$facets)) return(x)
      X <- do.call(cbind, lapply(pr$facets, function(f) {
        B <- pr$basis[[f]]
        B[match(d[[f]], rownames(B)), , drop = FALSE]
      }))
      if (!anyNA(X)) {
        if (!.testlet_population_linked(X, d[[pr$person_col]], pr$w_vec)) return(x)
        reason <- "population_assumption_linked"
      }
    }
  } else {
    reason <- "saved_quadrature_requires_refit"
    x$checks$NumericalReady <- FALSE
    x$checks$QuadratureStable <- NA
    x$checks$QuadratureVerified <- isTRUE(check$QuadratureVerified)
  }
  x$readiness <- list(ready = FALSE, status = "review_required",
                      reason_codes = reason)
  x$eap_reliability <- NA_real_
  for (key in c("facets", "interactions", "steps", "slopes", "variance_components")) {
    if (!is.data.frame(x[[key]])) next
    for (nm in intersect(names(x[[key]]), c("ModelSE", "SandwichSE", "LogModelSE", "LogSandwichSE", "z", "pValue")))
      x[[key]][[nm]][] <- NA_real_
  }
  for (nm in intersect(names(x$person), c("Estimate", "SD", "Lower", "Upper",
                                         "FairM", "FairLower", "FairUpper")))
    x$person[[nm]][] <- NA_real_
  x
}

.testlet_variance_intervals <- function(fit, level, se_type) {
  ci <- confint.mfrm_testlet(fit, "variance", level = level, se_type = se_type)
  ci[ci$Component != "PopulationMean", , drop = FALSE]
}

.testlet_print_intervals <- function(ci, digits = 3L) {
  cat(sprintf("%g%% %s intervals for variances (logits^2)\n",
              100 * ci$ConfidenceLevel[1L], ci$SEType[1L]))
  cols <- c("Component", "Estimate", "SE", "Lower", "Upper", "Status")
  print(.testlet_round_df(ci[cols], digits), row.names = FALSE)
}

.testlet_design_advice <- function(readiness) {
  if ("population_assumption_linked" %in% readiness$reason_codes)
    return(paste("Some facet differences rely on population assumptions.",
                 "Check shared persons and whether anchors link all relevant panels."))
  if ("saved_design_requires_refit" %in% readiness$reason_codes)
    return("The saved fit lacks the assignments needed to verify facet differences. Refit with the original ratings.")
  NULL
}

.testlet_print_review <- function(readiness) {
  if (length(readiness$reason_codes))
    cat("Review:", paste(readiness$reason_codes, collapse = ", "), "\n")
  advice <- .testlet_design_advice(readiness)
  if (length(advice)) cat(strwrap(advice), sep = "\n")
}

.testlet_round_df <- function(df, digits = 3L) {
  if (!is.data.frame(df) || !nrow(df)) return(df)
  num_c <- vapply(df, is.numeric, logical(1))
  df[num_c] <- lapply(df[num_c], round, digits = digits)
  df
}

#' @export
print.mfrm_testlet <- function(x, digits = 3L, ...) {
  x <- .testlet_review_saved(x)
  if (!is.null(x$error)) {
    cat(sprintf("Random-Testlet MFRM (`mfrm_testlet`) [failed: %s]\n", x$error))
    return(invisible(x))
  }
  t_lbl <- paste(x$testlet, collapse = " -> ")
  cat(sprintf("Random-Testlet MFRM (`mfrm_testlet` | Model: %s | Hierarchy: Person -> %s)\n",
              x$model, t_lbl))
  if (identical(x$model, "GPCM") && length(x$slope_facet) > 0L) {
    cat(sprintf("  Slopes: %s (%s) | Steps: %s\n",
                paste(x$slope_facet, collapse = ", "),
                x$slope_type %||% "full_predictor",
                x$step_facet %||% "Common"))
  }
  cat(sprintf("  Data: %.0f ratings | %d persons | %d categories (%d..%d) | Quadrature: (%s)\n",
              x$n_obs, x$n_person, x$rating_max - x$rating_min + 1L,
              x$rating_min, x$rating_max,
              paste(stats::na.omit(x$quadrature), collapse = ", ")))
  cat(sprintf("  Fit : MML logLik = %.*f | AIC = %.*f | BIC = %.*f | EAP rel = %.*f | Converged = %s | Ready = %s\n",
              digits, x$loglik, digits, x$aic, digits, x$bic,
              digits, x$eap_reliability %||% NA_real_, x$converged, x$readiness$ready))
  .testlet_print_review(x$readiness)
  .testlet_print_minimum(.testlet_stages(x))
  tab <- x$variance_components
  tab$Status <- confint.mfrm_testlet(x, "variance")$Status
  print(.testlet_round_df(tab, digits = digits), row.names = FALSE)
  invisible(x)
}

#' @export
summary.mfrm_testlet <- function(object, level = 0.95, se_type = c("model", "sandwich"), ...,
                                 facet_contrasts = NULL, contrast_facet = "Rater",
                                 response_id = NULL, conf.level = NULL, tolerance = NULL) {
  object <- .testlet_review_saved(object)
  rlang::check_dots_empty()
  if (missing(contrast_facet)) .mfrm_contrast_target(object, facet_contrasts, "contrast_facet")
  level <- .mfrm_resolve_level(level, conf.level, "conf.level",
    level_supplied = !missing(level), alias_supplied = !missing(conf.level) && !is.null(conf.level))
  .mfrm_validate_interval_level(level)
  se_type <- match.arg(se_type)
  if (!is.null(object$error)) {
    return(structure(list(overview = data.frame(Converged = FALSE, InferenceReady = FALSE),
                          error = object$error, readiness = object$readiness),
                     class = "summary.mfrm_testlet"))
  }
  out <- structure(
    list(
      overview = data.frame(
        Model = object$model,
        Testlet = paste(object$testlet, collapse = " -> "),
        N = object$n_obs,
        Persons = object$n_person,
        FreeParams = object$n_free_par,
        LogLik = object$loglik,
        AIC = object$aic,
        BIC = object$bic,
        EAPReliability = object$eap_reliability,
        Converged = object$converged,
        InferenceReady = object$readiness$ready,
        QuadratureVerified = object$checks$QuadratureVerified,
        QuadratureStable = if (isTRUE(object$checks$QuadratureVerified)) object$checks$QuadratureStable else NA,
        stringsAsFactors = FALSE
      ),
      block_design = .testlet_stages(object),
      variance_components = object$variance_components,
      facets = confint.mfrm_testlet(object, parm = "facets", level = level, se_type = se_type),
      interactions = if (!is.null(object$interactions)) confint.mfrm_testlet(object, parm = "interactions", level = level, se_type = se_type) else NULL,
      steps = object$steps,
      slopes = if (!is.null(object$slopes)) confint.mfrm_testlet(object, parm = "slopes", level = level, se_type = se_type) else NULL,
      checks = object$checks,
      readiness = object$readiness,
      variance_intervals = .testlet_variance_intervals(object, level, se_type)
    ),
    class = "summary.mfrm_testlet"
  )
  if (!is.null(tolerance) && is.null(facet_contrasts)) stop("Supply facet_contrasts with tolerance.", call. = FALSE)
  if (!is.null(facet_contrasts))
    out$contrasts <- mfrm_contrasts(object, facet_contrasts, contrast_facet, level = level,
                                    se_type = se_type, response_id = response_id, tolerance = tolerance)
  out
}

#' @export
print.summary.mfrm_testlet <- function(x, digits = 3L, ...) {
  print(.testlet_round_df(x$overview, digits = digits), row.names = FALSE)
  .testlet_print_review(x$readiness)
  if (!is.null(x$error)) {
    cat(x$error, "\n")
    return(invisible(x))
  }
  if (!is.null(x$block_design)) {
    cat("\nWithin-person blocks by stage:\n")
    print(x$block_design, row.names = FALSE)
    .testlet_print_minimum(x$block_design)
  }
  cat("\nVariance components:\n")
  if (is.null(x$variance_intervals)) {
    print(.testlet_round_df(x$variance_components, digits = digits), row.names = FALSE)
  } else {
    cat(sprintf("Population mean: %.*f logits\n", digits, x$variance_components$Estimate[1L]))
    .testlet_print_intervals(x$variance_intervals, digits)
  }
  if (nrow(x$facets) > 0L) {
    cat("\nFixed facets:\n")
    print(.testlet_round_df(x$facets, digits = digits), row.names = FALSE)
  }
  if (!is.null(x$slopes) && nrow(x$slopes) > 0L) {
    cat("\nDiscrimination slopes:\n")
    print(.testlet_round_df(x$slopes, digits = digits), row.names = FALSE)
  }
  if (!is.null(x$interactions) && nrow(x$interactions) > 0L) {
    cat("\nFacet interactions:\n")
    print(.testlet_round_df(x$interactions, digits = digits), row.names = FALSE)
  }
  if (!is.null(x$contrasts)) print(x$contrasts, digits = digits)
  invisible(x)
}

.testlet_require_fit <- function(x) {
  if (!is.null(x$error))
    stop(errorCondition(paste0("No testlet estimates for this replicate. ", x$error,
      " Inspect summary() for the reason."), class = "mfrm_failed_replicate"))
}

#' @export
coef.mfrm_testlet <- function(object, type = c("all", "facets", "steps", "variance", "person", "slopes", "interactions"), ...) {
  object <- .testlet_review_saved(object)
  rlang::check_dots_empty()
  .testlet_require_fit(object)
  type <- match.arg(type)
  f_vec <- if (nrow(object$facets)) {
    stats::setNames(object$facets$Estimate, paste0(object$facets$Facet, ":", object$facets$Level))
  } else numeric(0)
  s_vec <- stats::setNames(object$steps$Estimate, paste0(object$steps$ScaleLevel, ":", object$steps$Step))
  v_vec <- stats::setNames(object$variance_components$Estimate, object$variance_components$Component)
  p_vec <- stats::setNames(object$person$Estimate, paste0("Person:", object$person$Person))
  sl_vec <- if (is.data.frame(object$slopes) && nrow(object$slopes)) {
    stats::setNames(object$slopes$Estimate, paste0("Slope:", object$slopes$Facet, ":", object$slopes$Level))
  } else numeric(0)
  in_vec <- if (is.data.frame(object$interactions) && nrow(object$interactions)) {
    stats::setNames(object$interactions$Estimate, paste0("Interaction:", object$interactions$Interaction, ":", object$interactions$Cell))
  } else numeric(0)
  result <- switch(
    type,
    facets = f_vec,
    steps = s_vec,
    variance = v_vec,
    person = p_vec,
    slopes = sl_vec,
    interactions = in_vec,
    all = c(f_vec, s_vec, sl_vec, in_vec, v_vec)
  )
  .mfrm_check_parameter_names(names(result))
  result
}

#' @export
vcov.mfrm_testlet <- function(object, facet = NULL, se_type = c("model", "sandwich"), ...) {
  object <- .testlet_review_saved(object)
  rlang::check_dots_empty()
  se_type <- match.arg(se_type)
  if (!isTRUE(object$readiness$ready)) {
    stop("Covariance matrix is unavailable. ", .testlet_design_advice(object$readiness) %||%
           "Inspect the readiness checks in summary(object).", call. = FALSE)
  }
  if (is.null(facet)) {
    return(if (se_type == "sandwich") object$vcov_free_sandwich else object$vcov_free_model)
  }
  if (!is.character(facet) || length(facet) != 1L || !facet %in% names(object$covariance_model)) {
    stop("`facet` must name one of the fitted fixed facets.", call. = FALSE)
  }
  if (se_type == "sandwich") object$covariance_sandwich[[facet]] else object$covariance_model[[facet]]
}

#' @export
confint.mfrm_testlet <- function(object, parm = c("facets", "variance", "steps", "slopes", "interactions"),
                                 level = 0.95, se_type = c("model", "sandwich"), ...) {
  object <- .testlet_review_saved(object)
  rlang::check_dots_empty()
  if (!is.null(object$error)) stop(object$error, call. = FALSE)
  parm <- match.arg(parm)
  .mfrm_validate_interval_level(level)
  se_type <- match.arg(se_type)
  z <- stats::qnorm((1 + level) / 2)
  if (parm == "facets") {
    tb <- object$facets
    se <- if (se_type == "sandwich") tb$SandwichSE else tb$ModelSE
    return(data.frame(
      Facet = tb$Facet, Level = tb$Level, Estimate = tb$Estimate, SE = se,
      Lower = tb$Estimate - z * se, Upper = tb$Estimate + z * se,
      ConfidenceLevel = level, SEType = se_type, stringsAsFactors = FALSE
    ))
  }
  if (parm == "slopes") {
    tb <- object$slopes
    if (is.null(tb) || !nrow(tb)) {
      stop("Slope intervals apply only to GPCM testlet fits.", call. = FALSE)
    }
    se <- if (se_type == "sandwich") tb$SandwichSE else tb$ModelSE
    log_se <- if (se_type == "sandwich") tb$LogSandwichSE else tb$LogModelSE
    return(data.frame(
      Facet = tb$Facet, Level = tb$Level, LogEstimate = tb$LogEstimate,
      Estimate = tb$Estimate, SE = se,
      Lower = exp(tb$LogEstimate - z * log_se),
      Upper = exp(tb$LogEstimate + z * log_se),
      ConfidenceLevel = level, SEType = se_type, stringsAsFactors = FALSE
    ))
  }
  if (parm == "interactions") {
    tb <- object$interactions
    if (is.null(tb) || !nrow(tb)) {
      stop("Interaction intervals require a testlet fit with `facet_interactions`.", call. = FALSE)
    }
    se <- if (se_type == "sandwich") tb$SandwichSE else tb$ModelSE
    return(data.frame(
      Interaction = tb$Interaction, FacetA = tb$FacetA, LevelA = tb$LevelA,
      FacetB = tb$FacetB, LevelB = tb$LevelB, Estimate = tb$Estimate, SE = se,
      Lower = tb$Estimate - z * se, Upper = tb$Estimate + z * se,
      ConfidenceLevel = level, SEType = se_type, stringsAsFactors = FALSE
    ))
  }
  if (parm == "variance") {
    tb <- object$variance_components
    se <- if (se_type == "sandwich") tb$SandwichSE else tb$ModelSE
    fields <- c("fixed_population_mean", "fixed_person_variance",
                "fixed_testlet1_variance", "fixed_testlet2_variance")
    fixed <- vapply(fields[seq_len(nrow(tb))], function(k) isTRUE(object$fixed_spec[[k]]),
                    logical(1), USE.NAMES = FALSE)
    variance <- tb$Component != "PopulationMean"
    upper <- variance & !fixed & is.finite(tb$Estimate) & .testlet_at_cap(tb$Estimate)
    lo <- tb$Estimate - z * se
    lo[variance] <- pmax(0, lo[variance])
    hi <- tb$Estimate + z * se
    status <- ifelse(is.finite(lo) & is.finite(hi), "Estimated", "Interval unavailable")
    if (!isTRUE(object$readiness$ready)) status[] <- "Inference withheld"
    status[tb$AtBoundary] <- "Variance boundary"
    status[upper] <- "Search upper bound"
    status[fixed] <- "Fixed by constraint"
    available <- status == "Estimated"
    se[!available] <- lo[!available] <- hi[!available] <- NA_real_
    return(data.frame(
      Component = tb$Component, Estimate = tb$Estimate, SE = se,
      Lower = lo, Upper = hi,
      AtBoundary = tb$AtBoundary, ConfidenceLevel = level, SEType = se_type,
      Fixed = fixed, AtUpperBound = upper, Interval = available, Status = status,
      stringsAsFactors = FALSE
    ))
  }
  tb <- object$steps
  se <- if (se_type == "sandwich") tb$SandwichSE else tb$ModelSE
  data.frame(
    ScaleLevel = tb$ScaleLevel, Step = tb$Step, Estimate = tb$Estimate, SE = se,
    Lower = tb$Estimate - z * se, Upper = tb$Estimate + z * se,
    ConfidenceLevel = level, SEType = se_type, stringsAsFactors = FALSE
  )
}

#' @export
logLik.mfrm_testlet <- function(object, ...) {
  .testlet_require_fit(object)
  val <- object$loglik
  attr(val, "df") <- object$n_free_par
  attr(val, "nobs") <- object$n_person
  class(val) <- "logLik"
  val
}

#' @export
AIC.mfrm_testlet <- function(object, ..., k = 2) {
  if (!is.numeric(k) || length(k) != 1L || !is.finite(k))
    stop("k must be a finite numeric penalty.", call. = FALSE)
  .mfrm_information_criteria(c(list(object), list(...)), match.call(expand.dots = FALSE), "AIC", k)
}

#' @export
BIC.mfrm_testlet <- function(object, ...) {
  .mfrm_information_criteria(c(list(object), list(...)), match.call(expand.dots = FALSE), "BIC")
}

#' @export
nobs.mfrm_testlet <- function(object, ...) {
  .testlet_require_fit(object)
  object$n_obs
}

#' @export
as.data.frame.mfrm_testlet <- function(x, row.names = NULL, optional = FALSE,
                                       component = c("facets", "variance", "person", "steps", "slopes", "interactions"), ...) {
  if (...length()) .mfrm_unused_arguments("as.data.frame()", ...names(), "Use `component` to select a table.")
  .testlet_require_fit(x)
  x <- .testlet_review_saved(x)
  component <- match.arg(component)
  out <- switch(
    component,
    facets = x$facets,
    variance = x$variance_components,
    person = x$person,
    steps = x$steps,
    slopes = if (!is.null(x$slopes)) x$slopes else stop("This testlet fit has no slope table (`model = 'GPCM'` required).", call. = FALSE),
    interactions = if (!is.null(x$interactions)) x$interactions else stop("This testlet fit has no interaction table (`facet_interactions` required).", call. = FALSE)
  )
  if (!is.null(row.names)) rownames(out) <- row.names
  out
}

# Sort the retained records as a multiset, keeping repeated ratings and weights.
.testlet_comparison_rows <- function(fit, ids) {
  hierarchical <- inherits(fit, "mfrm_testlet")
  enc <- if (hierarchical) fit$prep else fit$encoding
  d <- enc$retained_data
  if (!all(c(enc$person_col, enc$score_col, ids) %in% names(d)))
    stop("Cannot verify the retained rating rows and block IDs for this comparison.", call. = FALSE)
  w <- if (hierarchical) enc$w_vec else enc$weight
  keep <- which(w > 0)
  cols <- c(list(as.character(d[[enc$person_col]])), lapply(d[ids], as.character),
            list(as.double(d[[enc$score_col]]), as.double(w)))
  if (hierarchical) {
    lower <- rep(fit$rating_min, nrow(d))
    upper <- rep(fit$rating_max, nrow(d))
  } else {
    lower <- enc$rating_min + enc$step_cat_min[enc$step_group0 + 1L]
    upper <- enc$rating_min + enc$step_cat_max[enc$step_group0 + 1L]
  }
  cols <- lapply(c(cols, list(as.double(lower), as.double(upper))), function(x) unname(x[keep]))
  i <- do.call(order, unname(cols))
  lapply(cols, `[`, i)
}

#' @export
anova.mfrm_testlet <- function(object, ..., nested = TRUE) {
  fits <- c(list(object), list(...))
  exprs <- c(list(substitute(object)), as.list(substitute(list(...)))[-1L])
  .testlet_compare_models(fits, vapply(exprs, deparse1, character(1)), nested)
}

.testlet_compare_models <- function(fits, labels, nested) {
  if (length(fits) < 2L) {
    stop("Supply at least two `mfrm_testlet` (or MML `mfrm_fit`) calibrations to `anova()`.", call. = FALSE)
  }
  ok_cls <- vapply(fits, function(f) {
    inherits(f, "mfrm_testlet") || (inherits(f, "mfrm_fit") && identical(f$method, "MML"))
  }, logical(1))
  if (!all(ok_cls)) {
    stop("`anova.mfrm_testlet()` compares `mfrm_testlet` calibrations (and marginal `mfrm_fit` MML calibrations on the same ratings).",
         call. = FALSE)
  }
  if (!is.logical(nested) || length(nested) != 1L || is.na(nested))
    stop("`nested` must be TRUE or FALSE.", call. = FALSE)
  for (f in fits) if (inherits(f, "mfrm_testlet")) .testlet_require_fit(f)
  ids <- unique(unlist(lapply(fits, function(f)
    if (inherits(f, "mfrm_testlet")) c(f$prep$facets, f$testlet) else f$encoding$base_facets)))
  ref <- .testlet_comparison_rows(fits[[1L]], ids)
  for (f in fits[-1L]) {
    if (!identical(.testlet_comparison_rows(f, ids), ref))
      stop("Models in `anova()` were not fitted to the same retained rating observations, weights, IDs or category range.",
           call. = FALSE)
  }
  ll_v <- vapply(fits, function(f) as.double(stats::logLik(f)), numeric(1))
  df_v <- vapply(fits, function(f) as.integer(attr(stats::logLik(f), "df", exact = TRUE)), integer(1))
  aic_v <- vapply(fits, stats::AIC, numeric(1))
  bic_v <- vapply(fits, stats::BIC, numeric(1))
  rdy_v <- vapply(fits, function(f) {
    if (inherits(f, "mfrm_testlet")) isTRUE(.testlet_review_saved(f)$readiness$ready) else isTRUE(.mfrm_readiness(f)$ready)
  }, logical(1))
  desc_v <- vapply(fits, function(f) {
    if (inherits(f, "mfrm_testlet")) {
      paste0(f$model, " [Person -> ", paste(f$testlet, collapse = " -> "), "]")
    } else {
      paste0(f$model, " [additive MML]")
    }
  }, character(1))

  d_df <- c(NA_integer_, diff(df_v))
  lr_v <- c(NA_real_, 2 * diff(ll_v))
  pv_v <- rep(NA_real_, length(fits))
  note_v <- rep("", length(fits))
  for (k in seq_along(fits)[-1L]) {
    a <- fits[[k - 1L]]
    b <- fits[[k]]
    int_a <- names(a$prep$interaction_meta) %||% character(0)
    int_b <- names(b$prep$interaction_meta) %||% character(0)
    nested_int <- all(int_a %in% int_b) &&
      (!length(int_a) || identical(a$prep$interaction_policy, b$prep$interaction_policy))
    nested_model <- inherits(a, "mfrm_testlet") && inherits(b, "mfrm_testlet") && (
      (a$model == "RSM" && b$model %in% c("RSM", "PCM", "GPCM")) ||
      (a$model == "PCM" && b$model %in% c("PCM", "GPCM") && identical(a$step_facet, b$step_facet)) ||
      (a$model == "GPCM" && b$model == "GPCM" &&
         identical(a$slope_type, b$slope_type) &&
         (is.null(a$step_facet) || identical(a$step_facet, b$step_facet)) &&
         all((a$slope_facet %||% character(0)) %in% (b$slope_facet %||% character(0))))
    )
    same_structure <- inherits(a, "mfrm_testlet") && inherits(b, "mfrm_testlet") &&
      identical(a$testlet, b$testlet) && identical(a$prep$facets, b$prep$facets) &&
      identical(a$prep$anchor_map, b$prep$anchor_map) &&
      isTRUE(all.equal(a$prep$group_anchors, b$prep$group_anchors, check.attributes = FALSE, tolerance = 1e-12)) &&
      nested_int && nested_model
    if (!isTRUE(nested)) {
      note_v[k] <- "not_requested"
    } else if (!rdy_v[k - 1L] || !rdy_v[k]) {
      note_v[k] <- "inference_not_ready"
    } else if (!same_structure || is.null(a$fixed_spec) || is.null(b$fixed_spec)) {
      note_v[k] <- "nesting_not_verified"
    } else {
      va <- a$variance_components
      vb <- b$variance_components
      fixed_a <- unname(unlist(a$fixed_spec))[seq_len(nrow(va))]
      fixed_b <- unname(unlist(b$fixed_spec))[seq_len(nrow(vb))]
      if (any(fixed_b & !fixed_a) || !identical(va$Estimate[fixed_b], vb$Estimate[fixed_b])) {
        note_v[k] <- "nonnested_constraints"
      } else if (any(fixed_a & !fixed_b & va$Component != "PopulationMean" & va$Estimate == 0)) {
        note_v[k] <- "variance_boundary_self_liang_1987"
      } else if (any(va$AtBoundary & !fixed_a) || any(vb$AtBoundary & !fixed_b)) {
        note_v[k] <- "estimated_variance_at_boundary"
      } else if (d_df[k] > 0L && is.finite(lr_v[k]) && lr_v[k] >= -1e-6) {
        pv_v[k] <- stats::pchisq(max(0, lr_v[k]), df = d_df[k], lower.tail = FALSE)
        note_v[k] <- "interior_chi_square"
      } else {
        note_v[k] <- "nonnested_or_nonincreasing_df"
      }
    }
  }
  data.frame(
    Call = labels,
    Specification = desc_v,
    InferenceReady = rdy_v,
    FreeParams = df_v,
    LogLik = ll_v,
    AIC = aic_v,
    BIC = bic_v,
    Df = d_df,
    LRStat = lr_v,
    PValue = pv_v,
    LRTBasis = note_v,
    stringsAsFactors = FALSE
  )
}

# Calibration verifies only the observed panels. A new, longer panel can
# concentrate an examinee's posterior between the frozen Hermite nodes.
.testlet_prediction_integral <- function(evaluate, orders, active) {
  gh <- .testlet_rules()
  rule <- function(n) {
    if (n == 0L) return(list(nodes = 0, weights = 1))
    gh(n)
  }
  # Independently check the outer rule by midpoint integration in standard
  # normal coordinates. Halve spacing and expand both tails on refinement.
  ability_rule <- function(stage) {
    h <- 2^(-3L - stage)
    limit <- 12 + 2 * stage
    z <- seq(-limit + h/2, limit - h/2, by = h)
    list(nodes = z, weights = h * stats::dnorm(z))
  }
  orders[!active] <- 0L
  grid <- lapply(orders, rule)
  base <- evaluate(grid)
  axes <- which(active)
  stage <- 0L
  agrees <- function(x, y) {
    delta <- c(abs(x$person_loglik - y$person_loglik),
               abs(x$person_eap - y$person_eap), abs(x$person_psd - y$person_psd))
    all(is.finite(delta) & delta < 1e-6)
  }
  repeat {
    # Increase only axes with evidence of error. Also check them jointly
    # to detect interactions, without relying on cancellation across axes.
    finer <- orders
    candidate <- grid
    if (active[1L]) candidate[[1L]] <- ability_rule(stage)
    for (i in setdiff(axes, 1L)) {
      n <- orders[i]
      finer[i] <- if (n == 243L) 242L else min(243L, 2L * n + 1L)
      candidate[[i]] <- rule(finer[i])
    }
    refine <- rep(FALSE, length(grid))
    for (i in axes) {
      probe <- grid
      probe[[i]] <- candidate[[i]]
      refine[i] <- !agrees(base, evaluate(probe))
    }
    if (!any(refine)) {
      if (length(axes) <= 1L || agrees(base, evaluate(candidate))) return(base)
      refine[axes] <- TRUE
    }
    # At the block cap 242 is only a cross-check. Never step backwards.
    refine[-1L] <- refine[-1L] & orders[-1L] != 243L
    if (!any(refine) || (refine[1L] && stage == 4L))
      stop("Prediction quadrature did not stabilize for these ratings; predictions are withheld.",
           call. = FALSE)
    if (refine[1L]) stage <- stage + 1L
    grid[refine] <- candidate[refine]
    orders[refine] <- finer[refine]
    base <- evaluate(grid)
  }
}

.testlet_eval_frozen_df <- function(object, df_sub, w_sub = NULL, persons_order = NULL) {
  pr <- object$prep
  yv <- as.integer(round(as.numeric(df_sub[[pr$score_col]])))
  if (anyNA(yv) || any(yv < pr$rating_min | yv > pr$rating_max)) {
    stop("Scores fall outside the calibrated category bounds.", call. = FALSE)
  }
  if (is.null(w_sub)) {
    w_sub <- if (!is.null(pr$weight_col) && pr$weight_col %in% names(df_sub)) {
      as.double(df_sub[[pr$weight_col]])
    } else {
      rep(1.0, nrow(df_sub))
    }
  }
  if (any(!is.finite(w_sub) | w_sub <= 0)) {
    stop("Observation weights in prediction data must be finite and positive.", call. = FALSE)
  }
  row_off <- numeric(nrow(df_sub))
  for (f in pr$facets) {
    sub_f <- object$facets[object$facets$Facet == f, , drop = FALSE]
    mf <- match(df_sub[[f]], sub_f$Level)
    if (anyNA(mf)) stop("`newdata` contains uncalibrated level(s) in facet '", f, "'.", call. = FALSE)
    row_off <- row_off + sub_f$Estimate[mf]
  }
  if (length(pr$interaction_meta) > 0L) {
    for (im in pr$interaction_meta) {
      c_lab <- paste(df_sub[[im$facet_a]], df_sub[[im$facet_b]], sep = ":")
      m_c <- match(c_lab, im$cell_levels)
      if (anyNA(m_c)) stop("`newdata` contains uncalibrated interaction cell(s) in '", im$name, "'.", call. = FALSE)
      if (identical(im$policy, "observed_cells") && any(!im$observed_cells[m_c])) {
        stop("`newdata` contains unobserved interaction cell(s) in '", im$name, "' under interaction_policy = 'observed_cells'.", call. = FALSE)
      }
      int_sub <- object$interactions[object$interactions$Interaction == im$name, , drop = FALSE]
      row_off <- row_off + int_sub$Estimate[match(c_lab, int_sub$Cell)]
    }
  }
  row_sg0 <- if (!is.null(pr$step_facet)) {
    ms <- match(df_sub[[pr$step_facet]], pr$step_owners)
    if (anyNA(ms)) stop("`newdata` contains unknown step_facet level(s).", call. = FALSE)
    ms - 1L
  } else rep.int(0L, nrow(df_sub))

  is_gpcm <- identical(pr$model, "GPCM") && length(pr$slope_facet) > 0L
  row_log_a <- numeric(nrow(df_sub))
  if (is_gpcm) {
    for (sf in pr$slope_facet) {
      sl_sub <- object$slopes[object$slopes$Facet == sf, , drop = FALSE]
      msl <- match(df_sub[[sf]], sl_sub$Level)
      if (anyNA(msl)) stop("`newdata` contains uncalibrated slope level(s) in facet '", sf, "'.", call. = FALSE)
      row_log_a <- row_log_a + sl_sub$LogEstimate[msl]
    }
  }

  u_p <- if (is.null(persons_order)) unique(df_sub[[pr$person_col]]) else persons_order
  key_d <- if (is_gpcm) paste(row_off, row_sg0, row_log_a, sep = ":") else paste(row_off, row_sg0, sep = ":")
  u_d <- unique(key_d)
  d0 <- match(key_d, u_d) - 1L
  f_idx <- match(u_d, key_d)
  X_zero <- matrix(0.0, nrow = length(u_d), ncol = 0L)
  off_u <- row_off[f_idx]
  sg_u <- as.integer(row_sg0[f_idx])
  slope_X_u <- if (is_gpcm) matrix(as.double(row_log_a[f_idx]), ncol = 1L) else matrix(0.0, nrow = length(u_d), ncol = 0L)
  slope_par_u <- if (is_gpcm) 1.0 else numeric(0)
  ability_only <- identical(pr$slope_type, "ability_only")

  p_idx <- match(df_sub[[pr$person_col]], u_p)
  by_p <- lapply(seq_along(u_p), function(pi) which(p_idx == pi))
  p_t1_c <- integer(length(u_p))
  t1_t2_c <- list()
  sub_rows <- list()
  for (pi in seq_along(u_p)) {
    pr_i <- by_p[[pi]]
    t1_v <- df_sub[[pr$testlet_cols[1L]]][pr_i]
    ut1 <- unique(t1_v)
    p_t1_c[pi] <- length(ut1)
    for (tv1 in ut1) {
      tr_i <- pr_i[t1_v == tv1]
      if (pr$has_t2) {
        t2_v <- df_sub[[pr$testlet_cols[2L]]][tr_i]
        ut2 <- unique(t2_v)
        t1_t2_c[[length(t1_t2_c) + 1L]] <- length(ut2)
        for (tv2 in ut2) sub_rows[[length(sub_rows) + 1L]] <- tr_i[t2_v == tv2]
      } else {
        t1_t2_c[[length(t1_t2_c) + 1L]] <- 1L
        sub_rows[[length(sub_rows) + 1L]] <- tr_i
      }
    }
  }
  ent_d <- unlist(lapply(sub_rows, function(r) d0[r]), use.names = FALSE)
  ent_y <- unlist(lapply(sub_rows, function(r) yv[r] - pr$rating_min), use.names = FALSE)
  ent_w <- unlist(lapply(sub_rows, function(r) w_sub[r]), use.names = FALSE)
  t2_ptr <- c(0L, cumsum(lengths(sub_rows)))

  eq <- if (!is.null(object$eval_quadrature)) object$eval_quadrature else object$quadrature
  v1 <- object$testlet_variance[[1L]]
  v2 <- if (pr$has_t2) object$testlet_variance[[2L]] else 0.0
  evaluate <- function(q) mfrm_cpp_hier_testlet_eval(
    X_zero, off_u, sg_u, object$step_mat, numeric(0),
    slope_X_u, slope_par_u, ability_only,
    object$population_mean, object$person_variance, v1, v2, pr$has_t2,
    q[[1L]]$nodes, q[[1L]]$weights, q[[2L]]$nodes, q[[2L]]$weights,
    q[[3L]]$nodes, q[[3L]]$weights,
    c(0L, cumsum(p_t1_c)), c(0L, cumsum(unlist(t1_t2_c))), t2_ptr,
    as.integer(ent_d), as.integer(ent_y), as.double(ent_w), FALSE
  )
  ev <- .testlet_prediction_integral(evaluate, unname(eq[c("ability", "testlet1", "testlet2")]),
                                     c(object$person_variance, v1, v2) > 0)
  list(
    persons = u_p,
    obs_count = vapply(by_p, function(r) sum(w_sub[r]), numeric(1)),
    person_eap = as.double(ev$person_eap),
    person_psd = as.double(ev$person_psd),
    person_loglik = as.double(ev$person_loglik)
  )
}

#' @export
predict.mfrm_testlet <- function(object,
                                 newdata = NULL,
                                 type = c("fair_score", "person", "log_predictive"),
                                 reference_plan = NULL,
                                 level = 0.95,
                                 ...,
                                 ci_level = NULL) {
  if (...length()) .mfrm_unused_arguments("predict()", ...names(),
    "Use `newdata` for new observations and `reference_plan` for fair scores.")
  .testlet_require_fit(object)
  type <- match.arg(type)
  level <- .mfrm_resolve_level(level, ci_level, "ci_level",
    level_supplied = !missing(level), alias_supplied = !missing(ci_level) && !is.null(ci_level))
  .mfrm_validate_interval_level(level)
  object <- .testlet_review_saved(object)
  if (!isTRUE(object$readiness$ready)) {
    if ("saved_quadrature_requires_refit" %in% object$readiness$reason_codes)
      stop("Saved quadrature checks are insufficient; refit before prediction.", call. = FALSE)
    advice <- .testlet_design_advice(object$readiness)
    stop("Calibration did not pass readiness checks; predictions are withheld.",
         if (length(advice)) paste0(" ", advice), call. = FALSE)
  }
  if (is.null(newdata)) {
    if (type == "fair_score") {
      return(.testlet_fair_scores(object, reference_plan = reference_plan, ci_level = level))
    }
    if (type == "person") {
      z <- stats::qnorm((1 + level) / 2)
      p <- object$person
      p$Lower <- p$Estimate - z * p$SD
      p$Upper <- p$Estimate + z * p$SD
      if ("FairM" %in% names(p) && (level != .95 || !is.null(reference_plan))) {
        fair <- .testlet_fair_scores(object, reference_plan = reference_plan, ci_level = level)
        p$FairM <- fair$Estimate
        p$FairLower <- fair$Lower
        p$FairUpper <- fair$Upper
      }
      return(p)
    }
    stop("Supply `newdata` when `type = 'log_predictive'`.", call. = FALSE)
  }

  pr <- object$prep
  req_c <- unique(c(pr$person_col, pr$testlet_cols, pr$facets, pr$score_col))
  if (!is.data.frame(newdata) || anyDuplicated(names(newdata)) || !all(req_c %in% names(newdata))) {
    stop("`newdata` must contain columns: ", paste(req_c, collapse = ", "), ".", call. = FALSE)
  }
  keep_cols <- unique(c(req_c, if (!is.null(pr$weight_col) && pr$weight_col %in% names(newdata)) pr$weight_col))
  ndf <- as.data.frame(newdata[, keep_cols, drop = FALSE], stringsAsFactors = FALSE)
  id_c <- unique(c(pr$person_col, pr$testlet_cols, pr$facets))
  ok_row <- rep(TRUE, nrow(ndf))
  for (ic in id_c) {
    v <- trimws(.mfrm_id_labels(ndf[[ic]], ic))
    v[is.na(ndf[[ic]])] <- NA_character_
    ok_row <- ok_row & !is.na(v) & nzchar(v)
    ndf[[ic]] <- v
  }
  raw_y <- .mfrm_score_values(ndf[[pr$score_col]])
  if (any(!is.na(ndf[[pr$score_col]]) & is.na(raw_y))) {
    stop("`newdata` score column must contain numeric integer category values.", call. = FALSE)
  }
  ok_row <- ok_row & !is.na(raw_y)
  if (!is.null(pr$weight_col) && pr$weight_col %in% names(ndf)) {
    if (!is.numeric(ndf[[pr$weight_col]]) || is.object(ndf[[pr$weight_col]]) || !is.null(dim(ndf[[pr$weight_col]])))
      stop("`newdata` weight must be a numeric vector.", call. = FALSE)
    wv <- as.double(ndf[[pr$weight_col]])
    if (any(!is.na(wv) & (!is.finite(wv) | wv < 0))) {
      stop("`newdata` weight values must be finite and nonnegative.", call. = FALSE)
    }
    # A weighted likelihood contribution p(y)^w does not define a
    # normalized predictive distribution over possible rubric scores.
    if (any(ok_row & !is.na(wv) & wv > 0 & wv != 1))
      stop("Testlet predictions require unit weights on retained ratings.", call. = FALSE)
    ok_row <- ok_row & !is.na(wv) & (wv > 0)
    ndf[[pr$weight_col]] <- wv
  }
  ndf <- ndf[ok_row, , drop = FALSE]
  if (nrow(ndf) == 0L) {
    stop("`newdata` contains no complete rating rows.", call. = FALSE)
  }
  raw_y_ok <- raw_y[ok_row]
  if (!.testlet_valid_scores(raw_y_ok)) {
    stop("`newdata` scores must be integer-valued.", call. = FALSE)
  }
  ndf[[pr$score_col]] <- as.integer(round(raw_y_ok))

  u_p <- unique(ndf[[pr$person_col]])
  if (type == "person") {
    ev_new <- .testlet_eval_frozen_df(object, ndf, persons_order = u_p)
    z <- stats::qnorm((1 + level) / 2)
    return(data.frame(
      Person = u_p,
      ObsCount = ev_new$obs_count,
      Estimate = ev_new$person_eap,
      SD = ev_new$person_psd,
      Lower = ev_new$person_eap - z * ev_new$person_psd,
      Upper = ev_new$person_eap + z * ev_new$person_psd,
      LogLik = ev_new$person_loglik,
      stringsAsFactors = FALSE
    ))
  }

  if (type == "fair_score") {
    ev_new <- .testlet_eval_frozen_df(object, ndf, persons_order = u_p)
    return(.testlet_fair_scores_eval(
      object = object,
      persons = u_p,
      th_eap = ev_new$person_eap,
      th_psd = ev_new$person_psd,
      obs_count = ev_new$obs_count,
      reference_plan = reference_plan,
      ci_level = level
    ))
  }

  # type == "log_predictive": exact conditional marginal log-likelihood
  # log p(y_new | y_obs, psi_hat) = log p(y_obs, y_new | psi_hat) - log p(y_obs | psi_hat)
  # for known calibration examinees, and marginal log p(y_new | psi_hat) for unseen examinees.
  in_cal <- u_p %in% object$person$Person
  log_pred <- numeric(length(u_p))
  w_new_all <- if (!is.null(pr$weight_col) && pr$weight_col %in% names(ndf)) {
    as.double(ndf[[pr$weight_col]])
  } else {
    rep(1.0, nrow(ndf))
  }

  if (any(!in_cal)) {
    u_unseen <- u_p[!in_cal]
    keep_u <- ndf[[pr$person_col]] %in% u_unseen
    ev_u <- .testlet_eval_frozen_df(object, ndf[keep_u, req_c, drop = FALSE],
                                    w_sub = w_new_all[keep_u], persons_order = u_unseen)
    log_pred[!in_cal] <- ev_u$person_loglik
  }

  if (any(in_cal)) {
    u_known <- u_p[in_cal]
    cal_df <- pr$retained_data[, req_c, drop = FALSE]
    cal_w <- if (!is.null(pr$w_vec)) as.double(pr$w_vec) else rep(1.0, nrow(cal_df))
    keep_cal <- cal_df[[pr$person_col]] %in% u_known
    cal_sub <- cal_df[keep_cal, , drop = FALSE]
    w_cal_sub <- cal_w[keep_cal]

    keep_k <- ndf[[pr$person_col]] %in% u_known
    new_sub <- ndf[keep_k, req_c, drop = FALSE]
    w_new_sub <- w_new_all[keep_k]

    ev_past <- .testlet_eval_frozen_df(object, cal_sub, w_sub = w_cal_sub, persons_order = u_known)
    ev_both <- .testlet_eval_frozen_df(object, rbind(cal_sub, new_sub),
                                       w_sub = c(w_cal_sub, w_new_sub), persons_order = u_known)
    log_pred[in_cal] <- ev_both$person_loglik - ev_past$person_loglik
  }

  data.frame(Person = u_p, InCalibration = in_cal, LogPredictive = log_pred, stringsAsFactors = FALSE)
}

# Marginalize expected scores and category probabilities over random testlet variance
# matching src/mml_backend.cpp: eta = (theta + u1 + u2) - shift.
.testlet_row_predictions <- function(object, gh_order = 21L) {
  pr <- object$prep
  d <- pr$retained_data
  n <- if (is.data.frame(d)) nrow(d) else 0L
  K <- pr$K
  s_vals <- pr$rating_min + (0:K)
  if (!isTRUE(object$readiness$ready) || !is.data.frame(d) || n == 0L) {
    probs_na <- matrix(NA_real_, nrow = n, ncol = K + 1L,
                       dimnames = list(NULL, as.character(s_vals)))
    obs_vals <- if (n && is.data.frame(d) && !is.null(pr$score_col) && pr$score_col %in% names(d)) {
      as.double(d[[pr$score_col]])
    } else {
      rep(NA_real_, n)
    }
    return(list(expected = rep(NA_real_, n), variance = rep(NA_real_, n),
                probs = probs_na, observed = obs_vals))
  }
  th_idx <- match(d[[pr$person_col]], object$person$Person)
  th_row <- object$person$Estimate[th_idx]
  sh_row <- numeric(n)
  for (f in pr$facets) {
    sub_f <- object$facets[object$facets$Facet == f, , drop = FALSE]
    mf <- match(d[[f]], sub_f$Level)
    sh_row <- sh_row + sub_f$Estimate[mf]
  }
  if (length(pr$interaction_meta) > 0L) {
    for (im in pr$interaction_meta) {
      c_lab <- paste(d[[im$facet_a]], d[[im$facet_b]], sep = ":")
      int_sub <- object$interactions[object$interactions$Interaction == im$name, , drop = FALSE]
      sh_row <- sh_row + int_sub$Estimate[match(c_lab, int_sub$Cell)]
    }
  }
  sg_row <- if (!is.null(pr$step_facet)) match(d[[pr$step_facet]], pr$step_owners) else rep.int(1L, n)
  a_row <- rep.int(1.0, n)
  if (identical(pr$model, "GPCM") && length(pr$slope_facet) > 0L) {
    la_row <- numeric(n)
    for (sf in pr$slope_facet) {
      sl_sub <- object$slopes[object$slopes$Facet == sf, , drop = FALSE]
      la_row <- la_row + sl_sub$LogEstimate[match(d[[sf]], sl_sub$Level)]
    }
    a_row <- exp(la_row)
  }
  ability_only <- identical(pr$slope_type, "ability_only")
  n_sg <- nrow(object$step_mat)
  cum_mat <- matrix(0.0, nrow = n_sg, ncol = K + 1L)
  for (g in seq_len(n_sg)) {
    cum_mat[g, -1L] <- cumsum(object$step_mat[g, ])
  }
  cs_row <- cum_mat[sg_row, , drop = FALSE]
  v_tot <- sum(pmax(0, object$testlet_variance))
  if (v_tot > 0) {
    gh <- .testlet_gauss_hermite(gh_order)
    u_nodes <- sqrt(v_tot) * gh$nodes
    u_weights <- gh$weights
  } else {
    u_nodes <- 0.0
    u_weights <- 1.0
  }
  k_seq <- as.double(0:K)
  probs <- matrix(0.0, nrow = n, ncol = K + 1L)
  for (qi in seq_along(u_nodes)) {
    lat_q <- th_row + u_nodes[qi]
    if (ability_only) {
      eta_q <- a_row * lat_q - sh_row
      logits <- outer(eta_q, k_seq) - cs_row
    } else {
      eta_q <- lat_q - sh_row
      logits <- a_row * (outer(eta_q, k_seq) - cs_row)
    }
    rmax <- do.call(pmax, lapply(seq_len(K + 1L), function(j) logits[, j]))
    ex <- exp(logits - rmax)
    probs <- probs + u_weights[qi] * (ex / rowSums(ex))
  }
  colnames(probs) <- as.character(s_vals)
  expected <- as.double(probs %*% s_vals)
  variance <- pmax(0.0, as.double(probs %*% (s_vals^2)) - expected^2)
  list(expected = expected, variance = variance, probs = probs,
       observed = if (n) as.double(d[[pr$score_col]]) else numeric(0))
}

#' @export
fitted.mfrm_testlet <- function(object, type = c("response", "probs"), ...) {
  rlang::check_dots_empty()
  .testlet_require_fit(object)
  object <- .testlet_review_saved(object)
  type <- match.arg(type)
  pred <- .testlet_row_predictions(object)
  if (identical(type, "probs")) pred$probs else pred$expected
}

#' @export
residuals.mfrm_testlet <- function(object, type = c("response", "pearson", "standardized"), ...) {
  rlang::check_dots_empty()
  .testlet_require_fit(object)
  object <- .testlet_review_saved(object)
  type <- match.arg(type)
  pred <- .testlet_row_predictions(object)
  raw_res <- pred$observed - pred$expected
  if (identical(type, "response")) return(raw_res)
  ifelse(is.finite(pred$variance) & pred$variance > 1e-12, raw_res / sqrt(pred$variance), NA_real_)
}

#' @rdname tidy
#' @export
tidy.mfrm_testlet <- function(x, component = c("facets", "variance", "steps", "persons", "slopes", "interactions"),
                              conf.level = 0.95, se_type = c("model", "sandwich"), ...) {
  rlang::check_dots_empty()
  .testlet_require_fit(x)
  x <- .testlet_review_saved(x)
  component <- match.arg(component)
  se_type <- match.arg(se_type)
  .mfrm_validate_interval_level(conf.level)
  ready <- isTRUE(x$readiness$ready)
  reason_codes <- x$readiness$reason_codes
  reason_str <- paste(reason_codes, collapse = "; ")
  if (identical(component, "facets")) {
    ci <- confint.mfrm_testlet(x, parm = "facets", level = conf.level, se_type = se_type)
    tb <- x$facets
    anchored <- if ("Anchored" %in% names(tb)) tb$Anchored %in% TRUE else rep(FALSE, nrow(tb))
    se_use <- ci$SE
    sw_se <- tb$SandwichSE
    lo <- ci$Lower
    hi <- ci$Upper
    status <- ifelse(anchored, "fixed_by_design", ifelse(ready & is.finite(lo) & is.finite(hi), "ready",
                     if (!ready) x$readiness$status else "unavailable"))
    reason <- ifelse(anchored, paste(c("fixed_by_design", reason_codes), collapse = "; "),
                     ifelse(status == "ready", "", if (!ready) reason_str else "interval_unavailable"))
    se_use[anchored] <- sw_se[anchored] <- lo[anchored] <- hi[anchored] <- NA_real_
    return(tibble::tibble(
      facet = tb$Facet, term = tb$Level, estimate = tb$Estimate,
      std.error = se_use, sandwich.se = sw_se, interval.se = se_use,
      interval_basis = se_type, conf.low = lo, conf.high = hi,
      anchored = anchored, inference_status = status, inference_reason = reason
    ))
  }
  if (identical(component, "variance")) {
    ci <- confint.mfrm_testlet(x, parm = "variance", level = conf.level, se_type = se_type)
    sw_se <- x$variance_components$SandwichSE
    avail <- ci$Status == "Estimated"
    sw_se[!avail] <- NA_real_
    return(tibble::tibble(
      term = ci$Component, estimate = ci$Estimate,
      std.error = ci$SE, sandwich.se = sw_se, interval.se = ci$SE,
      interval_basis = se_type, conf.low = ci$Lower, conf.high = ci$Upper,
      at_boundary = ci$AtBoundary, fixed = ci$Fixed, at_upper_bound = ci$AtUpperBound,
      inference_status = ci$Status,
      inference_reason = ifelse(avail, "", if (!ready) reason_str else ci$Status)
    ))
  }
  if (identical(component, "steps")) {
    ci <- confint.mfrm_testlet(x, parm = "steps", level = conf.level, se_type = se_type)
    tb <- x$steps
    status <- ifelse(ready & is.finite(ci$Lower) & is.finite(ci$Upper), "ready",
                     if (!ready) x$readiness$status else "unavailable")
    reason <- ifelse(status == "ready", "", if (!ready) reason_str else "interval_unavailable")
    return(tibble::tibble(
      scale = tb$ScaleLevel, step = tb$Step, estimate = tb$Estimate,
      std.error = ci$SE, sandwich.se = tb$SandwichSE, interval.se = ci$SE,
      interval_basis = se_type, conf.low = ci$Lower, conf.high = ci$Upper,
      inference_status = status, inference_reason = reason
    ))
  }
  if (identical(component, "slopes")) {
    ci <- confint.mfrm_testlet(x, parm = "slopes", level = conf.level, se_type = se_type)
    tb <- x$slopes
    status <- ifelse(ready & is.finite(ci$Lower) & is.finite(ci$Upper), "ready",
                     if (!ready) x$readiness$status else "unavailable")
    reason <- ifelse(status == "ready", "", if (!ready) reason_str else "interval_unavailable")
    return(tibble::tibble(
      facet = tb$Facet, term = tb$Level, log_estimate = tb$LogEstimate,
      estimate = tb$Estimate, std.error = ci$SE, sandwich.se = tb$SandwichSE,
      interval.se = ci$SE, interval_basis = se_type,
      conf.low = ci$Lower, conf.high = ci$Upper,
      formula = tb$Formula, inference_status = status, inference_reason = reason
    ))
  }
  if (identical(component, "interactions")) {
    ci <- confint.mfrm_testlet(x, parm = "interactions", level = conf.level, se_type = se_type)
    tb <- x$interactions
    unobs <- tb$ElementStatus == "unobserved"
    status <- ifelse(unobs, "unobserved",
                     ifelse(ready & is.finite(ci$Lower) & is.finite(ci$Upper), "ready",
                            if (!ready) x$readiness$status else "unavailable"))
    reason <- ifelse(unobs, "unobserved_cell",
                     ifelse(status == "ready", "", if (!ready) reason_str else "interval_unavailable"))
    return(tibble::tibble(
      interaction = tb$Interaction, facet_a = tb$FacetA, level_a = tb$LevelA,
      facet_b = tb$FacetB, level_b = tb$LevelB, term = tb$Cell,
      estimate = tb$Estimate, std.error = ci$SE, sandwich.se = tb$SandwichSE,
      interval.se = ci$SE, interval_basis = se_type,
      conf.low = ci$Lower, conf.high = ci$Upper, obs_count = tb$ObsCount,
      inference_status = status, inference_reason = reason
    ))
  }
  if (!missing(se_type) && identical(se_type, "sandwich")) {
    stop("Person intervals in tidy.mfrm_testlet() use posterior SD (`se_type = 'model'`).", call. = FALSE)
  }
  pt <- x$person
  z <- stats::qnorm((1 + conf.level) / 2)
  se_p <- pt$SD
  lo <- if (ready) pt$Estimate - z * se_p else rep(NA_real_, nrow(pt))
  hi <- if (ready) pt$Estimate + z * se_p else rep(NA_real_, nrow(pt))
  if (!ready) se_p[] <- NA_real_
  status <- ifelse(ready & is.finite(lo) & is.finite(hi), "ready",
                   if (!ready) x$readiness$status else "unavailable")
  reason <- ifelse(status == "ready", "", if (!ready) reason_str else "interval_unavailable")
  tibble::tibble(
    term = pt$Person, estimate = pt$Estimate,
    std.error = se_p, interval.se = se_p, interval_basis = "posterior_sd",
    conf.low = lo, conf.high = hi, obs_count = pt$ObsCount,
    fair_m = if ("FairM" %in% names(pt)) pt$FairM else rep(NA_real_, nrow(pt)),
    inference_status = status, inference_reason = reason
  )
}

#' @rdname glance
#' @export
glance.mfrm_testlet <- function(x, ...) {
  rlang::check_dots_empty()
  x <- .testlet_review_saved(x)
  if (!is.null(x$error)) {
    return(tibble::tibble(
      model = x$model %||% NA_character_,
      method = x$method %||% "MML",
      testlet = if (!is.null(x$testlet)) paste(x$testlet, collapse = " -> ") else NA_character_,
      n_obs = x$n_obs %||% NA_real_,
      n_person = x$n_person %||% NA_integer_,
      n_free_par = x$n_free_par %||% NA_integer_,
      converged = FALSE,
      inference_ready = FALSE,
      inference_status = x$readiness$status %||% "review_required",
      logLik = NA_real_, AIC = NA_real_, BIC = NA_real_,
      eap_reliability = NA_real_,
      quadrature_verified = isTRUE(x$checks$QuadratureVerified),
      quadrature_stable = NA,
      elapsed_sec = x$elapsed_sec %||% NA_real_
    ))
  }
  tibble::tibble(
    model = x$model,
    method = x$method %||% "MML",
    testlet = paste(x$testlet, collapse = " -> "),
    n_obs = x$n_obs,
    n_person = x$n_person,
    n_free_par = x$n_free_par,
    converged = x$converged,
    inference_ready = isTRUE(x$readiness$ready),
    inference_status = x$readiness$status,
    logLik = x$loglik,
    AIC = x$aic,
    BIC = x$bic,
    eap_reliability = x$eap_reliability,
    quadrature_verified = isTRUE(x$checks$QuadratureVerified),
    quadrature_stable = if (isTRUE(x$checks$QuadratureVerified)) x$checks$QuadratureStable else NA,
    elapsed_sec = x$elapsed_sec %||% NA_real_
  )
}
