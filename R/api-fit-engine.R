# ==============================================================================
# Ultra-Fast Native C++ MFRM Engine, Affine Design Compiler, & S3 Model API
# ==============================================================================

.mfrm_sort_levels <- function(v) {
  if (is.factor(v)) return(levels(droplevels(v)))
  u <- unique(as.character(v))
  u <- u[!is.na(u) & nzchar(u)]
  num <- suppressWarnings(as.numeric(u))
  if (length(u) > 0L && !anyNA(num) && !anyDuplicated(num)) {
    u[order(num)]
  } else {
    sort(u)
  }
}

.mfrm_build_cpp_step_map <- function(step_constraints,
                                     owners,
                                     rating_min,
                                     K,
                                     step_cat_min,
                                     step_cat_max) {
  req_cols <- c("Level", "From", "To")
  opt_cols <- c("Value", "Group")
  if (!is.data.frame(step_constraints) || nrow(step_constraints) == 0L ||
      anyDuplicated(names(step_constraints)) ||
      !all(req_cols %in% names(step_constraints)) ||
      !any(opt_cols %in% names(step_constraints)) ||
      !all(names(step_constraints) %in% c(req_cols, opt_cols))) {
    stop(
      "`step_constraints` must be a data.frame with columns `Level`, `From`, `To`, and `Value` or `Group`.",
      call. = FALSE
    )
  }

  G <- length(owners)
  lvl_in <- .mfrm_id_labels(step_constraints$Level, "step_constraints$Level")
  if (G == 1L && identical(owners, "Common")) {
    lvl_in[lvl_in %in% c("shared", "Shared", "COMMON", "common")] <- "Common"
  }
  for (sc_nm in c("From", "To")) {
    sc_v <- step_constraints[[sc_nm]]
    if (!is.numeric(sc_v) || is.factor(sc_v) || is.object(sc_v) || is.complex(sc_v) ||
        !is.null(dim(sc_v)) || any(!is.finite(sc_v)) || any(sc_v != round(sc_v))) {
      stop(
        "`step_constraints$", sc_nm, "` must contain plain finite integer rubric scores; factor or character columns are not coerced.",
        call. = FALSE
      )
    }
  }
  owner_idx <- match(lvl_in, owners)
  from_seq <- rating_min + seq(0L, K - 1L)
  trans_idx <- match(as.double(step_constraints$From), from_seq)
  to_num <- as.double(step_constraints$To)

  if (anyNA(owner_idx) || anyNA(trans_idx) || anyNA(to_num) ||
      any(to_num != from_seq[trans_idx] + 1)) {
    stop(
      "`step_constraints` needs a known `Level` and consecutive `From`/`To` scores within the declared rating range.",
      call. = FALSE
    )
  }

  # Verify declared transitions lie within each owner's supported category range
  for (r in seq_len(nrow(step_constraints))) {
    g <- owner_idx[r]
    t0 <- trans_idx[r] - 1L
    if (t0 < step_cat_min[g] || t0 >= step_cat_max[g]) {
      stop(
        sprintf(
          "`step_constraints` transition %g->%g for Level '%s' lies outside its declared category_support [%g, %g].",
          step_constraints$From[r], step_constraints$To[r], owners[g],
          rating_min + step_cat_min[g], rating_min + step_cat_max[g]
        ),
        call. = FALSE
      )
    }
  }

  row_id <- (owner_idx - 1L) * K + trans_idx
  if (anyDuplicated(row_id)) {
    stop("Declare each `Level` and transition only once in `step_constraints`.", call. = FALSE)
  }

  val_vec <- if ("Value" %in% names(step_constraints)) step_constraints$Value else rep(NA_real_, nrow(step_constraints))
  grp_vec <- if ("Group" %in% names(step_constraints)) step_constraints$Group else rep(NA_character_, nrow(step_constraints))
  if (is.logical(val_vec) && all(is.na(val_vec))) val_vec <- as.numeric(val_vec)
  if (is.logical(grp_vec) && all(is.na(grp_vec))) grp_vec <- as.character(grp_vec)
  if (!is.numeric(val_vec) || is.factor(val_vec) || is.object(val_vec) || is.complex(val_vec) ||
      !is.null(dim(val_vec)) || any(is.nan(val_vec) | is.infinite(val_vec)) ||
      !is.character(grp_vec) || any(!is.na(grp_vec) & !nzchar(grp_vec)) ||
      any(is.na(val_vec) & is.na(grp_vec))) {
    stop("Each row of `step_constraints` needs a finite `Value` or a non-empty `Group`.", call. = FALSE)
  }

  n_rows <- G * K
  active_row <- logical(n_rows)
  for (g in seq_len(G)) {
    ag <- step_cat_min[g]
    bg <- step_cat_max[g]
    if (bg > ag) {
      active_row[(g - 1L) * K + seq.int(ag + 1L, bg)] <- TRUE
    }
  }

  act_indices <- which(active_row)
  n_act <- length(act_indices)
  row_to_act <- integer(n_rows)
  row_to_act[act_indices] <- seq_len(n_act)

  reps <- seq_len(n_act)
  non_na_grp <- which(!is.na(grp_vec))
  if (length(non_na_grp) > 0L) {
    for (mem in split(non_na_grp, grp_vec[non_na_grp])) {
      if (length(mem) < 2L || length(unique(trans_idx[mem])) != 1L) {
        stop("Each shared step `Group` must tie the same transition across at least two levels.", call. = FALSE)
      }
      vals_m <- unique(val_vec[mem][!is.na(val_vec[mem])])
      if (length(vals_m) > 1L) {
        stop("Conflicting fixed `Value`s in a shared step `Group`.", call. = FALSE)
      }
      act_m <- row_to_act[row_id[mem]]
      reps[act_m] <- min(act_m)
    }
  }

  cells <- sort(unique(reps))
  cell_of_act <- match(reps, cells)
  n_cells <- length(cells)
  fixed_cell <- rep(NA_real_, n_cells)

  # Single-transition (binary) groups must have their sole step fixed at 0
  for (g in seq_len(G)) {
    if (step_cat_max[g] - step_cat_min[g] == 1L) {
      r_bin <- (g - 1L) * K + (step_cat_min[g] + 1L)
      c_bin <- cell_of_act[row_to_act[r_bin]]
      fixed_cell[c_bin] <- 0.0
    }
  }

  non_na_val <- which(!is.na(val_vec))
  if (length(non_na_val) > 0L) {
    for (r in non_na_val) {
      c_idx <- cell_of_act[row_to_act[row_id[r]]]
      if (!is.na(fixed_cell[c_idx]) && abs(fixed_cell[c_idx] - val_vec[r]) > 1e-12) {
        stop("Fixed or shared steps conflict with within-ladder sum-to-zero constraints.", call. = FALSE)
      }
      fixed_cell[c_idx] <- val_vec[r]
    }
  }

  offset_cell <- replace(fixed_cell, is.na(fixed_cell), 0.0)
  avail <- which(is.na(fixed_cell))

  # Within-ladder sum-to-zero matrix over active owners with >= 1 active transition
  active_owners <- which((step_cat_max - step_cat_min) >= 1L)
  centering <- matrix(0.0, nrow = length(active_owners), ncol = n_cells)
  for (oi in seq_along(active_owners)) {
    g <- active_owners[oi]
    ag <- step_cat_min[g]
    bg <- step_cat_max[g]
    r_seq <- (g - 1L) * K + seq.int(ag + 1L, bg)
    for (rw in r_seq) {
      c_idx <- cell_of_act[row_to_act[rw]]
      centering[oi, c_idx] <- centering[oi, c_idx] + 1.0
    }
  }

  if (length(avail) > 0L && nrow(centering) > 0L) {
    sys <- centering[, rev(avail), drop = FALSE]
    qr_sys <- qr(sys)
    dep <- if (qr_sys$rank > 0L) rev(avail)[qr_sys$pivot[seq_len(qr_sys$rank)]] else integer(0)
    free <- setdiff(avail, dep)
  } else {
    dep <- integer(0)
    free <- avail
  }

  basis_cell <- matrix(0.0, nrow = n_cells, ncol = length(free))
  if (length(free) > 0L) {
    basis_cell[cbind(free, seq_along(free))] <- 1.0
  }
  if (length(dep) > 0L) {
    calc <- qr.coef(
      qr(centering[, dep, drop = FALSE]),
      -cbind(centering %*% offset_cell, centering[, free, drop = FALSE])
    )
    offset_cell[dep] <- calc[, 1L]
    if (length(free) > 0L) {
      basis_cell[dep, ] <- calc[, -1L, drop = FALSE]
    }
  }
  basis_cell[abs(basis_cell) < 1e-12] <- 0.0

  if (nrow(centering) > 0L) {
    lhs <- as.numeric(centering %*% offset_cell)
    sc <- as.numeric(centering %*% abs(offset_cell))
    if (any(!is.finite(lhs)) || any(abs(lhs) > 1e-10 * pmax(1.0, sc)) ||
        (ncol(basis_cell) > 0L && any(abs(centering %*% basis_cell) > 1e-10))) {
      stop("Fixed or shared steps conflict with within-ladder sum-to-zero constraints.", call. = FALSE)
    }
  }

  d0_full <- rep(NA_real_, n_rows)
  B_full <- matrix(0.0, nrow = n_rows, ncol = ncol(basis_cell))
  fixed_full <- rep(1L, n_rows)

  d0_full[act_indices] <- offset_cell[cell_of_act]
  if (ncol(basis_cell) > 0L) {
    B_full[act_indices, ] <- basis_cell[cell_of_act, , drop = FALSE]
  }
  # A step row has sampling variance iff at least one basis column is nonzero
  if (ncol(B_full) > 0L) {
    has_var <- rowSums(abs(B_full) > 1e-14) > 0L
    fixed_full[act_indices[has_var]] <- 0L
  }

  list(
    q = as.integer(ncol(B_full)),
    d0 = as.double(d0_full),
    B = B_full,
    fixed = as.integer(fixed_full),
    declarations = step_constraints
  )
}

# Compile individual anchors + group_anchors + centering into exact affine map beta_f = d0 + B * xi
.mfrm_build_cpp_group_anchor_map <- function(levels_f,
                                             anchor_fixed_f,
                                             anchor_val_f,
                                             group_rows,
                                             is_noncenter,
                                             centering_scope) {
  Lf <- length(levels_f)
  fixed_val <- rep(NA_real_, Lf)
  anc_idx <- which(anchor_fixed_f == 1L)
  if (length(anc_idx) > 0L) fixed_val[anc_idx] <- anchor_val_f[anc_idx]

  l_col <- intersect(c("Level", "level", "Element", "element"), names(group_rows))[1L]
  g_col <- intersect(c("Group", "group"), names(group_rows))[1L]
  v_col <- intersect(c("GroupValue", "Value", "Anchor", "value", "anchor"), names(group_rows))[1L]
  if (is.na(l_col) || is.na(g_col) || is.na(v_col)) {
    stop("`group_anchors` must contain columns `Facet`, `Level`, `Group`, and `GroupValue` (or `Value`).", call. = FALSE)
  }

  C_rows <- list()
  c_rhs <- numeric(0)
  anchored_mask <- as.integer(anchor_fixed_f == 1L)

  for (ii in anc_idx) {
    r <- numeric(Lf); r[ii] <- 1.0
    C_rows[[length(C_rows) + 1L]] <- r
    c_rhs <- c(c_rhs, anchor_val_f[ii])
  }

  grp_split <- split(seq_len(nrow(group_rows)), as.character(group_rows[[g_col]]))
  for (gnm in names(grp_split)) {
    r_idx <- grp_split[[gnm]]
    lv_idx <- match(as.character(group_rows[[l_col]][r_idx]), levels_f)
    lv_idx <- unique(lv_idx[!is.na(lv_idx)])
    if (length(lv_idx) == 0L) next
    gvals <- unique(as.numeric(group_rows[[v_col]][r_idx]))
    gvals <- gvals[is.finite(gvals)]
    if (length(gvals) != 1L) {
      stop("Each `group_anchors` group must declare a single finite `GroupValue`.", call. = FALSE)
    }
    r <- numeric(Lf); r[lv_idx] <- 1.0
    C_rows[[length(C_rows) + 1L]] <- r
    c_rhs <- c(c_rhs, length(lv_idx) * gvals[1L])
    anchored_mask[lv_idx] <- 1L
  }

  if (!isTRUE(is_noncenter)) {
    if (identical(centering_scope, "facet")) {
      C_rows[[length(C_rows) + 1L]] <- rep(1.0, Lf)
      c_rhs <- c(c_rhs, 0.0)
    } else {
      rem <- which(anchored_mask == 0L)
      if (length(rem) > 0L) {
        r <- numeric(Lf); r[rem] <- 1.0
        C_rows[[length(C_rows) + 1L]] <- r
        c_rhs <- c(c_rhs, 0.0)
      }
    }
  }

  if (length(C_rows) == 0L) {
    return(list(q = Lf, d0 = numeric(Lf), B = diag(1.0, Lf), anchored_mask = anchored_mask))
  }
  C_mat <- do.call(rbind, C_rows)
  # Solve C_mat %*% beta = c_rhs via pivoted QR onrev(1:Lf) so trailing element is dependent
  ord <- rev(seq_len(Lf))
  C_ord <- C_mat[, ord, drop = FALSE]
  qr_c <- qr(C_ord)
  rnk <- qr_c$rank
  dep <- if (rnk > 0L) ord[qr_c$pivot[seq_len(rnk)]] else integer(0)
  free <- setdiff(seq_len(Lf), dep)

  d0 <- numeric(Lf)
  B <- matrix(0.0, nrow = Lf, ncol = length(free))
  if (length(free) > 0L) {
    B[cbind(free, seq_along(free))] <- 1.0
  }
  if (length(dep) > 0L) {
    # Keep independent constraint rows via QR of transpose
    qr_t <- qr(t(C_mat))
    ind_rows <- qr_t$pivot[seq_len(qr_t$rank)]
    C_ind <- C_mat[ind_rows, , drop = FALSE]
    rhs_ind <- c_rhs[ind_rows]
    sol <- qr.coef(
      qr(C_ind[, dep, drop = FALSE]),
      cbind(rhs_ind, -C_ind[, free, drop = FALSE])
    )
    if (is.null(dim(sol))) sol <- matrix(sol, nrow = 1L)
    d0[dep] <- sol[, 1L]
    if (length(free) > 0L) B[dep, ] <- sol[, -1L, drop = FALSE]
  }
  resid_c <- as.numeric(C_mat %*% d0 - c_rhs)
  if (any(!is.finite(resid_c)) || max(abs(resid_c)) > 1e-9) {
    stop("Conflicting `anchors`, `group_anchors`, and centering constraints.", call. = FALSE)
  }
  B[abs(B) < 1e-12] <- 0.0
  storage.mode(B) <- "double"
  list(q = as.integer(ncol(B)), d0 = as.double(d0), B = B, anchored_mask = as.integer(anchored_mask))
}

# Do the location constraints fix the unit of a full-predictor GMFRM scale?
# A rescaling beta -> c * beta + d_f must satisfy each facet's constraints
# C beta = r, i.e. (c - 1) r + d_f C 1 = 0. That forces c = 1 exactly when r is
# not proportional to C 1: the anchored element and group-mean values differ,
# or a centring row accompanies a nonzero anchor. Fixed steps pin c when their
# offset lies outside the span of the free step directions.
.mfrm_anchors_fix_scale_unit <- function(facet_levels, anchor_fixed, anchor_val, group_anchors,
                                         facet_noncenter, facet_dummy, centering_scope,
                                         step_d0 = NULL, step_B = NULL, tol = 1e-8) {
  pins <- function(values, centered) {
    values <- values[is.finite(values)]
    if (!length(values)) return(FALSE)
    scale <- max(1, abs(values))
    diff(range(values)) > tol * scale || (centered && any(abs(values) > tol * scale))
  }
  # Interaction facets appended after the base facets carry no anchors.
  for (f in seq_along(anchor_fixed)) {
    if (facet_dummy[f] == 1L) next
    constrained <- anchor_fixed[[f]] == 1L
    values <- anchor_val[[f]][constrained]
    if (!is.null(group_anchors) && nrow(group_anchors)) {
      g <- group_anchors[group_anchors$Facet == names(facet_levels)[f], , drop = FALSE]
      if (nrow(g)) {
        values <- c(values, unique(g[c("Group", "GroupValue")])$GroupValue)
        constrained[match(as.character(g$Level), facet_levels[[f]])] <- TRUE
      }
    }
    centered <- facet_noncenter[f] == 0L &&
      (identical(centering_scope, "facet") || any(!constrained))
    if (pins(values, centered)) return(TRUE)
  }
  if (length(step_d0)) {
    active <- is.finite(step_d0)
    d0 <- step_d0[active]
    if (any(abs(d0) > tol)) {
      B <- step_B[active, , drop = FALSE]
      if (!ncol(B) || qr(cbind(B, d0))$rank > qr(B)$rank) return(TRUE)
    }
  }
  FALSE
}

.mfrm_unique_covariate_ids <- function(ids, source) {
  ids <- trimws(.mfrm_id_labels(ids, source))
  duplicate <- anyDuplicated(ids)
  if (duplicate) {
    stop(source, " must have one row per ID. Duplicate ID: '", ids[duplicate], "'.", call. = FALSE)
  }
  ids
}

.mfrm_anchor_values <- function(x, source) {
  if (!is.null(dim(x)) || (!is.factor(x) &&
      (is.object(x) || !typeof(x) %in% c("integer", "double", "character"))))
    stop(source, " contains ", class(x)[1L], " values. Supply plain numeric anchor ",
         "values in logits. Check dates, durations and encoded integers before import.", call. = FALSE)
  if (is.factor(x)) x <- as.character(x)
  suppressWarnings(as.double(x))
}

.mfrm_anchor_input <- function(table, levels, dummy, groups = FALSE, person = NULL, person_key = NULL) {
  arg <- if (groups) "group_anchors" else "anchors"
  if (is.null(table)) return(NULL)
  if (!is.data.frame(table) || anyDuplicated(names(table)))
    stop("`", arg, "` must be a data frame with unique column names.", call. = FALSE)
  if (!nrow(table)) return(NULL)
  column <- function(aliases) {
    id <- intersect(aliases, names(table))
    if (!length(id)) stop("`", arg, "` needs a ", aliases[1L], " column.", call. = FALSE)
    table[[id[1L]]]
  }
  facet <- as.character(column(c("Facet", "facet")))
  if (!is.null(person)) facet[which(facet == person)] <- person_key
  level <- trimws(.mfrm_id_labels(column(c("Level", "level", "Element", "element")),
                                 paste0(arg, "$Level")))
  raw_value <- if (groups) column(c("GroupValue", "Value", "Anchor", "value", "anchor")) else
    column(c("Anchor", "anchor", "Value", "value", "Estimate"))
  value <- .mfrm_anchor_values(raw_value, arg)
  if (any(!facet %in% names(levels)) || anyNA(level) || any(!nzchar(level)) || any(!is.finite(value))) {
    stop("`", arg, "` requires model facet names, valid level IDs and finite anchor values.", call. = FALSE)
  }
  if (any(dummy[match(facet, names(levels))] == 1L))
    stop("`", arg, "` cannot constrain a dummy facet.", call. = FALSE)
  present <- vapply(seq_along(level), function(i) level[i] %in% levels[[facet[i]]], logical(1))
  if (!groups) {
    d <- unique(data.frame(Facet = facet, Level = level, Anchor = value,
                           Status = ifelse(present, "applied", "not_observed")))
    if (anyDuplicated(d[c("Facet", "Level")]))
      stop("Conflicting duplicate fixed anchors for the same facet and level.", call. = FALSE)
    return(d)
  }
  group <- .mfrm_id_labels(column(c("Group", "group")), "group_anchors$Group")
  if (anyNA(group) || any(!nzchar(group)))
    stop("`group_anchors` requires nonblank group IDs.", call. = FALSE)
  for (i in split(seq_along(group), .mfrm_mvgt_group(list(factor(facet), factor(group))))) {
    if (length(unique(value[i])) != 1L)
      stop("Each `group_anchors` group must declare a single finite `GroupValue`.", call. = FALSE)
    if (any(present[i]) && !all(present[i]))
      stop("Partially observed `group_anchors` group '", group[i[1L]],
           "' on facet '", facet[i[1L]], "'. Its declared mean needs all member levels.", call. = FALSE)
  }
  unique(data.frame(Facet = facet, Level = level, Group = group, GroupValue = value,
                    Status = ifelse(present, "applied", "not_observed")))
}

# NULL denotes one shared ladder. Score bounds never select a model.
.mfrm_step_owner <- function(model, step_facet, facets, slope_facet) {
  if (!is.null(step_facet)) {
    if (!is.character(step_facet) || !is.null(dim(step_facet)) ||
        length(step_facet) != 1L || is.na(step_facet) || !nzchar(trimws(step_facet))) {
      stop("`step_facet` must be a single non-empty facet name or NULL. ",
           "For shared GMFRM steps use `step_facet = \"Common\"`. ",
           "Only `slope_facet` can name multiple slope families.", call. = FALSE)
    }
    step_facet <- unname(step_facet)
    if (model != "PCM" && step_facet %in% c("Common", "RSM")) return(NULL)
    if (model == "RSM")
      stop("RSM uses shared thresholds. Omit `step_facet` for RSM, or use ",
           "`model = 'PCM'` with `step_facet = '", step_facet, "'` for separate thresholds.", call. = FALSE)
    if (!step_facet %in% facets)
      stop("`step_facet` ('", step_facet, "') must be one of `facets`.", call. = FALSE)
    return(step_facet)
  }
  if (model == "RSM") return(NULL)
  if (model == "GPCM" && length(slope_facet)) {
    slopes <- unique(as.character(slope_facet))
    if (any(!slopes %in% facets))
      stop("`slope_facet` must name one or more facets declared in `facets`.", call. = FALSE)
    return(slopes[length(slopes)])
  }
  facets[length(facets)]
}

.mfrm_validate_category_support_df <- function(category_support) {
  if (is.null(category_support)) return(invisible(NULL))
  if (!is.data.frame(category_support) || nrow(category_support) == 0L ||
      !all(c("Min", "Max") %in% names(category_support))) {
    stop("`category_support` must be a non-empty data.frame containing columns `Level` (for PCM), `Min`, and `Max`.", call. = FALSE)
  }
  .mfrm_check_columns(category_support, c("Level", "Min", "Max"), "`category_support`")
  for (cs_nm in c("Min", "Max")) {
    cs_v <- category_support[[cs_nm]]
    if (!is.numeric(cs_v) || is.factor(cs_v) || is.object(cs_v) || is.complex(cs_v) ||
        !is.null(dim(cs_v)) || any(!is.finite(cs_v)) || any(cs_v != round(cs_v))) {
      stop("`category_support$", cs_nm, "` must contain plain finite integer rubric scores; factor or character columns are not coerced.", call. = FALSE)
    }
  }
  invisible(category_support)
}

.mfrm_support_levels <- function(support, shared) {
  ids <- if ("Level" %in% names(support)) .mfrm_id_labels(support$Level, "category_support$Level") else
    rep("Common", nrow(support))
  if (shared) ids[ids %in% c("shared", "Shared", "COMMON", "common")] <- "Common"
  if (anyDuplicated(ids)) stop("Duplicate `Level` entries in `category_support`.", call. = FALSE)
  ids
}

.mfrm_support_error <- function(score, row, lower, upper, level) {
  sprintf("Observed score %g at input row %d violates declared `category_support` [%g, %g] for Level '%s'.",
          score, row, lower, upper, level)
}

.mfrm_validate_bias_facets <- function(bias_facets, base_facets) {
  if (is.null(bias_facets)) return(c(-1L, -1L))
  if (!is.character(bias_facets) || is.object(bias_facets) || length(bias_facets) != 2L ||
      anyNA(bias_facets) || bias_facets[1L] == bias_facets[2L] || any(!bias_facets %in% base_facets)) {
    stop("`bias_facets` must name two distinct facets included in `facets`.", call. = FALSE)
  }
  match(bias_facets, base_facets) - 1L
}

