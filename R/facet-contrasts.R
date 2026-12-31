# Preserve the historical column name for fits without a recorded rater role.
.mfrm_contrast_rater <- function(fit) {
  if (is.null(fit$encoding[["rating_records"]]$rater) && is.null(fit[["workflow_rater"]]))
    return("Rater")
  .mfrm_rater_name(fit)
}

# Check at the public entry before its default becomes an explicit argument.
.mfrm_contrast_target <- function(fit, contrasts, argument) {
  if (!is.list(contrasts) || !length(contrasts)) return(invisible(NULL))
  levels <- fit$facets
  for (w in contrasts) {
    if (!is.numeric(w) || any(!is.finite(w))) next
    ids <- names(w)[w != 0]
    if (!length(ids)) next
    facets <- unique(as.character(levels$Facet))
    candidates <- facets[vapply(facets, function(f)
      all(ids %in% levels$Level[levels$Facet == f]), logical(1))]
    if (length(candidates) > 1L)
      stop(errorCondition(paste0("Contrast levels ", paste(ids, collapse = ", "),
        " occur in several facets (", paste(candidates, collapse = ", "),
        "). Specify `", argument, "` explicitly."),
        class = "mfrm_ambiguous_contrast", argument = argument, facets = candidates))
  }
  invisible(NULL)
}

# PositiveLocation describes the sign of a location, independently of any
# decision rule. Preserve the conventional wording for unlabelled fits.
.mfrm_positive_location <- function(fit, sign, facet) {
  if (facet %in% .mfrm_varying_facets(fit))
    return("higher in location. Compare expected ratings at the same ability and the same levels of the other facets")
  direction <- fit[["direction"]]
  if (is.null(direction))
    return(if (sign < 0) "harder / more severe" else "easier / more lenient")
  endpoint <- if (sign < 0) direction$low_label else direction$high_label
  paste0("associated with ", tolower(.mfrm_bias_direction(sign)), " (toward ", endpoint, ")")
}





























































































































































































































































































































































































































