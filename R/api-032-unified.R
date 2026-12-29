# ==============================================================================
# Unified 0.3.2 Fast Bias (RajuSA-Welch), Parallel Split DFF, Affine LRT,
# Unified Interrater Agreement, & Adapter Methods
# ==============================================================================

# Extract C++ encoding + parameter state from the standardized calibration
.mfrm_fit_state <- function(fit, data_override = NULL, group = NULL) {
    .mfrm_validate_fit(fit)
    enc <- fit$encoding
    if (!is.null(data_override))
        enc$retained_data <- .mfrm_diagnostic_data(enc, data_override, group)
    th <- fit$person$Estimate
    # A fixed person can contribute to calibration even if every diagnostic
    # variance is too small to contribute to ObsCount.
    excl <- if (.mfrm_ordinary_jml(fit)) !.mfrm_jml_informative_persons(fit) else
        (fit$person$ObsCount <= 0) | (identical(fit$method, "JML") & fit$person$ExtremeFlag != 0L & !is.finite(th))
    beta_list <- lapply(seq_along(enc$facets), function(f) {
        fnm <- enc$facets[f]
        if (fnm %in% enc$base_facets) {
            sub <- fit$facets[fit$facets$Facet == fnm, ]
            sub$Estimate[match(enc$facet_levels[[f]], sub$Level)]
        }
        else {
            sub <- fit$interactions[fit$interactions$Interaction == fnm, ]
            sub$Estimate
        }
    })
    return(list(enc = enc, theta = as.double(th), theta_exclude = as.logical(excl), beta_list = beta_list,
        step_cum = fit$step_cumulative, alpha = fit$alpha_obs))
}

.mfrm_bias_direction <- function(sign) {
  ifelse(sign < 0, "Lower expected ratings", "Higher expected ratings")
}

.mfrm_adjustment_note <- function(table) {
  if (any(table$CrossedExpected %in% TRUE))
    "Endpoint correction crossed the expected score. Check observed and adjusted totals before interpreting the shift or related contrasts."
}

.mfrm_local_cell_details <- function(cl, fit, endpoint_adjustment = "fixed") {
  enc <- fit$encoding
  unused <- .mfrm_step_support_audit(fit)$unobserved_by_group
  cats <- function(x) paste(.mfrm_rating_values(enc)[x + 1L], collapse = ", ")
  ladders <- vapply(seq_along(unused), function(g) {
    if (!length(unused[[g]])) return("")
    paste0(enc$step_owners[g], " [", cats(unused[[g]]), "]")
  }, character(1))
  # Compare the correction with the model target on the scale used by the solver.
  observed <- cl$obs_score
  expected <- cl$exp_score
  span <- cl$max_score - cl$min_score
  if (!is.null(enc$rating_levels)) {
    observed <- cl$obs_index
    expected <- cl$exp_index
    span <- cl$index_span
  }
  gap <- observed - expected
  corrected <- cl$adjusted_score - expected
  tol <- 8 * .Machine$double.eps * pmax(abs(observed), abs(expected), abs(cl$adjusted_score), span)
  crossed <- cl$adjustment != 0 & abs(gap) > tol & abs(corrected) > tol & sign(gap) != sign(corrected)
  crossed[!is.finite(cl$bias_est)] <- NA
  out <- data.frame(
    ActiveRows = cl$raw_obs_n, Endpoint = cl$endpoint,
    MinActiveWeight = cl$min_weight,
    MinPossibleScore = cl$min_score, MaxPossibleScore = cl$max_score,
    ScoreAdjustment = cl$adjustment, AdjustedScore = cl$adjusted_score,
    AdjustmentRule = if (endpoint_adjustment == "facets") "half_minimum_cell_weight" else "fixed_weighted_score_points",
    CrossedExpected = crossed,
    UnusedCellCategories = vapply(cl$unused, cats, character(1)),
    UnusedLadderCategories = vapply(cl$groups, function(g) {
      labels <- ladders[g + 1L]
      paste(labels[nzchar(labels)], collapse = "; ")
    }, character(1)),
    CellStatus = cl$status, stringsAsFactors = FALSE
  )
  if (!is.null(enc$rating_levels)) {
    out$ObservedIndexSum <- observed
    out$ExpectedIndexSum <- expected
    out$IndexAdjustment <- cl$adjustment
    out$AdjustedIndexSum <- cl$adjusted_score
    step <- .mfrm_grade_step(enc$rating_levels)
    out$ScoreAdjustment <- ifelse(cl$adjustment == 0, 0, step * cl$adjustment)
    out$AdjustedScore <- cl$obs_score + out$ScoreAdjustment
  }
  out
}

.mfrm_screen_bias <- function(table, readiness, columns) {
  table <- .mfrm_screen_table(table, readiness, c(columns, "df", "dfUnrounded"))
  fields <- intersect(c("CellStatus", "CellStatus1", "CellStatus2", "ReferenceCellStatus", "FocalCellStatus"), names(table))
  for (nm in fields) {
    reason <- table[[nm]]
    failed <- reason != "converged"
    previous <- table$InferenceReason
    previous[previous == "test_statistic_unavailable"] <- ""
    if (nm != fields[1L]) failed <- failed & reason != table[[fields[1L]]]
    table$InferenceStatus[failed] <- "review_required"
    table$InferenceReason[failed] <- ifelse(nzchar(previous[failed]),
      paste(previous[failed], reason[failed], sep = "; "), reason[failed])
  }
  table
}

.mfrm_local_margin95 <- function(se, df) {
  margin <- rep(NA_real_, length(se))
  ok <- is.finite(se) & se > 0 & is.finite(df) & df > 0
  margin[ok] <- stats::qt(0.975, df[ok]) * se[ok]
  margin
}

.mfrm_local_results <- function(table, readiness, estimate, se, columns, p_adjust = NULL) {
  table <- .mfrm_screen_bias(table, readiness, columns)
  missing_df <- table$InferenceReason == "test_statistic_unavailable" &
    (!is.finite(table$df) | table$df <= 0)
  table$InferenceReason[missing_df] <- "insufficient_degrees_of_freedom"
  margin <- .mfrm_local_margin95(table[[se]], table$df)
  table$Lower95 <- table[[estimate]] - margin
  table$Upper95 <- table[[estimate]] + margin
  if (!is.null(p_adjust)) {
    # Each call covers one facet pair and one family (cells or contrasts).
    table$NTested <- sum(is.finite(table$pValue))
    table$pAdj <- stats::p.adjust(table$pValue, method = p_adjust)
  }
  table
}

.mfrm_estimate_bias_cpp <- function(fit,
                                    facet_a = NULL,
                                    facet_b = NULL,
                                    interaction_facets = NULL,
                                    method = c("local", "joint"),
                                    df_method = c("facets", "classical"),
                                    p_adjust = "holm",
                                    endpoint_adjustment = c("fixed", "facets")) {
  method <- match.arg(method)
  endpoint_adjustment <- match.arg(endpoint_adjustment)
  if (method == "joint" && endpoint_adjustment != "fixed")
    stop("endpoint_adjustment applies only to local bias estimates.", call. = FALSE)
  df_method <- match.arg(df_method)
  p_adjust <- match.arg(p_adjust, stats::p.adjust.methods)
  st <- .mfrm_fit_state(fit)
  enc <- st$enc
  base_f <- enc$base_facets

  if (identical(interaction_facets, "all") || (is.null(interaction_facets) && is.null(facet_a) && is.null(facet_b))) {
    if (length(base_f) < 2L) {
      stop("At least two non-person facets are required for `interaction_facets = 'all'`.", call. = FALSE)
    }
    cmb <- utils::combn(seq_along(base_f), 2L)
    pair_fa <- as.integer(match(base_f[cmb[1L, ]], enc$facets) - 1L)
    pair_fb <- as.integer(match(base_f[cmb[2L, ]], enc$facets) - 1L)
  } else {
    if (is.null(interaction_facets)) interaction_facets <- c(facet_a, facet_b)
    interaction_facets <- as.character(interaction_facets)
    if (length(interaction_facets) != 2L || anyDuplicated(interaction_facets) || any(!interaction_facets %in% base_f)) {
      stop("`interaction_facets` must name two distinct facets in `facets` (or `'all'`).", call. = FALSE)
    }
    pair_fa <- as.integer(match(interaction_facets[1L], enc$facets) - 1L)
    pair_fb <- as.integer(match(interaction_facets[2L], enc$facets) - 1L)
  }

  if (identical(method, "joint")) {
    if (length(pair_fa) != 1L) {
      stop("`method = 'joint'` requires a single 2-way facet pair.", call. = FALSE)
    }
    pair_nms <- enc$facets[c(pair_fa + 1L, pair_fb + 1L)]
    if (!is.null(fit$facets$MLEEstimate))
      stop("Joint bias refits require the original, unshrunk calibration.", call. = FALSE)
    m_base <- fit
    enc_int <- .mfrm_add_interaction(enc, pair_nms)
    fit$control$compute_diagnostics <- TRUE
    m_int <- .mfrm_refit_encoded(fit, enc_int)
    if (identical(.mfrm_record_reason(fit), "local_dependence"))
      m_int <- .mfrm_store_person_review(m_int)
    source_label <- if (length(enc$interaction_meta)) "Source" else "Additive"
    comparison <- .mfrm_compare_fits(list(m_base, m_int), c(source_label, "Joint"), nested = TRUE)
    readiness <- .mfrm_test_readiness(fit, .mfrm_readiness(m_int))
    if (!.mfrm_readiness(m_base)$ready) {
      readiness$ready <- FALSE
      readiness$status <- "review_required"
      readiness$reason_codes <- unique(c(readiness$reason_codes, "source_calibration_not_ready"))
    }
    tb <- m_int$interactions
    tb <- tb[tb$FacetA == pair_nms[1L] & tb$FacetB == pair_nms[2L], , drop = FALSE]
    rownames(tb) <- NULL
    # Cell-level effective (non-extreme or anchored) distinct person support
    fa_col <- pair_fa + 1L
    fb_col <- pair_fb + 1L
    pos_w <- which(is.finite(enc$weight) & enc$weight > 0)
    is_anc_p <- if (length(enc$person_anchor) == enc$n_person) is.finite(enc$person_anchor) else rep(FALSE, enc$n_person)
    p_ext <- if (length(fit$person$ExtremeFlag) == enc$n_person) fit$person$ExtremeFlag else rep(0L, enc$n_person)
    p_eff <- (p_ext == 0L) | is_anc_p
    eff_cnt <- vapply(seq_len(nrow(tb)), function(r) {
      ia <- match(tb$LevelA[r], enc$facet_levels[[fa_col]]) - 1L
      ib <- match(tb$LevelB[r], enc$facet_levels[[fb_col]]) - 1L
      if (is.na(ia) || is.na(ib)) return(0L)
      idx <- pos_w[enc$facet_mat0[pos_w, fa_col] == ia & enc$facet_mat0[pos_w, fb_col] == ib]
      if (!length(idx)) return(0L)
      ps <- unique(enc$person0[idx] + 1L)
      as.integer(sum(p_eff[ps]))
    }, integer(1))
    tb$EffectivePersons <- eff_cnt
    tb$LowSupport <- eff_cnt < 15L
    tb <- .mfrm_screen_table(tb, readiness, c("ModelSE", "SandwichSE", "z", "pValue"))
    tb$TargetSign <- enc$facet_signs[match(tb$FacetA, enc$facets)]
    tb$PositiveDirection <- .mfrm_bias_direction(tb$TargetSign)
    tb$pAdj <- stats::p.adjust(tb$pValue, method = p_adjust)
    lrt_df <- NULL
    if (!is.null(comparison$lrt)) {
      lr <- comparison$lrt[1L, ]
      lrt_df <- data.frame(Interaction = paste(pair_nms, collapse = ":"),
        LogLikAdditive = m_base$loglik, LogLikJoint = m_int$loglik,
        ChiSq = lr$ChiSq, df = lr$df, pValue = lr$pValue)
    }
    return(structure(
      list(
        method = "joint",
        df_method = "wald_normal",
        p_adjust = p_adjust,
        sign_note = "A positive interaction shifts expected ratings down for TargetSign -1 (stricter/harder) and up for +1, holding the fitted main effects fixed.",
        table = tb,
        pairwise = data.frame(),
        lrt = lrt_df,
        joint_fit = m_int,
        readiness = readiness,
        comparison_basis = comparison$comparison_basis
      ),
      class = c("mfrm_bias", "mfrm_bundle")
    ))
  }

  use_facets_df <- identical(df_method, "facets")
  # This is a local copy. Do not change the saved calibration or its inline table.
  enc$facets_endpoint <- endpoint_adjustment == "facets"
  cpp_out <- mfrm_cpp_fast_bias_pairwise(
    enc, st$theta, st$theta_exclude, st$beta_list, st$step_cum,
    pair_fa, pair_fb, use_facets_df, st$alpha
  )

  readiness <- .mfrm_test_readiness(fit)
  cell_dfs <- vector("list", length(pair_fa))
  pair_dfs <- vector("list", length(pair_fa))
  for (pr in seq_along(pair_fa)) {
    fa <- pair_fa[pr] + 1L
    fb <- pair_fb[pr] + 1L
    fa_nm <- enc$facets[fa]
    fb_nm <- enc$facets[fb]
    lvs_a <- enc$facet_levels[[fa]]
    lvs_b <- enc$facet_levels[[fb]]

    cl <- cpp_out$cells[[pr]]
    if (length(cl$level_a) > 0L) {
      p_cell <- 2.0 * stats::pt(-abs(cl$t_stat), df = cl$df)
      cells <- data.frame(
        Pair = paste0(fa_nm, ":", fb_nm),
        FacetA = fa_nm,
        LevelA = lvs_a[cl$level_a + 1L],
        TargetSign = enc$facet_signs[fa],
        PositiveDirection = .mfrm_bias_direction(enc$facet_signs[fa]),
        FacetB = fb_nm,
        LevelB = lvs_b[cl$level_b + 1L],
        ObsCount = cl$obs_count,
        ObsScore = cl$obs_score,
        ExpScore = cl$exp_score,
        ObsExpAvg = (cl$obs_score - cl$exp_score) / cl$obs_count,
        BaseMeasure = cl$base_measure,
        TargetMeasure = cl$target_measure,
        .mfrm_local_cell_details(cl, fit, endpoint_adjustment),
        BiasSize = cl$bias_est,
        BiasSE = cl$bias_se,
        t = cl$t_stat,
        df = cl$df,
        pValue = p_cell,
        stringsAsFactors = FALSE
      )
      cell_dfs[[pr]] <- .mfrm_local_results(cells, readiness, "BiasSize", "BiasSE",
        c("BiasSE", "t", "pValue"), p_adjust)
    }

    ct <- cpp_out$contrasts[[pr]]
    if (length(ct$level_a) > 0L) {
      p_con <- ifelse(
        is.finite(ct$t_stat) & is.finite(ct$df) & ct$df > 0,
        2.0 * stats::pt(-abs(ct$t_stat), df = ct$df),
        NA_real_
      )
      pairs <- data.frame(
        Pair = paste0(fa_nm, ":", fb_nm),
        TargetFacet = fa_nm,
        TargetLevel = lvs_a[ct$level_a + 1L],
        TargetSign = enc$facet_signs[fa],
        PositiveDirection = .mfrm_bias_direction(enc$facet_signs[fa]),
        ContextFacet = fb_nm,
        Context1 = lvs_b[ct$level_b1 + 1L],
        Context2 = lvs_b[ct$level_b2 + 1L],
        CellStatus1 = cl$status[ct$cell1 + 1L],
        CellStatus2 = cl$status[ct$cell2 + 1L],
        CrossedExpected1 = cells$CrossedExpected[ct$cell1 + 1L],
        CrossedExpected2 = cells$CrossedExpected[ct$cell2 + 1L],
        CrossedExpected = (cells$CrossedExpected[ct$cell1 + 1L] | cells$CrossedExpected[ct$cell2 + 1L]),
        ScoreAdjustment1 = cells$ScoreAdjustment[ct$cell1 + 1L],
        ScoreAdjustment2 = cells$ScoreAdjustment[ct$cell2 + 1L],
        ActiveRows1 = cl$raw_obs_n[ct$cell1 + 1L],
        ActiveRows2 = cl$raw_obs_n[ct$cell2 + 1L],
        Measure1 = ct$target_1,
        SE1 = ct$se_1,
        Obs1 = ct$n_1,
        Measure2 = ct$target_2,
        SE2 = ct$se_2,
        Obs2 = ct$n_2,
        Contrast = ct$contrast,
        ContrastSE = ct$contrast_se,
        t = ct$t_stat,
        df = ct$df,
        dfUnrounded = ct$df_unrounded,
        TestType = if (use_facets_df) "RajuSA-Welch (FACETS 4.5.3)" else "Welch-Satterthwaite",
        pValue = p_con,
        stringsAsFactors = FALSE
      )
      if (!is.null(enc$rating_levels)) {
        pairs$IndexAdjustment1 <- cl$adjustment[ct$cell1 + 1L]
        pairs$IndexAdjustment2 <- cl$adjustment[ct$cell2 + 1L]
      }
      pair_dfs[[pr]] <- .mfrm_local_results(pairs, readiness, "Contrast", "ContrastSE",
        c("SE1", "SE2", "ContrastSE", "t", "pValue"), p_adjust)
    }
  }

  cells_all <- do.call(rbind, cell_dfs)
  if (is.null(cells_all)) cells_all <- data.frame()
  rownames(cells_all) <- NULL

  pairs_all <- do.call(rbind, pair_dfs)
  if (is.null(pairs_all)) pairs_all <- data.frame()
  rownames(pairs_all) <- NULL

  sum_df <- if (nrow(cells_all) > 0L) {
    do.call(rbind, lapply(split(cells_all, cells_all$Pair), function(d) {
      finite <- d$BiasSize[is.finite(d$BiasSize)]
      data.frame(
        Pair = d$Pair[1L],
        Cells = nrow(d),
        EstimatedCells = length(finite),
        MaxAbsBias = if (length(finite)) max(abs(finite)) else NA_real_,
        RMSBias = if (length(finite)) sqrt(mean(finite^2)) else NA_real_,
        FlaggedCells = if (all(is.na(d$pAdj))) NA_integer_ else sum(d$pAdj < 0.05, na.rm = TRUE),
        UnavailableCells = sum(is.na(d$pAdj)),
        stringsAsFactors = FALSE
      )
    }))
  } else {
    data.frame()
  }
  rownames(sum_df) <- NULL

  structure(
    list(
      method = "local",
      endpoint_adjustment = endpoint_adjustment,
      p_adjust = p_adjust,
      df_method = if (use_facets_df) "facets" else "classical",
      test_label = if (use_facets_df) "RajuSA-Welch (FACETS 4.5.3 df convention)" else "Classical Welch-Satterthwaite",
      sign_note = paste0("ObsExpAvg is observed minus expected in rubric points. A positive BiasSize shifts expected ratings down for TargetSign -1 (stricter/harder) and up for +1. Pairwise Contrast = Measure1 (Context1) - Measure2 (Context2) on the target scale.",
        if (!is.null(enc$rating_levels)) " Endpoint corrections and CrossedExpected use category indices. With unequally spaced grades the raw difference can have a different sign. See IndexAdjustment."),
      table = cells_all,
      pairwise = pairs_all,
      summary = sum_df,
      readiness = readiness
    ),
    class = c("mfrm_bias", "mfrm_bundle")
  )
}

# In the cumulative logit, each observed category is an interval between
# two cuts. A recession direction can only move the lower cut down and
# the upper cut up relative to X beta. A strict improvement in even one
# finite endpoint rules out a finite MLE (including quasi-separation).
.mfrm_logit_boundary <- function(X, y, cuts) {
  if (qr(cbind(1, X))$rank < ncol(X) + 1L) return("logistic_rank_deficient")
  basis <- diag(cuts)
  hi <- y <= cuts
  lo <- y > 1L
  D <- unique(rbind(cbind(basis[y[hi], , drop = FALSE], -X[hi, , drop = FALSE]),
                    cbind(-basis[y[lo] - 1L, , drop = FALSE], X[lo, , drop = FALSE])))
  # Each intermediate category occurs, so its two inequalities also
  # enforce the ordering of adjacent cuts along the direction.
  D <- sweep(D, 2L, apply(abs(D), 2L, max), "/")
  q <- ncol(D)
  gain <- colSums(D)
  lp <- lpSolve::lp("max", c(gain, -gain), rbind(cbind(D, -D), 1),
                    c(rep(">=", nrow(D)), "<="), c(rep(0, nrow(D)), 1))
  if (lp$status != 0L) return("logistic_boundary_unresolved")
  margin <- drop(D %*% (lp$solution[seq_len(q)] - lp$solution[q + seq_len(q)]))
  if (any(!is.finite(margin)) || min(margin) < -1e-7) return("logistic_boundary_unresolved")
  if (max(margin) > 1e-7) "logistic_separation" else ""
}

# Match each person's selected rows by the multiset of fitted facet
# combinations. Encode the cells before sorting so that labels, repeated
# cells and permutations of rows cannot create spurious matches.
.mfrm_mh_strata <- function(enc, rows) {
  person <- enc$person0[rows]
  person <- match(person, unique(person))
  cells <- enc$facet_mat0[rows, , drop = FALSE]
  key <- do.call(paste, unname(as.list(as.data.frame(cells))))
  cell <- match(key, unique(key))
  plans <- vapply(split(cell, person), function(x) paste(sort.int(x), collapse = ","), "")
  plan <- match(plans, unique(plans))
  idx <- as.double(enc$score0[rows])
  total <- rowsum(idx, person, reorder = FALSE)[, 1L]
  # Match on model totals and compare rubric means. Normalize before
  # computing variances so a change of units cannot erase variation.
  scale <- 1
  y <- idx
  affine <- TRUE
  grades <- enc$rating_levels
  if (!is.null(grades)) {
    scale <- .mfrm_grade_step(grades)
    affine <- is.finite(scale)
    if (!affine) {
      scale <- diff(range(grades))
      y <- (grades[idx + 1L] - grades[1L]) / scale
    }
  }
  list(plan = plan[person], stratum = paste(plan, total)[person],
       y = y, scale = scale, affine = affine)
}

# Each person has one plan and one total across the selected groups.
# Count the first row for each level, group and ID, even in mixed memberships.
.mfrm_mh_persons <- function(eligibility, tbl = NULL) {
  both <- function(ref, focal) c(rbind(ref, focal))
  at <- match(eligibility$Level, tbl$Level)
  data.frame(Level = rep(eligibility$Level, each = 2L),
             Group = both(eligibility$ReferenceGroup, eligibility$FocalGroup),
             Persons = both(eligibility$PersonsRef, eligibility$PersonsFocal),
             MatchedPersons = if (is.null(tbl)) NA_integer_ else
               both(tbl$MatchedPersonsRef[at], tbl$MatchedPersonsFocal[at]),
             UsablePersons = if (is.null(tbl)) NA_integer_ else
               both(tbl$UsablePersonsRef[at], tbl$UsablePersonsFocal[at]),
             stringsAsFactors = FALSE)
}

# A fixed total T makes the second rating T - Y. Only identify a pair
# when both levels rely on that same and only shared two-rating plan.
.mfrm_mh_mirrors <- function(tbl, plan, person, group) {
  out <- rep(NA_character_, nrow(tbl))
  pairs <- split(seq_len(nrow(tbl)), tbl$OnlyPlan)
  pairs <- pairs[lengths(pairs) == 2L]
  if (!length(pairs)) return(out)
  first <- !duplicated(person)
  two <- tabulate(plan) == 2L * tabulate(plan[first], nbins = max(plan))
  mixed <- unique(plan[group != group[match(person, person)]])
  for (ij in pairs) {
    id <- tbl$OnlyPlan[ij[1L]]
    if (two[id] && !id %in% mixed) out[ij] <- tbl$Level[rev(ij)]
  }
  out
}

# Select the family before refitting. Even an excluded level can share the calibration.
.mfrm_dff_family_hold <- function(fit, method, repeated, eligibility) {
  # Split refits rebuild the encoding. A new grouping cannot restore
  # original ratings omitted before estimation.
  record <- .mfrm_record_reason(fit)
  reasons <- c(.mfrm_observation_hold(fit), if (nzchar(record)) record,
               if (identical(repeated, "withhold") && any(eligibility$RepeatedWithinPerson %in% TRUE)) "repeated_person_level",
               if (identical(method, "cml_lrt")) .mfrm_cml_selection_reason(fit))
  if (length(reasons)) paste(reasons, collapse = "; ")
}

