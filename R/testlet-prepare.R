# Hierarchical testlet data preparation, quadrature rules, and validation helpers.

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
                                  positive_facets = NULL,
                                  weight = NULL,
                                  missing = c("omit", "error"),
                                  on_unmatched_anchor = c("error", "warn"),
                                  repeated_ratings = c("review", "independent"),
                                  design_only = FALSE,
                                  rating_levels = NULL) {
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
  if (!is.null(positive_facets)) {
    if (!is.character(positive_facets) || anyNA(positive_facets) || any(!nzchar(trimws(positive_facets)))) {
      stop("`positive_facets` must be NULL or a character vector of names in `facets`.", call. = FALSE)
    }
    positive_facets <- unique(trimws(positive_facets))
    bad_pos <- setdiff(positive_facets, facets)
    if (length(bad_pos) > 0L) {
      stop("`positive_facets` references facet(s) not in `facets`: ",
           paste(bad_pos, collapse = ", "), ".", call. = FALSE)
    }
  }
  facet_signs <- stats::setNames(
    as.integer(ifelse(facets %in% (positive_facets %||% character(0)), 1L, -1L)),
    facets
  )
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
  if (!is.null(rating_levels)) {
    rating_levels <- .mfrm_rating_scale(rating_levels, rating_min, rating_max)
    df[[score]] <- .mfrm_rating_codes(df[[score]], rating_levels)
    rating_min <- 0L
    rating_max <- length(rating_levels) - 1L
  }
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
    persons <- .mfrm_sort_radix(unique(df[[person]]))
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
  .mfrm_check_category_span(
    scores = y_int, rmin = r_min, rmax = r_max,
    rmin_declared = !is.null(rating_min), rmax_declared = !is.null(rating_max),
    input_rows = kept_idx, mode = "error", caller = "fit_mfrm_testlet()"
  )
  score_levels <- seq.int(r_min, r_max)
  K <- length(score_levels) - 1L
  y0 <- y_int - r_min

  persons <- .mfrm_sort_radix(unique(df[[person]]))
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
      if (length(facets) > 1L) {
        stop("Specify `step_facet` when `model = 'PCM'` has multiple facets ",
             "(for example, `step_facet = '", facets[length(facets)], "'`).", call. = FALSE)
      }
      step_facet <- facets[1L]
    }
    if (!is.character(step_facet) || length(step_facet) != 1L || !step_facet %in% facets) {
      stop("`step_facet` must name one of the columns in `facets`.", call. = FALSE)
    }
    step_owners <- .mfrm_sort_radix(unique(df[[step_facet]]))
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
      step_owners <- .mfrm_sort_radix(unique(df[[step_facet]]))
      row_sg0 <- match(df[[step_facet]], step_owners) - 1L
    }
    if (is.null(slope_facet)) {
      if (length(facets) > 1L) {
        stop("Specify `slope_facet` when `model = 'GPCM'` has multiple facets ",
             "(for example, `slope_facet = '", facets[length(facets)], "'`).", call. = FALSE)
      }
      slope_facet_use <- facets[1L]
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
  facet_levels <- lapply(stats::setNames(facets, facets), function(f) .mfrm_sort_radix(unique(df[[f]])))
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
      keep_g <- mapply(function(f, lv) lv %in% facet_levels[[f]], gf_col, gl_col)
      .mfrm_check_anchor_groups(gf_col, gg_col, gv_col, keep_g)
      unmatched_g <- which(!keep_g)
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
    # C++ kernel evaluates eta = theta + u1 + u2 - shift; negate positive-orientation facets.
    dir_f <- -as.double(facet_signs[[f]])
    row_fixed_off <- row_fixed_off + dir_f * d0_f[m_f_row]
    if (ncol(Bf) > 0L) {
      X_blocks[[length(X_blocks) + 1L]] <- dir_f * Bf[m_f_row, , drop = FALSE]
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
      cell_levels <- make.unique(as.vector(t(outer(facet_levels[[fa]], facet_levels[[fb]], paste, sep = ":"))))
      cell_idx <- .testlet_cell_index(df[[fa]], df[[fb]], facet_levels[[fa]], facet_levels[[fb]])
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
        dir_int <- -as.double(facet_signs[[fa]])
        X_blocks[[length(X_blocks) + 1L]] <- dir_int * B_ab[cell_idx, , drop = FALSE]
      }
      interaction_meta[[int_name]] <- list(
        name = int_name,
        facet_a = fa,
        facet_b = fb,
        sign = as.integer(facet_signs[[fa]]),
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
    rating_levels = rating_levels,
    rating_min = r_min,
    rating_max = r_max,
    K = K,
    step_basis = .testlet_step_basis(K),
    persons = persons,
    person_nobs = person_nobs,
    facet_levels = facet_levels,
    facet_nobs = facet_nobs,
    anchor_map = anchor_map,
    facet_signs = facet_signs,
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

# Reconstruct a full numerical prep list from a saved mfrm_testlet object (for profile CIs).
.testlet_rebuild_prep <- function(object) {
  pr <- object$prep
  if (!is.data.frame(pr$retained_data) || !nrow(pr$retained_data)) {
    stop("Retained rating data are unavailable in this saved testlet fit; refit before profiling.",
         call. = FALSE)
  }
  anc_df <- NULL
  if (length(pr$anchor_map) > 0L) {
    a_rows <- lapply(names(pr$anchor_map), function(fnm) {
      v <- pr$anchor_map[[fnm]]
      if (!length(v)) return(NULL)
      data.frame(Facet = fnm, Level = names(v), Anchor = unname(as.double(v)),
                 stringsAsFactors = FALSE)
    })
    a_rows <- Filter(Negate(is.null), a_rows)
    if (length(a_rows)) anc_df <- do.call(rbind, a_rows)
  }
  int_pairs <- NULL
  if (length(pr$interaction_meta) > 0L) {
    int_pairs <- lapply(pr$interaction_meta, function(im) c(im$facet_a, im$facet_b))
  }
  pos_f <- if (!is.null(pr$facet_signs)) {
    nm <- names(pr$facet_signs)[pr$facet_signs > 0L]
    if (length(nm)) nm else NULL
  } else NULL
  # Retained scores already use model indices for an explicit rubric.
  prep <- .testlet_prepare_data(
    data = pr$retained_data,
    person = pr$person_col,
    testlet = pr$testlet_cols,
    facets = pr$facets,
    score = pr$score_col,
    model = pr$model,
    step_facet = pr$step_facet,
    slope_facet = pr$slope_facet,
    slope_type = pr$slope_type %||% "full_predictor",
    rating_min = pr$rating_min,
    rating_max = pr$rating_max,
    anchors = anc_df,
    group_anchors = pr$group_anchors,
    facet_interactions = int_pairs,
    interaction_policy = pr$interaction_policy %||% "strict",
    positive_facets = pos_f,
    weight = pr$weight_col,
    missing = "error",
    on_unmatched_anchor = if (isTRUE(pr$has_unmatched_anchor)) "warn" else "error",
    repeated_ratings = "independent"
  )
  prep$rating_levels <- pr$rating_levels
  prep
}


# The Cartesian order is part of the design. Cell labels are for display only.
.testlet_cell_index <- function(a, b, levels_a, levels_b) {
  (match(a, levels_a) - 1L) * length(levels_b) + match(b, levels_b)
}

.testlet_interaction_estimate <- function(object, im, rows, context) {
  la <- unique(im$levels_a)
  lb <- unique(im$levels_b)
  idx <- .testlet_cell_index(rows[[im$facet_a]], rows[[im$facet_b]], la, lb)
  if (anyNA(idx)) stop(context, " contains uncalibrated interaction cell(s) in '", im$name, "'.", call. = FALSE)
  if (identical(im$policy, "observed_cells") && any(!im$observed_cells[idx])) {
    stop(context, " contains unobserved interaction cell(s) in '", im$name,
         "' under interaction_policy = 'observed_cells'.", call. = FALSE)
  }
  tab <- object$interactions[object$interactions$Interaction == im$name, , drop = FALSE]
  if (all(c("LevelA", "LevelB") %in% names(tab))) {
    cells <- .testlet_cell_index(tab$LevelA, tab$LevelB, la, lb)
    if (anyNA(cells) || anyDuplicated(cells) || length(cells) != length(im$cell_levels))
      stop("Invalid interaction coordinates in '", im$name, "'.", call. = FALSE)
    idx <- match(idx, cells)
  } else if (!identical(as.character(tab$Cell), im$cell_levels)) {
    # Earlier frozen bundles stored the complete table in design order.
    stop("Invalid frozen interaction order in '", im$name, "'.", call. = FALSE)
  }
  tab$Estimate[idx]
}