.mfrm_encode_dataset <- function(data,
                                      person,
                                      facets,
                                      score,
                                      model = "RSM",
                                      step_facet = NULL,
                                      slope_facet = NULL,
                                      slope_reference = NULL,
                                      slope_type = "full_predictor",
                                      gpcm_mml_identification = "free_population",
                                      gpcm_scale_unit = "auto",
                                      method_in = "MML",
                                      rating_min = NULL,
                                      rating_max = NULL,
                                      weight = NULL,
                                      anchors = NULL,
                                      group_anchors = NULL,
                                      dummy_facets = NULL,
                                      noncenter_facet = "Person",
                                      positive_facets = NULL,
                                      centering_scope = "auto",
                                      population_formula = NULL,
                                      person_data = NULL,
                                      person_id = NULL,
                                      population_sd = NULL,
                                      step_constraints = NULL,
                                      category_support = NULL,
                                      category_policy = NULL,
                                      facet_formulas = NULL,
                                      facet_data = NULL,
                                      facet_interactions = NULL,
                                      interaction_policy = "strict",
                                      on_unmatched_anchor = "error", repeated_ratings = "review", missing_codes = NULL,
                                      caller = "fit_mfrm()",
                                      rating_min_declared = !is.null(rating_min),
                                      rating_max_declared = !is.null(rating_max)) {
  if (!is.data.frame(data) || nrow(data) == 0L) {
    stop("`data` must be a non-empty data.frame.", call. = FALSE)
  }
  if (!is.null(category_policy)) {
    if (!is.character(category_policy) || is.object(category_policy) || length(category_policy) != 1L || is.na(category_policy)) {
      stop("`category_policy` must be NULL, 'preserve' or 'collapse'.", call. = FALSE)
    }
    cp <- match.arg(category_policy, c("preserve", "collapse"))
    if (identical(cp, "collapse")) {
      stop("`category_policy = 'collapse'` is only supported for exploratory summaries in `describe_mfrm_data()`. ",
           caller, " requires `category_policy = 'preserve'` so unobserved intermediate rubric categories retain their step spacing; recode scores explicitly upstream if you intend to merge categories.",
           call. = FALSE)
    }
  }
  if (!is.character(person) || is.object(person) || length(person) != 1L || is.na(person) || !nzchar(trimws(person))) {
    stop("`person` must be a single column name.", call. = FALSE)
  }
  if (!is.character(facets) || is.object(facets) || length(facets) < 1L || anyNA(facets) ||
      any(!nzchar(trimws(facets))) || anyDuplicated(facets) || person %in% facets ||
      (!is.null(score) && length(score) == 1L && !is.na(score) && score %in% c(person, facets)) ||
      (!is.null(weight) && length(weight) == 1L && !is.na(weight) && weight %in% c(person, facets, score))) {
    stop("`facets` must be a non-empty character vector of distinct non-person facet column names.", call. = FALSE)
  }
  model_up <- toupper(model[1L])
  owner <- .mfrm_step_owner(model_up, step_facet, facets, slope_facet)
  if (!is.null(step_facet)) step_facet <- unname(step_facet)
  .mfrm_validate_category_support_df(category_support)
  req_cols <- c(person, facets, score, weight)
  miss_cols <- setdiff(req_cols, names(data))
  if (length(miss_cols) > 0L) {
    stop("Missing column(s) in `data`: ", paste(miss_cols, collapse = ", "), ".", call. = FALSE)
  }

  repeated_ratings <- match.arg(repeated_ratings, c("review", "independent"))
  recoded <- .mfrm_recode_fit_input(data, person, facets, score, missing_codes)
  input <- .mfrm_ingest_ratings(recoded, person, facets, score, weight)
  row_events <- .mfrm_row_events(data, recoded, input, c(person, facets), score, weight, repeated_ratings)
  data <- input$data
  keep <- input$keep
  raw_y <- input$score
  w_vec <- input$weights
  if (any(!keep)) warning("Omitted ", sum(!keep), " rating row(s). First row: ", which(!keep)[1L],
    ". Missing IDs: ", sum(!stats::complete.cases(data[c(person, facets)])), ", missing scores: ", sum(is.na(raw_y)),
    ", missing weights: ", sum(is.na(w_vec)), ", zero weights: ", sum(w_vec == 0, na.rm = TRUE), ".", call. = FALSE)
  if (any(input$trimmed)) warning("Trimmed whitespace in rating IDs: ", paste(names(input$trimmed)[input$trimmed > 0], collapse = ", "), ".", call. = FALSE)
  if (identical(method_in, "CML") && any(w_vec[keep] != 1)) {
    stop("CML requires unit observation weights for retained ratings.", call. = FALSE)
  }
  if (!all(keep)) {
    data <- data[keep, , drop = FALSE]
    raw_y <- raw_y[keep]
    w_vec <- w_vec[keep]
  }
  if (nrow(data) == 0L) {
    stop("No complete finite rating rows remain after omitting missing values.", call. = FALSE)
  }

  rmin_declared <- isTRUE(rating_min_declared)
  rmax_declared <- isTRUE(rating_max_declared)
  rmin <- if (!is.null(rating_min)) rating_min else min(round(raw_y))
  rmax <- if (!is.null(rating_max)) rating_max else max(round(raw_y))
  if (!is.null(category_support)) {
    if (is.null(rating_min)) {
      rmin <- min(rmin, min(as.double(category_support$Min)))
    }
    if (is.null(rating_max)) {
      rmax <- max(rmax, max(as.double(category_support$Max)))
    }
  }
  cs_covers_all <- FALSE
  if (!is.null(category_support)) {
    if (is.null(owner)) {
      cs_covers_all <- TRUE
    } else if ("Level" %in% names(category_support)) {
      obs_owners <- unique(as.character(data[[owner]]))
      cs_owners <- unique(as.character(category_support$Level))
      cs_covers_all <- length(obs_owners) > 0L && all(obs_owners %in% cs_owners)
    }
  }
  rmin_cs <- cs_covers_all && min(as.double(category_support$Min)) <= min(round(raw_y))
  rmax_cs <- cs_covers_all && max(as.double(category_support$Max)) >= max(round(raw_y))
  rmin_source <- if (rmin_declared || rmin_cs) "declared" else "observed"
  rmax_source <- if (rmax_declared || rmax_cs) "declared" else "observed"
  rating_range_source <- if (rmin_source == "declared" && rmax_source == "declared") {
    "declared"
  } else if (rmin_source == "observed" && rmax_source == "observed") {
    "observed"
  } else {
    "partly_declared"
  }
  rmin <- .mfrm_validate_rating_bound(rmin, "rating_min")
  rmax <- .mfrm_validate_rating_bound(rmax, "rating_max")
  if (rmax <= rmin || rmax - rmin >= .Machine$integer.max) {
    stop("`rating_min` and `rating_max` must define a supported integer span with `rating_max > rating_min`.", call. = FALSE)
  }
  if (any(abs(raw_y - round(raw_y)) > 1e-8)) {
    stop("Observed scores must be integer-valued categories.", call. = FALSE)
  }
  outside <- which(round(raw_y) < rmin | round(raw_y) > rmax)
  if (length(outside)) {
    stop("Observed scores fall outside [`rating_min`, `rating_max`]: ", raw_y[outside[1L]], " at input row ", which(keep)[outside[1L]], ".", call. = FALSE)
  }
  .mfrm_warn_score_gap(raw_y, which(keep))
  duplicate_rows <- row_events$InputRow[row_events$Reason %in% c("independent_repeat", "repeated_cell")]
  if (length(duplicate_rows) && repeated_ratings == "review") {
    cand_cols <- setdiff(names(data), c(person, facets, score, weight))
    omitted_facets <- character(0)
    for (cc in cand_cols) {
      v_cc <- data[[cc]]
      if (!is.atomic(v_cc) || !is.null(dim(v_cc)) || is.numeric(v_cc) && any(abs(v_cc - round(v_cc)) > 1e-8, na.rm = TRUE)) next
      n_lv <- length(unique(v_cc[!is.na(v_cc)]))
      if (n_lv >= 2L && n_lv < nrow(data)) {
        dup_after <- sum(duplicated(data[, c(person, facets, cc), drop = FALSE]))
        if (dup_after < length(duplicate_rows)) omitted_facets <- c(omitted_facets, cc)
      }
    }
    facet_hint <- if (length(omitted_facets)) {
      paste0(" Unused column(s) in `data` that distinguish these rows: ",
             paste(omitted_facets, collapse = ", "),
             ". Did you omit a facet in `facets = c(...)`?")
    }
    warning("Repeated person-facet cells: ", length(duplicate_rows), " additional rating row(s).", facet_hint,
            " Check InputRow in the row events against the scoring records before treating repeats as independent. See ?mfrmr_messages.",
            call. = FALSE)
  }
  score0 <- as.integer(round(raw_y) - rmin)
  n_cat <- as.integer(rmax - rmin + 1)
  K <- n_cat - 1L

  p_chr <- as.character(data[[person]])
  p_levels <- .mfrm_sort_levels(data[[person]])
  person0 <- match(p_chr, p_levels) - 1L
  n_person <- length(p_levels)

  base_facets <- as.character(facets)
  n_base_facets <- length(base_facets)
  facet_levels <- vector("list", n_base_facets)
  names(facet_levels) <- base_facets
  facet_n_levels <- integer(n_base_facets)
  facet_mat0 <- matrix(0L, nrow = nrow(data), ncol = n_base_facets)
  for (f in seq_len(n_base_facets)) {
    fc <- base_facets[f]
    lv <- .mfrm_sort_levels(data[[fc]])
    facet_levels[[f]] <- lv
    facet_n_levels[f] <- length(lv)
    facet_mat0[, f] <- match(as.character(data[[fc]]), lv) - 1L
  }

  if (!is.null(positive_facets)) {
    if (!is.character(positive_facets) || is.object(positive_facets) || anyNA(positive_facets) ||
        any(!positive_facets %in% base_facets)) {
      stop("`positive_facets` must name facet(s) included in `facets`.", call. = FALSE)
    }
  }
  if (!is.null(dummy_facets)) {
    if (!is.character(dummy_facets) || is.object(dummy_facets) || anyNA(dummy_facets) ||
        any(!dummy_facets %in% base_facets)) {
      stop("`dummy_facets` must name facet(s) included in `facets`.", call. = FALSE)
    }
  }
  if (!is.null(noncenter_facet)) {
    if (!is.character(noncenter_facet) || is.object(noncenter_facet) || length(noncenter_facet) < 1L ||
        anyNA(noncenter_facet)) {
      stop("`noncenter_facet` must name 'Person' or facet(s) included in `facets`.", call. = FALSE)
    }
    nc_norm <- ifelse(noncenter_facet == person & !(person %in% base_facets), "Person", noncenter_facet)
    if (any(!nc_norm %in% c("Person", base_facets))) {
      stop("`noncenter_facet` must name 'Person' or facet(s) included in `facets`.", call. = FALSE)
    }
    if (!is.null(dummy_facets) && any(intersect(nc_norm, dummy_facets) %in% base_facets)) {
      stop("`noncenter_facet` cannot designate a facet fixed at zero in `dummy_facets`.", call. = FALSE)
    }
    noncenter_chr <- nc_norm
  } else {
    noncenter_chr <- "Person"
  }
  facet_signs <- ifelse(base_facets %in% positive_facets, 1.0, -1.0)
  facet_dummy <- as.integer(base_facets %in% dummy_facets)
  facet_noncenter <- as.integer(base_facets %in% setdiff(noncenter_chr, "Person"))
  cscope_int <- if (identical(centering_scope, "facet")) 1L else 0L

  anchor_fixed <- vector("list", n_base_facets)
  anchor_val <- vector("list", n_base_facets)
  for (f in seq_len(n_base_facets)) {
    anchor_fixed[[f]] <- integer(facet_n_levels[f])
    anchor_val[[f]] <- numeric(facet_n_levels[f])
  }
  # "Person" is the export label unless it already names a non-person facet.
  person_key <- if ("Person" %in% base_facets) person else "Person"
  anchor_levels <- c(facet_levels, stats::setNames(list(p_levels), person_key))
  anchor_input <- .mfrm_anchor_input(anchors, anchor_levels, c(facet_dummy, 0L),
                                     person = person, person_key = person_key)
  person_rows <- which(anchor_input$Facet == person_key)
  if (length(person_rows) && caller != "check_mfrm_connectivity()" &&
      (!method_in %in% c("JML", "MML") || !model %in% c("RSM", "PCM")))
    stop("Individual ability anchors require ordinary RSM/PCM JML or MML. CML conditions on person totals and GPCM/penalized models are not supported.", call. = FALSE)
  group_input <- .mfrm_anchor_input(group_anchors, facet_levels, facet_dummy, groups = TRUE)
  on_unmatched_anchor <- match.arg(on_unmatched_anchor, c("error", "warn"))
  for (requested in list(anchor_input, group_input)) {
    missing <- which(requested$Status == "not_observed")
    if (length(missing)) {
      details <- vapply(missing, function(i) {
        facet <- requested$Facet[i]
        level <- requested$Level[i]
        candidates <- anchor_levels[[facet]]
        nearest <- head(candidates[order(as.numeric(utils::adist(level, candidates)))], 3L)
        paste0(facet, "/", level, " (observed candidates: ", paste(nearest, collapse = ", "), ")")
      }, character(1))
      msg <- paste("Unmatched anchor in retained ratings:", paste(details, collapse = "; "))
      if (on_unmatched_anchor == "error") stop(msg, call. = FALSE)
      warning(msg, call. = FALSE)
    }
  }
  applied <- which(anchor_input$Status == "applied")
  fixed_persons <- intersect(applied, person_rows)
  person_anchor <- NULL
  if (length(fixed_persons)) {
    person_anchor <- rep(NA_real_, n_person)
    person_anchor[match(anchor_input$Level[fixed_persons], p_levels)] <- anchor_input$Anchor[fixed_persons]
    # External abilities set the origin. Let the first active facet carry its
    # absolute location unless the caller chose another identification.
    if (centering_scope == "auto" && identical(noncenter_chr, "Person") && any(!facet_dummy))
      facet_noncenter[which(!facet_dummy)[1L]] <- 1L
  }
  for (r in setdiff(applied, person_rows)) {
    fidx <- match(anchor_input$Facet[r], base_facets)
    lidx <- match(anchor_input$Level[r], facet_levels[[fidx]])
    anchor_fixed[[fidx]][lidx] <- 1L
    anchor_val[[fidx]][lidx] <- anchor_input$Anchor[r]
  }
  group_anchors <- if (any(group_input$Status == "applied"))
    group_input[group_input$Status == "applied", c("Facet", "Level", "Group", "GroupValue")]

  # Custom affine facet maps: Explanatory RSM/PCM/GPCM & group_anchors
  has_custom_facet_map <- integer(n_base_facets)
  custom_facet_q <- integer(n_base_facets)
  custom_facet_d0 <- lapply(facet_n_levels, numeric)
  custom_facet_B <- lapply(facet_n_levels, function(L) matrix(0.0, nrow = L, ncol = 0L))
  custom_facet_anchored <- vector("list", n_base_facets)
  group_anchor_meta <- list()
  explanatory_meta <- list()

  # Known abilities are handled separately and have no facet matrix column.
  anchored_facets <- intersect(c(anchor_input$Facet[anchor_input$Status == "applied"],
                                group_anchors$Facet), base_facets)
  if (identical(centering_scope, "auto")) {
    # An applied element or group mean fixes this facet's location.
    facet_noncenter[base_facets %in% anchored_facets] <- 1L
  }
  # For 2+ family GPCM under fixed N(0,1) without anchors or population_formula,
  # absorb grand location mean into the free-slope facet when noncenter_facet == "Person"
  if (identical(model_up, "GPCM") && identical(toupper(method_in[1L]), "MML") &&
      length(slope_facet) >= 2L && identical(noncenter_chr, "Person") &&
      is.null(population_formula) &&
      all(vapply(anchor_fixed, function(x) all(x == 0L), logical(1))) &&
      is.null(group_anchors)) {
    s_ref_tmp <- if (is.null(slope_reference)) slope_facet[1L] else as.character(slope_reference)[1L]
    s_free_tmp <- setdiff(as.character(slope_facet), s_ref_tmp)[1L]
    f_nc_auto <- match(s_free_tmp, base_facets)
    if (!is.na(f_nc_auto)) facet_noncenter[f_nc_auto] <- 1L
  }

  if (!is.null(group_anchors)) {
    for (fnm in unique(group_anchors$Facet)) {
      fidx <- match(fnm, base_facets)
      if (!is.null(facet_formulas) && fnm %in% names(facet_formulas)) {
        stop("Cannot combine `group_anchors` and `facet_formulas` on the same facet ('", fnm, "').", call. = FALSE)
      }
      g_sub <- group_anchors[group_anchors$Facet == fnm, , drop = FALSE]
      ga_map <- .mfrm_build_cpp_group_anchor_map(
        levels_f = facet_levels[[fidx]],
        anchor_fixed_f = anchor_fixed[[fidx]],
        anchor_val_f = anchor_val[[fidx]],
        group_rows = g_sub,
        is_noncenter = (facet_noncenter[fidx] == 1L),
        centering_scope = centering_scope
      )
      has_custom_facet_map[fidx] <- 1L
      custom_facet_q[fidx] <- ga_map$q
      custom_facet_d0[[fidx]] <- ga_map$d0
      custom_facet_B[[fidx]] <- ga_map$B
      custom_facet_anchored[[fidx]] <- ga_map$anchored_mask
      group_anchor_meta[[fnm]] <- list(facet = fnm, facet_idx = fidx, q = ga_map$q)
    }
  }

  if (!is.null(facet_formulas)) {
    if (!is.list(facet_formulas) || is.null(names(facet_formulas)) ||
        any(!names(facet_formulas) %in% base_facets)) {
      stop("`facet_formulas` must be a named list of one-sided formulas keyed by `facets`.", call. = FALSE)
    }
    for (fnm in names(facet_formulas)) {
      fidx <- match(fnm, base_facets)
      if (facet_dummy[fidx] == 1L) {
        stop("Cannot specify `facet_formulas` on dummy facet '", fnm, "'.", call. = FALSE)
      }
      if (any(anchor_fixed[[fidx]] == 1L)) {
        stop("Cannot combine fixed `anchors` and `facet_formulas` on the same facet ('", fnm, "').", call. = FALSE)
      }
      fml <- facet_formulas[[fnm]]
      if (!inherits(fml, "formula")) {
        stop("`facet_formulas[['", fnm, "']]` must be a one-sided formula.", call. = FALSE)
      }
      lvs <- facet_levels[[fidx]]
      Lf <- length(lvs)
      fdf <- if (!is.null(facet_data) && is.list(facet_data) && !is.data.frame(facet_data)) {
        facet_data[[fnm]]
      } else if (is.data.frame(facet_data)) {
        facet_data
      } else {
        NULL
      }
      if (is.null(fdf) || !is.data.frame(fdf)) {
        stop("`facet_data` must supply a data.frame of element covariates for facet '", fnm, "'.", call. = FALSE)
      }
      id_col <- intersect(c(fnm, "Level", "Element"), names(fdf))[1L]
      if (!is.na(id_col)) {
        .mfrm_check_columns(fdf, id_col, "`facet_data`")
        m_idx <- match(lvs, .mfrm_unique_covariate_ids(fdf[[id_col]],
          paste0("`facet_data` for facet '", fnm, "'")))
      } else if (!is.null(rownames(fdf))) {
        m_idx <- match(lvs, rownames(fdf))
      } else {
        stop("`facet_data[['", fnm, "']]` must include column '", fnm, "' or `'Level'`.", call. = FALSE)
      }
      if (anyNA(m_idx)) {
        stop("`facet_data[['", fnm, "']]` is missing observed level(s): ",
             paste(lvs[is.na(m_idx)], collapse = ", "), ".", call. = FALSE)
      }
      fdf_ord <- fdf[m_idx, , drop = FALSE]
      tt <- stats::delete.response(stats::terms(fml))
      .mfrm_require_covariates(tt, fdf_ord, "`facet_data`")
      mf_f <- stats::model.frame(tt, data = fdf_ord, na.action = stats::na.pass)
      tt <- attr(mf_f, "terms", exact = TRUE)
      xlev_f <- stats::.getXlevels(tt, mf_f)
      mm <- stats::model.matrix(tt, data = mf_f)
      contr_f <- attr(mm, "contrasts", exact = TRUE)
      if (any(!is.finite(mm))) {
        stop("Covariate design matrix for facet '", fnm, "' contains missing or non-finite values.", call. = FALSE)
      }
      is_centered <- (facet_noncenter[fidx] == 0L)
      col_means <- numeric(0)
      if (is_centered) {
        keep_c <- colnames(mm) != "(Intercept)"
        mm <- mm[, keep_c, drop = FALSE]
        if (ncol(mm) == 0L) {
          stop("Centered explanatory formula for facet '", fnm, "' has no non-intercept predictors.", call. = FALSE)
        }
        col_means <- colMeans(mm)
        mm <- sweep(mm, 2L, col_means, "-")
        max_q <- Lf - 1L
      } else {
        max_q <- Lf
      }
      qr_mm <- qr(mm)
      if (ncol(mm) > max_q || qr_mm$rank < ncol(mm)) {
        stop(
          sprintf(
            "Explanatory design matrix for facet '%s' is rank-deficient or overparameterized (ncol = %d, rank = %d, max identifiable = %d).",
            fnm, ncol(mm), qr_mm$rank, max_q
          ),
          call. = FALSE
        )
      }
      storage.mode(mm) <- "double"
      has_custom_facet_map[fidx] <- 1L
      custom_facet_q[fidx] <- ncol(mm)
      custom_facet_d0[[fidx]] <- numeric(Lf)
      custom_facet_B[[fidx]] <- mm
      explanatory_meta[[fnm]] <- list(
        facet = fnm,
        facet_idx = fidx,
        formula = fml,
        terms = tt,
        xlevels = xlev_f,
        contrasts = contr_f,
        centered = is_centered,
        col_means = col_means,
        colnames = colnames(mm),
        B = mm
      )
    }
  }

  # Optional joint facet_interactions: append synthetic zero-margin Kronecker facets
  interaction_policy <- match.arg(interaction_policy %||% "strict", c("strict", "observed_cells", "regularized"))
  facet_is_interaction <- integer(length(base_facets))
  interaction_meta <- list()
  all_facets <- base_facets
  if (!is.null(facet_interactions)) {
    int_pairs <- if (is.character(facet_interactions) && length(facet_interactions) == 2L) {
      list(facet_interactions)
    } else if (is.list(facet_interactions)) {
      facet_interactions
    } else {
      stop("`facet_interactions` must be a list of length-2 facet name vectors.", call. = FALSE)
    }
    for (pr in int_pairs) {
      pr <- as.character(pr)
      if (length(pr) != 2L || anyDuplicated(pr) || any(!pr %in% base_facets)) {
        stop("Each entry in `facet_interactions` must name two distinct facets in `facets`.", call. = FALSE)
      }
      fa <- match(pr[1L], base_facets)
      fb <- match(pr[2L], base_facets)
      La <- facet_n_levels[fa]
      Lb <- facet_n_levels[fb]
      int_name <- .mfrm_interaction_name(pr, c(La, Lb), all_facets, interaction_meta)
      sum_zero_basis <- function(L) {
        B <- rbind(diag(1.0, L - 1L), rep(-1.0, L - 1L))
        B
      }
      cell_levels <- as.vector(t(outer(facet_levels[[fa]], facet_levels[[fb]], paste, sep = ":")))
      cell_idx0 <- facet_mat0[, fa] * Lb + facet_mat0[, fb]
      obs_counts <- tabulate(cell_idx0[w_vec > 0] + 1L, nbins = La * Lb)
      obs_mask <- obs_counts > 0L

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
        Ba <- sum_zero_basis(La)
        Bb <- sum_zero_basis(Lb)
        # Kronecker basis over cell index l = la * Lb + lb (0-based, row-major)
        B_ab <- kronecker(Ba, Bb)
      }
      storage.mode(B_ab) <- "double"

      all_facets <- c(all_facets, int_name)
      facet_levels[[int_name]] <- cell_levels
      facet_n_levels <- c(facet_n_levels, La * Lb)
      facet_mat0 <- cbind(facet_mat0, as.integer(cell_idx0))
      # Sign matches FacetA orientation so positive interaction = higher severity/difficulty when sign=-1
      facet_signs <- c(facet_signs, facet_signs[fa])
      facet_dummy <- c(facet_dummy, 0L)
      facet_noncenter <- c(facet_noncenter, 0L)
      facet_is_interaction <- c(facet_is_interaction, 1L)
      anchor_fixed[[length(all_facets)]] <- integer(La * Lb)
      anchor_val[[length(all_facets)]] <- numeric(La * Lb)
      has_custom_facet_map <- c(has_custom_facet_map, 1L)
      custom_facet_q <- c(custom_facet_q, ncol(B_ab))
      custom_facet_d0[[length(all_facets)]] <- numeric(La * Lb)
      custom_facet_B[[length(all_facets)]] <- B_ab
      custom_facet_anchored[[length(all_facets)]] <- integer(La * Lb)

      interaction_meta[[int_name]] <- list(
        name = int_name,
        facet_a = pr[1L],
        facet_b = pr[2L],
        facet_idx = length(all_facets),
        levels_a = rep(facet_levels[[fa]], each = Lb),
        levels_b = rep(facet_levels[[fb]], times = La),
        cell_levels = cell_levels,
        q = ncol(B_ab),
        B = B_ab,
        policy = interaction_policy,
        observed_cells = obs_mask
      )
    }
  }

  # A constant shift is possible only in the column space of a free facet.
  # Group means and explanatory designs can remove it from a noncentered map.
  free_facet_origin <- any(vapply(which(facet_noncenter == 1L), function(f) {
    if (!has_custom_facet_map[f]) return(!any(anchor_fixed[[f]] == 1L))
    B <- custom_facet_B[[f]]
    ncol(B) > 0L && qr(cbind(B, 1))$rank == qr(B)$rank
  }, logical(1)))

  # Step facet & GPCM / GMFRM slope design compilation
  is_gpcm <- identical(model_up, "GPCM")
  if (is_gpcm && toupper(method_in[1L]) %in% c("CML", "JML_JEFFREYS")) {
    stop("`model = 'GPCM'` does not have a valid parameter-free sufficient statistic for CML or Jeffreys JML; use `method = 'MML'` (recommended) or `'JML'`.", call. = FALSE)
  }

  n_slope_facets <- 0L
  slope_formula_code <- 0L
  slope_facets0 <- integer(0)
  slope_q <- integer(0)
  slope_d0 <- list()
  slope_B <- list()
  slope_fixed <- list()
  slope_facet_names <- character(0)
  slope_type <- match.arg(slope_type[1L], c("full_predictor", "ability_only"))
  gpcm_id <- match.arg(gpcm_mml_identification[1L],
                       c("free_population", "fixed_standard_normal", "unconstrained_slopes"))
  gpcm_scale_unit <- match.arg(gpcm_scale_unit[1L], c("auto", "constraints"))

  if (is_gpcm) {
    sf_in <- if (is.null(slope_facet)) {
      if (!is.null(step_facet) && step_facet %in% base_facets) step_facet else base_facets[length(base_facets)]
    } else {
      unique(as.character(slope_facet))
    }
    if (length(sf_in) < 1L || any(!sf_in %in% base_facets)) {
      stop("`slope_facet` must name one or more facets declared in `facets`.", call. = FALSE)
    }
    if (any(facet_dummy[match(sf_in, base_facets)] == 1L)) {
      stop("Cannot estimate discrimination slopes on `dummy_facets`.", call. = FALSE)
    }
    slope_facet_names <- sf_in
    n_slope_facets <- length(sf_in)
    slope_facets0 <- as.integer(match(sf_in, base_facets) - 1L)
    slope_formula_code <- if (identical(slope_type, "ability_only")) 1L else 0L

    s_ref <- if (is.null(slope_reference)) sf_in[1L] else as.character(slope_reference)[1L]
    if (!s_ref %in% sf_in) {
      stop("`slope_reference` ('", s_ref, "') must be one of `slope_facet`.", call. = FALSE)
    }

    # Two or more slope families default to a fixed N(0, 1) cohort while an
    # unanchored non-reference facet carries the overall location. An applied
    # element or group anchor sets a facet origin instead, so the cohort mean
    # is estimated, as for RSM/PCM and one slope family. The SD is then
    # estimated and the slope constraints below fix the scale. Supplying
    # `population_sd` keeps a fixed cohort distribution.
    if (identical(toupper(method_in[1L]), "MML") && n_slope_facets >= 2L && is.null(population_formula) &&
        is.null(population_sd) && length(anchored_facets) && !free_facet_origin) {
      population_formula <- ~ 1
      environment(population_formula) <- baseenv()
      person_data <- NULL
    }

    for (s in seq_len(n_slope_facets)) {
      fnm_s <- sf_in[s]
      f_idx_s <- slope_facets0[s] + 1L
      Ls <- facet_n_levels[f_idx_s]
      # Determine whether family s is constrained to GM(alpha) = 1 (sum(log_alpha) = 0) or free
      is_constrained_gm1 <- if (!identical(toupper(method_in[1L]), "MML")) {
        TRUE
      } else if (n_slope_facets == 1L) {
        !identical(gpcm_id, "unconstrained_slopes")
      } else {
        # For 2+ slope families under fixed N(0,1): reference family (and any 3rd+) has GM=1;
        # the primary non-reference family is free on the N(0,1) latent scale!
        non_ref <- setdiff(sf_in, s_ref)
        !(identical(fnm_s, non_ref[1L]) && is.null(population_formula))
      }
      slope_d0[[s]] <- numeric(Ls)
      if (is_constrained_gm1) {
        if (Ls < 2L) {
          slope_q[s] <- 0L
          slope_B[[s]] <- matrix(0.0, nrow = Ls, ncol = 0L)
          slope_fixed[[s]] <- rep(1L, Ls)
        } else {
          qs <- Ls - 1L
          slope_q[s] <- qs
          Bs <- rbind(diag(1.0, qs), rep(-1.0, qs))
          storage.mode(Bs) <- "double"
          slope_B[[s]] <- Bs
          slope_fixed[[s]] <- integer(Ls)
        }
      } else {
        slope_q[s] <- Ls
        Bs <- diag(1.0, Ls)
        storage.mode(Bs) <- "double"
        slope_B[[s]] <- Bs
        slope_fixed[[s]] <- integer(Ls)
      }
    }

    if (identical(toupper(method_in[1L]), "MML") && n_slope_facets == 1L &&
        identical(gpcm_id, "free_population") && is.null(population_formula)) {
      population_formula <- if (free_facet_origin) ~ 0 else ~ 1
    }
  }

  model_code <- as.integer(!is.null(owner))
  step_f_idx <- if (is.null(owner)) -1L else match(owner, base_facets) - 1L

  step_owners <- if (model_code == 1L) facet_levels[[step_f_idx + 1L]] else "Common"
  n_step_groups <- length(step_owners)
  step_group0 <- if (model_code == 1L) as.integer(facet_mat0[, step_f_idx + 1L]) else integer(nrow(data))

  # Declarative category_support: per-owner [Min, Max] integer bounds
  step_cat_min <- integer(n_step_groups)
  step_cat_max <- rep(as.integer(K), n_step_groups)
  if (!is.null(category_support)) {
    if (!is.data.frame(category_support) || !all(c("Min", "Max") %in% names(category_support))) {
      stop("`category_support` must be a data.frame containing columns `Level` (for PCM), `Min`, and `Max`.", call. = FALSE)
    }
    lvl_cs <- .mfrm_support_levels(category_support, is.null(owner))
    bad_lv <- setdiff(lvl_cs, step_owners)
    if (length(bad_lv) > 0L) {
      stop("Unknown `Level`(s) in `category_support`: ", paste(bad_lv, collapse = ", "), ".", call. = FALSE)
    }
    for (r in seq_len(nrow(category_support))) {
      g <- match(lvl_cs[r], step_owners)
      mn <- as.numeric(category_support$Min[r])
      mx <- as.numeric(category_support$Max[r])
      if (!is.finite(mn) || !is.finite(mx) || mx <= mn ||
          abs(mn - round(mn)) > 1e-8 || abs(mx - round(mx)) > 1e-8 ||
          mn < rmin || mx > rmax) {
        stop(
          sprintf("Invalid `category_support` bounds [%g, %g] for Level '%s' (must be integers inside [%g, %g] with Max > Min).",
                  mn, mx, step_owners[g], rmin, rmax),
          call. = FALSE
        )
      }
      step_cat_min[g] <- as.integer(round(mn - rmin))
      step_cat_max[g] <- as.integer(round(mx - rmin))
    }
    # Check observed ratings obey declared category support
    obs_min_req <- step_cat_min[step_group0 + 1L]
    obs_max_req <- step_cat_max[step_group0 + 1L]
    viol <- which(score0 < obs_min_req | score0 > obs_max_req)
    if (length(viol) > 0L) {
      i0 <- viol[1L]
      g0 <- step_group0[i0] + 1L
      stop(.mfrm_support_error(raw_y[i0], which(keep)[i0], rmin + step_cat_min[g0],
                               rmin + step_cat_max[g0], step_owners[g0]), call. = FALSE)
    }
  }

  # Optional custom affine step map (`step_constraints`)
  has_custom_step_map <- FALSE
  custom_step_q <- 0L
  custom_step_d0 <- numeric(0)
  custom_step_B <- matrix(0.0, nrow = 0L, ncol = 0L)
  custom_step_fixed <- integer(0)
  step_map_info <- NULL

  if (!is.null(step_constraints)) {
    step_map_info <- .mfrm_build_cpp_step_map(
      step_constraints = step_constraints,
      owners = step_owners,
      rating_min = rmin,
      K = K,
      step_cat_min = step_cat_min,
      step_cat_max = step_cat_max
    )
    has_custom_step_map <- TRUE
    custom_step_q <- step_map_info$q
    custom_step_d0 <- step_map_info$d0
    custom_step_B <- step_map_info$B
    custom_step_fixed <- step_map_info$fixed
  }

  # GMFRM scale unit. Multiplying abilities by c and dividing every slope by c
  # (and, with full-predictor slopes, multiplying locations and steps by c)
  # leaves each category probability unchanged. One constraint must fix c:
  # distinct anchored locations or fixed nonzero steps (full predictor only),
  # a fixed population SD, or geometric-mean-one slopes on every family.
  scale_unit <- NULL
  if (is_gpcm) {
    is_mml_gpcm <- identical(toupper(method_in[1L]), "MML")
    unit_by_anchors <- identical(slope_formula_code, 0L) && .mfrm_anchors_fix_scale_unit(
      facet_levels = facet_levels, anchor_fixed = anchor_fixed, anchor_val = anchor_val,
      group_anchors = group_anchors, facet_noncenter = facet_noncenter, facet_dummy = facet_dummy,
      centering_scope = centering_scope,
      step_d0 = if (has_custom_step_map) custom_step_d0, step_B = if (has_custom_step_map) custom_step_B)
    released <- character(0)
    if (unit_by_anchors && identical(gpcm_scale_unit, "auto")) {
      # The anchors carry the unit, so the redundant scale constraint is
      # released: the slope geometric mean of a single (or the non-reference)
      # family, or the default fixed SD when a free facet origin keeps the
      # cohort mean at zero.
      if (!is_mml_gpcm) {
        released <- if (n_slope_facets == 1L) sf_in else setdiff(sf_in, s_ref)[1L]
      } else if (n_slope_facets == 1L && identical(gpcm_id, "free_population")) {
        released <- sf_in[1L]
      } else if (n_slope_facets >= 2L && !is.null(population_formula)) {
        released <- setdiff(sf_in, s_ref)[1L]
      } else if (n_slope_facets >= 2L && is.null(population_sd)) {
        population_formula <- ~ 0
        environment(population_formula) <- baseenv()
        person_data <- NULL
      }
      for (s in match(released, sf_in)) {
        Ls <- facet_n_levels[slope_facets0[s] + 1L]
        slope_q[s] <- Ls
        slope_B[[s]] <- matrix(diag(1.0, Ls), nrow = Ls)
        storage.mode(slope_B[[s]]) <- "double"
        slope_d0[[s]] <- numeric(Ls)
        slope_fixed[[s]] <- integer(Ls)
      }
    }
    sources <- c(
      anchors = unit_by_anchors,
      population_sd = is_mml_gpcm && is.null(population_formula),
      slope_geometric_mean = all(slope_q < facet_n_levels[slope_facets0 + 1L])
    )
    if (is_mml_gpcm && !any(sources)) {
      stop("The GMFRM scale is not identified: every slope family is free and the population SD is estimated, ",
           "so multiplying abilities", if (identical(slope_formula_code, 0L)) ", locations and steps",
           " by a constant and dividing the slopes by it leaves the likelihood unchanged. Fix the scale with ",
           "geometric-mean-one slopes (`gpcm_mml_identification = \"free_population\"`), by omitting ",
           "`population_formula` to keep the SD fixed",
           if (identical(slope_formula_code, 0L)) ", or by anchoring two distinct locations within a facet",
           ".", call. = FALSE)
    }
    if (sum(sources) > 1L && unit_by_anchors && identical(gpcm_scale_unit, "auto")) {
      warning("Distinct anchors fix the GMFRM scale unit and the ",
              paste(c(population_sd = "fixed population SD", slope_geometric_mean = "slope geometric mean")[
                names(sources)[sources][-1L]], collapse = " and "),
              " fixes it again. Estimates are conditional on this extra restriction.", call. = FALSE)
    }
    scale_unit <- list(policy = gpcm_scale_unit, sources = names(sources)[sources],
                       released_slope_family = if (length(released)) released)
  }

  pop_mode <- 0L
  pop_col_names <- character(0)
  pop_X_mat <- matrix(0.0, nrow = 0L, ncol = 0L)
  pop_terms <- NULL
  pop_xlevels <- NULL
  pop_contrasts <- NULL
  if (!is.null(population_sd) &&
      (!is.numeric(population_sd) || is.complex(population_sd) || !is.null(dim(population_sd)) ||
       length(population_sd) != 1L || !is.finite(population_sd) || population_sd <= 0)) {
    stop("`population_sd` must be NULL or a finite positive scalar.", call. = FALSE)
  }
  if (identical(method_in, "MML") && model_up == "GPCM" &&
      !is.null(population_formula) && !is.null(population_sd)) {
    stop("GPCM cannot combine a free-population specification with a fixed `population_sd`. Review `gpcm_mml_identification`.", call. = FALSE)
  }
  has_person_anchors <- length(person_anchor) > 0L && any(is.finite(person_anchor))
  all_persons_anchored <- has_person_anchors && all(is.finite(person_anchor))
  if (model_up %in% c("RSM", "PCM") && identical(method_in, "MML")) {
    if (all_persons_anchored) {
      if (!is.null(population_formula)) {
        stop("All observed persons have fixed ability anchors; `population_formula` cannot be estimated without unanchored persons.", call. = FALSE)
      }
    } else if (is.null(population_formula) && is.null(population_sd)) {
      population_formula <- if (free_facet_origin && !has_person_anchors) ~ 0 else ~ 1
      environment(population_formula) <- baseenv()
      person_data <- NULL
    }
  }
  if (!is.null(population_formula)) {
    pop_mode <- 1L
    population_formula <- tryCatch(stats::as.formula(population_formula), error = function(e) {
      stop("`population_formula` must be a one-sided formula such as `~ Group + SES`. Original error: ",
           conditionMessage(e), call. = FALSE)
    })
    if (length(population_formula) != 2L) {
      stop("`population_formula` must be a one-sided formula such as `~ Group + SES`.", call. = FALSE)
    }
    pop_terms <- stats::delete.response(stats::terms(population_formula))
    pop_vars <- all.vars(pop_terms)
    if (is.null(person_data)) {
      if (length(pop_vars) > 0L) {
        stop("`population_formula` references person covariate(s) (", paste(pop_vars, collapse = ", "),
             "), which require a one-row-per-person `person_data` data.frame containing `", person,
             "` and those covariate columns.", call. = FALSE)
      }
      pdata <- data.frame(.person_id = p_levels, stringsAsFactors = FALSE)
      names(pdata)[1L] <- person
    } else {
      if (!is.data.frame(person_data)) {
        stop("`person_data` must be a data.frame with one row per person when `population_formula` is supplied.", call. = FALSE)
      }
      pid_col <- if (is.null(person_id)) person else person_id
      if (!pid_col %in% names(person_data)) {
        stop("`person_data` must contain person ID column '", pid_col, "'.", call. = FALSE)
      }
      .mfrm_check_columns(person_data, c(pid_col, pop_vars))
      idx_m <- match(p_levels, .mfrm_unique_covariate_ids(person_data[[pid_col]], "`person_data`"))
      if (anyNA(idx_m)) {
        miss_p <- p_levels[is.na(idx_m)]
        prev_p <- paste(utils::head(miss_p, 5L), collapse = ", ")
        stop("`person_data` is missing ", length(miss_p), " observed Person ID(s): ",
             prev_p, if (length(miss_p) > 5L) ", ..." else ".", call. = FALSE)
      }
      pdata <- person_data[idx_m, , drop = FALSE]
      if (length(pop_vars) > 0L) {
        miss_cov <- setdiff(pop_vars, names(pdata))
        if (length(miss_cov) > 0L) {
          stop("`person_data` is missing column(s) referenced by `population_formula`: ",
               paste(miss_cov, collapse = ", "), ".", call. = FALSE)
        }
        bad_cols <- character(0)
        bad_mask <- rep(FALSE, nrow(pdata))
        for (cv in pop_vars) {
          vc <- pdata[[cv]]
          bad_c <- is.na(vc) |
            (is.numeric(vc) & !is.finite(vc)) |
            ((is.character(vc) | is.factor(vc)) & !nzchar(trimws(as.character(vc))))
          if (any(bad_c)) {
            bad_cols <- c(bad_cols, cv)
            bad_mask <- bad_mask | bad_c
          }
        }
        if (any(bad_mask)) {
          bad_ids <- p_levels[bad_mask]
          prev_ids <- paste(utils::head(bad_ids, 5L), collapse = ", ")
          stop("`person_data` contains missing or non-finite values in `population_formula` covariate(s) (",
               paste(bad_cols, collapse = ", "), ") for ", length(bad_ids), " person(s): ",
               prev_ids, if (length(bad_ids) > 5L) ", ..." else ".",
               " Remove or impute missing person covariates (and omit unmeasured persons from `data`) before calling `fit_mfrm()`.",
               call. = FALSE)
        }
      }
    }
    mf_pop <- tryCatch(stats::model.frame(pop_terms, data = pdata, na.action = stats::na.pass), error = function(e) {
      stop("Could not build latent-regression model frame from `person_data`: ", conditionMessage(e), call. = FALSE)
    })
    pop_terms <- attr(mf_pop, "terms", exact = TRUE)
    pop_xlevels <- stats::.getXlevels(pop_terms, mf_pop)
    mm <- tryCatch(stats::model.matrix(pop_terms, data = mf_pop), error = function(e) {
      stop("Could not build latent-regression design matrix from `person_data`: ", conditionMessage(e), call. = FALSE)
    })
    if (any(!is.finite(mm))) {
      bad_r <- which(rowSums(!is.finite(mm)) > 0L)
      bad_c <- colnames(mm)[colSums(!is.finite(mm)) > 0L]
      prev_ids <- paste(utils::head(p_levels[bad_r], 5L), collapse = ", ")
      stop("Latent-regression design matrix contains missing or non-finite values in term(s) (",
           paste(bad_c, collapse = ", "), ") for ", length(bad_r), " person(s): ",
           prev_ids, if (length(bad_r) > 5L) ", ..." else ".",
           " Check `population_formula` transformations and `person_data` before calling `fit_mfrm()`.",
           call. = FALSE)
    }
    pop_contrasts <- attr(mm, "contrasts", exact = TRUE)
    if (free_facet_origin && !has_person_anchors && "(Intercept)" %in% colnames(mm)) {
      mm <- mm[, colnames(mm) != "(Intercept)", drop = FALSE]
    }
    storage.mode(mm) <- "double"
    pop_X_mat <- mm
    pop_col_names <- colnames(mm)
    if (!is.null(population_sd) && !ncol(mm)) pop_mode <- 0L
  }

  partial_anchor_fixed_mean <- FALSE
  if (identical(method_in, "MML") && !all_persons_anchored && length(anchored_facets) && !free_facet_origin) {
    partial <- any(vapply(match(anchored_facets, base_facets), function(f) {
      if (has_custom_facet_map[f]) return(custom_facet_q[f] > 0L)
      any(anchor_fixed[[f]] == 0L)
    }, logical(1)))
    partial_anchor_fixed_mean <- partial &&
      (!ncol(pop_X_mat) || qr(cbind(pop_X_mat, 1))$rank > qr(pop_X_mat)$rank)
  }

  enc <- list(
    person_col = person,
    score_col = score,
    weight_col = weight,
    n_person = as.integer(n_person),
    person_levels = p_levels,
    base_facets = base_facets,
    facets = all_facets,
    facet_levels = facet_levels,
    facet_n_levels = as.integer(facet_n_levels),
    facet_signs = as.double(facet_signs),
    facet_dummy = as.integer(facet_dummy),
    facet_noncenter = as.integer(facet_noncenter),
    # A Laplace facet prior on an anchored facet is centred on the facet mean,
    # so moving the anchored origin moves the prior with it.
    facet_prior_centered = as.integer(base_facets %in% anchored_facets),
    facet_is_interaction = as.integer(facet_is_interaction),
    interaction_policy = interaction_policy,
    center_jml_persons = free_facet_origin, checked_extreme_order = TRUE,
    partial_anchor_fixed_mean = partial_anchor_fixed_mean,
    centering_scope = as.integer(cscope_int),
    centering_policy = centering_scope,
    anchor_fixed = anchor_fixed,
    anchor_val = anchor_val,
    has_custom_facet_map = as.integer(has_custom_facet_map),
    custom_facet_q = as.integer(custom_facet_q),
    custom_facet_d0 = custom_facet_d0,
    custom_facet_B = custom_facet_B,
    custom_facet_anchored = custom_facet_anchored,
    group_anchor_meta = group_anchor_meta,
    group_anchors = group_anchors,
    anchor_application = list(individual = anchor_input, group = group_input),
    person_anchor = person_anchor,
    all_persons_anchored = isTRUE(all_persons_anchored),
    explanatory_meta = explanatory_meta,
    interaction_meta = interaction_meta,
    n_slope_facets = as.integer(n_slope_facets),
    slope_formula = as.integer(slope_formula_code),
    slope_type = slope_type,
    slope_facets = slope_facet_names,
    slope_reference = if (length(slope_facet_names) > 1L) s_ref,
    slope_facets0 = as.integer(slope_facets0),
    slope_q = as.integer(slope_q),
    slope_d0 = slope_d0,
    slope_B = slope_B,
    slope_fixed = slope_fixed,
    gpcm_mml_identification = gpcm_id,
    gpcm_scale_unit = gpcm_scale_unit,
    scale_unit = scale_unit,
    n_cat = as.integer(n_cat),
    rating_min = as.double(rmin),
    rating_max = as.double(rmax),
    rating_range_source = rating_range_source,
    rating_min_source = rmin_source,
    rating_max_source = rmax_source,
    model = model_up,
    model_code = as.integer(model_code),
    step_facet = if (model_code == 1L) base_facets[step_f_idx + 1L] else NULL,
    step_facet_idx = as.integer(step_f_idx),
    step_owners = step_owners,
    n_step_groups = as.integer(n_step_groups),
    step_group0 = as.integer(step_group0),
    step_cat_min = as.integer(step_cat_min),
    step_cat_max = as.integer(step_cat_max),
    has_custom_step_map = isTRUE(has_custom_step_map),
    custom_step_q = as.integer(custom_step_q),
    custom_step_d0 = as.double(custom_step_d0),
    custom_step_B = custom_step_B,
    custom_step_fixed = as.integer(custom_step_fixed),
    step_map_info = step_map_info,
    category_support = category_support,
    person0 = as.integer(person0),
    score0 = as.integer(score0),
    weight = as.double(w_vec),
    facet_mat0 = facet_mat0,
    pop_mode = as.integer(pop_mode),
    fix_pop_sd = !is.null(population_sd) && pop_mode == 1L,
    fixed_sigma = as.double(population_sd %||% 1),
    pop_X_mat = pop_X_mat,
    pop_col_names = pop_col_names,
    pop_formula = population_formula,
    pop_terms = pop_terms,
    pop_xlevels = pop_xlevels,
    pop_contrasts = pop_contrasts,
    person_id = if (is.null(person_id)) person else person_id,
    retained_data = data,
    retained_rows = which(keep),
    duplicate_rows = duplicate_rows, repeated_ratings = repeated_ratings,
    row_events = row_events, missing_codes = missing_codes,
    omitted_rows = which(!keep), trimmed_ids = input$trimmed, id_labels_checked = TRUE,
    n_obs = nrow(data)
  )
  if (identical(toupper(method_in[1L]), "MML")) {
    rank_check <- .mfrm_population_location_rank(enc, exclude_interactions = identical(interaction_policy, "regularized"))
    if (!is.null(rank_check) && rank_check$rank < rank_check$columns) {
      stop(sprintf(paste(
        "The MML population and facet location design is rank-deficient (rank %d of %d).",
        "Population location and facet effects cannot be separated under the current constraints.",
        "Review the population formula, rating assignments, and identifying anchors."
      ), rank_check$rank, rank_check$columns), call. = FALSE)
    }
  }
  enc
}

