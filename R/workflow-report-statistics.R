.mfrm_all_fixed_people <- function(fit) {
  isTRUE(fit$encoding$all_persons_anchored) || identical(fit$population$mode, "fixed_anchors")
}

.mfrm_person_scoring_label <- function(fit) {
  if (.mfrm_all_fixed_people(fit)) "fixed_anchor" else fit$score_method
}

.mfrm_report_metadata <- function(wf, fit_summary = summary(wf$fit)) {
  fit <- wf$fit
  if (is.null(fit)) return(list(notes = character()))
  enc <- fit$encoding
  control <- fit$control
  basis <- wf$diagnostics$fit_method %||% .mfrm_resolve_fit_method(fit$facets, fit$method)
  bias <- switch(fit$method, JML_jeffreys = "Jeffreys/Firth penalized joint likelihood",
                 JML = "No explicit calibration bias correction", "Not a joint calibration")
  fixed <- .mfrm_all_fixed_people(fit)
  scoring <- .mfrm_person_scoring_label(fit)
  method_note <- if (fixed) "All person scores were supplied as fixed benchmarks." else switch(fit$method,
    JML = "Joint person and facet estimation can expand the measure scale with few ratings per person.",
    JML_jeffreys = "Joint calibration uses a Jeffreys penalty. Report the penalty when comparing with ordinary JML.",
    MML = if (identical(fit$score_method, "EAP"))
      "Marginal likelihood integrates over the specified ability population. EAP scores depend on the fitted population model."
    else "Marginal likelihood integrates over the specified ability population. The primary person scores use WLE.",
    CML = "Conditional likelihood conditions on person totals to remove ability from facet calibration.")
  standard <- .mfrm_standard_summary(fit)
  fitting <- data.frame(
    Model = if (standard) fit_summary$model_label else summary(fit)$model_label, Estimator = fit$method, PersonScoring = scoring,
    FitBasis = basis, Whexact = .mfrm_zstd_correction(fit, basis),
    PluginWhexact = control$whexact %||% NA,
    Xtreme = if (fit$method == "JML") control$xtreme %||% NA_real_ else NA_real_,
    CalibrationBiasReduction = bias,
    FacetL2Penalty = control$facet_l2_pen %||% NA_real_,
    SlopeL2Penalty = control$slope_l2_pen %||% NA_real_,
    Population = if (fit$method == "MML") fit$population$mode %||% NA_character_ else NA_character_,
    PopulationSD = if (fit$method == "MML") fit$population$sigma %||% NA_real_ else NA_real_,
    QuadraturePoints = if (fit$method == "MML" && !fixed) control$quad_points %||% NA_integer_ else NA_integer_,
    AdaptiveQuadrature = if (fit$method == "MML" && !fixed) control$adaptive_quad %||% NA else NA,
    StepFacet = .mfrm_step_label(enc),
    SlopePlacement = if (identical(fit$model, "GPCM")) enc$slope_type else NA_character_,
    Centering = enc$centering_policy %||% (if (is.null(enc$centering_scope)) NA_character_ else
      if (identical(enc$centering_scope, 1L)) "facet" else "remainder"),
    RatingRows = fit$n_obs, OmittedRatingRows = nrow(wf$data) - fit$n_obs,
    Converged = isTRUE(fit$converged), InferenceStatus = if (standard) fit_summary$readiness$status else .mfrm_readiness(fit)$status
  )
  extra_notes <- c(
    "Inference readiness checks numerical convergence, quadrature stability, and design rank/boundaries; it does not verify fixed population SDs, external anchor accuracy, or local independence (halo).",
    if (!fixed && identical(fit$method, "MML") && identical(fit$score_method, "EAP"))
      "EAP plug-in and posterior-integrated fit statistics can differ. Interpret the selected mean squares alongside their standardized values.",
    if (!is.null(fit$facets$MLEEstimate))
      "Facet point estimates use empirical Bayes shrinkage. Infit, Outfit, separation and model covariance use the original calibration. Shrunk SEs are conditional on the fitted shrinkage model.",
    "Person EAP reliability decomposes posterior variance, whereas facet separation reliability uses error-corrected measure variance and Strata = (4 * RealSeparation + 1) / 3 uses RealSE."
  )
  list(calibration = fitting,
       notes = c(paste("Estimator:", fit$method, "| Person scoring:", scoring, "|", bias),
                 method_note, .mfrm_jml_extreme_note(fit), .mfrm_fixed_population(fit)$note,
                 "Optimizer convergence and inference readiness are reported separately. Person scoring and calibration bias correction refer to different parameters.",
                 extra_notes))
}

