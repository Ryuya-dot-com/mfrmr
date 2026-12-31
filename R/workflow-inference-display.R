.mfrm_obs_base_eta <- function(fit) {
  enc <- fit$encoding
  eta <- numeric(enc$n_obs)
  for (f in seq_along(enc$facets)) {
    fnm <- enc$facets[f]
    vals <- if (fnm %in% enc$base_facets) {
      fit$facets$Estimate[fit$facets$Facet == fnm]
    } else {
      fit$interactions$Estimate[fit$interactions$Interaction == fnm]
    }
    eta <- eta + enc$facet_signs[f] * vals[enc$facet_mat0[, f] + 1L]
  }
  eta
}

.mfrm_person_pop_mu <- function(fit) {
  enc <- fit$encoding
  if (identical(fit$method, "MML") && identical(enc$pop_mode, 1L) &&
      !is.null(enc$pop_X_mat) && nrow(enc$pop_X_mat) == enc$n_person &&
      ncol(enc$pop_X_mat) > 0L &&
      length(fit$population$coefficients) == ncol(enc$pop_X_mat)) {
    as.numeric(enc$pop_X_mat %*% fit$population$coefficients)
  } else {
    rep(0.0, enc$n_person)
  }
}

.tidymfrm_min_obs_for_decision <- function(min_obs_for_decision) {
  if (!is.numeric(min_obs_for_decision) || is.complex(min_obs_for_decision) ||
      !is.null(dim(min_obs_for_decision)) || length(min_obs_for_decision) != 1L ||
      !is.finite(min_obs_for_decision) || min_obs_for_decision != floor(min_obs_for_decision) ||
      min_obs_for_decision < 1L || min_obs_for_decision > .Machine$integer.max) {
    stop("`min_obs_for_decision` must be a single integer >= 1.", call. = FALSE)
  }
  as.integer(min_obs_for_decision)
}

