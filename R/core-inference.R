.mfrm_plan_comparison_note <- paste(
  "G omits rater and task shifts that can affect rankings when assignments differ.",
  "For raw score differences, check PairG using mfrm_d_study() with a plan."
)

.mfrm_design_grid <- function(grid, facets) {
  reserved <- c(.mfrm_target_fields, "TotalRatingsPerPerson", "UniverseVar", "RelErrorVar", "AbsErrorVar",
                "RelSEM", "AbsSEM", "G", "Phi", "GStatus", "PhiStatus")
  if (any(facets %in% reserved))
    stop("Rename the facet using a reserved D-study result column name.", call. = FALSE)
  grid <- mfrm_d_study_count_columns(grid, facets, facets)
  if (!is.data.frame(grid) || !nrow(grid) ||
      any(!vapply(grid, function(x) is.numeric(x) && !is.object(x) && is.null(dim(x)) &&
                  !is.complex(x) && all(is.finite(x) & x > 0 & x == floor(x)), logical(1)))) {
    stop("The D-Study grid must contain one positive integer count per facet and at least one row.", call. = FALSE)
  }
  grid[facets]
}

.mfrm_gstudy_metrics <- function(universe, relative, absolute) {
  status <- function(error) {
    # Later checks take precedence, including non-finite inputs in either column.
    result <- rep.int("Available", length(error))
    result[universe + error == 0] <- "Zero total variance"
    result[error < 0] <- "Negative projected error variance"
    result[universe < 0] <- "Negative universe variance"
    result[!is.finite(universe) | !is.finite(error)] <- "Nonfinite variance"
    result
  }
  sem <- function(error) {
    error[!is.finite(error) | error < 0] <- NA_real_
    sqrt(error)
  }
  coefficient <- function(error, state) {
    value <- rep.int(NA_real_, length(error))
    ok <- state == "Available"
    value[ok] <- universe[ok] / (universe[ok] + error[ok])
    value
  }
  gs <- status(relative)
  ps <- status(absolute)
  data.frame(UniverseVar = universe, RelErrorVar = relative, AbsErrorVar = absolute,
    RelSEM = sem(relative), AbsSEM = sem(absolute),
    G = coefficient(relative, gs), Phi = coefficient(absolute, ps),
    GStatus = gs, PhiStatus = ps)
}

# Project all plans together, retaining the original component summation order.
.mfrm_henderson_grid <- function(grid, estimates, subsets, contains_person) {
  counts <- as.matrix(grid)
  total <- apply(counts, 1L, prod)
  relative <- absolute <- numeric(nrow(grid))
  for (j in seq_along(estimates)[-1L]) {
    idx <- subsets[[j]]
    denominator <- if (!length(idx)) {
      1
    } else if (length(idx) == 1L) {
      counts[, idx]
    } else if (identical(idx, seq_len(ncol(counts)))) {
      total
    } else {
      apply(counts[, idx, drop = FALSE], 1L, prod)
    }
    contribution <- estimates[j] / denominator
    absolute <- absolute + contribution
    if (isTRUE(contains_person[j])) relative <- relative + contribution
  }
  metrics <- .mfrm_gstudy_metrics(rep.int(estimates[1L], nrow(grid)), unname(relative), unname(absolute))
  out <- cbind(grid, TotalRatingsPerPerson = total, metrics)
  rownames(out) <- NULL
  out
}

.mfrm_refresh_gstudy <- function(x) {
  if (.mfrm_reference_only(x)) x$reference_only <- TRUE
  # Recompute observed harmonic denominators and coefficients from saved variance components.
  refresh_rows <- function(d) {
    z <- .mfrm_gstudy_metrics(d$UniverseVar, d$RelErrorVar, d$AbsErrorVar)
    if (isTRUE(x$reml_design$missing_fixed > 0L))
      z$GStatus <- z$PhiStatus <- sprintf("Missing positive-weight fixed cells for %d person(s)",
                                          x$reml_design$missing_fixed)
    d[names(z)] <- z
    d
  }
  if (identical(x$method_code, "reml")) {
    x$g_study_summary <- refresh_rows(x$g_study_summary)
    if (!is.null(x$univariate)) x$univariate <- refresh_rows(x$univariate)
    if (is.data.frame(x$d_study) && nrow(x$d_study) > 0L) {
      x$d_study <- mfrm_d_study(x, x$d_study[x$facets])
    }
    return(.mfrm_set_gstudy_targets(x))
  }
  if (identical(x$method_code, "urgenova")) {
    vc <- x$variance_components
    req_cols <- unique(c(x$person, x$facets, x$scores))
    obs_des <- NULL
    if (is.data.frame(x$data) && all(req_cols %in% names(x$data))) {
      obs_des <- tryCatch(
        .mfrm_henderson_obs_design(x$data, x$person, x$facets, x$scores, x$nesting),
        error = function(e) NULL
      )
      if (!is.null(obs_des) && (!identical(as.integer(obs_des$n_obs), as.integer(x$n_obs)) ||
          !identical(as.integer(obs_des$n_components), nrow(vc)))) {
        obs_des <- NULL
      }
    }
    if (!is.null(obs_des)) {
      x$has_replicates <- obs_des$has_replicates
      x$obs_n_per_facet <- obs_des$obs_n_per_facet
      x$obs_n_total_per_person <- obs_des$obs_n_total_per_person
      x$obs_component_scales <- stats::setNames(obs_des$obs_component_scales, vc$Component)
      x$obs_component_denoms <- stats::setNames(obs_des$obs_component_denoms, vc$Component)
      x$obs_scale_version <- 2L
      x$obs_denominators_unavailable <- FALSE
    } else {
      has_rep <- .mfrm_henderson_has_replicates(x)
      x$has_replicates <- has_rep
      if (identical(x$obs_scale_version, 2L) && !is.null(x$obs_component_scales) &&
          !is.null(x$obs_component_denoms) && length(x$obs_component_scales) == nrow(vc)) {
        x$obs_denominators_unavailable <- FALSE
      } else if (length(x$nesting) > 0L || has_rep || is.null(x$obs_n_per_facet) || length(x$facets) > 1L) {
        x$obs_denominators_unavailable <- TRUE
      } else {
        x$obs_denominators_unavailable <- FALSE
      }
    }

    if (isTRUE(x$obs_denominators_unavailable)) {
      unavail_msg <- "Observed denominators unavailable; rerun mfrm_g_study()"
      for (fc in x$facets) {
        h_col <- paste0("Harmonic_", fc)
        if (h_col %in% names(x$g_study_summary)) x$g_study_summary[[h_col]] <- NA_real_
      }
      z_na <- .mfrm_gstudy_metrics(vc$Estimate[1L], NA_real_, NA_real_)
      z_na$GStatus <- unavail_msg
      z_na$PhiStatus <- unavail_msg
      x$g_study_summary[names(z_na)] <- z_na
      if (!is.null(x$univariate) && nrow(x$univariate) > 0L) {
        for (i in seq_len(nrow(x$univariate))) {
          zi <- .mfrm_gstudy_metrics(x$univariate$UniverseVar[i], NA_real_, NA_real_)
          zi$GStatus <- unavail_msg
          zi$PhiStatus <- unavail_msg
          x$univariate[i, names(zi)] <- zi
        }
      }
    } else {
      scales <- .mfrm_henderson_obs_scales(x)
      eval_v <- function(v_vec) {
        sp <- v_vec[1L]
        s_rel <- sum(v_vec[-1L][vc$ContainsPerson[-1L]] * scales[-1L][vc$ContainsPerson[-1L]])
        s_abs <- sum(v_vec[-1L] * scales[-1L])
        .mfrm_gstudy_metrics(sp, s_rel, s_abs)
      }
      for (fc in x$facets) {
        h_col <- paste0("Harmonic_", fc)
        x$g_study_summary[[h_col]] <- unname(x$obs_n_per_facet[[fc]])
      }
      z_obs <- eval_v(vc$Estimate)
      x$g_study_summary[names(z_obs)] <- z_obs
      if (!is.null(x$vcov_components) && length(x$scores) > 1L) {
        u_rows <- lapply(seq_along(x$scores), function(p_i) {
          sc_nm <- x$scores[p_i]
          v_p <- vapply(x$vcov_components, function(S) S[p_i, p_i], numeric(1))
          if (isTRUE(x$truncate_negative)) v_p <- pmax(0, v_p)
          cbind(data.frame(Score = sc_nm, Weight = unname(x$weights[p_i]), stringsAsFactors = FALSE), eval_v(v_p))
        })
        x$univariate <- do.call(rbind, u_rows)
        rownames(x$univariate) <- NULL
      } else if (!is.null(x$univariate)) {
        x$univariate <- refresh_rows(x$univariate)
      }
    }
    if (is.data.frame(x$d_study) && nrow(x$d_study) > 0L) {
      x$d_study <- mfrm_d_study(x, x$d_study[x$facets])
    }
    return(.mfrm_set_gstudy_targets(x))
  }
  # ANOVA/MINQUE tables already have one row per score or composite per
  # scenario. Sending those rows back as a count grid multiplies scenarios.
  .mfrm_set_gstudy_targets(x)
}

.mfrm_screen_table <- function(table, readiness, columns) {
  table$InferenceStatus <- rep(readiness$status, nrow(table))
  table$InferenceReason <- rep(paste(readiness$reason_codes, collapse = "; "), nrow(table))
  if (!isTRUE(readiness$ready)) for (nm in intersect(columns, names(table))) table[[nm]][] <- NA
  if (isTRUE(readiness$ready) && "pValue" %in% names(table)) {
    unavailable <- !is.finite(table$pValue)
    table$InferenceStatus[unavailable] <- "review_required"
    table$InferenceReason[unavailable] <- "test_statistic_unavailable"
  }
  table
}

.mfrm_checked_interactions <- function(fit, readiness) {
  .mfrm_checked_terms(fit$interactions, fit, readiness)
}

.mfrm_checked_explanatory <- function(fit, readiness) {
  if (!NROW(fit$explanatory)) return(fit$explanatory)
  .mfrm_checked_terms(fit$explanatory, fit, .mfrm_test_readiness(fit, readiness))
}

.mfrm_checked_terms <- function(x, fit, readiness) {
  if (NROW(x) && !isTRUE(readiness$ready)) {
    x[c("z", "pValue")] <- NA_real_
    if (!identical(.mfrm_joint_wald(fit, readiness), "review"))
      x[c("ModelSE", "SandwichSE")] <- NA_real_
  }
  x
}

.mfrm_group_labels <- function(x) {
  # Numeric NaN is missing, while a literal "NaN" is a valid label.
  missing <- is.na(x)
  labels <- trimws(.mfrm_id_labels(x, "group"))
  labels[missing] <- NA_character_
  labels
}