.mfrm_emit_connectivity_warning <- function(conn_info, warn_connectivity = TRUE) {
  if (!isTRUE(warn_connectivity)) return(invisible(NULL))
  if (!isTRUE(conn_info$connected) && isTRUE(conn_info$n_subsets > 1L)) {
    warning(
      sprintf(
        "Disconnected rating design detected (%d disjoint subsets across Person and active facets). Check the IDs and shared performances with check_mfrm_connectivity(). Defer comparisons across subsets until a common scale is justified. See ?mfrmr_messages.",
        as.integer(conn_info$n_subsets)
      ),
      call. = FALSE
    )
  }
  if (!isTRUE(conn_info$interior_categories_supported)) {
    warning(
      "One or more interior rating categories have zero observed counts within their declared support. Check score coding and the rubric before interpreting step thresholds. Keep permitted categories even when unused. See ?mfrmr_messages.",
      call. = FALSE
    )
  }
  invisible(NULL)
}

.mfrm_compute_xi_layout <- function(enc) {
  n_fac <- length(enc$facets)
  K <- enc$n_cat - 1L
  f_start <- integer(n_fac)
  f_len <- integer(n_fac)
  f_names <- vector("list", n_fac)
  cur <- 0L
  for (f in seq_len(n_fac)) {
    f_start[f] <- cur
    fnm <- enc$facets[f]
    if (enc$facet_dummy[f] == 1L) {
      f_len[f] <- 0L
      f_names[[f]] <- character(0)
      next
    }
    if (enc$has_custom_facet_map[f] == 1L) {
      qf <- enc$custom_facet_q[f]
      f_len[f] <- qf
      if (!is.null(enc$explanatory_meta[[fnm]])) {
        f_names[[f]] <- paste0(fnm, ":", enc$explanatory_meta[[fnm]]$colnames)
      } else if (!is.null(enc$interaction_meta[[fnm]])) {
        f_names[[f]] <- paste0(fnm, "[c", seq_len(qf), "]")
      } else {
        f_names[[f]] <- paste0(fnm, "[", seq_len(qf), "]")
      }
      cur <- cur + qf
      next
    }
    unanc <- which(enc$anchor_fixed[[f]] == 0L)
    if (length(unanc) == 0L) {
      qf <- 0L
      nms <- character(0)
    } else if (enc$facet_noncenter[f] == 1L) {
      qf <- length(unanc)
      nms <- paste0(fnm, ":", enc$facet_levels[[f]][unanc])
    } else {
      qf <- max(0L, length(unanc) - 1L)
      nms <- if (qf > 0L) paste0(fnm, ":", enc$facet_levels[[f]][unanc[seq_len(qf)]]) else character(0)
    }
    f_len[f] <- qf
    f_names[[f]] <- nms
    cur <- cur + qf
  }
  step_start <- cur
  if (isTRUE(enc$has_custom_step_map)) {
    qs <- enc$custom_step_q
    s_names <- if (qs > 0L) paste0("StepBasis[", seq_len(qs), "]") else character(0)
  } else {
    qs <- 0L
    s_names <- character(0)
    for (g in seq_len(enc$n_step_groups)) {
      ag <- enc$step_cat_min[g]
      bg <- enc$step_cat_max[g]
      Kg <- bg - ag
      if (Kg >= 2L) {
        qs <- qs + (Kg - 1L)
        s_names <- c(s_names, paste0(enc$step_owners[g], ":Step_", seq_len(Kg - 1L)))
      }
    }
  }
  cur <- cur + qs

  slope_start <- cur
  q_sl_tot <- 0L
  sl_names <- character(0)
  sl_offset <- integer(enc$n_slope_facets %||% 0L)
  if (isTRUE((enc$n_slope_facets %||% 0L) > 0L)) {
    for (s in seq_len(enc$n_slope_facets)) {
      sl_offset[s] <- cur
      q_s <- enc$slope_q[s]
      fnm_s <- enc$slope_facets[s]
      f_idx_s <- enc$slope_facets0[s] + 1L
      lvs_s <- enc$facet_levels[[f_idx_s]]
      if (q_s > 0L) {
        sl_names <- c(sl_names, paste0("LogSlope:", fnm_s, ":", lvs_s[seq_len(q_s)]))
      }
      cur <- cur + q_s
      q_sl_tot <- q_sl_tot + q_s
    }
  }
  list(
    facet_start = f_start,
    facet_len = f_len,
    facet_xi_names = f_names,
    step_start = step_start,
    step_len = qs,
    step_xi_names = s_names,
    slope_start = slope_start,
    slope_len = q_sl_tot,
    slope_offset = sl_offset,
    slope_xi_names = sl_names,
    n_xi = cur,
    xi_names = c(unlist(f_names, use.names = FALSE), s_names, sl_names)
  )
}

# Labels for the native Warm score-equation status codes (see `WleStatus` in
# src/fast_engine.h). Failed searches return NA estimates with a reason.
.mfrm_wle_status_label <- function(code, n) {
    if (length(code) != n) return(rep(NA_character_, n))
    c("converged", "no_information", "no_root", "not_converged")[as.integer(code) + 1L]
}

# The native engine reports the same diagnostic columns for persons and facets.
.mfrm_diagnostic_columns <- function(d) {
    n <- d$obs_n
    list(FairM = d$fair_m, FairZ = d$fair_z, ObsCount = n,
         ObsAvg = ifelse(n > 0, d$obs_score / n, NA_real_),
         ExpAvg = ifelse(n > 0, d$exp_score / n, NA_real_),
         InfitMnSq = d$infit_mnsq, InfitZSTD = d$infit_zstd,
         OutfitMnSq = d$outfit_mnsq, OutfitZSTD = d$outfit_zstd,
         PostInfitMnSq = d$post_infit_mnsq %||% rep(NA_real_, length(n)),
         PostInfitZSTD = d$post_infit_zstd %||% rep(NA_real_, length(n)),
         PostOutfitMnSq = d$post_outfit_mnsq %||% rep(NA_real_, length(n)),
         PostOutfitZSTD = d$post_outfit_zstd %||% rep(NA_real_, length(n)))
}