# Fast C++ DFF analyzer: parallel warm-started MML-LRT, CML-LRT, RajuSA-Welch, MH, & Logistic
.mfrm_analyze_dff <- function(fit,
                                   facet,
                                   group,
                                   data = NULL,
                                   focal = NULL,
                                   method = c("mml_lrt", "cml_lrt", "raju_welch", "mh", "logistic"),
                                   df_method = c("facets", "classical"),
                                   min_obs = 5L,
                                   p_adjust = "holm",
                                   threads = 1L, repeated = "screen", reference = NULL,
                                   purify = FALSE, anchor_levels = NULL) {
  method <- match.arg(method)
  df_method <- match.arg(df_method)
  p_adjust <- match.arg(p_adjust, stats::p.adjust.methods)
  st <- .mfrm_fit_state(fit, data_override = data, group = group)
  enc0 <- st$enc
  orig_df <- enc0$retained_data
  if (!is.character(group) || length(group) != 1L || is.na(group) || !group %in% names(orig_df)) {
    stop("`group` column '", group, "' not found in `data`.", call. = FALSE)
  }
  if (!is.character(facet) || length(facet) != 1L || is.na(facet) || !facet %in% enc0$base_facets) {
    stop("`facet` '", facet, "' is not one of the model facets: ",
         paste(enc0$base_facets, collapse = ", "), ".", call. = FALSE)
  }

  source_readiness <- .mfrm_readiness(fit)
  f_sign <- enc0$facet_signs[match(facet, enc0$base_facets)]
  finish <- function(result) {
    if (!method %in% c("mml_lrt", "cml_lrt"))
      result$table <- .mfrm_screen_bias(result$table, source_readiness, .mfrm_dff_inference_fields)
    if (method == "mh" && isTRUE(source_readiness$ready)) {
      sc <- result$strata_counts
      reason <- result$table$InferenceReason
      reason[sc$UsableStrata == 0L] <- "no_within_stratum_variation"
      reason[sc$SharedStrata == 0L] <- "no_common_strata"
      reason[sc$SharedPlans == 0L] <- "no_common_rating_plan"
      result$table$InferenceReason <- reason
    }
    if (method == "logistic") {
      result$logistic_audit <- 1L
      failed <- nzchar(result$table$LogitReason)
      reason <- result$table$LogitReason[failed]
      if (!isTRUE(source_readiness$ready) && any(failed))
        reason <- paste(result$table$InferenceReason[failed], reason, sep = "; ")
      result$table$InferenceReason[failed] <- reason
      result$table$LogitReason <- NULL
      if (!any(nzchar(result$table$NonUniformReason))) result$table$NonUniformReason <- NULL
    }
    result$repeated <- repeated
    if (!is.null(family_hold)) result$table <- .mfrm_withhold_dff(result$table, family_hold)
    result$table$Flagged <- ifelse(is.finite(result$table$pAdj), result$table$pAdj < 0.05, NA)
    result$p_adjust <- p_adjust
    result$row_usage <- row_usage
    result$eligibility <- eligibility
    result$support <- support
    result$source_readiness <- source_readiness
    result$facet_sign <- f_sign
    result$design <- "pairwise"
    result$groups <- c(ref_lvl, foc_lvl)
    result$sign_note <- if (method == "mh") sprintf(
      "Stratified score difference in points (%s minus %s). Positive means higher scores for %s.",
      if (f_sign > 0) foc_lvl else ref_lvl, if (f_sign > 0) ref_lvl else foc_lvl,
      if (f_sign > 0) foc_lvl else ref_lvl
    ) else sprintf(
      "Contrast = Focal (%s) - Reference (%s) in logits%s.",
      foc_lvl, ref_lvl,
      if (!is.na(f_sign) && f_sign > 0) " (Sign = +1: positive = more lenient/easier for Focal)"
      else " (positive = stricter/harder for Focal, i.e., lower expected scores)"
    )
    result
  }
  if (method %in% c("mml_lrt", "cml_lrt")) {
    if (!is.null(enc0$step_design))
      stop("Split-element likelihood tests cannot preserve two-facet steps.", call. = FALSE)
    reasons <- c(
      if (!inherits(fit, "mfrm_fit") || !fit$model %in% c("RSM", "PCM")) paste0("model = '", fit$model, "'"),
      if (any(enc0$facet_noncenter != 0L)) paste0("noncenter_facet = '", paste(enc0$facets[enc0$facet_noncenter != 0L], collapse = ", "), "'"),
      if (any(enc0$facet_dummy != 0L)) "dummy_facets / interaction-only facets",
      if (length(enc0$person_anchor) || any(vapply(enc0$anchor_fixed, function(x) any(x != 0L), logical(1))) || NROW(enc0$group_anchors)) "anchors / group_anchors",
      if (length(enc0$interaction_meta) > 0L) "facet interactions",
      if (any(enc0$has_custom_facet_map != 0L)) "explanatory facet_formulas",
      if (isTRUE(enc0$has_custom_step_map)) "step_constraints",
      if (!is.null(enc0$category_support)) "category_support",
      if (.mfrm_is_penalized(fit)) "shrinkage / penalties"
    )
    if (length(reasons) > 0L) {
      stop("Split DFF likelihood tests (`method = '", method, "'`) require an unpenalized unified RSM/PCM fit without anchors, custom facet/step constraints, non-Person `noncenter_facet`, interactions, or restricted category support (active here: ",
           paste(unique(reasons), collapse = ", "),
           "). These settings cannot be dropped during refitting. Use `method = 'raju_welch'` to test DFF on the fixed calibration, or `method = 'mh'` / `method = 'logistic'` for observed-score screening.",
           call. = FALSE)
    }
    if (identical(method, "cml_lrt") && any(!is.finite(enc0$weight) | enc0$weight != 1)) {
      stop("CML requires unit observation weights for retained ratings. Use `method = 'raju_welch'` when non-unit weights are present.", call. = FALSE)
    }
  }

  g_chr <- trimws(as.character(orig_df[[group]]))
  group_labels <- g_chr
  keep <- !is.na(g_chr) & nzchar(g_chr) & is.finite(as.numeric(orig_df[[enc0$score_col]]))
  row_idx <- which(keep)
  d_work <- orig_df[keep, , drop = FALSE]
  g_chr <- g_chr[keep]
  g_lvls <- .mfrm_sort_radix(unique(g_chr))
  if (length(g_lvls) < 2L) {
    stop("Grouping column '", group, "' must have at least 2 distinct levels.", call. = FALSE)
  }
  group_label <- function(value, name) {
    if (is.null(value)) return(NULL)
    if (!is.atomic(value) || !is.null(dim(value)) || length(value) != 1L || is.na(value))
      stop("`", name, "` must be one group label.", call. = FALSE)
    value <- trimws(as.character(value))
    if (!value %in% g_lvls)
      stop("`", name, "` ('", value, "') not found in `group`.", call. = FALSE)
    value
  }
  focal <- group_label(focal, "focal")
  reference <- group_label(reference, "reference")
  multigroup <- length(g_lvls) > 2L && is.null(focal)
  if (multigroup) {
    ref_lvl <- reference %||% g_lvls[1L]
    g_order <- c(ref_lvl, setdiff(g_lvls, ref_lvl))
    return(.mfrm_dff_omnibus(
      fit = fit, enc0 = enc0, orig_df = orig_df, st = st,
      facet = facet, group = group, method = method, df_method = df_method,
      min_obs = min_obs, p_adjust = p_adjust, threads = threads,
      repeated = repeated, ref_lvl = ref_lvl, g_order = g_order,
      keep = keep, row_idx = row_idx, d_work = d_work, g_chr = g_chr,
      group_labels = group_labels, source_readiness = source_readiness, f_sign = f_sign,
      purify = purify, anchor_levels = anchor_levels
    ))
  }
  ref_lvl <- reference %||% setdiff(g_lvls, focal)[1L]
  foc_lvl <- focal %||% setdiff(g_lvls, ref_lvl)[1L]
  if (ref_lvl == foc_lvl) stop("Choose different reference and focal groups.", call. = FALSE)

  # Filter to Reference vs Focal comparison if >2 groups
  if (length(g_lvls) > 2L) {
    sub_2 <- g_chr %in% c(ref_lvl, foc_lvl)
    if (is.null(reference) || is.null(focal)) {
      omitted <- paste(setdiff(g_lvls, c(ref_lvl, foc_lvl)), collapse = ", ")
      warning(sprintf(paste0("DFF compares %s (reference) with %s (focal). ",
        "Excluded %d ratings from %d persons in other groups (%s). ",
        "Specify both reference and focal labels to select a pair."),
        ref_lvl, foc_lvl, sum(!sub_2), length(unique(d_work[[enc0$person_col]][!sub_2])), omitted),
        call. = FALSE)
    }
    row_idx <- row_idx[sub_2]
    d_work <- d_work[sub_2, , drop = FALSE]
    g_chr <- g_chr[sub_2]
  }
  usage <- rep("other_group", length(keep))
  usage[!keep] <- "missing_group"
  usage[row_idx] <- ifelse(g_chr == ref_lvl, "reference", "focal")
  row_usage <- data.frame(CalibrationRow = enc0$retained_rows %||% rep(NA_integer_, enc0$n_obs),
                          Group = group_labels, Usage = usage)
  grp_fac <- factor(g_chr, levels = c(ref_lvl, foc_lvl))

  f_vals <- as.character(d_work[[facet]])
  all_elems <- .mfrm_sort_levels(as.character(orig_df[[facet]]))
  elem <- factor(f_vals, levels = all_elems)
  tab_eg <- table(elem, grp_fac)
  first <- !duplicated(data.frame(elem, grp_fac, person = d_work[[enc0$person_col]]))
  people <- table(elem[first], grp_fac[first])
  eligibility <- data.frame(
    Level = all_elems, ReferenceGroup = ref_lvl, FocalGroup = foc_lvl,
    ObsRef = as.integer(tab_eg[, 1L]), ObsFocal = as.integer(tab_eg[, 2L]),
    PersonsRef = as.integer(people[, 1L]), PersonsFocal = as.integer(people[, 2L]),
    MinObs = min_obs, stringsAsFactors = FALSE
  )
  again <- duplicated(data.frame(elem, person = d_work[[enc0$person_col]]))
  eligibility$RepeatedWithinPerson <- tabulate(as.integer(elem[again]), nbins = length(all_elems)) > 0L
  eligibility$Eligible <- eligibility$ObsRef >= min_obs & eligibility$ObsFocal >= min_obs
  missing_ref <- eligibility$ObsRef == 0L
  missing_focal <- eligibility$ObsFocal == 0L
  eligibility$Reason <- ifelse(eligibility$Eligible, "", "below_min_obs")
  eligibility$Reason[missing_ref] <- "no_reference_ratings"
  eligibility$Reason[missing_focal] <- "no_focal_ratings"
  eligibility$Reason[missing_ref & missing_focal] <- "no_selected_ratings"
  if (!is.null(anchor_levels)) {
    bad_anc <- setdiff(anchor_levels, all_elems)
    if (length(bad_anc))
      stop("Unknown `anchor_levels` for facet '", facet, "': ", paste(bad_anc, collapse = ", "), ".", call. = FALSE)
    is_anc <- all_elems %in% anchor_levels
    in_elig <- is_anc & eligibility$Eligible
    if (any(is_anc & !eligibility$Eligible)) {
      stop("Every level in `anchor_levels` must meet `min_obs` in both groups (not eligible: ",
           paste(all_elems[is_anc & !eligibility$Eligible], collapse = ", "), ").", call. = FALSE)
    }
    eligibility$Eligible[in_elig] <- FALSE
    eligibility$Reason[in_elig] <- "designated_anchor"
  }
  support <- .mfrm_dff_support(elem, grp_fac, d_work[[enc0$person_col]], first,
    enc0$score0[row_idx], .mfrm_rating_values(enc0), people, tab_eg, min_obs)
  cand_elems <- all_elems[eligibility$Eligible]
  if (!length(cand_elems)) {
    msg <- if (!is.null(anchor_levels)) {
      sprintf("No testable elements of facet '%s' remain outside `anchor_levels`.", facet)
    } else {
      sprintf("No elements of facet '%s' have at least `min_obs` = %d ratings in both reference ('%s') and focal ('%s') groups.",
              facet, min_obs, ref_lvl, foc_lvl)
    }
    stop(errorCondition(msg, class = "mfrm_dff_no_eligible", eligibility = eligibility,
                        mh_persons = if (method == "mh") .mfrm_mh_persons(eligibility),
                        support = support, repeated = repeated,
                        row_usage = row_usage, method = method, p_adjust = p_adjust,
                        facet = facet, group = group, reference = ref_lvl, focal = foc_lvl))
  }

  family_hold <- .mfrm_dff_family_hold(fit, method, repeated, eligibility)
  # 1. RajuSA-Welch (FACETS 4.5.3 pairwise fixed-calibration DFF)
  if (identical(method, "raju_welch")) {
    ctx_col <- tail(make.unique(c(names(d_work), enc0$facets, ".dff_grp_dummy")), 1L)
    d_aug <- d_work
    d_aug[[ctx_col]] <- as.character(grp_fac)
    # Add a zero-valued context to the fixed calibration, without refitting it.
    bfit <- fit
    eb <- enc0
    ii <- row_idx
    for (nm in c("person0", "score0", "weight", "step_group0")) eb[[nm]] <- eb[[nm]][ii]
    eb$facet_mat0 <- eb$facet_mat0[ii, , drop = FALSE]
    eb$retained_data <- d_aug
    eb$n_obs <- nrow(d_aug)
    eb$facets <- c(eb$facets, ctx_col)
    eb$base_facets <- c(eb$base_facets, ctx_col)
    eb$facet_levels[[ctx_col]] <- c(ref_lvl, foc_lvl)
    eb$facet_n_levels <- c(eb$facet_n_levels, 2L)
    eb$facet_signs <- c(eb$facet_signs, -1)
    eb$facet_dummy <- c(eb$facet_dummy, 1L)
    eb$facet_noncenter <- c(eb$facet_noncenter, 0L)
    eb$facet_is_interaction <- c(eb$facet_is_interaction %||% integer(length(enc0$facets)), 0L)
    eb$has_custom_facet_map <- c(eb$has_custom_facet_map, 0L)
    eb$custom_facet_q <- c(eb$custom_facet_q, 0L)
    for (nm in c("anchor_fixed", "custom_facet_anchored")) eb[[nm]][[length(eb$facets)]] <- integer(2L)
    for (nm in c("anchor_val", "custom_facet_d0")) eb[[nm]][[length(eb$facets)]] <- numeric(2L)
    eb$custom_facet_B[[length(eb$facets)]] <- matrix(0, 2L, 0L)
    eb$facet_mat0 <- cbind(eb$facet_mat0, as.integer(grp_fac) - 1L)
    dummy <- fit$facets[rep(1L, 2L), , drop = FALSE]
    dummy$Facet <- ctx_col; dummy$Level <- c(ref_lvl, foc_lvl)
    dummy$Estimate <- 0; dummy$Sign <- -1
    bfit$facets <- rbind(fit$facets, dummy)
    bfit$encoding <- eb
    bfit$alpha_obs <- fit$alpha_obs[ii]
    b_res <- .mfrm_estimate_bias_cpp(
      bfit, facet_a = facet, facet_b = ctx_col,
      method = "local", df_method = df_method, p_adjust = p_adjust
    )
    pw <- b_res$pairwise
    pw <- pw[pw$TargetLevel %in% cand_elems, , drop = FALSE]
    # Orient contrast as Focal - Reference
    flip <- pw$Context1 == ref_lvl & pw$Context2 == foc_lvl
    est_ref <- ifelse(flip, pw$Measure1, pw$Measure2)
    est_foc <- ifelse(flip, pw$Measure2, pw$Measure1)
    se_ref <- ifelse(flip, pw$SE1, pw$SE2)
    se_foc <- ifelse(flip, pw$SE2, pw$SE1)
    n_ref <- ifelse(flip, pw$Obs1, pw$Obs2)
    n_foc <- ifelse(flip, pw$Obs2, pw$Obs1)
    delta <- est_foc - est_ref
    t_val <- delta / pw$ContrastSE
    p_val <- ifelse(is.finite(t_val) & is.finite(pw$df) & pw$df > 0,
                    2.0 * stats::pt(-abs(t_val), df = pw$df), NA_real_)
    p_adj <- stats::p.adjust(p_val, method = p_adjust)
    tbl <- data.frame(
      Facet = facet,
      Level = pw$TargetLevel,
      ReferenceGroup = ref_lvl,
      FocalGroup = foc_lvl,
      ObsRef = n_ref,
      ObsFocal = n_foc,
      ReferenceCellStatus = ifelse(flip, pw$CellStatus1, pw$CellStatus2),
      FocalCellStatus = ifelse(flip, pw$CellStatus2, pw$CellStatus1),
      ReferenceCrossedExpected = ifelse(flip, pw$CrossedExpected1, pw$CrossedExpected2),
      FocalCrossedExpected = ifelse(flip, pw$CrossedExpected2, pw$CrossedExpected1),
      CrossedExpected = pw$CrossedExpected,
      EstRef = est_ref,
      EstFocal = est_foc,
      Contrast = delta,
      SE = pw$ContrastSE,
      Statistic = t_val,
      df = pw$df,
      dfUnrounded = pw$dfUnrounded,
      pValue = p_val,
      pAdj = p_adj,
      Flagged = !is.na(p_adj) & (p_adj < 0.05),
      Method = b_res$test_label,
      stringsAsFactors = FALSE
    )
    return(finish(structure(
      list(method = "raju_welch", facet = facet, group = group,
           reference = ref_lvl, focal = foc_lvl, table = tbl),
      class = "mfrm_dff"
    )))
  }

  # 2. Parallel Warm-Started C++ Split-Element MML-LRT & CML-LRT
  if (method %in% c("mml_lrt", "cml_lrt")) {
    est_method <- if (identical(method, "mml_lrt")) "MML" else "CML"
    f_pos <- match(facet, enc0$base_facets)
    obs_groups_map <- stats::setNames(rep(list(c(ref_lvl, foc_lvl)), length(all_elems)), all_elems)
    refits <- .mfrm_dff_refits(fit, enc0, d_work, grp_fac, facet, all_elems, cand_elems,
                                obs_groups_map, est_method, f_pos, .mfrm_threads(threads),
                                reuse = purify && is.null(family_hold))
    if (!is.null(refits$hold)) family_hold <- paste(c(family_hold, refits$hold), collapse = "; ")

    eval_2g_set <- function(D_cur) {
      models <- if (is.null(refits$hold)) refits$split_models(D_cur)
      bg_obj <- models$background
      spec_map <- models$alternatives
      rows_out <- lapply(seq_along(cand_elems), function(k) {
        el <- cand_elems[k]
        in_d <- el %in% D_cur
        if (!is.null(refits$hold) || isTRUE(spec_map[[k]]$no_anchor)) {
          no_anc_df <- data.frame(
            Facet = facet, Level = el, ReferenceGroup = ref_lvl, FocalGroup = foc_lvl,
            ObsRef = as.numeric(tab_eg[el, ref_lvl]), ObsFocal = as.numeric(tab_eg[el, foc_lvl]),
            EstRef = NA_real_, EstFocal = NA_real_, Contrast = NA_real_,
            SE = NA_real_, SandwichSE = NA_real_, WaldZ = NA_real_,
            Statistic = NA_real_, df = NA_integer_, pValue = NA_real_,
            stringsAsFactors = FALSE
          )
          if (identical(est_method, "MML")) {
            no_anc_df$SandwichStat <- NA_real_
            no_anc_df$SandwichF <- NA_real_
            no_anc_df$SandwichDf1 <- NA_integer_
            no_anc_df$SandwichDf2 <- NA_real_
            no_anc_df$SandwichP <- NA_real_
            no_anc_df$SandwichReason <- ""
          }
          no_anc_df$InferenceStatus <- "review_required"
          no_anc_df$InferenceReason <- if (is.null(refits$hold)) "no_remaining_anchor_element" else family_hold
          return(no_anc_df)
        }
        aug_obj <- if (in_d) bg_obj else spec_map[[k]]
        cmp_obj <- if (in_d) spec_map[[k]] else bg_obj
        block <- aug_obj$blocks[[el]]
        est_sp <- block$estimate
        cm_sp <- block$model
        cs_sp <- block$sandwich
        i_ref <- 1L; i_foc <- 2L
        delta <- est_sp[i_foc] - est_sp[i_ref]
        v_mod <- cm_sp[i_foc, i_foc] + cm_sp[i_ref, i_ref] - 2.0 * cm_sp[i_foc, i_ref]
        se_mod <- if (is.finite(v_mod) && v_mod > 0) sqrt(v_mod) else NA_real_
        se_sw <- NA_real_
        if (identical(est_method, "MML") && nrow(cs_sp) >= 2L) {
          v_sw <- cs_sp[i_foc, i_foc] + cs_sp[i_ref, i_ref] - 2.0 * cs_sp[i_foc, i_ref]
          if (is.finite(v_sw) && v_sw > 0) se_sw <- sqrt(v_sw)
        }
        test <- .mfrm_dff_compare_models(aug_obj, cmp_obj, block, f_pos, est_method)
        readiness <- test$readiness
        df_k <- test$df
        lr_stat <- test$statistic
        pval <- test$p
        n_el_persons <- test$persons
        pair_clusters <- test$clusters
        single <- isTRUE(test$single)
        if (single) se_sw <- NA_real_
        sw_2g <- if (identical(est_method, "MML") && readiness$ready && !single &&
                     is.matrix(cs_sp) && nrow(cs_sp) >= max(i_ref, i_foc)) {
          .mfrm_dff_sandwich_omnibus(est_sp[c(i_ref, i_foc)],
                                     cs_sp[c(i_ref, i_foc), c(i_ref, i_foc), drop = FALSE],
                                     group_clusters = pair_clusters,
                                     n_clusters = n_el_persons)
        } else list(stat = NA_real_, f_stat = NA_real_, p = NA_real_,
                    df1 = NA_integer_, df2 = NA_real_, se_adj = NA_real_)
        if (is.finite(sw_2g$se_adj)) se_sw <- sw_2g$se_adj
        df_row <- data.frame(
          Facet = facet, Level = el, ReferenceGroup = ref_lvl, FocalGroup = foc_lvl,
          ObsRef = as.numeric(tab_eg[el, ref_lvl]), ObsFocal = as.numeric(tab_eg[el, foc_lvl]),
          EstRef = est_sp[i_ref], EstFocal = est_sp[i_foc], Contrast = delta,
          SE = se_mod, SandwichSE = se_sw,
          WaldZ = ifelse(is.finite(se_mod) & se_mod > 0, delta / se_mod, NA_real_),
          Statistic = lr_stat, df = df_k, pValue = pval, stringsAsFactors = FALSE
        )
        if (identical(est_method, "MML")) {
          df_row$SandwichStat <- sw_2g$stat
          df_row$SandwichF <- sw_2g$f_stat
          df_row$SandwichDf1 <- as.integer(sw_2g$df1)
          df_row$SandwichDf2 <- as.numeric(sw_2g$df2)
          df_row$SandwichP <- sw_2g$p
          df_row$SandwichReason <- if (single) "single_person_facet" else ""
        }
        .mfrm_screen_table(df_row, readiness,
                           intersect(c("SE", "SandwichSE", "WaldZ", "Statistic", "pValue",
                                       "SandwichStat", "SandwichF", "SandwichDf1", "SandwichDf2",
                                       "SandwichP"), names(df_row)))
      })
      tbl_out <- do.call(rbind, rows_out)
      tbl_out$pAdj <- stats::p.adjust(tbl_out$pValue, method = p_adjust)
      tbl_out$Flagged <- !is.na(tbl_out$pAdj) & (tbl_out$pAdj < 0.05)
      if ("SandwichP" %in% names(tbl_out)) {
        tbl_out$SandwichPAdj <- stats::p.adjust(tbl_out$SandwichP, method = p_adjust)
        tbl_out$SandwichFlagged <- ifelse(is.finite(tbl_out$SandwichPAdj),
                                          tbl_out$SandwichPAdj < 0.05, NA)
      }
      tbl_out$Method <- toupper(method)
      rownames(tbl_out) <- NULL
      list(table = tbl_out)
    }

    purif_info <- if (purify && !is.null(family_hold))
      list(enabled = FALSE, iterations = 0L, reason = family_hold)
    if (!is.null(anchor_levels)) {
      # min_obs controls which hypotheses are reported, never the common scale.
      free <- setdiff(all_elems[rowSums(tab_eg > 0L) > 1L], anchor_levels)
      ev <- eval_2g_set(free)
      tbl <- ev$table
    } else if (purify && is.null(family_hold)) {
      use_sw_purify <- identical(est_method, "MML") &&
        any(eligibility$RepeatedWithinPerson[eligibility$Eligible])
      D_cur <- character(0)
      seen_keys <- character(0)
      hist_rows <- list()
      max_iter <- 5L
      conv <- FALSE
      for (iter in seq.int(0L, max_iter)) {
        key <- paste(sort(match(D_cur, cand_elems)), collapse = ",")
        seen_keys <- c(seen_keys, key)
        ev <- eval_2g_set(D_cur)
        tbl <- ev$table
        upd <- .mfrm_dff_next_purify_set(tbl, D_cur, cand_elems, seen_keys, iter,
                                         use_sandwich = use_sw_purify)
        hist_rows[[iter + 1L]] <- upd$hist
        if (isTRUE(upd$done)) {
          conv <- isTRUE(upd$converged)
          break
        }
        if (iter == max_iter) break
        D_cur <- upd$D_next
      }
      purif_info <- list(
        enabled = TRUE,
        criterion = if (use_sw_purify) "sandwich" else "lrt",
        iterations = length(hist_rows) - 1L, converged = conv,
        split_elements = D_cur, anchor_elements = setdiff(cand_elems, D_cur),
        history = do.call(rbind, hist_rows)
      )
    } else {
      ev <- eval_2g_set(character(0))
      tbl <- ev$table
    }

    return(finish(structure(
      list(method = method, facet = facet, group = group,
           reference = ref_lvl, focal = foc_lvl, loglik_base = refits$loglik,
           quadrature_orders = refits$orders,
           base_readiness = refits$readiness, table = tbl,
           purification = .mfrm_dff_purification(purif_info, tbl), anchor_levels = anchor_levels),
      class = "mfrm_dff"
    )))
  }

  # 3. Stratified Generalized Mantel-Haenszel (MH / Liu-Agresti mean-score statistic)
  f_sign <- enc0$facet_signs[match(facet, enc0$base_facets)]
  orient_sign <- if (is.finite(f_sign) && f_sign > 0) 1.0 else -1.0
  if (identical(method, "mh")) {
    strata <- .mfrm_mh_strata(enc0, row_idx)
    y_obs <- strata$y

    rows_mh <- lapply(cand_elems, function(el) {
      idx_e <- which(f_vals == el)
      y_e <- y_obs[idx_e]
      g_e <- as.integer(grp_fac[idx_e] == foc_lvl)
      plan <- strata$plan[idx_e]
      common <- intersect(plan[g_e == 0L], plan[g_e == 1L])
      num <- 0.0
      den <- 0.0
      w_diff <- 0.0
      w_sum <- 0.0
      shared <- usable <- used_ref <- used_foc <- 0L
      first_e <- first[idx_e]
      matched0 <- matched1 <- usable0 <- usable1 <- 0L
      for (ii in split(seq_along(idx_e), strata$stratum[idx_e])) {
        n_k <- length(ii)
        n1 <- sum(g_e[ii] == 1L)
        n0 <- n_k - n1
        if (n1 == 0L || n0 == 0L || n_k < 2L) next
        shared <- shared + 1L
        persons <- g_e[ii[first_e[ii]]]
        p1 <- sum(persons)
        p0 <- length(persons) - p1
        matched0 <- matched0 + p0
        matched1 <- matched1 + p1
        yk <- y_e[ii]
        mu_k <- mean(yk)
        v_k <- sum((yk - mu_k)^2) / (n_k - 1.0)
        if (v_k <= 0) next
        usable <- usable + 1L
        used_ref <- used_ref + n0
        used_foc <- used_foc + n1
        usable0 <- usable0 + p0
        usable1 <- usable1 + p1
        s_foc <- sum(yk[g_e[ii] == 1L])
        num <- num + (s_foc - n1 * mu_k)
        den <- den + (as.double(n1) * as.double(n0) / n_k) * v_k
        wt <- (as.double(n1) * as.double(n0)) / n_k
        w_diff <- w_diff + wt * (mean(yk[g_e[ii] == 1L]) - mean(yk[g_e[ii] == 0L]))
        w_sum <- w_sum + wt
      }
      stat <- if (den > 0) (num * num) / den else NA_real_
      pval <- if (is.finite(stat)) stats::pchisq(stat, df = 1L, lower.tail = FALSE) else NA_real_
      # Match EstFocal - EstRef orientation of target facet (Sign = -1 vs +1)
      smd <- if (w_sum > 0) orient_sign * (w_diff / w_sum) else NA_real_
      data.frame(
        Facet = facet, Level = el, ReferenceGroup = ref_lvl, FocalGroup = foc_lvl,
        ObsRef = as.numeric(tab_eg[el, ref_lvl]), ObsFocal = as.numeric(tab_eg[el, foc_lvl]),
        Contrast = strata$scale * smd,
        SE = if (den > 0 && w_sum > 0) strata$scale * (sqrt(den) / w_sum) else NA_real_,
        Statistic = stat, df = 1, pValue = pval, SharedPlans = length(common),
        OnlyPlan = if (length(common) == 1L && usable > 0L) common[1L] else NA_integer_,
        SharedStrata = shared, UsableStrata = usable, UsableRef = used_ref, UsableFocal = used_foc,
        MatchedPersonsRef = matched0, MatchedPersonsFocal = matched1,
        UsablePersonsRef = usable0, UsablePersonsFocal = usable1,
        stringsAsFactors = FALSE
      )
    })
    tbl <- do.call(rbind, rows_mh)
    counts <- c("SharedPlans", "SharedStrata", "UsableStrata", "UsableRef", "UsableFocal")
    strata_counts <- tbl[c("Level", counts)]
    strata_counts$MirrorLevel <- if (strata$affine)
      .mfrm_mh_mirrors(tbl, strata$plan, enc0$person0[row_idx], grp_fac) else NA_character_
    mh_persons <- .mfrm_mh_persons(eligibility, tbl)
    tbl[c(counts, "OnlyPlan", "MatchedPersonsRef", "MatchedPersonsFocal",
          "UsablePersonsRef", "UsablePersonsFocal")] <- NULL
    tbl$pAdj <- stats::p.adjust(tbl$pValue, method = p_adjust)
    tbl$Flagged <- !is.na(tbl$pAdj) & (tbl$pAdj < 0.05)
    tbl$Method <- "Mantel-Haenszel (Mean-Score)"
    rownames(tbl) <- NULL
    return(finish(structure(
      list(method = "mh", facet = facet, group = group, strata_counts = strata_counts,
           mh_matching = "plan_total", mh_persons = mh_persons,
           reference = ref_lvl, focal = foc_lvl, table = tbl),
      class = "mfrm_dff"
    )))
  }

  # 4. Logistic / Cumulative-Logit Uniform & Non-Uniform DFF
  p_map <- stats::setNames(st$theta, enc0$person_levels)
  th_obs <- p_map[as.character(d_work[[enc0$person_col]])]
  # Use the same ordered categories as calibration, including for saved fits.
  y_obs <- enc0$score0[row_idx]
  rows_log <- lapply(cand_elems, function(el) {
    idx_e <- which(as.character(d_work[[facet]]) == el & is.finite(th_obs))
    ye <- y_obs[idx_e]
    ge <- as.numeric(grp_fac[idx_e] == foc_lvl)
    te <- th_obs[idx_e]
    # Fit cumulative logit via IRLS / optim on ordered thresholds
    u_cats <- sort(unique(ye))
    unavailable <- function(reason) {
      data.frame(
        Facet = facet, Level = el, ReferenceGroup = ref_lvl, FocalGroup = foc_lvl,
        ObsRef = as.numeric(tab_eg[el, ref_lvl]), ObsFocal = as.numeric(tab_eg[el, foc_lvl]),
        Contrast = NA_real_, SE = NA_real_, Statistic = NA_real_, df = 1,
        NonUniformStat = NA_real_, NonUniformP = NA_real_, pValue = NA_real_,
        LogitReason = reason, NonUniformReason = reason,
        stringsAsFactors = FALSE
      )
    }
    if (length(u_cats) < 2L) return(unavailable("logistic_no_score_variation"))
    y_int <- match(ye, u_cats)
    Kc <- length(u_cats) - 1L
    # A nearly flat matching variable can exhaust BFGS iterations. This
    # change of coordinates preserves the uniform group coefficient and
    # both nested model spaces. Leave ordinary scales unchanged.
    spread <- stats::sd(te)
    if (!is.finite(spread) || spread == 0) return(unavailable("logistic_rank_deficient"))
    if (spread < 0.1 * max(1, abs(mean(te)))) te <- (te - mean(te)) / spread
    uniform <- cbind(te, ge)
    interaction <- cbind(te, ge, te * ge)
    # The smaller model's directions are contained in the larger one.
    reason <- .mfrm_logit_boundary(uniform, y_int, Kc)
    if (nzchar(reason)) return(unavailable(reason))
    fit_clm <- function(X_mat) {
      q <- ncol(X_mat)
      p0 <- c(seq(-1, 1, length.out = Kc), rep(0, q))
      if (Kc > 1L) p0[2:Kc] <- log(diff(p0[1:Kc]))
      nll <- function(par) {
        cuts <- if (Kc == 1L) par[1L] else cumsum(c(par[1L], exp(par[2:Kc])))
        xb <- as.numeric(X_mat %*% par[(Kc + 1L):(Kc + q)])
        c_hi <- ifelse(y_int == Kc + 1L, Inf, cuts[pmin(Kc, y_int)] - xb)
        c_lo <- ifelse(y_int == 1L, -Inf, cuts[pmax(1L, y_int - 1L)] - xb)
        pr <- stats::plogis(c_hi) - stats::plogis(c_lo)
        if (any(!is.finite(pr) | pr <= 1e-15)) return(1e10)
        -sum(log(pr))
      }
      stats::optim(p0, nll, method = "BFGS", hessian = TRUE, control = list(maxit = 300L))
    }
    checked <- function(X) {
      m <- tryCatch(fit_clm(X), error = function(e) NULL)
      if (is.null(m) || m$convergence != 0L || !is.finite(m$value) || m$value >= 1e9 ||
          any(!is.finite(m$par)) || any(!is.finite(m$hessian))) return(NULL)
      m$cov <- tryCatch({
        chol(m$hessian) # Check positive definiteness before using the established SE calculation.
        solve(m$hessian)
      }, error = function(e) NULL)
      if (is.null(m$cov) || any(!is.finite(m$cov)) || any(diag(m$cov) <= 0)) return(NULL)
      m
    }
    m0 <- checked(cbind(te))
    m1 <- checked(uniform)
    if (is.null(m0) || is.null(m1) || m1$value > m0$value + 1e-6)
      return(unavailable("logistic_fit_unstable"))
    lr_u <- max(0.0, 2.0 * (m0$value - m1$value))
    beta_g <- m1$par[Kc + 2L]
    se_g <- sqrt(m1$cov[Kc + 2L, Kc + 2L])
    reason <- .mfrm_logit_boundary(interaction, y_int, Kc)
    lr_nu <- NA_real_
    if (!nzchar(reason)) {
      m2 <- checked(interaction)
      if (is.null(m2) || m2$value > m1$value + 1e-6) reason <- "logistic_fit_unstable"
      else lr_nu <- max(0.0, 2.0 * (m1$value - m2$value))
    }
    data.frame(
      Facet = facet, Level = el, ReferenceGroup = ref_lvl, FocalGroup = foc_lvl,
      ObsRef = as.numeric(tab_eg[el, ref_lvl]), ObsFocal = as.numeric(tab_eg[el, foc_lvl]),
      Contrast = orient_sign * beta_g, SE = se_g,
      Statistic = lr_u, df = 1,
      NonUniformStat = lr_nu,
      NonUniformP = if (is.finite(lr_nu)) stats::pchisq(lr_nu, df = 1L, lower.tail = FALSE) else NA_real_,
      pValue = if (is.finite(lr_u)) stats::pchisq(lr_u, df = 1L, lower.tail = FALSE) else NA_real_,
      LogitReason = "", NonUniformReason = reason,
      stringsAsFactors = FALSE
    )
  })
  tbl <- do.call(rbind, rows_log)
  tbl$pAdj <- stats::p.adjust(tbl$pValue, method = p_adjust)
  tbl$Flagged <- !is.na(tbl$pAdj) & (tbl$pAdj < 0.05)
  tbl$Method <- "Cumulative Logit LRT"
  rownames(tbl) <- NULL
  finish(structure(
    list(method = "logistic", facet = facet, group = group,
         reference = ref_lvl, focal = foc_lvl, table = tbl),
    class = "mfrm_dff"
  ))
}