.mfrm_diagnostic_data <- function(enc, data, group = NULL) {
  ids <- c(enc$person_col, enc$base_facets)
  cols <- c(ids, enc$score_col, enc$weight_col)
  if (!is.data.frame(data) || !all(cols %in% names(data)))
    stop("Diagnostic `data` must contain the calibration rating and weight columns.", call. = FALSE)
  if (nrow(data) != enc$n_obs)
    data <- .mfrm_recode_fit_input(data, enc$person_col, enc$base_facets, enc$score_col, enc$missing_codes)
  input <- .mfrm_ingest_ratings(data, enc$person_col, enc$base_facets, enc$score_col, enc$weight_col, enc$rating_levels)
  data <- input$data[input$keep, , drop = FALSE]
  mismatch <- "Diagnostic `data` must match the retained calibration ratings and weights."
  if (nrow(data) != enc$n_obs) stop(mismatch, call. = FALSE)
  keys <- function(d) {
    d <- as.data.frame(d[cols])
    for (nm in ids) d[[nm]] <- as.character(d[[nm]])
    for (nm in c(enc$score_col, enc$weight_col)) d[[nm]] <- as.double(d[[nm]])
    rownames(d) <- NULL
    d
  }
  old <- keys(enc$retained_data)
  new <- keys(data)
  in_order <- identical(old, new)
  sorted <- function(x) do.call(order, unname(as.list(x)))
  pos <- seq_len(nrow(data))
  if (!in_order) {
    pos <- sorted(new)[order(sorted(old))]
    if (!identical(old, keys(data[pos, , drop = FALSE]))) stop(mismatch, call. = FALSE)
  }
  twins <- duplicated(old) | duplicated(old, fromLast = TRUE)
  if (any(twins) && length(group) == 1L && group %in% names(data)) {
    # Only distinct labels on otherwise identical observations make the join ambiguous.
    tied <- old[twins, , drop = FALSE]
    labels <- .mfrm_group_labels(data[[group]][pos[twins]])
    if (nrow(unique(cbind(tied, labels))) > nrow(unique(tied))) {
      ambiguous <- "Reordered identical ratings have different group labels. Supply these ratings in their original order."
      if (!group %in% names(enc$retained_data)) {
        if (in_order) return(data)
        stop(ambiguous, call. = FALSE)
      }
      original <- .mfrm_group_labels(enc$retained_data[[group]][twins])
      a <- sorted(c(unname(as.list(tied)), list(original)))
      b <- sorted(c(unname(as.list(tied)), list(labels)))
      if (!identical(original[a], labels[b])) {
        if (in_order) return(data)
        stop(ambiguous, call. = FALSE)
      }
      pos[twins] <- pos[twins][b[order(a)]]
    }
  }
  data[pos, , drop = FALSE]
}

# The residual subspace depends only on the support. The two engines
# retain their own weights and parameterizations for complete designs.
.mfrm_observed_interaction_basis <- function(La, Lb, obs_mask, int_name) {
  idx <- which(obs_mask)
  n <- length(idx)
  M <- matrix(0, n, La + Lb)
  M[cbind(seq_len(n), (idx - 1L) %/% Lb + 1L)] <- 1
  M[cbind(seq_len(n), La + (idx - 1L) %% Lb + 1L)] <- 1
  sv <- svd(M, nu = n, nv = 0L)
  rank <- sum(sv$d > 1e-10 * max(1, sv$d))
  B <- matrix(0, La * Lb, n - rank)
  if (n > rank) {
    B[idx, ] <- sv$u[, (rank + 1L):n, drop = FALSE]
  } else {
    warning(sprintf("No residual interaction degrees of freedom remain on observed cells of '%s' under interaction_policy = 'observed_cells'.", int_name),
            call. = FALSE)
  }
  B
}

.mfrm_interaction_name <- function(pair, levels, facets, interactions) {
  if (min(levels) < 2L) stop("Both interaction facets need at least two levels.", call. = FALSE)
  if (any(vapply(interactions, function(im) setequal(c(im$facet_a, im$facet_b), pair), logical(1))))
    stop("Duplicate interaction. This pair is already in the model.", call. = FALSE)
  nm <- paste(pair, collapse = ":")
  if (nm %in% facets) stop("The interaction name conflicts with an existing facet.", call. = FALSE)
  nm
}

.mfrm_add_interaction <- function(enc, pair) {
  # Keep the complete encoded likelihood; append only the zero-margin interaction.
  fa <- match(pair[1L], enc$base_facets); fb <- match(pair[2L], enc$base_facets)
  La <- enc$facet_n_levels[fa]; Lb <- enc$facet_n_levels[fb]
  nm <- .mfrm_interaction_name(pair, c(La, Lb), enc$facets, enc$interaction_meta)
  B <- kronecker(rbind(diag(La - 1L), -1), rbind(diag(Lb - 1L), -1))
  levels <- as.vector(t(outer(enc$facet_levels[[fa]], enc$facet_levels[[fb]], paste, sep = ":")))
  idx <- length(enc$facets) + 1L
  enc$facets <- c(enc$facets, nm)
  enc$facet_levels[[nm]] <- levels
  enc$facet_n_levels <- c(enc$facet_n_levels, as.integer(La * Lb))
  enc$facet_mat0 <- cbind(enc$facet_mat0, as.integer(enc$facet_mat0[, fa] * Lb + enc$facet_mat0[, fb]))
  enc$facet_signs <- c(enc$facet_signs, enc$facet_signs[fa])
  for (key in c("facet_dummy", "facet_noncenter")) enc[[key]] <- c(enc[[key]], 0L)
  enc$has_custom_facet_map <- c(enc$has_custom_facet_map, 1L)
  enc$custom_facet_q <- c(enc$custom_facet_q, ncol(B))
  for (key in c("anchor_fixed", "custom_facet_anchored")) enc[[key]][[idx]] <- integer(La * Lb)
  for (key in c("anchor_val", "custom_facet_d0")) enc[[key]][[idx]] <- numeric(La * Lb)
  enc$custom_facet_B[[idx]] <- B
  enc$interaction_meta[[nm]] <- list(name = nm, facet_a = pair[1L], facet_b = pair[2L],
    facet_idx = idx, levels_a = rep(enc$facet_levels[[fa]], each = Lb),
    levels_b = rep(enc$facet_levels[[fb]], times = La), cell_levels = levels, q = ncol(B), B = B)
  enc
}

.mfrm_gstudy_covariance <- function(groups, variance, inverse, block = 64L) {
  # A_s = Z_s diag(1/n_s) Z_s' - 11'/N; Cov(q_s,q_t) = 2 tr(A_s V A_t V).
  N <- length(groups[[1L]])
  sizes <- lapply(groups, tabulate)
  # At 800 ratings each dense double matrix uses at most 5.12 MB.
  # An explicit block size always requests the bounded-memory calculation.
  if (missing(block) && N <= 800L && length(groups) <= 10L &&
      all(unlist(sizes, use.names = FALSE) > 0L)) {
    covariance <- .mfrm_gstudy_centered(groups, variance)
    out <- inverse %*% covariance %*% t(inverse)
    # Recompute in the original order near cancellation, the variance floor,
    # or df = 1. Roundoff there can change which intervals are reported.
    d <- diag(out)
    tol <- sqrt(.Machine$double.eps) * max(abs(d))
    if (all(is.finite(d)) && all(d > tol) && all(abs(d - 1e-20) > tol) &&
        all(abs(d - 2 * variance^2) > tol)) {
      return((out + t(out)) / 2)
    }
  }
  covariance <- .mfrm_gstudy_blocked(groups, variance, sizes, block)
  out <- inverse %*% covariance %*% t(inverse)
  (out + t(out)) / 2
}

.mfrm_gstudy_centered <- function(groups, variance) {
  # H centers the ratings. With C = H V H, half the trace covariance
  # is the sum of squared entries of Z_s' C Z_t divided by group sizes.
  N <- length(groups[[1L]])
  V <- matrix(0, N, N)
  # Only rows in the same group share this variance. For the residual,
  # group IDs in row order also leave both rowsum operations unchanged.
  in_order <- vapply(groups, identical, logical(1), seq_len(N))
  for (u in which(variance > 0)) {
    if (in_order[u]) {
      diag(V) <- diag(V) + variance[u]
    } else {
      for (idx in split(seq_len(N), groups[[u]]))
        V[idx, idx] <- V[idx, idx] + variance[u]
    }
  }
  means <- rowMeans(V)
  mfrm_cpp_centered_trace(V, means, mean(means), lapply(groups, as.integer))
}

.mfrm_gstudy_blocked <- function(groups, variance, sizes, block) {
  # Sparse cross-tabulations and blocks avoid retaining an N by N dense matrix.
  N <- length(groups[[1L]])
  k <- length(groups)
  Z <- lapply(groups, function(g) Matrix::sparseMatrix(i = seq_len(N), j = g, x = 1))
  active <- which(variance > 0)
  # For each s, cache at most one block of centered group means in total.
  # Larger cross-tabs stay sparse and are centered after selecting a block.
  limit <- as.double(N) * min(block, N - 1L) / k
  # With one observation per level the cross-tabulation is an indicator.
  singleton <- vapply(sizes, function(x) all(x == 1L), logical(1))
  counts <- Map(function(n, g) n[g], sizes, groups)
  proportions <- lapply(counts, `/`, N)
  tables <- lapply(seq_len(k), function(s) lapply(active, function(u) {
    if (singleton[s] || singleton[u] || s == u) return(NULL)
    cu <- Matrix::crossprod(Z[[s]], Z[[u]])
    if (prod(dim(cu)) > limit) return(cu)
    sweep(as.matrix(cu) / sizes[[s]], 2L, sizes[[u]] / N, "-")
  }))
  # Every row in a level of s has the same centered group means. Form them
  # only for the distinct levels needed on each side of the trace product.
  means <- function(s, rows, cols) {
    id <- groups[[s]][rows]
    first <- !duplicated(id)
    rows <- rows[first]
    gs <- id[first]
    times <- rep.int(length(rows), length(cols))
    out <- matrix(0, length(rows), length(cols))
    for (j in seq_along(active)) {
      u <- active[j]
      gu <- groups[[u]][cols]
      cu <- tables[[s]][[j]]
      if (singleton[s] || s == u) {
        value <- groups[[u]][rows] == rep.int(gu, times)
        value <- value - rep.int(proportions[[u]][cols], times)
      } else if (singleton[u]) {
        value <- (gs == rep.int(groups[[s]][cols], times)) / counts[[s]][rows] - 1 / N
      } else if (is.matrix(cu)) {
        value <- cu[gs, gu, drop = FALSE]
      } else {
        value <- as.matrix(cu[gs, gu, drop = FALSE]) / counts[[s]][rows]
        value <- value - rep.int(proportions[[u]][cols], times)
      }
      out <- out + variance[u] * value
    }
    if (all(first)) out else out[match(id, gs), , drop = FALSE]
  }
  covariance <- matrix(0, k, k)
  for (start in seq.int(1L, N, by = block)) {
    idx <- seq.int(start, min(N, start + block - 1L))
    left <- right <- vector("list", k)
    for (s in seq_len(k)) {
      left[[s]] <- as.vector(means(s, seq_len(N), idx))
      right[[s]] <- as.vector(t(means(s, idx, seq_len(N))))
    }
    covariance <- covariance + 2 * crossprod(do.call(cbind, left), do.call(cbind, right))
  }
  covariance
}

