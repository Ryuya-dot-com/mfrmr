# ==============================================================================
# Fit engine: dataset encoding, anchor compilation, step maps, and category support
# ==============================================================================

.mfrm_sort_levels <- function(v) {
  if (is.factor(v)) return(levels(droplevels(v)))
  u <- unique(as.character(v))
  u <- u[!is.na(u) & nzchar(u)]
  num <- suppressWarnings(as.numeric(u))
  if (length(u) > 0L && !anyNA(num) && !anyDuplicated(num)) {
    u[order(num)]
  } else {
    .mfrm_sort_radix(u)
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

# Fixing the mean of a subset changes the constraint even if the target
# value is unchanged. Check the full group before any unmatched-level policy.
.mfrm_check_anchor_groups <- function(facet, group, value, present) {
  for (i in split(seq_along(group), .mfrm_mvgt_group(list(factor(facet), factor(group))))) {
    if (length(unique(value[i])) != 1L)
      stop("Each `group_anchors` group must declare a single finite `GroupValue`.", call. = FALSE)
    if (any(present[i]) && !all(present[i]))
      stop("Partially observed `group_anchors` group '", group[i[1L]],
           "' on facet '", facet[i[1L]], "'. Its declared mean needs all member levels.", call. = FALSE)
  }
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
  .mfrm_check_anchor_groups(facet, group, value, present)
  unique(data.frame(Facet = facet, Level = level, Group = group, GroupValue = value,
                    Status = ifelse(present, "applied", "not_observed")))
}

# NULL denotes one shared ladder. Score bounds never select a model.
.mfrm_step_owner <- function(model, step_facet, facets, slope_facet, step_formula = NULL, caller = "") {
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
  if (model == "GPCM") {
    if (length(slope_facet)) {
      slopes <- unique(as.character(slope_facet))
      if (any(!slopes %in% facets))
        stop("`slope_facet` must name one or more facets declared in `facets`.", call. = FALSE)
      if (length(slopes) > 1L && is.null(step_formula)) {
        stop("Specify `step_facet` (or `step_facet = \"Common\"` / `step_formula`) when `model = 'GPCM'` has multiple `slope_facet` families.",
             call. = FALSE)
      }
      return(slopes[1L])
    }
    if (identical(caller, "check_mfrm_connectivity()")) {
      return(facets[length(facets)])
    }
    if (length(facets) > 1L) {
      stop("Specify `slope_facet` when `model = 'GPCM'` has multiple facets ",
           "(for example, `slope_facet = '", facets[length(facets)], "'`).", call. = FALSE)
    }
    return(facets[1L])
  }
  if (model == "PCM" && is.null(step_formula) && length(facets) > 1L) {
    stop("Specify `step_facet` (or `step_formula`) when `model = 'PCM'` has multiple facets ",
         "(for example, `step_facet = '", facets[length(facets)], "'`).", call. = FALSE)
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
                                      rating_max_declared = !is.null(rating_max),
                                      max_categories = 50L,
                                      step_formula = NULL, rating_levels = NULL) {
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
  model_up <- toupper(model[1L])
  owner <- .mfrm_step_owner(model_up, step_facet, facets, slope_facet, step_formula = step_formula, caller = caller)
  if (!is.null(step_facet)) step_facet <- unname(step_facet)
  rating_levels <- .mfrm_rating_scale(rating_levels, rating_min, rating_max, missing_codes)
  category_support <- .mfrm_code_endpoints(category_support, c("Min", "Max"), rating_levels)
  step_constraints <- .mfrm_code_endpoints(step_constraints, c("From", "To"), rating_levels)
  .mfrm_validate_category_support_df(category_support)
  repeated_ratings <- match.arg(repeated_ratings, c("review", "independent"))
  core <- .mfrm_prepare_ratings_core(
    data = data, person = person, facets = facets, score = score, weight = weight,
    rating_min = rating_min, rating_max = rating_max,
    rating_min_declared = isTRUE(rating_min_declared),
    rating_max_declared = isTRUE(rating_max_declared),
    category_support = category_support, step_owner = owner,
    missing_codes = missing_codes, repeated_ratings = repeated_ratings,
    validate_reserved_facets = FALSE,
    allow_single_category = TRUE,
    span_mode = if (identical(caller, "check_mfrm_connectivity()")) "warn" else "error",
    check_span = TRUE,
    max_declared_sparse_cat = max_categories,
    caller = caller, rating_levels = rating_levels
  )
  input <- core$input
  row_events <- core$row_events
  keep <- core$keep
  data <- core$data
  raw_y <- core$raw_y
  w_vec <- core$w_vec
  rmin <- core$rating_min
  rmax <- core$rating_max
  rmin_source <- core$rating_min_source
  rmax_source <- core$rating_max_source
  rating_range_source <- core$rating_range_source
  if (any(!keep)) warning("Omitted ", sum(!keep), " rating row(s). First row: ", which(!keep)[1L],
    ". Missing IDs: ", sum(!stats::complete.cases(input$data[c(person, facets)])), ", missing scores: ", sum(is.na(input$score)),
    ", missing weights: ", sum(is.na(input$weights)), ", zero weights: ", sum(input$weights == 0, na.rm = TRUE), ".", call. = FALSE)
  if (any(input$trimmed)) warning("Trimmed whitespace in rating IDs: ", paste(names(input$trimmed)[input$trimmed > 0], collapse = ", "), ".", call. = FALSE)
  if (identical(method_in, "CML") && any(w_vec != 1)) {
    stop("CML requires unit observation weights for retained ratings.", call. = FALSE)
  }
  .mfrm_warn_score_gap(raw_y, core$retained_rows, rating_levels)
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
      if (!inherits(fml, "formula") || length(fml) != 2L) {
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
      .mfrm_reject_offset(fml, "`facet_formulas`")
      tt <- stats::delete.response(stats::terms(fml))
      .mfrm_require_covariates(tt, fdf_ord, "`facet_data`")
      mf_f <- stats::model.frame(tt, data = fdf_ord, na.action = stats::na.pass)
      tt <- attr(mf_f, "terms", exact = TRUE)
      .mfrm_check_covariate_terms(tt, "`facet_formulas`")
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
  if (is_gpcm && toupper(method_in[1L]) == "CML")
    stop("With varying discrimination, conditioning on the ordinary total does not generally eliminate person ability. Use MML or JML for GPCM.", call. = FALSE)
  if (is_gpcm && toupper(method_in[1L]) == "JML_JEFFREYS")
    stop("Jeffreys-penalized JML is implemented only for RSM and PCM. Use MML or ordinary JML for GPCM.", call. = FALSE)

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
      if (identical(caller, "check_mfrm_connectivity()")) {
        if (!is.null(step_facet) && step_facet %in% base_facets) step_facet else base_facets[length(base_facets)]
      } else if (length(base_facets) > 1L) {
        stop("Specify `slope_facet` when `model = 'GPCM'` has multiple facets ",
             "(for example, `slope_facet = '", base_facets[length(base_facets)], "'`).", call. = FALSE)
      } else {
        base_facets[1L]
      }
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
      values <- c(raw_y[i0], rmin + step_cat_min[g0], rmin + step_cat_max[g0])
      if (!is.null(rating_levels)) values <- rating_levels[values + 1L]
      stop(.mfrm_support_error(values[1L], which(keep)[i0], values[2L],
                               values[3L], step_owners[g0]), call. = FALSE)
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
    .mfrm_reject_offset(population_formula, "`population_formula`")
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
    .mfrm_check_covariate_terms(pop_terms, "`population_formula`")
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
  enc$rating_levels <- rating_levels
  if (identical(toupper(method_in[1L]), "MML")) {
    # Keep just the two fitted predictors, in person order. Contrast coding
    # alone need not identify the original group labels after serialization.
    if (!is.null(pop_terms) && length(pop_vars) == 2L &&
        identical(names(mf_pop), pop_vars) &&
        all(vapply(as.list(attr(pop_terms, "variables", exact = TRUE))[-1L], is.symbol, logical(1)))) {
      enc$pop_predictors <- mf_pop[pop_vars]
      attr(enc$pop_predictors, "terms") <- NULL
    }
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