mfrm_contrasts <- function(fit, contrasts, facet = "Criterion", study_id = NA_character_,
                           level = 0.95, se_type = c("model", "sandwich"), response_id = NULL, tolerance = NULL,
                           leave_one_out = c("none", "shared", "person", "response"),
                           population_alternative = NULL,
                           readiness_scope = c("strict", "partial"), selection = NULL) {
  leave_one_out <- match.arg(leave_one_out)
  readiness_scope <- match.arg(readiness_scope)
  if (!inherits(fit, "mfrm_testlet")) .mfrm_validate_fit(fit)
  if (!is.null(selection) && (inherits(fit, "mfrm_testlet") || leave_one_out != "none"))
    stop("Selection checks require the original additive fit without deletion refits.", call. = FALSE)
  if (missing(facet)) .mfrm_contrast_target(fit, contrasts, "facet")
  if (!is.null(population_alternative)) .mfrm_check_population_pair(fit, population_alternative)
  if (leave_one_out != "none" && (inherits(fit, "mfrm_testlet") ||
      !isTRUE(fit$model %in% c("RSM", "PCM")) ||
      !(fit$method %in% c("CML","MML") || .mfrm_ordinary_jml(fit)) ||
      !is.null(fit$facets$MLEEstimate) || length(fit$encoding$interaction_meta)))
    stop("Deletion refits require an additive RSM or PCM with ordinary JML, CML or MML.", call. = FALSE)
  if (inherits(fit, "mfrm_testlet")) {
    if (identical(readiness_scope, "partial"))
      stop("`readiness_scope = 'partial'` is not supported for `mfrm_testlet` fits.", call. = FALSE)
    return(.mfrm_testlet_contrasts(fit, contrasts = contrasts, facet = facet,
      study_id = study_id, level = level, se_type = se_type, response_id = response_id, tolerance = tolerance))
  }
  .mfrm_validate_interval_level(level)
  se_type <- match.arg(se_type)
  enc <- fit$encoding
  if (length(facet) != 1L || !facet %in% enc$base_facets)
    stop("Choose one fitted base facet.", call. = FALSE)
  if (!is.character(study_id) || length(study_id) != 1L)
    stop("Supply one character study identifier.", call. = FALSE)
  hold <- .mfrm_calibration_hold(fit)
  if (length(hold))
    stop(errorCondition(paste("Contrast withheld.", paste(hold, collapse = ", "), .mfrm_review_action(hold)),
                        class = "mfrm_selection_withheld"))
  if (!is.null(selection))
    advice <- .mfrm_contrast_selection(fit, facet, response_id, selection)
  labels <- names(contrasts)
  if (!is.list(contrasts) || !length(contrasts) || is.null(labels) || anyNA(labels) ||
      any(!nzchar(trimws(labels))) || anyDuplicated(labels))
    stop("Supply a uniquely named list of contrasts.", call. = FALSE)
  tab <- fit$facets[fit$facets$Facet == facet, , drop = FALSE]
  ids <- as.character(tab$Level)
  weights <- matrix(0, length(labels), length(ids), dimnames = list(labels, ids))
  for (i in seq_along(labels)) {
    w <- contrasts[[i]]
    if (!is.numeric(w) || !is.null(dim(w)) || !length(w) || any(!is.finite(w)) ||
        is.null(names(w)) || anyDuplicated(names(w)) || !all(names(w) %in% ids) ||
        !any(w != 0) || abs(sum(w / max(abs(w)))) > 1e-10)
      stop("Invalid weights for ", labels[i], ". Use named fitted levels and zero-sum weights.", call. = FALSE)
    weights[i, names(w)] <- w
  }
  index <- match(facet, enc$facets)
  fixed <- enc$facet_levels[[index]][enc$anchor_fixed[[index]] == 1L]
  exact <- .mfrm_ordinary_jml(fit)
  if (exact || identical(fit$method, "JML")) fit$boundary_audit <- .mfrm_current_boundary(fit)
  audit <- fit$boundary_audit
  ready <- .mfrm_readiness(fit)
  review <- identical(.mfrm_joint_wald(fit, ready), "review")
  local <- exact && length(audit$flat) > 0L && !isTRUE(audit$detected) &&
    !length(setdiff(ready$reason_codes, c("structural_nonidentification",
      "conditional_location_rank_deficient", "disconnected_design", "structural_information_unavailable")))
  reason <- if (!is.null(tab$MLEEstimate)) "legacy_postprocessed_estimates" else
    if (se_type == "sandwich" && fit$method != "MML") "sandwich_requires_MML" else
    if (!ready$ready && !local && !review) paste(c("inference_not_ready", ready$reason_codes), collapse = "/") else ""
  basis <- .mfrm_facet_basis(enc, index)
  dimnames(basis) <- list(enc$facet_levels[[index]], NULL)
  cols <- fit$xi_layout$facet_start[index] + seq_len(ncol(basis))
  V <- NULL
  covariance_basis <- if (se_type == "sandwich") "person-clustered sandwich" else "model"
  record <- .mfrm_record_reason(fit)
  if (!nzchar(reason) && !nzchar(record) && fit$method != "MML") {
    if (local) {
      xi_cov <- .mfrm_jml_identified_vcov(fit, audit)
      if (is.matrix(xi_cov)) V <- basis %*% xi_cov[cols, cols, drop = FALSE] %*% t(basis)
      covariance_basis <- "model, identified subspace; all informative ratings"
    } else V <- stats::vcov(fit, facet = facet, se_type = se_type)
  }
  covariance <- matrix(NA_real_, length(labels), length(labels), dimnames = list(labels, labels))
  status <- rep(reason, length(labels))
  support <- lapply(seq_along(labels), function(i) ids[weights[i, ] != 0])
  free <- lapply(support, setdiff, fixed)
  B_ids <- basis[ids, , drop = FALSE]
  free_coef <- weights %*% B_ids
  cml_audit <- NULL
  if (identical(fit$method, "CML") && startsWith(reason, "inference_not_ready")) {
    targets <- matrix(0, nrow(weights), fit$xi_layout$n_xi)
    targets[, cols] <- free_coef
    cml_audit <- .mfrm_cml_contrast_audit(fit, ready, targets)
    if (!is.null(cml_audit)) status[] <- cml_audit$status
    if (is.matrix(cml_audit$covariance)) {
      V <- basis %*% cml_audit$covariance[cols, cols, drop = FALSE] %*% t(basis)
      covariance_basis <- "model, identified conditional subspace; non-extreme person totals"
    }
  }
  fixed_contrast <- .mfrm_fixed_contrast(weights, B_ids, free_coef)
  mml <- identical(fit$method, "MML")
  if (mml) {
    within <- .mfrm_within_person_contrasts(fit, free_coef, cols)
    same_component <- vapply(seq_along(labels), function(i) {
      if (!length(support[[i]])) return(TRUE)
      length(unique(tab$Subset[match(support[[i]], ids)])) <= 1L
    }, logical(1))
    flat <- .mfrm_current_location_rank(fit)$population_flat
    if (length(flat)) {
      moves <- rowSums(abs(free_coef %*% flat[cols, , drop = FALSE])) > 1e-8
      status[moves] <- "unidentified_contrast"
    }
    within[fixed_contrast] <- NA
    only_link_reasons <- length(ready$reason_codes) > 0L &&
      all(ready$reason_codes %in% c("disconnected_design", "population_assumption_linked"))
    # Only lift the blanket hold for a regular, unpenalized additive
    # calibration. The full MML fit supplies the joint covariance.
    if (only_link_reasons &&
        fit$model %in% c("RSM", "PCM") && !length(enc$interaction_meta) &&
        !length(enc$explanatory_meta) && !isTRUE(enc$has_custom_step_map) &&
        isTRUE(fit$control$facet_l2_pen == 0) && length(fit$xi_covariance_model)) {
      status[which(within & same_component)] <- ""
      status[which(!same_component & startsWith(status, "inference_not_ready"))] <- "cross_subset_link_unverified"
    }
    status[which(!within & status == "")] <- "inference_not_ready/population_assumption_linked"
    if (any(status == ""))
      V <- if (se_type == "sandwich")
        .mfrm_contrast_sandwich(fit, facet, basis, cols) else fit$covariance_model[[facet]]
  }
  loc_ft <- ready$local$facets
  sep_levels <- if (!is.null(loc_ft) && nrow(loc_ft) > 0L) {
    loc_ft$Level[loc_ft$Facet == facet & loc_ft$ElementStatus == "boundary_separated"]
  } else character()
  hits_sep <- if (length(sep_levels)) {
    vapply(seq_along(labels), function(i) any(free[[i]] %in% sep_levels), logical(1))
  } else rep(FALSE, length(labels))
  if (length(sep_levels)) {
    status[hits_sep & !fixed_contrast] <- "no_finite_contrast_mle"
  }
  # Partial readiness scope: spectral pseudoinverse on identified subspace of xi_information
  partial_allowed <- identical(readiness_scope, "partial") &&
    !ready$ready &&
    isTRUE(fit$model %in% c("RSM", "PCM")) &&
    isTRUE(fit$method %in% c("MML", "CML", "JML")) &&
    !isTRUE(fit$control$facet_l2_pen > 0) &&
    is.null(tab$MLEEstimate) &&
    length(ready$reason_codes) > 0L &&
    all(ready$reason_codes %in% c("structural_likelihood_boundary",
                                  "structural_information_unavailable",
                                  "quadrature_sensitivity_not_stable",
                                  "population_assumption_linked")) &&
    isTRUE(ready$local$summary$n_separated > 0L)
  partial_cleared <- rep(FALSE, length(labels))
  if (partial_allowed) {
    cand_p <- which(!hits_sep & !fixed_contrast)
    if (length(cand_p)) {
      if (identical(se_type, "sandwich")) {
        status[cand_p] <- "partial_sandwich_unavailable"
      } else {
        H <- fit$xi_information
        if (is.matrix(H) && nrow(H) == ncol(H) && nrow(H) >= max(cols) && all(is.finite(H))) {
          H <- 0.5 * (H + t(H))
          eig <- eigen(H, symmetric = TRUE)
          max_ev <- max(eig$values)
          if (is.finite(max_ev) && max_ev > 1e-10 && min(eig$values) >= -1e-6 * max_ev) {
            pos <- eig$values > 1e-8 * max_ev
            nul <- !pos
            if (any(pos)) {
              vec_pos <- eig$vectors[, pos, drop = FALSE]
              H_pinv <- vec_pos %*% (t(vec_pos) / eig$values[pos])
              V_partial <- basis %*% H_pinv[cols, cols, drop = FALSE] %*% t(basis)
              dimnames(V_partial) <- list(enc$facet_levels[[index]], enc$facet_levels[[index]])
              for (ci in cand_p) {
                g <- numeric(nrow(H))
                g[cols] <- drop(free_coef[ci, ])
                g_norm <- sqrt(sum(g * g))
                if (any(nul) && g_norm > 0 &&
                    sqrt(sum(crossprod(eig$vectors[, nul, drop = FALSE], g)^2)) > 1e-5 * g_norm) {
                  status[ci] <- "unidentified_contrast"
                } else if (mml && exists("within", inherits = FALSE) && !isTRUE(within[ci])) {
                  status[ci] <- "inference_not_ready/population_assumption_linked"
                } else {
                  status[ci] <- ""
                  partial_cleared[ci] <- TRUE
                }
              }
              if (any(partial_cleared)) {
                V <- V_partial
                covariance_basis <- "model, partial identified subspace (excluding collapsed boundary directions)"
              }
            }
          }
        }
      }
    }
  }
  locations <- stats::setNames(tab$Estimate, ids)
  estimates <- vapply(seq_along(labels), function(i) {
    fx <- intersect(support[[i]], fixed)
    fr <- free[[i]]
    sum(weights[i, fx] * locations[fx]) + sum(weights[i, fr] * locations[fr])
  }, numeric(1))
  for (i in seq_along(labels)) {
    s <- free[[i]]
    if (!reason %in% c("legacy_postprocessed_estimates", "sandwich_requires_MML") &&
        !"unmatched_anchor" %in% ready$reason_codes && fixed_contrast[i] && is.finite(estimates[i])) {
      status[i] <- "fixed_by_design"
      next
    }
    if (exact || (fit$method == "JML" && length(audit$flat))) {
      target <- numeric(if (exact) fit$xi_layout$n_xi else nrow(audit$flat))
      target[cols] <- drop(free_coef[i, ])
      check <- .mfrm_jml_contrast_status(audit, target)
      if (nzchar(check)) {
        if (!(partial_cleared[i] && identical(check, "no_finite_contrast_mle")))
          status[i] <- check
      } else if ((isTRUE(audit$detected) || (!exact && length(audit$flat))) &&
               startsWith(status[i], "inference_not_ready"))
        status[i] <- "contrast_invariant_covariance_unverified"
    } else if (!is.null(cml_audit) && !cml_audit$invariant[i])
      status[i] <- "unidentified_contrast"
    else if (length(s) && length(unique(tab$Subset[match(support[[i]], ids)])) > 1L &&
             !(mml && length(enc$person_anchor) && any(is.finite(enc$person_anchor)) && isTRUE(within[i])))
      status[i] <- "cross_subset_link_unverified"
    if (nzchar(status[i])) next
    if (nzchar(record) && length(s)) status[i] <- record
    else if (!length(s)) status[i] <- "fixed_by_design"
    else if (!is.finite(estimates[i]) || !is.matrix(V) ||
             !all(s %in% intersect(rownames(V), colnames(V)))) status[i] <- "covariance_unavailable"
  }
  single <- rep(NA, length(labels))
  if (mml && any(status == "")) {
    # Use the fitted free basis, including the constraints on all other
    # facets. Keep penalized interactions out as in the location rank check.
    check <- which(status == "")
    single[check] <- .mfrm_single_person_contrast(enc, free_coef[check, , drop = FALSE],
      facet_cols = cols, alpha = fit$alpha_obs,
      exclude_interactions = isTRUE(fit$control$interaction_l2_pen > 0) &&
        !isTRUE(fit$control$facet_l2_pen > 0))
    if (se_type == "sandwich") status[single %in% TRUE] <- "single_person_facet"
  }
  eligible <- which(status == "")
  for (i in eligible) for (j in eligible[eligible <= i]) {
    a <- free[[i]]
    b <- free[[j]]
    v <- V[a, b, drop = FALSE]
    if (all(is.finite(v)) && isTRUE(all.equal(unname(v), unname(t(V[b,a,drop=FALSE])), tolerance=1e-10)))
      covariance[i,j] <- covariance[j,i] <- drop(weights[i,a] %*% v %*% weights[j,b])
  }
  imposed <- status == "fixed_by_design"
  covariance[imposed, c(eligible, which(imposed))] <- 0
  covariance[c(eligible, which(imposed)), imposed] <- 0

  variance <- diag(covariance)
  status[eligible] <- ifelse(is.finite(variance[eligible]) & variance[eligible] > 0,
                             "provided", "nonpositive_or_unavailable_variance")
  # Keep a coordinate for inspection only when the fit has a flat direction
  # and no other readiness or boundary issue. Never use it for inference.
  nonunique <- rep(NA_real_, length(labels))
  if (local && !nzchar(reason) && isTRUE(fit$converged)) {
    show <- status == "unidentified_contrast" & is.finite(estimates)
    nonunique[show] <- estimates[show]
  }
  estimates[!status %in% c("provided", "fixed_by_design", "local_dependence")] <- NA_real_
  se <- rep(NA_real_, length(labels))
  ok <- status == "provided"
  se[ok] <- sqrt(variance[ok])
  margin <- stats::qnorm((1 + level)/2) * se
  d <- enc$retained_data
  if (!is.null(response_id)) {
    if (length(response_id) != 1L || !response_id %in% names(d) ||
        response_id %in% c(facet, enc$score_col) || !is.atomic(d[[response_id]]) || !is.null(dim(d[[response_id]])))
      stop("response_id must name a retained-data column.", call. = FALSE)
    resp_val <- d[[response_id]]
    blank_resp <- !is.na(resp_val) & !nzchar(trimws(as.character(resp_val)))
    if (any(blank_resp)) {
      d[[response_id]][blank_resp] <- NA
      enc$retained_data <- d
    }
  }
  keys <- unique(c(enc$person_col, setdiff(enc$base_facets, facet), response_id))
  paired <- repeated <- rep(NA_integer_, length(labels))
  if (all(c(keys, facet) %in% names(d))) {
    cells <- d[stats::complete.cases(d[c(keys, facet)]), c(keys, facet), drop = FALSE]
    groups <- do.call(paste, lapply(cells[keys], function(x) match(x, unique(x))))
    used <- split(as.character(cells[[facet]]), groups)
    paired <- vapply(support, function(s) sum(vapply(used, function(x) all(s %in% x), logical(1))), integer(1))
    repeated <- vapply(support, function(s) sum(vapply(used, function(x)
      all(s %in% x) && anyDuplicated(x[x %in% s]) > 0L, logical(1))), integer(1))
  }
  report <- data.frame(Study = study_id, Facet = facet, Contrast = labels, Estimate = estimates,
    SE = se, Lower = estimates-margin, Upper = estimates+margin, Level = level,
    Interval = paste(se_type, "Wald"), Unit = "logit", FacetSign = tab$Sign[1L],
    PositiveLocation = .mfrm_positive_location(fit, tab$Sign[1L], facet),
    Status = status, MatchedBlocks = paired, MatchedWithRepeat = repeated, row.names = NULL)
  cml <- identical(fit$method, "CML")
  active <- NULL
  if (length(fit$person$ExtremeFlag) == enc$n_person) {
    if (exact) active <- .mfrm_jml_informative_persons(fit)[enc$person0 + 1L]
    if (cml && !anyNA(fit$person$ExtremeFlag)) active <- fit$person$ExtremeFlag[enc$person0 + 1L] == 0L
  }
  overlap <- .mfrm_contrast_overlap(enc, facet, weights, response_id, active)
  report$SharedPersons <- overlap$persons
  report$SharedResponses <- overlap$responses
  if (mml) {
    report$WithinPersonSupport <- within
    report$SinglePerson <- single
    report$ComparedPersons <- vapply(support, function(s) {
      rows <- enc$facet_mat0[, index] %in% (match(s, enc$facet_levels[[index]]) - 1L) & enc$weight > 0
      length(unique(enc$person0[rows]))
    }, integer(1))
  }
  report$JMLInformativeSharedPersons <- if (exact) overlap$informative else NA_integer_
  if (cml) {
    report$CMLNonExtremeSharedPersons <- overlap$informative
    if (NROW(overlap$table)) {
      person <- match(overlap$table$Person, fit$person$Person)
      overlap$table$CMLNonExtreme <- if (is.null(active)) NA else fit$person$ExtremeFlag[person] == 0L
    }
  }
  direct <- if (exact || cml) overlap$informative else report$SharedPersons
  # A different facet (e.g. a criterion) can anchor the rater comparison.
  anchored <- any(unlist(enc$anchor_fixed, use.names = FALSE) == 1L) || NROW(enc$group_anchors) > 0L
  report$LinkBasis <- ifelse(report$Status == "fixed_by_design", "fixed constraints",
    if (length(enc$person_anchor) && any(is.finite(enc$person_anchor))) {
      if (mml && !isTRUE(all(within))) {
        ifelse(is.na(within) | within,
               "conditional on fixed abilities",
               "population model conditional on fixed abilities (without within-person support)")
      } else {
        "conditional on fixed abilities"
      }
    } else
    if (mml) paste0("population model", if (anchored) " conditional on calibration anchors",
      ifelse(is.na(within), "", ifelse(within, " with within-person support", " without within-person support"))) else
    if (anchored) "conditional on calibration anchors" else
    ifelse(direct > 0, "shared persons", ifelse(report$Status == "provided",
      "indirect rating design", "no direct overlap")))
  if (review && any(ok)) {
    report$Status[ok] <- "scale_weakly_identified"
    .mfrm_warn_joint("review")
  }
  if (!is.null(selection)) {
    report$SelectionStatus <- advice$Status
    report$SelectionReason <- advice$Reason
  }
  report$NonuniqueValue <- nonunique
  rater <- .mfrm_contrast_rater(fit)
  design <- data.frame(Study = study_id, Model = fit$model, Estimator = fit$method,
    InputRows = if (!is.null(enc$retained_rows) && !is.null(enc$omitted_rows))
      length(enc$retained_rows) + length(enc$omitted_rows) else NA_integer_,
    RetainedRows = fit$n_obs, Persons = fit$n_person, Subsets = fit$connectivity$n_subsets,
    ScoreMin = min(.mfrm_rating_values(fit)), ScoreMax = max(.mfrm_rating_values(fit)),
    StepFacet = if (!is.null(fit$step_formula)) .mfrm_step_label(fit$encoding) else fit$step_facet %||% "shared",
    CenteringScope = enc$centering_policy %||% c("remainder or auto", "facet")[1L + (enc$centering_scope %||% 0L)],
    FacetNoncentered = as.logical(enc$facet_noncenter[index]),
    FixedLevels = length(fixed), GroupAnchorRows = if (NROW(enc$group_anchors)) sum(enc$group_anchors$Facet == facet) else 0L,
    RaterLevels = if (rater %in% enc$base_facets) length(enc$facet_levels[[rater]]) else NA_integer_,
    PopulationMode = if (fit$method == "MML") fit$population$mode else NA_character_,
    CalibrationVersion = .mfrm_calibration_version(fit),
    CovarianceBasis = covariance_basis,
    ResponseIdentifier = response_id %||% NA_character_,
    BlockIdentifiers = paste(keys, collapse = ", "), stringsAsFactors = FALSE)
  exposure <- as.data.frame(table(factor(d[[facet]], levels = ids)), stringsAsFactors = FALSE)
  names(exposure) <- c("Level", "RetainedRows")
  if (!facet %in% names(d)) exposure$RetainedRows[] <- NA_integer_
  if (fit$method == "MML" && facet %in% names(d) && nrow(d) == length(enc$person0) &&
      nrow(d) == length(enc$weight)) {
    rows <- which(enc$weight > 0)
    level_id <- match(d[[facet]][rows], ids)
    first <- !duplicated(cbind(level_id, enc$person0[rows]))
    exposure$Persons <- tabulate(level_id[first], nbins = length(ids))
  }
  panel <- .mfrm_panel_size(fit)
  panel_note <- .mfrm_jml_panel_note(fit, panel)
  estimates <- .mfrm_panel_estimates(.mfrm_contrast_output(report, tolerance), fit$method, panel_note)
  result <- structure(list(estimates = estimates, weights = weights, covariance = covariance, design = design,
       panel_note = panel_note, panel_size = panel,
       facet_counts = vapply(enc$facet_levels[enc$base_facets], length, integer(1)),
       exposure = exposure, overlap = overlap$table, steps = fit$steps, anchors = enc$anchor_application),
       class = c("mfrm_contrasts", "list"))
  if (identical(fit$method, "CML"))
    result$selection_review <- is.null(selection) && .mfrm_check_selection(fit)
  if (any(startsWith(report$Status, "inference_not_ready")))
    result$calibration_note <- .mfrm_boundary_detail(ready)
  if (!is.null(population_alternative)) {
    alt <- mfrm_contrasts(population_alternative, contrasts, facet, study_id, level, se_type,
                          response_id, tolerance, selection = selection)
    result$design$Population <- .mfrm_population_label(fit)
    result$design$AlternativePopulation <- .mfrm_population_label(population_alternative)
    result$population_sensitivity <- .mfrm_population_sensitivity(result$estimates, alt$estimates)
  }
  if (leave_one_out != "none") {
    result$leave_one_out <- leave_one_out
    result$influence <- .mfrm_contrast_deletions(fit, result, facet, response_id, se_type, level)
    result$influence <- summary(result, type = "influence", tolerance = tolerance)
  }
  result
}