.mfrm_free_location_origin <- function(fit) {
  # A pure origin shift preserves every within-facet contrast. A combination
  # of centered effects can fit a constant while changing those contrasts.
  enc <- fit$encoding
  if (length(enc$person_anchor) && any(is.finite(enc$person_anchor))) return(FALSE)
  isTRUE(enc$center_jml_persons) &&
    (!identical(enc$slope_formula, 1L) || all(fit$alpha_obs == fit$alpha_obs[1L]))
}

.mfrm_conditional_location_rank <- function(fit, return_basis = FALSE) {
  # Hold slopes and thresholds fixed. Project the exact facet-location design
  # off person contrasts, respecting anchors and custom facet constraints.
  enc <- fit$encoding
  alpha <- fit$alpha_obs
  int_pen <- isTRUE(fit$control$interaction_l2_pen > 0) && !isTRUE(fit$control$facet_l2_pen > 0)
  f_keep <- seq_along(enc$facets)
  if (int_pen && length(enc$facet_is_interaction) == length(f_keep)) {
    f_keep <- f_keep[enc$facet_is_interaction == 0L]
  }
  design <- if (length(f_keep)) {
    do.call(cbind, lapply(f_keep, function(f) {
      basis <- .mfrm_facet_basis(enc, f)
      enc$facet_signs[f] * basis[enc$facet_mat0[, f] + 1L, , drop = FALSE]
    }))
  } else {
    matrix(0.0, enc$n_obs, 0L)
  }
  conditioned <- identical(fit$method, "CML")
  marginal <- identical(fit$method, "MML")
  result <- list(rank = 0L, columns = ncol(design))
  gm_jml <- identical(fit$method, "JML") && identical(enc$model, "GPCM")
  if (gm_jml || marginal) result$origin_checked <- TRUE
  if (conditioned) result$conditioned_on_totals <- TRUE
  if (marginal) {
    result$within_rank <- 0L
    result$informative_rows_checked <- TRUE
  }
  if (!ncol(design)) return(result)
  if (!identical(enc$slope_formula, 1L)) design <- alpha * design
  person <- enc$person0 + 1L
  design_all <- design
  person_all <- person
  alpha_all <- alpha
  if (conditioned || (gm_jml && !isTRUE(fit$control$xtreme > 0))) {
    # These rows provide no within-person information for this likelihood.
    keep <- fit$person$ExtremeFlag[person] == 0L
    if (!any(keep)) return(result)
    person <- person[keep]
    alpha <- alpha[keep]
    design <- design[keep, , drop = FALSE]
  } else if (marginal) {
    # Extreme unanchored persons and extreme unanchored facet levels cannot
    # bridge facet panels within person; keep them in design_all for marginal
    # population_flat checks below.
    inf <- .mfrm_informative_linking_rows(enc, fit$person$ExtremeFlag)
    keep_w <- inf$keep_rows
    if (!any(keep_w)) {
      keep <- logical(0)
      person <- integer(0)
    } else {
      person <- person_all[keep_w]
      alpha <- alpha_all[keep_w]
      design <- design_all[keep_w, , drop = FALSE]
      if (length(inf$raw_extreme_facet_levels) > 0L && any(inf$raw_nonextreme_facet_rows)) {
        has_p_anc <- length(enc$person_anchor) && any(is.finite(enc$person_anchor))
        d_raw <- design_all[inf$raw_nonextreme_facet_rows, , drop = FALSE]
        d_inf <- if (has_p_anc) d_raw else scale(d_raw, center = TRUE, scale = FALSE)
        result$informative_columns <- qr(d_inf, tol = 1e-10)$rank
      }
    }
  }
  if (length(person)) {
    numerator <- rowsum(alpha * design, person, reorder = FALSE)
    denominator <- rowsum(alpha^2, person, reorder = FALSE)[, 1L]
    coefficients <- numerator / denominator
    if (length(enc$person_anchor))
      coefficients[is.finite(enc$person_anchor[as.integer(rownames(coefficients))]), ] <- 0
    projected <- design - alpha * coefficients[match(person, as.integer(rownames(coefficients))), , drop = FALSE]
    # A zero-mean constraint on person shifts can spuriously join unequal
    # panels. For MML keep the within-person row space for contrast checks.
    if (!conditioned && !marginal && !length(enc$person_anchor) &&
        (!gm_jml || isTRUE(enc$center_jml_persons)))
      projected <- rbind(projected, colMeans(coefficients) * sqrt(nrow(design)))
    singular <- svd(projected, nu = 0L, nv = if (return_basis) min(dim(projected)) else 0L)
    result$rank <- sum(singular$d > 1e-10 * max(1, sqrt(sum(design^2))))
    if (return_basis) result$basis <- singular$v[, seq_len(result$rank), drop = FALSE]
  } else {
    result$rank <- 0L
    if (return_basis) result$basis <- matrix(0.0, ncol(design_all), 0L)
  }
  if (conditioned && !return_basis && result$rank < result$columns &&
      (is.null(fit$error) || !nzchar(fit$error)))
    result$conditional_flat <- .mfrm_cml_flat(fit)
  if (marginal) {
    result$within_rank <- result$rank
    # Population regression can link panels that have no common people.
    # Only directions that ALSO preserve the marginal predictors are flat.
    if (result$rank < result$columns) {
      joint <- design_all / alpha_all
      if (identical(enc$pop_mode, 1L)) {
        pop_rows <- enc$pop_X_mat[person_all, , drop = FALSE]
        if (length(enc$person_anchor)) {
          pop_rows[is.finite(enc$person_anchor[person_all]), ] <- 0
        }
        joint <- cbind(joint, pop_rows)
      }
      space <- qr(t(joint), tol = 1e-10)
      if (space$rank < ncol(joint)) {
        raw_flat <- qr.Q(space, complete = TRUE)[
          seq_len(result$columns), seq_len(ncol(joint)) > space$rank, drop = FALSE]
        if (int_pen && length(f_keep) < length(enc$facets)) {
          lay <- fit$xi_layout
          full_cols <- sum(lay$facet_len)
          padded <- matrix(0.0, full_cols, ncol(raw_flat))
          src_pos <- 0L
          for (f in f_keep) {
            lf <- lay$facet_len[f]
            if (lf > 0L) {
              padded[lay$facet_start[f] + seq_len(lf), ] <- raw_flat[src_pos + seq_len(lf), , drop = FALSE]
              src_pos <- src_pos + lf
            }
          }
          result$population_flat <- padded
        } else {
          result$population_flat <- raw_flat
        }
      }
    }
    if (result$rank < result$columns && .mfrm_free_location_origin(fit))
      result$rank <- result$rank + 1L
  }
  result
}

.mfrm_current_location_rank <- function(fit) {
  loc <- fit$conditional_location_rank
  # Earlier score-matrix fits could have a design-only rank even when
  # origin_checked was present. Recover support from the retained ratings.
  if (is.null(loc) ||
      (identical(fit$method, "MML") && (!isTRUE(loc$informative_rows_checked) ||
        !isTRUE(loc$origin_checked) || is.null(loc$within_rank))) ||
      (identical(fit$model, "GPCM") && identical(fit$method, "JML") && !isTRUE(loc$origin_checked)) ||
      (identical(fit$method, "CML") && !isTRUE(loc$conditioned_on_totals)))
    return(.mfrm_conditional_location_rank(fit))
  # Older MML fits credited any constant in the combined design.
  if (identical(fit$method, "MML") && loc$rank > loc$within_rank &&
      !.mfrm_free_location_origin(fit))
    loc$rank <- loc$within_rank
  loc
}

.mfrm_near_description <- function(nb) {
  paste(sprintf("%s:%s (%d/%d %s)", nb$Facet, nb$Level, nb$ExtremeCount,
                nb$ObsCount, nb$Endpoint), collapse = ", ")
}

.mfrm_print_near_boundary <- function(nb, indent = FALSE) {
  if (is.data.frame(nb) && nrow(nb) > 0L) {
    label <- if (indent) "  Near-boundary concentration:" else "Near-boundary concentration:"
    cat(label, .mfrm_near_description(nb), "\n")
  }
}

# The two endpoint screens in a newly fitted model use the same ratings.
# Keep counts local to that calculation. On rereading a fit, use its current
# weights and category limits, even if they changed since calibration.
.mfrm_endpoint_counts <- function(enc, ft, local = FALSE) {
  pos <- which(is.finite(enc$weight) & enc$weight > 0)
  step <- enc$step_group0[pos] + 1L
  low <- enc$score0[pos] == enc$step_cat_min[step]
  high <- enc$score0[pos] == enc$step_cat_max[step]
  # Local-only checks may also see a legacy fit with missing scores.
  # In that case count exceptions to an endpoint as in the original audit.
  if (local) {
    low <- !low
    high <- !high
  }
  n <- NROW(ft)
  fixed <- if (n) .mfrm_fixed_facet_rows(enc, ft) else logical()
  total <- minimum <- maximum <- integer(n)
  mapped <- logical(n)
  if (n) for (fnm in enc$base_facets) {
    f <- match(fnm, enc$facets)
    if (is.na(f)) next
    i <- which(ft$Facet == fnm)
    if (!length(i)) next
    level <- match(ft$Level[i], enc$facet_levels[[f]])
    observed <- enc$facet_mat0[pos, f] + 1L
    k <- if (local) enc$facet_n_levels[f] else length(enc$facet_levels[[f]])
    mapped[i] <- TRUE
    total[i] <- tabulate(observed, k)[level]
    minimum[i] <- tabulate(observed[low], k)[level]
    maximum[i] <- tabulate(observed[high], k)[level]
  }
  if (local) {
    minimum <- total - minimum
    maximum <- total - maximum
  }
  list(pos = pos, fixed = !is.na(fixed) & fixed, total = total, low = minimum, high = maximum,
       unobserved = mapped & (is.na(total) | total == 0L))
}

# Detect active, unanchored base facet levels whose retained ratings are nearly
# all at a single rubric endpoint (e.g., 191/192 minimum scores). Such near-
# boundary concentration escapes structural LP separation checks yet can distort
# the sum-to-zero origin, Fair(M), and pass rates dramatically.
.mfrm_near_boundary_elements <- function(fit, counts = NULL) {
  empty <- list2DF(list(
    Facet = character(), Level = character(), ObsCount = integer(),
    ExtremeCount = integer(), ExtremeShare = numeric(), Endpoint = character(),
    Estimate = numeric(), ModelSE = numeric()
  ))
  enc <- fit$encoding
  ft <- fit$facets
  if (is.null(enc) || !is.data.frame(ft) || nrow(ft) == 0L) return(empty)
  if (is.null(counts)) {
    if (!any(is.finite(enc$weight) & enc$weight > 0)) return(empty)
    counts <- .mfrm_endpoint_counts(enc, ft)
  }
  total <- counts$total
  extreme <- pmax.int(counts$low, counts$high)
  keep <- which(!counts$fixed & total >= 10L & extreme < total &
                extreme / total >= 0.95 & total - extreme <= pmax.int(2L, floor(0.02 * total)))
  if (!length(keep)) return(empty)
  # Preserve the declared facet order when a saved table has been sorted.
  keep <- keep[order(match(ft$Facet[keep], enc$base_facets))]
  list2DF(list(
    Facet = as.character(ft$Facet[keep]), Level = as.character(ft$Level[keep]),
    ObsCount = as.integer(total[keep]), ExtremeCount = as.integer(extreme[keep]),
    ExtremeShare = as.numeric(extreme[keep] / total[keep]),
    Endpoint = ifelse(counts$low[keep] >= counts$high[keep], "minimum", "maximum"),
    Estimate = as.numeric(ft$Estimate[keep]), ModelSE = as.numeric(ft$ModelSE[keep])
  ))
}