.tidymfrm_cut_decisions <- function(fit, cuts, readiness = .mfrm_workflow_overview(fit)$readiness,
                                    min_obs_for_decision = 2L, by_person = FALSE,
                                    planned_coverage = NULL, settings_only = FALSE) {
  if (!is.numeric(cuts) || is.complex(cuts) || is.object(cuts) || !is.null(dim(cuts)) || any(!is.finite(cuts)))
    stop("`cut_scores` must contain finite numeric scores.", call. = FALSE)
  min_obs_for_decision <- .tidymfrm_min_obs_for_decision(min_obs_for_decision)
  lower_pass <- .mfrm_lower_pass(fit)
  .mfrm_require_step_prediction(fit)
  cuts <- sort(unique(cuts))
  if (settings_only) return(tibble::tibble(CutFairM = cuts))
  support <- .mfrm_score_support(fit)
  pt <- .mfrm_checked_persons(fit, support)
  hold <- .mfrm_person_record_hold(fit)
  records <- .mfrm_glance_person(fit, readiness)
  # Parameter intervals and cutoff tail probabilities have different denominators.
  ci <- .mfrm_parameter_table(fit, "persons", "model", .95)
  interval_available <- is.finite(ci$Lower) & is.finite(ci$Upper)
  n_intervals <- sum(interval_available)
  unverified <- .mfrm_person_quadrature_blocked(fit)
  blocked <- unverified | (support$blocked %||% rep(FALSE, nrow(pt)))
  enc <- fit$encoding
  bounds <- .mfrm_person_fair_bounds(fit, blocked)
  inverse <- bounds$inverse
  anchored <- if (length(enc$person_anchor) == nrow(pt)) is.finite(enc$person_anchor) else rep(FALSE, nrow(pt))
  # Use retained positive-weight row counts (fit$person$ObsCount is zero for
  # unanchored JML xtreme = 0 extremes excluded from plug-in fit diagnostics).
  positive <- enc$weight > 0
  ret_obs <- tabulate(enc$person0[positive] + 1L, nbins = enc$n_person)
  exposure <- ret_obs
  if (length(enc$duplicate_rows) && !identical(enc$repeated_ratings, "independent")) {
    cells <- enc$retained_data[positive, c(enc$person_col, enc$base_facets), drop = FALSE]
    exposure <- tabulate(enc$person0[positive][!.mfrm_cell_duplicates(cells)] + 1L, nbins = enc$n_person)
  }
  # Even a person with enough distinct cells has a score affected by the repeats.
  repeat_hold <- exposure < ret_obs
  unobserved <- ret_obs <= 0L
  insufficient_exp <- !unobserved & (exposure < min_obs_for_decision)
  eligible <- !blocked & !unobserved & !insufficient_exp & !repeat_hold
  ext_flag <- pt$ExtremeFlag
  is_extreme_max <- eligible & !anchored & (ext_flag == 1L)
  is_extreme_min <- eligible & !anchored & (ext_flag == -1L)
  monotone_resolved_max <- is_extreme_max & !is.finite(pt$FairM)
  monotone_resolved_min <- is_extreme_min & !is.finite(pt$FairM)

  midpoint <- .mfrm_fair_midpoint(fit)
  decision_fair <- .mfrm_restore_midpoint(pt$FairM, midpoint)
  span <- diff(range(.mfrm_rating_values(enc)))
  known <- function(x) {
    if (is.null(midpoint)) FALSE else midpoint$tie & x == midpoint$value
  }
  decision_fair[monotone_resolved_max] <- bounds$max[monotone_resolved_max]
  decision_fair[monotone_resolved_min] <- bounds$min[monotone_resolved_min]
  # Identified point scores can survive a missing SE or an unused category.
  # An optimizer endpoint, however, cannot establish a pass/fail decision.
  cal_blocked <- .mfrm_failed_calibration(fit, readiness) ||
    ("structural_likelihood_boundary" %in% readiness$reason_codes &&
       !(identical(fit$method, "MML") && !isTRUE(fit$control$facet_l2_pen > 0) &&
           !.mfrm_mml_has_location_boundary(fit)))
  if (cal_blocked) {
    decision_fair[] <- NA_real_
  } else {
    decision_fair[!eligible] <- NA_real_
  }

  is_mml_eap <- identical(fit$method, "MML") && identical(fit$score_method, "EAP") &&
    is.finite(fit$population$sigma) && fit$population$sigma > 0
  prob_basis <- if (is_mml_eap) "conditional_posterior" else "profile_likelihood_ratio"
  base_eta_obs <- .mfrm_obs_base_eta(fit)
  pop_mu <- .mfrm_person_pop_mu(fit)
  pop_sigma <- if (is_mml_eap) as.double(fit$population$sigma) else NA_real_
  alpha_obs <- if (length(fit$alpha_obs) == enc$n_obs) as.double(fit$alpha_obs) else double(0)
  slope_formula <- as.integer(enc$slope_formula %||% 0L)
  infit_used <- if (is_mml_eap && "PostInfitMnSq" %in% names(pt)) {
    ifelse(is.finite(pt$PostInfitMnSq), pt$PostInfitMnSq, pt$InfitMnSq)
  } else {
    pt$InfitMnSq
  }
  real_scale <- ifelse(is.finite(infit_used) & infit_used > 1.0, sqrt(infit_used), 1.0)

  wle_fair <- rep(NA_real_, nrow(pt))
  if (!cal_blocked && is_mml_eap && "WLE" %in% names(pt)) {
    ok_wle <- eligible & !anchored & is.finite(pt$WLE)
    for (i in which(ok_wle)) {
      mix <- bounds$mixes[[bounds$group[i]]]
      if (!any(!is.finite(mix))) {
        wle_fair[i] <- bounds$curve(pt$WLE[i], mix)
      }
    }
  }

  wle_fair <- .mfrm_restore_midpoint(wle_fair, midpoint)
  extreme <- .mfrm_extreme_person(fit)
  n_finite <- sum(is.finite(pt$Estimate) & !blocked & !unobserved & !cal_blocked)
  n_insuff <- sum(insufficient_exp)
  out <- tibble::as_tibble(do.call(rbind, lapply(cuts, function(ct) {
    threshold <- if (cal_blocked) rep(NA_real_, nrow(pt)) else inverse(ct)
    prob_eligible <- !nzchar(hold) & !cal_blocked & readiness$ready & eligible &
      is.finite(threshold) & !anchored
    pm <- pr <- rep(NA_real_, nrow(pt))
    if (any(prob_eligible)) {
      res <- mfrm_cpp_cut_probabilities(
        n_person = as.integer(enc$n_person),
        n_cat = as.integer(enc$n_cat),
        person0 = as.integer(enc$person0),
        score0 = as.integer(enc$score0),
        weight = as.double(enc$weight),
        base_eta_obs = as.double(base_eta_obs),
        step_cum_mat = as.matrix(fit$step_cumulative),
        step_group0 = as.integer(enc$step_group0),
        step_cat_min = as.integer(enc$step_cat_min),
        step_cat_max = as.integer(enc$step_cat_max),
        alpha_obs = alpha_obs,
        slope_formula = slope_formula,
        mode = if (is_mml_eap) "mml_posterior" else "profile_lr",
        person_theta = as.double(pt$Estimate),
        person_extreme_flag = as.integer(ext_flag),
        person_cut_theta = ifelse(prob_eligible, as.double(threshold), NA_real_),
        pop_mu = as.double(pop_mu),
        pop_sigma = pop_sigma
      )
      pm <- if (lower_pass) 1 - res$prob else res$prob
      pr <- ifelse(is.finite(res$z), stats::pnorm(res$z / real_scale, lower.tail = !lower_pass), NA_real_)
    }
    count_band <- function(p, lo, hi) {
      if (any(is.finite(p))) sum(p > lo & p < hi, na.rm = TRUE) else NA_integer_
    }
    finite_cut <- threshold[is.finite(threshold)]
    # Only strictly interior cuts resolve unanchored JML extremes by monotone dominance.
    interior_cut <- is.finite(bounds$min) & is.finite(bounds$max) &
      ct > bounds$min & ct < bounds$max
    eff_fair <- decision_fair
    eff_fair[(monotone_resolved_max | monotone_resolved_min) & !interior_cut] <- NA_real_
    pass <- .mfrm_cut_pass(eff_fair, ct, span,
      known(eff_fair) | monotone_resolved_max | monotone_resolved_min, lower = lower_pass)
    unresolved <- is.finite(eff_fair) & is.na(pass)
    n_elig <- sum(!is.na(pass))
    n_ext_resolved <- sum((monotone_resolved_max | monotone_resolved_min) & !is.na(pass))
    n_ext_excl <- sum(extreme & is.na(pass))
    n_pending <- nrow(pt) - n_elig
    n_low_ev_ext <- if (any(is.finite(pm))) {
      sum((is_extreme_max | is_extreme_min) & pm > 0.05 & pm < 0.95, na.rm = TRUE)
    } else {
      NA_integer_
    }
    n_clear_pass <- if (any(is.finite(pm))) sum(pm >= 0.95, na.rm = TRUE) else NA_integer_
    n_clear_fail <- if (any(is.finite(pm))) sum(pm <= 0.05, na.rm = TRUE) else NA_integer_
    n_compared <- n_disc <- NA_integer_
    if (is_mml_eap) {
      wle_pass <- .mfrm_cut_pass(wle_fair, ct, span, known(wle_fair), lower = lower_pass)
      comparable <- !is.na(pass) & !is.na(wle_pass)
      n_compared <- sum(comparable)
      if (n_compared) n_disc <- sum(pass[comparable] != wle_pass[comparable])
    }
    # This comparison is with the attainable endpoint, independently of WLE.
    n_shrink_rev <- 0L
    if (is_mml_eap) {
      n_shrink_rev <- if (!any(!is.na(pass) & !anchored)) NA_integer_ else sum(!is.na(pass) &
        ((is_extreme_max & (pass == lower_pass) & is.finite(bounds$max) & ct < bounds$max) |
         (is_extreme_min & (pass != lower_pass) & is.finite(bounds$min) & ct > bounds$min)))
    }
    why <- unique(c(
      readiness$reason_codes,
      if (nzchar(hold)) hold,
      if (records$status == "not_assessed") "rating_records_not_assessed",
      if (records$status == "review") fit$person_intervals$reason_codes,
      if (any(unverified)) "person_quadrature_not_verified",
      if (any(support$blocked)) c("fair_score_not_verified", support$reason),
      if (any(extreme)) "extreme_person_score",
      if (any(anchored)) "fixed_by_design",
      if (any(repeat_hold)) "repeated_rating_cells_require_review",
      if (any(insufficient_exp)) "insufficient_exposure",
      if (any(unresolved)) "cut_numerically_unresolved",
      if (isTRUE(n_shrink_rev > 0L)) "extreme_shrinkage_reversal",
      if (!cal_blocked && any(!blocked & !is.finite(threshold))) "cut_outside_open_fair_score_range",
      if (is_mml_eap && n_compared < sum(!is.na(pass) & !anchored)) "some_wle_comparisons_unavailable",
      if (n_intervals < nrow(pt)) "some_person_intervals_unavailable",
      if (any(!is.finite(pm) | !is.finite(pr))) "some_cutoff_probabilities_unavailable"
    ))
    row <- list2DF(list(
      CutFairM = ct,
      CutLogit = if (length(finite_cut) == nrow(pt) && diff(range(finite_cut)) < 1e-8) finite_cut[1L] else NA_real_,
      CutLogitMin = if (length(finite_cut)) min(finite_cut) else NA_real_,
      CutLogitMax = if (length(finite_cut)) max(finite_cut) else NA_real_,
      TotalPersons = as.integer(nrow(pt)),
      DecisionEligible = as.integer(n_elig),
      PassAvailable = as.integer(n_elig),
      FiniteMeasureCount = as.integer(n_finite),
      ModelIntervalCount = n_intervals,
      ExtremeResolved = as.integer(n_ext_resolved),
      ExtremeExcluded = as.integer(n_ext_excl),
      PendingCount = as.integer(n_pending),
      InsufficientExposureCount = as.integer(n_insuff),
      RepeatedCellPersons = sum(repeat_hold),
      PassCount = if (n_elig > 0L) sum(pass, na.rm = TRUE) else NA_integer_,
      PassRatePct = if (n_elig > 0L) 100 * mean(pass, na.rm = TRUE) else NA_real_,
      ClearPass_Model = n_clear_pass,
      Borderline90_ModelSE = count_band(pm, 0.05, 0.95),
      ClearFail_Model = n_clear_fail,
      Borderline90_RealSE = count_band(pr, 0.05, 0.95),
      LowEvidenceExtreme = n_low_ev_ext,
      Available_ModelSE = sum(is.finite(pm)),
      Available_RealSE = sum(is.finite(pr)),
      Unavailable_ModelSE = sum(!is.finite(pm)),
      Unavailable_RealSE = sum(!is.finite(pr)),
      EAP_WLE_Compared = as.integer(n_compared),
      EAP_WLE_Discordant = as.integer(n_disc),
      ExtremeShrinkageReversal = as.integer(n_shrink_rev),
      ProbabilityBasis = prob_basis,
      InferenceStatus = if (!length(why)) "ready" else "review_required",
      InferenceReason = paste(why, collapse = "; "),
      CalibrationStatus = readiness$status %||% .mfrm_readiness(fit)$status,
      PersonIntervalStatus = records$status,
      PersonIntervalReason = records$reason,
      DecisionRule = if (lower_pass) "Fair(M) <= CutFairM" else "Fair(M) >= CutFairM"
    ))
    # Individual plots and companion comparisons use the same eligibility.
    if (by_person) {
      reason <- rep("", nrow(pt))
      reason[is.na(pass)] <- "fair_score_unavailable"
      reason[unresolved] <- "cut_numerically_unresolved"
      reason[(monotone_resolved_max | monotone_resolved_min) & !interior_cut] <- "cut_outside_open_fair_score_range"
      reason[unverified] <- "person_quadrature_not_verified"
      if (cal_blocked) reason[] <- "calibration_unavailable"
      reason[unobserved | insufficient_exp] <- "insufficient_exposure"
      reason[repeat_hold] <- "repeated_rating_cells_require_review"
      row$individual <- list(data.frame(
        Person = pt$Person, CutFairM = ct, PositiveRatings = ret_obs, DecisionRatings = exposure,
        Decision = ifelse(is.na(pass), "Pending", ifelse(pass, "Pass", "Fail")),
        DecisionReason = reason, CutLogit = threshold, ProbabilityBasis = prob_basis,
        ModelScreenValue = pm, Borderline90_ModelSE = pm > .05 & pm < .95,
        ModelIntervalAvailable = interval_available,
        stringsAsFactors = FALSE
      ))
    }
    row
  })))
  if (by_person && nrow(out)) {
    individual <- do.call(rbind, out$individual)
    out$individual <- NULL
    attr(out, "person_decisions") <- individual
  }
  .tidymfrm_cut_roster(out, planned_coverage)
}