# A contrast must annihilate every facet displacement that can be
# absorbed by person locations, including displacements of other facets.
.mfrm_within_person_contrasts <- function(fit, free_coef, cols) {
  loc <- .mfrm_current_location_rank(fit)
  if (loc$within_rank >= loc$columns) return(rep(TRUE, nrow(free_coef)))
  loc <- .mfrm_conditional_location_rank(fit, return_basis = TRUE)
  target <- matrix(0, nrow(free_coef), loc$columns)
  target[, cols] <- free_coef
  residual <- target - tcrossprod(target %*% loc$basis, loc$basis)
  apply(abs(residual), 1L, max) <= 1e-10 * apply(abs(target), 1L, max)
}

.mfrm_check_population_pair <- function(fit, alternative) {
  .mfrm_validate_fit(fit)
  .mfrm_validate_fit(alternative)
  a <- fit$encoding
  b <- alternative$encoding
  design <- c("model", "facets", "facet_levels", "facet_signs", "facet_dummy",
              "facet_noncenter", "anchor_fixed", "anchor_val", "custom_facet_B",
              "custom_facet_d0", "step_facet", "step_owners", "step_cat_min",
              "step_cat_max", "custom_step_B", "custom_step_d0", "has_custom_step_map",
              "person_anchor")
  if (!identical(fit$method, "MML") || !fit$model %in% c("RSM", "PCM") ||
      !.mfrm_same_likelihood_basis(fit, alternative) || !identical(a[design], b[design]) ||
      !identical(a$step_design$cells, b$step_design$cells) ||
      !identical(fit$control$facet_l2_pen, alternative$control$facet_l2_pen) ||
      !identical(fit$control$interaction_l2_pen %||% 0, alternative$control$interaction_l2_pen %||% 0) ||
      !identical(fit$control$slope_l2_pen %||% 0, alternative$control$slope_l2_pen %||% 0) ||
      !is.null(fit$facets$MLEEstimate) || !is.null(alternative$facets$MLEEstimate))
    stop("Use two RSM or PCM MML fits with the same ratings, model, constraints and integration settings.",
         call. = FALSE)
  if (identical(fit$population$mode, alternative$population$mode) && identical(a$fixed_sigma, b$fixed_sigma) &&
      .mfrm_mean_space_contained(fit, alternative) && .mfrm_mean_space_contained(alternative, fit))
    stop("Supply a different population mean model or SD assumption.", call. = FALSE)
}