.mfrm_format_result <- function(enc, raw, method_label, person_score, xtreme, ctrl_list, elapsed_sec = NA_real_, cached_audits = NULL) {
    use_wle_primary <- (identical(method_label, "MML") && identical(toupper(person_score), "WLE"))
    p_est <- if (use_wle_primary)
        raw$person_wle
    else raw$person_est
    p_se <- if (use_wle_primary)
        raw$person_wle_se
    else raw$person_se
    p_infit <- raw$person_diag$infit_mnsq
    p_rse <- if (use_wle_primary) {
        ifelse(is.finite(p_se) & is.finite(p_infit), p_se * sqrt(pmax(1, p_infit)), p_se)
    }
    else {
        raw$person_real_se
    }
    n_base <- length(enc$base_facets)
    score_lbl <- switch(method_label, JML = if (xtreme > 0) "JML_xtreme" else "JML", JML_jeffreys = "JML_jeffreys",
        MML = if (use_wle_primary) "WLE" else "EAP", CML = "WLE", method_label)
    measure_state <- rep("interior", enc$n_person)
    ext_flag <- raw$person_extreme_flag
    is_jml_adj <- identical(method_label, "JML") && isTRUE(xtreme > 0)
    measure_state[ext_flag == 1L] <- if (is_jml_adj) "extreme_max_adjusted" else "extreme_max"
    measure_state[ext_flag == -1L] <- if (is_jml_adj) "extreme_min_adjusted" else "extreme_min"
    if (length(enc$person_anchor)) measure_state[is.finite(enc$person_anchor)] <- "fixed_anchor"
    ret_obs <- tabulate(enc$person0[enc$weight > 0] + 1L, nbins = enc$n_person)
    measure_state[ret_obs <= 0L] <- "unobserved"
    # Native result columns already have one value per person or facet level.
    person_df <- list2DF(c(list(Person = enc$person_levels, Estimate = p_est, ModelSE = p_se, RealSE = p_rse,
        ConditionalSE = raw$person_cond_se, EAP = if (length(raw$person_eap) == enc$n_person)
            raw$person_eap
        else rep(NA_real_, enc$n_person), PosteriorSD = if (length(raw$person_psd) == enc$n_person)
            raw$person_psd
        else rep(NA_real_, enc$n_person), WLE = if (length(raw$person_wle) == enc$n_person)
            raw$person_wle
        else rep(NA_real_, enc$n_person), WLE_SE = if (length(raw$person_wle_se) == enc$n_person)
            raw$person_wle_se
        else rep(NA_real_, enc$n_person), WLEStatus = .mfrm_wle_status_label(raw$person_wle_status, enc$n_person)),
        .mfrm_diagnostic_columns(raw$person_diag),
        list(ExtremeFlag = ext_flag, MeasureState = measure_state, Subset = raw$person_subset,
             ScoreMethod = rep.int(score_lbl, enc$n_person))))
    if (length(enc$person_anchor)) {
        fixed_p <- is.finite(enc$person_anchor)
        person_df$ScoreMethod[fixed_p] <- "fixed_anchor"
        person_df$WLEStatus[fixed_p] <- "fixed_anchor"
    }
    facet_rows <- vector("list", n_base)
    cov_model <- vector("list", length(enc$facets))
    cov_sandwich <- vector("list", length(enc$facets))
    names(cov_model) <- names(cov_sandwich) <- enc$facets
    for (f in seq_along(enc$facets)) {
        fnm <- enc$facets[f]
        lvs <- enc$facet_levels[[f]]
        cm <- raw$facet_cov_model[[f]]
        cs <- raw$facet_cov_sandwich[[f]]
        if (nrow(cm) == length(lvs) && ncol(cm) == length(lvs))
            dimnames(cm) <- list(lvs, lvs)
        if (nrow(cs) == length(lvs) && ncol(cs) == length(lvs))
            dimnames(cs) <- list(lvs, lvs)
        cov_model[[f]] <- cm
        cov_sandwich[[f]] <- cs
        if (f <= n_base) {
            facet_rows[[f]] <- c(list(
                Facet = rep.int(fnm, length(lvs)), Level = lvs,
                Sign = rep.int(enc$facet_signs[f], length(lvs)), Estimate = raw$facet_est[[f]],
                ModelSE = raw$facet_se[[f]], RealSE = raw$facet_real_se[[f]], SandwichSE = raw$facet_joint_se[[f]]),
                .mfrm_diagnostic_columns(raw$facet_diag[[f]]),
                list(Subset = raw$facet_subset[[f]]))
        }
    }
    # All facets supply the same ordered vector columns, including single-level facets.
    facets_df <- list2DF(do.call(Map, c(list(f = c), facet_rows)))
    interactions_df <- NULL
    if (length(enc$interaction_meta) > 0L) {
        int_policy <- enc$interaction_policy %||% "strict"
        int_rows <- lapply(enc$interaction_meta, function(im) {
            f <- im$facet_idx
            est <- raw$facet_est[[f]]
            mse <- raw$facet_se[[f]]
            sse <- raw$facet_joint_se[[f]]
            fd <- raw$facet_diag[[f]]
            obs_n <- fd$obs_n
            if (identical(int_policy, "observed_cells")) {
                unobs <- obs_n <= 0L
                est[unobs] <- NA_real_
                mse[unobs] <- NA_real_
                sse[unobs] <- NA_real_
                el_status <- ifelse(unobs, "unobserved", "ready")
            } else if (identical(int_policy, "regularized")) {
                el_status <- ifelse(obs_n <= 0L, "regularized_unobserved", "regularized")
            } else {
                el_status <- ifelse(obs_n <= 0L, "unobserved", "ready")
            }
            zval <- ifelse(is.finite(mse) & mse > 0, est/mse, NA_real_)
            data.frame(Interaction = im$name, FacetA = im$facet_a, LevelA = im$levels_a, FacetB = im$facet_b,
                LevelB = im$levels_b, Estimate = est, ModelSE = mse, SandwichSE = sse, ObsCount = obs_n,
                z = zval, pValue = 2 * stats::pnorm(-abs(zval)), ElementStatus = el_status,
                stringsAsFactors = FALSE)
        })
        interactions_df <- do.call(rbind, int_rows)
        rownames(interactions_df) <- NULL
    }
    layout <- .mfrm_compute_xi_layout(enc)
    xi_est <- as.numeric(raw$xi_est)
    xi_cov_mod <- raw$xi_cov_model
    xi_cov_sw <- raw$xi_cov_sandwich
    full_xi_names <- layout$xi_names
    if (identical(method_label, "MML") && enc$pop_mode == 1L) {
        beta_names <- if (length(enc$pop_col_names)) paste0("Pop:", enc$pop_col_names)
        full_xi_names <- c(full_xi_names, beta_names, if (!isTRUE(enc$fix_pop_sd)) "Pop:log_sd")
    }
    if (length(xi_est) == length(full_xi_names)) {
        names(xi_est) <- full_xi_names
        if (nrow(xi_cov_mod) == length(full_xi_names)) {
            dimnames(xi_cov_mod) <- list(full_xi_names, full_xi_names)
        }
        if (nrow(xi_cov_sw) == length(full_xi_names)) {
            dimnames(xi_cov_sw) <- list(full_xi_names, full_xi_names)
        }
    }
    explanatory_df <- NULL
    if (length(enc$explanatory_meta) > 0L) {
        exp_rows <- lapply(enc$explanatory_meta, function(em) {
            f <- em$facet_idx
            idx <- layout$facet_start[f] + seq_len(layout$facet_len[f])
            est <- unname(xi_est[idx])
            mse <- if (nrow(xi_cov_mod) >= max(idx))
                sqrt(pmax(0, diag(xi_cov_mod)[idx]))
            else rep(NA_real_, length(idx))
            sse <- if (nrow(xi_cov_sw) >= max(idx))
                sqrt(pmax(0, diag(xi_cov_sw)[idx]))
            else rep(NA_real_, length(idx))
            zval <- ifelse(is.finite(mse) & mse > 0, est/mse, NA_real_)
            data.frame(Facet = em$facet, Term = em$colnames, Estimate = est, ModelSE = mse, SandwichSE = sse,
                z = zval, pValue = 2 * stats::pnorm(-abs(zval)), stringsAsFactors = FALSE)
        })
        explanatory_df <- do.call(rbind, exp_rows)
        rownames(explanatory_df) <- NULL
    }
    K <- enc$n_cat - 1L
    n_sg <- nrow(raw$step_est)
    # Covariance rows are group-major, with all transitions of a group together.
    group <- rep(seq_len(n_sg), each = K)
    step <- rep.int(seq_len(K), n_sg)
    step_sw_se <- if (nrow(raw$step_cov_sandwich) == length(step)) {
        sqrt(pmax(0, diag(raw$step_cov_sandwich)))
    } else {
        rep(NA_real_, length(step))
    }
    steps_df <- list2DF(list(
        StepFacet = rep.int(.mfrm_step_label(enc), length(step)),
        ScaleLevel = enc$step_owners[group],
        Step = paste0("Step_", step), StepIndex = step,
        FromCategory = enc$rating_min + (step - 1L), ToCategory = enc$rating_min + step,
        Estimate = as.numeric(t(raw$step_est)), ModelSE = as.numeric(t(raw$step_se)),
        SandwichSE = as.numeric(step_sw_se),
        Supported = step > enc$step_cat_min[group] & step <= enc$step_cat_max[group]
    ))
    if (!is.null(enc$step_design)) {
        cells <- enc$step_design$cells
        steps_df$FacetA <- names(cells)[1L]
        steps_df$LevelA <- rep(cells[[1L]], each = K)
        steps_df$FacetB <- names(cells)[2L]
        steps_df$LevelB <- rep(cells[[2L]], each = K)
    }
    step_row_nms <- paste0(steps_df$ScaleLevel, ":", steps_df$Step)
    step_cov_mod <- raw$step_cov_model
    step_cov_sw <- raw$step_cov_sandwich
    if (nrow(step_cov_mod) == length(step_row_nms))
        dimnames(step_cov_mod) <- list(step_row_nms, step_row_nms)
    if (nrow(step_cov_sw) == length(step_row_nms))
        dimnames(step_cov_sw) <- list(step_row_nms, step_row_nms)
    slopes_df <- NULL
    slope_cov_mod <- list()
    slope_cov_sw <- list()
    if (isTRUE((enc$n_slope_facets %||% 0L) > 0L) && length(raw$slope_est) == enc$n_slope_facets) {
        sl_rows <- vector("list", enc$n_slope_facets)
        for (s in seq_len(enc$n_slope_facets)) {
            fnm_s <- enc$slope_facets[s]
            f_idx_s <- enc$slope_facets0[s] + 1L
            lvs_s <- enc$facet_levels[[f_idx_s]]
            fd_s <- raw$facet_diag[[f_idx_s]]
            cm_s <- raw$slope_cov_model[[s]]
            cs_s <- raw$slope_cov_sandwich[[s]]
            if (nrow(cm_s) == length(lvs_s))
                dimnames(cm_s) <- list(lvs_s, lvs_s)
            if (nrow(cs_s) == length(lvs_s))
                dimnames(cs_s) <- list(lvs_s, lvs_s)
            slope_cov_mod[[fnm_s]] <- cm_s
            slope_cov_sw[[fnm_s]] <- cs_s
            sl_rows[[s]] <- data.frame(Facet = fnm_s, SlopeFacet = lvs_s, Level = lvs_s, LogEstimate = as.numeric(raw$log_slope_est[[s]]),
                Estimate = as.numeric(raw$slope_est[[s]]), ModelSE = as.numeric(raw$slope_se[[s]]), SandwichSE = as.numeric(raw$slope_joint_se[[s]]),
                ObsCount = as.numeric(fd_s$obs_n), Formula = enc$slope_type, stringsAsFactors = FALSE)
        }
        slopes_df <- do.call(rbind, sl_rows)
        rownames(slopes_df) <- NULL
    }
    bias_df <- NULL
    if (length(raw$local_bias$level_a) > 0L) {
        bias_df <- data.frame(LevelA_Index = raw$local_bias$level_a + 1L, LevelB_Index = raw$local_bias$level_b +
            1L, ObsCount = raw$local_bias$obs_count, ObsScore = raw$local_bias$obs_score, ExpScore = raw$local_bias$exp_score,
            BiasEstimate = raw$local_bias$bias_est, BiasSE = raw$local_bias$bias_se, tStat = raw$local_bias$t_stat,
            df = raw$local_bias$df, pValue = 2 * stats::pt(-abs(raw$local_bias$t_stat), df = raw$local_bias$df),
            stringsAsFactors = FALSE)
    }
    pop_se_mod <- as.numeric(raw$pop_se_model)
    pop_se_sw <- as.numeric(raw$pop_se_sandwich)
    pop_tbl <- NULL
    if (enc$pop_mode == 1L) {
        dX <- length(enc$pop_col_names)
        p_terms <- c(enc$pop_col_names, "SD")
        p_vals <- c(as.numeric(raw$pop_beta), raw$pop_sigma)
        se_m <- c(pop_se_mod[seq_len(dX)], raw$pop_sigma * pop_se_mod[dX + 1L])
        se_s <- c(pop_se_sw[seq_len(dX)], raw$pop_sigma * pop_se_sw[dX + 1L])
        pop_tbl <- list2DF(list(Term = p_terms, Estimate = p_vals, ModelSE = se_m, SandwichSE = se_s))
    }
    pop_list <- list(mode = if (isTRUE(enc$all_persons_anchored)) "fixed_anchors" else if (isTRUE(enc$fix_pop_sd)) "fixed_sd" else if (enc$pop_mode == 1L) "estimated" else "fixed",
        sigma = if (isTRUE(enc$all_persons_anchored)) NA_real_ else raw$pop_sigma,
        variance = if (isTRUE(enc$all_persons_anchored)) NA_real_ else raw$pop_sigma^2,
        coefficients = stats::setNames(as.numeric(raw$pop_beta), enc$pop_col_names), table = pop_tbl, eap_reliability = {
            keep <- is.finite(raw$person_eap) & is.finite(raw$person_psd)
            v <- stats::var(raw$person_eap[keep])
            s <- mean(raw$person_psd[keep]^2)
            if (is.finite(v + s) && v + s > 0) v/(v + s) else NA_real_
        })
    n_fp <- as.integer(raw$n_free_par)
    ll_val <- as.numeric(raw$loglik)
    aic_val <- if (is.finite(ll_val))
        -2 * ll_val + 2 * n_fp
    else NA_real_
    bic_n <- if (identical(method_label, "MML"))
        enc$n_person
    else enc$n_obs
    bic_val <- if (is.finite(ll_val) && bic_n > 0L)
        -2 * ll_val + log(bic_n) * n_fp
    else NA_real_
    summary_tbl <- list2DF(list(Model = enc$model, Method = method_label, N = as.integer(enc$n_obs), Persons = as.integer(enc$n_person),
        FreeParams = n_fp, LogLik = ll_val, AIC = aic_val, BIC = bic_val, Converged = isTRUE(raw$converged),
        Iterations = as.integer(raw$iterations)))
    out <- structure(list(method = method_label, model = enc$model, step_facet = enc$step_facet, score_method = score_lbl,
        converged = isTRUE(raw$converged), iterations = as.integer(raw$iterations), loglik = ll_val, aic = aic_val,
        bic = bic_val, objective = as.numeric(raw$objective), max_abs_grad = as.numeric(raw$max_abs_grad),
        n_obs = as.integer(enc$n_obs), n_person = as.integer(enc$n_person), n_free_par = n_fp, rating_min = enc$rating_min,
        rating_max = enc$rating_max, connectivity = list(connected = isTRUE(raw$connected), n_subsets = as.integer(raw$n_subsets),
            interior_categories_supported = isTRUE(raw$interior_categories_supported)), summary = summary_tbl,
        person = person_df, facets = facets_df, steps = steps_df, slopes = slopes_df, explanatory = explanatory_df,
        interactions = interactions_df, step_cumulative = raw$step_cum, alpha_obs = if (length(raw$alpha_obs) ==
            enc$n_obs) as.numeric(raw$alpha_obs) else rep(1, enc$n_obs), population = pop_list, covariance_model = cov_model,
        covariance_sandwich = cov_sandwich, step_covariance_model = step_cov_mod, step_covariance_sandwich = step_cov_sw,
        slope_covariance_model = slope_cov_mod, slope_covariance_sandwich = slope_cov_sw, xi = xi_est, xi_covariance_model = xi_cov_mod,
        xi_covariance_sandwich = xi_cov_sw, xi_layout = layout, local_bias = bias_df, encoding = enc, control = ctrl_list,
        error = if (!is.null(raw$error) && nzchar(raw$error)) as.character(raw$error) else NULL,
        elapsed_sec = elapsed_sec), class = "mfrm_fit")
    out$schema_version <- 1L
    if (identical(method_label, "JML") && identical(enc$model, "GPCM")) {
        out$summary$StructuralCovariance <- if (ctrl_list$facet_l2_pen == 0 && (ctrl_list$interaction_l2_pen %||% 0) == 0 && ctrl_list$slope_l2_pen == 0)
            "joint_observed" else "conditional_on_abilities"
    }
    if (.mfrm_ordinary_jml(out)) {
        out$summary$CalibrationRows <- if (is.null(out$error)) sum(.mfrm_jml_calibration_rows(out)) else NA_integer_
        out$summary$FitDiagnosticRows <- raw$fit_diagnostic_rows
    }
    out$package_version <- as.character(getNamespaceVersion("mfrmr"))
    out$population$fixed_assumption <- .mfrm_fixed_population(out)
    out <- .mfrm_refresh_steps(out)
    # The reported and free scales differ (e.g. Pop:SD and Pop:log_sd).
    .mfrm_all_coefficients(out)
    out$boundary_audit <- if (!is.null(cached_audits) && !is.null(cached_audits$boundary_audit)) {
        cached_audits$boundary_audit
    } else {
        .mfrm_structural_boundary(out)
    }
    if (identical(method_label, "MML")) {
        out["population_location_rank"] <- list(
            if (!is.null(cached_audits) && "population_location_rank" %in% names(cached_audits)) {
                cached_audits$population_location_rank
            } else {
                .mfrm_population_location_rank(enc, exclude_interactions = isTRUE(ctrl_list$interaction_l2_pen > 0))
            }
        )
    }
    out$conditional_location_rank <- if (!is.null(cached_audits) && !is.null(cached_audits$conditional_location_rank)) {
        cached_audits$conditional_location_rank
    } else {
        .mfrm_conditional_location_rank(out)
    }
    out$readiness <- .mfrm_readiness(out)
    out$local_readiness <- out$readiness$local
    if (!is.null(out$local_readiness$facets) && nrow(out$local_readiness$facets) == nrow(out$facets)) {
        out$facets$ElementStatus <- out$local_readiness$facets$ElementStatus
        out$facets$ComponentId <- out$local_readiness$facets$ComponentId
    }
    if (!is.null(out$local_readiness$persons) && nrow(out$local_readiness$persons) == nrow(out$person)) {
        out$person$ComponentId <- out$local_readiness$persons$ComponentId
    }
    if (NROW(out$interactions)) out$interactions <- .mfrm_checked_interactions(out, out$readiness)
    if (!is.null(enc$step_design)) {
        out$step_formula <- enc$step_formula
        out$step_calibration <- .mfrm_step_calibration(enc, raw, keep_covariance = FALSE, fit = out)
        out$person$StepCalibrationStatus <- out$step_calibration$status
    }
    if (!is.null(bias_df)) {
        a <- ctrl_list$bias_facet_a + 1L
        b <- ctrl_list$bias_facet_b + 1L
        bias_df$FacetA <- enc$facets[a]
        bias_df$LevelA <- enc$facet_levels[[a]][bias_df$LevelA_Index]
        bias_df$FacetB <- enc$facets[b]
        bias_df$LevelB <- enc$facet_levels[[b]][bias_df$LevelB_Index]
        bias_df$TargetSign <- enc$facet_signs[a]
        bias_df$PositiveDirection <- .mfrm_bias_direction(bias_df$TargetSign)
        bias_df$ObsExpAvg <- (bias_df$ObsScore - bias_df$ExpScore) / bias_df$ObsCount
        out$local_bias <- .mfrm_local_results(cbind(bias_df, .mfrm_local_cell_details(raw$local_bias, out)),
            out$readiness, "BiasEstimate", "BiasSE", c("BiasSE", "tStat", "pValue"))
    }
    out$summary$InferenceReady <- out$readiness$ready
    out$summary$InferenceStatus <- out$readiness$status
    support <- .mfrm_score_support(out)
    if (!is.null(support)) {
        out$person$FairM[support$blocked] <- NA_real_
        out$person$FairZ[support$location] <- NA_real_
    }
    if (isTRUE(out$boundary_audit$detected))
        warning("No finite structural ", method_label, " estimate. ",
            .mfrm_review_action("structural_likelihood_boundary", out$interactions, out$local_readiness),
            " More iterations cannot resolve separation. See ?mfrmr_messages.",
            call. = FALSE)
    else if (isTRUE(out$step_support_audit$step_rank_deficient))
        warning("One or more rating categories within a step ladder have zero observed counts. Affected step thresholds are withheld. ",
            .mfrm_review_action("unobserved_step_category"), " See ?mfrmr_messages.",
            call. = FALSE)
    out
}

.mfrm_linkage_bridges <- function(edges, n_components, rater_levels) {
  bridge_persons <- character()
  if (n_components == 1L) {
    rater <- match(edges$Rater, rater_levels)
    by_rater <- order(rater, method = "radix")
    assigned <- split(rater[by_rater], edges$Person[by_rater])
    # Another person with the same assignment supplies every link in that assignment.
    candidates <- names(assigned)[lengths(assigned) > 1L & !duplicated(assigned) & !duplicated(assigned, fromLast = TRUE)]
    if (length(candidates)) {
      stable <- edges[!edges$Person %in% candidates, , drop = FALSE]
      stable_connected <- length(unique(stable$Rater)) == length(unique(edges$Rater)) &&
        mfrm_bipartite_components(stable, "Rater", "observed")$summary$Connected
      if (!stable_connected) {
        bridge_persons <- candidates[vapply(candidates, function(p) {
          without <- edges[edges$Person != p, , drop = FALSE]
          nrow(without) > 0L && mfrm_bipartite_components(without, "Rater", "observed")$summary$Components > 1L
        }, logical(1))]
      }
    }
  }
  bridge_persons
}

.mfrm_rater_linkage <- function(enc, facet, network = FALSE, rater_panels = NULL,
                                peer_ids = NULL, peer_groups = NULL, peer_benchmarks = NULL) {
  j <- match(facet, enc$base_facets)
  if (!length(j) || is.na(j)) return(NULL)
  edges <- unique(data.frame(Person = enc$person_levels[enc$person0 + 1L],
                             Rater = enc$facet_levels[[j]][enc$facet_mat0[, j] + 1L]))
  audit <- mfrm_bipartite_components(edges, "Rater", "observed",
                                     include_membership = !is.null(rater_panels))
  n_components <- audit$summary$Components
  bridge_persons <- .mfrm_linkage_bridges(edges, n_components, enc$facet_levels[[j]])
  audit$components$Facet <- facet
  robustness <- if (isTRUE(network) || !is.null(rater_panels))
    .mfrm_network_robustness(edges, audit, rater_panels)
  out <- list(facet = facet, n_components = n_components, components = audit$components,
              bridge_persons = bridge_persons, robustness = robustness)
  if (!is.null(peer_ids)) {
    external <- NULL
    if (!is.null(peer_benchmarks)) {
      ids <- trimws(as.character(peer_benchmarks))
      idx <- match(ids, enc$person_levels)
      if (!is.atomic(peer_benchmarks) || !is.null(dim(peer_benchmarks)) ||
          !length(ids) || anyNA(idx) || anyDuplicated(ids) ||
          !length(enc$person_anchor) || any(!is.finite(enc$person_anchor[idx])))
        stop("peer_benchmarks must identify distinct observed scripts with fixed person abilities.", call. = FALSE)
      external <- stats::setNames(enc$person_anchor[idx], ids)
    }
    out$peers <- .mfrm_peer_assignments(edges, peer_ids, peer_groups, external)
  }
  out
}

.mfrm_warn_rater_linkage <- function(enc) {
  facet <- infer_default_rater_facet(enc$base_facets)
  j <- match(facet, enc$base_facets)
  if (!length(j) || is.na(j)) return(invisible(NULL))
  # Two people rated by every rater keep the graph connected after any one removal.
  distinct <- !duplicated(paste(enc$person0, enc$facet_mat0[, j]))
  counts <- tabulate(enc$person0[distinct] + 1L)
  if (sum(counts == length(enc$facet_levels[[j]])) >= 2L) return(invisible(NULL))
  linkage <- .mfrm_rater_linkage(enc, facet)
  if (linkage$n_components > 1L) {
    warning("The Person-by-", linkage$facet, " graph has ", linkage$n_components,
            " components with no shared persons between them. Cross-component comparisons rely on calibration assumptions or anchors.",
            call. = FALSE)
  } else if (length(linkage$bridge_persons)) {
    warning("The Person-by-", linkage$facet, " graph loses connectivity if an individual linking person is removed: ",
            paste(linkage$bridge_persons, collapse = ", "), ".", call. = FALSE)
  }
}


#' Check Multi-Facet Rating Design Connectivity in C++
#'
#' Performs a fast disjoint-set (`Union-Find`) audit of bipartite/hypergraph
#' connectivity across persons and all active non-dummy facets, along with
#' extreme-person and interior-category support checks.
#'
#' @param data A `data.frame` of ratings.
#' @param person Name of the person column.
#' @param facets Character vector of non-person facet column names.
#' @param score Name of the numeric score column.
#' @param model `"RSM"`, `"PCM"`, or `"GPCM"` (`"GMFRM"` is an alias).
#' @param step_facet Facet owning thresholds for PCM or GMFRM. Omit for RSM.
#' @param rating_min,rating_max Optional declared integer rubric bounds.
#' @param anchors Optional `data.frame(Facet, Level, Anchor)`.
#' @param dummy_facets Optional character vector of dummy facets fixed at 0.
#' @param category_support Optional `data.frame(Level, Min, Max)` of structural
#'   category bounds.
#' @param facet_formulas,facet_data Optional explanatory facet covariate formulas
#'   and element covariate data.
#' @return A list summarizing connectivity (`connected`, `n_subsets`,
#'   `interior_categories_supported`, `person_summary`, `facet_subsets`).
#' @export
check_mfrm_connectivity <- function(data,
                                    person,
                                    facets,
                                    score,
                                    model = c("RSM", "PCM", "GPCM"),
                                    step_facet = NULL,
                                    rating_min = NULL,
                                    rating_max = NULL,
                                    anchors = NULL,
                                    group_anchors = NULL,
                                    dummy_facets = NULL,
                                    category_support = NULL,
                                    category_policy = NULL,
                                    facet_formulas = NULL,
                                    facet_data = NULL,
                                    rater_facet = NULL, network = FALSE, rater_panels = NULL,
                                    peer_ids = NULL, peer_groups = NULL, peer_benchmarks = NULL,
                                    response_id = NULL, keep_graph = !is.null(response_id),
                                    design_rank = keep_graph, pair_plan = NULL) {
  if (!is.null(pair_plan)) {
    unused <- setdiff(names(match.call())[-1L],
                      c("pair_plan", "data", "person", "facets", "score", "rater_facet",
                        "rating_min", "rating_max"))
    if (length(unused)) .mfrm_unused_arguments("check_mfrm_connectivity()", unused,
      "The fixed-pair check uses the schedule and rating bounds. Run a separate general check for other options.")
    return(.mfrm_check_pair_plan(pair_plan, if (!missing(data)) data,
      if (missing(person)) "Person" else person, if (!missing(facets)) facets,
      if (missing(score)) "Score" else score, rater_facet, rating_min, rating_max))
  }
  if (!is.null(category_policy) &&
      (inherits(category_policy, "formula") ||
       (is.list(category_policy) && length(category_policy) > 0L &&
        all(vapply(category_policy, inherits, logical(1), "formula"))))) {
    stop(
      "`category_policy` received a formula, which matches the pre-0.4.0 positional slot for `facet_formulas`. ",
      "Pass `facet_formulas = ...` by name after `category_support`.",
      call. = FALSE
    )
  }
  if (!is.logical(keep_graph) || length(keep_graph) != 1L || is.na(keep_graph))
    stop("keep_graph must be TRUE or FALSE.", call. = FALSE)
  if (!is.logical(design_rank) || length(design_rank) != 1L || is.na(design_rank) || !is.null(dim(design_rank)))
    stop("design_rank must be TRUE or FALSE.", call. = FALSE)
  if (!keep_graph && !is.null(response_id))
    stop("Use keep_graph = TRUE with response_id.", call. = FALSE)
  model <- .mfrm_model_code(model)
  # Model subsets may use facet anchors. The retained graph and rater
  # paths below use observed assignments alone.
  enc <- .mfrm_encode_dataset(
    population_sd = if (model %in% c("RSM", "PCM")) 1,
    data = data, person = person, facets = facets, score = score,
    model = model, step_facet = step_facet,
    rating_min = rating_min, rating_max = rating_max,
    anchors = anchors, group_anchors = group_anchors, dummy_facets = dummy_facets,
    category_support = category_support, category_policy = category_policy,
    facet_formulas = facet_formulas, facet_data = facet_data,
    caller = "check_mfrm_connectivity()"
  )
  if (!is.null(rater_facet) && (length(rater_facet) != 1L || !rater_facet %in% enc$base_facets)) {
    stop("rater_facet must name one of the declared facets.", call. = FALSE)
  }
  rater_facet <- rater_facet %||% infer_default_rater_facet(enc$base_facets)
  if (is.null(rater_facet) && !is.null(rater_panels))
    stop("Specify rater_facet when supplying rater_panels.", call. = FALSE)
  if (is.null(peer_ids) && (!is.null(peer_groups) || !is.null(peer_benchmarks)))
    stop("Supply peer_ids = TRUE or an ID mapping with peer_groups or peer_benchmarks.", call. = FALSE)
  if (is.null(rater_facet) && !is.null(peer_ids))
    stop("Specify rater_facet when supplying peer_ids.", call. = FALSE)
  out <- c(.mfrm_connectivity_summary(enc), list(
    rater_linkage = .mfrm_rater_linkage(enc, rater_facet, network, rater_panels, peer_ids, peer_groups, peer_benchmarks)
  ))
  if (!keep_graph && !design_rank) return(out)
  if (keep_graph) out$graph <- .mfrm_assignment_graph(enc, rater_facet, response_id)
  if (design_rank) {
    out$design_rank <- .mfrm_assignment_rank(enc, out$n_subsets, out$person_summary$Subset)
    links <- .mfrm_rater_paths(enc, rater_facet, keep_graph)
    out$rater_links <- links$overview
    out$rater_groups <- links$membership
    out$diagnosis <- .mfrm_design_diagnosis(out)
  }
  structure(out, class = "mfrm_connectivity")
}

.mfrm_connectivity_summary <- function(enc) {
  raw <- mfrm_cpp_fast_connectivity_spec(enc)
  f_sub <- lapply(seq_along(enc$base_facets), function(f) {
    data.frame(
      Facet = enc$base_facets[f],
      Level = enc$facet_levels[[f]],
      Subset = raw$facet_subset[[f]],
      stringsAsFactors = FALSE
    )
  })
  list(
    connected = isTRUE(raw$connected),
    n_subsets = as.integer(raw$n_subsets),
    interior_categories_supported = isTRUE(raw$interior_categories_supported),
    n_obs = enc$n_obs,
    n_person = enc$n_person,
    n_extreme_min = sum(raw$person_extreme_flag == -1L),
    n_extreme_max = sum(raw$person_extreme_flag == 1L),
    person_summary = data.frame(
      Person = enc$person_levels,
      ObsCount = raw$person_obs_count,
      RawScore = raw$person_raw_score + raw$person_obs_count * enc$rating_min,
      MinScore = raw$person_min_score + raw$person_obs_count * enc$rating_min,
      MaxScore = raw$person_max_score + raw$person_obs_count * enc$rating_min,
      ExtremeFlag = raw$person_extreme_flag,
      Subset = raw$person_subset,
      stringsAsFactors = FALSE
    ),
    facet_subsets = do.call(rbind, f_sub)
  )
}

# Self-contained directed reachability & LP recession-cone boundary check for MML + population_formula
.mfrm_has_strict_edge <- function(from, to, n) {
  edges <- unique(data.frame(from = as.integer(from), to = as.integer(to)))
  if (nrow(edges) == 0L) return(FALSE)
  parent <- seq_len(n)
  find_r <- function(x) {
    while (parent[x] != x) { parent[x] <<- parent[parent[x]]; x <- parent[x] }
    x
  }
  for (r in seq_len(nrow(edges))) {
    ra <- find_r(edges$from[r]); rb <- find_r(edges$to[r])
    if (ra != rb) parent[rb] <- ra
  }
  active <- unique(c(edges$from, edges$to))
  roots <- unique(vapply(active, find_r, integer(1)))
  reaches_all <- function(src, dst) {
    adj <- split(dst, factor(src, levels = seq_len(n)))
    reached <- logical(n)
    q <- integer(n)
    for (rt in roots) {
      hd <- 1L; tl <- 1L; q[1L] <- rt; reached[rt] <- TRUE
      while (hd <= tl) {
        nxt <- adj[[q[hd]]]
        nxt <- nxt[!reached[nxt]]
        if (length(nxt) > 0L) {
          reached[nxt] <- TRUE
          q[tl + seq_along(nxt)] <- nxt
          tl <- tl + length(nxt)
        }
        hd <- hd + 1L
      }
    }
    all(reached[active])
  }
  !reaches_all(edges$from, edges$to) || !reaches_all(edges$to, edges$from)
}

.mfrm_facet_basis <- function(enc, f, rows = NULL) {
  Lf <- enc$facet_n_levels[f]
  if (enc$has_custom_facet_map[f] == 1L && !enc$facet_dummy[f]) {
    B <- enc$custom_facet_B[[f]]
    return(if (is.null(rows)) B else B[rows, , drop = FALSE])
  }
  # A reduced assignment design may use very few levels of a large facet.
  # Construct only the requested rows instead of a square indicator matrix.
  if (is.null(rows)) rows <- seq_len(Lf)
  if (enc$facet_dummy[f] == 1L) return(matrix(0.0, length(rows), 0L))
  unanc <- which(enc$anchor_fixed[[f]] == 0L)
  centered <- enc$facet_noncenter[f] == 0L
  qf <- max(0L, length(unanc) - as.integer(centered))
  B <- matrix(0.0, length(rows), qf)
  if (qf > 0L) {
    index <- match(rows, unanc, nomatch = 0L)
    free <- which(index > 0L & index <= qf)
    B[cbind(free, index[free])] <- 1.0
    if (centered) B[index > qf, ] <- -1.0
  }
  B
}

.mfrm_fixed_facet_rows <- function(enc, tb) {
  fixed <- rep(FALSE, nrow(tb))
  for (i in seq_along(enc$base_facets)) {
    rows <- which(tb$Facet == enc$base_facets[i])
    ix <- match(tb$Level[rows], enc$facet_levels[[i]])
    if (enc$facet_dummy[i] == 1L || enc$has_custom_facet_map[i] == 1L) {
      fixed[rows] <- rowSums(abs(.mfrm_facet_basis(enc, i)))[ix] == 0
    } else {
      anchored <- enc$anchor_fixed[[i]] == 1L
      # A centered facet with one remaining level fixes that level as well.
      fixed[rows] <- anchored[ix] | (enc$facet_noncenter[i] == 0L && sum(!anchored) <= 1L)
    }
  }
  fixed
}

.mfrm_population_location_rank <- function(enc, exclude_interactions = FALSE) {
  # In RSM/PCM, a change in the population mean adds to the same predictor as
  # a facet location change while steps and population variance stay fixed.
  if (!identical(enc$pop_mode, 1L) || !enc$model %in% c("RSM", "PCM") ||
      !ncol(enc$pop_X_mat)) return(NULL)

  population <- enc$pop_X_mat[enc$person0 + 1L, , drop = FALSE]
  if (length(enc$person_anchor)) {
    population[is.finite(enc$person_anchor[enc$person0 + 1L]), ] <- 0
  }
  rows <- !duplicated(cbind(enc$facet_mat0, population))
  levels <- enc$facet_mat0[rows, , drop = FALSE]
  f_idx <- seq_along(enc$facets)
  if (isTRUE(exclude_interactions) && length(enc$facet_is_interaction) == length(f_idx)) {
    f_idx <- f_idx[enc$facet_is_interaction == 0L]
  }
  facets <- lapply(f_idx, function(f) {
    basis <- .mfrm_facet_basis(enc, f)
    enc$facet_signs[f] * basis[levels[, f] + 1L, , drop = FALSE]
  })
  design <- do.call(cbind, c(list(population[rows, , drop = FALSE]), facets))
  scale <- apply(abs(design), 2L, max)
  design <- sweep(design, 2L, ifelse(scale > 0, scale, 1), "/")
  list(rank = qr(design, tol = 1e-10)$rank, columns = ncol(design))
}