# Pass rates use the fitted cohort. An assignment roster is separate evidence
# about which persons are absent from it or appear only in the ratings.
.tidymfrm_cut_roster <- function(dec, roster) {
  if (!NROW(dec)) return(dec)
  dec$ExpectedOnlyPersons <- roster$ExpectedOnlyPersons %||% NA_integer_
  dec$UnexpectedPersons <- roster$UnexpectedPersons %||% NA_integer_
  dec$ExpectedPersons <- dec$TotalPersons - dec$UnexpectedPersons + dec$ExpectedOnlyPersons
  if (isTRUE(dec$ExpectedOnlyPersons[1L] > 0L | dec$UnexpectedPersons[1L] > 0L)) {
    dec$InferenceStatus <- "review_required"
    dec$InferenceReason <- paste0(ifelse(nzchar(dec$InferenceReason),
      paste0(dec$InferenceReason, "; "), ""), "roster_person_mismatch")
  }
  dec
}

.tidymfrm_cut_roster_note <- function(dec) {
  if (NROW(dec) && isTRUE(dec$ExpectedOnlyPersons[1L] > 0L | dec$UnexpectedPersons[1L] > 0L))
    sprintf(paste("Of %d people on the roster, %d lack retained ratings.",
                  "The fitted cohort of %d includes %d outside the roster.",
                  "Pass rates use eligible fitted persons. Reconcile the roster before reporting."),
            dec$ExpectedPersons[1L], dec$ExpectedOnlyPersons[1L], dec$TotalPersons[1L], dec$UnexpectedPersons[1L])
}

.tidymfrm_cut_count <- function(x) {
  # Extreme totals can be resolved at interior cutoffs only.
  paste(unique(range(x)), collapse = " to ")
}

.tidymfrm_cut_context <- function(dec) {
  if (!NROW(dec) || is.null(dec$PersonIntervalStatus)) return(NULL)
  x <- dec[1L, ]
  basis <- if (x$ProbabilityBasis == "conditional_posterior")
    "conditional posterior probability" else "profile or boundary tail screen"
  c(if (length(x[["DecisionRule"]])) paste("Pass rule", x$DecisionRule),
    sprintf("Point decisions use Fair(M) in rubric points. Calibration %s. Person intervals %s (%d/%d available).",
            x$CalibrationStatus, x$PersonIntervalStatus, x$ModelIntervalCount, x$TotalPersons),
    if (isTRUE(x[["RepeatedCellPersons"]] > 0L))
      sprintf("%d person(s) have unresolved repeated rating cells. Verify independent occasions or correct the records before deciding.",
              x$RepeatedCellPersons),
    if (!is.na(x$PersonIntervalReason))
      paste0("Check the scoring records and interval restrictions (", x$PersonIntervalReason, "). Treat pass counts as descriptive."),
    if (any(dec$Available_ModelSE > 0))
      sprintf("Model review uses the %s strictly between 0.05 and 0.95. Do not count overlapping Real-SE bars.", basis)
    else "No model screen available. A missing count does not mean zero borderline cases.")
}