.mfrm_displacement_report <- function(fit) {
  enc <- fit$encoding
  anchors <- lapply(seq_along(enc$base_facets), function(j) {
    idx <- which(enc$anchor_fixed[[j]] == 1L)
    data.frame(Facet = rep(enc$base_facets[j], length(idx)),
               Level = enc$facet_levels[[j]][idx], Type = rep("Fixed element", length(idx)),
               Target = enc$anchor_val[[j]][idx])
  })
  specs <- lapply(seq_along(anchors), function(j) as.list(anchors[[j]]$Level))
  anchors <- do.call(rbind, anchors)
  levels_by_row <- unlist(specs, recursive = FALSE)
  if (NROW(enc$group_anchors)) {
    groups <- enc$group_anchors
    col <- function(choices) intersect(choices, names(groups))[1L]
    group_facet <- as.character(groups[[col(c("Facet", "facet"))]])
    group_name <- as.character(groups[[col(c("Group", "group"))]])
    group_level <- as.character(groups[[col(c("Level", "level", "Element", "element"))]])
    group_value <- groups[[col(c("GroupValue", "Value", "Anchor", "value", "anchor"))]]
    for (rows in split(seq_len(nrow(groups)), .mfrm_mvgt_group(lapply(list(group_facet, group_name), factor)))) {
      j <- match(group_facet[rows[1L]], enc$base_facets)
      if (is.na(j) || is.null(enc$group_anchor_meta[[enc$base_facets[j]]])) next
      present <- intersect(group_level[rows], enc$facet_levels[[j]])
      if (!length(present)) next
      anchors <- rbind(anchors, data.frame(Facet = enc$base_facets[j], Level = group_name[rows[1L]],
                                          Type = "Group mean", Target = as.numeric(group_value[rows[1L]])))
      levels_by_row <- c(levels_by_row, list(present))
    }
  }
  benchmarks <- which(is.finite(enc$person_anchor))
  if (length(benchmarks)) {
    ids <- enc$person_levels[benchmarks]
    anchors <- rbind(anchors, data.frame(Facet = enc$person_col, Level = ids, Type = "Fixed ability",
                                          Target = enc$person_anchor[benchmarks]))
    levels_by_row <- c(levels_by_row, as.list(ids))
  }
  if (!nrow(anchors)) return(NULL)
  ready <- .mfrm_readiness(fit)$ready
  p <- if (ready) predict(fit, type = "probs")
  # The local log-likelihood derivative uses adjacent category indices.
  cats <- if (ready) seq_len(ncol(p)) - 1L
  expected <- if (ready) drop(p %*% cats)
  variance <- if (ready) pmax(0, drop(p %*% cats^2) - expected^2)
  anchors$Rows <- integer(nrow(anchors))
  anchors$Displacement <- anchors$ConditionalSE <- NA_real_
  anchors$Status <- if (ready) "no_usable_conditional_information" else "calibration_unavailable"
  for (row in seq_len(nrow(anchors))) {
    j <- match(anchors$Facet[row], enc$base_facets)
    labels <- if (anchors$Type[row] == "Fixed ability") enc$person_levels[enc$person0 + 1L] else
      enc$facet_levels[[j]][enc$facet_mat0[, j] + 1L]
    r <- which(labels %in% levels_by_row[[row]])
    anchors$Rows[row] <- length(r)
    # This is a local diagnostic direction with all other measures held fixed.
    if (!ready || !length(r)) next
    if (anchors$Type[row] == "Group mean" && any(enc$anchor_fixed[[j]][match(levels_by_row[[row]], enc$facet_levels[[j]])] == 1L)) {
      anchors$Status[row] <- "group_direction_overlaps_fixed_elements"
      next
    }
    if (length(enc$interaction_meta) || length(enc$explanatory_meta)) {
      anchors$Status[row] <- "conditional_direction_not_supported"
      next
    }
    alpha <- if (identical(enc$slope_formula, 0L)) fit$alpha_obs[r] else rep(1, length(r))
    covariate <- if (anchors$Type[row] == "Fixed ability") alpha else enc$facet_signs[j] * alpha
    info <- sum(enc$weight[r] * covariate^2 * variance[r])
    if (!is.finite(info) || info <= 0) next
    anchors$Displacement[row] <- sum(enc$weight[r] * covariate *
      (enc$score0[r] - expected[r])) / info
    anchors$ConditionalSE[row] <- 1 / sqrt(info)
    anchors$Status[row] <- "conditional_one_step"
  }
  anchors
}