# At zero population SD the latent distribution is a point mass at each
# person's fitted mean. This feasible likelihood is a lower bound on the
# profiled boundary likelihood. A gain over it cannot prove interiority.
.mfrm_zero_sd_loglik <- function(fit) {
  e <- fit$encoding
  if (!is.null(fit$error) || !fit$model %in% c("RSM", "PCM") ||
      !identical(e$pop_mode, 1L) || isTRUE(e$fix_pop_sd) ||
      isTRUE(fit$control$facet_l2_pen > 0) ||
      isTRUE(fit$control$interaction_l2_pen > 0) ||
      (length(e$person_anchor) && any(is.finite(e$person_anchor))) ||
      !isTRUE(all(e$weight == 1)) || !isTRUE(all(fit$alpha_obs == 1)) ||
      !is.finite(fit$loglik)) return(list(zero_sd_loglik = NA_real_, score_at_zero = NA_real_))
  mu <- drop(e$pop_X_mat %*% fit$population$coefficients)
  eta <- mu[e$person0 + 1L] + .mfrm_fitted_offset(fit)
  total <- 0
  residual <- numeric(e$n_obs)
  variance <- 0
  for (start in seq.int(1L, e$n_obs, by = 8192L)) {
    i <- start:min(start + 8191L, e$n_obs)
    # A point mass often gives identical logits across people. Match exact
    # (logit, ladder) pairs, then sum in the original observation order.
    location <- eta[i]
    group <- e$step_group0[i]
    key <- match(location, location) + length(i) * as.double(group)
    keep <- !duplicated(key)
    index <- match(key, key[keep])
    pr <- .mfrm_eval_row_predictions(location[keep], fit$step_cumulative, group[keep],
      e$step_cat_min, e$step_cat_max, e$rating_min)
    total <- total + sum(log(pr$probs[cbind(index, e$score0[i] + 1L)]))
    residual[i] <- e$score0[i] + e$rating_min - pr$expected[index]
    variance <- variance + sum(pr$variance[index])
  }
  # Right derivative with respect to variance at zero, holding all other
  # coefficients fixed. Combine a person's rows before squaring their score.
  score <- (sum(rowsum(residual, e$person0, reorder = FALSE)^2) - variance) / 2
  list(zero_sd_loglik = total, score_at_zero = score)
}

.mfrm_readiness <- function(fit, counts = NULL) {
  .mfrm_validate_fit(fit)
  reasons <- held <- .mfrm_calibration_hold(fit)
  if (!is.null(fit$error) && nzchar(fit$error))
    reasons <- c(reasons, "solver_error")
  if (!is.null(fit$quadrature_check) && !isTRUE(fit$quadrature_check$stable))
    reasons <- c(reasons, "quadrature_sensitivity_not_stable")
  if (length(fit$encoding$duplicate_rows) && identical(fit$encoding$repeated_ratings, "review"))
    reasons <- c(reasons, "repeated_rating_cells_require_review")
  if (any(vapply(fit$encoding$anchor_application, function(x) any(x$Status == "not_observed"), logical(1))))
    reasons <- c(reasons, "unmatched_anchor")
  weights <- fit$encoding$weight
  if (any(!is.finite(weights) | weights != 1))
    reasons <- c(reasons, "nonunit_observation_weights_inference_unvalidated")
  conditional_rank <- .mfrm_current_location_rank(fit)
  req_cols <- conditional_rank$informative_columns %||% conditional_rank$columns
  if (conditional_rank$rank < req_cols)
    reasons <- c(reasons, if (identical(fit$method, "MML")) "population_assumption_linked" else
      "conditional_location_rank_deficient")
  if (!isTRUE(fit$converged)) reasons <- c(reasons, "optimizer_not_converged")
  boundary <- .mfrm_current_boundary(fit)
  has_p_anc <- length(fit$encoding$person_anchor) && any(is.finite(fit$encoding$person_anchor))
  benchmark_link <- has_p_anc && (
    identical(boundary$status, "finite_identified") ||
    (identical(fit$method, "MML") && !isTRUE(boundary$detected) && !length(boundary$flat) &&
     identical(conditional_rank$within_rank, conditional_rank$columns) &&
     boundary$status %in% c("finite_identified", "not_detected_sufficient_test"))
  )
  if (!isTRUE(fit$connectivity$connected) && !benchmark_link) reasons <- c(reasons, "disconnected_design")
  score_col <- fit$encoding$score_col
  if (!is.null(score_col) && is.factor(fit$encoding$retained_data[[score_col]])) {
    reasons <- c(reasons, "factor_score_input")
  }
  variance_check <- NULL
  if (identical(fit$method, "MML")) {
    pop <- fit$population
    if (is.null(pop$zero_sd_loglik) || is.null(pop$score_at_zero))
      pop <- .mfrm_zero_sd_loglik(fit)
    zero <- pop$zero_sd_loglik
    if (is.finite(zero) && fit$loglik - zero <= 64 * .Machine$double.eps * (1 + abs(zero))) {
      reasons <- c(reasons, "population_variance_not_resolved")
      variance_check <- list(status = "no_gain_over_zero", score_at_zero = pop$score_at_zero)
    }
    rank_check <- if ("population_location_rank" %in% names(fit)) fit$population_location_rank else
      .mfrm_population_location_rank(fit$encoding, exclude_interactions = isTRUE(fit$control$interaction_l2_pen > 0))
    if (length(conditional_rank$population_flat) ||
        (!is.null(rank_check) && rank_check$rank < rank_check$columns)) {
      reasons <- c(reasons, "population_location_rank_deficient")
    }
  }
  V <- fit$xi_covariance_model
  # Selection withholding removes the inverse after checking the original
  # information. Retain the numerical verdict when re-reading that fit.
  if ((length(held) || nzchar(.mfrm_record_reason(fit))) &&
      !is.null(fit[["readiness"]]) && all(is.na(V))) {
    reasons <- c(reasons, intersect(fit$readiness$reason_codes, c("structural_information_unavailable",
      "scale_weakly_identified", "population_variance_not_resolved")))
    V <- NULL
  }
  if (length(V) && (any(!is.finite(V)) ||
      inherits(try(chol(V), silent = TRUE), "try-error"))) {
    reasons <- c(reasons, "structural_information_unavailable")
    # The integrated likelihood can differ from the zero-variance limit by
    # quadrature noise. Explain an already withheld fit near the lower limit.
    if (identical(fit$method, "MML") && is.null(variance_check) &&
        isTRUE(fit$population$variance < sqrt(.Machine$double.eps)) &&
        is.finite(pop$score_at_zero) && pop$score_at_zero < 0) {
      reasons <- c(reasons, "population_variance_not_resolved")
      variance_check <- list(status = "near_zero_negative_score", score_at_zero = pop$score_at_zero)
    }
  } else if (length(V) && identical(fit$model, "GPCM")) {
    # The GMFRM unit trades slopes against the ability scale. A log-slope or
    # log-SD standard error above 3 (a 95% interval spanning a factor of about
    # 360) leaves that unit numerically unidentified even when the information
    # matrix is still positive definite.
    scale_par <- grepl("^LogSlope:|^Pop:log_sd$", rownames(V))
    if (any(scale_par) && any(sqrt(pmax(diag(V)[scale_par], 0)) > 3))
      reasons <- c(reasons, "scale_weakly_identified")
  } else if (length(V) && identical(fit$method, "MML") && "Pop:log_sd" %in% rownames(V)) {
    # Near a zero-variance boundary, a flat likelihood yields huge Pop:log_sd SEs
    # and delta-method SD intervals like [-74, 74].
    log_sd_se <- sqrt(pmax(diag(V)["Pop:log_sd"], 0))
    if (!is.finite(log_sd_se) || log_sd_se > 3) {
      reasons <- c(reasons, "population_variance_not_resolved")
      if (is.null(variance_check))
        variance_check <- list(status = "weak_log_sd", log_sd_se = unname(log_sd_se))
    }
  }
  if (!is.finite(fit$loglik) || any(!is.finite(fit$xi))) reasons <- c(reasons, "nonfinite_calibration")
  if (isTRUE(boundary$detected)) reasons <- c(reasons, "structural_likelihood_boundary")
  if (length(boundary$flat)) reasons <- c(reasons, "structural_nonidentification")
  if (boundary$status %in% c("not_checked_lpSolve_unavailable", "solver_unavailable", "information_unavailable"))
    reasons <- c(reasons, "structural_boundary_not_checked")
  step_audit <- .mfrm_step_support_audit(fit)
  if (isTRUE(step_audit$step_rank_deficient))
    reasons <- c(reasons, "unobserved_step_category")
  reasons <- unique(reasons)
  base_ready <- list(ready = !length(reasons), status = if (length(reasons)) "review_required" else "ready", reason_codes = reasons)
  if (is.null(counts)) counts <- .mfrm_endpoint_counts(fit$encoding, fit$facets, local = TRUE)
  local <- .mfrm_local_readiness(fit, base_ready, boundary = boundary, counts = counts,
                                 conditional_rank = conditional_rank, step_audit = step_audit)
  if (fit$method %in% c("CML", "JML", "MML") &&
      !isTRUE(fit$control$facet_l2_pen > 0) &&
      isTRUE(local$summary$n_separated > 0L) &&
      !"structural_likelihood_boundary" %in% reasons) {
    reasons <- unique(c(reasons, "structural_likelihood_boundary"))
    base_ready <- list(ready = FALSE, status = "review_required", reason_codes = reasons)
    local <- .mfrm_local_readiness(fit, base_ready, boundary = boundary, counts = counts,
                                   conditional_rank = conditional_rank, step_audit = step_audit)
  }
  base_ready$overall_status <- local$overall_status
  base_ready$local <- local
  base_ready$category_bounds <- boundary$category_bounds
  base_ready$variance_check <- variance_check
  base_ready
}

.mfrm_is_penalized <- function(fit) {
  ctrl <- fit$control
  any(c(ctrl$facet_l2_pen, ctrl$interaction_l2_pen, ctrl$slope_l2_pen) > 0, na.rm = TRUE) ||
    "MLEEstimate" %in% names(fit$facets)
}