.tidymfrm_cut_note <- function(dec, fit) {
  if (!NROW(dec)) return(NULL)
  n <- if ("DecisionEligible" %in% names(dec)) dec$DecisionEligible else dec$PassAvailable
  total <- nrow(fit$person)
  n_fin <- if ("FiniteMeasureCount" %in% names(dec)) dec$FiniteMeasureCount[1L] else sum(is.finite(fit$person$Estimate))
  n_ext_res <- if ("ExtremeResolved" %in% names(dec)) dec$ExtremeResolved else 0L
  n_ext_excl <- if ("ExtremeExcluded" %in% names(dec)) dec$ExtremeExcluded else
    sum(.mfrm_extreme_person(fit) & is.na(.mfrm_checked_persons(fit)$FairM))
  n_insuff <- if ("InsufficientExposureCount" %in% names(dec)) dec$InsufficientExposureCount[1L] else 0L
  n_low_ev <- if ("LowEvidenceExtreme" %in% names(dec)) max(c(0L, dec$LowEvidenceExtreme), na.rm = TRUE) else 0L
  n_shrink <- if ("ExtremeShrinkageReversal" %in% names(dec)) max(c(0L, dec$ExtremeShrinkageReversal), na.rm = TRUE) else 0L
  context <- .tidymfrm_cut_context(dec)
  if (all(n == total) && n_fin == total && all(dec$InferenceStatus == "ready")) return(context)
  c(context, sprintf("Decision-eligible persons: %s of %d (finite logit measures: %d of %d).",
            .tidymfrm_cut_count(n), total, n_fin, total),
    .tidymfrm_cut_roster_note(dec),
    if (any(grepl("optimizer_not_converged", dec$InferenceReason)))
      "Calibration did not converge. All decisions are pending until convergence is established.",
    if (length(dec$ModelIntervalCount))
      sprintf("Finite 95%% model intervals: %d of %d. Pending decisions per cutoff: %s.",
              dec$ModelIntervalCount[1L], total, .tidymfrm_cut_count(dec$PendingCount)),
    if (any(dec$EAP_WLE_Compared < total, na.rm = TRUE))
      sprintf("EAP and WLE decisions can be compared for %s of %d persons per cutoff. With no comparisons the disagreement count is unavailable.",
              .tidymfrm_cut_count(dec$EAP_WLE_Compared), total),
    if (any(n != n[1L])) "Eligibility varies by cutoff. Read DecisionEligible for each pass rate.",
    if (any(n_ext_res > 0L))
      sprintf("Monotone dominance resolves %s unanchored extreme total(s) per cutoff despite missing finite JML measures. This applies only at interior cutoffs. Where available, uncertainty uses a discrete one-sided boundary tail probability. Use control = list(facets_compat = TRUE) only when matching FACETS Xtreme = 0.3 tables.",
              .tidymfrm_cut_count(n_ext_res)),
    if (any(n_ext_excl > 0L))
      sprintf("%s extreme-score person(s) remain pending. Check score support, exposure and whether the cutoff is strictly inside each person's attainable range.",
              .tidymfrm_cut_count(n_ext_excl)),
    if (isTRUE(n_insuff > 0L))
      sprintf("%d person(s) are held pending under min_obs_for_decision.", n_insuff),
    if (isTRUE(n_shrink > 0L))
      sprintf("MML EAP prior shrinkage reversed up to %d extreme-score decision(s) per cutoff relative to the attainable endpoint. Compare EAP with person_score = 'WLE' at the same calibration and cutoff. Record the scoring rule and the reason for choosing it.",
              n_shrink),
    if (isTRUE(n_low_ev > 0L))
      sprintf("%d extreme-score person(s) fall in the 90%% borderline band (low rating exposure or lenient assignment); collect additional ratings if high-stakes confirmation is needed.",
              n_low_ev),
    if (!any(n > 0L)) "Pass counts and rates are unavailable."
    else if (any(n < total)) "Pass rates describe only decision-eligible persons. Keep pending decisions separate.",
    if (any(n < total)) "Do not count missing scores as failures.",
    if (any(grepl("fixed_by_design", dec$InferenceReason)))
      "Fixed abilities have no estimated intervals. Exclude them from borderline counts.",
    if (any(n > 0L) && all(dec$Available_ModelSE == 0 & dec$Available_RealSE == 0))
      "Borderline counts are unavailable. Report only descriptive counts at the cutoff."
    else if (any(dec$Available_ModelSE < n | dec$Available_RealSE < n))
      "Check the number of available cutoff probabilities on each scale before reporting borderline counts.",
    if (any(grepl("cut_outside_open_fair_score_range", dec$InferenceReason)))
      "Check the cutoff against each person's attainable score range. An endpoint has no finite logit cutoff.")
}

.mfrm_person_hold_note <- function(fit) {
  hold <- .mfrm_person_record_hold(fit)
  if (nzchar(hold))
    sprintf("Person ability and Fair Average intervals withheld (%s). Treat point scores as descriptive.", hold)
}

.tidymfrm_review_note <- function(wf, readiness) {
  dec <- wf$diagnostics$decisions
  records <- .mfrm_person_hold_note(wf$fit)
  if (length(records)) {
    checks <- wf$fit$person_intervals$checks
    records <- c(records, checks$Action[checks$Status == "withheld"])
  }
  if (any(grepl("fair_score_not_verified", dec$InferenceReason))) {
    reason <- .mfrm_score_support(wf$fit)$reason
    return(c(records, .mfrm_score_message(reason, wf$fit$interactions),
             "After correcting verified errors or collecting additional ratings, refit and recheck the number with usable scores. Keep unresolved decisions pending."))
  }
  c(records, if (isFALSE(readiness$ready))
    .mfrm_review_action(readiness$reason_codes, wf$fit$interactions))
}

.tidymfrm_location_count <- function(rt) {
  status <- rt[["LocationScreenStatus"]]
  if (is.null(status)) return("Location screen status unavailable")
  checked <- status %in% c("not_flagged", "flagged_severe", "flagged_lenient")
  sprintf("Location screen applied to %d/%d raters", sum(checked), nrow(rt))
}

.tidymfrm_small_panel_note <- function(dg) {
  if (isTRUE(dg$readiness$ready) && NROW(dg$raters) && sum(is.finite(dg$raters$Estimate)) <= 5L)
    "With five or fewer finite locations the distance from the panel mean cannot flag a rater (location screen not applicable). Check planned comparisons with mfrm_contrasts()."
}

.tidymfrm_model_label <- function(fit, fit_summary) {
  fit_summary$model_label %||% .mfrm_model_label(fit$model, unique(fit$slopes$Facet))
}