.mfrm_population_label <- function(fit) {
  enc <- fit$encoding
  mean <- if (ncol(enc$pop_X_mat)) paste(enc$pop_col_names, collapse = " + ") else "0"
  sd <- if (fit$population$mode == "estimated") "estimated" else paste("fixed at", fit$population$sigma)
  paste("Mean terms", mean, "/ SD", sd)
}

.mfrm_population_sensitivity <- function(base, alt) {
  usable <- base$Status == "provided" & alt$Status == "provided"
  data.frame(Contrast = base$Contrast, Estimate = base$Estimate, Alternative = alt$Estimate,
             Change = ifelse(usable, alt$Estimate - base$Estimate, NA_real_),
             SignReversed = ifelse(usable, sign(alt$Estimate) * sign(base$Estimate) < 0, NA),
             Lower = base$Lower, Upper = base$Upper, AlternativeLower = alt$Lower,
             AlternativeUpper = alt$Upper, Status = base$Status, AlternativeStatus = alt$Status,
             SinglePerson = base$SinglePerson, AlternativeSinglePerson = alt$SinglePerson)
}

.mfrm_check_saved_mml_contrasts <- function(x) {
  if (identical(x$design$Estimator, "MML") &&
      !all(c("WithinPersonSupport", "SinglePerson") %in% names(x$estimates)) &&
      !any(startsWith(x$design$PopulationMode %||% "", "testlet:"), na.rm = TRUE))
    warning(warningCondition(
      "This saved MML comparison predates current support checks. Run mfrm_contrasts() again on the calibration to check dependence on one person.",
      class = "mfrm_population_link_warning", call = NULL))
}