# Element- and component-level localized readiness to avoid blanket cascading NAs.
.mfrm_local_readiness <- function(fit, readiness = NULL, boundary = NULL,
                                  conditional_rank = NULL, step_audit = NULL, counts = NULL) {
  enc <- fit$encoding
  lay <- fit$xi_layout
  if (is.null(readiness)) readiness <- list(ready = FALSE, status = "review_required", reason_codes = character())
  if (is.null(boundary)) boundary <- .mfrm_current_boundary(fit)
  if (is.null(conditional_rank)) conditional_rank <- .mfrm_current_location_rank(fit)
  if (is.null(step_audit)) step_audit <- .mfrm_step_support_audit(fit)
  codes <- readiness$reason_codes %||% character()
  hard_fatal_codes <- c(
    "score_dependent_missing", "selection_history_unverified", .mfrm_observation_codes,
    "cml_score_selection", "cml_quota_selection",
    "solver_error", "nonfinite_calibration", "population_variance_not_resolved",
    "repeated_rating_cells_require_review", "unmatched_anchor", "factor_score_input",
    "nonunit_observation_weights_inference_unvalidated", "structural_boundary_not_checked"
  )
  boundary_secondary_codes <- c(
    "optimizer_not_converged", "structural_information_unavailable",
    "quadrature_sensitivity_not_stable"
  )
  ft <- fit$facets
  pt <- fit$person
  n_f <- NROW(ft)
  n_p <- NROW(pt)
  comp_f <- if ("Subset" %in% names(ft) && length(ft$Subset) == n_f) as.integer(ft$Subset) else rep(1L, n_f)
  comp_p <- if ("Subset" %in% names(pt) && length(pt$Subset) == n_p) as.integer(pt$Subset) else rep(1L, n_p)
  comp_f[!is.finite(comp_f)] <- 1L
  comp_p[!is.finite(comp_p)] <- 1L
  if (is.null(counts)) counts <- .mfrm_endpoint_counts(enc, ft, local = TRUE)
  pos <- counts$pos
  fixed_rows <- counts$fixed
  is_unobs <- counts$unobserved
  is_sep <- !is_unobs & counts$total > 0L & !fixed_rows &
    (counts$low == counts$total | counts$high == counts$total)
  is_unid <- rep(FALSE, n_f)
  el_reason <- rep("", n_f)
  el_reason[is_unobs] <- "unobserved"
  el_reason[is_sep] <- "extreme_only_scores"

  if (n_f > 0L) {
    if (isTRUE(boundary$detected)) for (fnm in enc$base_facets) {
      f <- match(fnm, enc$facets)
      if (is.na(f)) next
      idx_f <- which(ft$Facet == fnm)
      if (!length(idx_f)) next
      lvl_pos <- match(ft$Level[idx_f], enc$facet_levels[[f]])
      unobserved <- is_unobs[idx_f]
      if (!is.null(boundary$direction) &&
          length(boundary$direction) > 0L && !isTRUE(fit$control$facet_l2_pen > 0) &&
          f <= length(lay$facet_len) && lay$facet_len[f] > 0L) {
        cols_f <- lay$facet_start[f] + seq_len(lay$facet_len[f])
        if (max(cols_f) <= length(boundary$direction)) {
          delta_f <- drop(enc$facet_signs[f] * .mfrm_facet_basis(enc, f) %*% boundary$direction[cols_f])
          if (length(delta_f) >= 2L && all(is.finite(delta_f))) {
            is_sep_lv <- rep(FALSE, length(delta_f))
            ok_lp <- !is.na(lvl_pos)
            is_sep_lv[lvl_pos[ok_lp]] <- is_sep[idx_f[ok_lp]]
            med_d <- if (any(!is_sep_lv)) stats::median(delta_f[!is_sep_lv]) else stats::median(delta_f)
            tol_d <- 1e-5 * max(1.0, max(abs(delta_f)))
            off <- abs(delta_f - med_d) > tol_d
            hit <- idx_f[!fixed_rows[idx_f] & !unobserved & off[lvl_pos] %in% TRUE]
            is_sep[hit] <- TRUE
            el_reason[hit[!nzchar(el_reason[hit])]] <- "boundary_recession_support"
          }
        }
      }
    }
    flat_mat <- boundary$flat %||% conditional_rank$population_flat %||% conditional_rank$conditional_flat
    if (is.matrix(flat_mat) && ncol(flat_mat) > 0L) {
      int_pen <- isTRUE(fit$control$interaction_l2_pen > 0) && !isTRUE(fit$control$facet_l2_pen > 0)
      for (fnm in enc$base_facets) {
        f <- match(fnm, enc$facets)
        if (is.na(f) || f > length(lay$facet_len) || lay$facet_len[f] <= 0L) next
        idx_f <- which(ft$Facet == fnm)
        if (!length(idx_f)) next
        cols_f <- lay$facet_start[f] + seq_len(lay$facet_len[f])
        if (max(cols_f) > nrow(flat_mat)) next
        # Skip regularized interaction columns implicitly; only base facets enter here.
        if (int_pen && length(enc$facet_is_interaction) >= f && enc$facet_is_interaction[f] == 1L) next
        lvl_pos <- match(ft$Level[idx_f], enc$facet_levels[[f]])
        F_f <- enc$facet_signs[f] * .mfrm_facet_basis(enc, f) %*% flat_mat[cols_f, , drop = FALSE]
        comp_sub <- comp_f[idx_f]
        for (cid in unique(comp_sub)) {
          ci <- which(comp_sub == cid)
          lv_ci <- lvl_pos[ci]
          ok_ci <- !is.na(lv_ci)
          if (!any(ok_ci)) next
          sub_mat <- F_f[lv_ci[ok_ci], , drop = FALSE]
          med_col <- apply(sub_mat, 2L, stats::median)
          centered <- sweep(sub_mat, 2L, med_col, "-")
          bad_ci <- apply(abs(centered), 1L, max) > 1e-6
          hit <- idx_f[ci[ok_ci][bad_ci]]
          hit <- hit[!fixed_rows[hit] & !is_unobs[hit]]
          is_unid[hit] <- TRUE
          el_reason[hit[!nzchar(el_reason[hit])]] <- "rank_unidentified"
        }
      }
    }
  }

  boundary_explained <- isTRUE(boundary$detected) && any(is_sep) &&
    !(identical(fit$method, "CML") && !isTRUE(fit$converged))
  has_fatal <- any(codes %in% hard_fatal_codes) ||
    (!boundary_explained && any(codes %in% boundary_secondary_codes))
  connected <- isTRUE(fit$connectivity$connected)
  step_def <- isTRUE(step_audit$step_rank_deficient)
  # Apply the more specific statuses last. Keep the first reason
  # established by the support, separation and rank checks.
  review <- has_fatal || step_def
  default <- if (review) "review_required" else if (isTRUE(readiness$ready)) "ready" else
    if (connected) "locally_identified" else "within_component_ready"
  el_status <- rep(default, n_f)
  el_status[is_unid] <- "rank_unidentified"
  el_status[is_sep] <- "boundary_separated"
  el_status[is_unobs] <- "unobserved"
  el_status[fixed_rows] <- "fixed_by_design"
  el_reason[fixed_rows & !nzchar(el_reason)] <- "fixed_by_design"
  if (review) {
    review_reason <- if (has_fatal) "global_review_required" else "unobserved_step_category"
    el_reason[el_status == "review_required" & !nzchar(el_reason)] <- review_reason
  }

  n_sub <- max(1L, as.integer(fit$connectivity$n_subsets %||% 1L))
  separated <- tabulate(comp_f[is_sep], n_sub)
  unidentified <- tabulate(comp_f[is_unid], n_sub)
  comp_df <- list2DF(list(
    ComponentId = seq_len(n_sub),
    Persons = tabulate(comp_p, n_sub),
    Ratings = tabulate(comp_p[enc$person0[pos] + 1L], n_sub),
    SeparatedElements = separated,
    UnidentifiedElements = unidentified,
    ComponentReady = !has_fatal & !step_def & separated == 0L & unidentified == 0L
  ))
  if (!connected && n_f > 0L) {
    dirty_comps <- comp_df$ComponentId[comp_df$SeparatedElements > 0L | comp_df$UnidentifiedElements > 0L]
    demote <- el_status == "within_component_ready" & comp_f %in% dirty_comps
    el_status[demote] <- "locally_identified"
  }
  local_ready_f <- el_status %in% c("ready", "locally_identified", "within_component_ready")
  facets_local <- list2DF(list(
    Facet = if (n_f) ft$Facet else character(),
    Level = if (n_f) ft$Level else character(),
    ComponentId = comp_f,
    ElementStatus = el_status,
    LocalReady = local_ready_f,
    Reason = el_reason
  ))

  # Person-level localized readiness
  p_iso_only <- rep(FALSE, n_p)
  if (n_p > 0L && length(pos) > 0L && any(is_sep | is_unid)) {
    row_has_iso <- rep(FALSE, length(pos))
    for (f in seq_along(enc$base_facets)) {
      fnm <- enc$base_facets[f]
      idx_f <- which(ft$Facet == fnm)
      if (!length(idx_f)) next
      bad_lv <- match(ft$Level[idx_f[is_sep[idx_f] | is_unid[idx_f]]], enc$facet_levels[[f]])
      bad_lv <- bad_lv[!is.na(bad_lv)]
      if (length(bad_lv)) {
        row_has_iso <- row_has_iso | (enc$facet_mat0[pos, f] + 1L) %in% bad_lv
      }
    }
    p_pos <- enc$person0[pos] + 1L
    tot_p <- tabulate(p_pos, nbins = n_p)
    iso_p <- tabulate(p_pos[row_has_iso], nbins = n_p)
    p_iso_only <- tot_p > 0L & (iso_p == tot_p)
  }
  mstate <- if ("MeasureState" %in% names(pt)) pt$MeasureState else rep("interior", n_p)
  p_status <- rep(if (isTRUE(readiness$ready)) "ready" else "locally_identified", n_p)
  p_reason <- rep("", n_p)
  if (review) {
    p_status[] <- "review_required"
    p_reason[] <- review_reason
  } else {
    p_status[p_iso_only] <- "exposed_only_to_isolated_elements"
    p_reason[p_iso_only] <- "exposed_only_to_isolated_elements"
    if (!connected) {
      clean_comps <- comp_df$ComponentId[comp_df$ComponentReady]
      wc <- !p_iso_only & comp_p %in% clean_comps & !isTRUE(readiness$ready)
      p_status[wc] <- "within_component_ready"
    }
    p_status[mstate == "support_blocked"] <- "support_blocked"
    p_reason[mstate == "support_blocked"] <- "support_blocked"
    p_status[mstate == "unobserved"] <- "unobserved"
    p_reason[mstate == "unobserved"] <- "unobserved"
  }
  p_ready <- p_status %in% c("ready", "locally_identified", "within_component_ready")
  persons_local <- list2DF(list(
    Person = if (n_p) pt$Person else character(),
    ComponentId = comp_p,
    PersonStatus = p_status,
    LocalReady = p_ready,
    Reason = p_reason
  ))

  overall_status <- if (isTRUE(readiness$ready)) {
    "ready"
  } else if (!has_fatal && any(local_ready_f)) {
    "partial"
  } else {
    "review_required"
  }
  iso_ids <- if (n_f > 0L) {
    ii <- which(el_status %in% c("boundary_separated", "rank_unidentified"))
    if (length(ii)) paste0(ft$Facet[ii], ":", ft$Level[ii]) else character()
  } else character()

  list(
    overall_status = overall_status,
    facets = facets_local,
    persons = persons_local,
    components = comp_df,
    summary = list(
      n_total_facets = as.integer(n_f),
      n_ready_facets = as.integer(sum(local_ready_f)),
      n_separated = as.integer(sum(is_sep)),
      n_unidentified = as.integer(sum(is_unid)),
      n_unobserved = as.integer(sum(is_unobs)),
      n_components = as.integer(nrow(comp_df)),
      n_ready_components = as.integer(sum(comp_df$ComponentReady)),
      isolated_elements = iso_ids
    )
  )
}