.tidymfrm_linkage_notes <- function(wf) {
  x <- wf$connectivity$rater_linkage
  if (is.null(x)) return(character())
  result <- sprintf("Person-by-%s graph: %d connected component(s).", x$facet, x$n_components)
  if (x$n_components > 1L) {
    result <- c(result, paste("No persons are shared across these components.",
                              "Cross-component comparisons depend on calibration assumptions or anchors."))
    if (!is.null(wf$fit) && identical(wf$fit$method, "MML") &&
        identical(wf$fit$population$mode, "fixed")) {
      result <- c(result, "This MML calibration uses a common fixed ability distribution.")
    }
  }
  if (length(x$bridge_persons)) {
    result <- c(result, paste(
      "Removing any one of these linking persons separates the observed rater panels:",
      paste(x$bridge_persons, collapse = ", ")
    ))
  }
  common <- .mfrm_common_note(x$without_common)
  c(result, if (length(wf$spec$rater_facet))
      "Rater contrasts concern the fitted raters. For future raters, check the sampling design and G-study assumptions.",
    common, if (length(common))
    paste("Check whether raters scored the same responses. Use response_id to distinguish recordings.",
          "Review comparisons within panels before relying on links through the common set."))
}

.tidymfrm_observed_scores <- function(wf, raters) {
  enc <- wf$fit$encoding
  categories <- .mfrm_rating_values(enc)
  score <- categories[enc$score0 + 1L]
  rater <- enc$retained_data[[wf$spec$rater_facet]]
  counts <- table(factor(rater, levels = raters$Level),
                  factor(enc$score0 + 1L, levels = seq_along(categories)))
  totals <- rowSums(counts)
  endpoints <- .mfrm_score_endpoints(enc)
  index <- match(as.character(rater), raters$Level)
  raters$AtMinimum <- tabulate(index[endpoints$low], nbins = nrow(raters))
  raters$AtMaximum <- tabulate(index[endpoints$high], nbins = nrow(raters))
  raters$SDScore <- vapply(split(score, factor(rater, levels = raters$Level)), stats::sd, numeric(1), USE.NAMES = FALSE)
  range_end <- function(i, end) {
    used <- categories[counts[i, ] > 0]
    if (length(used)) end(used) else NA_real_
  }
  raters$ObservedMin <- vapply(seq_len(nrow(counts)), range_end, numeric(1), end = min)
  raters$ObservedMax <- vapply(seq_len(nrow(counts)), range_end, numeric(1), end = max)
  raters$ScorePattern <- ifelse(totals > 0 & raters$AtMinimum == totals, "All ratings at minimum",
                                ifelse(totals > 0 & raters$AtMaximum == totals, "All ratings at maximum", ""))
  long <- as.data.frame(counts, responseName = "Count", stringsAsFactors = FALSE)
  names(long)[1:2] <- c("Level", "Category")
  long$Category <- categories[as.integer(long$Category)]
  long$Allowed <- TRUE
  if (any(enc$step_cat_min > 0L | enc$step_cat_max < length(categories) - 1L)) {
    detail <- .mfrm_category_use(wf$fit, wf$spec$rater_facet, detail = TRUE)
    pos <- match(long$Level, unique(detail$Rater))
    k <- (pos - 1L) * length(categories) + match(long$Category, categories)
    long$Allowed <- detail$Allowed[k]
  }
  long$Status <- ifelse(!long$Allowed, "Outside rubric", ifelse(long$Count > 0L, "Observed", "Unused"))
  list(raters = raters, counts = long)
}

.tidymfrm_diagnostic_fit_basis <- function(fit) {
  fit[c("model", "method", "score_method", "loglik", "xi",
        if (!is.null(fit$rating_levels)) "rating_levels")]
}

.tidymfrm_unexpected <- function(obs) {
  rows <- which(.tidymfrm_obs_col(obs, "UnexpectedFlag"))
  z <- .tidymfrm_obs_col(obs, "StdResidual")
  cases <- obs[rows[order(-abs(z[rows]))], , drop = FALSE]
  attr(cases, "metric_cols") <- attr(obs, "metric_cols", exact = TRUE)
  cases
}

.tidymfrm_check_diagnostics <- function(wf) {
  diagnostics <- wf$diagnostics
  fit <- wf$fit
  if (is.null(diagnostics) || is.null(fit)) return(wf)

  matches <- if (!is.null(diagnostics$fit_basis)) {
    identical(diagnostics$fit_basis, .tidymfrm_diagnostic_fit_basis(fit))
  } else {
    # Older saved workflows have no fit identity but retain fitted residuals.
    observations <- diagnostics$observations
    isTRUE(all.equal(.tidymfrm_obs_col(observations, "Expected"),
                     as.numeric(stats::fitted(fit, type = "response")),
                     tolerance = 1e-10)) &&
      isTRUE(all.equal(.tidymfrm_obs_col(observations, "StdResidual"),
                       as.numeric(stats::residuals(fit, type = "pearson")),
                       tolerance = 1e-10))
  }
  # Changing the plug-in correction leaves coefficients and residuals unchanged.
  # Older workflows also retain the two plug-in statistics, keyed by rater.
  rt <- diagnostics$raters
  if (matches && NROW(rt)) {
    fc <- fit$facets[fit$facets$Facet == wf$spec$rater_facet, , drop = FALSE]
    rows <- match(rt$Level, fc$Level)
    matches <- !anyNA(rows) && length(rows) == nrow(fc) && !anyDuplicated(rows)
    for (metric in c("InfitZSTD", "OutfitZSTD")) {
      stored <- rt[[paste0("Plugin", metric)]] %||% rt[[metric]]
      if (!is.null(stored))
        matches <- matches && identical(unname(stored), unname(fc[[metric]][rows]))
    }
  }
  if (!matches) {
    wf[c("diagnostics", "method_comparison")] <- list(NULL)
    if (!is.null(wf[["testlet"]])) {
      wf[c("testlet", "testlet_comparison", "testlet_comparison_reason")] <- list(NULL)
      wf$testlet_reason <- "The calibration changed. Repeat the companion testlet audit."
    }
  } else if (!is.null(diagnostics$observations) &&
             !".calibration_row" %in% names(attr(diagnostics$observations, "metric_cols", exact = TRUE))) {
    obs <- diagnostics$observations
    nm <- tail(make.unique(c(names(obs), ".calibration_row")), 1L)
    obs[[nm]] <- fit$encoding$retained_rows %||% rep(NA_integer_, nrow(obs))
    metrics <- c(attr(obs, "metric_cols", exact = TRUE), .calibration_row = nm)
    attr(obs, "metric_cols") <- metrics
    wf$diagnostics$observations <- obs
    cases <- diagnostics$unexpected
    if (!is.null(cases)) {
      pos <- match(.tidymfrm_obs_col(cases, ".row_id"), .tidymfrm_obs_col(obs, ".row_id"))
      cases[[nm]] <- obs[[nm]][pos]
      attr(cases, "metric_cols") <- metrics
      wf$diagnostics$unexpected <- cases
    }
  }
  # Older workflows encoded missing residuals as FALSE.
  obs <- wf$diagnostics$observations
  if (!is.null(obs)) {
    flag <- .mfrm_residual_flags(.tidymfrm_obs_col(obs, "StdResidual"))
    if (!identical(flag, .tidymfrm_obs_col(obs, "UnexpectedFlag"))) {
      obs[[.tidymfrm_obs_col_name(obs, "UnexpectedFlag")]] <- flag
      wf$diagnostics$observations <- obs
      wf$diagnostics$unexpected <- .tidymfrm_unexpected(obs)
    }
  }
  wf
}