# A data-frame summary can travel without the printed design note.
# Leave withholding reasons and tolerance decisions intact.
.mfrm_panel_estimates <- function(tab, method, panel_note) {
  if (!length(panel_note) || !isTRUE(method %in% c("JML", "JML_jeffreys"))) return(tab)
  caution <- .mfrm_panel_caution(method)
  i <- which(tab$Status == "provided" & is.finite(tab$Lower) & is.finite(tab$Upper) &
               !grepl(caution, tab$Note, fixed = TRUE))
  if (length(i)) tab$Note[i] <- trimws(paste(tab$Note[i], caution))
  tab
}

summary.mfrm_contrasts <- function(object, ..., tolerance = NULL, type = c("estimates", "influence", "population")) {
  rlang::check_dots_empty()
  .mfrm_check_saved_mml_contrasts(object)
  type <- match.arg(type)
  if (type == "population") {
    if (is.null(object$population_sensitivity))
      stop("Supply population_alternative to mfrm_contrasts() first.", call. = FALSE)
    if (!is.null(tolerance)) stop("Population changes are descriptive. Omit tolerance.", call. = FALSE)
    return(object$population_sensitivity)
  }
  if (type == "influence") {
    tab <- object$influence
    if (is.null(tab)) stop("Request leave_one_out in mfrm_contrasts() first.", call. = FALSE)
    if (is.null(tolerance) && "NextCheck" %in% names(tab)) return(.mfrm_refresh_sandwich_note(tab))
    tab <- .mfrm_contrast_output(tab, tolerance)
    if (!is.null(tolerance)) {
      base <- .mfrm_contrast_output(object$estimates, tolerance)
      idx <- match(tab$Contrast, base$Contrast)
      tab$BaselineDecision <- base$Decision[idx]
      tab$BaselineDecisionReason <- base$DecisionReason[idx]
      tab$DecisionChanged <- ifelse(tab$Comparable, tab$DecisionReason != tab$BaselineDecisionReason, NA)
    }
    return(tab)
  }
  tab <- object$estimates
  if (is.null(tolerance) && all(c("Note", "IntervalScope", "Interpretation", "NextCheck") %in% names(tab)))
    return(.mfrm_panel_estimates(.mfrm_refresh_sandwich_note(tab), object$design$Estimator, object$panel_note))
  # Older objects counted individual anchors on the compared facet only.
  if (!"NextCheck" %in% names(tab) && "LinkBasis" %in% names(tab) &&
      any(object$anchors$individual$Status == "applied")) {
    update <- !tab$LinkBasis %in% c("fixed constraints", "conditional on fixed abilities")
    tab$LinkBasis[update] <- if (identical(object$design$Estimator, "MML"))
      "population model conditional on calibration anchors" else "conditional on calibration anchors"
  }
  .mfrm_panel_estimates(.mfrm_contrast_output(tab, tolerance), object$design$Estimator, object$panel_note)
}

# Use the stored decision even when printed endpoints round to a limit.
# Keep long lists and markup out of the headline in all report formats.
.mfrm_contrast_message <- function(tab) {
  key <- if ("DecisionReason" %in% names(tab)) tab$DecisionReason else
    ifelse(tab$Interpretation == "Interval available", "provided", as.character(tab$Status))
  groups <- list(
    "on hold because identification depends on one person" = key %in% "single_person_facet",
    "on hold for a population link" = tab$Interpretation == "Population link required",
    "not identified" = key %in% "unidentified_contrast",
    "fixed by design" = key %in% "fixed_by_design",
    "due for review" = key %in% c("above_tolerance", "below_tolerance"),
    "inconclusive at this tolerance" = key %in% "overlaps_tolerance_boundary",
    "within tolerance" = key %in% "inside_tolerance",
    "available with an interval" = key %in% "provided" & tab$Interpretation == "Interval available"
  )
  groups[["pending other checks"]] <- !Reduce(`|`, groups)
  groups <- Filter(any, groups)
  named <- nrow(tab) <= 3L && all(grepl("^[[:alpha:]][[:alnum:] ._-]{0,15}$", tab$Contrast))
  sentences <- vapply(names(groups), function(label) {
    rows <- groups[[label]]
    n <- sum(rows)
    who <- if (named) {
      ids <- as.character(tab$Contrast[rows])
      if (n == 1L) ids else paste(paste(ids[-n], collapse = ", "), "and", ids[n])
    } else paste(n, if (n == 1L) "contrast" else "contrasts")
    paste0(who, if (n == 1L) " is " else " are ", label, ".")
  }, "")
  if ("WithinPersonSupport" %in% names(tab) && any(!is.na(tab$WithinPersonSupport)))
    sentences <- c(sentences, "MML contrasts depend on the assumed ability population.")
  paste(sentences, collapse = " ")
}