# Give one first check. Keep all reasons on the result for follow-up.
.mfrm_review_action <- function(codes, interactions = NULL, local_readiness = NULL) {
  if ("local_dependence" %in% codes)
    return("Dependent ratings do not provide independent evidence. Obtain independent ratings or model the shared impression.")
  if ("rating_record_review_changed" %in% codes)
    return("Refit with the original rating records before using these comparisons.")
  if ("score_dependent_missing" %in% codes)
    return("Recover the assigned ratings or use a validated model of score-dependent retention before interpreting the calibration.")
  if (any(codes %in% c("selection_history_unverified", .mfrm_observation_codes)))
    return("Reconcile all original ratings, planned assignments and selection decisions before interpreting the calibration.")
  if (any(codes %in% c("cml_score_selection", "cml_quota_selection")))
    return("Ordinary CML omits first-score or quota selection. Check the assignment rule and all first ratings before choosing an estimator.")
  if ("repeated_rating_cells_require_review" %in% codes)
    return("Match repeated rows to the original scoring records. Check for duplicate imports and separate occasions.")
  if ("unmatched_anchor" %in% codes)
    return("Match the anchor IDs to the levels retained after omissions. Verify which anchors were applied.")
  if ("factor_score_input" %in% codes)
    return("Compare the score labels with the rubric and recover the original numeric marks before refitting.")
  if (any(codes %in% c("structural_likelihood_boundary", "no_finite_calibration"))) {
    msg <- "Tabulate scores by facet combination. Verify groups with only minimum or maximum scores against the original marks."
    iso <- local_readiness$summary$isolated_elements
    if (length(iso)) {
      msg <- paste0(msg, " Isolated boundary element(s): ",
                    paste(utils::head(iso, 5L), collapse = ", "),
                    if (length(iso) > 5L) " ..." else "", ".")
    }
    return(msg)
  }
  if (any(codes %in% c("unobserved_step_category", "step_locations_not_verified")))
    return("Compare category counts for each set of steps with the rubric. Keep permitted categories even when unused.")
  if ("population_variance_not_resolved" %in% codes)
    return("Population variance is unresolved. Review the zero-variance check and the standard error of log SD before using intervals.")
  if ("disconnected_design" %in% codes)
    return("Check which performances link the panels. Keep comparisons within linked groups unless a common scale is justified.")
  if ("population_assumption_linked" %in% codes)
    return("Check who each rater scored. Compare plausible ability distributions on the same ratings before attributing differences to raters.")
  if (any(codes %in% c("structural_nonidentification", "conditional_location_rank_deficient",
                       "unidentified_prediction"))) {
    i <- which(interactions$ObsCount == 0)
    fields <- c("FacetA", "LevelA", "FacetB", "LevelB")
    if (length(i) && all(fields %in% names(interactions))) {
      pair <- vapply(fields, function(k) as.character(interactions[[k]][i[1L]]), character(1))
      if (all(grepl("^[[:alnum:] ._-]{1,40}$", pair)))
        return(sprintf("Check the assignment roster and original marks for %s %s / %s %s (zero count in the interaction table).",
                       pair[1L], pair[2L], pair[3L], pair[4L]))
    }
    return("Compare the assignments with the scoring records. Check which performances and criteria the raters shared.")
  }
  if ("nonunit_observation_weights_inference_unvalidated" %in% codes)
    return("Verify the rating weights and their purpose. Interval coverage for these weights has not been established.")
  if ("boundary_not_scoring_ready:has_exclusions" %in% codes)
    return("Check ExtremeFlag in the person table against the original totals. Keep the classification results for review only.")
  if ("quadrature_sensitivity_not_stable" %in% codes)
    return("Inspect the quadrature check. Compare estimates and standard errors with more integration points on the same ratings.")
  if (any(codes %in% c("solver_error", "optimizer_not_converged", "nonfinite_calibration")))
    return("Inspect the fit error and gradient. Check sparse combinations and score limits before refitting.")
  if (any(codes %in% c("scale_weakly_identified", "population_location_rank_deficient")))
    return("Check scale constraints, anchors and the spread of performances rated by each panel.")
  if ("structural_boundary_not_checked" %in% codes)
    return("Inspect the boundary audit status. Resolve the missing check before using intervals.")
  "Check the assignment overlap, category counts and model constraints before using intervals."
}

.mfrm_next_command <- function(codes, is_workflow = FALSE) {
  codes <- as.character(codes %||% character())
  if (!length(codes)) return(NULL)
  if ("population_variance_not_resolved" %in% codes)
    return(if (is_workflow) "summary(wf)$readiness" else "summary(fit)$population")
  if ("disconnected_design" %in% codes)
    return(if (is_workflow) "summary(wf)$connectivity" else "summary(fit)$connectivity")
  if (any(codes %in% c("structural_nonidentification", "conditional_location_rank_deficient",
                       "unidentified_prediction")))
    return(if (is_workflow) "summary(wf)$readiness" else "summary(fit)$interactions")
  if ("repeated_rating_cells_require_review" %in% codes)
    return(if (is_workflow) "wf$fit$encoding$row_events" else "fit$encoding$row_events")
  if ("unmatched_anchor" %in% codes)
    return(if (is_workflow) "summary(wf$fit)$anchor_application" else "summary(fit)$anchor_application")
  if ("population_assumption_linked" %in% codes)
    return(if (is_workflow) "summary(wf$fit)$rater_links" else "summary(fit)$rater_links")
  if ("boundary_not_scoring_ready:has_exclusions" %in% codes)
    return(if (is_workflow) "tidy(wf, \"persons\")" else "as.data.frame(fit, component = \"person\")")
  if ("quadrature_sensitivity_not_stable" %in% codes)
    return(if (is_workflow) "update(wf$fit, control = list(quad_points = 81L))" else "update(fit, control = list(quad_points = 81L))")
  if (any(codes %in% c("structural_likelihood_boundary", "no_finite_calibration",
                       "unobserved_step_category", "step_locations_not_verified")))
    return(if (is_workflow) "summary(wf)$readiness" else "summary(fit)$steps")
  if ("factor_score_input" %in% codes)
    return("str(data)")
  if (is_workflow) "summary(wf)$readiness" else "summary(fit)$readiness"
}

.mfrm_print_review <- function(readiness, interactions) {
  if (isFALSE(readiness$ready))
    cat(strwrap(paste(.mfrm_review_action(readiness$reason_codes, interactions),
                      "See ?mfrmr_messages."), prefix = "  "), sep = "\n")
}

.mfrm_current_boundary <- function(fit) {
  boundary <- fit$boundary_audit
  needs_boundary_recheck <- is.null(boundary) ||
    (identical(fit$method, "CML") && identical(boundary$status, "not_converged")) ||
    (.mfrm_ordinary_jml(fit) && !identical(boundary$audit_version, 3L)) ||
    (identical(fit$method, "JML") && identical(fit$model, "GPCM") && !identical(boundary$audit_version, 5L)) ||
    (fit$method %in% c("CML", "JML", "MML") && identical(boundary$status, "not_applicable")) ||
    (identical(fit$method, "MML") && identical(fit$encoding$pop_mode, 1L) && !identical(boundary$audit_version, 2L))
  if (needs_boundary_recheck)
    boundary <- .mfrm_structural_boundary(fit)
  else if (identical(fit$method, "CML") && isTRUE(boundary$detected) &&
           !"category_bounds" %in% names(boundary))
    boundary$category_bounds <- .mfrm_cml_category_bounds(fit$encoding)
  boundary
}

.mfrm_step_support_audit <- function(fit) {
  if (identical(fit$step_support_audit$version, 2L)) return(fit$step_support_audit)
  enc <- fit$encoding
  if (is.null(enc)) {
    return(list(all_categories_observed = TRUE, step_rank_deficient = FALSE,
                unidentified_step = logical(0), unidentified_group = logical(0),
                unobserved_by_group = list()))
  }
  lay <- fit$xi_layout
  G <- enc$n_step_groups
  K <- enc$n_cat - 1L
  qs <- lay$step_len
  pos <- which(is.finite(enc$weight) & enc$weight > 0)
  # Tabulate the group-by-category grid in one pass over positive-weight ratings.
  cell <- enc$step_group0[pos] + 1L + G * enc$score0[pos]
  counts <- matrix(tabulate(cell, nbins = G * enc$n_cat), nrow = G)

  obs_cats <- vector("list", G)
  unobs_cats <- vector("list", G)
  for (g in seq_len(G)) {
    # Count retained ratings only within this group's declared category range.
    cats <- seq.int(enc$step_cat_min[g], enc$step_cat_max[g])
    observed <- counts[g, cats + 1L] > 0L
    obs_cats[[g]] <- cats[observed]
    unobs_cats[[g]] <- cats[!observed]
  }
  names(unobs_cats) <- enc$step_owners
  all_obs <- all(lengths(unobs_cats) == 0L)
  if (all_obs) {
    return(list(
      all_categories_observed = TRUE,
      step_rank_deficient = FALSE,
      unidentified_step = rep(FALSE, G * K),
      unidentified_group = rep(FALSE, G),
      unobserved_by_group = unobs_cats
    ))
  }

  SB <- .mfrm_step_basis(enc, lay)
  if (identical(fit$method, "MML")) {
    # A step can escape only along a feasible direction of the fitted location
    # and step design. Fixed anchors and a fixed population supply no free shift.
    design <- .mfrm_structural_contrasts(fit)
    D <- design$contrasts
    movable <- rep(FALSE, nrow(SB))
    if (qs > 0L) {
      q <- ncol(D)
      constraints <- rbind(cbind(D, -D), diag(2L * q))
      signs <- c(rep(">=", nrow(D)), rep("<=", 2L * q))
      rhs <- c(numeric(nrow(D)), rep(1, 2L * q))
      for (i in which(rowSums(abs(SB)) > 0)) {
        objective <- numeric(q)
        objective[design$step_cols] <- SB[i, ] / max(abs(SB[i, ]))
        for (sense in c("max", "min")) {
          sol <- lpSolve::lp(sense, c(objective, -objective), constraints, signs, rhs)
          if (sol$status != 0L || abs(sol$objval) > 1e-8) {
            movable[i] <- TRUE
            break
          }
        }
      }
    }
    return(list(all_categories_observed = FALSE, step_rank_deficient = any(movable),
                unidentified_step = movable,
                unidentified_group = rowSums(matrix(movable, G, K, byrow = TRUE)) > 0,
                unobserved_by_group = unobs_cats))
  }

  # Cross-check observed within-group category contrasts against step_constraints / category_support
  rows_A <- list()
  for (g in seq_len(G)) {
    oc <- obs_cats[[g]]
    if (length(oc) < 2L) next
    ag <- enc$step_cat_min[g]
    bg <- enc$step_cat_max[g]
    cum_g <- matrix(0.0, K + 1L, qs)
    if (qs > 0L && bg > ag) {
      for (k in seq.int(ag + 1L, bg)) {
        cum_g[k + 1L, ] <- cum_g[k, ] + SB[(g - 1L) * K + k, ]
      }
    }
    k0 <- oc[1L]
    ks <- oc[-1L]
    blk <- matrix(0.0, length(ks), G + qs)
    blk[, g] <- as.double(ks - k0)
    if (qs > 0L) {
      blk[, G + seq_len(qs)] <- -sweep(cum_g[ks + 1L, , drop = FALSE], 2L, cum_g[k0 + 1L, ], "-")
    }
    rows_A[[length(rows_A) + 1L]] <- blk
  }
  n_col <- G + qs
  if (length(rows_A) == 0L) {
    V_null <- diag(1.0, n_col)
  } else {
    A <- do.call(rbind, rows_A)
    sv <- svd(A, nu = 0L, nv = n_col)
    tol <- 1e-10 * max(1.0, sv$d[1L])
    rnk <- sum(sv$d > tol)
    V_null <- if (rnk < n_col) sv$v[, (rnk + 1L):n_col, drop = FALSE] else matrix(0.0, n_col, 0L)
  }
  unid_group <- if (ncol(V_null) > 0L) rowSums(V_null[seq_len(G), , drop = FALSE]^2) > 1e-18 else rep(FALSE, G)
  unid_step <- rep(FALSE, G * K)
  if (qs > 0L && ncol(V_null) > 0L) {
    V_st <- V_null[G + seq_len(qs), , drop = FALSE]
    proj <- SB %*% V_st
    for (g in seq_len(G)) {
      ag <- enc$step_cat_min[g]
      bg <- enc$step_cat_max[g]
      if (bg > ag) {
        idx_g <- (g - 1L) * K + seq.int(ag + 1L, bg)
        unid_step[idx_g] <- rowSums(proj[idx_g, , drop = FALSE]^2) > 1e-18
      }
    }
  }
  list(
    all_categories_observed = FALSE,
    step_rank_deficient = ncol(V_null) > 0L,
    unidentified_step = unid_step,
    unidentified_group = unid_group,
    unobserved_by_group = unobs_cats
  )
}