.mfrm_check_mml_population_boundary <- function(enc) {
  if (!enc$model %in% c("RSM", "PCM") || enc$pop_mode != 1L ||
      length(enc$interaction_meta) > 0L) {
    return(invisible(NULL))
  }
  design <- enc$pop_X_mat
  if (!is.matrix(design) || ncol(design) == 0L) {
    return(invisible(NULL))
  }
  if (length(enc$person_anchor) && any(is.finite(enc$person_anchor))) {
    design[is.finite(enc$person_anchor), ] <- 0
  } else if (ncol(design) == 1L && length(unique(design[, 1L])) == 1L) {
    return(invisible(NULL))
  }
  obs_p <- sort(unique(enc$person0 + 1L))
  p_des <- design[obs_p, , drop = FALSE]
  if (any(!is.finite(p_des))) return(invisible(NULL))

  prof_key <- apply(p_des, 1L, paste, collapse = "\r")
  u_keys <- unique(prof_key)
  n_groups <- length(u_keys)
  prof_of_obs <- match(prof_key, u_keys)
  group_row <- prof_of_obs[match(enc$person0 + 1L, obs_p)]
  profile_design <- p_des[match(u_keys, prof_key), , drop = FALSE]

  minimum <- enc$score0 == 0L
  maximum <- enc$score0 == (enc$n_cat - 1L)
  if (!any(minimum | maximum)) return(invisible(NULL))

  stop_boundary <- function(facets) {
    stop(
      "No finite maximum-likelihood estimate for this MML fit. ",
      "The population and facet location design (", paste(facets, collapse = ", "),
      ") allows shifts that keep increasing the likelihood. ",
      "Review the shared ratings and category support before reporting adjusted scores.",
      call. = FALSE
    )
  }

  cell_key <- if (length(enc$base_facets) == 1L) {
    as.character(enc$facet_mat0[, 1L] + 1L)
  } else {
    apply(enc$facet_mat0[, seq_along(enc$base_facets), drop = FALSE], 1L, paste, collapse = "\r")
  }
  u_cells <- unique(cell_key)
  cell_id <- match(cell_key, u_cells)
  strict_edge <- function(cid) {
    lvl <- n_groups + cid
    .mfrm_has_strict_edge(c(group_row[!maximum], lvl[!minimum]),
                               c(lvl[!maximum], group_row[!minimum]),
                               n_groups + max(cid))
  }
  if (!strict_edge(cell_id)) return(invisible(NULL))

  if (n_groups == ncol(design) && qr(profile_design)$rank == n_groups) {
    for (f in seq_along(enc$base_facets)) {
      fnm <- enc$base_facets[f]
      if (enc$facet_n_levels[f] >= 2L && enc$facet_noncenter[f] == 0L &&
          all(enc$anchor_fixed[[f]] == 0L) && is.null(enc$group_anchor_meta[[fnm]]) &&
          is.null(enc$explanatory_meta[[fnm]]) &&
          strict_edge(enc$facet_mat0[, f] + 1L)) {
        stop_boundary(fnm)
      }
    }
  }

  gc_key <- paste(group_row, cell_id, sep = "\r")
  u_gc <- unique(gc_key)
  idx_gc <- match(gc_key, u_gc)
  rep_rows <- match(seq_along(u_gc), idx_gc)

  loc <- profile_design[group_row[rep_rows], , drop = FALSE]
  sc <- apply(abs(loc), 2L, max)
  loc <- sweep(loc, 2L, ifelse(sc > 0, sc, 1.0), "/")
  for (f in seq_along(enc$base_facets)) {
    Bf <- .mfrm_facet_basis(enc, f)
    if (ncol(Bf) > 0L) {
      lv <- enc$facet_mat0[rep_rows, f] + 1L
      loc <- cbind(loc, enc$facet_signs[f] * Bf[lv, , drop = FALSE])
    }
  }
  contrast <- rbind(
    -loc[unique(idx_gc[!maximum]), , drop = FALSE],
    loc[unique(idx_gc[!minimum]), , drop = FALSE]
  )
  m_col <- ncol(contrast)
  if (m_col == 0L || nrow(contrast) == 0L) return(invisible(NULL))
  target <- colSums(contrast)
  const_mat <- rbind(
    cbind(contrast, -contrast),
    rep(1.0, 2L * m_col)
  )
  const_dir <- c(rep(">=", nrow(contrast)), "<=")
  const_rhs <- c(rep(0.0, nrow(contrast)), 1.0)
  lp <- tryCatch(
    lpSolve::lp("max", objective.in = c(target, -target),
                const.mat = const_mat, const.dir = const_dir, const.rhs = const_rhs),
    error = function(e) NULL
  )
  if (is.null(lp) || lp$status != 0L || !is.finite(lp$objval)) {
    stop("Could not verify the population and facet location boundary numerically. Review the population design and anchors before reporting adjusted scores.", call. = FALSE)
  }
  if (lp$objval <= 1e-11) return(invisible(NULL))
  dir_vec <- lp$solution[seq_len(m_col)] - lp$solution[m_col + seq_len(m_col)]
  margins <- as.numeric(contrast %*% dir_vec)
  roundoff <- 32 * .Machine$double.eps * as.numeric(abs(contrast) %*% abs(dir_vec))
  if (all(is.finite(margins)) && all(margins >= -roundoff) && any(margins > roundoff)) {
    stop_boundary(enc$base_facets)
  }
  invisible(NULL)
}

.mfrm_check_design_rank <- function(enc, warn_connectivity = TRUE) {
  if (!isTRUE(warn_connectivity) || length(enc$base_facets) < 2L) return(invisible(NULL))
  f_mat <- enc$facet_mat0[, seq_along(enc$base_facets), drop = FALSE]
  u_rows <- !duplicated(f_mat)
  f_u <- f_mat[u_rows, , drop = FALSE]
  blocks <- list()
  for (f in seq_along(enc$base_facets)) {
    Bf <- .mfrm_facet_basis(enc, f)
    if (ncol(Bf) > 0L) {
      blocks[[length(blocks) + 1L]] <- enc$facet_signs[f] * Bf[f_u[, f] + 1L, , drop = FALSE]
    }
  }
  if (length(blocks) == 0L) return(invisible(NULL))
  X_f <- do.call(cbind, blocks)
  if (ncol(X_f) > 0L) {
    rnk <- qr(X_f)$rank
    if (rnk < ncol(X_f)) {
      warning(
        sprintf(
          "Additive facet design matrix is rank-deficient across (%s): rank %d < %d free facet parameters (nullity = %d). Compare the assignment roster with the records for shared performances and criteria. Check each planned comparison with mfrm_contrasts(). See ?mfrmr_messages.",
          paste(enc$base_facets, collapse = ", "), rnk, ncol(X_f), ncol(X_f) - rnk
        ),
        call. = FALSE
      )
    }
  }
  invisible(NULL)
}

# Estimator used by fit_mfrm(); result layout is independent of estimation method.
.mfrm_estimate <- function(data,
                          person,
                          facets,
                          score,
                          model = c("RSM", "PCM", "GPCM"),
                          method = c("MML", "JML", "JMLE", "JML_jeffreys", "CML"),
                          step_facet = NULL,
                          slope_facet = NULL,
                          slope_reference = NULL,
                          slope_type = c("full_predictor", "ability_only"),
                          gpcm_mml_identification = c("free_population", "fixed_standard_normal", "unconstrained_slopes"),
                          gpcm_scale_unit = c("auto", "constraints"),
                          person_score = c("auto", "EAP", "WLE"),
                          rating_min = NULL,
                          rating_max = NULL,
                          weight = NULL,
                          anchors = NULL,
                          group_anchors = NULL,
                          dummy_facets = NULL,
                          noncenter_facet = "Person",
                          positive_facets = NULL,
                          centering_scope = c("auto", "remainder", "facet"),
                          population_formula = NULL,
                          person_data = NULL,
                          person_id = NULL,
                          population_sd = NULL,
                          step_constraints = NULL,
                          category_support = NULL,
                          category_policy = NULL,
                          facet_formulas = NULL,
                          facet_data = NULL,
                          facet_interactions = NULL,
                          interaction_policy = "strict",
                          facet_shrinkage = c("none", "empirical_bayes", "laplace"),
                          facet_prior_sd = NULL,
                          interaction_prior_sd = NULL,
                          slope_prior_sd = NULL,
                          quad_points = 31L,
                          mml_integration = c("fixed", "adaptive", "auto"),
                          xtreme = 0.0,
                          jml_penalty = c("none", "jeffreys"),
                          whexact = FALSE,
                          facets_compat = FALSE,
                          bias_facets = NULL,
                          warn_connectivity = TRUE,
                          maxit = 400L,
                          reltol = 1e-9, on_unmatched_anchor = "error", repeated_ratings = "review", missing_codes = NULL,
                          step_formula = NULL, .encoded = NULL) {
  t0 <- proc.time()[[3L]]
  model <- .mfrm_model_code(model)
  method_in <- method[1L]
  jml_penalty <- match.arg(jml_penalty)
  if (method_in %in% c("JML", "JMLE") && identical(jml_penalty, "jeffreys")) {
    method_in <- "JML_jeffreys"
  }
  if (identical(method_in, "JMLE")) method_in <- "JML"
  fc <- .mfrm_resolve_facets_compat(
    method = method_in,
    facets_compat = facets_compat,
    xtreme = xtreme,
    whexact = whexact,
    xtreme_supplied = !missing(xtreme),
    whexact_supplied = !missing(whexact),
    jml_penalty = jml_penalty
  )
  facets_compat <- fc$facets_compat
  xtreme <- fc$xtreme
  whexact <- fc$whexact
  .mfrm_validate_numerics(quad_points, maxit, reltol, slope_prior_sd, facet_prior_sd, xtreme)
  interaction_policy <- match.arg(interaction_policy %||% "strict", c("strict", "observed_cells", "regularized"))
  if (!is.null(interaction_prior_sd)) {
    if (!is.numeric(interaction_prior_sd) || is.complex(interaction_prior_sd) ||
        !is.null(dim(interaction_prior_sd)) || length(interaction_prior_sd) != 1L ||
        !is.finite(interaction_prior_sd) || interaction_prior_sd <= 0) {
      stop("`interaction_prior_sd` must be NULL or a finite positive scalar.", call. = FALSE)
    }
    if (!identical(interaction_policy, "regularized")) {
      stop("`interaction_prior_sd` requires `spec = list(interaction_policy = 'regularized')`.", call. = FALSE)
    }
  }
  if (identical(interaction_policy, "regularized") && method_in %in% c("CML", "JML_jeffreys")) {
    stop("`interaction_policy = 'regularized'` is supported for `MML` and `JML` (use `interaction_policy = 'observed_cells'` for `CML` or `JML_jeffreys`).",
         call. = FALSE)
  }
  person_score <- match.arg(person_score)
  centering_scope <- match.arg(centering_scope)
  mml_integration <- match.arg(mml_integration)
  slope_type <- match.arg(slope_type)
  gpcm_mml_identification <- match.arg(gpcm_mml_identification)
  gpcm_scale_unit <- match.arg(gpcm_scale_unit)
  facet_shrinkage <- match.arg(facet_shrinkage)
  .mfrm_validate_estimation_options(model, method_in, mml_integration, facet_shrinkage, slope_prior_sd)

  method_code <- switch(
    method_in,
    JML = 0L,
    JML_jeffreys = 1L,
    MML = 2L,
    CML = 3L
  )

  enc <- if (!is.null(.encoded)) .encoded else .mfrm_encode_dataset(
    data = data, person = person, facets = facets, score = score,
    model = model, step_facet = step_facet,
    slope_facet = slope_facet, slope_reference = slope_reference,
    slope_type = slope_type, gpcm_mml_identification = gpcm_mml_identification,
    gpcm_scale_unit = gpcm_scale_unit,
    method_in = method_in,
    rating_min = rating_min, rating_max = rating_max, weight = weight,
    anchors = anchors, group_anchors = group_anchors, on_unmatched_anchor = on_unmatched_anchor, repeated_ratings = repeated_ratings, missing_codes = missing_codes, dummy_facets = dummy_facets,
    noncenter_facet = noncenter_facet, positive_facets = positive_facets,
    centering_scope = centering_scope,
    population_formula = population_formula, person_data = person_data,
    person_id = person_id, population_sd = population_sd,
    step_constraints = step_constraints,
    category_support = category_support,
    category_policy = category_policy,
    facet_formulas = facet_formulas,
    facet_data = facet_data,
    facet_interactions = facet_interactions,
    interaction_policy = interaction_policy
  )

  if (is.null(.encoded) && !is.null(step_formula)) {
    enc <- .mfrm_apply_step_design(enc, step_formula, step_facet)
  }

  # L3 Safety Gate 1: MML population + facet separation non-existence audit
  if (identical(method_in, "MML") && !is.null(population_formula)) {
    .mfrm_check_mml_population_boundary(enc)
  }

  # L3 Safety Gate 2: Connectivity, multi-facet collinearity rank, & unused endpoint warning
  conn_pre <- mfrm_cpp_fast_connectivity_spec(enc)
  if (isTRUE(warn_connectivity)) {
    .mfrm_emit_connectivity_warning(conn_pre, warn_connectivity = TRUE)
    if (isTRUE(conn_pre$connected)) {
      .mfrm_check_design_rank(enc, warn_connectivity = TRUE)
      .mfrm_warn_rater_linkage(enc)
    }
    if (identical(model, "GPCM") && is.null(category_support)) {
      obs_cats <- unique(enc$score0)
      if (!(0L %in% obs_cats) || !((enc$n_cat - 1L) %in% obs_cats)) {
        warning(
          "One or more extreme rubric categories have zero observed counts in GPCM; unpenalized step/location parameters at unused endpoints may diverge without `category_support` or `step_constraints`.",
          call. = FALSE
        )
      }
    }
  }

  bf_pair <- .mfrm_validate_bias_facets(bias_facets, enc$base_facets)
  bf_a <- bf_pair[1L]
  bf_b <- bf_pair[2L]

  f_l2 <- 0.0
  if (identical(facet_shrinkage, "laplace")) {
    psd_f <- if (is.null(facet_prior_sd)) 2.0 else as.numeric(facet_prior_sd)[1L]
    if (is.finite(psd_f) && psd_f > 0) f_l2 <- 1.0 / (psd_f * psd_f)
  }
  int_l2 <- 0.0
  if (identical(interaction_policy, "regularized") && length(enc$interaction_meta) > 0L) {
    psd_i <- if (is.null(interaction_prior_sd)) 2.0 else as.numeric(interaction_prior_sd)[1L]
    if (is.finite(psd_i) && psd_i > 0) int_l2 <- 1.0 / (psd_i * psd_i)
  }
  s_l2 <- 0.0
  if (!is.null(slope_prior_sd)) {
    psd_s <- as.numeric(slope_prior_sd)[1L]
    if (is.finite(psd_s) && psd_s > 0) s_l2 <- 1.0 / (psd_s * psd_s)
  }

  ctrl_list <- list(
    method_code = as.integer(method_code),
    maxit = as.integer(maxit),
    reltol = as.double(reltol),
    quad_points = as.integer(quad_points),
    adaptive_quad = identical(mml_integration, "adaptive"),
    xtreme = as.double(xtreme),
    whexact = .mfrm_validate_whexact(whexact),
    facets_compat = isTRUE(facets_compat),
    compute_diagnostics = TRUE,
    compute_wle = TRUE,
    wle_primary = identical(person_score, "WLE"),
    bias_facet_a = as.integer(bf_a),
    bias_facet_b = as.integer(bf_b),
    facet_l2_pen = as.double(f_l2),
    interaction_l2_pen = as.double(int_l2),
    interaction_policy = interaction_policy,
    slope_l2_pen = as.double(s_l2)
  )

  raw <- mfrm_cpp_fast_fit_spec(enc, ctrl_list)
  out <- .mfrm_format_result(enc, raw, method_in, person_score, xtreme, ctrl_list, proc.time()[[3L]] - t0)
  if (identical(mml_integration, "auto")) out <- .mfrm_refine_quadrature(out)
  if (identical(facet_shrinkage, "empirical_bayes")) {
    out <- .mfrm_activate_eb_facets(out, facet_prior_sd = facet_prior_sd)
  }
  .mfrm_warn_fixed_population(out$population$fixed_assumption)
  state <- .mfrm_joint_wald(out, out$readiness)
  if (!is.null(state) && state != "regular") .mfrm_warn_joint(state)
  out
}

# Reuse the original constraints and restart automatic integration at its original order.
.mfrm_refit_encoded <- function(fit, e) {
  ctrl <- fit$control
  ctrl$warm_init <- NULL
  auto <- !is.null(fit$quadrature_check$initial_order)
  if (auto) {
    ctrl$quad_points <- fit$quadrature_check$initial_order
    ctrl$adaptive_quad <- FALSE
  }
  raw <- mfrm_cpp_fast_fit_spec(e, ctrl)
  if (length(raw$error) && nzchar(raw$error)) stop(raw$error, call. = FALSE)
  reduced <- .mfrm_format_result(e, raw, fit$method, fit$score_method, ctrl$xtreme, ctrl)
  if (auto) reduced <- .mfrm_refine_quadrature(reduced)
  reduced
}

.mfrm_activate_eb_facets <- function(out, facet_prior_sd = NULL) {
  if (!is.null(out$error) && nzchar(out$error)) return(out)
  out <- apply_empirical_bayes_shrinkage(out, facet_prior_sd = facet_prior_sd)
  out$shrinkage <- "empirical_bayes"
  out
}

# Internal helper retained for WLE scoring on any fit object

#' Multi-Threaded Native C++ Batch MFRM Runner for Massive Replications
#'
#' Executes hundreds or thousands of MFRM estimations, scorings, and diagnostics
#' in parallel across C++ `std::thread` workers without R interpreter or GC
#' contention inside the worker loop. Supports both a list of heterogeneous
#' `data.frame`s and a shared rating design with a matrix of simulated/bootstrapped
#' score columns (`nrow(data) x R`).
#'
#' @param data Either a `list` of `data.frame`s (heterogeneous designs) OR a
#'   single template `data.frame` when `score_matrix` is supplied.
#' @param person Single character string naming the person column.
#' @param facets Character vector of non-person facet column names.
#' @param score Single character string naming the score column in `data`.
#' @param score_matrix Optional integer/numeric matrix (`nrow(data) x R`) of
#'   replicated scores. Missing scores are omitted per column. The common rubric
#'   spans retained ratings in columns that pass input checks and the declared
#'   category support unless explicit bounds are supplied.
#' @param missing_codes Missing-code policy as in [fit_mfrm()], applied before row selection.
#' @param model `"RSM"`, `"PCM"`, or `"GPCM"` (`"GMFRM"` is an alias).
#' @param method `"MML"`, `"JML"`, `"JML_jeffreys"`, or `"CML"`.
#' @param step_facet Facet owning thresholds for PCM or GMFRM. Omit for RSM.
#' @param person_score `"auto"`, `"EAP"`, or `"WLE"`.
#' @param rating_min,rating_max Declared integer rubric bounds.
#' @param dummy_facets Optional dummy facets fixed at 0.
#' @param population_formula Optional latent-regression formula for `MML`.
#' @param person_data Optional `person_data` (or `list` of `person_data` matching `data`).
#' @param step_constraints Optional step-constraint declarations.
#' @param category_support Optional per-level category support bounds.
#' @param facet_formulas,facet_data Optional explanatory facet covariate models.
#' @param quad_points Quadrature points for `MML` (default `31L`).
#' @param mml_integration `"auto"` (MML default), `"fixed"`, or `"adaptive"`. Automatic refinement compares structural estimates, predictions, SEs and covariance; see [fit_mfrm()].
#' @param xtreme JML adjustment in weighted total-score units. The default
#'   `0` leaves unanchored extreme totals without finite measures or Fair
#'   averages. See [fit_mfrm()] for the effect on calibration.
#' @param whexact Add the Wilson-Hilferty q/3 term to plug-in ZSTD (default `FALSE`).
#' @param bias_facets Optional target and context facet names for local bias. Each returned fit identifies both elements, the target direction and the individual t interval.
#' @param maxit Maximum iterations (default `400L`).
#' @param reltol Convergence tolerance (default `1e-9`).
#' @param threads Integer number of C++ worker threads (default `1L` for CRAN
#'   safety; pass e.g. `parallel::detectCores()` for multi-core batch benchmarks).
#' @param return_fits Keep fits by default. Choose `FALSE` without `FUN` for
#'   a compact summary by replicate.
#' @param FUN An optional R function called for every fit or failure record.
#' @param replicate_id Unique replicate IDs in input order. Named person
#'   tables are aligned by ID before fitting.
#' @param on_error Choose `"record"` to retain individual encoding and
#'   callback errors in the status table.
#' @details The same rubric and anchor checks apply as in [fit_mfrm()]. CML
#'   requires unit observation weights on retained ratings and rejects Laplace
#'   facet regularization. Its conditional likelihood boundary check controls
#'   inference readiness in both output forms. Empirical Bayes shrinkage is
#'   applied after quadrature refinement.
#' @return A list of `mfrm_fit` objects (with attribute `"elapsed_sec"`) or
#'   a replicate summary with retained, omitted and repeated counts and a
#'   per-replicate `row_events` attribute.
#' @export
mfrm_batch_fit <- function(data,
                           person,
                           facets,
                           score = "score",
                           score_matrix = NULL,
                           model = c("RSM", "PCM", "GPCM"),
                           method = c("MML", "JML", "JML_jeffreys", "CML"),
                           step_facet = NULL,
                           slope_facet = NULL,
                           slope_reference = NULL,
                           slope_type = c("full_predictor", "ability_only"),
                           gpcm_mml_identification = c("free_population", "fixed_standard_normal", "unconstrained_slopes"),
                           gpcm_scale_unit = c("auto", "constraints"),
                           person_score = c("auto", "EAP", "WLE"),
                           rating_min = NULL,
                           rating_max = NULL,
                           anchors = NULL,
                           group_anchors = NULL,
                           dummy_facets = NULL,
                           population_formula = NULL,
                           person_data = NULL,
                           step_constraints = NULL,
                           category_support = NULL,
                           facet_formulas = NULL,
                           facet_data = NULL,
                           slope_prior_sd = NULL,
                           quad_points = 31L,
                           mml_integration = c("auto", "fixed", "adaptive"),
                           xtreme = 0.0,
                           whexact = FALSE,
                           facets_compat = FALSE,
                           bias_facets = NULL,
                           maxit = 400L,
                           reltol = 1e-9,
                           threads = 1L,
                           return_fits = TRUE,
                           weight = NULL,
                           noncenter_facet = "Person",
                           positive_facets = NULL,
                           centering_scope = c("auto", "remainder", "facet"),
                           person_id = NULL,
                           population_sd = NULL,
                           facet_interactions = NULL,
                           interaction_policy = "strict",
                           interaction_prior_sd = NULL,
                           facet_shrinkage = c("none", "empirical_bayes", "laplace"),
                           facet_prior_sd = NULL, on_unmatched_anchor = "error", repeated_ratings = "review", missing_codes = NULL,
                           FUN = NULL, replicate_id = NULL, on_error = c("stop", "record")) {
  t0 <- proc.time()[[3L]]
  model <- .mfrm_model_code(model)
  method <- match.arg(method[1L], c("MML", "JML", "JML_jeffreys", "CML"))
  fc <- .mfrm_resolve_facets_compat(
    method = method,
    facets_compat = facets_compat,
    xtreme = xtreme,
    whexact = whexact,
    xtreme_supplied = !missing(xtreme),
    whexact_supplied = !missing(whexact)
  )
  facets_compat <- fc$facets_compat
  xtreme <- fc$xtreme
  whexact <- fc$whexact
  .mfrm_validate_numerics(quad_points, maxit, reltol, slope_prior_sd, facet_prior_sd, xtreme)
  interaction_policy <- match.arg(interaction_policy %||% "strict", c("strict", "observed_cells", "regularized"))
  if (!is.null(interaction_prior_sd)) {
    if (!is.numeric(interaction_prior_sd) || is.complex(interaction_prior_sd) ||
        !is.null(dim(interaction_prior_sd)) || length(interaction_prior_sd) != 1L ||
        !is.finite(interaction_prior_sd) || interaction_prior_sd <= 0) {
      stop("`interaction_prior_sd` must be NULL or a finite positive scalar.", call. = FALSE)
    }
    if (!identical(interaction_policy, "regularized")) {
      stop("`interaction_prior_sd` requires `interaction_policy = 'regularized'`.", call. = FALSE)
    }
  }
  if (identical(interaction_policy, "regularized") && method %in% c("CML", "JML_jeffreys")) {
    stop("`interaction_policy = 'regularized'` is supported for `MML` and `JML` (use `interaction_policy = 'observed_cells'` for `CML` or `JML_jeffreys`).",
         call. = FALSE)
  }
  person_score <- match.arg(person_score)
  centering_scope <- match.arg(centering_scope)
  facet_shrinkage <- match.arg(facet_shrinkage)
  if (missing(mml_integration) && method != "MML") mml_integration <- "fixed"
  mml_integration <- match.arg(mml_integration)
  .mfrm_validate_estimation_options(model, method, mml_integration, facet_shrinkage, slope_prior_sd)
  slope_type <- match.arg(slope_type)
  gpcm_mml_identification <- match.arg(gpcm_mml_identification)
  gpcm_scale_unit <- match.arg(gpcm_scale_unit)
  threads <- .mfrm_threads(threads)

  if (!is.character(person) || is.object(person) || length(person) != 1L || is.na(person) || !nzchar(trimws(person))) {
    stop("`person` must be a single column name.", call. = FALSE)
  }
  if (!is.character(facets) || is.object(facets) || length(facets) < 1L || anyNA(facets) ||
      any(!nzchar(trimws(facets))) || anyDuplicated(facets) || person %in% facets) {
    stop("`facets` must be a non-empty character vector of distinct non-person facet column names.", call. = FALSE)
  }
  .mfrm_validate_category_support_df(category_support)
  owner <- .mfrm_step_owner(model, step_facet, facets, slope_facet)
  method_code <- switch(method, JML = 0L, JML_jeffreys = 1L, MML = 2L, CML = 3L)
  bf_pair <- .mfrm_validate_bias_facets(bias_facets, facets)
  bf_a <- bf_pair[1L]
  bf_b <- bf_pair[2L]
  f_l2 <- 0.0
  if (identical(facet_shrinkage, "laplace")) {
    psd <- if (is.null(facet_prior_sd)) 2.0 else as.numeric(facet_prior_sd)[1L]
    if (is.finite(psd) && psd > 0) f_l2 <- 1.0 / (psd * psd)
  }
  s_l2 <- 0.0
  if (!is.null(slope_prior_sd)) {
    psd_s <- as.numeric(slope_prior_sd)[1L]
    if (is.finite(psd_s) && psd_s > 0) s_l2 <- 1.0 / (psd_s * psd_s)
  }
  int_l2 <- 0.0
  if (identical(interaction_policy, "regularized") && !is.null(facet_interactions) && length(facet_interactions) > 0L) {
    psd_i <- if (is.null(interaction_prior_sd)) 2.0 else as.numeric(interaction_prior_sd)[1L]
    if (is.finite(psd_i) && psd_i > 0) int_l2 <- 1.0 / (psd_i * psd_i)
  }
  ctrl_list <- list(
    method_code = as.integer(method_code),
    maxit = as.integer(maxit),
    reltol = as.double(reltol),
    quad_points = as.integer(quad_points),
    adaptive_quad = identical(mml_integration, "adaptive"),
    xtreme = as.double(xtreme),
    whexact = .mfrm_validate_whexact(whexact),
    facets_compat = isTRUE(facets_compat),
    compute_diagnostics = TRUE,
    compute_wle = TRUE,
    wle_primary = identical(person_score, "WLE"),
    bias_facet_a = as.integer(bf_a),
    bias_facet_b = as.integer(bf_b),
    facet_l2_pen = as.double(f_l2),
    interaction_l2_pen = as.double(int_l2),
    interaction_policy = interaction_policy,
    slope_l2_pen = as.double(s_l2)
  )

  record <- match.arg(on_error) == "record"
  user_rmin_declared <- !is.null(rating_min)
  user_rmax_declared <- !is.null(rating_max)
  support_errors <- NULL
  infer_shared <- record && !is.null(score_matrix) && (is.null(rating_min) || is.null(rating_max))
  if (is.null(score_matrix) && (!is.list(data) || is.data.frame(data) || !length(data)))
    stop("`data` must be a nonempty list of data.frames (or a template data.frame with `score_matrix`).", call. = FALSE)
  keys <- if (is.null(score_matrix)) {
    .mfrm_batch_keys(length(data), names(data), replicate_id, FUN, return_fits, person_data)
  }
  if (!is.null(score_matrix)) {
    if (!is.data.frame(data)) {
      stop("When `score_matrix` is supplied, `data` must be a single template data.frame.", call. = FALSE)
    }
    # as.matrix() can discard the original storage class before validation.
    classed <- if (is.data.frame(score_matrix)) any(vapply(score_matrix, is.object, logical(1))) else is.object(score_matrix)
    if (classed)
      stop("`score_matrix` must contain plain numeric ratings without date, time or encoded integer classes.", call. = FALSE)
    score_matrix <- as.matrix(score_matrix)
    if (nrow(score_matrix) != nrow(data)) {
      stop("`nrow(score_matrix)` must equal `nrow(data)`.", call. = FALSE)
    }
    if (ncol(score_matrix) == 0L || !is.numeric(score_matrix) || is.complex(score_matrix))
      stop("`score_matrix` must contain at least one column of finite integer-valued ratings or NA.", call. = FALSE)
    .mfrm_batch_design(data, score_matrix, rating_min, rating_max)
    keys <- .mfrm_batch_keys(ncol(score_matrix), colnames(score_matrix), replicate_id, FUN, return_fits, person_data)
    tmp_df <- data
    tmp_df[[score]] <- score_matrix[, 1L]
    design <- .mfrm_recode_fit_input(tmp_df, person, facets, score, missing_codes)
    design[[score]] <- 0
    # Score omissions can differ by column. ID and weight omissions are shared.
    if (length(setdiff(c(person, facets, weight), names(design))))
      stop("Missing design column(s): ", paste(setdiff(c(person, facets, weight), names(design)), collapse = ", "), call. = FALSE)
    design_rows <- .mfrm_rating_rows(design, person, facets, score, weight)
    if (!any(design_rows)) stop("No complete finite rating rows remain.", call. = FALSE)
    ratings <- score_matrix
    if (!is.null(missing_codes) && !isFALSE(missing_codes)) {
      values <- .mfrm_recode_fit_input(data.frame(value = as.vector(ratings)),
                                      character(), character(), "value", missing_codes)
      ratings[] <- values$value
    }
    invalid <- is.nan(ratings) | is.infinite(ratings) |
      (!is.na(ratings) & (abs(ratings - round(ratings)) > 1e-8 | abs(ratings) > .Machine$integer.max))
    bad <- colSums(invalid) > 0L
    if (!record && any(bad))
      stop("`score_matrix` must contain finite integer-valued ratings or NA.", call. = FALSE)
    eligible_scores <- if (all(design_rows)) ratings else ratings[design_rows, , drop = FALSE]
    empty <- colSums(!is.na(eligible_scores)) == 0L
    if (!record && any(empty))
      stop("No complete finite rating rows remain in a score_matrix replicate.", call. = FALSE)
    if (record) {
      if (!is.null(rating_min)) bad <- bad | colSums(round(eligible_scores) < rating_min, na.rm = TRUE) > 0L
      if (!is.null(rating_max)) bad <- bad | colSums(round(eligible_scores) > rating_max, na.rm = TRUE) > 0L
      if (!is.null(category_support)) {
        support_errors <- .mfrm_batch_support_errors(eligible_scores, design, design_rows,
                                                      owner, category_support)
        bad <- bad | !is.na(support_errors)
      }
    }
    valid <- !(bad | empty)
    declared_min <- rating_min
    declared_max <- rating_max
    bounds <- function(use) {
      pooled <- if (all(use)) eligible_scores else eligible_scores[, use, drop = FALSE]
      c(if (is.null(declared_min)) min(round(pooled), as.double(category_support$Min), na.rm = TRUE) else declared_min,
        if (is.null(declared_max)) max(round(pooled), as.double(category_support$Max), na.rm = TRUE) else declared_max)
    }
    if (any(valid) && (is.null(rating_min) || is.null(rating_max))) {
      limits <- bounds(valid)
      rating_min <- limits[1L]
      rating_max <- limits[2L]
    }
    if (anyNA(ratings) || keys$individual || record) {
      # Preserve each replicate's original row numbers and reasons for omission.
      template <- data
      data <- lapply(seq_len(ncol(score_matrix)), function(i) {
        d <- template
        d[[score]] <- score_matrix[, i]
        d
      })
      score_matrix <- NULL
    }
  }

  if (!is.null(score_matrix)) {
    enc <- .mfrm_encode_dataset(
      data = tmp_df, person = person, facets = facets, score = score,
      model = model, step_facet = step_facet,
      slope_facet = slope_facet, slope_reference = slope_reference,
      slope_type = slope_type, gpcm_mml_identification = gpcm_mml_identification,
    gpcm_scale_unit = gpcm_scale_unit,
      method_in = method,
      rating_min = rating_min, rating_max = rating_max, weight = weight,
      rating_min_declared = user_rmin_declared, rating_max_declared = user_rmax_declared,
      anchors = anchors, group_anchors = group_anchors, on_unmatched_anchor = on_unmatched_anchor, repeated_ratings = repeated_ratings, missing_codes = missing_codes,
      dummy_facets = dummy_facets, noncenter_facet = noncenter_facet,
      positive_facets = positive_facets, centering_scope = centering_scope,
      population_formula = population_formula, person_data = person_data,
      person_id = person_id, population_sd = population_sd,
      step_constraints = step_constraints, category_support = category_support,
      facet_formulas = facet_formulas, facet_data = facet_data,
      facet_interactions = facet_interactions, interaction_policy = interaction_policy
    )
    score_offset <- round(eligible_scores) - enc$rating_min
    if (any(score_offset < enc$step_cat_min[enc$step_group0 + 1L] |
            score_offset > enc$step_cat_max[enc$step_group0 + 1L])) {
      stop("Scores in `score_matrix` fall outside the rubric bounds or declared `category_support`.", call. = FALSE)
    }
    smat0 <- matrix(as.integer(score_offset), nrow = enc$n_obs, ncol = ncol(score_matrix))
    for (i in seq_len(ncol(smat0))[-1L]) .mfrm_warn_score_gap(eligible_scores[, i], enc$retained_rows)
    pre_errors <- rep(NA_character_, ncol(smat0))
    if (method == "MML" && !is.null(population_formula)) {
      audit_enc <- enc
      for (i in seq_len(ncol(smat0))) {
        audit_enc$score0 <- smat0[, i]
        chk <- tryCatch(.mfrm_check_mml_population_boundary(audit_enc), error = conditionMessage)
        if (is.character(chk) && nzchar(chk)) pre_errors[i] <- chk
      }
    }
    cml_cache <- if (identical(method, "CML"))
      .mfrm_cml_design_cache(enc, .mfrm_compute_xi_layout(enc))
    else NULL
    shared_audits <- NULL
    if (enc$model %in% c("RSM", "PCM")) {
      shared_audits <- list()
      if (identical(method, "MML")) {
        shared_audits["population_location_rank"] <- list(.mfrm_population_location_rank(enc))
      }
      if (!identical(method, "CML")) {
        shared_audits$conditional_location_rank <- .mfrm_conditional_location_rank(
          list(encoding = enc, alpha_obs = rep(1, enc$n_obs), method = method)
        )
      }
    }
    fit_block <- function(index) {
      ctrl_run <- ctrl_list
      if (any(!is.na(pre_errors[index])))
        ctrl_run$pre_errors <- pre_errors[index]
      scores <- if (length(index) == ncol(smat0)) smat0 else smat0[, index, drop = FALSE]
      raw <- mfrm_cpp_fast_batch_shared_design(enc, scores, ctrl_run, threads)
      elapsed <- proc.time()[[3L]] - t0
      lapply(seq_along(index), function(j) {
        i <- index[j]
        replicate_enc <- enc
        replicate_enc$score0 <- scores[, j]
        replicate_enc$retained_data[[score]] <- score_matrix[enc$retained_rows, i]
        if (!is.null(cml_cache)) replicate_enc$cml_cache <- cml_cache
        res <- .mfrm_format_result(replicate_enc, raw[[j]], method, person_score,
                                   xtreme, ctrl_list, elapsed / length(index),
                                   cached_audits = shared_audits)
        res$encoding$cml_cache <- NULL
        res
      })
    }
    return(.mfrm_finish_batch(fit_block, ncol(smat0), mml_integration, return_fits, t0, facet_shrinkage, facet_prior_sd,
                              threads, keys$id, FUN, record))
  }

  .mfrm_batch_design(NULL, NULL, rating_min, rating_max)
  if (record) {
    required <- c(person, facets, score, weight)
    missing <- unique(unlist(lapply(data, function(d) setdiff(required, names(d)))))
    if (length(missing)) stop("Missing batch design column(s): ", paste(missing, collapse = ", "), call. = FALSE)
  }
  encode <- function(i) {
    if (!is.null(support_errors) && !is.na(support_errors[i]))
      stop(support_errors[i], call. = FALSE)
    pdata_i <- if (keys$individual) keys$person_data[[i]] else person_data
    enc <- .mfrm_encode_dataset(
      data = data[[i]], person = person, facets = facets, score = score,
      model = model, step_facet = step_facet,
      slope_facet = slope_facet, slope_reference = slope_reference,
      slope_type = slope_type, gpcm_mml_identification = gpcm_mml_identification,
    gpcm_scale_unit = gpcm_scale_unit,
      method_in = method,
      rating_min = rating_min, rating_max = rating_max, weight = weight,
      rating_min_declared = user_rmin_declared, rating_max_declared = user_rmax_declared,
      anchors = anchors, group_anchors = group_anchors, on_unmatched_anchor = on_unmatched_anchor, repeated_ratings = repeated_ratings, missing_codes = missing_codes,
      dummy_facets = dummy_facets, noncenter_facet = noncenter_facet,
      positive_facets = positive_facets, centering_scope = centering_scope,
      population_formula = population_formula, person_data = pdata_i,
      person_id = person_id, population_sd = population_sd,
      step_constraints = step_constraints, category_support = category_support,
      facet_formulas = facet_formulas, facet_data = facet_data,
      facet_interactions = facet_interactions, interaction_policy = interaction_policy
    )
    if (method == "MML" && !is.null(population_formula)) {
      chk <- tryCatch(.mfrm_check_mml_population_boundary(enc), error = conditionMessage)
      if (is.character(chk) && nzchar(chk)) attr(enc, "pre_error") <- chk
    }
    enc
  }
  encode_one <- function(i) {
    if (!record) return(encode(i))
    if (!infer_shared) return(tryCatch(encode(i), error = identity))
    # Only the final design's warnings belong to this replicate.
    notices <- list()
    out <- withCallingHandlers(tryCatch(encode(i), error = identity), warning = function(w) {
      notices[[length(notices) + 1L]] <<- w
      invokeRestart("muffleWarning")
    })
    if (length(notices)) attr(out, "input_warnings") <- notices
    out
  }
  enc_list <- lapply(seq_along(data), encode_one)
  invalid <- NULL
  failed <- vapply(enc_list, inherits, logical(1), "error")
  # A replicate can fail later, for example when matching person covariates.
  # Keep its original error. Rebuild surviving designs only if a bound moved.
  # Each pass removes at least one input, before any estimation or callback.
  while (infer_shared && any(valid & failed)) {
    valid <- valid & !failed
    if (!any(valid)) break
    limits <- bounds(valid)
    if (limits[1L] == rating_min && limits[2L] == rating_max) break
    rating_min <- limits[1L]
    rating_max <- limits[2L]
    enc_list[valid] <- lapply(which(valid), encode_one)
    failed <- vapply(enc_list, inherits, logical(1), "error")
  }
  if (infer_shared) for (i in seq_along(enc_list)) {
    notices <- attr(enc_list[[i]], "input_warnings", exact = TRUE)
    if (length(notices)) {
      attr(enc_list[[i]], "input_warnings") <- NULL
      for (w in notices) warning(w)
    }
  }
  if (any(failed)) {
    invalid <- vector("list", length(data))
    invalid[failed] <- lapply(enc_list[failed], function(e)
      list(converged = FALSE, error = conditionMessage(e), readiness = list(ready = FALSE,
        status = "review_required", reason_codes = "invalid_replicate_input")))
    enc_list <- enc_list[!failed]
  }
  pre_errors <- rep(NA_character_, length(enc_list))
  for (i in seq_along(enc_list)) {
    pe <- attr(enc_list[[i]], "pre_error", exact = TRUE)
    if (!is.null(pe)) {
      pre_errors[i] <- pe
      attr(enc_list[[i]], "pre_error") <- NULL
    }
  }
  fit_block <- function(index) {
    ctrl_run <- ctrl_list
    if (any(!is.na(pre_errors[index]))) ctrl_run$pre_errors <- pre_errors[index]
    raw <- mfrm_cpp_fast_batch_list(enc_list[index], ctrl_run, threads)
    elapsed <- proc.time()[[3L]] - t0
    lapply(seq_along(index), function(j)
      .mfrm_format_result(enc_list[[index[j]]], raw[[j]], method, person_score,
                          xtreme, ctrl_list, elapsed / length(index)))
  }
  .mfrm_finish_batch(fit_block, length(enc_list), mml_integration, return_fits, t0, facet_shrinkage, facet_prior_sd,
                     threads, keys$id, FUN, record, invalid)
}