.mfrm_print_comparisons <- function(tab, weights, details) {
  if (!is.matrix(weights) || is.null(colnames(weights)) ||
      !all(tab$Contrast %in% rownames(weights))) return(invisible(NULL))
  side <- function(w) {
    ids <- names(w)
    quote_id <- !grepl("^[[:alnum:]_.]+$", ids)
    ids[quote_id] <- encodeString(ids[quote_id], quote = '"')
    if (all(w == 1 / length(w))) {
      if (length(w) == 1L) return(ids)
      return(paste0("mean(", paste(ids, collapse = ", "), ")"))
    }
    terms <- paste(w, "*", ids, collapse = " + ")
    if (length(w) == 1L) terms else paste0("(", terms, ")")
  }
  if (any(tab$Status == "provided") && length(tab$PositiveLocation))
    cat(strwrap(paste0("For a positive estimate, the first side is ", tab$PositiveLocation[1L], "."),
                width = getOption("width")), sep = "\n")
  definitions <- vapply(as.character(tab$Contrast), function(label) {
    w <- weights[label, ]
    paste(side(w[w > 0]), "-", side(-w[w < 0]))
  }, character(1))
  for (definition in unique(definitions)) {
    labels <- paste(tab$Contrast[definitions == definition], collapse = ", ")
    line <- paste(labels, "=", definition)
    if (!details && nchar(line, type = "width") > getOption("width"))
      line <- paste(labels, "- see the weights matrix or print with details = TRUE.")
    cat(strwrap(line, width = getOption("width"), exdent = 2L), sep = "\n")
  }
  if (any(tab$Status == "unidentified_contrast"))
    cat("An unidentified comparison cannot establish an ordering or a tie.\n")
}



print.mfrm_contrasts <- function(x, ..., row.names = FALSE, details = FALSE) {
  tab <- summary(x)
  cat(strwrap(.mfrm_contrast_message(tab), width = getOption("width")), sep = "\n")
  cat(paste(c(x$design$Estimator, tab$Facet[1L], "logits", paste0(100 * tab$Level[1L], "%"),
              tab$Interval[1L], tab$IntervalScope[1L]), collapse = " | "), "\n", sep = "")
  .mfrm_print_comparisons(tab, x$weights, details)
  if (length(x$panel_note)) cat(strwrap(x$panel_note), sep = "\n")
  if (length(x$calibration_note)) cat(strwrap(x$calibration_note), sep = "\n")
  if ("Decision" %in% names(tab))
    cat(sprintf("Tolerance [%s, %s] logits. Decisions use unrounded limits.\n",
                tab$ToleranceLower[1L], tab$ToleranceUpper[1L]))
  cols <- c("Contrast", intersect("Decision", names(tab)), "Interpretation", "Estimate", "SE", "Lower", "Upper")
  if (any(.mfrm_sandwich_provided(tab), na.rm = TRUE)) {
    cat(sprintf("Calibration sample: %d persons, %d ratings.\n", x$design$Persons, x$design$RetainedRows))
  }
  if (identical(x$design$Estimator, "JML") || "WithinPersonSupport" %in% names(tab) ||
      any(.mfrm_sandwich_provided(tab), na.rm = TRUE))
    cols <- c(cols, intersect(c("SharedPersons", "ComparedPersons"), names(tab)))
  dots <- list(...)
  if (is.null(dots$digits)) dots$digits <- 4L
  do.call(print, c(list(x = tab[cols], row.names = row.names), dots))
  if (!is.null(x$population_sensitivity)) {
    cat("Population sensitivity (alternative minus original, logits)\n",
        "Original ", x$design$Population, "\nAlternative ", x$design$AlternativePopulation, "\n", sep = "")
    do.call(print, c(list(x = x$population_sensitivity, row.names = row.names), dots))
  }
  # Keep each check tied to its contrast even in narrow consoles.
  context <- .mfrm_contrast_context(tab)
  checks <- tab$NextCheck
  if (!details && length(unique(context)) == 1L && nzchar(context[1L]) &&
      all(endsWith(checks, context))) {
    checks <- trimws(substr(checks, 1L, nchar(checks) - nchar(context)))
    cat(strwrap(context[1L], width = getOption("width")), sep = "\n")
  }
  flagged <- which(tab$Status != "provided")
  if (details) checks[flagged] <- paste0("[", tab$Status[flagged], "] ", checks[flagged])
  for (check in unique(checks[nzchar(checks)])) {
    label <- paste(tab$Contrast[checks == check], collapse = ", ")
    cat(strwrap(paste(label, "-", check), width = getOption("width"), exdent = 2L), sep = "\n")
  }
  show <- is.finite(tab[["NonuniqueValue"]])
  if (any(show)) {
    cat("Diagnostic only (unidentified_contrast).\n")
    if (details) {
      cat("These values are arbitrary. Do not interpret their sign or size.\n")
      do.call(print, c(list(x = tab[show, c("Contrast", "NonuniqueValue"), drop = FALSE],
                            row.names = row.names), dots))
    } else cat("NonuniqueValue is hidden. Use print(x, details = TRUE) on the contrast object.\n")
    warning(warningCondition(
      paste("NonuniqueValue shows one possible solution. Other values give the same predictions.",
            "Do not interpret its sign or size."),
      class = "mfrm_nonunique_contrast_warning", contrasts = tab$Contrast[show], call = NULL))
  }
  if (!is.null(x$influence)) {
    d <- x$influence
    cat(sprintf("Deletion checks (%s)  %d comparable of %d", x$leave_one_out, sum(d$Comparable), nrow(d)))
    if (any(d$Comparable) && "DecisionChanged" %in% names(d)) cat(sprintf(", %d changed decisions", sum(d$DecisionChanged, na.rm = TRUE)))
    if (!nrow(d)) cat(", no eligible units")
    if (any(d$LostDirectOverlap, na.rm = TRUE))
      cat(sprintf(", %d lost direct overlap", sum(d$LostDirectOverlap, na.rm = TRUE)))
    cat("\n")
  }
  invisible(x)
}