# Multi-group (3+ groups) DFF helpers and omnibus engine
.mfrm_dff_welch_omnibus <- function(est, se, n_obs, df_method = "facets", pair_df = NULL) {
  G_e <- length(est)
  if (G_e < 2L || any(!is.finite(est)) || any(!is.finite(se)) || any(se <= 0) ||
      any(!is.finite(n_obs)) || any(n_obs <= 1)) {
    return(list(stat = NA_real_, df1 = if (G_e >= 2L) G_e - 1L else NA_integer_, df2 = NA_real_, p = NA_real_))
  }
  if (G_e == 2L && !is.null(pair_df) && is.finite(pair_df) && pair_df > 0) {
    t_val <- (est[2L] - est[1L]) / sqrt(se[1L]^2 + se[2L]^2)
    f_stat <- t_val * t_val
    return(list(stat = f_stat, df1 = 1L, df2 = pair_df,
                p = stats::pf(f_stat, df1 = 1L, df2 = pair_df, lower.tail = FALSE)))
  }
  w <- 1.0 / (se * se)
  W <- sum(w)
  if (!is.finite(W) || W <= 0) {
    return(list(stat = NA_real_, df1 = G_e - 1L, df2 = NA_real_, p = NA_real_))
  }
  mu <- sum(w * est) / W
  Q <- sum(w * (est - mu)^2)
  adj <- sum(((1.0 - w / W)^2) / (n_obs - 1.0))
  lam <- (3.0 / (G_e * G_e - 1.0)) * adj
  denom <- 1.0 + (2.0 * (G_e - 2.0) / 3.0) * lam
  if (!is.finite(denom) || denom <= 0) {
    return(list(stat = NA_real_, df1 = G_e - 1L, df2 = NA_real_, p = NA_real_))
  }
  f_stat <- (Q / (G_e - 1.0)) / denom
  df2 <- if (is.finite(lam) && lam > 0) 1.0 / lam else Inf
  p_val <- if (is.finite(f_stat) && is.finite(df2) && df2 > 0) {
    stats::pf(f_stat, df1 = G_e - 1L, df2 = df2, lower.tail = FALSE)
  } else NA_real_
  list(stat = f_stat, df1 = G_e - 1L, df2 = df2, p = p_val)
}

.mfrm_dff_cmh_omnibus <- function(y_e, g_idx, strata_str, plan_e, first_e, G_e) {
  d_vec <- numeric(G_e - 1L)
  V_mat <- matrix(0.0, G_e - 1L, G_e - 1L)
  shared_plans <- sum(vapply(split(g_idx, plan_e), function(x) length(unique(x)) >= 2L, logical(1)))
  shared_strata <- 0L
  usable_strata <- 0L
  usable_ratings <- 0L
  matched_p <- integer(G_e)
  usable_p <- integer(G_e)
  for (ii in split(seq_along(y_e), strata_str)) {
    n_k <- length(ii)
    if (n_k < 2L) next
    gk <- g_idx[ii]
    cnt <- tabulate(gk, nbins = G_e)
    if (sum(cnt > 0L) < 2L) next
    shared_strata <- shared_strata + 1L
    pf <- gk[first_e[ii]]
    if (length(pf)) {
      pc <- tabulate(pf, nbins = G_e)
      matched_p <- matched_p + pc
    } else pc <- integer(G_e)
    yk <- y_e[ii]
    mu_k <- mean(yk)
    v_k <- sum((yk - mu_k)^2) / (n_k - 1.0)
    if (!is.finite(v_k) || v_k <= 0) next
    usable_strata <- usable_strata + 1L
    usable_ratings <- usable_ratings + n_k
    usable_p <- usable_p + pc
    cnt_sub <- as.double(cnt[-1L])
    s_sub <- numeric(G_e - 1L)
    for (j in seq_len(G_e - 1L)) {
      idx_j <- gk == (j + 1L)
      if (any(idx_j)) s_sub[j] <- sum(yk[idx_j])
    }
    d_vec <- d_vec + (s_sub - cnt_sub * mu_k)
    V_mat <- V_mat + (diag(cnt_sub, nrow = G_e - 1L) - tcrossprod(cnt_sub) / n_k) * v_k
  }
  stat <- NA_real_
  pval <- NA_real_
  reason <- ""
  if (shared_plans == 0L) {
    reason <- "no_common_rating_plan"
  } else if (shared_strata == 0L) {
    reason <- "no_common_strata"
  } else if (usable_strata == 0L) {
    reason <- "no_within_stratum_variation"
  } else {
    ev <- eigen(V_mat, symmetric = TRUE, only.values = TRUE)$values
    if (!length(ev) || any(!is.finite(ev)) || max(ev) <= 0) {
      reason <- "no_within_stratum_variation"
    } else if (min(ev) <= 1e-10 * max(ev)) {
      reason <- "mh_group_strata_disconnected"
    } else {
      stat <- tryCatch(drop(crossprod(d_vec, solve(V_mat, d_vec))), error = function(e) NA_real_)
      if (is.finite(stat) && stat >= -1e-9) {
        stat <- max(0.0, stat)
        pval <- stats::pchisq(stat, df = G_e - 1L, lower.tail = FALSE)
      } else {
        stat <- NA_real_
        reason <- "mh_group_strata_disconnected"
      }
    }
  }
  list(stat = stat, df = G_e - 1L, p = pval, reason = reason,
       shared_plans = shared_plans, shared_strata = shared_strata,
       usable_strata = usable_strata, usable_ratings = usable_ratings,
       matched_p = matched_p, usable_p = usable_p)
}

.mfrm_dff_sandwich_omnibus <- function(est_sub, V_sw_sub, group_clusters = NULL, n_clusters = NULL) {
  G_e <- length(est_sub)
  na_out <- list(stat = NA_real_, f_stat = NA_real_, p = NA_real_,
                 df1 = NA_integer_, df2 = NA_real_, se_adj = NA_real_)
  if (G_e < 2L || any(!is.finite(est_sub)) || !is.matrix(V_sw_sub) ||
      nrow(V_sw_sub) != G_e || ncol(V_sw_sub) != G_e || any(!is.finite(V_sw_sub))) {
    return(na_out)
  }
  df1 <- G_e - 1L
  # Only contrasts are identified. Project out the arbitrary (possibly
  # random) common location before any small-sample approximation.
  Q <- diag(G_e) - 1 / G_e
  M <- Q %*% V_sw_sub %*% Q
  if (!is.null(group_clusters)) {
    if (length(group_clusters) != G_e || any(!is.finite(group_clusters))) return(na_out)
    # The aggregate covariance contains no cluster leverage matrices.
    # Use one count correction and a working Hotelling reference based
    # on the least supported group, the same in every contrast basis.
    m <- min(group_clusters)
    if (m <= df1) {
      na_out$df1 <- df1
      return(na_out)
    }
    M <- M * (m / (m - 1))
  }
  M <- 0.5 * (M + t(M))
  eig_M <- eigen(M, symmetric = TRUE)
  ev <- eig_M$values[seq_len(df1)]
  U <- eig_M$vectors[, seq_len(df1), drop = FALSE]
  if (!length(ev) || any(!is.finite(ev)) || max(ev) <= 1e-12 || min(ev) <= 1e-10 * max(ev)) {
    return(list(stat = NA_real_, f_stat = NA_real_, p = NA_real_,
                df1 = df1, df2 = NA_real_, se_adj = NA_real_))
  }
  stat <- sum((drop(crossprod(U, est_sub - mean(est_sub)))^2) / ev)
  if (!is.finite(stat) || stat < -1e-9) {
    return(list(stat = NA_real_, f_stat = NA_real_, p = NA_real_,
                df1 = df1, df2 = NA_real_, se_adj = NA_real_))
  }
  stat <- max(0.0, stat)
  se_adj <- if (df1 == 1L) sqrt(2 * ev[1L]) else NA_real_
  f_stat <- NA_real_
  if (!is.null(group_clusters)) {
    eta <- m - 1
    df2 <- m - df1
    f_stat <- (stat / df1) * (df2 / eta)
    p_val <- stats::pf(f_stat, df1 = df1, df2 = df2, lower.tail = FALSE)
  } else if (!is.null(n_clusters) && length(n_clusters) == 1L && is.finite(n_clusters) && n_clusters > (df1 + 1L)) {
    df2 <- as.numeric(n_clusters - df1)
    f_stat <- (stat / df1) * ((n_clusters - df1) / (n_clusters - 1.0))
    p_val <- stats::pf(f_stat, df1 = df1, df2 = df2, lower.tail = FALSE)
  } else {
    df2 <- Inf
    p_val <- stats::pchisq(stat, df = df1, lower.tail = FALSE)
  }
  list(stat = stat, f_stat = f_stat, p = p_val, df1 = df1, df2 = df2, se_adj = se_adj)
}

.mfrm_dff_pairwise_adjust <- function(pw, omni_tbl, p_adjust) {
  if (!NROW(pw)) {
    omni_tbl$MaxAbsContrast <- rep(NA_real_, nrow(omni_tbl))
    omni_tbl$MaxPair <- rep(NA_character_, nrow(omni_tbl))
    return(list(pairwise = pw, omnibus = omni_tbl))
  }
  pw$pAdj <- NA_real_
  for (lv in unique(pw$Level)) {
    idx <- which(pw$Level == lv)
    pw$pAdj[idx] <- stats::p.adjust(pw$pValue[idx], method = p_adjust)
  }
  pw$pAdjGlobal <- stats::p.adjust(pw$pValue, method = p_adjust)
  omni_flag <- omni_tbl$Flagged[match(pw$Level, omni_tbl$Level)]
  pw$OmnibusFlagged <- omni_flag
  pw$Flagged <- ifelse(is.finite(pw$pAdj) & !is.na(omni_flag),
                       omni_flag & (pw$pAdj < 0.05), NA)
  max_abs <- rep(NA_real_, nrow(omni_tbl))
  max_pair <- rep(NA_character_, nrow(omni_tbl))
  for (i in seq_len(nrow(omni_tbl))) {
    sub <- pw[pw$Level == omni_tbl$Level[i] & is.finite(pw$Contrast), , drop = FALSE]
    if (nrow(sub)) {
      j <- which.max(abs(sub$Contrast))
      max_abs[i] <- abs(sub$Contrast[j])
      max_pair[i] <- paste0(sub$FocalGroup[j], " - ", sub$ReferenceGroup[j])
    }
  }
  omni_tbl$MaxAbsContrast <- max_abs
  omni_tbl$MaxPair <- max_pair
  rownames(pw) <- NULL
  list(pairwise = pw, omnibus = omni_tbl)
}

.mfrm_mh_persons_multi <- function(all_elems, g_order, people, matched_mat = NULL, usable_mat = NULL) {
  G <- length(g_order)
  L <- length(all_elems)
  out <- data.frame(
    Level = rep(all_elems, each = G),
    Group = rep(g_order, times = L),
    Persons = as.integer(t(people)),
    MatchedPersons = if (is.null(matched_mat)) rep(NA_integer_, L * G) else as.integer(t(matched_mat)),
    UsablePersons = if (is.null(usable_mat)) rep(NA_integer_, L * G) else as.integer(t(usable_mat)),
    stringsAsFactors = FALSE
  )
  rownames(out) <- NULL
  out
}

.mfrm_dff_refits <- function(fit, enc0, d_work, grp_fac, facet, all_elems, cand_elems,
                              obs_groups_map, est_method, f_pos, workers, reuse) {
  m_code <- if (est_method == "MML") 2L else 3L
  grp_col_tmp <- tail(make.unique(c(enc0$person_col, ".dff_group")), 1L)
  pg_tab <- data.frame(d_work[[enc0$person_col]], grp_fac, stringsAsFactors = FALSE)
  names(pg_tab) <- c(enc0$person_col, grp_col_tmp)
  pg_tab <- unique(pg_tab)
  person_nested_group <- !anyDuplicated(pg_tab[[enc0$person_col]])
  pop_fml <- if (identical(est_method, "MML") && person_nested_group)
    stats::as.formula(paste("~", paste0("`", grp_col_tmp, "`")))
  else if (identical(est_method, "MML") && enc0$pop_mode == 1L) ~ 1 else NULL
  pdata_g <- if (person_nested_group && !is.null(pop_fml)) pg_tab else NULL

  base_enc <- .mfrm_encode_dataset(
    data = d_work, person = enc0$person_col, facets = enc0$base_facets,
    score = enc0$score_col, model = enc0$model, step_facet = enc0$step_facet,
    method_in = est_method,
    rating_min = enc0$rating_min, rating_max = enc0$rating_max,
    repeated_ratings = enc0$repeated_ratings %||% "review",
    weight = enc0$weight_col, positive_facets = enc0$base_facets[enc0$facet_signs > 0],
    population_formula = pop_fml, person_data = pdata_g, person_id = enc0$person_col,
    population_sd = if (is.null(pop_fml) || isTRUE(enc0$fix_pop_sd)) enc0$fixed_sigma %||% 1.0
  )
  if (identical(est_method, "MML")) {
    # A fixed-normal source is extended to group means only for person-level
    # groups. An explicit regression retains its original constraints.
    old <- if (enc0$pop_mode == 1L) {
      enc0$pop_X_mat[match(base_enc$person_levels, enc0$person_levels), , drop = FALSE]
    } else if (person_nested_group) {
      matrix(1, base_enc$n_person, 1L, dimnames = list(NULL, "(Intercept)"))
    } else matrix(0, base_enc$n_person, 0L)
    # A selected pair can leave empty group indicators or make a column
    # redundant (e.g. when the omitted reference is absent). Use a basis
    # of the restricted design, without dropping near-collinear predictors.
    restricted <- qr(old, tol = 64 * .Machine$double.eps * max(dim(old)))
    if (restricted$rank < ncol(old))
      old <- old[, restricted$pivot[seq_len(restricted$rank)], drop = FALSE]
    if (qr(old)$rank < ncol(old))
      stop("The population design is poorly conditioned in the selected DFF groups. Check the covariates and refit on those groups.", call. = FALSE)
    # Re-centering a split facet requires a common shift of every mean.
    # With that direction available, any omitted group gives the same
    # column space and the split model contains the unsplit model.
    if (qr(cbind(old, 1))$rank > ncol(old)) {
      reason <- "population_location_constrained"
      return(list(hold = reason, loglik = NA_real_, orders = NULL,
                  readiness = list(ready = FALSE, status = "review_required", reason_codes = reason)))
    }
  }
  if (identical(est_method, "MML") && person_nested_group) {
    pg_match <- pdata_g[[grp_col_tmp]][match(base_enc$person_levels, pdata_g[[enc0$person_col]])]
    for (gl in levels(grp_fac)[-1L]) {
      gv <- as.numeric(pg_match == gl)
      if (qr(cbind(old, gv))$rank > ncol(old)) {
        old <- cbind(old, gv)
        colnames(old)[ncol(old)] <- paste0("DFFGroup:", gl)
      }
    }
  }
  pop_design <- function(e) {
    if (!identical(est_method, "MML")) return(e)
    e$pop_X_mat <- if (identical(e$person_levels, base_enc$person_levels)) old else
      old[match(e$person_levels, base_enc$person_levels), , drop = FALSE]
    e$pop_col_names <- colnames(old)
    e$pop_mode <- 1L
    e
  }
  base_enc <- pop_design(base_enc)
  base_ctrl <- fit$control
  base_ctrl$method_code <- m_code
  base_ctrl$compute_diagnostics <- TRUE
  base_ctrl$compute_wle <- TRUE
  base_ctrl$wle_primary <- FALSE
  base_ctrl$bias_facet_a <- base_ctrl$bias_facet_b <- -1L
  final_ctrl <- base_ctrl
  if (est_method == "MML") {
    chk_orders <- fit$quadrature_check$orders
    if (isTRUE(fit$quadrature_check$stable) && length(chk_orders) == 2L) {
      base_ctrl$quad_points <- as.integer(chk_orders[1L])
      final_ctrl$quad_points <- as.integer(chk_orders[2L])
    } else {
      .mfrm_validate_numerics(2 * as.double(base_ctrl$quad_points) + 1, base_ctrl$maxit, base_ctrl$reltol)
      final_ctrl$quad_points <- as.integer(2 * as.double(base_ctrl$quad_points) + 1)
    }
  }
  refit_readiness <- function(e, rw) {
    f <- .mfrm_format_result(e, rw, est_method, "auto", final_ctrl$xtreme, final_ctrl, NA_real_)
    r <- .mfrm_readiness(f)
    if (identical(est_method, "MML")) {
      issue <- tryCatch({.mfrm_check_mml_population_boundary(e); NULL}, error = conditionMessage)
      if (!is.null(issue)) {
        r$ready <- FALSE; r$status <- "review_required"
        r$reason_codes <- c(r$reason_codes, paste0("population_boundary_review: ", issue))
      }
    }
    r
  }
  base_coarse <- mfrm_cpp_fast_fit_spec(base_enc, base_ctrl)
  if (est_method == "MML") final_ctrl$warm_init <- base_coarse$xi_est
  base_raw <- if (est_method == "MML") mfrm_cpp_fast_fit_spec(base_enc, final_ctrl) else base_coarse
  base_readiness <- refit_readiness(base_enc, base_raw)

  split_models <- .mfrm_dff_split_models(
    all_elems, cand_elems, f_pos, base_raw, base_coarse, base_readiness,
    base_ctrl, final_ctrl, est_method, workers, refit_readiness,
    reuse = reuse,
    build = function(elements) .mfrm_dff_build_split_enc(
      d_work, grp_fac, enc0, facet, all_elems, elements, obs_groups_map,
      est_method, pop_fml, pdata_g, pop_design)
  )
  list(hold = NULL, loglik = as.numeric(base_raw$loglik), readiness = base_readiness,
       orders = if (est_method == "MML") c(base_ctrl$quad_points, final_ctrl$quad_points),
       split_models = split_models)
}

.mfrm_dff_build_split_enc <- function(d_work, grp_fac, enc0, facet, all_elems,
                                      split_elems, obs_groups_map, est_method,
                                      pop_fml, pdata_g, pop_design) {
  d_sp <- d_work
  d_sp[[facet]] <- as.character(d_sp[[facet]])
  ids_map <- list()
  sc_list <- list()
  pool <- all_elems
  share_pcm <- identical(enc0$model, "PCM") && identical(enc0$step_facet, facet)
  K_st <- enc0$n_cat - 1L
  for (j_el in seq_along(split_elems)) {
    el <- split_elems[j_el]
    g_el <- obs_groups_map[[el]]
    G_e <- length(g_el)
    ids <- tail(make.unique(c(pool, paste0(el, "__G", seq_len(G_e), "__"))), G_e)
    pool <- c(pool, ids)
    ids_map[[el]] <- ids
    is_el <- d_sp[[facet]] == el
    for (j in seq_len(G_e)) d_sp[[facet]][is_el & grp_fac == g_el[j]] <- ids[j]
    if (share_pcm) {
      sc_list[[length(sc_list) + 1L]] <- data.frame(
        Level = rep(ids, each = K_st),
        From = rep(enc0$rating_min + seq(0L, K_st - 1L), times = G_e),
        To = rep(enc0$rating_min + seq_len(K_st), times = G_e),
        Group = rep(paste0("sh_", j_el, "_", seq_len(K_st)), times = G_e),
        stringsAsFactors = FALSE
      )
    }
  }
  sc_decl <- if (length(sc_list)) do.call(rbind, sc_list) else NULL
  enc_sp <- .mfrm_encode_dataset(
    data = d_sp, person = enc0$person_col, facets = enc0$base_facets,
    score = enc0$score_col, model = enc0$model, step_facet = enc0$step_facet,
    method_in = est_method,
    rating_min = enc0$rating_min, rating_max = enc0$rating_max,
    repeated_ratings = enc0$repeated_ratings %||% "review",
    weight = enc0$weight_col, positive_facets = enc0$base_facets[enc0$facet_signs > 0],
    population_formula = pop_fml, person_data = pdata_g, person_id = enc0$person_col,
    population_sd = if (is.null(pop_fml) || isTRUE(enc0$fix_pop_sd)) enc0$fixed_sigma %||% 1.0,
    step_constraints = sc_decl
  )
  list(enc = pop_design(enc_sp), ids_map = ids_map)
}