# ==============================================================================
# Standard S3 Model Methods for `mfrm_fit` (and `newdata` Prediction)
# ==============================================================================

.mfrm_eval_row_predictions <- function(eta_vec, step_cum, step_group0, step_cat_min, step_cat_max, rating_min,
                                       alpha_vec = NULL, theta_vec = NULL, base_eta_vec = NULL, slope_formula = 0L) {
  out <- mfrm_cpp_row_predictions(
    as.double(eta_vec), step_cum, as.integer(step_group0), as.integer(step_cat_min),
    as.integer(step_cat_max), rating_min, as.double(alpha_vec),
    as.double(theta_vec), as.double(base_eta_vec), slope_formula == 1L
  )
  colnames(out$probs) <- as.character(rating_min + seq_len(ncol(step_cum)) - 1L)
  out$eta <- eta_vec
  out
}

.mfrm_wle_newdata <- function(newdata, enc, step_group0, input_rows = seq_len(nrow(newdata))) {
  non_score_roles <- unique(c(enc$person_col, enc$base_facets, enc$weight_col))
  non_person_roles <- unique(c(enc$base_facets, enc$score_col, enc$weight_col))
  score_candidates <- unique(c(enc$score_col, setdiff(c("Score", "score"), non_score_roles)))
  person_candidates <- unique(c(enc$person_col, setdiff(c("Person", "person"), non_person_roles)))
  score_col <- intersect(score_candidates, names(newdata))[1L]
  person_col <- intersect(person_candidates, names(newdata))[1L]
  if (is.na(score_col) || is.na(person_col)) {
    stop("`newdata` must contain person ('", enc$person_col, "') and score ('", enc$score_col,
         "') columns when `type = 'wle'`.", call. = FALSE)
  }
  .mfrm_check_columns(newdata, c(person_col, score_col), "`newdata`")
  persons <- trimws(.mfrm_id_labels(newdata[[person_col]], paste0("newdata$", person_col)))
  if (anyNA(persons) || any(!nzchar(trimws(persons)))) {
    stop("New-data WLE requires a non-missing Person ID on every row.", call. = FALSE)
  }
  w_new <- if (!is.null(enc$weight_col) && enc$weight_col %in% names(newdata)) {
    w_raw <- .mfrm_extract_weights(newdata, enc$weight_col)
    if (anyNA(w_raw) || any(!is.finite(w_raw)) || any(w_raw < 0)) {
      stop("New-data WLE observation weights must be finite and nonnegative.", call. = FALSE)
    }
    w_raw
  } else {
    rep(1.0, nrow(newdata))
  }
  scores <- newdata[[score_col]]
  if (is.factor(scores)) scores <- as.character(scores)
  if (is.object(scores) || !is.null(dim(scores)) || !(is.character(scores) || is.numeric(scores)) || is.complex(scores)) {
    stop("New-data WLE scores must be finite, integer-valued categories.", call. = FALSE)
  }
  scores <- suppressWarnings(as.numeric(scores))
  active_w <- w_new > 0
  if (any(!is.finite(scores[active_w])) || any(abs(scores[active_w] - round(scores[active_w])) > 1e-8)) {
    stop("New-data WLE scores must be finite, integer-valued categories.", call. = FALSE)
  }
  offset <- ifelse(active_w, round(scores) - enc$rating_min, 0)
  group <- step_group0 + 1L
  invalid <- which(active_w & (offset < enc$step_cat_min[group] | offset > enc$step_cat_max[group]))
  if (length(invalid)) {
    stop(sprintf("New-data WLE score at row %d falls outside the fitted rubric or category support.",
                 input_rows[invalid[1L]]), call. = FALSE)
  }
  levels <- .mfrm_sort_levels(newdata[[person_col]])
  list(levels = levels, person0 = match(persons, levels) - 1L, score0 = as.integer(offset), weights = as.double(w_new))
}

.mfrm_validate_ability_input <- function(x, n_rows, label = "`theta`") {
  if (!is.numeric(x) || is.factor(x) || is.object(x) || is.complex(x) || !is.null(dim(x))) {
    stop(label, " must contain plain numeric ability values; factor or character IDs are not coerced.", call. = FALSE)
  }
  if (!length(x) %in% c(1L, n_rows)) {
    stop(label, " must have length 1 or `nrow(newdata)` (", n_rows, ").", call. = FALSE)
  }
  as.double(rep_len(x, n_rows))
}

.mfrm_facet_predict_matrix <- function(em, facet_data, facet, levels) {
    fdf <- if (is.data.frame(facet_data)) facet_data else facet_data[[facet]]
    if (!is.data.frame(fdf))
        stop("Supply a covariate data frame for facet '", facet, "'.", call. = FALSE)
    id <- intersect(c(facet, "Level", "Element"), names(fdf))
    if (length(id)) .mfrm_check_columns(fdf, id[1L], "`facet_data`")
    ids <- if (length(id)) fdf[[id[1L]]] else rownames(fdf)
    rows <- match(levels, .mfrm_unique_covariate_ids(ids, paste0("`facet_data` for facet '", facet, "'")))
    if (anyNA(rows))
        stop("Unseen level(s) of facet '", facet, "' missing in `facet_data`: ",
             paste(unique(levels[is.na(rows)]), collapse = ", "), ".", call. = FALSE)
    .mfrm_require_covariates(em$terms, fdf, "`facet_data`")
    mf <- stats::model.frame(em$terms, data = fdf[rows, , drop = FALSE],
        xlev = em$xlevels, na.action = stats::na.pass)
    mm <- stats::model.matrix(em$terms, data = mf, contrasts.arg = em$contrasts)
    mm <- mm[, em$colnames, drop = FALSE]
    if (any(!is.finite(mm))) stop("Non-finite covariates in `facet_data` for '", facet, "'.", call. = FALSE)
    if (em$centered) mm <- sweep(mm, 2L, em$col_means, "-")
    mm
}

.mfrm_newdata_parameters <- function(object, newdata, facet_data = NULL) {
  enc <- object$encoding
  N_new <- nrow(newdata)
  base_eta <- numeric(N_new)
  f_lidx_list <- vector("list", length(enc$base_facets))
  for (f in seq_along(enc$base_facets)) {
      fnm <- enc$base_facets[f]
      vals_chr <- as.character(newdata[[fnm]])
      f_sub <- object$facets[object$facets$Facet == fnm, ]
      m_old <- match(vals_chr, f_sub$Level)
      b_row <- f_sub$Estimate[m_old]
      if (anyNA(m_old)) {
          em <- enc$explanatory_meta[[fnm]]
          if (!is.null(em) && !is.null(facet_data)) {
            unseen <- which(is.na(m_old))
            mm_new <- .mfrm_facet_predict_matrix(em, facet_data, fnm, vals_chr[unseen])
            exp_sub <- object$explanatory[object$explanatory$Facet == fnm, ]
            gam <- exp_sub$Estimate[match(colnames(mm_new), exp_sub$Term)]
            b_row[unseen] <- as.numeric(mm_new %*% gam)
          }
          else {
            stop("Unknown level(s) in `newdata[['", fnm, "']]`: ", paste(unique(vals_chr[is.na(m_old)]),
              collapse = ", "), ".", call. = FALSE)
          }
      }
      base_eta <- base_eta + enc$facet_signs[f] * b_row
      f_lidx_list[[f]] <- m_old - 1L
  }
  if (length(enc$interaction_meta) > 0L) {
      for (im in enc$interaction_meta) {
          fa <- match(im$facet_a, enc$base_facets)
          fb <- match(im$facet_b, enc$base_facets)
          unseen_int <- c(
            if (anyNA(f_lidx_list[[fa]])) paste0(im$facet_a, ": ", paste(unique(as.character(newdata[[im$facet_a]])[is.na(f_lidx_list[[fa]])]), collapse = ", ")),
            if (anyNA(f_lidx_list[[fb]])) paste0(im$facet_b, ": ", paste(unique(as.character(newdata[[im$facet_b]])[is.na(f_lidx_list[[fb]])]), collapse = ", "))
          )
          if (length(unseen_int)) {
            stop("Unseen level(s) (", paste(unseen_int, collapse = "; "),
                 ") have uncalibrated interaction parameters in '", im$name,
                 "'; covariates only predict main effects.", call. = FALSE)
          }
          Lb <- enc$facet_n_levels[fb]
          cidx <- f_lidx_list[[fa]] * Lb + f_lidx_list[[fb]] + 1L
          f_lidx_list[[im$facet_idx]] <- cidx - 1L
          i_sub <- object$interactions[object$interactions$Interaction == im$name, ]
          base_eta <- base_eta + enc$facet_signs[im$facet_idx] * i_sub$Estimate[cidx]
      }
  }
  sg0 <- if (!is.null(enc$step_design)) {
      .mfrm_observed_step_group(enc, newdata) - 1L
  } else if (enc$model_code == 1L) {
      sf_chr <- as.character(newdata[[enc$step_facet]])
      m_sg <- match(sf_chr, enc$step_owners)
      if (anyNA(m_sg))
          stop("Unseen level(s) (", enc$step_facet, ": ",
               paste(unique(sf_chr[is.na(m_sg)]), collapse = ", "),
               ") have uncalibrated step parameters in step_facet '",
               enc$step_facet, "'; covariates only predict main effects.", call. = FALSE)
      as.integer(m_sg - 1L)
  }
  else {
      integer(N_new)
  }
  alpha_new <- NULL
  if (!is.null(object$slopes) && nrow(object$slopes) > 0L) {
      alpha_new <- rep(1, N_new)
      for (fnm_s in enc$slope_facets) {
          sl_sub <- object$slopes[object$slopes$Facet == fnm_s, ]
          vals_s <- as.character(newdata[[fnm_s]])
          m_sl <- match(vals_s, sl_sub$Level)
          if (anyNA(m_sl)) {
              stop("Unseen level(s) (", fnm_s, ": ",
                   paste(unique(vals_s[is.na(m_sl)]), collapse = ", "),
                   ") have uncalibrated discrimination parameters in slope facet '",
                   fnm_s, "'; covariates only predict main effects.", call. = FALSE)
          }
          alpha_new <- alpha_new * sl_sub$Estimate[m_sl]
      }
  }
  list(offset = base_eta, group = sg0, alpha = alpha_new, index0 = f_lidx_list)
}

.mfrm_apply_wle_scale_gate <- function(out, scale_status, data, enc, sg0, person0, weights, facet_data = NULL) {
  if (is.null(data) || !all(enc$base_facets %in% names(data))) {
    if (!is.null(scale_status) && !isTRUE(scale_status$ready)) {
      reason <- paste(c("calibration_not_ready", scale_status$reason_codes), collapse = "/")
      has_obs <- (seq_len(nrow(out)) - 1L) %in% person0[weights > 0]
      out$Estimate[has_obs] <- NA_real_
      out$SE[has_obs] <- NA_real_
      out$Status[has_obs] <- reason
    }
    return(out)
  }
  row_reasons <- .mfrm_row_scale_reasons(scale_status, data, enc, sg0, facet_data)
  if (any(nzchar(row_reasons))) {
    for (p in seq_len(nrow(out))) {
      p_rows <- which(person0 == (p - 1L) & weights > 0)
      if (length(p_rows) && any(nzchar(row_reasons[p_rows]))) {
        out$Estimate[p] <- NA_real_
        out$SE[p] <- NA_real_
        out$Status[p] <- paste(unique(row_reasons[p_rows][nzchar(row_reasons[p_rows])]), collapse = "; ")
      }
    }
  }
  out
}

.mfrm_fixed_wle <- function(object, newdata, rows, input_rows = seq_len(nrow(newdata)), facet_data = NULL) {
  enc <- object$encoding
  scoring <- .mfrm_wle_newdata(newdata, enc, rows$group, input_rows)
  ans <- mfrm_cpp_fast_wle(
      as.integer(length(scoring$levels)),
      as.integer(enc$n_cat),
      as.integer(scoring$person0),
      scoring$score0,
      scoring$weights,
      as.double(rows$offset),
      object$step_cumulative,
      rows$group,
      enc$step_cat_min,
      enc$step_cat_max,
      as.double(if (is.null(rows$alpha)) numeric(0) else rows$alpha),
      as.integer(enc$slope_formula %||% 0L)
  )
  out <- data.frame(Person = scoring$levels, Estimate = ans$theta, SE = ans$se,
      Status = .mfrm_wle_status_label(ans$status, length(scoring$levels)), stringsAsFactors = FALSE)
  scale_status <- if ("scale_status" %in% names(object)) object$scale_status else
      if (inherits(object, "mfrm_fit")) .mfrm_scoring_scale_status(object) else NULL
  .mfrm_apply_wle_scale_gate(out, scale_status, newdata, enc, rows$group, scoring$person0, scoring$weights, facet_data)
}


.mfrm_unused_arguments <- function(method, supplied, hint) {
    labels <- if (is.null(supplied)) "unnamed" else ifelse(nzchar(supplied), supplied, "unnamed")
    stop(errorCondition(
        paste0("Unused argument(s) in ", method, " (", paste(labels, collapse = ", "), "). ", hint),
        class = "mfrm_unused_argument", arguments = supplied))
}
#' @export
predict.mfrm_fit <- function(object, newdata = NULL, type = c("response", "probs", "prob", "link", "fair",
    "wle", "eap"), person_data = NULL, facet_data = NULL, se.fit = FALSE, ..., theta = NULL,
    population_reference = NULL) {
    if (...length()) .mfrm_unused_arguments("predict()", ...names(),
        "Use `newdata` for new rows and `se.fit` for prediction standard errors.")
    .mfrm_validate_fit(object)
    type <- match.arg(type)
    if (!is.logical(se.fit) || length(se.fit) != 1L || is.na(se.fit))
        stop("`se.fit` must be TRUE or FALSE.", call. = FALSE)
    if (!is.null(population_reference) &&
        (!is.data.frame(population_reference) || nrow(population_reference) != 1L ||
         !length(all.vars(object$encoding$pop_terms)) || !is.null(theta) ||
         !object$encoding$person_col %in% names(newdata) || type %in% c("fair", "eap", "wle")))
        stop("Supply `population_reference` as a single covariate row for new IDs under a population regression, without `theta`.", call. = FALSE)
    if (!is.null(theta) && (is.null(newdata) || type %in% c("fair", "eap", "wle")))
        stop("`theta` sets ability for new predictions. Supply `newdata` and use 'response', 'link' or 'probs'.", call. = FALSE)
    if (isTRUE(se.fit) && !type %in% c("response", "link"))
        stop("`se.fit = TRUE` is unavailable for type = '", type, "'. Use 'response' or 'link' for prediction standard errors.", call. = FALSE)
    if (identical(type, "prob"))
        type <- "probs"
    enc <- object$encoding
    if (type != "wle")
        .mfrm_require_step_prediction(object)
    if (identical(type, "fair")) {
        if (!is.null(newdata)) stop("Fair scores are available for fitted persons only. Omit `newdata`.", call. = FALSE)
        support <- .mfrm_score_support(object)
        if (any(support$blocked))
            warning(sum(support$blocked), " Fair averages withheld. ", .mfrm_score_message(support$reason, object$interactions),
                    " Keep affected decisions pending. See ?mfrmr_messages.", call. = FALSE)
        pt <- .mfrm_checked_persons(object, support)
        return(stats::setNames(pt$FairM, pt$Person))
    }
    if (identical(type, "eap")) {
        if (!is.null(newdata))
            stop("EAP scoring of new ratings is unavailable. Omit `newdata` for fitted EAP scores.", call. = FALSE)
        pt <- .mfrm_checked_persons(object)
        return(data.frame(Person = pt$Person, Estimate = pt$EAP, SE = pt$PosteriorSD,
            stringsAsFactors = FALSE))
    }
    if (identical(type, "wle") && is.null(newdata)) {
        out <- data.frame(Person = object$person$Person, Estimate = object$person$WLE, SE = object$person$WLE_SE,
            Status = object$person$WLEStatus %||% rep(NA_character_, nrow(object$person)),
            stringsAsFactors = FALSE)
        return(.mfrm_apply_wle_scale_gate(out, .mfrm_scoring_scale_status(object),
            enc$retained_data, enc, enc$step_group0, enc$person0, enc$weight))
    }
    pop_pred_X <- NULL
    if (is.null(newdata)) {
        th_row <- object$person$Estimate[enc$person0 + 1L]
        base_eta <- numeric(enc$n_obs)
        for (f in seq_along(enc$facets)) {
            fnm <- enc$facets[f]
            if (f <= length(enc$base_facets)) {
                f_sub <- object$facets[object$facets$Facet == fnm, ]
                b_vec <- f_sub$Estimate[match(enc$facet_levels[[f]], f_sub$Level)]
            }
            else {
                i_sub <- object$interactions[object$interactions$Interaction == fnm, ]
                b_vec <- i_sub$Estimate
            }
            base_eta <- base_eta + enc$facet_signs[f] * b_vec[enc$facet_mat0[, f] + 1L]
        }
        eta_vec <- th_row + base_eta
        sg0 <- enc$step_group0
    }
    else {
        if (!is.data.frame(newdata) || nrow(newdata) == 0L) {
            stop("`newdata` must be a non-empty data.frame.", call. = FALSE)
        }
        model_cols <- unique(c(enc$person_col, enc$base_facets, enc$score_col, enc$weight_col))
        .mfrm_check_columns(newdata, c(model_cols, "theta", "Theta"))
        miss_f <- setdiff(enc$base_facets, names(newdata))
        if (length(miss_f) > 0L) {
            stop("`newdata` is missing facet column(s): ", paste(miss_f, collapse = ", "), ".", call. = FALSE)
        }
        id_cols <- intersect(c(enc$person_col, enc$base_facets), names(newdata))
        if (!is.null(enc$trimmed_ids)) {
            newdata <- .mfrm_normalize_ids(newdata, id_cols)$data
        } else {
            for (id in id_cols) .mfrm_id_labels(newdata[[id]], id)
        }
        N_new <- nrow(newdata)
        if (!is.null(enc$step_design) && type != "wle") {
            object <- .mfrm_project_steps(object, newdata, se.fit)
            enc <- object$encoding
        }
        rows <- .mfrm_newdata_parameters(object, newdata, facet_data)
        if (identical(type, "wle")) return(.mfrm_fixed_wle(object, newdata, rows, facet_data = facet_data))
        m_p <- NULL
        unseen_p <- integer()
        base_eta <- rows$offset
        sg0 <- rows$group
        pop_pred_X <- NULL
        has_th_low <- "theta" %in% names(newdata) && !("theta" %in% model_cols)
        has_th_up <- "Theta" %in% names(newdata) && !("Theta" %in% model_cols)
        if (has_th_low && has_th_up) {
            v_low <- .mfrm_validate_ability_input(newdata[["theta"]], N_new, "`newdata$theta`")
            v_up <- .mfrm_validate_ability_input(newdata[["Theta"]], N_new, "`newdata$Theta`")
            if (!isTRUE(all.equal(v_low, v_up))) {
                stop("theta and Theta specify different abilities; supply one ability column.", call. = FALSE)
            }
        }
        th_attr <- attr(newdata, ".mfrm_theta", exact = TRUE)
        if (!is.null(population_reference) && (has_th_low || has_th_up || !is.null(th_attr)))
            stop("Supply either `population_reference` or explicit abilities.", call. = FALSE)
        if (!is.null(names(theta)) && !identical(names(theta), as.character(newdata[[enc$person_col]])))
            stop("Names on `theta` must match the person ID in each row. Align by ID first or use unname(theta) for positional values.", call. = FALSE)
        if (!is.null(th_attr)) {
            th_row <- .mfrm_validate_ability_input(th_attr, N_new, "`attr(newdata, '.mfrm_theta')`")
        }
        else if (!is.null(theta)) {
            th_row <- .mfrm_validate_ability_input(theta, N_new, "`theta`")
        }
        else if (has_th_low) {
            th_row <- .mfrm_validate_ability_input(newdata[["theta"]], N_new, "`newdata$theta`")
        }
        else if (has_th_up) {
            th_row <- .mfrm_validate_ability_input(newdata[["Theta"]], N_new, "`newdata$Theta`")
        }
        else if (enc$person_col %in% names(newdata)) {
            p_chr <- as.character(newdata[[enc$person_col]])
            # Numeric NaN would otherwise match a literal ID called "NaN".
            p_chr[is.na(newdata[[enc$person_col]])] <- NA_character_
            m_p <- match(p_chr, object$person$Person)
            th_row <- object$person$Estimate[m_p]
            missing_id <- which(is.na(p_chr))
            if (length(missing_id)) {
                warning(warningCondition(paste0("Missing person ID in `", enc$person_col,
                    "` at row(s) ", paste(utils::head(missing_id, 5L), collapse = ", "),
                    if (length(missing_id) > 5L) " ..." else "",
                    ". Predictions are NA. Check the roster or supply `theta` for known abilities."),
                    class = "mfrm_missing_person_id", rows = missing_id))
            }
            unseen_p <- which(is.na(m_p) & !is.na(p_chr))
            if (length(unseen_p)) {
                pop <- .mfrm_predict_population(object, p_chr, unseen_p, person_data, population_reference)
                th_row[unseen_p] <- pop$theta
                pop_pred_X <- pop$design
            }
        }
        else {
            th_row <- rep(0, N_new)
        }
        eta_vec <- th_row + base_eta
    }
    sform <- enc$slope_formula %||% 0L
    alpha_row <- NULL
    if (!is.null(object$slopes) && nrow(object$slopes) > 0L) {
        if (is.null(newdata)) {
            alpha_row <- object$alpha_obs
        }
        else {
            alpha_row <- rows$alpha
        }
    }
    ev <- .mfrm_eval_row_predictions(eta_vec = eta_vec, step_cum = object$step_cumulative, step_group0 = sg0,
        step_cat_min = enc$step_cat_min, step_cat_max = enc$step_cat_max, rating_min = enc$rating_min, alpha_vec = alpha_row,
        theta_vec = th_row, base_eta_vec = base_eta, slope_formula = sform)
    if (!is.null(newdata)) {
        support <- .mfrm_score_support(object, rows, m_p)
        blocked <- support$blocked
        if (any(blocked)) {
            ev$probs[blocked, ] <- NA_real_
            ev$eta[blocked] <- ev$expected[blocked] <- NA_real_
            warning(sum(blocked), " prediction rows withheld. ", .mfrm_score_message(support$reason, object$interactions),
                    " Match NA rows to newdata. See ?mfrmr_messages.", call. = FALSE)
        }
        if (identical(enc$interaction_policy, "observed_cells") && length(enc$interaction_meta) > 0L) {
            unobs_int <- rep(FALSE, nrow(newdata))
            for (im in enc$interaction_meta) {
                if (is.null(im$observed_cells)) next
                cidx0 <- rows$index0[[im$facet_idx]]
                if (length(cidx0) == length(unobs_int)) {
                    unobs_int <- unobs_int | (is.finite(cidx0) & !im$observed_cells[cidx0 + 1L])
                }
            }
            if (any(unobs_int)) {
                ev$probs[unobs_int, ] <- NA_real_
                ev$eta[unobs_int] <- ev$expected[unobs_int] <- NA_real_
                warning(sprintf(
                    "%d prediction row(s) hit unobserved interaction cells under interaction_policy = 'observed_cells' and were returned as NA.",
                    sum(unobs_int)
                ), call. = FALSE)
            }
        }
        if (length(unseen_p) && any(!is.na(m_p))) {
            used <- unseen_p[is.finite(ev$expected[unseen_p])]
            if (length(used)) {
                basis <- if (is.null(pop_pred_X)) "zero ability" else "the model population mean"
                text <- paste0("New person IDs at row(s) ",
                    paste(utils::head(used, 5L), collapse = ", "), if (length(used) > 5L) " ..." else "",
                    " use ", basis, ". These predictions do not estimate individual ability.\n")
                # Preserve the structured message on R versions before 4.6.
                message(structure(list(message = text, call = NULL, rows = used, basis = basis),
                                  class = c("mfrm_new_person_reference", "message", "condition")))
            }
        }
    }
    if (identical(type, "probs"))
        return(ev$probs)
    val <- if (identical(type, "link"))
        ev$eta
    else ev$expected
    if (!isTRUE(se.fit))
        return(val)
    V <- object$xi_covariance_model
    se_out <- rep(NA_real_, length(val))
    if (is.null(object$facets$MLEEstimate) && .mfrm_readiness(object)$ready && all(is.finite(V))) {
        G <- .mfrm_prediction_gradient(object, newdata, ev, th_row, base_eta, sg0, alpha_row, type, facet_data, pop_X_new = pop_pred_X)
        ok <- is.finite(val)
        G <- G[ok, , drop = FALSE]
        se_out[ok] <- sqrt(pmax(0, rowSums((G %*% V) * G)))
    }
    list(fit = val, se.fit = se_out)
}

