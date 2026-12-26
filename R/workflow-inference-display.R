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

.tidymfrm_cut_decisions <- function(fit, cuts, readiness = summary(fit)$readiness,
                                    min_obs_for_decision = 2L, by_person = FALSE) {
  if (!is.numeric(cuts) || any(!is.finite(cuts)))
    stop("`cut_scores` must contain finite numeric scores.", call. = FALSE)
  min_obs_for_decision <- .tidymfrm_min_obs_for_decision(min_obs_for_decision)
  .mfrm_require_step_prediction(fit)
  support <- .mfrm_score_support(fit)
  pt <- .mfrm_checked_persons(fit, support)
  # Parameter intervals and cutoff tail probabilities have different denominators.
  ci <- .mfrm_parameter_table(fit, "persons", "model", .95)
  n_intervals <- sum(is.finite(ci$Lower) & is.finite(ci$Upper))
  blocked <- support$blocked %||% rep(FALSE, nrow(pt))
  enc <- fit$encoding
  bounds <- .mfrm_person_fair_bounds(fit, blocked)
  inverse <- bounds$inverse
  anchored <- if (length(enc$person_anchor) == nrow(pt)) is.finite(enc$person_anchor) else rep(FALSE, nrow(pt))
  # Use retained positive-weight row counts (fit$person$ObsCount is zero for
  # unanchored JML xtreme = 0 extremes excluded from plug-in fit diagnostics).
  ret_obs <- tabulate(enc$person0[enc$weight > 0] + 1L, nbins = enc$n_person)
  unobserved <- ret_obs <= 0L
  insufficient_exp <- !unobserved & (ret_obs < min_obs_for_decision)
  ext_flag <- pt$ExtremeFlag
  is_extreme_max <- !blocked & !unobserved & !insufficient_exp & !anchored & (ext_flag == 1L)
  is_extreme_min <- !blocked & !unobserved & !insufficient_exp & !anchored & (ext_flag == -1L)
  monotone_resolved_max <- is_extreme_max & !is.finite(pt$FairM)
  monotone_resolved_min <- is_extreme_min & !is.finite(pt$FairM)

  decision_fair <- pt$FairM
  decision_fair[monotone_resolved_max] <- bounds$max[monotone_resolved_max]
  decision_fair[monotone_resolved_min] <- bounds$min[monotone_resolved_min]
  step_only_boundary <- !isTRUE(readiness$ready) && identical(fit$method, "MML") &&
    !isTRUE(fit$control$facet_l2_pen > 0) &&
    "structural_likelihood_boundary" %in% readiness$reason_codes &&
    !any(c("no_finite_calibration", "nonfinite_calibration", "solver_error") %in% readiness$reason_codes) &&
    !.mfrm_mml_has_location_boundary(fit)
  cal_blocked <- !isTRUE(readiness$ready) && (
    any(c("no_finite_calibration", "nonfinite_calibration", "solver_error") %in% readiness$reason_codes) ||
      ("structural_likelihood_boundary" %in% readiness$reason_codes && !step_only_boundary)
  )
  if (cal_blocked) {
    decision_fair[] <- NA_real_
  } else {
    decision_fair[blocked | unobserved | insufficient_exp] <- NA_real_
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

  wle_fair <- NULL
  if (is_mml_eap && "WLE" %in% names(pt)) {
    wle_fair <- rep(NA_real_, nrow(pt))
    ok_wle <- !blocked & !unobserved & !insufficient_exp & !anchored & is.finite(pt$WLE)
    for (i in which(ok_wle)) {
      mix <- bounds$mixes[[bounds$group[i]]]
      if (!any(!is.finite(mix))) {
        wle_fair[i] <- bounds$curve(pt$WLE[i], mix)
      }
    }
  }

  out <- tibble::as_tibble(do.call(rbind, lapply(sort(unique(cuts)), function(ct) {
    threshold <- inverse(ct)
    prob_eligible <- readiness$ready & !blocked & !unobserved & !insufficient_exp &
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
      pm <- res$prob
      pr <- ifelse(is.finite(res$z), stats::pnorm(res$z / real_scale), NA_real_)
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
    pass <- eff_fair >= ct
    n_elig <- sum(!is.na(pass))
    n_ext_resolved <- sum((monotone_resolved_max | monotone_resolved_min) & !is.na(pass))
    n_ext_excl <- sum(.mfrm_extreme_person(fit) & is.na(pass))
    n_finite <- sum(is.finite(pt$Estimate) & !blocked & !unobserved & !cal_blocked)
    n_pending <- nrow(pt) - n_elig
    n_insuff <- sum(insufficient_exp)
    n_low_ev_ext <- if (any(is.finite(pm))) {
      sum((is_extreme_max | is_extreme_min) & pm > 0.05 & pm < 0.95, na.rm = TRUE)
    } else {
      NA_integer_
    }
    n_clear_pass <- if (any(is.finite(pm))) sum(pm >= 0.95, na.rm = TRUE) else NA_integer_
    n_clear_fail <- if (any(is.finite(pm))) sum(pm <= 0.05, na.rm = TRUE) else NA_integer_
    n_disc <- NA_integer_
    n_shrink_rev <- 0L
    if (!is.null(wle_fair)) {
      pass_wle <- wle_fair >= ct
      n_disc <- sum(!is.na(pass) & !is.na(pass_wle) & pass != pass_wle)
      n_shrink_rev <- sum(!is.na(pass) &
        ((is_extreme_max & !pass & is.finite(bounds$max) & ct < bounds$max) |
         (is_extreme_min & pass & is.finite(bounds$min) & ct > bounds$min)))
    }
    why <- unique(c(
      readiness$reason_codes,
      if (any(blocked)) c("fair_score_not_verified", support$reason),
      if (any(.mfrm_extreme_person(fit))) "extreme_person_score",
      if (any(anchored)) "fixed_by_design",
      if (any(insufficient_exp)) "insufficient_exposure",
      if (isTRUE(n_shrink_rev > 0L)) "extreme_shrinkage_reversal",
      if (any(!blocked & !is.finite(threshold))) "cut_outside_open_fair_score_range",
      if (readiness$ready && any(!is.finite(pm) | !is.finite(pr))) "some_person_intervals_unavailable"
    ))
    row <- data.frame(
      CutFairM = ct,
      CutLogit = if (length(finite_cut) > 0L && diff(range(finite_cut)) < 1e-8) finite_cut[1L] else NA_real_,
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
      EAP_WLE_Discordant = as.integer(n_disc),
      ExtremeShrinkageReversal = as.integer(n_shrink_rev),
      ProbabilityBasis = prob_basis,
      InferenceStatus = if (!length(why)) "ready" else "review_required",
      InferenceReason = paste(why, collapse = "; "),
      stringsAsFactors = FALSE
    )
    # Keep the actual decisions before aggregation only for individual plots.
    if (by_person) row$pass <- list(pass)
    row
  })))
  if (by_person && nrow(out)) {
    pass <- unlist(out$pass, use.names = FALSE)
    out$pass <- NULL
    attr(out, "person_decisions") <- data.frame(
      Person = pt$Person, CutFairM = rep(out$CutFairM, each = nrow(pt)),
      PositiveRatings = ret_obs,
      Decision = ifelse(is.na(pass), "Pending", ifelse(pass, "Pass", "Fail")),
      stringsAsFactors = FALSE
    )
  }
  out
}

.tidymfrm_cut_count <- function(x) {
  # Extreme totals can be resolved at interior cutoffs only.
  paste(unique(range(x)), collapse = " to ")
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
  if (all(n == total) && n_fin == total && all(dec$InferenceStatus == "ready")) return(NULL)
  c(sprintf("Decision-eligible persons: %s of %d (finite logit measures: %d of %d).",
            .tidymfrm_cut_count(n), total, n_fin, total),
    if (length(dec$ModelIntervalCount))
      sprintf("Finite 95%% model intervals: %d of %d. Pending decisions per cutoff: %s.",
              dec$ModelIntervalCount[1L], total, .tidymfrm_cut_count(dec$PendingCount)),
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
      "Check the number of available intervals for each cutoff and standard error before reporting borderline counts.",
    if (any(grepl("cut_outside_open_fair_score_range", dec$InferenceReason)))
      "Check the cutoff against each person's attainable score range. An endpoint has no finite logit cutoff.")
}

.tidymfrm_review_note <- function(wf, readiness) {
  dec <- wf$diagnostics$decisions
  if (any(grepl("fair_score_not_verified", dec$InferenceReason))) {
    reason <- .mfrm_score_support(wf$fit)$reason
    return(c(.mfrm_score_message(reason, wf$fit$interactions),
             "After correcting verified errors or collecting additional ratings, refit and recheck the number with usable scores. Keep unresolved decisions pending."))
  }
  if (isFALSE(readiness$ready))
    return(.mfrm_review_action(readiness$reason_codes, wf$fit$interactions))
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
  score <- enc$score0 + wf$fit$rating_min
  categories <- seq.int(wf$fit$rating_min, wf$fit$rating_max)
  rater <- enc$retained_data[[wf$spec$rater_facet]]
  counts <- table(factor(rater, levels = raters$Level), factor(score, levels = categories))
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
  long$Category <- as.numeric(long$Category)
  list(raters = raters, counts = long)
}

.tidymfrm_diagnostic_fit_basis <- function(fit) {
  fit[c("model", "method", "score_method", "loglik", "xi")]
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

# Recheck saved workflows at every reporting entry without refitting the model.
.tidymfrm_refresh <- function(wf, separate_dff = FALSE) {
  wf <- .tidymfrm_check_diagnostics(wf)
  old_linkage <- wf$connectivity$rater_linkage
  legacy <- !is.null(wf$fit$encoding) && !"rater_panels" %in% names(wf$spec)
  if (legacy || !"rater_linkage" %in% names(wf$connectivity) ||
      (!is.null(old_linkage) && !all(c("robustness", "without_common") %in% names(old_linkage)))) {
    sp <- wf$spec
    linkage <- if (is.null(wf$fit$encoding)) {
      check_mfrm_connectivity(wf$data, sp$person, sp$facets, sp$score, rating_min = sp$rating_min,
        rating_max = sp$rating_max, rater_facet = sp$rater_facet, network = TRUE,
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
  if (!is.null(wf$fit$encoding) && !isTRUE(wf$connectivity_calibrated)) {
    wf$connectivity <- c(.mfrm_connectivity_summary(wf$fit$encoding), wf$connectivity["rater_linkage"])
    wf$connectivity_calibrated <- TRUE
  }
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
  if (!is.null(wf[["drift"]]) && inherits(wf[["drift"]], "mfrm_drift")) {
    wf[["drift"]] <- .drift_refresh_object(wf[["drift"]])
  }
  if (!is.null(wf$gtheory)) {
    wf$gtheory <- .mfrm_refresh_gstudy(wf$gtheory)
  }
  if (!is.null(wf$fit)) {
    wf$fit <- .mfrm_refresh_steps(wf$fit)
  }
  if (is.null(wf$fit) || is.null(wf$diagnostics)) return(wf)
  steps <- wf$fit$steps
  adjacent <- unlist(lapply(split(steps[steps$Supported, ], steps$ScaleLevel[steps$Supported]),
                            function(group) diff(group$Estimate)), use.names = FALSE)
  wf$diagnostics$step_disordered <- any(adjacent < 0)
  r <- summary(wf$fit)$readiness
  rs <- wf$diagnostics$report_statistics
  if (!identical(wf$diagnostics$readiness, r) ||
      !identical(rs$agreement_basis, "equal_unit_gwet_workflow_retained_v3") ||
      (!r$ready && (any(is.finite(rs$reliability$pValue)) ||
                    any(is.finite(rs$agreement$model_expected$ModelBasedKappa)) ||
                    any(is.finite(rs$displacement$Displacement))))) {
    wf$diagnostics$report_statistics <- .mfrm_diagnostic_report_statistics(wf)
  }
  wf$diagnostics$readiness <- r
  if (is.null(wf$diagnostics$fit_method)) {
    recorded <- unique(wf$diagnostics$raters[["FitBasis"]])
    wf$diagnostics$fit_method <- if (identical(recorded, "posterior")) "posterior" else "plugin"
  }
  if (is.null(wf$diagnostics$mnsq_range) || is.null(wf$diagnostics$zstd_limit)) {
    wf$diagnostics$missing_screen_limits <- TRUE
    wf$diagnostics$mnsq_range <- wf$diagnostics$mnsq_range %||% c(.70, 1.30)
    wf$diagnostics$zstd_limit <- wf$diagnostics$zstd_limit %||% 2
    warning("Saved screening limits are incomplete. Current defaults fill the missing limits. ",
            "For the original analysis, run step_mfrm_diagnose() with the original limits.", call. = FALSE)
  }
  rt <- .mfrm_report_facet_locations(wf$fit, wf$diagnostics$raters)
  if (is.null(wf$diagnostics$category_counts) || !"SDScore" %in% names(rt)) {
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
    if (!is.null(wf$diagnostics$dff)) {
      tb <- wf$diagnostics$dff
      for (nm in intersect(.mfrm_dff_inference_fields, names(tb))) tb[[nm]][] <- NA
      tb$InferenceStatus <- r$status; tb$InferenceReason <- rt$InferenceReason[1L]
      wf$diagnostics$dff <- tb
    }
    if (!is.null(wf$diagnostics$dff_pairwise)) {
      pw <- wf$diagnostics$dff_pairwise
      for (nm in intersect(c(.mfrm_dff_inference_fields, "pAdjGlobal", "OmnibusFlagged"), names(pw)))
        pw[[nm]][] <- NA
      pw$InferenceStatus <- r$status; pw$InferenceReason <- rt$InferenceReason[1L]
      wf$diagnostics$dff_pairwise <- pw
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
  if (!is.null(wf$diagnostics$dff))
    wf$diagnostics$dff <- .mfrm_review_saved_dff(wf$diagnostics$dff,
      wf$diagnostics$dff_settings, wf$diagnostics[["split_dff_audited"]])
  if (!is.null(wf$diagnostics$dff_pairwise))
    wf$diagnostics$dff_pairwise <- .mfrm_review_saved_dff(wf$diagnostics$dff_pairwise,
      wf$diagnostics$dff_settings, wf$diagnostics[["split_dff_audited"]])
  if (!separate_dff && (!isTRUE(r$ready) || !is.null(wf$diagnostics$mnsq_range)))
    wf$diagnostics$raters <- .tidymfrm_dff_review(rt, wf$diagnostics)
  if (NROW(wf$diagnostics$decisions)) {
    minimum <- wf$diagnostics[["min_obs_for_decision"]]
    cuts <- wf$diagnostics$decisions$CutFairM
    if (is.null(minimum)) {
      wf$diagnostics$withheld_cuts <- cuts
      wf$diagnostics$decisions <- NULL
    } else {
      wf$diagnostics$decisions <- .tidymfrm_cut_decisions(wf$fit, cuts, r, minimum)
    }
  }
  wf
}

.tidymfrm_rater_flags <- function(rt) {
  flag <- rt$DiagnosticFlag
  positive <- flag %in% c("Above Upper Fit Bound", "Below Lower Fit Bound", "Markedly Severe", "Markedly Lenient")
  negative <- flag %in% c("No flag", "No fit flag (location N/A)")
  positive[!positive & !negative] <- NA
  positive
}

.tidymfrm_rater_note <- function(rt) {
  flagged <- .mfrm_count_flags(rt$ScreenFlagged)
  held <- sum(is.na(rt$ScreenFlagged))
  if (is.na(flagged)) return(sprintf("Rater screening is unavailable for %d raters.", held))
  sprintf("%d of %d evaluated raters triggered the screening rule (%d unavailable).",
          flagged, nrow(rt) - held, held)
}