.mfrm_dff_fit_split_batch <- function(spec_list, base_ctrl, final_ctrl, est_method, workers) {
  sp_coarse <- mfrm_cpp_fast_batch_warm_list(spec_list, rep(list(base_ctrl), length(spec_list)), workers)
  sp_raws <- if (est_method == "MML") {
    controls <- lapply(sp_coarse, function(rw) {
      ctrl <- final_ctrl
      ctrl$warm_init <- rw$xi_est
      ctrl
    })
    mfrm_cpp_fast_batch_warm_list(spec_list, controls, workers)
  } else sp_coarse
  list(coarse = sp_coarse, raw = sp_raws)
}

# Rows, group membership, model and controls are fixed for one analysis.
# Within that scope only the ordered split indices vary. Cache likelihoods
# and within-element covariance blocks, never tests or adjusted decisions.
.mfrm_dff_split_models <- function(all_elems, candidates, f_pos, base_raw, base_coarse,
                                   base_readiness, base_ctrl, final_ctrl, est_method,
                                   workers, refit_readiness, reuse, build) {
  cache <- if (reuse) new.env(parent = emptyenv())
  summary_fit <- function(raw, coarse, readiness) {
    list(loglik = as.numeric(raw$loglik), n_free = as.integer(raw$n_free_par),
         coarse_ll = as.numeric(coarse$loglik), coarse_ok = isTRUE(coarse$converged),
         readiness = readiness[c("ready", "status", "reason_codes")])
  }
  base <- summary_fit(base_raw, base_coarse, base_readiness)
  fit_sets <- function(sets) {
    out <- vector("list", length(sets))
    specs <- list()
    todo <- integer()
    keys <- character(length(sets))
    for (k in seq_along(sets)) {
      elements <- sets[[k]]
      if (!length(elements)) {
        out[[k]] <- base
      } else if (length(elements) >= length(all_elems)) {
        out[[k]] <- list(no_anchor = TRUE)
      } else {
        # Preserve per-request checks and warnings. The current design is
        # used for cluster counts, but never retained in the cache.
        sp <- build(elements)
        hit <- NULL
        if (reuse) {
          keys[k] <- paste(match(elements, all_elems), collapse = ",")
          hit <- cache[[keys[k]]]
        }
        if (is.null(hit)) {
          todo <- c(todo, k)
          specs[[length(specs) + 1L]] <- sp
        } else {
          hit$enc <- sp$enc
          out[[k]] <- hit
        }
      }
    }
    if (length(todo)) {
      fits <- .mfrm_dff_fit_split_batch(lapply(specs, `[[`, "enc"), base_ctrl,
                                         final_ctrl, est_method, workers)
      for (j in seq_along(todo)) {
        k <- todo[j]
        sp <- specs[[j]]
        raw <- fits$raw[[j]]
        fit <- summary_fit(raw, fits$coarse[[j]], refit_readiness(sp$enc, raw))
        fit$blocks <- lapply(sp$ids_map, function(ids) {
          idx <- match(ids, sp$enc$facet_levels[[f_pos]])
          sw <- raw$facet_cov_sandwich[[f_pos]]
          list(index = idx, estimate = raw$facet_est[[f_pos]][idx],
               model = raw$facet_cov_model[[f_pos]][idx, idx, drop = FALSE],
               sandwich = if (is.matrix(sw) && nrow(sw) >= max(idx))
                 sw[idx, idx, drop = FALSE] else matrix(numeric(), 0L, 0L))
        })
        if (reuse) cache[[keys[k]]] <- fit
        fit$enc <- sp$enc
        out[[k]] <- fit
      }
    }
    out
  }
  function(background) {
    bg <- fit_sets(list(background))[[1L]]
    alternatives <- lapply(candidates, function(el) {
      if (el %in% background) setdiff(background, el) else c(background, el)
    })
    list(background = bg, alternatives = fit_sets(alternatives))
  }
}

# Split groups can each contain many people yet depend on one person to
# separate a rater from a criterion. Check the actual differences together
# in the joint design. Rows follow the pair order used in the follow-ups.
.mfrm_dff_single_person <- function(enc, f_pos, index) {
  pairs <- utils::combn(seq_along(index), 2L)
  basis <- .mfrm_facet_basis(enc, f_pos, index)
  L <- basis[pairs[2L, ], , drop = FALSE] - basis[pairs[1L, ], , drop = FALSE]
  cols <- .mfrm_compute_xi_layout(enc)$facet_start[f_pos] + seq_len(ncol(basis))
  .mfrm_single_person_contrast(enc, L, facet_cols = cols)
}

# A previously fitted model can switch sides of a nested comparison.
# Evaluate support, quadrature sensitivity and likelihood ordering afresh.
.mfrm_dff_compare_models <- function(aug_obj, cmp_obj, block, f_pos, est_method) {
  enc_sp <- aug_obj$enc
  rd_aug <- aug_obj$readiness; rd_cmp <- cmp_obj$readiness
  readiness <- rd_aug
  readiness$reason_codes <- unique(c(
    if (length(rd_cmp$reason_codes)) paste0("base:", rd_cmp$reason_codes) else character(),
    rd_aug$reason_codes
  ))
  ll_c <- cmp_obj$loglik
  lr_raw <- 2.0 * (aug_obj$loglik - ll_c)
  if (est_method == "MML") {
    lr_coarse <- 2.0 * (aug_obj$coarse_ll - cmp_obj$coarse_ll)
    stable <- cmp_obj$coarse_ok && aug_obj$coarse_ok &&
      is.finite(lr_coarse) && is.finite(lr_raw) &&
      abs(lr_coarse - lr_raw) <= 1e-3 * max(1, abs(lr_raw))
    if (!stable) readiness$reason_codes <- c(readiness$reason_codes, "dff_quadrature_sensitivity")
  }
  df_k <- aug_obj$n_free - cmp_obj$n_free
  if (!is.finite(lr_raw) || lr_raw < -1e-7 * max(1, abs(ll_c)) || df_k < 1L)
    readiness$reason_codes <- c(readiness$reason_codes, "invalid_nested_likelihood")
  n_el_persons <- length(unique(enc_sp$person0[
    enc_sp$facet_mat0[, f_pos] %in% (block$index - 1L) & enc_sp$weight > 0
  ]))
  clusters <- vapply(block$index, function(ii) {
    length(unique(enc_sp$person0[enc_sp$facet_mat0[, f_pos] == (ii - 1L) & enc_sp$weight > 0]))
  }, numeric(1))
  if (any(!is.finite(clusters) | clusters < 2.0)) {
    readiness$reason_codes <- unique(c(readiness$reason_codes, "single_person_group"))
  }
  readiness$ready <- isTRUE(rd_cmp$ready) && isTRUE(rd_aug$ready) && !length(readiness$reason_codes)
  readiness$status <- if (readiness$ready) "ready" else "review_required"
  lr_stat <- if (readiness$ready) max(0, lr_raw) else NA_real_
  pval <- if (readiness$ready) stats::pchisq(lr_stat, df = df_k, lower.tail = FALSE) else NA_real_
  single <- if (identical(est_method, "MML") && readiness$ready)
    .mfrm_dff_single_person(enc_sp, f_pos, block$index)
  list(readiness = readiness, df = df_k, statistic = lr_stat, p = pval,
       persons = n_el_persons, clusters = clusters, single = single)
}

.mfrm_dff_next_purify_set <- function(tbl, D_cur, cand_elems, seen_keys, iter, use_sandwich = FALSE) {
  # A missing cluster test cannot authorize a split via the ordinary LRT.
  use_sw <- isTRUE(use_sandwich)
  p_col <- if (use_sw) tbl$SandwichP else tbl$pValue
  if (!any(is.finite(p_col)) || any(!is.finite(p_col[match(D_cur, tbl$Level)]))) {
    return(list(done = TRUE, converged = FALSE, D_next = D_cur,
      hist = data.frame(Iteration = iter, SplitBefore = paste(D_cur, collapse = ","),
                        Flagged = NA_character_, Added = "", Dropped = "",
                        Converged = FALSE, stringsAsFactors = FALSE)))
  }
  flag_col <- if (use_sw) tbl$SandwichFlagged else tbl$Flagged
  stat_col <- if (use_sw && "SandwichStat" %in% names(tbl)) tbl$SandwichStat else tbl$Statistic
  flagged_now <- tbl$Level[!is.na(flag_col) & flag_col]
  new_cand <- setdiff(flagged_now, D_cur)
  drop_cand <- setdiff(D_cur, flagged_now)
  if (!length(new_cand) && !length(drop_cand)) {
    return(list(done = TRUE, converged = TRUE, D_next = D_cur,
      hist = data.frame(Iteration = iter, SplitBefore = paste(D_cur, collapse = ","),
                        Flagged = paste(flagged_now, collapse = ","),
                        Added = "", Dropped = "", Converged = TRUE, stringsAsFactors = FALSE)))
  }
  D_next <- intersect(D_cur, flagged_now)
  added <- ""
  if (length(new_cand) > 0L && length(D_next) < (length(cand_elems) - 1L)) {
    idx <- match(new_cand, tbl$Level)
    ord <- order(p_col[idx], -stat_col[idx])
    added <- new_cand[ord[1L]]
    D_next <- c(D_next, added)
  }
  next_key <- paste(sort(match(D_next, cand_elems)), collapse = ",")
  cycled <- next_key %in% seen_keys
  capped <- length(new_cand) > 0L && !nzchar(added)
  done <- cycled || capped
  list(done = done, converged = FALSE, D_next = D_next,
       hist = data.frame(Iteration = iter, SplitBefore = paste(D_cur, collapse = ","),
                         Flagged = paste(flagged_now, collapse = ","),
                         Added = added, Dropped = paste(drop_cand, collapse = ","),
                         Converged = FALSE, stringsAsFactors = FALSE))
}