# Keep the fit screen separate from the availability of a group comparison.
.tidymfrm_dff_review <- function(rt, dg) {
  review <- .tidymfrm_dff_summary(dg)$review
  if (!NROW(review)) return(rt)
  index <- match(rt$Level, review$Level)
  rows <- which(!is.na(index))
  if (!length(rows)) return(rt)
  check <- review[index[rows], , drop = FALSE]
  rt$RecommendedAction[rows] <- paste(rt$RecommendedAction[rows], "Group comparison -",
                                      paste0(check$Decision, "."), check$NextCheck)
  rt
}

# Both companion models use the same observed ratings. Neither corrects
# their selection or guarantees independence under a declared halo effect.
.tidymfrm_companion_records <- function(x, fit, fitted = FALSE) {
  if (inherits(x, "mfrm_testlet") && !is.null(fit[["direction"]]))
    x <- .mfrm_attach_direction(x, fit[["direction"]])
  hold <- .mfrm_person_record_hold(fit)
  review <- fit[["person_intervals"]]
  if (!is.null(review)) {
    reasons <- review$checks$Reason[review$checks$Status == "review"]
    codes <- if (nzchar(hold)) strsplit(hold, "; ", fixed = TRUE)[[1L]] else character()
    x$person_intervals <- list(status = if (length(codes)) "withheld" else
      if (length(reasons)) "review" else "conditional",
      reason_codes = c(codes, reasons), hold_codes = codes)
  }
  if (!nzchar(hold)) return(x)
  if (inherits(x, "mfrm_testlet")) {
    x$readiness$person_record_hold <- hold
    x$eap_reliability <- NA_real_
    fields <- intersect(c("SD", "Lower", "Upper", "FairLower", "FairUpper"), names(x$person))
    x$person[fields] <- NA_real_
    x$person$InferenceReason <- hold
    # Include this restriction when the fit is created. Never re-sign a saved fit.
    if (fitted)
      x$provenance$manifest[["parameters_sha256"]] <- .mfrm_sha256(.testlet_scoring_parameters(x))
  } else if (inherits(x, "mfrm_drift")) {
    x$person_table$ThetaPSD <- NA_real_
    x$person_table$InferenceReason <- hold
    x$model_summary$EAPReliability <- NA_real_
    x$checks$person_record_hold <- hold
    x <- .drift_refresh_object(x)
  }
  x
}

# Rebuild from the two fitted models, never from a previous classification.
.tidymfrm_testlet_comparison <- function(wf, decisions = NULL) {
  if (is.null(wf[["testlet"]])) {
    if (!is.null(wf[["testlet_comparison"]]) || !is.null(wf[["testlet_comparison_reason"]]))
      wf[c("testlet_comparison", "testlet_comparison_reason")] <- list(NULL)
    return(wf)
  }
  wf[c("testlet_comparison", "testlet_comparison_reason")] <- list(NULL)
  wf$testlet <- .tidymfrm_companion_records(.testlet_review_saved(wf$testlet), wf$fit)
  if (!identical(wf$fit$method, "MML")) return(wf)
  cmp <- tryCatch(compare_mfrm(wf$fit, wf$testlet, warn_constraints = FALSE), error = identity)
  if (inherits(cmp, "error")) {
    wf$testlet_comparison_reason <- conditionMessage(cmp)
    return(wf)
  }
  wf$testlet_comparison <- cmp
  if (!NROW(decisions)) {
    if (length(wf$diagnostics$withheld_cuts))
      wf$testlet_comparison_reason <- "Repeat the diagnosis with the minimum rating count to compare decisions."
    return(wf)
  }
  valid <- is.finite(decisions$CutLogit) &
    !grepl("cut_outside_open_fair_score_range", decisions$InferenceReason, fixed = TRUE)
  if (!all(valid))
    wf$testlet_comparison_reason <- "Testlet decisions omit cutoffs without a common finite logit."
  if (!any(valid)) return(wf)
  person <- attr(decisions, "person_decisions", exact = TRUE)
  pending <- person$Person[person$Decision == "Pending" & person$CutFairM %in% decisions$CutFairM[valid]]
  use <- cmp$persons$Comparable & !cmp$persons$Person %in% pending
  if (!any(use)) {
    wf$testlet_comparison_reason <- cmp$comparison_basis$ic_reason %||%
      "No eligible persons have comparable scores for testlet decisions."
    return(wf)
  }
  cuts <- sort(unique(decisions$CutLogit[valid]))
  wf$testlet_comparison <- .mfrm_classify_testlet_pair(cmp, cuts, use, lower = .mfrm_lower_pass(wf$fit))
  wf
}