.mfrm_agreement_unit <- function(sp, response_id) {
  unique(c(sp$person, setdiff(sp$facets, sp$rater_facet), sp$occasion, response_id))
}

.mfrm_workflow_response_ids <- function(x) {
  ids <- trimws(.mfrm_id_labels(x, "response_id"))
  ids[is.na(x) | !nzchar(ids)] <- NA_character_
  ids
}

# The workflow can add or change occasion and response IDs after calibration.
.mfrm_agreement_key <- function(sp, data, keep = NULL, response_id = NULL) {
  unit <- .mfrm_agreement_unit(sp, response_id)
  extra <- setdiff(unit, c(sp$person, sp$facets))
  values <- lapply(extra, function(id) if (is.null(keep)) data[[id]] else data[[id]][keep])
  .mfrm_sha256(list(sp$rater_facet, unit, response_id, values))
}

.mfrm_workflow_report_agreement <- function(wf, response_id = NULL) {
  fit <- wf$fit
  if (is.null(fit)) {
    return(list(
      agreement = NULL,
      agreement_reason = "No calibration attached.",
      agreement_basis = "equal_unit_gwet_workflow_retained_v3"
    ))
  }
  sp <- wf$spec
  unit <- .mfrm_agreement_unit(sp, response_id)
  fit_ag <- fit
  retained <- .tidymfrm_retained_ratings(wf)
  agreement <- tryCatch({
    fit_ag$encoding$retained_data <- .mfrm_diagnostic_data(fit$encoding, retained)
    if (!is.null(response_id) && !response_id %in% c(sp$person, sp$facets))
      fit_ag$encoding$retained_data[[response_id]] <- .mfrm_workflow_response_ids(retained[[response_id]])
    interrater_agreement(fit_ag, rater = sp$rater_facet, unit = unit, model_expected = TRUE)
  },
    error = identity
  )
  list(
    agreement_key = .mfrm_agreement_key(sp, retained, response_id = response_id),
    agreement = if (!inherits(agreement, "error")) agreement,
    agreement_reason = if (inherits(agreement, "error")) conditionMessage(agreement),
    agreement_basis = "equal_unit_gwet_workflow_retained_v3"
  )
}

.mfrm_report_reliability <- function(fit, readiness = .mfrm_readiness(fit)) {
  .mfrm_measure_reliability(fit, readiness)$reliability
}

.mfrm_diagnostic_report_statistics <- function(wf, response_id = NULL,
                                                reliability = .mfrm_report_reliability(wf$fit)) {
  fit <- wf$fit
  if (is.null(fit)) return(NULL)
  ag <- .mfrm_workflow_report_agreement(wf, response_id)
  list(reliability = reliability,
       agreement = ag$agreement,
       agreement_reason = ag$agreement_reason,
       agreement_basis = ag$agreement_basis,
       agreement_key = ag$agreement_key,
       displacement = .mfrm_displacement_report(fit))
}

.mfrm_multivariate_report <- function(g) {
  comp <- g$vcov_components
  if (!length(comp)) return(list())
  min_eigen <- function(x) if (all(is.finite(x)))
    min(eigen(x, symmetric = TRUE, only.values = TRUE)$values) else NA_real_
  valid <- function(x) is.finite(min_eigen(x)) && min_eigen(x) >= -1e-8 * max(abs(x))
  covariance <- do.call(rbind, lapply(names(comp), function(nm) {
    x <- comp[[nm]]
    idx <- which(lower.tri(x, diag = TRUE), arr.ind = TRUE)
    data.frame(Component = nm, ScoreA = rownames(x)[idx[, 1L]], ScoreB = colnames(x)[idx[, 2L]],
               Estimate = x[idx], MinEigenvalue = min_eigen(x),
               CovarianceStatus = if (valid(x)) "positive_semidefinite" else "invalid_covariance")
  }))
  scales <- .mfrm_henderson_obs_scales(g)
  w <- g$weights
  effective <- do.call(rbind, lapply(c("Universe score", "Relative error", "Absolute error"), function(target) {
    i <- switch(target, "Universe score" = 1L, "Relative error" = which(g$variance_components$ContainsPerson)[-1L],
                "Absolute error" = seq_along(comp)[-1L])
    if (any(!is.finite(scales[i]))) {
      return(data.frame(Target = target, Score = g$scores, NominalWeight = w,
                        EffectiveWeight = rep(NA_real_, length(w)), TargetVariance = NA_real_,
                        Status = "unavailable_observed_denominators"))
    }
    v <- Reduce(`+`, Map(function(x, s) x * s, comp[i], scales[i]), init = matrix(0, length(w), length(w)))
    denominator <- drop(crossprod(w, v %*% w))
    status <- if (any(g$variance_components[["Truncated"]][i])) "scalar_component_truncated" else
      if (!valid(v)) "non_psd_target_covariance" else
      if (!is.finite(denominator) || denominator <= 0) "zero_or_undefined_target_variance" else "available"
    weight <- if (identical(status, "available")) w * drop(v %*% w) / denominator else rep(NA_real_, length(w))
    data.frame(Target = target, Score = g$scores, NominalWeight = w,
               EffectiveWeight = weight, TargetVariance = denominator, Status = status)
  }))
  list("Subscore variance-covariance components" = covariance,
       "Subscore generalizability" = g$univariate,
       "Effective weights at observed rating counts" = effective)
}