.mfrm_dff_omnibus <- function(fit, enc0, orig_df, st, facet, group, method, df_method,
                              min_obs, p_adjust, threads, repeated, ref_lvl, g_order,
                              keep, row_idx, d_work, g_chr, group_labels, source_readiness, f_sign,
                              purify = FALSE, anchor_levels = NULL) {
  G <- length(g_order)
  usage <- rep("missing_group", length(keep))
  usage[row_idx] <- "included"
  row_usage <- data.frame(CalibrationRow = enc0$retained_rows %||% rep(NA_integer_, enc0$n_obs),
                          Group = group_labels, Usage = usage, stringsAsFactors = FALSE)
  grp_fac <- factor(g_chr, levels = g_order)
  f_vals <- as.character(d_work[[facet]])
  all_elems <- .mfrm_sort_levels(as.character(orig_df[[facet]]))
  elem <- factor(f_vals, levels = all_elems)
  tab_eg <- table(elem, grp_fac)
  first <- !duplicated(data.frame(elem, grp_fac, person = d_work[[enc0$person_col]]))
  people <- table(elem[first], grp_fac[first])
  again <- duplicated(data.frame(elem, person = d_work[[enc0$person_col]]))
  rep_within <- tabulate(as.integer(elem[again]), nbins = length(all_elems)) > 0L

  n_el <- length(all_elems)
  g_obs_n <- integer(n_el)
  g_elig_n <- integer(n_el)
  obs_tot <- integer(n_el)
  obs_min <- integer(n_el)
  per_tot <- integer(n_el)
  per_min <- integer(n_el)
  elig_ok <- logical(n_el)
  elig_rsn <- character(n_el)
  elig_grps <- character(n_el)
  obs_groups_list <- vector("list", n_el)
  for (i in seq_len(n_el)) {
    oe <- as.integer(tab_eg[i, ])
    pe <- as.integer(people[i, ])
    pres <- oe > 0L
    met <- oe >= min_obs
    g_obs_n[i] <- sum(pres)
    g_elig_n[i] <- sum(met)
    obs_tot[i] <- sum(oe)
    per_tot[i] <- sum(pe)
    obs_min[i] <- if (any(pres)) min(oe[pres]) else 0L
    per_min[i] <- if (any(pres)) min(pe[pres]) else 0L
    elig_ok[i] <- sum(met) >= 2L && all(oe[pres] >= min_obs)
    elig_rsn[i] <- if (elig_ok[i]) "" else if (!any(pres)) "no_selected_ratings" else
      if (sum(pres) == 1L) "single_group_only" else "below_min_obs"
    obs_groups_list[[i]] <- g_order[pres]
    elig_grps[i] <- if (elig_ok[i]) paste(g_order[pres], collapse = ", ") else ""
  }
  eligibility <- data.frame(
    Level = all_elems, GroupsTotal = G, GroupsObserved = g_obs_n, GroupsEligible = g_elig_n,
    ObsTotal = obs_tot, ObsMin = obs_min, PersonsTotal = per_tot, PersonsMin = per_min,
    MinObs = as.integer(min_obs), RepeatedWithinPerson = rep_within,
    Eligible = elig_ok, Reason = elig_rsn, EligibleGroups = elig_grps,
    stringsAsFactors = FALSE
  )
  if (!is.null(anchor_levels)) {
    bad_anc <- setdiff(anchor_levels, all_elems)
    if (length(bad_anc))
      stop("Unknown `anchor_levels` for facet '", facet, "': ", paste(bad_anc, collapse = ", "), ".", call. = FALSE)
    is_anc <- all_elems %in% anchor_levels
    if (any(is_anc & !eligibility$Eligible)) {
      stop("Every level in `anchor_levels` must be eligible across at least 2 observed groups (not eligible: ",
           paste(all_elems[is_anc & !eligibility$Eligible], collapse = ", "), ").", call. = FALSE)
    }
    eligibility$Eligible[is_anc] <- FALSE
    eligibility$Reason[is_anc] <- "designated_anchor"
    elig_ok <- eligibility$Eligible
  }
  support <- .mfrm_dff_support(elem, grp_fac, d_work[[enc0$person_col]], first,
    enc0$score0[row_idx], .mfrm_rating_values(enc0), people, tab_eg, min_obs)
  cand_idx <- which(elig_ok)
  cand_elems <- all_elems[cand_idx]
  if (!length(cand_elems)) {
    msg <- if (!is.null(anchor_levels)) {
      sprintf("No testable elements of facet '%s' remain outside `anchor_levels`.", facet)
    } else {
      sprintf("No elements of facet '%s' meet `min_obs` = %d across at least 2 observed groups (%s).",
              facet, min_obs, paste(g_order, collapse = ", "))
    }
    stop(errorCondition(msg, class = "mfrm_dff_no_eligible", eligibility = eligibility,
                        mh_persons = if (method == "mh") .mfrm_mh_persons_multi(all_elems, g_order, people),
                        support = support, repeated = repeated, row_usage = row_usage,
                        method = method, p_adjust = p_adjust, facet = facet, group = group,
                        reference = ref_lvl, focal = NULL, design = "multigroup", groups = g_order))
  }

  family_hold <- .mfrm_dff_family_hold(fit, method, repeated, eligibility)
  finish_mg <- function(result) {
    raw_mh_reason <- if (method == "mh") result$table$InferenceReason else NULL
    if (!method %in% c("mml_lrt", "cml_lrt")) {
      result$table <- .mfrm_screen_bias(result$table, source_readiness, .mfrm_dff_inference_fields)
      if (NROW(result$pairwise)) {
        result$pairwise <- .mfrm_screen_bias(result$pairwise, source_readiness, .mfrm_dff_inference_fields)
      }
    }
    if (method == "mh" && isTRUE(source_readiness$ready)) {
      sc <- result$strata_counts
      reason <- result$table$InferenceReason
      no_plan <- sc$SharedPlans == 0L
      no_str <- sc$SharedStrata == 0L & !no_plan
      no_var <- sc$UsableStrata == 0L & !no_plan & !no_str
      disc <- !no_plan & !no_str & !no_var & raw_mh_reason %in% "mh_group_strata_disconnected"
      reason[no_plan] <- "no_common_rating_plan"
      reason[no_str] <- "no_common_strata"
      reason[no_var] <- "no_within_stratum_variation"
      reason[disc] <- "mh_group_strata_disconnected"
      result$table$InferenceReason <- reason
    }
    if (method == "logistic") {
      result$logistic_audit <- 1L
      failed <- nzchar(result$table$LogitReason)
      reason <- result$table$LogitReason[failed]
      if (!isTRUE(source_readiness$ready) && any(failed))
        reason <- paste(result$table$InferenceReason[failed], reason, sep = "; ")
      result$table$InferenceReason[failed] <- reason
      result$table$LogitReason <- NULL
      if (!any(nzchar(result$table$NonUniformReason))) result$table$NonUniformReason <- NULL
    }
    result$repeated <- repeated
    if (!is.null(family_hold)) {
      result$table <- .mfrm_withhold_dff(result$table, family_hold)
      result$pairwise <- .mfrm_withhold_dff(result$pairwise, family_hold)
    }
    if (NROW(result$group_estimates))
      result$group_estimates <- .mfrm_dff_group_estimates(result$group_estimates, result$table)
    result$table$pAdj <- stats::p.adjust(result$table$pValue, method = p_adjust)
    result$table$Flagged <- ifelse(is.finite(result$table$pAdj), result$table$pAdj < 0.05, NA)
    if ("SandwichP" %in% names(result$table)) {
      result$table$SandwichPAdj <- stats::p.adjust(result$table$SandwichP, method = p_adjust)
      result$table$SandwichFlagged <- ifelse(is.finite(result$table$SandwichPAdj),
                                             result$table$SandwichPAdj < 0.05, NA)
    }
    adj <- .mfrm_dff_pairwise_adjust(result$pairwise %||% data.frame(), result$table, p_adjust)
    result$table <- adj$omnibus
    result$pairwise <- adj$pairwise
    result$omnibus <- result$table
    result$design <- "multigroup"
    result$groups <- g_order
    result$p_adjust <- p_adjust
    result$row_usage <- row_usage
    result$eligibility <- eligibility
    result$support <- support
    result$source_readiness <- source_readiness
    result$facet_sign <- f_sign
    result$sign_note <- if (method == "mh") sprintf(
      "Omnibus CMH mean-score test across %d groups (%s). Pairwise Contrast is stratified score difference in points (%s).",
      G, paste(g_order, collapse = ", "),
      if (!is.na(f_sign) && f_sign > 0) "Focal minus Reference; positive = higher scores for Focal"
      else "Reference minus Focal; positive = higher scores for Reference"
    ) else sprintf(
      "Omnibus test across %d groups (%s). Pairwise Contrast = Focal - Reference in logits%s.",
      G, paste(g_order, collapse = ", "),
      if (!is.na(f_sign) && f_sign > 0) " (Sign = +1: positive = more lenient/easier for Focal)"
      else " (positive = stricter/harder for Focal, i.e., lower expected scores)"
    )
    result
  }

  orient_sign <- if (is.finite(f_sign) && f_sign > 0) 1.0 else -1.0

  # 1. Multi-group RajuSA-Welch (fixed-calibration Welch omnibus F + pairwise)
  if (identical(method, "raju_welch")) {
    ctx_col <- tail(make.unique(c(names(d_work), enc0$facets, ".dff_grp_dummy")), 1L)
    d_aug <- d_work
    d_aug[[ctx_col]] <- as.character(grp_fac)
    bfit <- fit
    eb <- enc0
    ii <- row_idx
    for (nm in c("person0", "score0", "weight", "step_group0")) eb[[nm]] <- eb[[nm]][ii]
    eb$facet_mat0 <- eb$facet_mat0[ii, , drop = FALSE]
    eb$retained_data <- d_aug
    eb$n_obs <- nrow(d_aug)
    eb$facets <- c(eb$facets, ctx_col)
    eb$base_facets <- c(eb$base_facets, ctx_col)
    eb$facet_levels[[ctx_col]] <- g_order
    eb$facet_n_levels <- c(eb$facet_n_levels, G)
    eb$facet_signs <- c(eb$facet_signs, -1)
    eb$facet_dummy <- c(eb$facet_dummy, 1L)
    eb$facet_noncenter <- c(eb$facet_noncenter, 0L)
    eb$facet_is_interaction <- c(eb$facet_is_interaction %||% integer(length(enc0$facets)), 0L)
    eb$has_custom_facet_map <- c(eb$has_custom_facet_map, 0L)
    eb$custom_facet_q <- c(eb$custom_facet_q, 0L)
    for (nm in c("anchor_fixed", "custom_facet_anchored")) eb[[nm]][[length(eb$facets)]] <- integer(G)
    for (nm in c("anchor_val", "custom_facet_d0")) eb[[nm]][[length(eb$facets)]] <- numeric(G)
    eb$custom_facet_B[[length(eb$facets)]] <- matrix(0, G, 0L)
    eb$facet_mat0 <- cbind(eb$facet_mat0, as.integer(grp_fac) - 1L)
    dummy <- fit$facets[rep(1L, G), , drop = FALSE]
    dummy$Facet <- ctx_col; dummy$Level <- g_order
    dummy$Estimate <- 0; dummy$Sign <- -1
    bfit$facets <- rbind(fit$facets, dummy)
    bfit$encoding <- eb
    bfit$alpha_obs <- fit$alpha_obs[ii]
    b_res <- .mfrm_estimate_bias_cpp(
      bfit, facet_a = facet, facet_b = ctx_col,
      method = "local", df_method = df_method, p_adjust = p_adjust
    )
    cells_all <- b_res$table
    pw_all <- b_res$pairwise
    omni_rows <- vector("list", length(cand_idx))
    ge_rows <- list()
    pw_rows <- list()
    for (k in seq_along(cand_idx)) {
      ci <- cand_idx[k]
      el <- all_elems[ci]
      g_el <- obs_groups_list[[ci]]
      G_e <- length(g_el)
      cl_el <- cells_all[cells_all$LevelA == el & cells_all$LevelB %in% g_el, , drop = FALSE]
      cl_el <- cl_el[match(g_el, cl_el$LevelB), , drop = FALSE]
      ge_rows[[k]] <- data.frame(
        Facet = facet, Level = el, Group = g_el, Obs = cl_el$ObsCount,
        Estimate = cl_el$TargetMeasure, SE = cl_el$BiasSE,
        CellStatus = cl_el$CellStatus, CrossedExpected = cl_el$CrossedExpected,
        stringsAsFactors = FALSE
      )
      pw_el <- pw_all[pw_all$TargetLevel == el & pw_all$Context1 %in% g_el & pw_all$Context2 %in% g_el, , drop = FALSE]
      # Canonicalize pair orientation as Focal (later in g_el) - Reference (earlier in g_el)
      o1 <- match(pw_el$Context1, g_el)
      o2 <- match(pw_el$Context2, g_el)
      flip <- o1 < o2
      ref_p <- ifelse(flip, pw_el$Context1, pw_el$Context2)
      foc_p <- ifelse(flip, pw_el$Context2, pw_el$Context1)
      est_r <- ifelse(flip, pw_el$Measure1, pw_el$Measure2)
      est_f <- ifelse(flip, pw_el$Measure2, pw_el$Measure1)
      n_r <- ifelse(flip, pw_el$Obs1, pw_el$Obs2)
      n_f <- ifelse(flip, pw_el$Obs2, pw_el$Obs1)
      delta <- est_f - est_r
      t_val <- ifelse(is.finite(pw_el$ContrastSE) & pw_el$ContrastSE > 0, delta / pw_el$ContrastSE, NA_real_)
      p_val <- ifelse(is.finite(t_val) & is.finite(pw_el$df) & pw_el$df > 0,
                      2.0 * stats::pt(-abs(t_val), df = pw_el$df), NA_real_)
      pw_df_k <- data.frame(
        Facet = facet, Level = el, ReferenceGroup = ref_p, FocalGroup = foc_p,
        ObsRef = n_r, ObsFocal = n_f,
        EstRef = est_r, EstFocal = est_f, Contrast = delta, SE = pw_el$ContrastSE,
        Statistic = t_val, df = pw_el$df, dfUnrounded = pw_el$dfUnrounded,
        CrossedExpected = pw_el$CrossedExpected,
        pValue = p_val,
        InferenceStatus = pw_el$InferenceStatus %||% ifelse(is.finite(p_val), "ready", "review_required"),
        InferenceReason = pw_el$InferenceReason %||% rep("", nrow(pw_el)),
        Method = b_res$test_label,
        stringsAsFactors = FALSE
      )
      pw_df_k <- pw_df_k[order(match(pw_df_k$ReferenceGroup, g_el), match(pw_df_k$FocalGroup, g_el)), , drop = FALSE]
      pw_rows[[k]] <- pw_df_k
      pair_df_2 <- if (G_e == 2L && identical(df_method, "facets") && nrow(pw_df_k) == 1L) pw_df_k$df[1L] else NULL
      w_res <- .mfrm_dff_welch_omnibus(cl_el$TargetMeasure, cl_el$BiasSE, cl_el$ObsCount, df_method, pair_df_2)
      cell_ok <- is.finite(w_res$stat) && is.finite(w_res$p)
      rsn <- if (cell_ok) "" else {
        bad <- unique(cl_el$InferenceReason[!is.na(cl_el$InferenceReason) & nzchar(cl_el$InferenceReason)])
        if (!length(bad)) bad <- unique(cl_el$CellStatus[!is.finite(cl_el$BiasSE) | cl_el$BiasSE <= 0])
        if (length(bad)) paste(bad, collapse = "; ") else "cell_estimate_unavailable"
      }
      omni_rows[[k]] <- data.frame(
        Facet = facet, Level = el, GroupsTested = G_e, ObsTotal = sum(cl_el$ObsCount),
        CrossedExpected = any(cl_el$CrossedExpected %in% TRUE),
        Statistic = w_res$stat, df = w_res$df1, df2 = w_res$df2,
        pValue = w_res$p,
        InferenceStatus = if (cell_ok) "ready" else "review_required",
        InferenceReason = rsn,
        Method = "Welch Omnibus F (Fixed Calibration)",
        stringsAsFactors = FALSE
      )
    }
    tbl <- do.call(rbind, omni_rows)
    rownames(tbl) <- NULL
    pw_tbl <- do.call(rbind, pw_rows)
    rownames(pw_tbl) <- NULL
    ge_tbl <- do.call(rbind, ge_rows)
    rownames(ge_tbl) <- NULL
    return(finish_mg(structure(
      list(method = "raju_welch", facet = facet, group = group,
           reference = ref_lvl, focal = NULL, table = tbl,
           pairwise = pw_tbl, group_estimates = ge_tbl),
      class = "mfrm_dff"
    )))
  }

  # 2. Multi-group Parallel Warm-Started C++ Split-Element MML-LRT & CML-LRT
  if (method %in% c("mml_lrt", "cml_lrt")) {
    est_method <- if (identical(method, "mml_lrt")) "MML" else "CML"
    f_pos <- match(facet, enc0$base_facets)
    obs_groups_map <- stats::setNames(obs_groups_list, all_elems)
    refits <- .mfrm_dff_refits(fit, enc0, d_work, grp_fac, facet, all_elems, cand_elems,
                                obs_groups_map, est_method, f_pos, .mfrm_threads(threads),
                                reuse = purify && is.null(family_hold))
    if (!is.null(refits$hold)) family_hold <- paste(c(family_hold, refits$hold), collapse = "; ")

    eval_mg_set <- function(D_cur) {
      models <- if (is.null(refits$hold)) refits$split_models(D_cur)
      bg_obj <- models$background
      spec_map <- models$alternatives
      omni_rows <- vector("list", length(cand_idx))
      ge_rows <- vector("list", length(cand_idx))
      pw_rows <- vector("list", length(cand_idx))
      for (k in seq_along(cand_idx)) {
        ci <- cand_idx[k]
        el <- all_elems[ci]
        g_el <- obs_groups_list[[ci]]
        G_e <- length(g_el)
        in_d <- el %in% D_cur
        if (!is.null(refits$hold) || isTRUE(spec_map[[k]]$no_anchor)) {
          omni_na <- data.frame(
            Facet = facet, Level = el, GroupsTested = G_e, ObsTotal = sum(as.numeric(tab_eg[el, g_el])),
            Statistic = NA_real_, df = NA_integer_, pValue = NA_real_,
            stringsAsFactors = FALSE
          )
          if (identical(est_method, "MML")) {
            omni_na$SandwichStat <- NA_real_
            omni_na$SandwichF <- NA_real_
            omni_na$SandwichDf1 <- NA_integer_
            omni_na$SandwichDf2 <- NA_real_
            omni_na$SandwichP <- NA_real_
            omni_na$SandwichReason <- ""
          }
          omni_na$Method <- toupper(method)
          omni_na$InferenceStatus <- "review_required"
          omni_na$InferenceReason <- if (is.null(refits$hold)) "no_remaining_anchor_element" else family_hold
          omni_rows[[k]] <- omni_na
          ge_rows[[k]] <- data.frame(
            Facet = facet, Level = el, Group = g_el, Obs = as.numeric(tab_eg[el, g_el]),
            Estimate = NA_real_, SE = NA_real_, stringsAsFactors = FALSE
          )
          pairs <- utils::combn(G_e, 2L)
          pw_na <- data.frame(
            Facet = facet, Level = el, ReferenceGroup = g_el[pairs[1L, ]], FocalGroup = g_el[pairs[2L, ]],
            ObsRef = as.numeric(tab_eg[el, g_el[pairs[1L, ]]]), ObsFocal = as.numeric(tab_eg[el, g_el[pairs[2L, ]]]),
            EstRef = NA_real_, EstFocal = NA_real_, Contrast = NA_real_,
            SE = NA_real_, SandwichSE = NA_real_, Statistic = NA_real_, df = Inf,
            pValue = NA_real_, stringsAsFactors = FALSE
          )
          if (identical(est_method, "MML")) {
            pw_na$SandwichDf <- NA_real_
            pw_na$SandwichP <- NA_real_
            pw_na$SandwichReason <- ""
          }
          pw_na$Method <- paste(est_method, "Wald z")
          pw_na$InferenceStatus <- "review_required"
          pw_na$InferenceReason <- if (is.null(refits$hold)) "no_remaining_anchor_element" else family_hold
          pw_rows[[k]] <- pw_na
          next
        }
        aug_obj <- if (in_d) bg_obj else spec_map[[k]]
        cmp_obj <- if (in_d) spec_map[[k]] else bg_obj
        enc_sp <- aug_obj$enc
        block <- aug_obj$blocks[[el]]
        est_sp <- block$estimate
        cm_sp <- block$model
        cs_sp <- block$sandwich
        idx_sp <- seq_along(est_sp)
        test <- .mfrm_dff_compare_models(aug_obj, cmp_obj, block, f_pos, est_method)
        readiness <- test$readiness
        df_k <- test$df
        lr_stat <- test$statistic
        pval <- test$p
        n_el_persons <- test$persons
        mg_clusters <- test$clusters
        single <- any(test$single)
        sw_omni <- if (identical(est_method, "MML") && readiness$ready && !single &&
                       is.matrix(cs_sp) && nrow(cs_sp) >= max(idx_sp)) {
          .mfrm_dff_sandwich_omnibus(est_sp[idx_sp], cs_sp[idx_sp, idx_sp, drop = FALSE],
                                     group_clusters = mg_clusters,
                                     n_clusters = n_el_persons)
        } else list(stat = NA_real_, f_stat = NA_real_, p = NA_real_,
                    df1 = NA_integer_, df2 = NA_real_, se_adj = NA_real_)

        omni_df_k <- data.frame(
          Facet = facet, Level = el, GroupsTested = G_e, ObsTotal = sum(as.numeric(tab_eg[el, g_el])),
          Statistic = lr_stat, df = df_k, pValue = pval, stringsAsFactors = FALSE
        )
        if (identical(est_method, "MML")) {
          omni_df_k$SandwichStat <- sw_omni$stat
          omni_df_k$SandwichF <- sw_omni$f_stat
          omni_df_k$SandwichDf1 <- as.integer(sw_omni$df1)
          omni_df_k$SandwichDf2 <- as.numeric(sw_omni$df2)
          omni_df_k$SandwichP <- sw_omni$p
          omni_df_k$SandwichReason <- if (single) "single_person_facet" else ""
        }
        omni_df_k$Method <- toupper(method)
        omni_rows[[k]] <- .mfrm_screen_table(
          omni_df_k, readiness,
          intersect(c("Statistic", "pValue", "SandwichStat", "SandwichF",
                      "SandwichDf1", "SandwichDf2", "SandwichP"), names(omni_df_k))
        )

        ge_se <- vapply(idx_sp, function(ii) {
          vv <- cm_sp[ii, ii]
          if (is.finite(vv) && vv > 0) sqrt(vv) else NA_real_
        }, numeric(1))
        ge_rows[[k]] <- data.frame(
          Facet = facet, Level = el, Group = g_el, Obs = as.numeric(tab_eg[el, g_el]),
          Estimate = est_sp[idx_sp], SE = ge_se, stringsAsFactors = FALSE
        )

        pairs <- utils::combn(G_e, 2L)
        pk_list <- vector("list", ncol(pairs))
        for (pi in seq_len(ncol(pairs))) {
          a <- pairs[1L, pi]; b <- pairs[2L, pi]
          ia <- idx_sp[a]; ib <- idx_sp[b]
          delta <- est_sp[ib] - est_sp[ia]
          v_mod <- cm_sp[ib, ib] + cm_sp[ia, ia] - 2.0 * cm_sp[ib, ia]
          se_mod <- if (is.finite(v_mod) && v_mod > 0) sqrt(v_mod) else NA_real_
          se_sw <- NA_real_
          if (identical(est_method, "MML") && nrow(cs_sp) >= max(ia, ib)) {
            v_sw <- cs_sp[ib, ib] + cs_sp[ia, ia] - 2.0 * cs_sp[ib, ia]
            if (is.finite(v_sw) && v_sw > 0) se_sw <- sqrt(v_sw)
          }
          z_val <- if (is.finite(se_mod) && se_mod > 0) delta / se_mod else NA_real_
          p_pw <- if (is.finite(z_val)) 2.0 * stats::pnorm(-abs(z_val)) else NA_real_
          n_pair_persons <- length(unique(enc_sp$person0[
            enc_sp$facet_mat0[, f_pos] %in% (block$index[c(ia, ib)] - 1L) & enc_sp$weight > 0
          ]))
          readiness_pw <- readiness
          if (any(!is.finite(mg_clusters[c(a, b)]) | mg_clusters[c(a, b)] < 2.0)) {
            readiness_pw$reason_codes <- unique(c(readiness_pw$reason_codes, "single_person_group"))
            readiness_pw$ready <- FALSE
            readiness_pw$status <- "review_required"
          }
          p_sw <- NA_real_
          df_sw <- NA_real_
          single_pair <- isTRUE(test$single[pi])
          if (single_pair) se_sw <- NA_real_
          if (identical(est_method, "MML") && readiness_pw$ready && !single_pair &&
              is.matrix(cs_sp) && nrow(cs_sp) >= max(ia, ib)) {
            sw_pair <- .mfrm_dff_sandwich_omnibus(
              est_sp[c(ia, ib)],
              cs_sp[c(ia, ib), c(ia, ib), drop = FALSE],
              group_clusters = mg_clusters[c(a, b)],
              n_clusters = n_pair_persons
            )
            if (is.finite(sw_pair$se_adj)) se_sw <- sw_pair$se_adj
            df_sw <- as.numeric(sw_pair$df2)
            p_sw <- sw_pair$p
          }
          pw_df_row <- data.frame(
            Facet = facet, Level = el, ReferenceGroup = g_el[a], FocalGroup = g_el[b],
            ObsRef = as.numeric(tab_eg[el, g_el[a]]), ObsFocal = as.numeric(tab_eg[el, g_el[b]]),
            EstRef = est_sp[ia], EstFocal = est_sp[ib], Contrast = delta,
            SE = se_mod, SandwichSE = se_sw, Statistic = z_val, df = Inf,
            pValue = p_pw, stringsAsFactors = FALSE
          )
          if (identical(est_method, "MML")) {
            pw_df_row$SandwichDf <- df_sw
            pw_df_row$SandwichP <- p_sw
            pw_df_row$SandwichReason <- if (single_pair) "single_person_facet" else ""
          }
          pw_df_row$Method <- paste(est_method, "Wald z")
          pk_list[[pi]] <- .mfrm_screen_table(
            pw_df_row, readiness_pw,
            intersect(c("SE", "SandwichSE", "Statistic", "pValue", "SandwichDf", "SandwichP"),
                      names(pw_df_row))
          )
        }
        pw_rows[[k]] <- do.call(rbind, pk_list)
      }
      tbl_out <- do.call(rbind, omni_rows)
      rownames(tbl_out) <- NULL
      tbl_out$pAdj <- stats::p.adjust(tbl_out$pValue, method = p_adjust)
      tbl_out$Flagged <- ifelse(is.finite(tbl_out$pAdj), tbl_out$pAdj < 0.05, NA)
      if ("SandwichP" %in% names(tbl_out)) {
        tbl_out$SandwichPAdj <- stats::p.adjust(tbl_out$SandwichP, method = p_adjust)
        tbl_out$SandwichFlagged <- ifelse(is.finite(tbl_out$SandwichPAdj),
                                          tbl_out$SandwichPAdj < 0.05, NA)
      }
      pw_out <- do.call(rbind, pw_rows)
      rownames(pw_out) <- NULL
      ge_out <- do.call(rbind, ge_rows)
      rownames(ge_out) <- NULL
      list(table = tbl_out, pairwise = pw_out, group_estimates = ge_out)
    }

    purif_info <- if (purify && !is.null(family_hold))
      list(enabled = FALSE, iterations = 0L, reason = family_hold)
    if (!is.null(anchor_levels)) {
      # min_obs controls which hypotheses are reported, never the common scale.
      free <- setdiff(all_elems[rowSums(tab_eg > 0L) > 1L], anchor_levels)
      ev <- eval_mg_set(free)
      tbl <- ev$table; pw_tbl <- ev$pairwise; ge_tbl <- ev$group_estimates
    } else if (purify && is.null(family_hold)) {
      use_sw_purify <- identical(est_method, "MML") && any(rep_within[cand_idx])
      D_cur <- character(0)
      seen_keys <- character(0)
      hist_rows <- list()
      max_iter <- 5L
      conv <- FALSE
      for (iter in seq.int(0L, max_iter)) {
        key <- paste(sort(match(D_cur, cand_elems)), collapse = ",")
        seen_keys <- c(seen_keys, key)
        ev <- eval_mg_set(D_cur)
        tbl <- ev$table; pw_tbl <- ev$pairwise; ge_tbl <- ev$group_estimates
        upd <- .mfrm_dff_next_purify_set(tbl, D_cur, cand_elems, seen_keys, iter,
                                         use_sandwich = use_sw_purify)
        hist_rows[[iter + 1L]] <- upd$hist
        if (isTRUE(upd$done)) {
          conv <- isTRUE(upd$converged)
          break
        }
        if (iter == max_iter) break
        D_cur <- upd$D_next
      }
      purif_info <- list(
        enabled = TRUE,
        criterion = if (use_sw_purify) "sandwich" else "lrt",
        iterations = length(hist_rows) - 1L, converged = conv,
        split_elements = D_cur, anchor_elements = setdiff(cand_elems, D_cur),
        history = do.call(rbind, hist_rows)
      )
    } else {
      ev <- eval_mg_set(character(0))
      tbl <- ev$table; pw_tbl <- ev$pairwise; ge_tbl <- ev$group_estimates
    }

    return(finish_mg(structure(
      list(method = method, facet = facet, group = group,
           reference = ref_lvl, focal = NULL, loglik_base = refits$loglik,
           quadrature_orders = refits$orders,
           base_readiness = refits$readiness, table = tbl,
           pairwise = pw_tbl, group_estimates = ge_tbl,
           purification = .mfrm_dff_purification(purif_info, tbl), anchor_levels = anchor_levels),
      class = "mfrm_dff"
    )))
  }

  # 3. Multi-group Stratified Generalized CMH (Mean-Score Omnibus + Pairwise)
  if (identical(method, "mh")) {
    strata <- .mfrm_mh_strata(enc0, row_idx)
    y_obs <- strata$y
    matched_mat <- matrix(NA_integer_, nrow = n_el, ncol = G)
    usable_mat <- matrix(NA_integer_, nrow = n_el, ncol = G)
    omni_rows <- vector("list", length(cand_idx))
    pw_rows <- list()
    for (k in seq_along(cand_idx)) {
      ci <- cand_idx[k]
      el <- all_elems[ci]
      g_el <- obs_groups_list[[ci]]
      g_pos <- match(g_el, g_order)
      G_e <- length(g_el)
      idx_e <- which(f_vals == el)
      y_e <- y_obs[idx_e]
      g_idx <- match(as.character(grp_fac[idx_e]), g_el)
      cmh <- .mfrm_dff_cmh_omnibus(y_e, g_idx, strata$stratum[idx_e], strata$plan[idx_e], first[idx_e], G_e)
      matched_mat[ci, g_pos] <- cmh$matched_p
      usable_mat[ci, g_pos] <- cmh$usable_p
      ok_o <- is.finite(cmh$stat) && is.finite(cmh$p) && !nzchar(cmh$reason)
      omni_rows[[k]] <- data.frame(
        Facet = facet, Level = el, GroupsTested = G_e, ObsTotal = sum(as.numeric(tab_eg[el, g_el])),
        Statistic = if (ok_o) cmh$stat else NA_real_, df = cmh$df,
        pValue = if (ok_o) cmh$p else NA_real_,
        SharedPlans = cmh$shared_plans, SharedStrata = cmh$shared_strata,
        UsableStrata = cmh$usable_strata, UsableRatings = cmh$usable_ratings,
        InferenceStatus = if (ok_o) "ready" else "review_required",
        InferenceReason = if (ok_o) "" else cmh$reason,
        Method = "Generalized CMH (Mean-Score)",
        stringsAsFactors = FALSE
      )
      pairs <- utils::combn(G_e, 2L)
      pk_list <- vector("list", ncol(pairs))
      for (pi in seq_len(ncol(pairs))) {
        a <- pairs[1L, pi]; b <- pairs[2L, pi]
        sub_p <- which(g_idx == a | g_idx == b)
        yp <- y_e[sub_p]; gp <- as.integer(g_idx[sub_p] == b); stp <- strata$stratum[idx_e[sub_p]]
        num <- 0.0; den <- 0.0; w_diff <- 0.0; w_sum <- 0.0
        for (ii in split(seq_along(sub_p), stp)) {
          n_k <- length(ii); n1 <- sum(gp[ii] == 1L); n0 <- n_k - n1
          if (n1 == 0L || n0 == 0L || n_k < 2L) next
          yk <- yp[ii]; mu_k <- mean(yk); v_k <- sum((yk - mu_k)^2) / (n_k - 1.0)
          if (v_k <= 0) next
          num <- num + (sum(yk[gp[ii] == 1L]) - n1 * mu_k)
          wt <- (as.double(n1) * as.double(n0)) / n_k
          den <- den + wt * v_k
          w_diff <- w_diff + wt * (mean(yk[gp[ii] == 1L]) - mean(yk[gp[ii] == 0L]))
          w_sum <- w_sum + wt
        }
        p_stat <- if (den > 0) (num * num) / den else NA_real_
        p_pv <- if (is.finite(p_stat)) stats::pchisq(p_stat, df = 1L, lower.tail = FALSE) else NA_real_
        smd <- if (w_sum > 0) orient_sign * (w_diff / w_sum) else NA_real_
        se_p <- if (den > 0 && w_sum > 0) sqrt(den) / w_sum else NA_real_
        pk_list[[pi]] <- data.frame(
          Facet = facet, Level = el, ReferenceGroup = g_el[a], FocalGroup = g_el[b],
          ObsRef = as.numeric(tab_eg[el, g_el[a]]), ObsFocal = as.numeric(tab_eg[el, g_el[b]]),
          Contrast = strata$scale * smd, SE = strata$scale * se_p, Statistic = p_stat, df = 1, pValue = p_pv,
          InferenceStatus = if (is.finite(p_pv)) "ready" else "review_required",
          InferenceReason = if (is.finite(p_pv)) "" else "no_within_stratum_variation",
          Method = "Mantel-Haenszel (Mean-Score)",
          stringsAsFactors = FALSE
        )
      }
      pw_rows[[k]] <- do.call(rbind, pk_list)
    }
    tbl <- do.call(rbind, omni_rows)
    counts <- c("SharedPlans", "SharedStrata", "UsableStrata", "UsableRatings")
    strata_counts <- tbl[c("Level", counts)]
    tbl[counts] <- NULL
    rownames(tbl) <- NULL
    pw_tbl <- do.call(rbind, pw_rows)
    rownames(pw_tbl) <- NULL
    mh_persons <- .mfrm_mh_persons_multi(all_elems, g_order, people, matched_mat, usable_mat)
    return(finish_mg(structure(
      list(method = "mh", facet = facet, group = group, strata_counts = strata_counts,
           mh_matching = "plan_total", mh_persons = mh_persons,
           reference = ref_lvl, focal = NULL, table = tbl, pairwise = pw_tbl),
      class = "mfrm_dff"
    )))
  }

  # 4. Multi-group Cumulative-Logit Uniform & Non-Uniform Omnibus LRT + Pairwise
  p_map <- stats::setNames(st$theta, enc0$person_levels)
  th_obs <- p_map[as.character(d_work[[enc0$person_col]])]
  y_obs <- enc0$score0[row_idx]
  omni_rows <- vector("list", length(cand_idx))
  ge_rows <- list()
  pw_rows <- list()
  for (k in seq_along(cand_idx)) {
    ci <- cand_idx[k]
    el <- all_elems[ci]
    g_el <- obs_groups_list[[ci]]
    G_e <- length(g_el)
    idx_e <- which(as.character(d_work[[facet]]) == el & is.finite(th_obs))
    ye <- y_obs[idx_e]
    ge_int <- match(as.character(grp_fac[idx_e]), g_el)
    te <- th_obs[idx_e]
    u_cats <- sort(unique(ye))
    unavail <- function(reason) {
      pairs <- utils::combn(G_e, 2L)
      list(
        omni = data.frame(
          Facet = facet, Level = el, GroupsTested = G_e, ObsTotal = sum(as.numeric(tab_eg[el, g_el])),
          Statistic = NA_real_, df = G_e - 1L,
          NonUniformStat = NA_real_, NonUniformDf = G_e - 1L, NonUniformP = NA_real_,
          pValue = NA_real_, LogitReason = reason, NonUniformReason = reason,
          Method = "Cumulative Logit Omnibus LRT",
          stringsAsFactors = FALSE
        ),
        pw = data.frame(
          Facet = facet, Level = el, ReferenceGroup = g_el[pairs[1L, ]], FocalGroup = g_el[pairs[2L, ]],
          ObsRef = as.numeric(tab_eg[el, g_el[pairs[1L, ]]]), ObsFocal = as.numeric(tab_eg[el, g_el[pairs[2L, ]]]),
          Contrast = NA_real_, SE = NA_real_, Statistic = NA_real_, df = Inf, pValue = NA_real_,
          InferenceStatus = "review_required", InferenceReason = reason,
          Method = "Cumulative Logit Wald z",
          stringsAsFactors = FALSE
        )
      )
    }
    if (length(u_cats) < 2L) {
      u <- unavail("logistic_no_score_variation"); omni_rows[[k]] <- u$omni; pw_rows[[k]] <- u$pw; next
    }
    y_int <- match(ye, u_cats)
    Kc <- length(u_cats) - 1L
    spread <- stats::sd(te)
    if (!is.finite(spread) || spread == 0) {
      u <- unavail("logistic_rank_deficient"); omni_rows[[k]] <- u$omni; pw_rows[[k]] <- u$pw; next
    }
    if (spread < 0.1 * max(1, abs(mean(te)))) te <- (te - mean(te)) / spread
    G_mat <- matrix(0.0, length(idx_e), G_e - 1L)
    for (j in seq_len(G_e - 1L)) G_mat[ge_int == (j + 1L), j] <- 1.0
    uniform <- cbind(te, G_mat)
    interaction <- cbind(te, G_mat, te * G_mat)
    reason <- .mfrm_logit_boundary(uniform, y_int, Kc)
    if (nzchar(reason)) {
      u <- unavail(reason); omni_rows[[k]] <- u$omni; pw_rows[[k]] <- u$pw; next
    }
    fit_clm <- function(X_mat) {
      q <- ncol(X_mat)
      p0 <- c(seq(-1, 1, length.out = Kc), rep(0, q))
      if (Kc > 1L) p0[2:Kc] <- log(diff(p0[1:Kc]))
      nll <- function(par) {
        cuts <- if (Kc == 1L) par[1L] else cumsum(c(par[1L], exp(par[2:Kc])))
        xb <- as.numeric(X_mat %*% par[(Kc + 1L):(Kc + q)])
        c_hi <- ifelse(y_int == Kc + 1L, Inf, cuts[pmin(Kc, y_int)] - xb)
        c_lo <- ifelse(y_int == 1L, -Inf, cuts[pmax(1L, y_int - 1L)] - xb)
        pr <- stats::plogis(c_hi) - stats::plogis(c_lo)
        if (any(!is.finite(pr) | pr <= 1e-15)) return(1e10)
        -sum(log(pr))
      }
      stats::optim(p0, nll, method = "BFGS", hessian = TRUE,
                   control = list(maxit = if (q > 3L) 500L else 300L, reltol = 1e-10))
    }
    checked <- function(X) {
      m <- tryCatch(fit_clm(X), error = function(e) NULL)
      if (is.null(m) || m$convergence != 0L || !is.finite(m$value) || m$value >= 1e9 ||
          any(!is.finite(m$par)) || any(!is.finite(m$hessian))) return(NULL)
      m$cov <- tryCatch({ chol(m$hessian); solve(m$hessian) }, error = function(e) NULL)
      if (is.null(m$cov) || any(!is.finite(m$cov)) || any(diag(m$cov) <= 0)) return(NULL)
      m
    }
    m0 <- checked(cbind(te))
    m1 <- checked(uniform)
    if (is.null(m0) || is.null(m1) || m1$value > m0$value + 1e-6) {
      u <- unavail("logistic_fit_unstable"); omni_rows[[k]] <- u$omni; pw_rows[[k]] <- u$pw; next
    }
    lr_u <- max(0.0, 2.0 * (m0$value - m1$value))
    nu_reason <- .mfrm_logit_boundary(interaction, y_int, Kc)
    lr_nu <- NA_real_
    if (!nzchar(nu_reason)) {
      m2 <- checked(interaction)
      if (is.null(m2) || m2$value > m1$value + 1e-6) nu_reason <- "logistic_fit_unstable"
      else lr_nu <- max(0.0, 2.0 * (m1$value - m2$value))
    }
    omni_rows[[k]] <- data.frame(
      Facet = facet, Level = el, GroupsTested = G_e, ObsTotal = sum(as.numeric(tab_eg[el, g_el])),
      Statistic = lr_u, df = G_e - 1L,
      NonUniformStat = lr_nu, NonUniformDf = G_e - 1L,
      NonUniformP = if (is.finite(lr_nu)) stats::pchisq(lr_nu, df = G_e - 1L, lower.tail = FALSE) else NA_real_,
      pValue = stats::pchisq(lr_u, df = G_e - 1L, lower.tail = FALSE),
      LogitReason = "", NonUniformReason = nu_reason,
      Method = "Cumulative Logit Omnibus LRT",
      stringsAsFactors = FALSE
    )
    b_idx <- Kc + 1L + seq_len(G_e - 1L)
    beta_all <- c(0.0, m1$par[b_idx]) * orient_sign
    V_all <- matrix(0.0, G_e, G_e)
    V_all[-1L, -1L] <- m1$cov[b_idx, b_idx, drop = FALSE]
    ge_rows[[length(ge_rows) + 1L]] <- data.frame(
      Facet = facet, Level = el, Group = g_el, Obs = as.numeric(tab_eg[el, g_el]),
      Estimate = beta_all, SE = c(0.0, sqrt(diag(m1$cov)[b_idx])),
      stringsAsFactors = FALSE
    )
    pairs <- utils::combn(G_e, 2L)
    pk_list <- vector("list", ncol(pairs))
    for (pi in seq_len(ncol(pairs))) {
      a <- pairs[1L, pi]; b <- pairs[2L, pi]
      delta <- beta_all[b] - beta_all[a]
      v_ab <- V_all[b, b] + V_all[a, a] - 2.0 * V_all[b, a]
      se_ab <- if (is.finite(v_ab) && v_ab > 0) sqrt(v_ab) else NA_real_
      z_ab <- if (is.finite(se_ab) && se_ab > 0) delta / se_ab else NA_real_
      p_ab <- if (is.finite(z_ab)) 2.0 * stats::pnorm(-abs(z_ab)) else NA_real_
      pk_list[[pi]] <- data.frame(
        Facet = facet, Level = el, ReferenceGroup = g_el[a], FocalGroup = g_el[b],
        ObsRef = as.numeric(tab_eg[el, g_el[a]]), ObsFocal = as.numeric(tab_eg[el, g_el[b]]),
        Contrast = delta, SE = se_ab, Statistic = z_ab, df = Inf, pValue = p_ab,
        InferenceStatus = if (is.finite(p_ab)) "ready" else "review_required",
        InferenceReason = if (is.finite(p_ab)) "" else "logistic_fit_unstable",
        Method = "Cumulative Logit Wald z",
        stringsAsFactors = FALSE
      )
    }
    pw_rows[[k]] <- do.call(rbind, pk_list)
  }
  tbl <- do.call(rbind, omni_rows)
  rownames(tbl) <- NULL
  pw_tbl <- do.call(rbind, pw_rows)
  rownames(pw_tbl) <- NULL
  ge_tbl <- if (length(ge_rows)) { tmp <- do.call(rbind, ge_rows); rownames(tmp) <- NULL; tmp } else NULL
  finish_mg(structure(
    list(method = "logistic", facet = facet, group = group,
         reference = ref_lvl, focal = NULL, table = tbl,
         pairwise = pw_tbl, group_estimates = ge_tbl),
    class = "mfrm_dff"
  ))
}

# ==============================================================================
# Affine-Subspace Model Comparison & `anova()` for `mfrm_fit` & `mfrm_fit`
# ==============================================================================

# A displayed "A:B:C" does not distinguish A x B:C from A:B x C.
# On identical observations each pair has a common zero-margin space
# (or its observed-cell restriction, with fewer degrees of freedom).
.mfrm_interactions_contained <- function(sub, sup) {
  all(vapply(sub, function(a) any(vapply(sup, function(b)
    setequal(c(a$facet_a, a$facet_b), c(b$facet_a, b$facet_b)) &&
      identical(a$q, b$q), logical(1))), logical(1)))
}