coef.mfrm_contrasts <- function(object, ...) {
  rlang::check_dots_empty()
  .mfrm_check_saved_mml_contrasts(object)
  stats::setNames(object$estimates$Estimate, object$estimates$Contrast)
}



vcov.mfrm_contrasts <- function(object, ...) {
  rlang::check_dots_empty()
  .mfrm_check_saved_mml_contrasts(object)
  object$covariance
}





confint.mfrm_contrasts <- function(object, parm = NULL, level = object$estimates$Level[1L], ...) {
  rlang::check_dots_empty()
  .mfrm_check_saved_mml_contrasts(object)
  .mfrm_validate_interval_level(level)
  tab <- object$estimates
  if (!is.null(parm)) {
    if (is.character(parm)) parm <- match(parm, tab$Contrast)
    if (!is.numeric(parm) || !is.null(dim(parm)) || anyNA(parm) ||
        any(parm < 1 | parm > nrow(tab) | parm != trunc(parm)))
      stop("Select contrasts by name or positive integer position.", call. = FALSE)
    tab <- tab[parm, , drop = FALSE]
  }
  margin <- stats::qnorm((1 + level) / 2) * tab$SE
  bounds <- cbind(tab$Estimate - margin, tab$Estimate + margin)
  dimnames(bounds) <- list(tab$Contrast, paste0(format(100 * c((1 - level) / 2, (1 + level) / 2), trim = TRUE), "%"))
  flagged <- tab$Status != "provided"
  if (any(flagged))
    attr(bounds, "reason_code") <- stats::setNames(tab$Status[flagged], tab$Contrast[flagged])
  single <- which(tab$SinglePerson %in% TRUE)
  if (length(single)) attr(bounds, "single_person") <- tab$Contrast[single]
  if (identical(object$design$Estimator, "CML") &&
      isTRUE(object[["selection_review"]] %||% is.null(tab$SelectionStatus))) {
    attr(bounds, "selection_review") <- .mfrm_selection_note
    message(.mfrm_selection_note)
  }
  if (any(tab$Status == "scale_weakly_identified")) .mfrm_warn_joint("review")
  bounds
}

.mfrm_contrast_tables <- function(result) {
  long <- function(m, column, value) {
    tab <- expand.grid(Contrast = rownames(m), Other = colnames(m), stringsAsFactors = FALSE)
    names(tab)[2L] <- column
    tab[[value]] <- as.vector(m)
    tab
  }
  tables <- list("Main facet contrasts" = summary(result), "Contrast weights" = long(result$weights, "Level", "Weight"),
       "Contrast covariance" = long(result$covariance, "OtherContrast", "Covariance"),
       "Contrast design" = result$design, "Facet exposure" = result$exposure,
       "Calibration steps" = result$steps)
  if (NROW(result$overlap)) tables[["Direct overlap"]] <- result$overlap
  if (NROW(result$influence)) tables[["Contrast influence"]] <- result$influence
  if (NROW(result$population_sensitivity)) tables[["Population sensitivity"]] <- result$population_sensitivity
  if (NROW(result$anchors$individual)) tables[["Element anchors"]] <- result$anchors$individual
  if (NROW(result$anchors$group)) tables[["Group anchors"]] <- result$anchors$group
  tables
}

.mfrm_contrast_overlap <- function(enc, facet, weights, response_id, active) {
  d <- enc$retained_data
  n <- nrow(weights)
  persons <- informative <- responses <- rep(NA_integer_, n)
  details <- vector("list", n)
  keys <- unique(c(enc$person_col, response_id))
  if (all(c(keys, facet) %in% names(d)) && nrow(d) == length(enc$score0)) {
    for (i in seq_len(n)) {
      w <- weights[i, as.character(d[[facet]])]
      rows <- which(w != 0 & enc$weight > 0)
      id <- d[[enc$person_col]]
      shared <- intersect(id[rows[w[rows] > 0]], id[rows[w[rows] < 0]])
      persons[i] <- length(shared)
      if (!is.null(active)) informative[i] <- sum(shared %in% id[active])
      known <- rows[stats::complete.cases(d[rows, keys, drop = FALSE])]
      code <- do.call(paste, lapply(d[known, keys, drop = FALSE], function(x) match(x, unique(x))))
      both <- intersect(code[w[known] > 0], code[w[known] < 0])
      if (!is.null(response_id) && length(known) == length(rows)) responses[i] <- length(both)
      keep <- which(code %in% both)
      if (!length(keep)) next
      idx <- known[keep]
      side <- paste(code[keep], sign(w[idx]))
      key <- match(side, unique(side))
      first <- idx[!duplicated(key)]
      g <- enc$step_group0[idx] + 1L
      totals <- rowsum(cbind(ScoreTotal = .mfrm_rating_values(enc)[enc$score0[idx] + 1L],
        MinimumTotal = .mfrm_rating_values(enc)[enc$step_cat_min[g] + 1L],
        MaximumTotal = .mfrm_rating_values(enc)[enc$step_cat_max[g] + 1L]), key, reorder = FALSE)
      levels <- split(as.character(d[[facet]][idx]), key)
      details[[i]] <- data.frame(Contrast = rownames(weights)[i], Person = as.character(d[[enc$person_col]][first]),
        Response = if (is.null(response_id)) NA_character_ else as.character(d[[response_id]][first]),
        Side = ifelse(w[first] > 0, "positive", "negative"),
        Levels = unname(vapply(levels, function(x) paste(.mfrm_sort_radix(unique(x)), collapse = ", "), "")),
        Ratings = tabulate(key), totals, row.names = NULL)
    }
  }
  list(persons = persons, responses = responses, informative = informative, table = do.call(rbind, details))
}