.mfrm_report_tables <- function(wf, reference_plan = NULL, fair_level = 0.95, response_id = NULL) {
  fit <- wf$fit
  dg <- wf$diagnostics
  stat <- dg$report_statistics
  if (!is.null(dg)) {
    if (is.null(stat) || is.null(stat$reliability)) {
      stat <- .mfrm_diagnostic_report_statistics(wf, response_id)
    } else if (!identical(stat$agreement_basis, "equal_unit_gwet_workflow_retained_v3")) {
      ag <- .mfrm_workflow_report_agreement(wf, response_id)
      stat["agreement"] <- list(ag$agreement)
      stat["agreement_reason"] <- list(ag$agreement_reason)
      stat$agreement_basis <- ag$agreement_basis
    }
  }
  label_unit <- function(tab) {
    if (!NROW(tab)) return(NULL)
    tab$AgreementUnit <- paste(.mfrm_agreement_unit(wf$spec, response_id), collapse = " + ")
    tab$ResponseIdentifier <- response_id %||% "unspecified"
    tab
  }
  extreme <- if (!is.null(fit)) {
    flag <- fit$person$ExtremeFlag
    n <- sum(!is.na(flag))
    count <- c(sum(flag == -1L, na.rm = TRUE), sum(flag == 1L, na.rm = TRUE))
    data.frame(Endpoint = c("Minimum", "Maximum"), Persons = count, TotalPersons = n,
               Proportion = if (n) count / n else NA_real_)
  }
  network <- wf$connectivity$rater_linkage$robustness
  fair <- if (!is.null(reference_plan)) {
    if (is.null(fit)) stop("Attach a calibration before supplying reference_plan.", call. = FALSE)
    fair_average_table(fit, reference_plan = reference_plan, fair_se = TRUE, level = fair_level)
  }
  gaps <- wf$missing_by_level
  if (NROW(gaps)) {
    gaps <- gaps[gaps$MissingExpectedCells > 0 | gaps$UnexpectedObservedCells > 0,
                 c("Facet", "Level", "ExpectedCells", "AbsentCells", "ExcludedCells",
                   "MissingExpectedRate", "UnexpectedObservedCells"), drop = FALSE]
  }
  c(if (NROW(gaps)) list("Assignment gaps by facet level" = gaps),
    list("Category use by rater" = .mfrm_category_use(fit, wf$spec$rater_facet),
         "Separation, strata, and fixed-effect homogeneity" = stat$reliability,
         "Fixed anchor application" = fit$encoding$anchor_application$individual,
         "Group anchor application" = fit$encoding$anchor_application$group,
         "Observed inter-rater agreement" = label_unit(stat$agreement$summary),
         "Expected agreement and model-based kappa" = label_unit(stat$agreement$model_expected),
         "Agreement availability" = if (length(stat$agreement_reason)) label_unit(data.frame(Reason = stat$agreement_reason)),
         "Extreme person scores" = extreme,
         "Anchor displacement" = stat$displacement,
         "Linked benchmark comparison" = wf$anchor_drift,
         "Rating network robustness" = network$overview,
         "Panel effective resistance" = network$panel_resistance,
         "Observed-design generalizability" = wf$gtheory$g_study_summary,
         "Fair Average reference plan" = fair$reference_plan,
         "Common-plan Fair Average" = fair$reference_scores),
    .mfrm_multivariate_report(wf$gtheory))
}