# Recheck saved workflows at every reporting entry without refitting the model.
.tidymfrm_refresh <- function(wf, separate_dff = FALSE, response_id = NULL, report = TRUE) {
  wf <- .tidymfrm_check_diagnostics(wf)
  old_linkage <- wf$connectivity$rater_linkage
  legacy <- !is.null(wf$fit$encoding) && !"rater_panels" %in% names(wf$spec)
  if (legacy || !"rater_linkage" %in% names(wf$connectivity) ||
      (!is.null(old_linkage) && !all(c("robustness", "without_common") %in% names(old_linkage)))) {
    sp <- wf$spec
    linkage <- if (is.null(wf$fit$encoding)) {
      data <- .mfrm_recode_fit_input(wf$data, sp$person, sp$facets, sp$score, sp$missing_codes)
      check_mfrm_connectivity(data, sp$person, sp$facets, sp$score, rating_min = sp$rating_min,
        rating_max = sp$rating_max, rating_levels = sp$rating_levels, rater_facet = sp$rater_facet, network = TRUE,
        rater_panels = sp$rater_panels)$rater_linkage
    } else {
      .mfrm_rater_linkage(wf$fit$encoding, sp$rater_facet, network = TRUE, rater_panels = sp$rater_panels)
    }
    if (legacy && (!is.null(wf$planned_coverage) || NROW(old_linkage$robustness$panel_resistance))) {
      warning("The saved workflow lacks its original roster or panel definitions. Only observed linkage is shown. Rebuild with mfrm_workflow(fit = ..., expected_design = ..., rater_panels = ...).", call. = FALSE)
      wf[c("planned_coverage", "missing_by_level")] <- list(NULL)
    }
    wf$connectivity["rater_linkage"] <- list(linkage)
    wf$spec["rater_panels"] <- list(sp$rater_panels)
  }
  wf <- .tidymfrm_refresh_design(wf, response_id)
  # Earlier comparisons stored only the maximum, not the other calibrations.
  cmp <- wf[["method_comparison"]]
  if (NROW(cmp) && !"RatersExcluded" %in% names(cmp)) {
    ok <- if ("InferenceStatus" %in% names(cmp)) cmp$InferenceStatus %in% "ready" else rep(FALSE, nrow(cmp))
    held <- !ok | !ok[1L]
    if (any(held)) {
      if ("RatersCompared" %in% names(cmp)) cmp$RatersCompared[held] <- NA_integer_
      if ("RaterMaxDiff" %in% names(cmp)) cmp$RaterMaxDiff[held] <- NA_real_
      if (!"ComparisonNote" %in% names(cmp)) cmp$ComparisonNote <- NA_character_
      cmp$ComparisonNote[held] <- "Refit both methods to check which rater locations can be compared."
      wf$method_comparison <- cmp
    }
  }
  if (!is.null(wf[["bootstrap"]]) && nzchar(.mfrm_record_reason(wf$fit))) {
    wf["bootstrap"] <- list(NULL)
    wf$bootstrap_reason <- .mfrm_record_reason(wf$fit)
  }
  bootstrap <- wf[["bootstrap"]]
  if (!is.null(bootstrap) && !("BootstrapAvailable" %in% names(bootstrap))) {
    wf["bootstrap"] <- list(NULL)
    wf$bootstrap_reason <- paste(
      "The saved bootstrap predates model-specification and refit checks.",
      "Refit with the current workflow for bootstrap intervals."
    )
  } else if (!is.null(bootstrap) && !"Fixed" %in% names(bootstrap)) {
    fixed <- .mfrm_fixed_facet_rows(wf$fit$encoding, bootstrap)
    bootstrap$Fixed <- fixed
    fields <- c("ModelSE", "BootstrapSE", "BootLower95", "BootUpper95", "BootstrapAvailable")
    for (name in intersect(fields, names(bootstrap)))
      bootstrap[[name]][fixed] <- NA
    wf$bootstrap <- bootstrap
  }
  if (!is.null(wf[["bootstrap"]]) && !"BootstrapStatus" %in% names(wf$bootstrap)) {
    b <- wf$bootstrap
    b$BootLower95 <- b$BootUpper95 <- NA_real_
    b$BootstrapStatus <- ifelse(b$Fixed, "fixed", "legacy_limits")
    wf$bootstrap <- b
    wf$bootstrap_reason <- .mfrm_boot_note(b$BootstrapStatus)
  }
  if (!is.null(wf[["drift"]]) && inherits(wf[["drift"]], "mfrm_drift")) {
    unsupported <- .tidymfrm_drift_unsupported(wf$fit)
    if (length(unsupported)) {
      wf["drift"] <- list(NULL)
      wf$drift_reason <- unsupported
      warning("Saved dynamic drift withheld. ", unsupported, call. = FALSE)
    } else wf[["drift"]] <- .tidymfrm_companion_records(.drift_refresh_object(wf[["drift"]]), wf$fit)
  }
  if (!is.null(wf$gtheory)) {
    wf$gtheory <- .mfrm_refresh_gstudy(wf$gtheory)
  }
  if (!is.null(wf$fit)) {
    wf$fit <- .mfrm_refresh_steps(wf$fit)
    wf$fit <- .mfrm_mask_gmfrm_fair(wf$fit)
  }
  if (is.null(wf$fit) || is.null(wf$diagnostics)) return(.tidymfrm_testlet_comparison(wf))
  original <- wf$diagnostics
  wf["diagnostics"] <- list(.tidymfrm_screen_settings(original))
  if (is.null(wf$diagnostics)) {
    wf$screen_reason <- paste("Saved screening settings are missing or inconsistent.",
      "Diagnostics withheld. Run step_mfrm_diagnose() with the original fit_method and screening limits.")
    # Keep the settings needed for recovery, never the obsolete classifications.
    wf$screen_migration <- list(screen_reason = wf$screen_reason,
      cut_scores = original[["withheld_cuts"]] %||% original$decisions$CutFairM,
      min_obs_for_decision = original[["min_obs_for_decision"]])
    warning(wf$screen_reason, call. = FALSE)
    return(.tidymfrm_testlet_comparison(wf))
  }
  wf$screen_reason <- wf$screen_migration <- NULL
  steps <- wf$fit$steps
  adjacent <- unlist(lapply(split(steps[steps$Supported, ], steps$ScaleLevel[steps$Supported]),
                            function(group) diff(group$Estimate)), use.names = FALSE)
  wf$diagnostics$step_disordered <- any(adjacent < 0)
  calibration <- .mfrm_workflow_overview(wf$fit)$readiness
  r <- .mfrm_test_readiness(wf$fit, calibration)
  rs <- wf$diagnostics$report_statistics
  if (!report) {
    wf$diagnostics$report_statistics <- NULL
  } else if (!identical(wf$diagnostics$readiness, r) ||
      !identical(rs$agreement_basis, "equal_unit_gwet_workflow_retained_v3") ||
      (!r$ready && (any(is.finite(rs$reliability$pValue)) ||
                    any(is.finite(rs$agreement$model_expected$ModelBasedKappa)) ||
                    any(is.finite(rs$displacement$Displacement))))) {
    wf$diagnostics$report_statistics <- .mfrm_diagnostic_report_statistics(wf, response_id)
  } else {
    wf$diagnostics$report_statistics$reliability <- .mfrm_report_reliability(wf$fit, r)
  }
  wf$diagnostics$readiness <- r
  rt <- .mfrm_report_facet_locations(wf$fit, wf$diagnostics$raters)
  if (!"Allowed" %in% names(wf$diagnostics$category_counts) || !"SDScore" %in% names(rt)) {
    scores <- .tidymfrm_observed_scores(wf, rt)
    rt <- scores$raters
    wf$diagnostics$category_counts <- scores$counts
  }
  rt$InferenceStatus <- r$status
  rt$InferenceReason <- paste(r$reason_codes, collapse = "; ")
  rt <- .mfrm_classify_raters(rt, wf$diagnostics$fit_method, wf$diagnostics$mnsq_range,
                             wf$diagnostics$zstd_limit, r$ready, r$reason_codes,
                             readiness_scope = wf$diagnostics$readiness_scope %||% "strict",
                             local_readiness = r$local)
  if (!is.null(wf$fit[["direction"]])) {
    rt$DiagnosticFlag <- .mfrm_rating_flag(rt$DiagnosticFlag)
  }
  if (!r$ready) {
    if (!is.null(wf$diagnostics$bias)) {
      bias <- wf$diagnostics$bias
      for (part in c("table", "pairwise")) {
        tab <- bias[[part]]
        if (!NROW(tab)) next
        tab <- .mfrm_screen_bias(tab, r, c("BiasSE", "SE1", "SE2", "ContrastSE", "t",
                                          "pValue", "pAdj", "Lower95", "Upper95"))
        tab$NTested <- 0L
        bias[[part]] <- tab
      }
      if (NROW(bias$summary)) {
        bias$summary$FlaggedCells <- NA_integer_
        bias$summary$UnavailableCells <- bias$summary$Cells
      }
      bias$readiness <- r
      wf$diagnostics$bias <- bias
    }
  }
  if (NROW(wf$diagnostics$dff) || NROW(wf$diagnostics$dff_eligibility)) {
    # An acceptable fit screen cannot clear the group comparison.
    plain <- rt$RecommendedAction %in% c(
      "Maintain current rubric calibration.",
      "No screening flag. Continue routine review of rubric use."
    )
    rt$RecommendedAction[plain] <- "Fit passed the screening rule."
  }
  rt$ScreenFlagged <- .tidymfrm_rater_flags(rt)
  wf$diagnostics$raters <- rt
  wf$diagnostics$fit_rules <- .mfrm_fit_rule_counts(rt, wf$diagnostics$fit_method,
                                                   wf$diagnostics$mnsq_range, wf$diagnostics$zstd_limit)
  if (NROW(wf$diagnostics[["dff"]]) || NROW(wf$diagnostics[["dff_pairwise"]])) {
    settings <- wf$diagnostics$dff_settings
    hold <- .mfrm_dff_family_hold(wf$fit, settings$method, settings$repeated, wf$diagnostics$dff_eligibility)
    for (name in c("dff", "dff_pairwise")) {
      if (!NROW(wf$diagnostics[[name]])) next
      tbl <- .mfrm_review_saved_dff(wf$diagnostics[[name]], settings, wf$diagnostics[["split_dff_audited"]],
                                    if (name == "dff_pairwise") wf$diagnostics[["dff"]])
      # Keep identification failures from the split when calibration also needs review.
      if (!r$ready) tbl <- .mfrm_withhold_dff(tbl, rt$InferenceReason[1L])
      wf$diagnostics[[name]] <- if (is.null(hold)) tbl else .mfrm_withhold_dff(tbl, hold)
    }
  }
  if (NROW(wf$diagnostics[["dff_group_estimates"]]))
    wf$diagnostics$dff_group_estimates <- .mfrm_dff_group_estimates(
      wf$diagnostics$dff_group_estimates, wf$diagnostics$dff)
  if (!is.null(wf$diagnostics$dff_settings[["purification"]]))
    wf$diagnostics$dff_settings$purification <- .mfrm_dff_purification(
      wf$diagnostics$dff_settings$purification, wf$diagnostics$dff)
  if (!separate_dff && (!isTRUE(r$ready) || !is.null(wf$diagnostics$mnsq_range)))
    wf$diagnostics$raters <- .tidymfrm_dff_review(rt, wf$diagnostics)
  decisions <- NULL
  if (NROW(wf$diagnostics$decisions)) {
    minimum <- wf$diagnostics[["min_obs_for_decision"]]
    cuts <- wf$diagnostics$decisions$CutFairM
    if (is.null(minimum)) {
      wf$diagnostics$withheld_cuts <- cuts
      wf$diagnostics$decisions <- NULL
    } else {
      if (!.mfrm_standard_summary(wf$fit)) calibration <- .mfrm_readiness(wf$fit)
      # Plots recompute decisions for their own grid and exposure rule.
      companion <- !is.null(wf[["testlet"]])
      decisions <- .tidymfrm_cut_decisions(wf$fit, cuts, calibration, minimum, by_person = companion,
                                          planned_coverage = wf$planned_coverage,
                                          settings_only = !report && !companion)
      wf$diagnostics$decisions <- decisions
      attr(wf$diagnostics$decisions, "person_decisions") <- NULL
    }
  }
  .tidymfrm_testlet_comparison(wf, decisions)
}