.mfrm_full_affine_space <- function(fit, ref_groups) {
  enc <- fit$encoding
  K <- enc$n_cat - 1L

  # Parameter rows, unlike free coordinates, must denote the same quantities
  # in every fit. Map both the affine origin and basis after building them
  # in the engine's own order (which determines the dependent level).
  facets <- .mfrm_order_radix(enc$base_facets)
  f_d0 <- sl_d0 <- numeric(0)
  f_B_blocks <- sl_B_blocks <- list()
  for (i in seq_along(facets)) {
    f <- facets[i]
    rows <- .mfrm_order_radix(enc$facet_levels[[f]])
    d0 <- numeric(length(rows))
    if (!enc$facet_dummy[f]) {
      if (enc$has_custom_facet_map[f]) {
        d0 <- enc$custom_facet_d0[[f]]
      } else {
        fixed <- enc$anchor_fixed[[f]] == 1L
        d0[fixed] <- enc$anchor_val[[f]][fixed]
        if (!enc$facet_noncenter[f] && enc$centering_scope == 1L && any(!fixed))
          d0[max(which(!fixed))] <- -sum(d0)
      }
    }
    f_d0 <- c(f_d0, d0[rows])
    f_B_blocks[[i]] <- .mfrm_facet_basis(enc, f, rows)
    si <- match(enc$base_facets[f], enc$slope_facets)
    if (!is.na(si)) {
      sl_d0 <- c(sl_d0, enc$slope_d0[[si]][rows])
      sl_B_blocks[[i]] <- enc$slope_B[[si]][rows, , drop = FALSE]
    } else {
      sl_d0 <- c(sl_d0, numeric(length(rows)))
      sl_B_blocks[[i]] <- matrix(0.0, length(rows), 0L)
    }
  }

  # A common ladder is repeated across owners. Pair1, Pair2, ... are local
  # indices only, so sort the two actual facet labels for a step formula.
  cells <- enc$step_design$cells
  groups <- if (enc$model_code == 0L) {
    rep.int(1L, ref_groups)
  } else if (!is.null(cells)) {
    do.call(.mfrm_order_radix, unname(as.list(cells[.mfrm_order_radix(names(cells))])))
  } else {
    .mfrm_order_radix(enc$step_owners)
  }
  steps <- rep((groups - 1L) * K, each = K) + seq_len(K)
  s_d0 <- numeric(length(steps))
  if (isTRUE(enc$has_custom_step_map)) {
    s_d0 <- enc$custom_step_d0[steps]
    s_d0[!is.finite(s_d0)] <- 0
  }
  s_B <- .mfrm_step_basis(enc, fit$xi_layout)[steps, , drop = FALSE]
  free_sigma <- enc$pop_mode == 1L && !isTRUE(enc$fix_pop_sd)
  sig_d0 <- if (free_sigma) 0.0 else log(enc$fixed_sigma)
  sig_B <- if (free_sigma) matrix(1.0, 1L, 1L) else matrix(0.0, 1L, 0L)

  # Combine block-diagonal basis
  all_blocks <- c(f_B_blocks, list(s_B), sl_B_blocks, list(sig_B))
  nr_tot <- sum(vapply(all_blocks, nrow, integer(1)))
  nc_tot <- sum(vapply(all_blocks, ncol, integer(1)))
  B_tot <- matrix(0.0, nr_tot, nc_tot)
  r_cur <- 0L
  c_cur <- 0L
  for (blk in all_blocks) {
    nr <- nrow(blk)
    nc <- ncol(blk)
    if (nr > 0L && nc > 0L) {
      B_tot[r_cur + seq_len(nr), c_cur + seq_len(nc)] <- blk
    }
    r_cur <- r_cur + nr
    c_cur <- c_cur + nc
  }
  offset_tot <- c(f_d0, s_d0, sl_d0, sig_d0)
  if (ncol(B_tot) == 0L || all(abs(B_tot) == 0)) {
    Q <- matrix(0.0, length(offset_tot), 0L)
  } else {
    sv <- svd(B_tot)
    keep <- sv$d > 1e-10 * max(1.0, sv$d[1L])
    Q <- sv$u[, keep, drop = FALSE]
  }
  list(
    offset = offset_tot,
    Q = Q,
    rank = ncol(Q),
    interactions = enc$interaction_meta
  )
}

.mfrm_compare_fits <- function(fits, labels = NULL, nested = FALSE, warn_constraints = TRUE) {
  if (length(fits) < 2L) stop("Supply at least two fitted models to compare.", call. = FALSE)
  invisible(lapply(fits, .mfrm_validate_fit))
  if (!is.logical(warn_constraints) || length(warn_constraints) != 1L || is.na(warn_constraints))
    stop("warn_constraints must be TRUE or FALSE.", call. = FALSE)
  if (is.null(labels)) labels <- paste0("Model_", seq_along(fits))
  if (!is.character(labels) || length(labels) != length(fits) || anyNA(labels))
    stop("Supply one label per compared model.", call. = FALSE)

  tbl <- data.frame(
    Model = labels,
    Family = vapply(fits, `[[`, character(1), "model"),
    Method = vapply(fits, `[[`, character(1), "method"),
    N = vapply(fits, `[[`, integer(1), "n_obs"),
    FreeParams = vapply(fits, `[[`, integer(1), "n_free_par"),
    LogLik = vapply(fits, `[[`, numeric(1), "loglik"),
    AIC = vapply(fits, `[[`, numeric(1), "aic"),
    BIC = vapply(fits, `[[`, numeric(1), "bic"),
    Converged = vapply(fits, `[[`, logical(1), "converged"),
    stringsAsFactors = FALSE
  )
  tbl$BICUnit <- ifelse(tbl$Method == "MML", "persons", "ratings")
  tbl$BIC_N <- vapply(fits, .mfrm_likelihood_n, integer(1))
  methods <- unique(tbl$Method)
  ns <- unique(tbl$N)
  same_lik <- length(methods) == 1L && methods %in% c("MML", "CML") && length(ns) == 1L &&
    all(vapply(fits[-1L], function(f) .mfrm_same_likelihood_basis(fits[[1L]], f), logical(1)))
  ready <- all(vapply(fits, function(f) .mfrm_test_readiness(f)$ready, logical(1)))
  pen_rows <- vapply(fits, .mfrm_is_penalized, logical(1))
  if (any(pen_rows)) {
    tbl$AIC[pen_rows] <- NA_real_
    tbl$BIC[pen_rows] <- NA_real_
  }
  penalized <- any(pen_rows)
  ic_reason <- if (length(methods) != 1L) {
    paste0("The estimators use different likelihoods (", paste(methods, collapse = ", "), ").")
  } else if (!methods %in% c("MML", "CML")) {
    "IC comparison requires an MML or CML likelihood."
  } else if (!same_lik) {
    "Retained observations, weights, rubric or integration settings differ."
  } else if (penalized) {
    "IC comparison requires unpenalized likelihood estimates."
  } else if (!ready) {
    reasons <- unique(unlist(lapply(fits, function(f) .mfrm_test_readiness(f)$reason_codes)))
    paste("Calibration requires review:", paste(reasons, collapse = ", "))
  } else if (any(!is.finite(c(tbl$AIC, tbl$BIC)))) {
    "One or more information criteria are unavailable."
  }
  ic_comparable <- is.null(ic_reason)
  if (ic_comparable) {
    tbl$DeltaAIC <- tbl$AIC - min(tbl$AIC)
    tbl$DeltaBIC <- tbl$BIC - min(tbl$BIC)
  } else {
    tbl$DeltaAIC <- rep(NA_real_, nrow(tbl))
    tbl$DeltaBIC <- rep(NA_real_, nrow(tbl))
  }

  lrt_df <- NULL
  lrt_status <- "not_requested"
  nesting_rel <- "unreviewed"

  if (isTRUE(nested)) {
    # A common-step or unit-slope first fit cannot establish compatibility
    # between two later PCM owners or competing slope formulas.
    same_data <- same_lik && all(utils::combn(seq_along(fits), 2L, function(i)
      .mfrm_same_observations(fits[[i[1L]]], fits[[i[2L]]], likelihood_checked = TRUE)))
    if (length(methods) != 1L || !methods %in% c("MML", "CML") || length(ns) != 1L || !same_data || !ready || penalized) {
      if (warn_constraints) warning("Nested LRT requires the same unpenalized MML or CML likelihood, identical observations and weights, and numerically eligible converged fits.", call. = FALSE)
      lrt_status <- "ineligible"
    } else {
      # Order models by FreeParams ascending
      ord <- order(tbl$FreeParams)
      ref_groups <- max(vapply(fits, function(f) f$encoding$n_step_groups, integer(1)))
      spaces <- lapply(fits[ord], .mfrm_full_affine_space, ref_groups = ref_groups)
      lbl_ord <- labels[ord]
      fp_ord <- tbl$FreeParams[ord]
      ll_ord <- tbl$LogLik[ord]

      lrt_rows <- list()
      all_ok <- TRUE
      for (k in seq_len(length(ord) - 1L)) {
        s1 <- spaces[[k]]
        s2 <- spaces[[k + 1L]]
        f1 <- fits[[ord[k]]]
        f2 <- fits[[ord[k + 1L]]]
        in_12 <- mfrm_affine_subspace_contained(s1, s2) && .mfrm_interactions_contained(s1$interactions, s2$interactions) &&
          .mfrm_mean_space_contained(f1, f2)
        in_21 <- mfrm_affine_subspace_contained(s2, s1) && .mfrm_interactions_contained(s2$interactions, s1$interactions) &&
          .mfrm_mean_space_contained(f2, f1)
        df_diff <- fp_ord[k + 1L] - fp_ord[k]
        if (in_12 && in_21 && df_diff == 0L) {
          nesting_rel <- "equivalent"
          lrt_status <- "ineligible"
          all_ok <- FALSE
          if (warn_constraints) warning("Models span equivalent parameter subspaces (0 restrictions).", call. = FALSE)
          break
        }
        if (!in_12 || df_diff < 1L) {
          nesting_rel <- "not_nested"
          lrt_status <- "ineligible"
          all_ok <- FALSE
          if (warn_constraints) warning("Affine parameter subspaces of compared models are not nested.", call. = FALSE)
          break
        }
        lr <- 2 * (ll_ord[k + 1L] - ll_ord[k])
        if (!is.finite(lr) || lr < -1e-7 * max(1, abs(ll_ord[k]))) {
          all_ok <- FALSE
          lrt_status <- "ineligible"
          if (warn_constraints) warning("The larger model has a lower maximized likelihood; LRT unavailable. Review optimization and integration.", call. = FALSE)
          break
        }
        chisq <- max(0, lr)
        lrt_rows[[k]] <- data.frame(
          Simpler = lbl_ord[k],
          Complex = lbl_ord[k + 1L],
          FreeParamsSimpler = fp_ord[k],
          FreeParamsComplex = fp_ord[k + 1L],
          df = df_diff,
          ChiSq = chisq,
          pValue = stats::pchisq(chisq, df = df_diff, lower.tail = FALSE),
          stringsAsFactors = FALSE
        )
      }
      if (all_ok && length(lrt_rows) > 0L) {
        lrt_df <- do.call(rbind, lrt_rows)
        lrt_status <- "computed"
        nesting_rel <- "nested"
      }
    }
  } else if (!ic_comparable && isTRUE(warn_constraints)) {
    warning("Information-criterion differences (DeltaAIC/DeltaBIC) unavailable. ", ic_reason, call. = FALSE)
  }

  structure(
    list(
      table = tbl,
      lrt = lrt_df,
      comparison_basis = list(
        ic_comparable = ic_comparable,
        ic_reason = ic_reason,
        lrt_status = lrt_status,
        nesting_review = list(relation = nesting_rel, eligible = identical(lrt_status, "computed"))
      )
    ),
    class = "mfrm_comparison"
  )
}


anova.mfrm_fit <- function(object, ..., nested = TRUE) {
 .mfrm_validate_fit(object)
 fits <- c(list(object),list(...))
 expressions <- c(list(substitute(object)),as.list(substitute(list(...)))[-1L])
 if (any(vapply(fits, inherits, logical(1), "mfrm_testlet")))
   return(.testlet_compare_models(fits, vapply(expressions, deparse1, character(1)), nested))
 .mfrm_compare_fits(fits, labels=vapply(expressions,deparse1,character(1)),nested=nested)
}

# ==============================================================================
# Unified `interrater_agreement()` (Exact, Kappa, Gwet's AC2, Krippendorff's alpha, ICC)
# ==============================================================================




































interrater_agreement <- function(data, person = "Person", rater = "Rater", score = "Score", context_facets = NULL,
    unit = NULL, categories = NULL, metric = c("all", "exact", "kappa", "gwet_ac2", "krippendorff_alpha",
        "icc"), weights = c("quadratic", "linear", "unweighted"), model_expected = FALSE,
    reference = NULL, reference_score = score, by = NULL) {
    if (is.null(reference) && (!missing(reference_score) || !is.null(by)))
        stop("Supply a reference table to use reference_score or by.", call. = FALSE)
    if (isTRUE(model_expected) && !inherits(data, "mfrm_fit"))
        stop("model_expected requires a fitted unified-engine calibration.", call. = FALSE)
    metric <- match.arg(metric)
    has_unit <- !is.null(unit)
    if (has_unit) {
        if (!is.character(unit) || length(unit) < 1L || anyNA(unit) || any(!nzchar(trimws(unit))))
            stop("`unit` must be a non-empty character vector of column names.", call. = FALSE)
    }
    miss_person <- missing(person)
    miss_rater <- missing(rater)
    miss_score <- missing(score)
    miss_context <- missing(context_facets)
    if (inherits(data, "mfrm_fit")) {
        enc <- data$encoding
        if (miss_score)
            score <- enc$score_col
        if (!miss_rater || is.null(reference) || (!has_unit && miss_context))
            rater <- .mfrm_rater_name(data, if (!miss_rater) rater, "rater")
        if (has_unit) {
            person <- unit[1L]
            context_facets <- if (length(unit) >= 2L) unit[-1L] else character(0)
        }
        else {
            if (miss_person)
                person <- enc$person_col
            if (miss_context && is.null(context_facets))
                context_facets <- setdiff(enc$base_facets, rater)
        }
        df <- .mfrm_original_ratings(enc)
        if (is.null(enc$rating_levels) && identical(score, enc$score_col) && is.numeric(df[[score]])) {
            # Preserve substantive discrepancies for the model-support check.
            category <- enc$rating_min + enc$score0
            close <- which(abs(as.double(df[[score]]) - category) <= 1e-8)
            df[[score]][close] <- category[close]
        }
    }
    else if (is.data.frame(data)) {
        if (has_unit) {
            person <- unit[1L]
            context_facets <- if (length(unit) >= 2L) unit[-1L] else character(0)
        }
        df <- data
    }
    else {
        stop("`data` must be a rating data.frame or a fitted `mfrm_fit` object.", call. = FALSE)
    }
    if (!is.null(reference)) {
        if (metric != "all" || !missing(weights) || !identical(model_expected, FALSE))
            stop("Reference grades use ordered category distances. Omit metric, weights and model_expected.", call. = FALSE)
        if (inherits(data, "mfrm_fit") && is.null(categories))
            categories <- .mfrm_rating_values(data)
        if (is.null(by)) by <- character()
        if (!miss_rater) by <- c(rater, setdiff(by, rater))
        key <- c(person, context_facets)
        direction <- if (inherits(data, "mfrm_fit")) data[["direction"]]
        tab <- .mfrm_reference_agreement(df, reference, key, score, reference_score, categories, by,
                                         labelled = !is.null(direction))
        return(structure(list(summary = tab, model_expected = NULL, pairwise = NULL, table = tab,
            settings = list(unit = key, score = score, reference_score = reference_score, by = by,
                            categories = categories, metric = "reference", direction = direction)), class = "mfrm_agreement"))
    }
    weights <- match.arg(weights)
    if (isTRUE(model_expected)) {
        if (!inherits(data, "mfrm_fit")) {
            stop("`model_expected = TRUE` requires a fitted `mfrm_fit` object.", call. = FALSE)
        }
        if (!identical(score, data$encoding$score_col)) {
            stop("`model_expected = TRUE` requires `score` to name the calibrated rating column ('",
                 data$encoding$score_col, "').", call. = FALSE)
        }
    }
    req <- c(person, rater, score, context_facets)
    .mfrm_check_columns(df, req)
    miss <- setdiff(req, names(df))
    if (length(miss) > 0L) {
        stop("Missing column(s) in `data`: ", paste(miss, collapse = ", "), ".", call. = FALSE)
    }
    raw_score_col <- df[[score]]
    if (is.factor(raw_score_col) || is.object(raw_score_col) || is.complex(raw_score_col) ||
        !is.null(dim(raw_score_col)) || (!is.numeric(raw_score_col) && !all(is.na(raw_score_col)))) {
        stop("The score column must contain plain numeric rating values; factor or character scores are not coerced.",
             call. = FALSE)
    }
    if (!is.null(categories)) {
        if (is.factor(categories) || is.object(categories) || is.complex(categories) ||
            !is.null(dim(categories)) || !is.numeric(categories) || length(categories) < 1L ||
            any(!is.finite(categories))) {
            stop("`categories` must be a non-empty vector of finite plain numeric category values.", call. = FALSE)
        }
        if (isTRUE(model_expected)) {
            fit_cats <- as.double(.mfrm_rating_values(data))
            supplied <- sort(unique(as.double(categories)))
            if (!identical(.mfrm_grade_index(supplied, fit_cats), seq_along(fit_cats))) {
                stop("`categories` must match the fitted calibration rubric (",
                     paste(fit_cats, collapse = ", "), ") when `model_expected = TRUE`.", call. = FALSE)
            }
        }
    }
    df <- .mfrm_normalize_ids(df, unique(c(person, rater, context_facets)))$data
    y <- as.double(raw_score_col)
    .mfrm_check_agreement_grades(y, "observed")
    keep <- !is.na(y) & !is.na(df[[person]]) & !is.na(df[[rater]])
    for (cf in context_facets) keep <- keep & !is.na(df[[cf]])
    df <- df[keep, , drop = FALSE]
    y <- y[keep]
    if (length(y) == 0L) {
        stop("No complete finite rating rows remain after omitting missing values.", call. = FALSE)
    }
    unit_cols <- c(person, context_facets)
    unit_id <- if (length(unit_cols) == 1L) {
        as.character(df[[unit_cols]])
    }
    else {
        as.character(.mfrm_mvgt_group(lapply(df[unit_cols], factor)))
    }
    r_chr <- as.character(df[[rater]])
    u_lvls <- unique(unit_id)
    r_lvls <- .mfrm_sort_levels(r_chr)
    declared_cats <- !is.null(categories) || inherits(data, "mfrm_fit")
    if (is.null(categories) && inherits(data, "mfrm_fit"))
        categories <- .mfrm_rating_values(data)
    if (declared_cats) {
        cats <- sort(unique(as.double(categories)))
        if (length(cats) > 1L && any(diff(cats) <= 2 * .mfrm_grade_tol(cats[-1L], cats)))
            stop("Ambiguous numeric categories. Supply distinct grade levels.", call. = FALSE)
        idx <- .mfrm_grade_index(y, cats)
        if (anyNA(idx)) {
            bad_y <- unique(y[is.na(idx)])
            stop("Observed score value(s) fall outside declared `categories`: ",
                 paste(utils::head(bad_y, 5L), collapse = ", "), ".", call. = FALSE)
        }
        y <- cats[idx]
    }
    else {
        cats <- sort(unique(y))
        if (length(cats) > 1L) {
            same <- diff(cats) <= .mfrm_grade_tol(cats[-1L], cats)
            if (any(same)) {
                cats <- cats[c(TRUE, !same)]
                idx <- .mfrm_grade_index(y, cats)
                if (anyNA(idx)) stop("Ambiguous score spacing. Supply explicit categories.", call. = FALSE)
                y <- cats[idx]
            }
        }
        if (length(cats) == 2L && (cats[2L] - cats[1L]) > 1 + 1e-8) {
            warning(
                sprintf(
                    "Only two distinct score values were observed (%s, %s; gap = %s), so they are treated as adjacent (AdjacentAgreement = 1.00). Supply `categories` explicitly if unobserved intermediate rubric categories exist.",
                    format(cats[1L]), format(cats[2L]), format(cats[2L] - cats[1L])
                ),
                call. = FALSE
            )
        }
        else if (length(cats) >= 3L) {
            diffs <- diff(cats)
            if (max(diffs) - min(diffs) > 1e-8 * max(1.0, max(diffs))) {
                warning(
                    "Observed scores have unequal step spacing (",
                    paste(utils::head(cats, 6L), collapse = ", "),
                    if (length(cats) > 6L) ", ..." else "",
                    "). Supply `categories` explicitly if unobserved rubric categories should be preserved, as this affects adjacent agreement and Gwet's AC2.",
                    call. = FALSE
                )
            }
            else if (all(abs(cats - round(cats)) < 1e-8) && any(diffs > 1 + 1e-8)) {
                warning(
                    "Observed integer scores have a constant gap greater than 1 (",
                    paste(utils::head(cats, 6L), collapse = ", "),
                    if (length(cats) > 6L) ", ..." else "",
                    "). Supply `categories` explicitly if unobserved intermediate rubric categories should be preserved, as this affects adjacent agreement and Gwet's AC2.",
                    call. = FALSE
                )
            }
        }
    }
    Q <- length(cats)
    U_tot <- length(u_lvls)
    R_tot <- length(r_lvls)
    u_idx <- match(unit_id, u_lvls)
    r_idx <- match(r_chr, r_lvls)
    ur_key <- (as.double(u_idx) - 1.0) * as.double(R_tot) + as.double(r_idx)
    if (anyDuplicated(ur_key)) {
        stop("Repeated ratings for the same unit and rater are ambiguous. Include occasion in `unit`/`context_facets` or resolve duplicates explicitly.",
            call. = FALSE)
    }
    u_counts <- tabulate(u_idx, nbins = U_tot)
    multi_units <- which(u_counts >= 2L)
    n_multi <- length(multi_units)
    if (n_multi == 0L) {
        stop("No rating units were evaluated by 2 or more raters.", call. = FALSE)
    }
    need_gwet <- metric %in% c("all", "gwet_ac2")
    need_alpha <- metric %in% c("all", "krippendorff_alpha")
    span <- max(cats) - min(cats)
    weight_matrix <- function(values) {
        if (length(values) == 1L || identical(weights, "unweighted"))
            return(diag(1.0, length(values)))
        gap <- outer(values, values, "-") / span
        if (identical(weights, "linear")) 1 - abs(gap) else 1 - gap^2
    }
    W <- if (need_gwet || need_alpha) weight_matrix(cats)
    ord_ur <- order(u_idx, r_idx)
    r_ord <- r_idx[ord_ur]
    y_ord <- y[ord_ur]
    ic_ord <- match(y_ord, cats)
    u_ends <- cumsum(u_counts)
    u_begs <- u_ends - u_counts + 1L

    if (need_gwet) {
        cat_freq <- numeric(Q)
        for (u in seq_len(U_tot)) {
            iv <- ic_ord[u_begs[u]:u_ends[u]]
            cat_freq <- cat_freq + tabulate(iv, nbins = Q) / length(iv)
        }
    }

    tot_pairs <- as.integer(sum(choose(u_counts[multi_units], 2L)))
    pair_r1 <- integer(tot_pairs)
    pair_r2 <- integer(tot_pairs)
    pair_i1 <- integer(tot_pairs)
    pair_i2 <- integer(tot_pairs)
    p_cursor <- 0L
    ex_sum <- 0
    adj_sum <- 0
    if (need_gwet) within_unit_agreement <- numeric(n_multi)
    if (need_alpha) O_mat <- matrix(0, Q, Q)

    for (mu_i in seq_len(n_multi)) {
        u <- multi_units[mu_i]
        idx_u <- u_begs[u]:u_ends[u]
        m <- length(idx_u)
        ru <- r_ord[idx_u]
        yu <- y_ord[idx_u]
        iv <- ic_ord[idx_u]
        within_unit_sum <- 0
        inv_m1 <- 1.0 / (m - 1L)
        for (a in seq_len(m - 1L)) {
            ia <- iv[a]
            ya <- yu[a]
            ra <- ru[a]
            for (b in seq.int(a + 1L, m)) {
                ib <- iv[b]
                p_cursor <- p_cursor + 1L
                pair_r1[p_cursor] <- ra
                pair_r2[p_cursor] <- ru[b]
                pair_i1[p_cursor] <- ia
                pair_i2[p_cursor] <- ib
                if (ya == yu[b])
                    ex_sum <- ex_sum + 1
                if (abs(ia - ib) <= 1L)
                    adj_sum <- adj_sum + 1
                if (need_gwet) within_unit_sum <- within_unit_sum + W[ia, ib]
                if (need_alpha) {
                    O_mat[ia, ib] <- O_mat[ia, ib] + inv_m1
                    O_mat[ib, ia] <- O_mat[ib, ia] + inv_m1
                }
            }
        }
        if (need_gwet) within_unit_agreement[mu_i] <- within_unit_sum / choose(m, 2L)
    }

    pw_rows <- list()
    if (R_tot >= 2L && tot_pairs > 0L) {
        pair_key <- (as.double(pair_r1) - 1.0) * as.double(R_tot) + as.double(pair_r2)
        pair_groups <- split(seq_len(tot_pairs), pair_key)
        for (idx_p in pair_groups) {
            if (length(idx_p) < 2L)
                next
            r1 <- pair_r1[idx_p[1L]]
            r2 <- pair_r2[idx_p[1L]]
            i1 <- pair_i1[idx_p]
            i2 <- pair_i2[idx_p]
            ex <- mean(i1 == i2)
            adj <- mean(abs(i1 - i2) <= 1L)
            # Pairwise kappa is returned for every metric. If no global
            # matrix is required, drop only zero margins, after counting
            # adjacency on the full rubric. Keep its original numeric span.
            pair_W <- W
            if (is.null(pair_W)) {
                used <- sort(unique(c(i1, i2)))
                pair_W <- weight_matrix(cats[used])
                i1 <- match(i1, used)
                i2 <- match(i2, used)
            }
            po <- mean(pair_W[cbind(i1, i2)])
            p1 <- tabulate(i1, nbins = nrow(pair_W))/length(i1)
            p2 <- tabulate(i2, nbins = nrow(pair_W))/length(i2)
            pe <- sum(outer(p1, p2) * pair_W)
            kap <- if (1 - pe > 1e-12)
                (po - pe)/(1 - pe)
            else NA_real_
            pw_rows[[length(pw_rows) + 1L]] <- data.frame(Rater1 = r_lvls[r1], Rater2 = r_lvls[r2], N = length(idx_p),
                ExactAgreement = ex, AdjacentAgreement = adj, Kappa = kap, stringsAsFactors = FALSE)
        }
    }
    pw_df <- if (length(pw_rows) > 0L)
        do.call(rbind, pw_rows)
    else data.frame()

    exact_ov <- ex_sum/tot_pairs
    adj_ov <- adj_sum/tot_pairs
    gwet_ac2 <- krip_alpha <- NA_real_
    if (need_gwet) {
        po_ov <- mean(within_unit_agreement)
        pi_q <- cat_freq/U_tot
        tw_sum <- sum(W)
        pe_gwet <- if (Q > 1L)
            (tw_sum/(Q * (Q - 1))) * sum(pi_q * (1 - pi_q))
        else 0
        gwet_ac2 <- if (1 - pe_gwet > 1e-12)
            (po_ov - pe_gwet)/(1 - pe_gwet)
        else NA_real_
    }
    if (need_alpha) {
        n_tot_c <- sum(O_mat)
        n_c <- rowSums(O_mat)
        D_mat <- 1 - W
        Do <- sum(O_mat * D_mat)/n_tot_c
        De <- sum(outer(n_c, n_c) * D_mat)/(n_tot_c * (n_tot_c - 1))
        krip_alpha <- if (De > 1e-12)
            1 - (Do/De)
        else NA_real_
    }

    icc_2_1 <- NA_real_
    icc_2_k <- NA_real_
    if (metric %in% c("all", "icc")) {
        u_multi_keep <- u_counts[u_idx] >= 2L
        d_ur <- data.frame(Unit = unit_id[u_multi_keep], Rater = r_chr[u_multi_keep],
            Score = y[u_multi_keep], stringsAsFactors = FALSE)
        gt_ur <- tryCatch(.mfrm_gstudy_henderson(d_ur, person = "Unit", facets = "Rater", score = "Score",
            truncate_negative = TRUE, include_vcov = FALSE), error = function(e) NULL)
        if (!is.null(gt_ur)) {
            vc <- gt_ur$variance_components$Estimate
            vp <- vc[1L]
            vr <- vc[2L]
            ve <- vc[3L]
            if (vp + vr + ve > 0)
                icc_2_1 <- vp/(vp + vr + ve)
            icc_2_k <- gt_ur$g_study_summary$Phi
        }
    }
    mean_kap <- if (nrow(pw_df) > 0L)
        mean(pw_df$Kappa, na.rm = TRUE)
    else NA_real_
    sum_tbl <- data.frame(Metric = c("ExactAgreement", "AdjacentAgreement", "MeanWeightedKappa", "GwetAC2",
        "KrippendorffAlpha", "ICC_2_1", "ICC_2_k"), Estimate = c(exact_ov, adj_ov, mean_kap, gwet_ac2, krip_alpha,
        icc_2_1, icc_2_k), Weights = c("unweighted", "+/-1 category", weights, weights, weights, "variance",
        "variance"), Units = n_multi, Raters = R_tot, stringsAsFactors = FALSE)
    if (!identical(metric, "all")) {
        keep_m <- switch(metric, exact = c("ExactAgreement", "AdjacentAgreement"), kappa = "MeanWeightedKappa",
            gwet_ac2 = "GwetAC2", krippendorff_alpha = "KrippendorffAlpha", icc = c("ICC_2_1", "ICC_2_k"))
        sum_tbl <- sum_tbl[sum_tbl$Metric %in% keep_m, , drop = FALSE]
    }
    model_table <- NULL
    if (isTRUE(model_expected)) {
        ready <- .mfrm_readiness(data)
        eligible <- if (ready$ready) {
            probs_sub <- predict(data, type = "probs")[keep, , drop = FALSE]
            enc_ag <- data$encoding
            g_sub <- enc_ag$step_group0[keep] + 1L
            lo_k <- enc_ag$step_cat_min[g_sub]
            hi_k <- enc_ag$step_cat_max[g_sub]
            k_obs <- .mfrm_grade_index(y, .mfrm_rating_values(data)) - 1L
            ok_cat <- is.finite(k_obs) & (abs(k_obs - round(k_obs)) <= 1e-8) &
                (round(k_obs) >= lo_k) & (round(k_obs) <= hi_k)
            y_cat_idx <- ifelse(ok_cat, as.double(round(k_obs) + 1L), NA_real_)
            mfrm_cpp_expected_agreement(split(seq_along(y), u_idx), y_cat_idx, probs_sub)
        }
        else rep(0, 6L)
        used <- eligible[2L]
        values <- if (used > 0)
            eligible[3L:6L]/used
        else rep(NA_real_, 4L)
        kappa <- if (used > 0 && values[3L] < 1 - 1e-12)
            (values[1L] - values[3L])/(1 - values[3L])
        else NA_real_
        model_table <- data.frame(ObservedExact = values[1L], ObservedWithinOne = values[2L], ExpectedExact = values[3L],
            ExpectedWithinOne = values[4L], ModelBasedKappa = kappa, Units = eligible[1L], Pairs = used, ObservedPairs = tot_pairs,
            Status = if (!ready$ready)
                paste(ready$reason_codes, collapse = "; ")
            else if (used == 0)
                "no_usable_model_pairs"
            else if (used < tot_pairs)
                "partially_available"
            else "available")
    }
    structure(list(summary = sum_tbl, model_expected = model_table, pairwise = pw_df, table = pw_df, settings = list(person = person,
        rater = rater, score = score, context_facets = context_facets, categories = cats, metric = metric,
        weights = weights)), class = "mfrm_agreement")
}