# Keep the original facet maps and rubric. Refit once per omitted unit,
# even when more than one comparison uses that unit.
.mfrm_contrast_deletions <- function(fit, result, facet, response_id, se_type, level) {
  enc <- fit$encoding
  if (se_type == "sandwich" && fit$method != "MML")
    stop("Sandwich deletion intervals require MML.", call. = FALSE)
  if (!is.data.frame(enc$retained_data) || nrow(enc$retained_data) != enc$n_obs ||
      !all(c(enc$person_col, enc$base_facets) %in% names(enc$retained_data)))
    stop("Refit with retained ratings to check influence.", call. = FALSE)
  person <- enc$person_levels[enc$person0 + 1L]
  response <- rep(NA_character_, length(person))
  unit <- enc$person0 + 1L
  if (result$leave_one_out == "response") {
    if (is.null(response_id)) stop("Supply response_id for response deletions.", call. = FALSE)
    response <- .mfrm_change_column(enc$retained_data, response_id)
    key <- paste(unit, match(response, unique(response)))
    unit <- match(key, unique(key))
  }
  first <- match(seq_len(max(unit)), unit)
  base <- result$estimates
  w <- result$weights
  shared <- lapply(seq_len(nrow(w)), function(i) {
    side <- w[i, as.character(enc$retained_data[[facet]])]
    intersect(person[side > 0 & enc$weight > 0], person[side < 0 & enc$weight > 0])
  })
  targets <- if (result$leave_one_out == "shared") {
    lapply(shared, match, table = enc$person_levels)
  } else rep(list(seq_along(first)), nrow(w))
  omit <- unlist(targets, use.names = FALSE)
  idx <- rep(seq_len(nrow(w)), lengths(targets))
  out <- data.frame(Contrast = base$Contrast[idx], Facet = base$Facet[idx],
                    OmittedPerson = person[first[omit]], OmittedResponse = response[first[omit]],
                    RemovedRows = tabulate(unit)[omit], Level = base$Level[idx],
                    BaselineEstimate = base$Estimate[idx], BaselineSE = base$SE[idx],
                    BaselineLower = base$Lower[idx], BaselineUpper = base$Upper[idx],
                    BaselineStatus = base$Status[idx], BaselineSharedPersons = base$SharedPersons[idx],
                    stringsAsFactors = FALSE)
  out$RetainedRows <- enc$n_obs - out$RemovedRows
  out$Status <- out$Detail <- out$LinkBasis <- rep(NA_character_, length(idx))
  if (fit$method == "MML") {
    out$WithinPersonSupport <- rep(NA, length(idx))
    out$BaselineSinglePerson <- base$SinglePerson[idx]
    out$SinglePerson <- rep(NA, length(idx))
    out$ComparedPersons <- rep(NA_integer_, length(idx))
  }
  out$MissingStepCategories <- rep(NA_integer_, length(idx))
  out$SharedPersons <- out$BaselineSharedPersons
  for (i in seq_along(targets)) {
    rows <- which(idx == i & out$OmittedPerson %in% shared[[i]])
    # Deleting one response can leave a second performance on both sides.
    if (result$leave_one_out == "response" && length(rows)) {
      side <- w[i, as.character(enc$retained_data[[facet]])]
      pos <- unique(unit[side > 0 & enc$weight > 0])
      neg <- unique(unit[side < 0 & enc$weight > 0])
      sole <- function(u) u[!duplicated(person[first[u]]) & !duplicated(person[first[u]], fromLast = TRUE)]
      rows <- rows[omit[rows] %in% c(sole(pos), sole(neg))]
    }
    out$SharedPersons[rows] <- out$SharedPersons[rows] - 1L
  }
  values <- c("Estimate","SE","Lower","Upper")
  for (nm in values) out[[nm]] <- rep(NA_real_, length(idx))
  for (j in unique(omit)) {
    rows <- which(omit == j)
    keep <- unit != j
    e <- enc
    observed <- enc$step_group0[keep] * as.double(enc$n_cat) + enc$score0[keep]
    out$MissingStepCategories[rows] <- sum(enc$step_cat_max - enc$step_cat_min + 1L) - length(unique(observed))
    e$facet_mat0 <- enc$facet_mat0[keep, , drop = FALSE]
    lost <- vapply(seq_along(enc$base_facets), function(k)
      length(unique(e$facet_mat0[, k])) != enc$facet_n_levels[k], logical(1))
    if (any(lost)) {
      out$Status[rows] <- "lost_facet_level"
      out$Detail[rows] <- paste(enc$base_facets[lost], collapse = ", ")
      next
    }
    ids <- sort(unique(enc$person0[keep] + 1L))
    e$person0 <- match(enc$person0[keep] + 1L, ids) - 1L
    e$person_levels <- enc$person_levels[ids]
    e$n_person <- length(ids)
    if (nrow(enc$pop_X_mat)) e$pop_X_mat <- enc$pop_X_mat[ids, , drop = FALSE]
    if (length(enc$person_anchor)) {
      e$person_anchor <- enc$person_anchor[ids]
      if (!any(is.finite(e$person_anchor))) {
        e$person_anchor <- NULL
        e$all_persons_anchored <- FALSE
      } else if (identical(fit$method, "MML") && all(is.finite(e$person_anchor))) {
        e$pop_mode <- 0L
        e$pop_X_mat <- matrix(0.0, nrow = 0L, ncol = 0L)
        e$pop_col_names <- character(0)
        e$fix_pop_sd <- FALSE
        e$all_persons_anchored <- TRUE
      } else {
        e$all_persons_anchored <- FALSE
      }
      a <- enc$anchor_application$individual
      key <- if ("Person" %in% enc$base_facets) enc$person_col else "Person"
      e$anchor_application$individual <- a[a$Facet != key | a$Level %in% e$person_levels, , drop = FALSE]
    }
    e$n_obs <- sum(keep)
    e$retained_data <- enc$retained_data[keep, , drop = FALSE]
    for (nm in c("score0","weight","step_group0","retained_rows")) e[[nm]] <- enc[[nm]][keep]
    e$duplicate_rows <- intersect(enc$duplicate_rows, e$retained_rows)
    e$cml_cache <- NULL
    messages <- character()
    ref <- tryCatch(withCallingHandlers({
      if (fit$method == "MML") {
        rank <- .mfrm_population_location_rank(e)
        if (!is.null(rank) && rank$rank < rank$columns)
          stop("Population and facet locations are aliased after omission.", call. = FALSE)
        .mfrm_check_mml_population_boundary(e)
      }
      reduced <- .mfrm_refit_encoded(fit, e)
      selected <- lapply(idx[rows], function(i) w[i, ])
      names(selected) <- out$Contrast[rows]
      mfrm_contrasts(reduced, selected, facet, level = level, se_type = se_type)$estimates
    }, warning = function(w) {
      messages <<- c(messages, conditionMessage(w))
      invokeRestart("muffleWarning")
    }), error = identity)
    if (inherits(ref, "error")) {
      out$Status[rows] <- "refit_error"
      messages <- c(messages, conditionMessage(ref))
    } else {
      fields <- c(values, "Status", "LinkBasis")
      if (fit$method == "MML") fields <- c(fields, "WithinPersonSupport", "SinglePerson", "ComparedPersons")
      out[rows, fields] <- ref[fields]
    }
    if (length(messages)) out$Detail[rows] <- paste(unique(messages), collapse = " / ")
  }
  out$LostDirectOverlap <- out$BaselineSharedPersons > 0 & out$SharedPersons == 0
  out$Change <- out$Estimate - out$BaselineEstimate
  out$SEChange <- out$SE - out$BaselineSE
  out$Comparable <- out$BaselineStatus == "provided" & out$Status == "provided" &
    is.finite(base$Lower[idx]) & is.finite(base$Upper[idx]) & is.finite(out$Lower) & is.finite(out$Upper)
  out
}