.tidymfrm_rater_flags <- function(rt) {
  flag <- rt$DiagnosticFlag
  positive <- flag %in% c("Above Upper Fit Bound", "Below Lower Fit Bound", "Markedly Severe", "Markedly Lenient",
                         "Lower expected ratings", "Higher expected ratings")
  negative <- flag %in% c("No flag", "No fit flag (location N/A)")
  positive[!positive & !negative] <- NA
  positive
}

# The Markov likelihood only accepts unit contributions and has no design
# matrices for latent or facet regression. Apply the same check on reload.
.tidymfrm_drift_unsupported <- function(fit) {
  enc <- fit$encoding
  terms <- c(
    if (any(enc$weight != 1)) "non-unit observation weights",
    if (length(all.vars(enc$pop_formula))) "population covariates",
    if (length(enc$explanatory_meta)) "facet covariates",
    if (isTRUE(fit$control$facet_l2_pen > 0) || "MLEEstimate" %in% names(fit$facets)) "facet shrinkage"
  )
  if (length(terms)) paste0("The dynamic drift estimator cannot reproduce ",
                           paste(terms, collapse = ", "), ".")
}

# The rule table records the original settings independently of its cached
# counts. Do not infer a screening basis from the values of the statistics.
.tidymfrm_screen_settings <- function(dg) {
  rules <- dg[["fit_rules"]]
  basis <- .mfrm_saved_fit_basis(dg, required = FALSE)
  if (is.null(basis) || isTRUE(dg[["missing_screen_limits"]])) return(NULL)
  dg$fit_method <- basis
  limits <- dg[["mnsq_range"]]
  z <- dg[["zstd_limit"]]
  lower <- unique(c(limits[1L], rules[["Lower"]]))
  upper <- unique(c(limits[2L], rules[["Upper"]]))
  joint <- which(rules[["Rule"]] == "infit_and_zstd")
  zlim <- unique(c(z, rules[["ZSTDLimit"]][joint]))
  if (length(lower) != 1L || length(upper) != 1L || length(zlim) != 1L ||
      !is.numeric(lower) || !is.numeric(upper) || !is.numeric(zlim) ||
      !all(is.finite(c(lower, upper, zlim))) || lower <= 0 || lower >= upper || zlim < 0)
    return(NULL)
  if (is.null(limits) || is.null(z)) {
    dg$mnsq_range <- c(lower, upper)
    dg$zstd_limit <- zlim
    warning("Saved screening limits are incomplete. Recovered the limits from the recorded fit rules.", call. = FALSE)
  }
  dg
}

.tidymfrm_rater_note <- function(rt) {
  flagged <- .mfrm_count_flags(rt$ScreenFlagged)
  held <- sum(is.na(rt$ScreenFlagged))
  if (is.na(flagged)) return(sprintf("Rater screening is unavailable for %d raters.", held))
  sprintf("%d of %d evaluated raters triggered the screening rule (%d unavailable).",
          flagged, nrow(rt) - held, held)
}