print.mfrm_agreement <- function(x, ...) {
  if (identical(x$settings$metric, "reference")) {
    if (is.null(x$settings[["direction"]])) {
      cat("Agreement with reference grades (positive MeanHarshness means lower ratings)\n")
    } else {
      cat("Agreement with reference grades for ", x$settings$direction$construct,
          " (positive MeanReferenceMinusObserved means lower ratings)\n", sep = "")
    }
    print(x$summary, row.names = FALSE)
    return(invisible(x))
  }
  cat("Inter-Rater Agreement Summary:\n")
  if (length(x$settings$rater)) cat("Rater column:", x$settings$rater, "\n")
  disp <- x$summary
  disp$Estimate <- round(disp$Estimate, 4)
  print(disp, row.names = FALSE)
  invisible(x)
}

# ==============================================================================
# Adapters for `diagnose_mfrm`, `fair_average_table`, `compute_information`,
# `make_anchor_table`, `anchor_to_baseline`, `detect_anchor_drift`, & `mfrm_d_study`
# on `mfrm_fit` / `mfrm_gtheory`
# ==============================================================================

.mfrm_validate_mnsq_range <- function(mnsq_range, label = "`mnsq_range`") {
  if (!is.numeric(mnsq_range) || is.factor(mnsq_range) || is.object(mnsq_range) ||
      is.complex(mnsq_range) || !is.null(dim(mnsq_range)) || length(mnsq_range) != 2L ||
      any(!is.finite(mnsq_range)) || mnsq_range[1L] <= 0 || mnsq_range[1L] >= mnsq_range[2L]) {
    stop(label, " must be a length-2 finite positive numeric vector with `lower < upper` (e.g., `c(0.70, 1.30)`).",
         call. = FALSE)
  }
  as.double(mnsq_range)
}

.mfrm_resolve_fit_method <- function(df, method = NULL, fit_method = c("auto", "posterior", "plugin")) {
  fit_method <- match.arg(fit_method)
  post_col <- if ("PostInfitMnSq" %in% names(df)) "PostInfitMnSq" else if ("PostInfit" %in% names(df)) "PostInfit" else NULL
  has_post <- !is.null(post_col) && (identical(method, "MML") || any(is.finite(df[[post_col]])))
  if (identical(fit_method, "auto")) {
    return(if ((is.null(method) || identical(method, "MML")) && has_post) "posterior" else "plugin")
  }
  if (identical(fit_method, "posterior")) {
    if (!has_post) {
      stop("Posterior-integrated fit indices (`fit_method = 'posterior'`) require an MML calibration (`method = 'MML'`).",
           call. = FALSE)
    }
    return("posterior")
  }
  "plugin"
}

# Equality of free facet locations. Center both axes of the joint covariance
# to remove the common location, including when the origin is anchored.
.mfrm_facet_homogeneity <- function(fit, tab, hold) {
  unavailable <- function(reason)
    list(chisq = NA_real_, df = NA_integer_, p = NA_real_, reason = reason)
  if (nzchar(hold)) return(unavailable(hold))
  if (!fit$method %in% c("MML", "CML", "JML") || .mfrm_is_penalized(fit))
    return(unavailable("unpenalized_estimates_required"))
  tab <- tab[!tab$Fixed, , drop = FALSE]
  n <- nrow(tab)
  if (n < 2L) return(unavailable("insufficient_free_levels"))
  if (any(!is.finite(tab$Estimate) | !is.finite(tab$ModelSE) | tab$ModelSE <= 0))
    return(unavailable("incomplete_facet_precision"))
  facet <- tab$Facet[1L]
  ids <- as.character(tab$Level)
  V <- fit$covariance_model[[facet]]
  if (!is.matrix(V) || !is.numeric(V) || anyDuplicated(rownames(V)) ||
      anyDuplicated(colnames(V)) || !all(ids %in% intersect(rownames(V), colnames(V))))
    return(unavailable("covariance_unavailable"))
  V <- V[ids, ids, drop = FALSE]
  if (any(!is.finite(V)) || !isSymmetric(V, tol = 1e-10))
    return(unavailable("covariance_unavailable"))

  # A saved diagonal-only replacement cannot establish a joint test.
  enc <- fit$encoding
  index <- match(facet, enc$facets)
  rows <- match(ids, enc$facet_levels[[index]])
  B <- .mfrm_facet_basis(enc, index, rows)
  cols <- fit$xi_layout$facet_start[index] + seq_len(ncol(B))
  xi <- fit$xi_covariance_model
  if (!length(cols) || !is.matrix(xi) || min(dim(xi)) < max(cols) ||
      !isTRUE(all.equal(unname(V), unname(B %*% xi[cols, cols, drop = FALSE] %*% t(B)),
                        tolerance = 1e-8)))
    return(unavailable("covariance_unverified"))
  rank <- if (enc$has_custom_facet_map[index] == 1L) qr(cbind(1, B))$rank - 1L else n - 1L
  V <- V - rowMeans(V)
  V <- V - rep(colMeans(V), each = n)
  eig <- eigen(V, symmetric = TRUE)
  tol <- max(abs(eig$values)) * 1e-10
  keep <- eig$values > tol
  if (!rank || any(eig$values < -tol) || sum(keep) != rank)
    return(unavailable("contrast_covariance_rank_deficient"))
  delta <- tab$Estimate - mean(tab$Estimate)
  a <- drop(crossprod(eig$vectors, delta))
  # Distinct fixed group means can make the equality null impossible.
  if (any(abs(a[!keep]) > 1e-8 * max(1, abs(delta))))
    return(unavailable("equality_conflicts_with_constraints"))
  chisq <- sum(a[keep]^2 / eig$values[keep])
  if (!is.finite(chisq)) return(unavailable("test_statistic_unavailable"))
  list(chisq = chisq, df = rank, p = stats::pchisq(chisq, rank, lower.tail = FALSE), reason = "")
}

# Calibration readiness alone cannot validate cached person scores and reliability.
.mfrm_measure_reliability <- function(fit, readiness = .mfrm_readiness(fit)) {
  p_df <- .mfrm_fair_person_output(fit, readiness = readiness)
  p_df$Fixed <- match(p_df$Person, fit$encoding$person_levels) %in% which(is.finite(fit$encoding$person_anchor))
  f_df <- .mfrm_report_facet_locations(fit)
  p_df$ModelSE[p_df$Fixed] <- p_df$RealSE[p_df$Fixed] <- NA_real_

  calc_rel <- function(est, se, eap = FALSE) {
    ok <- is.finite(est) & is.finite(se) & (se > 0)
    n <- sum(ok)
    if (n < 2L || (eap && (!complete_eap || n != n_free))) {
      return(list(n = n, obs_var = NA_real_, mse = NA_real_, true_var = NA_real_,
                  rel = NA_real_, sep = NA_real_, strata = NA_real_))
    }
    e <- est[ok]
    s <- se[ok]
    v_obs <- stats::var(e)
    mse <- mean(s * s)
    v_true <- if (eap) v_obs else max(0.0, v_obs - mse)
    total <- if (eap) v_obs + mse else v_obs
    rel <- if (total > 0) v_true / total else NA_real_
    sep <- if (mse > 0) sqrt(v_true / mse) else 0.0
    strata <- (4.0 * sep + 1.0) / 3.0
    list(n = n, obs_var = v_obs, mse = mse, true_var = v_true, rel = rel, sep = sep, strata = strata)
  }

  person_key <- .mfrm_screen_person_key(fit$encoding)
  rel_rows <- list()
  eap <- identical(fit$score_method, "EAP")
  n_free <- sum(.mfrm_integrated_persons(fit))
  complete_eap <- eap && is.finite(.mfrm_eap_reliability(fit, readiness))
  pr_m <- calc_rel(p_df$Estimate, p_df$ModelSE, eap)
  pr_r <- calc_rel(p_df$Estimate, p_df$RealSE, eap)
  rel_rows[[1L]] <- data.frame(
    Facet = person_key, N = sum(is.finite(p_df$Estimate)),
    NTotal = nrow(p_df), NModel = pr_m$n, NReal = pr_r$n,
    ReliabilityBasis = if (eap) "EAP posterior variance decomposition" else "Error-corrected measure variance",
    ModelReliability = pr_m$rel, RealReliability = pr_r$rel,
    ModelSeparation = pr_m$sep, RealSeparation = pr_r$sep,
    Strata = pr_r$strata, HomogeneityChiSq = NA_real_, df = NA_integer_, pValue = NA_real_,
    stringsAsFactors = FALSE
  )
  hold <- if (isTRUE(readiness$ready)) .mfrm_record_reason(fit) else
    paste(readiness$reason_codes, collapse = "; ")
  reasons <- if (nzchar(hold)) hold else if (eap) "posterior_scores_not_fixed_effects" else
    "joint_person_covariance_unavailable"
  for (fnm in unique(f_df$Facet)) {
    sub <- f_df[f_df$Facet == fnm, ]
    f_est_rel <- if ("MLEEstimate" %in% names(sub)) sub$MLEEstimate else sub$Estimate
    f_mse_rel <- if ("MLEModelSE" %in% names(sub)) sub$MLEModelSE else sub$ModelSE
    f_rse_rel <- if ("MLERealSE" %in% names(sub)) sub$MLERealSE else sub$RealSE
    fr_m <- calc_rel(f_est_rel[!sub$Fixed], f_mse_rel[!sub$Fixed])
    fr_r <- calc_rel(f_est_rel[!sub$Fixed], f_rse_rel[!sub$Fixed])
    h <- .mfrm_facet_homogeneity(fit, sub, hold)
    reasons <- c(reasons, h$reason)
    rel_rows[[length(rel_rows) + 1L]] <- data.frame(
      Facet = fnm, N = nrow(sub),
      NTotal = nrow(sub), NModel = fr_m$n, NReal = fr_r$n,
      ReliabilityBasis = "Error-corrected measure variance",
      ModelReliability = fr_m$rel, RealReliability = fr_r$rel,
      ModelSeparation = fr_m$sep, RealSeparation = fr_r$sep,
      Strata = fr_r$strata, HomogeneityChiSq = h$chisq, df = h$df, pValue = h$p,
      stringsAsFactors = FALSE
    )
  }
  rel_tbl <- .mfrm_screen_table(do.call(rbind, rel_rows), readiness, c("HomogeneityChiSq", "pValue"))
  rel_tbl$HomogeneityBasis <- ifelse(is.finite(rel_tbl$pValue), "Wald, full model covariance", "withheld")
  rel_tbl$InferenceReason <- reasons
  if (isTRUE(readiness$ready) && !is.finite(pr_m$rel)) {
    hold <- .mfrm_person_record_hold(fit)
    if (nzchar(hold)) rel_tbl$InferenceReason[1L] <- hold
    else if (eap && any(.mfrm_person_quadrature_blocked(fit)))
      rel_tbl$InferenceReason[1L] <- "person_quadrature_not_verified"
    else if (eap && n_free >= 2L && !complete_eap)
      rel_tbl$InferenceReason[1L] <- "incomplete_posterior_precision"
  }
  list(person = p_df, facets = f_df, reliability = rel_tbl, person_key = person_key)
}

.mfrm_refresh_diagnostic_measures <- function(x) {
  .mfrm_validate_fit(x$fit)
  key <- .mfrm_screen_person_key(x$fit$encoding, x$measures)
  current <- .mfrm_measure_reliability(x$fit)
  at <- which(x$measures$Facet == key)
  i <- match(x$measures$Level[at], current$person$Person)
  if (anyNA(i) || anyDuplicated(i) || length(i) != nrow(current$person))
    stop("Saved person IDs disagree with the calibration. Run diagnose_mfrm() again.", call. = FALSE)
  cols <- c("ModelSE", "RealSE", "FairM")
  x$measures[at, cols] <- current$person[i, cols]
  if (.mfrm_gmfrm_unidentified(x$fit)) x$measures <- .mfrm_clear_fair_scores(x$measures)
  x$reliability <- current$reliability
  x$person_intervals <- .mfrm_review_person_intervals(x$fit) %||% .mfrm_person_review(x$fit)
  x
}

diagnose_mfrm <- function(fit, residual_pca = c("none", "overall", "facet", "both"),
                          pca_max_factors = 10L, mnsq_range = c(0.70, 1.30),
                          fit_method = c("auto", "posterior", "plugin"), zstd_limit = 2,
                          pca_reps = 0L, pca_seed = NULL,
                          rater_facet = NULL, criterion_facet = NULL, unit = NULL,
                          readiness_scope = c("strict", "partial"),
                          include_person_fit = TRUE) {
  .mfrm_validate_fit(fit)
  if (!is.logical(include_person_fit) || length(include_person_fit) != 1L || is.na(include_person_fit)) {
    stop("`include_person_fit` must be TRUE or FALSE.", call. = FALSE)
  }
  readiness_scope <- match.arg(readiness_scope)
  pca_reps <- .mfrm_validate_count(pca_reps, "pca_reps", lower = 0L)
  if (!is.null(pca_seed)) pca_seed <- .mfrm_validate_count(pca_seed, "pca_seed", lower = 0L)
  if (pca_reps > 0L && missing(residual_pca)) residual_pca <- "facet"
  pca_max_factors <- .mfrm_validate_count(pca_max_factors, "pca_max_factors", lower = 1L)
  residual_pca <- match.arg(residual_pca, c("none", "overall", "facet", "both"))
  if (pca_reps > 0L && residual_pca == "none")
    stop("Choose residual_pca = 'facet', 'overall' or 'both' for reference simulations.", call. = FALSE)
  fit_method <- match.arg(fit_method)
  mnsq_range <- .mfrm_validate_mnsq_range(mnsq_range)
  zstd_limit <- .mfrm_validate_zstd_limit(zstd_limit)
  readiness <- .mfrm_readiness(fit)
  current <- .mfrm_measure_reliability(fit, readiness)
  p_df <- current$person
  f_df <- current$facets
  person_key <- current$person_key
  rel_tbl <- current$reliability

  measure_columns <- function(x) {
    metrics <- c("InfitMnSq", "InfitZSTD", "OutfitMnSq", "OutfitZSTD")
    posterior <- paste0("Post", metrics)
    for (nm in setdiff(posterior, names(x))) x[[nm]] <- rep(NA_real_, nrow(x))
    x[c("Estimate", "Fixed", "ModelSE", "RealSE", "FairM", "ObsCount", "ObsAvg", "ExpAvg",
        metrics, posterior)]
  }
  measures_tbl <- rbind(
    data.frame(Facet = person_key, Level = p_df$Person, measure_columns(p_df)),
    data.frame(Facet = f_df$Facet, Level = f_df$Level, measure_columns(f_df))
  )
  rownames(measures_tbl) <- NULL
  resolved_fm <- .mfrm_resolve_fit_method(f_df, fit$method, fit_method)
  measures_tbl <- .mfrm_on_fit_basis(measures_tbl, resolved_fm)

  std_res <- stats::residuals(fit, type = "pearson")
  exp_sc <- stats::fitted(fit, type = "response")
  enc <- fit$encoding
  residual_flags <- .mfrm_residual_flags(std_res)
  unexp_idx <- which(residual_flags)
  unexp_df <- .mfrm_original_ratings(enc)[unexp_idx, unique(c(enc$person_col, enc$base_facets, enc$score_col)), drop = FALSE]
  unexp_nms <- tail(make.unique(c(names(unexp_df), "Expected", "StdResidual")), 2L)
  unexp_df[[unexp_nms[1L]]] <- exp_sc[unexp_idx]
  unexp_df[[unexp_nms[2L]]] <- std_res[unexp_idx]
  if (nrow(unexp_df) > 0L) {
    unexp_df <- unexp_df[order(-abs(std_res[unexp_idx])), , drop = FALSE]
  }

  pcs <- .mfrm_residual_pcas(enc, std_res, residual_pca, pca_max_factors)
  patterns <- if (!is.null(rater_facet) || !is.null(criterion_facet) || !is.null(unit))
    .mfrm_rating_patterns(fit, rater_facet, criterion_facet, unit, readiness$ready, pca_reps > 0L)
  pca_reference <- if (pca_reps > 0L)
    .mfrm_pca_reference(fit, readiness, pcs, residual_pca, pca_reps, pca_seed, patterns)
  if (!is.null(patterns) && pca_reps > 0L) {
    patterns$plan <- NULL
    patterns$residual_gap <- cbind(patterns$residual_gap[c("Pairs", "UsablePairs")],
                                   pca_reference$gap_summary)
    patterns$gap_replicates <- pca_reference$gap_replicates
    pca_reference$gap_summary <- pca_reference$gap_replicates <- NULL
  }
  person_fit <- if (include_person_fit) tryCatch(.mfrm_compute_person_fit(fit), error = identity)
  person_fit_status <- if (!include_person_fit) "not_requested" else if (inherits(person_fit, "error")) "failed" else "computed"
  person_fit_reason <- NULL
  if (person_fit_status == "failed") {
    person_fit_reason <- conditionMessage(person_fit)
    person_fit <- NULL
  }
  structure(
    list(
      readiness = readiness,
      person_intervals = .mfrm_review_person_intervals(fit) %||% .mfrm_person_review(fit),
      measures = measures_tbl,
      reliability = rel_tbl,
      unexpected = unexp_df,
      n_unavailable = sum(is.na(residual_flags)),
      person_fit = person_fit,
      person_fit_status = person_fit_status,
      person_fit_reason = person_fit_reason,
      steps = .mfrm_refresh_steps(fit)$steps,
      slopes = .mfrm_slope_display(fit, readiness),
      connectivity = fit$connectivity,
      residual_pca_mode = residual_pca,
      residual_pca_overall = pcs$overall,
      residual_pca_by_facet = pcs$facet,
      pca_reference = pca_reference,
      rating_patterns = patterns,
      mnsq_range = mnsq_range,
      fit_method = resolved_fm,
      fit = fit,
      zstd_limit = zstd_limit,
      readiness_scope = readiness_scope
    ),
    class = "mfrm_diagnostics"
  )
}


print.mfrm_diagnostics <- function(x, ...) {
  print(summary(x, ...))
  invisible(x)
}

.mfrm_residual_counts <- function(object) {
  unavailable <- object$n_unavailable %||% sum(!is.finite(stats::residuals(object$fit, type = "pearson")))
  evaluated <- object$fit$n_obs - unavailable
  list(unexpected = if (evaluated) nrow(object$unexpected) else NA_integer_,
       evaluated = evaluated, unavailable = unavailable)
}


summary.mfrm_diagnostics <- function(object, digits = 3L, top_n = 10L, include_person = !is.null(reference),
                                     mnsq_range = NULL, fit_method = NULL, ...,
                                     rater_facet = NULL, criterion_facet = NULL, unit = NULL,
                                     zstd_limit = NULL, reference = NULL,
                                     readiness_scope = NULL) {
  digits <- .mfrm_validate_count(digits, "digits", lower = 0L)
  zlim <- .mfrm_validate_zstd_limit(zstd_limit %||% object$zstd_limit %||% 2)
  scope <- match.arg(readiness_scope %||% object$readiness_scope %||% "strict", c("strict", "partial"))
  readiness <- .mfrm_readiness(object$fit)
  object <- .mfrm_refresh_diagnostic_measures(object)
  meas <- object$measures
  person_key <- .mfrm_screen_person_key(object$fit$encoding, meas)
  if (!isTRUE(include_person)) {
    meas_sub <- meas[meas$Facet != person_key, , drop = FALSE]
  } else {
    meas_sub <- meas
  }
  rng <- if (!is.null(mnsq_range)) .mfrm_validate_mnsq_range(mnsq_range) else (object$mnsq_range %||% c(0.70, 1.30))
  fm <- if (!is.null(fit_method)) {
    .mfrm_resolve_fit_method(meas_sub, object$fit$method, fit_method)
  } else {
    .mfrm_saved_fit_basis(object)
  }
  meas_sub <- .mfrm_on_fit_basis(meas_sub, fm)
  report <- .mfrm_fit_screen(meas_sub, object$fit, fm, rng, zlim, readiness, digits, reference,
                             readiness_scope = scope)
  flagged_fit <- meas_sub[which(report$screen$Flagged), , drop = FALSE]
  patterns <- object$rating_patterns
  if (!is.null(patterns)) {
    if (missing(rater_facet)) rater_facet <- patterns$rater_facet
    if (missing(criterion_facet)) criterion_facet <- patterns$criterion_facet
    if (missing(unit)) unit <- patterns$unit_columns[-1L]
    if (!identical(rater_facet, patterns$rater_facet) ||
        !identical(criterion_facet, patterns$criterion_facet) ||
        !identical(unit %||% character(), patterns$unit_columns[-1L]) ||
        !identical(readiness$ready, object$readiness$ready)) patterns <- NULL
  }
  if (is.null(patterns) && (!is.null(rater_facet) || !is.null(criterion_facet) || !is.null(unit)))
    patterns <- .mfrm_rating_patterns(object$fit, rater_facet, criterion_facet, unit, readiness$ready)
  if (!is.null(patterns$residual_gap))
    patterns$residual_gap <- .mfrm_reference_check(patterns$residual_gap)
  counts <- .mfrm_residual_counts(object)
  top_unexp <- utils::head(object$unexpected, .mfrm_validate_count(top_n, "top_n", lower = 0L))
  structure(
    list(
      readiness = readiness,
      person_intervals = object[["person_intervals"]],
      reliability = object$reliability,
      fit_screen = report$screen,
      fit_rules = .mfrm_fit_rule_counts(report$screen, fm, rng, zlim),
      person_fit_status = object[["person_fit_status"]] %||%
        (if (is.null(object[["person_fit"]])) "unknown" else "computed"),
      person_fit_reason = object[["person_fit_reason"]],
      rating_patterns = patterns,
      flagged_elements = flagged_fit,
      unexpected = top_unexp,
      n_unexpected = counts$unexpected,
      n_evaluated = counts$evaluated,
      n_unavailable = counts$unavailable,
      person_fit = if (!is.null(object[["person_fit"]])) {
        summary(compute_person_fit_indices(object), digits = digits, top_n = top_n,
                include_person = isTRUE(include_person))
      } else {
        NULL
      },
      steps = .mfrm_refresh_steps(object$fit)$steps,
      slopes = .mfrm_slope_display(object$fit, readiness),
      connectivity = object$connectivity,
      residual_pca_overall = object$residual_pca_overall,
      residual_pca_by_facet = object$residual_pca_by_facet,
      pca_reference = .mfrm_reference_check(object$pca_reference$summary),
      mnsq_range = rng,
      fit_method = fm,
      digits = digits,
      fit_summary = report$summary,
      fit_checks = report$checks,
      fit_settings = report$settings
    ),
    class = "summary.mfrm_diagnostics"
  )
}