.mfrm_refresh_steps <- function(fit, audit = NULL) {
  previous <- fit$step_support_audit
  if (identical(previous$version, 2L) || is.null(fit$encoding)) return(fit)
  if (is.null(audit)) audit <- .mfrm_step_support_audit(fit)
  steps <- fit$steps
  held <- audit$unidentified_step
  if (length(held) != nrow(steps)) return(fit)
  restore <- which(previous$unidentified_step & !held)
  if (length(restore)) {
    # Earlier candidates masked some finite anchored MML steps in the saved
    # tables. Their original cumulative thresholds and free covariance survive.
    increments <- t(apply(fit$step_cumulative, 1L, diff))
    steps$Estimate[restore] <- as.vector(t(increments))[restore]
    basis <- .mfrm_step_basis(fit$encoding, fit$xi_layout)
    cols <- fit$xi_layout$step_start + seq_len(ncol(basis))
  }
  ordinary_jml <- identical(fit$method, "JML") && !isTRUE(fit$encoding$has_custom_step_map)
  if (ordinary_jml && is.null(steps$TransitionSE)) steps$TransitionSE <- steps$ModelSE
  for (kind in c("model", "sandwich")) {
    key <- paste0("step_covariance_", kind)
    V <- fit[[key]]
    se <- if (kind == "model") "ModelSE" else "SandwichSE"
    if (length(restore) && length(cols) && is.matrix(V) && nrow(V) == nrow(steps)) {
      free <- fit[[paste0("xi_covariance_", kind)]]
      if (is.matrix(free) && nrow(free) >= max(cols)) {
        rows <- basis[restore, , drop = FALSE] %*% free[cols, cols, drop = FALSE] %*% t(basis)
        V[restore, ] <- rows
        V[, restore] <- t(rows)
        steps[[se]][restore] <- sqrt(pmax(0, diag(V)[restore]))
      }
    }
    if (ordinary_jml && kind == "model") {
      width <- fit$encoding$step_cat_max - fit$encoding$step_cat_min
      free_steps <- steps$Supported & rep(width > 1L, each = fit$encoding$n_cat - 1L)
      steps$ModelSE[free_steps] <- if (is.matrix(V) && nrow(V) == nrow(steps))
        sqrt(pmax(0, diag(V)[free_steps])) else NA_real_
    }
    if (any(held) && is.matrix(V) && nrow(V) == nrow(steps)) {
      V[held, ] <- NA_real_
      V[, held] <- NA_real_
    }
    fit[[key]] <- V
  }
  steps$Identified <- steps$Supported & !held
  if (any(held)) {
    for (col in intersect(c("Estimate", "ModelSE", "SandwichSE", "TransitionSE"), names(steps)))
      steps[[col]][held] <- NA_real_
  }
  fit$steps <- steps
  audit$version <- 2L
  fit$step_support_audit <- audit
  fit
}

.mfrm_step_basis <- function(enc, layout) {
  if (isTRUE(enc$has_custom_step_map)) return(enc$custom_step_B)
  K <- enc$n_cat - 1L
  B <- matrix(0, enc$n_step_groups * K, layout$step_len)
  offset <- 0L
  for (g in seq_len(enc$n_step_groups)) {
    a <- enc$step_cat_min[g]
    b <- enc$step_cat_max[g]
    q <- b - a - 1L
    if (q > 0L) {
      B[cbind((g - 1L) * K + a + seq_len(q), offset + seq_len(q))] <- 1
      B[(g - 1L) * K + b, offset + seq_len(q)] <- -1
      offset <- offset + q
    }
  }
  B
}

.mfrm_observation_basis <- function(e) {
  facet_values <- lapply(.mfrm_order_radix(e$base_facets), function(f)
    e$facet_levels[[f]][e$facet_mat0[, f] + 1L])
  d <- c(list(e$person_levels[e$person0 + 1L]), facet_values,
    list(e$score0, e$weight, e$step_cat_min[e$step_group0 + 1L],
         e$step_cat_max[e$step_group0 + 1L]))
  order_rows <- do.call(.mfrm_order_radix, d)
  lapply(d, function(column) unname(column[order_rows]))
}

.mfrm_same_likelihood_basis <- function(a, b) {
  if (!identical(a$method, b$method) || !a$method %in% c("MML", "CML")) return(FALSE)
  ea <- a$encoding; eb <- b$encoding
  if (!setequal(ea$base_facets, eb$base_facets) ||
      !identical(ea$rating_levels, eb$rating_levels) || !identical(ea$rating_min, eb$rating_min) || !identical(ea$rating_max, eb$rating_max)) return(FALSE)
  if (!identical(a$control$xtreme, b$control$xtreme) ||
      !identical(.mfrm_observation_basis(ea), .mfrm_observation_basis(eb))) return(FALSE)
  p_anc_map <- function(e) {
    if (!length(e$person_anchor) || !any(is.finite(e$person_anchor))) return(numeric(0))
    idx <- which(is.finite(e$person_anchor))
    stats::setNames(as.double(e$person_anchor[idx]), e$person_levels[idx])[.mfrm_sort_radix(e$person_levels[idx])]
  }
  if (!identical(p_anc_map(ea), p_anc_map(eb))) return(FALSE)
  qa <- a$quadrature_check
  qb <- b$quadrature_check
  if (a$method == "MML" && isTRUE(qa$stable) && isTRUE(qb$stable) &&
      !is.null(qa$initial_order) && !is.null(qb$initial_order)) {
    # Automatic refinement can select different final orders on the same data.
    return(identical(qa$initial_order, qb$initial_order))
  }
  controls <- c("quad_points", "adaptive_quad")
  identical(a$control[controls], b$control[controls])
}

# Matching the observations by label includes both coordinates of observed
# step-formula cells and the category bounds. Do this once per fit in a chain.
.mfrm_same_observations <- function(a, b, likelihood_checked = FALSE) {
  if (!likelihood_checked && !.mfrm_same_likelihood_basis(a, b)) return(FALSE)
  ea <- a$encoding; eb <- b$encoding
  if (!identical(ea$facet_signs[seq_along(ea$base_facets)],
                 eb$facet_signs[match(ea$base_facets, eb$base_facets)])) return(FALSE)
  if (!all(c(a$model, b$model) %in% c("RSM", "PCM"))) {
    if (!identical(ea$pop_col_names, eb$pop_col_names)) return(FALSE)
    if (ncol(ea$pop_X_mat)) {
      ix <- match(ea$person_levels, eb$person_levels)
      if (!identical(as.vector(ea$pop_X_mat), as.vector(eb$pop_X_mat[ix, , drop = FALSE]))) return(FALSE)
    }
  }
  if (ea$model_code == 1L && eb$model_code == 1L &&
      (!identical(ea$step_facet, eb$step_facet) ||
       !setequal(names(ea$step_design$cells), names(eb$step_design$cells)))) return(FALSE)
  if (a$method == "MML" && ea$pop_mode == 0L && eb$pop_mode == 0L && !identical(ea$fixed_sigma, eb$fixed_sigma)) return(FALSE)
  if (ea$n_slope_facets > 0L && eb$n_slope_facets > 0L && ea$slope_formula != eb$slope_formula) return(FALSE)
  TRUE
}

.mfrm_mean_space_contained <- function(sub, sup) {
  if (sub$method != "MML") return(TRUE)
  a <- sub$encoding
  b <- sup$encoding
  X <- a$pop_X_mat
  if (!ncol(X)) return(TRUE)
  if (!ncol(b$pop_X_mat)) return(FALSE)
  Y <- b$pop_X_mat[match(a$person_levels, b$person_levels), , drop = FALSE]
  if (anyNA(Y)) return(FALSE)
  qr(cbind(Y, X))$rank == qr(Y)$rank
}