#' @export
fitted.mfrm_fit <- function(object, type = c("response", "probs", "prob"), ...) {
    .mfrm_validate_fit(object)
    type <- match.arg(type)
    predict.mfrm_fit(object, newdata = NULL, type = type, ...)
}

#' @export
residuals.mfrm_fit <- function(object, type = c("response", "pearson", "standardized"), ...) {
    .mfrm_validate_fit(object)
    type <- match.arg(type)
    .mfrm_require_step_prediction(object)
    enc <- object$encoding
    th_row <- object$person$Estimate[enc$person0 + 1L]
    base_eta <- numeric(enc$n_obs)
    for (f in seq_along(enc$facets)) {
        fnm <- enc$facets[f]
        if (f <= length(enc$base_facets)) {
            f_sub <- object$facets[object$facets$Facet == fnm, ]
            b_vec <- f_sub$Estimate[match(enc$facet_levels[[f]], f_sub$Level)]
        }
        else {
            i_sub <- object$interactions[object$interactions$Interaction == fnm, ]
            b_vec <- i_sub$Estimate
        }
        base_eta <- base_eta + enc$facet_signs[f] * b_vec[enc$facet_mat0[, f] + 1L]
    }
    ev <- .mfrm_eval_row_predictions(eta_vec = th_row + base_eta, step_cum = object$step_cumulative, step_group0 = enc$step_group0,
        step_cat_min = enc$step_cat_min, step_cat_max = enc$step_cat_max, rating_min = enc$rating_min, alpha_vec = if (!is.null(object$slopes))
            object$alpha_obs
        else NULL, theta_vec = th_row, base_eta_vec = base_eta, slope_formula = enc$slope_formula %||% 0L)
    y_obs <- enc$rating_min + enc$score0
    raw_res <- y_obs - ev$expected
    if (identical(type, "response"))
        return(raw_res)
    ifelse(is.finite(ev$variance) & ev$variance > 1e-12, raw_res/sqrt(ev$variance), NA_real_)
}

.mfrm_likelihood_n <- function(object) {
    if (identical(object$method, "MML")) object$n_person else object$n_obs
}

.mfrm_quadrature_note <- function(fit) {
    if (identical(fit$method, "MML") && isFALSE(fit$quadrature_check$stable))
        "Quadrature stability was not established. Use logLik, AIC and BIC for diagnostics only. Inspect quadrature_check before comparing models."
}

#' @export
logLik.mfrm_fit <- function(object, ...) {
    .mfrm_validate_fit(object)
    note <- .mfrm_quadrature_note(object)
    if (!is.null(note)) warning(note, call. = FALSE)
    structure(object$loglik, df = object$n_free_par, nobs = .mfrm_likelihood_n(object), class = "logLik")
}

.mfrm_information_criteria <- function(fits, call, criterion, k = 2) {
    if (!is.numeric(k) || length(k) != 1L || !is.finite(k))
        stop("k must be a finite numeric penalty.", call. = FALSE)
    if (length(fits) == 1L) {
        ll <- stats::logLik(fits[[1L]])
        penalty <- if (criterion == "BIC") log(attr(ll, "nobs", exact = TRUE)) else k
        return(-2 * as.numeric(ll) + penalty * attr(ll, "df", exact = TRUE))
    }
    if (any(vapply(fits, inherits, logical(1), "mfrm_testlet"))) {
        if (any(vapply(fits, function(f) inherits(f, "mfrm_fit") && .mfrm_is_penalized(f), logical(1))))
            stop(criterion, " comparison requires unpenalized likelihood estimates.", call. = FALSE)
        t <- .testlet_compare_models(fits, paste0("Model", seq_along(fits)), nested = FALSE)
        if (!all(t$InferenceReady) || any(!is.finite(c(t$AIC, t$BIC))))
            stop(criterion, " comparison unavailable. Calibration requires review. See summary() for each fit.", call. = FALSE)
        t$Model <- t$Call
    } else {
        cmp <- .mfrm_compare_fits(fits, warn_constraints = FALSE)
        if (!cmp$comparison_basis$ic_comparable)
            stop(criterion, " comparison unavailable: ", cmp$comparison_basis$ic_reason, call. = FALSE)
        t <- cmp$table
    }
    expr <- c(list(call$object), as.list(call$...))
    labels <- vapply(seq_along(fits), function(i) {
        if (!is.null(names(fits)) && nzchar(names(fits)[i])) return(names(fits)[i])
        if (is.symbol(expr[[i]]) || is.call(expr[[i]])) return(deparse1(expr[[i]]))
        t$Model[i]
    }, character(1))
    out <- data.frame(df = t$FreeParams, row.names = make.unique(labels))
    out[[criterion]] <- if (criterion == "BIC") t$BIC else -2 * t$LogLik + k * t$FreeParams
    out
}

#' @export
AIC.mfrm_fit <- function(object, ..., k = 2) {
    .mfrm_information_criteria(c(list(object), list(...)), match.call(expand.dots = FALSE), "AIC", k)
}

#' @export
BIC.mfrm_fit <- function(object, ...) {
    .mfrm_information_criteria(c(list(object), list(...)), match.call(expand.dots = FALSE), "BIC")
}

#' @export
nobs.mfrm_fit <- function(object, ...) {
    .mfrm_validate_fit(object)
    object$n_obs
}

#' @export
formula.mfrm_fit <- function(x, ...) {
    .mfrm_validate_fit(x)
    if (!is.null(x[["formula"]])) return(x$formula)
    enc <- x$encoding
    base_f <- enc$base_facets
    is_dum <- enc$facet_dummy[seq_along(base_f)]
    main_terms <- base_f[is.na(is_dum) | is_dum == 0L]
    if (!length(main_terms)) main_terms <- base_f
    int_terms <- names(enc$interaction_meta)
    terms <- c(main_terms, int_terms)
    stats::as.formula(paste("~", paste(terms, collapse = " + ")), env = baseenv())
}

#' @export
weights.mfrm_fit <- function(object, ...) {
    .mfrm_validate_fit(object)
    as.numeric(object$encoding$weight)
}

#' @export
deviance.mfrm_fit <- function(object, ...) {
    .mfrm_validate_fit(object)
    ll <- as.numeric(stats::logLik(object))
    if (is.finite(ll)) -2 * ll else NA_real_
}

.mfrm_warn_population_link <- function(object) {
    if (!identical(object$method, "MML")) return(invisible(NULL))
    loc <- .mfrm_current_location_rank(object)
    if (loc$rank < loc$columns)
        warning(warningCondition(
            paste("Some MML locations rely on population assumptions.",
                  "Use mfrm_contrasts() to check support before interpreting facet differences."),
            class = "mfrm_population_link_warning", call = NULL))
}

.mfrm_check_parameter_names <- function(labels) {
    i <- anyDuplicated(labels)
    if (i) stop("Ambiguous parameter name '", labels[i],
                "'. Rename the conflicting facet, level or population predictor and refit.", call. = FALSE)
}

#' @export
coef.mfrm_fit <- function(object, type = c("all", "facets", "locations", "steps", "slopes", "person", "persons",
    "explanatory", "interactions", "population", "free"), ...) {
    rlang::check_dots_empty()
    .mfrm_validate_fit(object)
    type <- match.arg(type)
    if (identical(type, "locations"))
        type <- "facets"
    if (type %in% c("all", "facets", "free", "explanatory", "interactions"))
        .mfrm_warn_population_link(object)
    if (identical(type, "persons"))
        type <- "person"
    if (identical(type, "free"))
        return(object$xi)
    if (type %in% c("facets", "all")) object$facets <- .mfrm_checked_facets(object)
    if (identical(type, "facets")) {
        return(stats::setNames(object$facets$Estimate, paste0(object$facets$Facet, ":", object$facets$Level)))
    }
    if (identical(type, "steps")) {
        st_tb <- .mfrm_refresh_steps(object)$steps
        return(stats::setNames(st_tb$Estimate, paste0(st_tb$ScaleLevel, ":", st_tb$Step)))
    }
    if (identical(type, "slopes")) {
        if (is.null(object$slopes) || nrow(object$slopes) == 0L)
            return(numeric(0))
        return(stats::setNames(object$slopes$Estimate, paste0(object$slopes$Facet, ":", object$slopes$Level)))
    }
    if (identical(type, "person")) {
        if (!.mfrm_step_prediction_ready(object))
            warning("Person estimates are for diagnostic review only. Step calibration unavailable: ",
                    object$step_calibration$status %||% "missing_calibration",
                    ". Inspect mfrm_step_thresholds().", call. = FALSE)
        return(stats::setNames(.mfrm_checked_persons(object)$Estimate, paste0("Person:", object$person$Person)))
    }
    if (identical(type, "explanatory")) {
        if (is.null(object$explanatory))
            return(numeric(0))
        return(stats::setNames(object$explanatory$Estimate, paste0(object$explanatory$Facet, ":", object$explanatory$Term)))
    }
    if (identical(type, "interactions")) {
        if (is.null(object$interactions))
            return(numeric(0))
        labels <- paste0(object$interactions$Interaction, ":", object$interactions$LevelA,
                         ":", object$interactions$LevelB)
        .mfrm_check_parameter_names(labels)
        return(stats::setNames(object$interactions$Estimate, labels))
    }
    if (identical(type, "population")) {
        .mfrm_require_population(object)
        if (is.null(object$population$table))
            return(c("Pop:(Intercept)" = 0, "Pop:SD" = unname(object$population$sigma)))
        return(stats::setNames(object$population$table$Estimate, paste0("Pop:", object$population$table$Term)))
    }
    .mfrm_all_coefficients(.mfrm_refresh_steps(object))
}

.mfrm_all_coefficients <- function(object) {
    st_all <- object$steps
    result <- c(stats::setNames(object$facets$Estimate, paste0(object$facets$Facet, ":", object$facets$Level)), stats::setNames(st_all$Estimate,
        paste0(st_all$ScaleLevel, ":", st_all$Step)), if (!is.null(object$slopes) && nrow(object$slopes) >
        0L) {
        stats::setNames(object$slopes$Estimate, paste0("Slope:", object$slopes$Facet, ":", object$slopes$Level))
    }, if (!is.null(object$explanatory)) {
        stats::setNames(object$explanatory$Estimate, paste0("Explanatory:", object$explanatory$Facet, ":",
            object$explanatory$Term))
    }, if (!is.null(object$population$table)) {
        stats::setNames(object$population$table$Estimate, paste0("Pop:", object$population$table$Term))
    })
    .mfrm_check_parameter_names(names(result))
    result
}

#' @export
vcov.mfrm_fit <- function(object, component = c("design", "facets", "steps", "slopes", "explanatory", "population",
    "reported_population"),
    se_type = c("model", "sandwich"), facet = NULL, ...) {
    rlang::check_dots_empty()
    .mfrm_validate_fit(object)
    if (!is.null(facet) && missing(component)) component <- "facets"
    component <- match.arg(component)
    if (component %in% c("population", "reported_population")) .mfrm_require_population(object)
    if (.mfrm_ordinary_jml(object)) {
        audit <- .mfrm_current_boundary(object)
        if (!identical(audit$status, "finite_identified"))
            stop("Full JML covariance unavailable (", audit$status,
                 "). Use mfrm_contrasts() to assess a specified facet contrast.", call. = FALSE)
    } else if (identical(object$method, "JML") && identical(object$model, "GPCM")) {
        audit <- .mfrm_current_boundary(object)
        if (isTRUE(audit$detected) || audit$status %in% c("solver_unavailable", "information_unavailable"))
            stop("GMFRM JML covariance unavailable (", audit$status, ").", call. = FALSE)
    }
    se_type <- match.arg(se_type)
    .mfrm_check_interval_basis(object, component, se_type)
    if (!is.null(facet) && (!is.character(facet) || length(facet) != 1L || is.na(facet)))
        stop("`facet` must name one fitted facet.", call. = FALSE)
    if (!is.null(facet) && !component %in% c("facets", "slopes"))
        stop("Use `facet` only with component = 'facets' or 'slopes'.", call. = FALSE)
    if (component %in% c("design", "facets", "explanatory")) .mfrm_warn_population_link(object)
    result <- .mfrm_covariance_block(object, component, se_type, facet)
    if (length(object$encoding$duplicate_rows) && identical(object$encoding$repeated_ratings, "review")) {
        tag <- function(V) {
            attr(V, "inference_reasons") <- "repeated_rating_cells_require_review"
            V
        }
        result <- if (is.list(result)) lapply(result, tag) else tag(result)
    }
    result
}

.mfrm_covariance_block <- function(object, component, se_type, facet) {
    use_sw <- identical(se_type, "sandwich")
    if (identical(component, "design")) {
        return(if (use_sw) object$xi_covariance_sandwich else object$xi_covariance_model)
    }
    if (identical(component, "steps")) {
        object <- .mfrm_refresh_steps(object)
        return(if (use_sw) object$step_covariance_sandwich else object$step_covariance_model)
    }
    if (identical(component, "slopes")) {
        sl_cov <- if (use_sw)
            object$slope_covariance_sandwich
        else object$slope_covariance_model
        if (is.null(sl_cov) || length(sl_cov) == 0L)
            return(matrix(0, 0L, 0L))
        if (!is.null(facet)) {
            if (!facet %in% names(sl_cov)) {
                stop("`facet` must be one of: ", paste(names(sl_cov), collapse = ", "), ".", call. = FALSE)
            }
            return(sl_cov[[facet]])
        }
        if (length(sl_cov) == 1L)
            return(sl_cov[[1L]])
        return(sl_cov)
    }
    if (identical(component, "explanatory")) {
        V <- if (use_sw)
            object$xi_covariance_sandwich
        else object$xi_covariance_model
        idx <- unlist(lapply(object$encoding$explanatory_meta, function(em) {
            f <- em$facet_idx
            object$xi_layout$facet_start[f] + seq_len(object$xi_layout$facet_len[f])
        }))
        if (length(idx) == 0L || nrow(V) < max(idx))
            return(matrix(0, 0L, 0L))
        return(V[idx, idx, drop = FALSE])
    }
    if (identical(component, "reported_population")) {
        # The stored covariance uses log(SD). Transform both axes, including
        # the regression cross-covariances. Fixed quantities have no SE.
        b <- coef.mfrm_fit(object, "population")
        out <- matrix(NA_real_, length(b), length(b), dimnames = list(names(b), names(b)))
        V <- .mfrm_covariance_block(object, "population", se_type, NULL)
        if (!nrow(V)) return(out)
        labels <- rownames(V)
        jac <- rep(1, nrow(V))
        # With a fixed SD, 'log_sd' can itself be a regression term.
        if (!isTRUE(object$encoding$fix_pop_sd)) {
            jac[nrow(V)] <- b[["Pop:SD"]]
            labels[nrow(V)] <- "Pop:SD"
        }
        out[labels, labels] <- V * tcrossprod(jac)
        return(out)
    }
    if (identical(component, "population")) {
        V <- if (use_sw)
            object$xi_covariance_sandwich
        else object$xi_covariance_model
        n_xi <- object$xi_layout$n_xi
        if (nrow(V) <= n_xi)
            return(matrix(0, 0L, 0L))
        idx <- seq.int(n_xi + 1L, nrow(V))
        return(V[idx, idx, drop = FALSE])
    }
    cov_list <- if (use_sw)
        object$covariance_sandwich
    else object$covariance_model
    if (is.null(facet)) {
        if (length(object$encoding$base_facets) == 1L)
            return(cov_list[[1L]])
        return(cov_list[object$encoding$base_facets])
    }
    if (!facet %in% names(cov_list)) {
        stop("`facet` must be one of: ", paste(names(cov_list), collapse = ", "), ".", call. = FALSE)
    }
    .mfrm_check_parameter_names(rownames(cov_list[[facet]]))
    cov_list[[facet]]
}

# 1D C++ profile-likelihood CI helper for any affine structural parameter row (or free xi coordinate)
.mfrm_profile_targets_ci <- function(object, targets, level = 0.95) {
  if (.mfrm_is_penalized(object) ||
      identical(object$method, "JML_jeffreys")) {
    stop(
      "Profile likelihood intervals (`se_type = 'profile'`) require an unpenalized MLE/MML/CML calibration.",
      call. = FALSE
    )
  }
  enc <- object$encoding
  lay <- object$xi_layout
  ll_max <- object$loglik
  crit <- 0.5 * stats::qchisq(level, df = 1L)
  target_ll <- ll_max - crit
  xi_hat <- object$xi

  n_fac <- length(enc$facets)
  K <- enc$n_cat - 1L
  G <- enc$n_step_groups

  base_f_d0 <- vector("list", n_fac)
  base_f_B <- vector("list", n_fac)
  for (f in seq_len(n_fac)) {
    Lf <- enc$facet_n_levels[f]
    if (enc$facet_dummy[f] == 1L) {
      base_f_d0[[f]] <- numeric(Lf)
      base_f_B[[f]] <- matrix(0.0, Lf, 0L)
    } else if (enc$has_custom_facet_map[f] == 1L) {
      base_f_d0[[f]] <- enc$custom_facet_d0[[f]]
      base_f_B[[f]] <- enc$custom_facet_B[[f]]
    } else {
      d0 <- numeric(Lf)
      anc <- which(enc$anchor_fixed[[f]] == 1L)
      unanc <- which(enc$anchor_fixed[[f]] == 0L)
      if (length(anc) > 0L) d0[anc] <- enc$anchor_val[[f]][anc]
      targ <- if (enc$centering_scope == 1L) -sum(d0[anc]) else 0.0
      if (length(unanc) == 0L) {
        B <- matrix(0.0, Lf, 0L)
      } else if (enc$facet_noncenter[f] == 1L) {
        B <- matrix(0.0, Lf, length(unanc))
        B[cbind(unanc, seq_along(unanc))] <- 1.0
      } else {
        qf <- length(unanc) - 1L
        d0[unanc[length(unanc)]] <- targ
        B <- matrix(0.0, Lf, qf)
        if (qf > 0L) {
          B[cbind(unanc[seq_len(qf)], seq_len(qf))] <- 1.0
          B[unanc[length(unanc)], ] <- -1.0
        }
      }
      base_f_d0[[f]] <- d0
      base_f_B[[f]] <- B
    }
  }

  if (isTRUE(enc$has_custom_step_map)) {
    base_s_d0 <- enc$custom_step_d0
    base_s_B <- enc$custom_step_B
    base_s_fix <- enc$custom_step_fixed
  } else {
    qs <- lay$step_len
    base_s_d0 <- rep(NA_real_, G * K)
    base_s_B <- matrix(0.0, G * K, qs)
    base_s_fix <- rep(1L, G * K)
    cc <- 0L
    for (g in seq_len(G)) {
      ag <- enc$step_cat_min[g]
      bg <- enc$step_cat_max[g]
      Kg <- bg - ag
      if (Kg >= 1L) base_s_d0[(g - 1L) * K + seq.int(ag + 1L, bg)] <- 0.0
      if (Kg >= 2L) {
        for (t in seq_len(Kg - 1L)) {
          rt <- (g - 1L) * K + ag + t
          rl <- (g - 1L) * K + bg
          base_s_B[rt, cc + t] <- 1.0
          base_s_B[rl, cc + t] <- -1.0
          base_s_fix[rt] <- 0L
        }
        base_s_fix[(g - 1L) * K + bg] <- 0L
        cc <- cc + (Kg - 1L)
      }
    }
  }

  eliminate_affine_row <- function(d0, B, r, val) {
    if (ncol(B) == 0L || !is.finite(d0[r])) return(NULL)
    brow <- B[r, ]
    p_col <- which.max(abs(brow))
    piv <- brow[p_col]
    if (!is.finite(piv) || abs(piv) <= 1e-12) return(NULL)
    act <- is.finite(d0)
    d0_new <- d0
    d0_new[act] <- d0[act] + B[act, p_col] * ((val - d0[r]) / piv)
    B_rem <- B[, -p_col, drop = FALSE]
    if (ncol(B_rem) > 0L) {
      B_rem[act, ] <- B_rem[act, , drop = FALSE] - outer(B[act, p_col], brow[-p_col] / piv)
    }
    list(d0 = d0_new, B = B_rem, p_col = p_col)
  }

  eval_target_ll <- function(tg, val) {
    ds_p <- enc
    ds_p$has_custom_facet_map <- rep(1L, n_fac)
    ds_p$custom_facet_d0 <- base_f_d0
    ds_p$custom_facet_B <- base_f_B
    ds_p$custom_facet_q <- vapply(base_f_B, ncol, integer(1))
    ds_p$has_custom_step_map <- TRUE
    ds_p$custom_step_d0 <- base_s_d0
    ds_p$custom_step_B <- base_s_B
    ds_p$custom_step_q <- ncol(base_s_B)
    ds_p$custom_step_fixed <- base_s_fix

    j_drop <- NA_integer_
    if (identical(tg$kind, "xi")) {
      j_global <- tg$index
      j_drop <- j_global
      if (j_global <= lay$step_start) {
        f_hit <- which(lay$facet_start < j_global & (lay$facet_start + lay$facet_len) >= j_global)[1L]
        c_loc <- j_global - lay$facet_start[f_hit]
        Bf <- ds_p$custom_facet_B[[f_hit]]
        ds_p$custom_facet_d0[[f_hit]] <- ds_p$custom_facet_d0[[f_hit]] + Bf[, c_loc] * val
        ds_p$custom_facet_B[[f_hit]] <- Bf[, -c_loc, drop = FALSE]
        ds_p$custom_facet_q[f_hit] <- ncol(ds_p$custom_facet_B[[f_hit]])
      } else if (j_global <= (lay$slope_start %||% (lay$step_start + lay$step_len))) {
        c_loc <- j_global - lay$step_start
        Bs <- ds_p$custom_step_B
        act <- is.finite(ds_p$custom_step_d0)
        ds_p$custom_step_d0[act] <- ds_p$custom_step_d0[act] + Bs[act, c_loc] * val
        ds_p$custom_step_B <- Bs[, -c_loc, drop = FALSE]
        ds_p$custom_step_q <- ncol(ds_p$custom_step_B)
      } else {
        sl_lens <- enc$slope_q
        sl_starts <- lay$slope_offset
        s_hit <- which(sl_starts < j_global & (sl_starts + sl_lens) >= j_global)[1L]
        c_loc <- j_global - sl_starts[s_hit]
        Bsl <- ds_p$slope_B[[s_hit]]
        ds_p$slope_d0[[s_hit]] <- ds_p$slope_d0[[s_hit]] + Bsl[, c_loc] * val
        ds_p$slope_B[[s_hit]] <- Bsl[, -c_loc, drop = FALSE]
        ds_p$slope_q[s_hit] <- ncol(ds_p$slope_B[[s_hit]])
      }
    } else if (identical(tg$kind, "facet_row")) {
      f_hit <- tg$block
      el <- eliminate_affine_row(ds_p$custom_facet_d0[[f_hit]], ds_p$custom_facet_B[[f_hit]], tg$row, val)
      if (is.null(el)) return(NA_real_)
      ds_p$custom_facet_d0[[f_hit]] <- el$d0
      ds_p$custom_facet_B[[f_hit]] <- el$B
      ds_p$custom_facet_q[f_hit] <- ncol(el$B)
      j_drop <- lay$facet_start[f_hit] + el$p_col
    } else if (identical(tg$kind, "step_row")) {
      el <- eliminate_affine_row(ds_p$custom_step_d0, ds_p$custom_step_B, tg$row, val)
      if (is.null(el)) return(NA_real_)
      ds_p$custom_step_d0 <- el$d0
      ds_p$custom_step_B <- el$B
      ds_p$custom_step_q <- ncol(el$B)
      j_drop <- lay$step_start + el$p_col
    } else if (identical(tg$kind, "slope_row")) {
      s_hit <- tg$block
      el <- eliminate_affine_row(ds_p$slope_d0[[s_hit]], ds_p$slope_B[[s_hit]], tg$row, val)
      if (is.null(el)) return(NA_real_)
      ds_p$slope_d0[[s_hit]] <- el$d0
      ds_p$slope_B[[s_hit]] <- el$B
      ds_p$slope_q[s_hit] <- ncol(el$B)
      j_drop <- lay$slope_offset[s_hit] + el$p_col
    } else {
      return(NA_real_)
    }

    ctrl_p <- object$control
    ctrl_p$compute_diagnostics <- FALSE
    ctrl_p$compute_wle <- FALSE
    ctrl_p$bias_facet_a <- -1L
    ctrl_p$bias_facet_b <- -1L
    ctrl_p$warm_init <- if (!is.na(j_drop) && length(xi_hat) >= j_drop) as.double(xi_hat[-j_drop]) else numeric(0)
    rw <- tryCatch(mfrm_cpp_fast_fit_spec(ds_p, ctrl_p), error = function(e) {
      if (identical(conditionMessage(e), "MML final log likelihood is not finite.")) return(NULL)
      stop(e)
    })
    if (!isTRUE(rw$converged)) return(NA_real_)
    as.numeric(rw$loglik)
  }

  out_ci <- matrix(NA_real_, nrow = length(targets), ncol = 2L)
  z_mult <- stats::qnorm(0.5 + 0.5 * level)
  for (ii in seq_along(targets)) {
    tg <- targets[[ii]]
    est <- tg$est
    se0 <- tg$se
    if (!is.finite(est) || !is.finite(se0) || se0 <= 0) next
    for (dir in c(-1.0, 1.0)) {
      step <- dir * max(1e-3, z_mult * se0)
      x_lo <- est
      x_hi <- est + step
      f_hi <- eval_target_ll(tg, x_hi) - target_ll
      for (k_exp in seq_len(8L)) {
        if (!is.finite(f_hi) || f_hi <= 0.0) break
        x_lo <- x_hi
        step <- step * 1.8
        x_hi <- est + step
        f_hi <- eval_target_ll(tg, x_hi) - target_ll
      }
      # A large Wald step can skip over a finite root into an invalid
      # part of the likelihood. Only bracket with successful refits.
      if (!is.finite(f_hi) && identical(object$method, "MML")) {
        invalid <- x_hi
        while (abs(invalid - x_lo) > 1e-4) {
          x_hi <- x_lo + (invalid - x_lo) / 2
          if (x_hi == invalid || x_hi == x_lo) break
          f_hi <- eval_target_ll(tg, x_hi) - target_ll
          if (!is.finite(f_hi)) invalid <- x_hi
          else if (f_hi > 0) x_lo <- x_hi
          else break
        }
      }
      if (is.finite(f_hi) && f_hi <= 0.0) {
        iv <- sort(c(x_lo, x_hi))
        rt <- tryCatch(
          stats::uniroot(function(v) {
            value <- eval_target_ll(tg, v) - target_ll
            if (!is.finite(value)) stop("Profile likelihood unavailable.")
            value
          }, interval = iv, tol = 1e-4, check.conv = TRUE)$root,
          error = function(e) NA_real_
        )
        out_ci[ii, if (dir < 0) 1L else 2L] <- rt
      }
    }
  }
  out_ci
}