print.summary.mfrm_diagnostics <- function(x, ...) {
  d <- x$digits %||% 3L
  rng <- x$mnsq_range %||% c(0.70, 1.30)
  fm <- .mfrm_saved_fit_basis(x)
  cat("Many-Facet Diagnostics Summary\n")
  .mfrm_print_person_intervals(x[["person_intervals"]])
  cat("  Numerical inference:", x$readiness$status, paste(x$readiness$reason_codes, collapse = "; "), "\n")
  rating_text <- if (is.null(x$n_evaluated)) as.character(x$n_unexpected) else
    .mfrm_residual_summary(x$n_unexpected, x$n_evaluated, x$n_unavailable)
  element_text <- if (is.null(x$fit_screen)) nrow(x$flagged_elements) else {
    flag <- x$fit_screen$Flagged
    if (all(is.na(flag))) sprintf("unavailable (%d withheld)", length(flag)) else
      sprintf("%d/%d evaluable (%d withheld)", sum(flag, na.rm = TRUE), sum(!is.na(flag)), sum(is.na(flag)))
  }
  cat(sprintf("  Connected: %s (%d subset%s) | Unexpected responses: %s | Screened elements outside limits (%s): %s\n",
              if (isTRUE(x$connectivity$connected)) "YES" else "NO",
              x$connectivity$n_subsets %||% 1L,
              if (identical(x$connectivity$n_subsets, 1L)) "" else "s",
              rating_text, fm, element_text))
  if (identical(x$person_fit_status, "failed"))
    cat("  Person fit calculation failed.", x$person_fit_reason, "\n")
  if (identical(x$person_fit_status, "not_requested")) cat("  Person fit was not requested.\n")
  if (!is.null(x$person_fit$overview)) {
    ov <- x$person_fit$overview
    pf_flag <- if (is.na(ov$ReportFlaggedRows)) "unavailable" else
      sprintf("%d/%d flagged", ov$ReportFlaggedRows, ov$ReportableRows)
    unavail <- if (ov$NotAvailableRows > 0L) sprintf(" (%d unavailable)", ov$NotAvailableRows) else ""
    if (!ov$ReportableRows) {
      cat("  Person fit unavailable.", unique(x$person_fit$caveats$ReportCaveat), "\n")
    } else if (ov$SnijdersRows > 0L && ov$LzFallbackRows == 0L) {
      cat(sprintf("  Person fit (lz*): %s%s\n", pf_flag, unavail))
    } else if (ov$SnijdersRows == 0L && ov$LzFallbackRows > 0L) {
      cat(sprintf("  Person fit (uncorrected lz; lz* requires unpenalized JML): %s%s\n", pf_flag, unavail))
    } else {
      cat(sprintf("  Person fit: %s (%d lz*, %d uncorrected lz)%s\n",
                  pf_flag, ov$SnijdersRows, ov$LzFallbackRows, unavail))
    }
  }
  cat("\n")
  if (NROW(x$rating_patterns$residual_gap)) {
    cat("Matched residual correlations across criteria (same minus different raters)\n")
    print(x$rating_patterns$residual_gap, row.names = FALSE, digits = max(2L, d))
    cat("Panel-level comparison only. Inspect the individual pairs and shared performances.\n\n")
  }
  if (NROW(x$pca_reference)) {
    cat("First residual eigenvalue and MML reference on the retained design\n")
    print(x$pca_reference, row.names = FALSE, digits = max(2L, d))
    cat("Upper tails use usable refits only. These comparisons are exploratory.\n\n")
  }
  print(round_numeric_df(x$reliability, d), row.names = FALSE)
  if (!is.null(x$fit_screen)) {
    fl <- x$fit_screen
    cat(sprintf("\nIndividual-rating MnSq (%s, inclusive limits %s to %s)\n", fm,
                .mfrm_screen_number(rng[1L]), .mfrm_screen_number(rng[2L])))
    cat("  Note: diagnose_mfrm() flags elements when Infit OR Outfit MnSq lies outside limits (without ZSTD gating). For workflow joint Infit MnSq + |Infit ZSTD| rater screening, see step_mfrm_diagnose().\n")
    if (NROW(x$fit_rules)) cat(.mfrm_fit_rule_note(x$fit_rules), sep = "\n")
    metrics <- c("Infit", "Outfit")
    if ("InfitZSTD" %in% names(fl)) {
      metrics <- c(metrics, "InfitZSTD", "OutfitZSTD")
      if (!is.null(x$fit_settings$PluginWhexact))
        cat("Wilson-Hilferty q/3 correction:", if (is.na(x$fit_settings$Whexact)) "unknown" else
            if (x$fit_settings$Whexact) "included" else "omitted", "\n")
      cat(sprintf("Separate ZSTD checks (absolute value above %s). Flagged elements use MnSq only.\n",
                  .mfrm_screen_number(x$fit_settings$ZSTDLimit, 1L)))
    }
    cat("* outside limits, ? decision withheld\n")
    # If ordinary presentation would conceal a boundary, print extra digits.
    for (metric in metrics) {
      limits <- if (endsWith(metric, "ZSTD")) c(-1, 1) * x$fit_settings$ZSTDLimit else rng
      value <- fl[[metric]]
      shown <- round(value, d)
      boundary <- is.finite(value) & ((shown == round(limits[1L], d) & value != limits[1L]) |
                                      (shown == round(limits[2L], d) & value != limits[2L]))
      fl[[metric]] <- format(shown, trim = TRUE)
      if (any(boundary)) {
        near <- value[boundary]
        label <- vapply(near, format, "", digits = 15L, trim = TRUE, decimal.mark = ".")
        ambiguous <- as.numeric(label) %in% limits |
          .mfrm_fit_status(as.numeric(label), limits, TRUE) != .mfrm_fit_status(near, limits, TRUE)
        label[ambiguous] <- sprintf("%.17g", near[ambiguous])
        fl[[metric]][boundary] <- label
      }
      status <- fl[[paste0(metric, "Status")]]
      marker <- ifelse(status == "withheld", "?", ifelse(status == "within", "", "*"))
      fl[[metric]] <- paste0(fl[[metric]], marker)
    }
    print(fl[c("Facet", "Level", "Persons", "RatingRows", metrics)], row.names = FALSE)
    if ("Compared" %in% names(x$fit_summary)) {
      cat("\nDisagreements with the supplied report\n")
      print(x$fit_summary[c("Facet", "Statistic", "Compared", "Disagreements",
                            "RoundedDisagreements")], row.names = FALSE)
    }
  } else if (nrow(x$flagged_elements) > 0L) {
    print(x$flagged_elements, row.names = FALSE)
  }
  invisible(x)
}

.mfrm_information_fit <- function(fit, theta_range, theta_points, rating_plan, exposure_basis, by) {
  check <- summary(fit)$readiness
  if (!check$ready) stop("Calibration is not ready for information: ",
                         paste(check$reason_codes, collapse = ", "), ".", call. = FALSE)
  if (!is.numeric(theta_range) || length(theta_range) != 2L ||
      any(!is.finite(theta_range)) || theta_range[1L] >= theta_range[2L] ||
      !is.numeric(theta_points) || length(theta_points) != 1L || !is.finite(theta_points) ||
      theta_points < 2L || theta_points != floor(theta_points) || theta_points > .Machine$integer.max) {
    stop("Supply increasing finite theta bounds and an integer theta_points of at least two.", call. = FALSE)
  }
  th_grid <- seq(theta_range[1L], theta_range[2L], length.out = as.integer(theta_points))
  enc <- fit$encoding
  C <- enc$n_cat
  sform <- enc$slope_formula %||% 0L
  facets <- enc$base_facets
  used <- enc$weight > 0
  observed <- enc$retained_data[used, facets, drop = FALSE]
  if (!is.null(rating_plan)) {
    if (any(c("Count", "ObservedContext") %in% facets) ||
        !is.data.frame(rating_plan) || !nrow(rating_plan) || anyDuplicated(names(rating_plan)) ||
        !setequal(names(rating_plan), c(facets, "Count"))) {
      stop("rating_plan must contain every non-Person facet and Count.", call. = FALSE)
    }
    contexts <- .mfrm_normalize_ids(as.data.frame(rating_plan)[facets], facets, warn = TRUE)$data
    counts <- rating_plan$Count
    if (!is.numeric(counts) || !is.null(dim(counts)) ||
        any(!is.finite(counts) | counts < 1 | counts != floor(counts)) || !is.finite(sum(counts))) {
      stop("Rating-plan Count must be positive finite integers.", call. = FALSE)
    }
    for (f in facets) {
      values <- contexts[[f]]
      levels <- enc$facet_levels[[match(f, facets)]]
      if (!is.atomic(values) || !is.null(dim(values)) || anyNA(values) ||
          !all(as.character(values) %in% levels)) {
        stop("Unknown or missing rating-plan level in facet ", f, ".", call. = FALSE)
      }
    }
    if (anyDuplicated(contexts)) stop("Combine repeated rating-plan contexts in Count.", call. = FALSE)
    exposure_basis <- "rating_plan"
  } else if (identical(exposure_basis, "unique_contexts")) {
    contexts <- unique(observed)
    counts <- rep(1, nrow(contexts))
  } else {
    grouped <- stats::aggregate(list(Count = enc$weight[used]), by = observed, FUN = sum)
    contexts <- grouped[seq_along(facets)]
    counts <- grouped[[length(facets) + 1L]]
    if (identical(exposure_basis, "per_person_average")) {
      counts <- counts / length(unique(enc$person0[used]))
    }
  }
  observed_context <- rep(TRUE, nrow(contexts))
  if (!is.null(rating_plan)) {
    observed_context <- vapply(seq_len(nrow(contexts)), function(i) {
      any(Reduce(`&`, lapply(facets, function(f) as.character(observed[[f]]) == as.character(contexts[[f]][i]))))
    }, logical(1))
  }
  pars <- .mfrm_newdata_parameters(fit, contexts)
  comb_eta <- pars$offset
  comb_sg <- pars$group
  comb_alpha <- pars$alpha %||% rep(1, nrow(contexts))
  if (any(!is.finite(comb_eta))) stop("A rating context has unavailable facet locations.", call. = FALSE)
  if (any(!is.finite(comb_alpha) | comb_alpha <= 0)) {
    stop("Information requires finite positive discrimination in every context.", call. = FALSE)
  }

  if (!is.null(by)) {
    if (!is.character(by) || length(by) != 1L || !is.null(dim(by)) || !by %in% facets)
      stop("Supply one fitted facet name in `by`.", call. = FALSE)
    labels <- as.character(contexts[[by]])
    lev <- unique(labels)
    group <- match(labels, lev)
    n <- length(lev)
    exposure <- as.vector(rowsum(as.double(counts), group, reorder = FALSE))
    details <- vector("list", length(th_grid))
  }

  test_info <- numeric(length(th_grid))
  exp_total <- numeric(length(th_grid))
  for (t_i in seq_along(th_grid)) {
    theta <- th_grid[t_i]
    ev <- .mfrm_eval_row_predictions(theta + comb_eta, fit$step_cumulative, comb_sg,
      enc$step_cat_min, enc$step_cat_max, enc$rating_min,
      alpha_vec = if (length(enc$slope_facets)) comb_alpha else NULL,
      theta_vec = rep(theta, nrow(contexts)), base_eta_vec = comb_eta, slope_formula = sform)
    if (any(!is.finite(ev$variance) | !is.finite(ev$expected))) {
      stop("Category probabilities are unavailable in an information context.", call. = FALSE)
    }
    if (!is.null(enc$rating_levels)) {
      ev$expected <- drop(ev$probs %*% enc$rating_levels)
      colnames(ev$probs) <- as.character(enc$rating_levels)
    }
    contribution <- counts * comb_alpha^2 * ev$variance
    test_info[t_i] <- sum(contribution)
    exp_total[t_i] <- sum(counts * ev$expected)
    if (!is.null(by)) {
      details[[t_i]] <- rowsum(cbind(contribution, counts * ev$expected, counts * ev$probs),
                               group, reorder = FALSE)
    }
  }
  if (any(!is.finite(test_info) | !is.finite(exp_total))) {
    stop("The combined rating exposures exceed the numerical range for information.", call. = FALSE)
  }

  # Two-facet steps have a complete observed context. Include both locations
  # and the full product of slopes in the category curves for these pairs.
  pair_rows <- if (!is.null(enc$step_design)) .mfrm_newdata_parameters(fit, enc$step_design$cells)
  cpc_rows <- list()
  for (g in seq_len(enc$n_step_groups)) {
    owner_nm <- enc$step_owners[g]
    a_g <- 1.0
    offset <- 0
    if (!is.null(pair_rows)) {
      offset <- pair_rows$offset[g]
      if (!is.null(pair_rows$alpha)) a_g <- pair_rows$alpha[g]
    } else if (!is.null(fit$slopes) && nrow(fit$slopes) > 0L && !is.null(enc$step_facet) &&
        enc$step_facet %in% enc$slope_facets) {
      sl_g <- fit$slopes[fit$slopes$Facet == enc$step_facet & fit$slopes$Level == owner_nm, ]
      if (nrow(sl_g) == 1L) a_g <- sl_g$Estimate[1L]
    }
    ev_g <- .mfrm_eval_row_predictions(
      eta_vec = th_grid + offset,
      step_cum = fit$step_cumulative,
      step_group0 = rep(g - 1L, length(th_grid)),
      step_cat_min = enc$step_cat_min,
      step_cat_max = enc$step_cat_max,
      rating_min = enc$rating_min,
      alpha_vec = if (!is.null(fit$slopes)) rep(a_g, length(th_grid)) else NULL,
      theta_vec = th_grid,
      base_eta_vec = rep(offset, length(th_grid)),
      slope_formula = sform
    )
    for (k in seq_len(C)) {
      curve <- data.frame(
        ScaleLevel = owner_nm,
        Theta = th_grid,
        Category = as.character(.mfrm_rating_values(enc)[k]),
        Probability = ev_g$probs[, k],
        stringsAsFactors = FALSE
      )
      if (!is.null(pair_rows)) {
        cells <- enc$step_design$cells
        curve$FacetA <- names(cells)[1L]
        curve$LevelA <- cells[[1L]][g]
        curve$FacetB <- names(cells)[2L]
        curve$LevelB <- cells[[2L]][g]
      }
      cpc_rows[[length(cpc_rows) + 1L]] <- curve
    }
  }

  exposures <- data.frame(contexts, Count = counts, ObservedContext = observed_context, check.names = FALSE)
  names(exposures) <- make.unique(names(exposures))
  out <- structure(
    list(
      test_information = data.frame(
        Theta = th_grid,
        Information = test_info,
        SE = ifelse(test_info > 0, 1.0 / sqrt(test_info), NA_real_),
        ExpectedScore = exp_total,
        stringsAsFactors = FALSE
      ),
      category_curves = do.call(rbind, cpc_rows),
      direction = fit[["direction"]],
      direction_note = .mfrm_direction_note(fit),
      exposure_basis = exposure_basis,
      exposures = exposures,
      rating_count = sum(counts),
      observed_mean_count = sum(enc$weight[used]) / length(unique(enc$person0[used])),
      notes = c("Conditional on fixed calibration and independent ratings.",
                if (exposure_basis %in% c("observed_total", "per_person_average") && any(enc$weight != 1))
                  "Observed exposures use calibration weights; conditional SE assumes frequency weights.",
                if (any(!observed_context)) "Some planned combinations were not observed in calibration.")
    ),
    class = "mfrm_information"
  )
  if (!is.null(by)) {
    detail <- do.call(rbind, details)
    info <- detail[, 1L]
    total <- rep(test_info, each = n)
    remaining <- total - info
    # Avoid subtracting nearly equal totals when one level dominates.
    for (i in which(info > total / 2)) {
      block <- ((i - 1L) %/% n) * n + seq_len(n)
      remaining[i] <- sum(info[block[block != i]])
    }
    out$level_information <- data.frame(
      Facet = unname(by), Level = lev, Theta = rep(th_grid, each = n), Count = exposure,
      Information = info, InformationShare = ifelse(total > 0, info / total, NA_real_),
      SEWithout = ifelse(remaining > 0, 1 / sqrt(remaining), NA_real_),
      ExpectedRating = detail[, 2L] / exposure, row.names = NULL)
    out$level_curves <- data.frame(
      Facet = unname(by), Level = lev, Theta = rep(th_grid, each = n),
      Category = rep(colnames(ev$probs), each = nrow(detail)),
      Probability = as.vector(detail[, -(1:2), drop = FALSE] / exposure), row.names = NULL)
  }
  scope <- .mfrm_projection_scope(fit)
  out$test_information <- .mfrm_mark_projection(out$test_information, scope)
  if (!is.null(by)) out$level_information <- .mfrm_mark_projection(out$level_information, scope)
  out$notes <- c(.mfrm_projection_note(scope), out$notes)
  out
}

.mfrm_d_study_henderson <- function(x, design_grid = NULL, weights = NULL, ...) {
  rlang::check_dots_empty()
  if (is.null(design_grid)) design_grid <- x$d_study[x$facets]
  facets <- x$facets
  design_grid <- .mfrm_design_grid(design_grid, facets)
  vc <- x$variance_components
  eval_for_vc <- function(vc_est) {
    .mfrm_henderson_grid(design_grid, vc_est, x$non_person_subsets, vc$ContainsPerson)
  }
  .mfrm_d_score_grid(x, weights, eval_for_vc)
}


mfrm_d_study.mfrm_fit <- function(x, design_grid = NULL, ...) {
    .mfrm_validate_fit(x)
    reason <- .mfrm_planning_hold(x)
    if (!is.null(reason))
        stop("D-study withheld for these ratings (", reason,
             "). Use a separate, independently justified pilot in mfrm_g_study().", call. = FALSE)
    enc <- x$encoding
    if (length(enc$base_facets) > 4L) {
        stop(
          "`mfrm_d_study(fit)` supports up to 4 non-person facets; call `mfrm_g_study(..., facets = <subset>, method = 'urgenova')` to select up to 4 planning facets.",
          call. = FALSE
        )
    }
    gt <- .mfrm_gstudy_henderson(data = .mfrm_original_ratings(enc), person = enc$person_col,
        facets = enc$base_facets, score = enc$score_col, d_study_grid = design_grid, ...)
    .mfrm_apply_d_targets(gt$d_study, .mfrm_gstudy_targets(gt), gt)
}

# The first row for each (element, group, person) is the unit of overlap.
# Count people shared with any other level once, even with several criteria.
.mfrm_dff_support <- function(elem, group, person, first, score0, grades,
                              people, ratings, min_obs) {
  n_cat <- length(grades)
  keys <- data.frame(group = group[first], person = person[first])
  shared <- duplicated(keys) | duplicated(keys, fromLast = TRUE)
  shared_n <- table(elem[first][shared], group[first][shared])
  subjects <- table(keys$group[!duplicated(keys)])
  counts <- table(elem, group, factor(score0, levels = seq_len(n_cat) - 1L))
  dim(counts) <- c(length(ratings), n_cat)
  out <- data.frame(Level = rep(levels(elem), times = nlevels(group)),
                    Group = rep(levels(group), each = nlevels(elem)),
                    GroupPersons = rep(as.integer(subjects), each = nlevels(elem)),
                    Persons = as.integer(people), SharedPersons = as.integer(shared_n),
                    Ratings = as.integer(ratings), MinObs = min_obs)
  out$CountStatus <- ifelse(out$Ratings == 0L, "no_ratings",
    ifelse(out$Ratings < min_obs, "below_min_obs", "met"))
  out[paste0("Score_", grades)] <- as.data.frame.matrix(counts)
  out <- out[order(match(out$Level, levels(elem))), , drop = FALSE]
  rownames(out) <- NULL
  out
}

.mfrm_require_dff_support <- function(support) {
  if (is.null(support))
    stop("No DFF support counts were saved. Rerun analyze_dff() or step_mfrm_diagnose() with dff_group.",
         call. = FALSE)
  support
}

.mfrm_print_dff_support <- function(x) {
  support <- .mfrm_require_dff_support(x[["support"]])
  cat("DFF support (SharedPersons also appear at another level within this group)\n")
  print(support, row.names = FALSE)
  invisible(x)
}

.mfrm_dff_inference_fields <- c("SE", "SandwichSE", "SandwichStat", "SandwichF",
                                "SandwichDf1", "SandwichDf2", "SandwichDf", "SandwichP",
                                "SandwichPAdj", "SandwichFlagged", "WaldZ", "Statistic",
                                "NonUniformStat", "NonUniformP", "pValue", "pAdj", "Flagged")

.mfrm_dff_small_group_note <- function(ov) {
  notes <- character()
  n1 <- ov$SinglePersonLevels %||% 0L
  if (is.finite(n1) && n1 > 0L) {
    notes <- c(notes, sprintf(
      "Single-person group in %d level(s): split-element LRT and sandwich tests withheld (cannot estimate between-person variance).",
      as.integer(n1)
    ))
  }
  ns <- ov$SmallGroupLevels %||% 0L
  if (is.finite(ns) && ns > 0L) {
    notes <- c(notes, sprintf(
      "Small group (2-4 persons) in %d level(s): interpret small-sample sandwich/LRT p-values with caution.",
      as.integer(ns)
    ))
  }
  if (length(notes)) paste(notes, collapse = " | ") else NULL
}

.mfrm_dff_dependence_note <- function(ov) {
  if (!isTRUE(ov$RepeatedLevels > 0L)) return(NULL)
  if (identical(ov$RepeatedPolicy, "withhold"))
    return("Repeated ratings within person and level. Inference withheld for possible local dependence.")
  if (identical(ov$Method, "mml_lrt") && identical(ov$Design, "multigroup"))
    return("Repeated ratings within person and level. Model-based LRT ignores local dependence; inspect person-clustered SandwichStat/SandwichP for halo-robust tests.")
  "Repeated ratings within person and level. Check local dependence (e.g. halo) before interpreting p-values."
}

.mfrm_dff_matching_note <- function(ov) {
  if (!identical(ov$Method, "mh") || !isTRUE(ov$ElementsTested > 0L)) return(NULL)
  note <- paste("MH matches on the sum of category indices including the target.",
                "Differences and standard errors use rubric points. A difference at one level can also flag other levels.")
  if (isTRUE(ov$MirrorPairs > 0L))
    note <- paste(note, "Levels paired in MirrorLevel give opposite contrasts and the same test statistic. The pair alone cannot identify which level changed.")
  note
}

.mfrm_dff_flag_label <- function(adjustment) {
  if (is.null(adjustment) || is.na(adjustment)) return("Flagged DFF")
  if (adjustment == "none") return("Flagged DFF (p < .05)")
  sprintf("Flagged DFF (%s p < .05)", if (adjustment == "holm") "Holm" else adjustment)
}

.mfrm_dff_counts <- function(ov) {
  excluded <- ov$ElementsExcluded %||% NA_integer_
  adjustment <- if (is.na(ov$Adjustment %||% NA_character_)) "not recorded" else
    sprintf("%s (n = %d)", ov$Adjustment, ov$AdjustmentN)
  counts <- sprintf("Excluded: %s | Tested: %d | Unavailable: %d | Adjustment: %s",
          if (is.na(excluded)) "not recorded" else excluded, ov$ElementsTested,
          ov$ElementsUnavailable %||% NA_integer_, adjustment)
  minimum <- if (is.finite(ov$MinObs %||% NA_real_))
    sprintf("Minimum %d ratings per group", ov$MinObs)
  paste(c(minimum, counts, .mfrm_dff_small_group_note(ov),
          .mfrm_dff_dependence_note(ov), .mfrm_dff_matching_note(ov)), collapse = " | ")
}

.mfrm_print_dff_screen <- function(x) {
  cat(" ", .mfrm_dff_counts(x$overview), "\n")
  if (any(grepl("saved_split_refits_need_review", x$table[["InferenceReason"]], fixed = TRUE)))
    cat("  Rerun analyze_dff() or step_mfrm_diagnose() to check the split refits.\n")
  if (NROW(x$eligibility)) {
    cat("Eligibility (MinObs counts ratings per group, Persons counts distinct IDs)\n")
    print(x$eligibility, row.names = FALSE)
  }
  if (NROW(x$screening)) print(x$screening, row.names = FALSE)
  if (NROW(x[["mh_persons"]])) {
    cat("MH persons by group (distinct IDs before matching, in shared strata and in usable strata)\n")
    print(x$mh_persons, row.names = FALSE)
  }
}


print.mfrm_dff <- function(x, ..., type = c("contrast", "support", "pairwise")) {
  tp <- match.arg(type)
  if (tp == "support") return(.mfrm_print_dff_support(x))
  s <- summary(x)
  if (tp == "pairwise") {
    if (!NROW(s$pairwise)) {
      cat("No multi-group pairwise follow-up table is stored for this DFF result.\n")
      return(invisible(x))
    }
    cat(sprintf("DFF Pairwise Follow-Ups [%s | Facet: %s | Group: %s]\n",
                x$method, x$facet %||% "", x$group %||% ""))
    print(round_numeric_df(s$pairwise, 4L), row.names = FALSE)
    return(invisible(x))
  }
  if (identical(x$design, "multigroup")) {
    grps <- paste(x$groups, collapse = ", ")
    cat(sprintf(
      "Differential Facet Functioning [%s | Facet: %s | Group: %s (%d groups: %s; omnibus)]\n",
      x$method, x$facet %||% "", x$group %||% "", length(x$groups), grps
    ))
  } else {
    cat(sprintf(
      "Differential Facet Functioning [%s | Facet: %s | Group: %s (%s vs %s)]\n",
      x$method, x$facet %||% "", x$group %||% "", x$reference %||% "Ref", x$focal %||% "Focal"
    ))
  }
  if (!is.null(x$sign_note) && nzchar(x$sign_note)) {
    cat("  Sign convention:", x$sign_note, "\n")
  }
  if (!is.null(x[["anchor_levels"]])) {
    cat("  Designated anchor levels:", paste(x[["anchor_levels"]], collapse = ", "), "\n")
  } else if (isTRUE(s[["purification"]]$enabled)) {
    pf <- s[["purification"]]
    crit_lbl <- if (!is.null(pf$criterion) && nzchar(pf$criterion)) sprintf(" (%s)", pf$criterion) else ""
    cat(sprintf("  Purification%s: %s in %d step(s) | Split: %s | Anchor: %s\n",
                crit_lbl,
                if (isTRUE(pf$converged)) "converged" else "stopped",
                pf$iterations,
                if (length(pf$split_elements)) paste(pf$split_elements, collapse = ", ") else "(none)",
                if (length(pf$anchor_elements)) paste(pf$anchor_elements, collapse = ", ") else "(none)"))
  }
  if (is.data.frame(s$table) && nrow(s$table) > 0L) {
    print(round_numeric_df(s$table, 4L), row.names = FALSE)
  }
  .mfrm_print_dff_screen(s)
  if (identical(x$design, "multigroup") && NROW(s$pairwise)) {
    cat(sprintf("  Pairwise follow-ups: %d contrast(s) in $pairwise (use print(x, type = \"pairwise\")).\n",
                nrow(s$pairwise)))
  }
  invisible(x)
}