.mfrm_prediction_gradient <- function(fit, newdata, ev, theta, base_eta, sg0, alpha, type, facet_data, pop_X_new = NULL) {
  enc <- fit$encoding; lay <- fit$xi_layout
  n <- length(theta); K <- enc$n_cat - 1L
  alpha <- alpha %||% rep(1, n)
  full <- enc$slope_formula == 0L
  G <- matrix(0, n, length(fit$xi))
  indices <- lapply(seq_along(enc$facets), function(f) {
    if (is.null(newdata)) return(enc$facet_mat0[, f] + 1L)
    if (f <= length(enc$base_facets)) return(match(as.character(newdata[[enc$facets[f]]]), enc$facet_levels[[f]]))
    im <- enc$interaction_meta[[enc$facets[f]]]
    ia <- match(im$facet_a, enc$base_facets); ib <- match(im$facet_b, enc$base_facets)
    (match(as.character(newdata[[im$facet_a]]), enc$facet_levels[[ia]]) - 1L) * enc$facet_n_levels[ib] +
      match(as.character(newdata[[im$facet_b]]), enc$facet_levels[[ib]])
  })
  # For reported grade h(k), the derivative in the response logit is
  # Cov(h(k), k). Step derivatives use the same centered grade probabilities.
  response_derivative <- ev$variance
  if (type != "link") {
    grades <- 0:K
    mu <- ev$expected - enc$rating_min
    if (!is.null(enc$rating_levels)) {
      grades <- enc$rating_levels - enc$rating_levels[1L]
      mu <- as.vector(ev$probs %*% grades)
    }
    centered <- sweep(matrix(rep(grades, each = n), n, K + 1L), 1L, mu, "-")
    weighted <- ev$probs * centered
    if (!is.null(enc$rating_levels)) response_derivative <- as.vector(weighted %*% (0:K))
  }
  multiplier <- if (type == "link") rep(1, n) else response_derivative * if (full) alpha else 1
  for (f in which(lay$facet_len > 0L)) {
    B <- .mfrm_facet_basis(enc, f)[indices[[f]], , drop = FALSE]
    if (anyNA(indices[[f]])) {
      fnm <- enc$facets[f]; em <- enc$explanatory_meta[[fnm]]
      ii <- which(is.na(indices[[f]]))
      B[ii, ] <- .mfrm_facet_predict_matrix(em, facet_data, fnm, as.character(newdata[[fnm]][ii]))
    }
    G[, lay$facet_start[f] + seq_len(lay$facet_len[f])] <- B * (enc$facet_signs[f] * multiplier)
  }
  if (!is.null(pop_X_new) && ncol(pop_X_new) > 0L && ncol(G) >= lay$n_xi + ncol(pop_X_new)) {
    pop_mult <- if (type == "link") rep(1, n) else alpha * response_derivative
    G[, lay$n_xi + seq_len(ncol(pop_X_new))] <- pop_X_new * pop_mult
  }
  if (type == "link") return(G)
  step_B <- .mfrm_step_basis(enc, lay)
  if (lay$step_len > 0L) {
    for (g in unique(sg0 + 1L)) {
      ii <- which(sg0 + 1L == g)
      tail_cov <- vapply(seq_len(K), function(j) rowSums(weighted[ii, (j + 1L):(K + 1L), drop = FALSE]), numeric(length(ii)))
      tail_cov <- matrix(tail_cov, nrow = length(ii), ncol = K)
      G[ii, lay$step_start + seq_len(lay$step_len)] <-
        -(tail_cov %*% step_B[(g - 1L) * K + seq_len(K), , drop = FALSE]) * if (full) alpha[ii] else 1
    }
  }
  if (lay$slope_len > 0L) {
    slope_derivative <- if (full) {
      cumulative <- fit$step_cumulative[sg0 + 1L, , drop = FALSE]
      cumulative[!is.finite(cumulative)] <- 0
      alpha * ((theta + base_eta) * response_derivative - rowSums(weighted * cumulative))
    } else alpha * theta * response_derivative
    for (s in which(enc$slope_q > 0L)) {
      f <- enc$slope_facets0[s] + 1L
      if (anyNA(indices[[f]])) stop("Prediction SE requires known slope-facet levels.", call. = FALSE)
      G[, lay$slope_offset[s] + seq_len(enc$slope_q[s])] <- enc$slope_B[[s]][indices[[f]], , drop = FALSE] * slope_derivative
    }
  }
  G
}

.mfrm_structural_contrasts <- function(fit, boundary_only = FALSE) {
  enc <- fit$encoding; lay <- fit$xi_layout
  use_facets <- !isTRUE(fit$control$facet_l2_pen > 0)
  int_pen <- isTRUE(fit$control$interaction_l2_pen > 0) && use_facets
  active_f <- if (use_facets) {
    ff <- which(lay$facet_len > 0L)
    if (int_pen && length(enc$facet_is_interaction) == length(enc$facets)) {
      ff <- ff[enc$facet_is_interaction[ff] == 0L]
    }
    ff
  } else integer(0)
  f_cols <- if (length(active_f)) sum(lay$facet_len[active_f]) else 0L
  s_cols <- lay$step_len
  pop_mat <- if (identical(fit$method, "MML") && identical(enc$pop_mode, 1L) && ncol(enc$pop_X_mat) > 0L) {
    pm <- enc$pop_X_mat[enc$person0 + 1L, , drop = FALSE]
    if (length(enc$person_anchor)) {
      pm[is.finite(enc$person_anchor[enc$person0 + 1L]), ] <- 0
    }
    pm
  } else if (identical(fit$method, "JML") && use_facets) {
    matrix(1.0, enc$n_obs, 1L)
  } else {
    matrix(0.0, enc$n_obs, 0L)
  }
  if (identical(fit$model, "GPCM") && identical(enc$slope_formula, 1L) && ncol(pop_mat) > 0L) {
    pop_mat <- pop_mat * fit$alpha_obs
  }
  q <- f_cols + s_cols + ncol(pop_mat)
  step_cols <- f_cols + seq_len(s_cols)
  if (!q) return(list(contrasts = matrix(0, 0L, 0L), step_cols = step_cols))
  K <- enc$n_cat - 1L
  B <- matrix(0.0, enc$n_obs, q)
  col_pos <- 0L
  for (f in active_f) {
    lf <- lay$facet_len[f]
    B[, col_pos + seq_len(lf)] <- enc$facet_signs[f] * .mfrm_facet_basis(enc, f)[enc$facet_mat0[, f] + 1L, , drop = FALSE]
    col_pos <- col_pos + lf
  }
  if (ncol(pop_mat) > 0L) {
    B[, f_cols + s_cols + seq_len(ncol(pop_mat))] <- pop_mat
  }
  SB <- .mfrm_step_basis(enc, lay)
  # Adjusted extreme scores contribute to the generalized JML objective only
  # when xtreme is positive. Hold abilities fixed on this sufficient-test path.
  w_pos <- if (identical(fit$method, "JML") && identical(fit$model, "GPCM") && !isTRUE(fit$control$xtreme > 0))
    which(.mfrm_jml_calibration_rows(fit)) else which(enc$weight > 0)
  if (!length(w_pos)) return(list(contrasts = matrix(0, 0L, q), step_cols = step_cols))
  dedup_idx <- w_pos[!duplicated(cbind(B[w_pos, , drop = FALSE], enc$step_group0[w_pos], enc$score0[w_pos]))]
  B_u <- B[dedup_idx, , drop = FALSE]
  sg_u <- enc$step_group0[dedup_idx] + 1L
  sc_u <- enc$score0[dedup_idx]
  cmin_u <- enc$step_cat_min[sg_u]
  cmax_u <- enc$step_cat_max[sg_u]
  # After deduplication each design row and step group has at most K+1
  # responses. With full support, each comparison also occurs in reverse,
  # so no feasible direction can improve even one of them strictly.
  if (boundary_only && identical(fit$method, "MML") && K > 0L &&
      length(sc_u) %% (K + 1L) == 0L && all(cmin_u == 0L & cmax_u == K) &&
      all(sc_u >= 0L & sc_u <= K) && all(is.finite(B_u)) &&
      sum(!duplicated(cbind(B_u, sg_u))) == length(sc_u) / (K + 1L))
    return(NULL)
  cum_list <- if (s_cols > 0L) {
    lapply(seq_len(enc$n_step_groups), function(g) {
      rbind(0, matrix(apply(SB[(g - 1L) * K + seq_len(K), , drop = FALSE], 2L, cumsum), K, s_cols))
    })
  } else NULL
  D <- lapply(0:K, function(k) {
    ii <- which(k >= cmin_u & k <= cmax_u & k != sc_u)
    if (!length(ii)) return(matrix(0.0, 0L, q))
    z <- B_u[ii, , drop = FALSE] * (sc_u[ii] - k)
    if (s_cols > 0L) for (g in unique(sg_u[ii])) {
      jj <- which(sg_u[ii] == g)
      cum <- cum_list[[g]]
      z[jj, f_cols + seq_len(s_cols)] <- sweep(-cum[sc_u[ii[jj]] + 1L, , drop = FALSE], 2L, cum[k + 1L, ], "+")
    }
    z
  })
  list(contrasts = unique(do.call(rbind, D)), step_cols = step_cols)
}

.mfrm_structural_boundary <- function(fit) {
  gm_jml <- identical(fit$method, "JML") && identical(fit$model, "GPCM")
  version <- if (gm_jml) 5L else 2L
  if (!is.null(fit$error) && nzchar(fit$error))
    return(list(detected = FALSE, status = "information_unavailable", audit_version = if (gm_jml) version else 3L))
  if (.mfrm_ordinary_jml(fit)) return(.mfrm_jml_boundary(fit))
  if (identical(fit$method, "CML")) {
    audit <- .mfrm_cml_boundary(fit)
    if (isTRUE(audit$detected))
      audit["category_bounds"] <- list(.mfrm_cml_category_bounds(fit$encoding))
    return(audit)
  }
  result <- list(detected = FALSE, status = "not_applicable", audit_version = version)
  if (gm_jml) {
    enc <- fit$encoding
    result$status <- "information_unavailable"
    if (is.null(enc$n_person) || is.null(enc$n_obs) || length(enc$score0) != enc$n_obs ||
        length(enc$person0) != enc$n_obs || length(enc$weight) != enc$n_obs ||
        length(fit$person$ExtremeFlag) != enc$n_person ||
        anyNA(fit$person$ExtremeFlag) || is.null(fit$control$xtreme)) return(result)
    adjusted <- fit$control$xtreme > 0 && any(fit$person$ExtremeFlag != 0L)
    # A positive full-predictor slope preserves every observed-versus-alternative
    # inequality. Let each active ability move, keeping discrimination fixed.
    if (!adjusted && !isTRUE(fit$control$facet_l2_pen > 0) &&
        !isTRUE(fit$control$interaction_l2_pen > 0) &&
        (identical(enc$slope_formula, 0L) || isTRUE(fit$xi_layout$slope_len == 0L))) {
      audit <- .mfrm_jml_boundary(fit)
      # A flat direction with slopes fixed remains flat with free slopes.
      # Failure to find one is only a sufficient check for a boundary.
      audit$audit_version <- version
      audit$status <- switch(audit$status,
        finite_identified = "not_detected_sufficient_test",
        no_identifying_ratings = "information_unavailable",
        audit$status)
      return(audit)
    }
    result$status <- "not_detected_sufficient_test"
  }
  if (!fit$method %in% c("MML", "JML") || !fit$model %in% c("RSM", "PCM", "GPCM")) return(result)
  audit <- .mfrm_structural_contrasts(fit, boundary_only = TRUE)
  if (is.null(audit)) {
    result$status <- "not_detected_sufficient_test"
    return(result)
  }
  D <- audit$contrasts
  q <- ncol(D)
  if (!nrow(D)) return(result)
  fit_lp <- lpSolve::lp("max", c(colSums(D), -colSums(D)), rbind(cbind(D, -D), diag(2L * q)),
                        c(rep(">=", nrow(D)), rep("<=", 2L * q)), c(rep(0, nrow(D)), rep(1, 2L * q)))
  result$status <- "not_detected_sufficient_test"
  if (fit_lp$status != 0L) {
    result$status <- "solver_unavailable"
  } else {
    direction <- fit_lp$solution[seq_len(q)] - fit_lp$solution[q + seq_len(q)]
    contrasts <- drop(D %*% direction)
    if (min(contrasts) >= -1e-8 && max(contrasts) > 1e-6 && sum(contrasts) > 1e-6) {
      result <- list(detected = TRUE, status = "no_finite_structural_mle", direction = direction,
                     min_contrast = min(contrasts), max_contrast = max(contrasts), audit_version = version)
    }
  }
  result
}