.mfrm_resolve_facets_compat <- function(method, facets_compat = FALSE, xtreme = 0.0,
                                        whexact = FALSE, xtreme_supplied = FALSE,
                                        whexact_supplied = FALSE, jml_penalty = "none") {
  if (!is.logical(facets_compat) || length(facets_compat) != 1L || is.na(facets_compat)) {
    stop("`facets_compat` must be a single logical value (TRUE or FALSE).", call. = FALSE)
  }
  if (isTRUE(facets_compat)) {
    if (!identical(method, "JML") || identical(jml_penalty, "jeffreys")) {
      stop("`facets_compat = TRUE` is only supported with `method = 'JML'` (unpenalized). ",
           "For MML individual decisions, use `person_score = 'WLE'` or default `EAP`.",
           call. = FALSE)
    }
    if (!isTRUE(xtreme_supplied)) xtreme <- 0.3
    if (!isTRUE(whexact_supplied)) whexact <- FALSE
  }
  list(facets_compat = isTRUE(facets_compat), xtreme = xtreme, whexact = whexact)
}

.mfrm_extreme_person <- function(fit) {
    fit$method == "JML" & !is.finite(fit$person$Estimate) & fit$person$ExtremeFlag %in% c(-1L, 1L)
}

.mfrm_interval_rows <- function(parm, labels) {
    if (is.null(parm)) return(seq_along(labels))
    if (is.character(parm) && is.null(dim(parm))) {
        if (any(parm %in% labels[duplicated(labels)]))
            stop("Ambiguous parameter name(s) in `parm`. Select rows by positive integer index.", call. = FALSE)
        i <- match(parm, labels)
        if (anyNA(i)) stop("Unknown parameter(s) in `parm`: ", paste(parm[is.na(i)], collapse = ", "), ".", call. = FALSE)
        return(i)
    }
    if (!is.numeric(parm) || is.object(parm) || !is.null(dim(parm)) ||
        any(!is.finite(parm) | parm < 1 | parm > length(labels) | parm != floor(parm)))
        stop("Use parameter names or positive integer row numbers within the selected component in `parm`.", call. = FALSE)
    as.integer(parm)
}

#' @export
confint.mfrm_fit <- function(object, parm = NULL, level = 0.95, component = c("facets", "steps", "slopes",
    "person", "explanatory", "interactions", "population", "free"), se_type = c("model", "real", "sandwich",
    "profile"), ...) {
    .mfrm_validate_interval_level(level)
    if (...length()) stop("Unused arguments in confint.mfrm_fit().", call. = FALSE)
    .mfrm_validate_fit(object)
    readiness <- .mfrm_readiness(object)
    if (!is.null(parm) && is.character(parm) && length(parm) == 1L && parm %in% c("facets", "locations", "steps",
        "slopes", "person", "persons", "explanatory", "interactions", "population", "free")) {
        selected <- switch(parm, locations = "facets", persons = "person", parm)
        if (!missing(component) && !identical(component, selected))
            stop("`parm` and `component` specify different components.", call. = FALSE)
        component <- selected
        parm <- NULL
    }
    component <- match.arg(component)
    if (component == "population") .mfrm_require_population(object)
    if (component %in% c("slopes","explanatory","interactions") && !NROW(object[[component]]))
        .mfrm_interval_rows(parm, character())
    se_type <- match.arg(se_type)
    state <- if (se_type != "profile" && !component %in% c("person", "population"))
        .mfrm_joint_wald(object, readiness)
    if (!readiness$ready && is.null(state))
        stop("Calibration is not ready for intervals: ", paste(readiness$reason_codes, collapse = ", "), ". ",
            .mfrm_review_action(readiness$reason_codes, object$interactions), " See ?mfrmr_messages.",
            call. = FALSE)
    z <- stats::qnorm(0.5 + 0.5 * level)
    pct_lbls <- paste0(format(100 * c((1 - level)/2, (1 + level)/2), trim = TRUE), "%")
    if (identical(se_type, "profile")) {
        if (component %in% c("person", "population")) {
            stop(
              "Profile likelihood intervals (`se_type = 'profile'`) are supported for structural components (`'facets'`, `'steps'`, `'slopes'`, `'explanatory'`, `'interactions'`, `'free'`), not `'",
              component, "'`.",
              call. = FALSE
            )
        }
        enc <- object$encoding
        lay <- object$xi_layout
        exp_transform <- FALSE
        if (identical(component, "facets")) {
            tb <- object$facets
            nms <- paste0(tb$Facet, ":", tb$Level)
            if ("MLEEstimate" %in% names(tb)) {
                nms <- nms[.mfrm_interval_rows(parm, nms)]
                return(matrix(NA_real_, length(nms), 2L, dimnames = list(nms, pct_lbls)))
            }
            targets <- lapply(seq_len(nrow(tb)), function(i) {
                f_idx <- match(tb$Facet[i], enc$base_facets)
                r_idx <- match(tb$Level[i], enc$facet_levels[[f_idx]])
                list(kind = "facet_row", block = f_idx, row = r_idx, est = tb$Estimate[i], se = tb$ModelSE[i])
            })
        } else if (identical(component, "steps")) {
            tb <- .mfrm_refresh_steps(object)$steps
            nms <- paste0(tb$ScaleLevel, ":", tb$Step)
            targets <- lapply(seq_len(nrow(tb)), function(i) {
                list(kind = "step_row", row = i, est = tb$Estimate[i], se = tb$ModelSE[i])
            })
        } else if (identical(component, "slopes")) {
            tb <- object$slopes
            if (is.null(tb) || nrow(tb) == 0L)
                return(matrix(NA_real_, 0L, 2L, dimnames = list(character(0), pct_lbls)))
            nms <- paste0(tb$Facet, ":", tb$Level)
            exp_transform <- TRUE
            targets <- lapply(seq_len(nrow(tb)), function(i) {
                s_idx <- match(tb$Facet[i], enc$slope_facets)
                f_idx <- enc$slope_facets0[s_idx] + 1L
                r_idx <- match(tb$Level[i], enc$facet_levels[[f_idx]])
                se_log <- if (is.finite(tb$ModelSE[i]) && is.finite(tb$Estimate[i]) && tb$Estimate[i] > 0) tb$ModelSE[i] / tb$Estimate[i] else NA_real_
                list(kind = "slope_row", block = s_idx, row = r_idx, est = tb$LogEstimate[i], se = se_log)
            })
        } else if (identical(component, "explanatory")) {
            tb <- object$explanatory
            if (is.null(tb) || nrow(tb) == 0L)
                return(matrix(NA_real_, 0L, 2L, dimnames = list(character(0), pct_lbls)))
            nms <- paste0(tb$Facet, ":", tb$Term)
            idx_vec <- unlist(lapply(enc$explanatory_meta, function(em) {
                f <- em$facet_idx
                lay$facet_start[f] + seq_len(lay$facet_len[f])
            }))
            targets <- lapply(seq_len(nrow(tb)), function(i) {
                list(kind = "xi", index = idx_vec[i], est = tb$Estimate[i], se = tb$ModelSE[i])
            })
        } else if (identical(component, "interactions")) {
            tb <- object$interactions
            if (is.null(tb) || nrow(tb) == 0L)
                return(matrix(NA_real_, 0L, 2L, dimnames = list(character(0), pct_lbls)))
            nms <- paste0(tb$Interaction, ":", tb$LevelA, ":", tb$LevelB)
            targets <- lapply(seq_len(nrow(tb)), function(i) {
                im <- enc$interaction_meta[[tb$Interaction[i]]]
                ia <- match(im$facet_a, enc$base_facets)
                ib <- match(im$facet_b, enc$base_facets)
                a_idx <- match(tb$LevelA[i], enc$facet_levels[[ia]])
                b_idx <- match(tb$LevelB[i], enc$facet_levels[[ib]])
                r_idx <- (a_idx - 1L) * enc$facet_n_levels[ib] + b_idx
                list(kind = "facet_row", block = im$facet_idx, row = r_idx, est = tb$Estimate[i], se = tb$ModelSE[i])
            })
        } else {
            n_xi <- lay$n_xi
            nms <- names(object$xi)
            V_m <- object$xi_covariance_model
            se_xi <- if (nrow(V_m) >= n_xi) sqrt(pmax(0, diag(V_m)[seq_len(n_xi)])) else rep(NA_real_, n_xi)
            targets <- lapply(seq_len(n_xi), function(j) {
                list(kind = "xi", index = j, est = unname(object$xi[j]), se = se_xi[j])
            })
        }
        sel <- .mfrm_interval_rows(parm, nms)
        nms <- nms[sel]
        supported <- sel <= length(targets)
        targets <- targets[sel[supported]]
        ci_mat <- matrix(NA_real_, length(sel), 2L, dimnames = list(nms, pct_lbls))
        if (length(targets)) ci_mat[supported, ] <- .mfrm_profile_targets_ci(object, targets, level = level)
        if (exp_transform) ci_mat <- exp(ci_mat)
        if (any(!supported))
            attr(ci_mat, "reason_code") <- stats::setNames(rep("population_profile_unavailable", sum(!supported)),
                                                            nms[!supported])
        attempted <- vapply(targets, function(tg) is.finite(tg$se) && tg$se > 0, logical(1))
        incomplete <- attempted & rowSums(is.finite(ci_mat[supported, , drop = FALSE])) < 2L
        if (any(incomplete))
            warning("Could not establish both profile limits for ",
                    paste(nms[supported][incomplete], collapse = ", "),
                    ". Inspect the fitted estimates and uncertainty before interpreting the available limits.",
                    call. = FALSE)
        dimnames(ci_mat) <- list(nms, pct_lbls)
        return(ci_mat)
    }
    .mfrm_check_interval_basis(object, component, se_type)
    pick_se <- function(mod_se, real_se = NULL, sw_se = NULL) {
        chosen <- switch(se_type, model = mod_se, real = real_se, sandwich = sw_se)
        if (is.null(chosen)) rep(NA_real_, length(mod_se)) else chosen
    }
    if (identical(component, "facets")) {
        tb <- object$facets
        est <- tb$Estimate
        se <- pick_se(tb$ModelSE, tb$RealSE, tb$SandwichSE)
        if ("MLEEstimate" %in% names(tb)) se[] <- NA_real_
        nms <- paste0(tb$Facet, ":", tb$Level)
    }
    else if (identical(component, "steps")) {
        tb <- .mfrm_refresh_steps(object)$steps
        est <- tb$Estimate
        se <- pick_se(tb$ModelSE, NULL, tb$SandwichSE)
        nms <- paste0(tb$ScaleLevel, ":", tb$Step)
    }
    else if (identical(component, "slopes")) {
        tb <- object$slopes
        if (is.null(tb) || nrow(tb) == 0L)
            return(matrix(NA_real_, 0L, 2L, dimnames = list(character(0), pct_lbls)))
        est <- log(tb$Estimate)
        se <- pick_se(tb$ModelSE, NULL, tb$SandwichSE)/tb$Estimate
        nms <- paste0(tb$Facet, ":", tb$Level)
    }
    else if (identical(component, "person")) {
        tb <- object$person
        est <- tb$Estimate
        se <- pick_se(tb$ModelSE, tb$RealSE, NULL)
        nms <- paste0("Person:", tb$Person)
    }
    else if (identical(component, "explanatory")) {
        tb <- object$explanatory
        if (is.null(tb))
            return(matrix(NA_real_, 0L, 2L, dimnames = list(character(0), pct_lbls)))
        est <- tb$Estimate
        se <- pick_se(tb$ModelSE, NULL, tb$SandwichSE)
        nms <- paste0(tb$Facet, ":", tb$Term)
    }
    else if (identical(component, "interactions")) {
        tb <- object$interactions
        if (is.null(tb))
            return(matrix(NA_real_, 0L, 2L, dimnames = list(character(0), pct_lbls)))
        est <- tb$Estimate
        se <- pick_se(tb$ModelSE, NULL, tb$SandwichSE)
        nms <- paste0(tb$Interaction, ":", tb$LevelA, ":", tb$LevelB)
    }
    else if (identical(component, "population")) {
        tb <- object$population$table
        if (is.null(tb)) {
            .mfrm_interval_rows(parm, character())
            out <- matrix(NA_real_, 0L, 2L, dimnames = list(character(0), pct_lbls))
            attr(out, "reason_code") <- .mfrm_fixed_population(object)$reason_code
            return(out)
        }
        est <- tb$Estimate
        se <- pick_se(tb$ModelSE, NULL, tb$SandwichSE)
        nms <- paste0("Pop:", tb$Term)
    }
    else {
        est <- unname(object$xi)
        V <- if (identical(se_type, "sandwich") && identical(object$method, "MML"))
            object$xi_covariance_sandwich
        else object$xi_covariance_model
        se <- if (nrow(V) == length(est))
            sqrt(pmax(0, diag(V)))
        else rep(NA_real_, length(est))
        nms <- names(object$xi)
    }
    ok <- is.finite(est) & is.finite(se) & (se > 0)
    lo <- ifelse(ok, est - z * se, NA_real_)
    hi <- ifelse(ok, est + z * se, NA_real_)
    out <- cbind(lo, hi)
    if (identical(component, "slopes"))
        out <- exp(out)
    dimnames(out) <- list(nms, pct_lbls)
    if (!is.null(parm)) out <- out[.mfrm_interval_rows(parm, nms), , drop = FALSE]
    if (!is.null(state) && (state != "regular" || component == "slopes")) {
        if (state %in% c("no_information", "nonconverged")) out[] <- NA_real_
        if (state != "regular") attr(out, "reason_code") <- readiness$reason_codes
        .mfrm_warn_joint(state)
    }
    if (component == "person") {
        extreme <- nms[.mfrm_extreme_person(object)]
        withheld <- intersect(rownames(out), extreme)
        fixed <- intersect(rownames(out), nms[which(is.finite(object$encoding$person_anchor))])
        reasons <- c(stats::setNames(rep("extreme_person_score", length(withheld)), withheld),
                     stats::setNames(rep("fixed_by_design", length(fixed)), fixed))
        if (length(reasons)) attr(out, "reason_code") <- reasons
    }
    if (component == "population" && isTRUE(object$encoding$fix_pop_sd) && "Pop:SD" %in% rownames(out))
        attr(out, "reason_code") <- c("Pop:SD" = "population_variance_fixed")
    out
}

#' @export
as.data.frame.mfrm_fit <- function(x, row.names = NULL, optional = FALSE, component = c("facets", "person",
    "steps", "slopes"), ...) {
    if (...length()) .mfrm_unused_arguments("as.data.frame()", ...names(),
        "Select the table with `component`, for example `component = 'person'`.")
    .mfrm_validate_fit(x)
    component <- match.arg(component)
    if (component == "steps") x <- .mfrm_refresh_steps(x)
    # Older saved two-facet fits stored this status only with the calibration.
    if (component == "person" && !is.null(x$encoding$step_design) && is.null(x$person$StepCalibrationStatus))
        x$person$StepCalibrationStatus <- x$step_calibration$status
    out <- switch(component, person = .mfrm_checked_persons(x),
                  facets = .mfrm_report_facet_locations(x, show_fixed = FALSE), x[[component]])
    if (component == "slopes" && is.null(out)) {
        out <- data.frame(Facet = character(), SlopeFacet = character(), Level = character(),
                          LogEstimate = numeric(), Estimate = numeric(), ModelSE = numeric(),
                          SandwichSE = numeric(), ObsCount = numeric(), Formula = character())
    }
    if (!is.null(row.names)) {
        if (length(row.names) != NROW(out))
            stop("`row.names` needs one name per row. Select a table by name, e.g. `component = 'person'`.", call. = FALSE)
        row.names(out) <- row.names
    }
    out
}

.mfrm_model_label <- function(model, slope_facets = character()) {
  if (!identical(model, "GPCM")) return(model)
  label <- "Generalized Many-Facet Rasch Model (GMFRM)"
  if (!length(slope_facets)) return(label)
  paste0(label, ", discrimination by ", paste(slope_facets, collapse = ", "))
}

.mfrm_quadrature_label <- function(fit) {
    if (!identical(fit$method, "MML")) return(NULL)
    qc <- fit$quadrature_check
    q_final <- as.integer(fit$control$quad_points %||% NA_integer_)
    mode <- if (isTRUE(fit$control$adaptive_quad)) "adaptive" else "fixed"
    note <- .mfrm_quadrature_note(fit)
    if (!is.null(note)) {
        if (is.na(q_final)) return(note)
        orders <- unique(c(qc$initial_order, q_final))
        return(sprintf("%s nodes (%s). %s", paste(orders, collapse = " -> "), mode, note))
    }
    if (is.list(qc) && !is.null(qc$initial_order) && is.finite(qc$initial_order)) {
        q_init <- as.integer(qc$initial_order)
        if (!is.na(q_final) && q_init != q_final) {
            return(sprintf("%d -> %d nodes (auto stability check; use control = list(mml_integration = 'fixed') to hold %d)",
                           q_init, q_final, q_init))
        }
        return(sprintf("%d nodes (auto/%s)", q_final, qc$quadrature_mode %||% mode))
    }
    if (!is.na(q_final)) return(sprintf("%d nodes (%s)", q_final, mode))
    NULL
}

.mfrm_rating_range_source <- function(fit) {
  if (is.null(fit)) return(NA_character_)
  src <- fit$encoding$rating_range_source
  if (is.character(src) && length(src) == 1L && nzchar(src)) return(src)
  NA_character_
}

print.mfrm_fit <- function(x, ...) {
    .mfrm_validate_fit(x)
    cat(sprintf("Many-Facet Measurement Fit [%s / %s | Score: %s]\n", x$method, .mfrm_model_label(x$model,
        unique(x$slopes$Facet)), x$score_method))
    cat(sprintf("  Ratings: %d | Persons: %d | Free par: %d | Connected: %s (%d subset%s)\n", x$n_obs, x$n_person,
        x$n_free_par, if (x$connectivity$connected)
            "YES"
        else "NO", x$connectivity$n_subsets, if (x$connectivity$n_subsets == 1L)
            ""
        else "s"))
    rsrc <- .mfrm_rating_range_source(x)
    if (!is.na(rsrc) && !is.null(x$encoding$rating_min) && !is.null(x$encoding$rating_max)) {
        cat(sprintf("  Scale: [%g, %g] (%s)\n", x$encoding$rating_min, x$encoding$rating_max, rsrc))
    }
    cat(sprintf("  Converged: %s (%d iter, max|grad| = %.2e, %.4f s) | LogLik = %.4f | AIC = %.2f\n", if (x$converged)
        "TRUE"
    else "FALSE", x$iterations, x$max_abs_grad, x$elapsed_sec, x$loglik, x$aic))
    readiness <- .mfrm_readiness(x)
    .mfrm_print_fit_linkage(x$connectivity, readiness, .mfrm_fit_links(x, readiness))
    cat("  Inference:", readiness$status, if (length(readiness$reason_codes))
        paste0(" (", paste(readiness$reason_codes, collapse = ", "), ")")
    else "", "\n")
    .mfrm_print_review(readiness, x$interactions)
    if (!isTRUE(readiness$ready)) {
        next_cmd <- .mfrm_next_command(readiness$reason_codes, is_workflow = FALSE)
        if (!is.null(next_cmd)) cat("  Next check:", next_cmd, "\n")
    }
    if (!is.null(x$error)) cat("  Error:", x$error, "\n")
    assumption <- NULL
    if (identical(x$method, "MML")) {
        if (isTRUE(x$encoding$all_persons_anchored)) {
            cat(sprintf("  Population: all %d person abilities fixed by anchor\n", x$n_person))
        } else {
            cat(sprintf("  Population SD = %.4f | EAP Reliability = %.4f\n", x$population$sigma, x$population$eap_reliability))
        }
        qlbl <- .mfrm_quadrature_label(x)
        if (!is.null(qlbl)) cat("  Quadrature:", qlbl, "\n")
        assumption <- .mfrm_fixed_population(x)
    }
    if (!is.null(x$slopes) && nrow(x$slopes) > 0L) {
        cat(sprintf("  GMFRM discrimination (%s): %d element(s), range [%.3f, %.3f]\n", paste(unique(x$slopes$Facet),
            collapse = ", "), nrow(x$slopes), min(x$slopes$Estimate, na.rm = TRUE), max(x$slopes$Estimate,
            na.rm = TRUE)))
    }
    if (!is.null(x$explanatory)) {
        cat("  Explanatory Covariate Terms:", nrow(x$explanatory), "\n")
    }
    scope <- .mfrm_calibration_scope(x, readiness)
    notes <- c(if (!is.null(assumption)) assumption$note, scope)
    if (length(notes)) {
        cat("  Notes:\n")
        for (nt in notes) cat("    - ", nt, "\n", sep = "")
    }
    invisible(x)
}

.mfrm_fit_overview <- function(object) {
    overview <- object$summary
    if (.mfrm_ordinary_jml(object) && is.null(overview$CalibrationRows)) {
        # Older fits stored diagnostic weight totals rather than row counts.
        enc <- object$encoding
        overview$CalibrationRows <- overview$FitDiagnosticRows <- NA_integer_
        if (is.null(object$error) && length(enc$weight) == object$n_obs &&
            length(enc$person0) == object$n_obs && length(object$person$ExtremeFlag) == enc$n_person) {
            overview$CalibrationRows <- sum(.mfrm_jml_calibration_rows(object))
            if (all(enc$weight == 1) && length(object$person$ObsCount) == enc$n_person)
                overview$FitDiagnosticRows <- as.integer(sum(object$person$ObsCount))
        }
    }
    overview
}

#' @export
summary.mfrm_fit <- function(object, ..., facet_contrasts = NULL, contrast_facet = "Rater",
                             response_id = NULL, level = 0.95, se_type = "model", tolerance = NULL,
                             population_alternative = NULL, conf.level = NULL) {
    rlang::check_dots_empty()
    level <- .mfrm_resolve_level(level, conf.level, "conf.level",
        level_supplied = !missing(level), alias_supplied = !missing(conf.level) && !is.null(conf.level))
    .mfrm_validate_fit(object)
    object <- .mfrm_refresh_steps(object)
    if (identical(object$method, "JML")) object$boundary_audit <- .mfrm_current_boundary(object)
    readiness <- .mfrm_readiness(object)
    overview <- .mfrm_fit_overview(object)
    overview$BIC_N <- if (identical(object$method, "MML")) object$n_person else object$n_obs
    overview$BICUnit <- if (identical(object$method, "MML")) "persons" else "ratings"
    overview$RatingRangeSource <- .mfrm_rating_range_source(object)
    overview$InferenceReady <- readiness$ready
    overview$InferenceStatus <- readiness$status
    object$population$fixed_assumption <- .mfrm_fixed_population(object)
    pt <- .mfrm_checked_persons(object)
    finite_mean <- function(x) if (any(is.finite(x))) mean(x[is.finite(x)]) else NA_real_
    out <- list(overview = overview, model_label = .mfrm_model_label(object$model, unique(object$slopes$Facet)),
        rating_min = object$encoding$rating_min, rating_max = object$encoding$rating_max,
        readiness = readiness, local_readiness = readiness$local,
        inference_scope = .mfrm_calibration_scope(object, readiness), quadrature = .mfrm_quadrature_label(object),
        connectivity = object$connectivity, population = object$population,
        facets = .mfrm_report_facet_locations(object, show_fixed = FALSE),
        anchor_application = object$encoding$anchor_application,
        steps = object$steps,
        slopes = object$slopes, explanatory = object$explanatory, interactions = .mfrm_checked_interactions(object, readiness),
        person_summary = data.frame(MeanAbility = finite_mean(pt$Estimate),
            SDAbility = stats::sd(pt$Estimate[is.finite(pt$Estimate)]), MeanModelSE = finite_mean(pt$ModelSE),
            MeanRealSE = finite_mean(pt$RealSE), MeanInfit = mean(object$person$InfitMnSq,
                na.rm = TRUE), MeanOutfit = mean(object$person$OutfitMnSq, na.rm = TRUE), MeanPostInfit = if ("PostInfitMnSq" %in%
                names(object$person) && any(is.finite(object$person$PostInfitMnSq))) mean(object$person$PostInfitMnSq,
                na.rm = TRUE) else NA_real_, MeanPostOutfit = if ("PostOutfitMnSq" %in%
                names(object$person) && any(is.finite(object$person$PostOutfitMnSq))) mean(object$person$PostOutfitMnSq,
                na.rm = TRUE) else NA_real_, ExtremeMin = sum(object$person$ExtremeFlag ==
                -1L), ExtremeMax = sum(object$person$ExtremeFlag == 1L)))
    out$rater_links <- .mfrm_fit_links(object, readiness)
    if (!is.null(object[["formula"]])) {
        out$formula <- object$formula
        facets <- object$encoding$base_facets
        out$zero_main_effects <- facets[object$encoding$facet_dummy[seq_along(facets)] == 1L]
    }
    if (!is.null(object$error)) out$error <- object$error
    if (!is.null(tolerance) && is.null(facet_contrasts)) stop("Supply facet_contrasts with tolerance.", call. = FALSE)
    if (!is.null(population_alternative) && is.null(facet_contrasts))
        stop("Supply facet_contrasts with population_alternative.", call. = FALSE)
    if (missing(contrast_facet)) .mfrm_contrast_target(object, facet_contrasts, "contrast_facet")
    if (!is.null(facet_contrasts))
        out$contrasts <- mfrm_contrasts(object, facet_contrasts, contrast_facet, level = level,
                                        se_type = se_type, response_id = response_id, tolerance = tolerance,
                                        population_alternative = population_alternative)
    class(out) <- c("summary.mfrm_fit", "list")
    out
}

#' @export
print.summary.mfrm_fit <- function(x, ...) {
    o <- x$overview
    cat(sprintf("%s (%s) | %d persons, %d ratings\n", x$model_label, o$Method, o$Persons, o$N))
    if (!is.null(x$contrasts)) {
        print(x$contrasts)
        cat("\nModel diagnostics\n")
    }
    if (!is.null(o$CalibrationRows))
        cat(sprintf("Rating rows: %d retained, %d in calibration, %d in fit diagnostics\n",
                    o$N, o$CalibrationRows, o$FitDiagnosticRows))
    if (!is.null(o$RatingRangeSource) && !is.na(o$RatingRangeSource) &&
        !is.null(x$rating_min) && !is.null(x$rating_max))
        cat(sprintf("Scale: [%g, %g] (%s)\n", x$rating_min, x$rating_max, o$RatingRangeSource))
    if (!is.null(x[["formula"]])) cat("Facet formula:", deparse1(x$formula), "\n")
    if (length(x$zero_main_effects))
        cat("Main effects fixed at zero:", paste(x$zero_main_effects, collapse = ", "), "\n")
    cat("Converged:", o$Converged, "| Inference:", x$readiness$status,
        paste(x$readiness$reason_codes, collapse = ", "), "\n")
    if (identical(x$readiness$overall_status, "partial") && !is.null(x$local_readiness$summary)) {
        ls <- x$local_readiness$summary
        iso_txt <- if (length(ls$isolated_elements)) {
            paste0("; isolated: ", paste(utils::head(ls$isolated_elements, 5L), collapse = ", "),
                   if (length(ls$isolated_elements) > 5L) " ..." else "")
        } else ""
        cat(sprintf("Localized readiness: partial (%d/%d facet levels locally ready%s)\n",
                    ls$n_ready_facets, ls$n_total_facets, iso_txt))
    }
    .mfrm_print_fit_linkage(x$connectivity, x$readiness, x$rater_links)
    .mfrm_print_review(x$readiness, x$interactions)
    if (!isTRUE(x$readiness$ready)) {
        next_cmd <- .mfrm_next_command(x$readiness$reason_codes, is_workflow = FALSE)
        if (!is.null(next_cmd)) cat("  Next check:", next_cmd, "\n")
    }
    if (!is.null(x$error)) cat("Error:", x$error, "\n")
    if (!is.null(x$quadrature)) cat("Quadrature:", x$quadrature, "\n")
    if (length(x$inference_scope)) cat("Note:", x$inference_scope, "\n")
    if (!is.null(x$population$fixed_assumption)) cat("Note:", x$population$fixed_assumption$note, "\n")
    print(x$person_summary[c("MeanAbility", "SDAbility", "ExtremeMin", "ExtremeMax")], row.names = FALSE)
    invisible(x)
}
