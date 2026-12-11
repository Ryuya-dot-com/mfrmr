#' Signed contrasts of calibrated facet locations
#'
#' @param fit An mfrm_fit or mfrm_testlet calibration.
#' @param contrasts A uniquely named list of finite numeric weights named by
#'   levels of one facet. Each vector sums to zero.
#' @param facet Name of the fitted facet.
#' @param tolerance Optional practical tolerance in logits. Supply a nonnegative half-width or a lower and upper limit containing zero.
#' @param study_id Optional study identifier, repeated in the estimates table.
#' @param level Confidence level for two-sided normal Wald intervals.
#' @param se_type Model-based covariance or, for MML, sandwich covariance.
#' @param response_id Optional retained-data column identifying a performance
#'   within person. Set this to the person column if one person supplies exactly
#'   one performance. Without it, shared persons are counted and shared
#'   performances are unspecified.
#' @param row.names Whether to print table row names.
#' @param object,x A result from `mfrm_contrasts()`.
#' @param parm Optional contrast names or positive integer positions.
#' @param ... Formatting arguments for the printed table. Other methods accept no additional arguments.
#' @return An `mfrm_contrasts` list containing estimates, the full weight and contrast covariance
#'   matrices, design and scale metadata, calibration steps and constraints.
#'   Unavailable intervals have missing limits and an explicit status. Counts
#'   describe retained rows. A paired block contains all nonzero-weight levels
#'   for the same person, other facet levels and optional response identifier.
#'   MatchedWithRepeat counts matched blocks with repeat observations of a
#'   contributing level. Specify response_id to separate performances when
#'   several responses share the same fitted identifiers. Intervals are
#'   marginal and condition on fixed anchor and step values.
#' @details
#' The Note column explains withheld intervals. With a tolerance, an interval wholly inside the closed band supports equivalence, an interval strictly above or below prompts directional review, and all other rows remain on hold. Intervals are pointwise; selecting among several contrasts requires accounting for multiple comparisons.
#'
#' Use `summary()` for the complete contrast table, `coef()` for named estimates
#' and `vcov()` for their joint covariance. `confint()` returns two-sided Wald
#' limits at the stored confidence level or a supplied level. Withheld intervals
#' carry named `reason_code` values. No method refits the model.
#'
#' For ordinary unpenalized RSM/PCM JML the audit uses the fitted category
#' ranges, free facet and step directions, and one free intercept per
#' unanchored non-extreme person. A fixed ability has zero displacement,
#' and its ratings contribute at any observed total. A flat likelihood direction that changes the target
#' gives `unidentified_contrast`. An increasing direction that changes an
#' identified target gives `no_finite_contrast_mle`. Both withhold the estimate
#' and interval. With only a flat alias, an invariant contrast can use all
#' informative ratings and the inverse information on the identified subspace
#' after profiling persons and checking the likelihood score. If other
#' parameters diverge, a contrast with unverified covariance is withheld.
#' Old fits are reassessed from their encoding. A missing audit input calls for
#' refitting the original ratings. Penalized estimators and MML use their own
#' readiness checks. A contrast of fixed locations has zero sampling variance
#' and no sampling interval.
#'
#' `SharedPersons` counts persons scored by at least one level on each side
#' of the contrast. `SharedResponses` counts such person-performance pairs
#' with a supplied complete identifier. The overlap table gives each side's
#' retained scores and possible totals. An indirect link may support a contrast
#' with zero directly shared performances. An anchor-supported comparison
#' conditions on the stated anchor values.
#' @seealso [mfrm_anchor_sensitivity()] for contrasts after releasing each ability benchmark.
#' @examples
#' fit <- readRDS(system.file("examples", "bias-jml.rds", package = "mfrmr"))$fit
#' mfrm_contrasts(fit, list(accuracy_content = c(Accuracy = 1, Content = -1)))$estimates
#' @export
mfrm_contrasts <- function(fit, contrasts, facet = "Criterion", study_id = NA_character_,
                           level = 0.95, se_type = c("model", "sandwich"), response_id = NULL, tolerance = NULL) {
  if (inherits(fit, "mfrm_testlet")) {
    return(.mfrm_testlet_contrasts(fit, contrasts = contrasts, facet = facet,
      study_id = study_id, level = level, se_type = se_type, response_id = response_id, tolerance = tolerance))
  }
  .mfrm_validate_fit(fit)
  .mfrm_validate_interval_level(level)
  se_type <- match.arg(se_type)
  enc <- fit$encoding
  if (length(facet) != 1L || !facet %in% enc$base_facets)
    stop("Choose one fitted base facet.", call. = FALSE)
  if (!is.character(study_id) || length(study_id) != 1L)
    stop("Supply one character study identifier.", call. = FALSE)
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
  if (exact) fit$boundary_audit <- .mfrm_current_boundary(fit)
  audit <- fit$boundary_audit
  ready <- .mfrm_readiness(fit)
  local <- exact && length(audit$flat) > 0L && !isTRUE(audit$detected) &&
    !length(setdiff(ready$reason_codes, c("structural_nonidentification",
      "conditional_location_rank_deficient", "disconnected_design", "structural_information_unavailable")))
  reason <- if (!is.null(tab$MLEEstimate)) "legacy_postprocessed_estimates" else
    if (se_type == "sandwich" && fit$method != "MML") "sandwich_requires_MML" else
    if (!ready$ready && !local) paste(c("inference_not_ready", ready$reason_codes), collapse = "/") else ""
  basis <- .mfrm_facet_basis(enc, index)
  dimnames(basis) <- list(enc$facet_levels[[index]], NULL)
  cols <- fit$xi_layout$facet_start[index] + seq_len(ncol(basis))
  V <- NULL
  covariance_basis <- if (se_type == "sandwich") "person-clustered sandwich" else "model"
  if (!nzchar(reason)) {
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
  b_row <- rowSums(abs(B_ids))
  contrib_scale <- apply(abs(weights), 1L, function(w) max(w * b_row, 0))
  fixed_contrast <- if (ncol(free_coef))
    apply(abs(free_coef), 1L, max) <= 100 * .Machine$double.eps * contrib_scale else rep(TRUE, nrow(weights))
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
    if (exact) {
      target <- numeric(fit$xi_layout$n_xi)
      target[cols] <- drop(free_coef[i, ])
      check <- .mfrm_jml_contrast_status(audit, target)
      if (nzchar(check)) status[i] <- check
      else if (isTRUE(audit$detected) && startsWith(status[i], "inference_not_ready"))
        status[i] <- "contrast_invariant_covariance_unverified"
    } else if (length(s) && length(unique(tab$Subset[match(support[[i]], ids)])) > 1L)
      status[i] <- "cross_subset_link_unverified"
    if (nzchar(status[i])) next
    if (!length(s)) status[i] <- "fixed_by_design"
    else if (!is.finite(estimates[i]) || !is.matrix(V) ||
             !all(s %in% intersect(rownames(V), colnames(V)))) status[i] <- "covariance_unavailable"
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
  estimates[!status %in% c("provided", "fixed_by_design")] <- NA_real_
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
    PositiveLocation = if (tab$Sign[1L] < 0) "harder / more severe" else "easier / more lenient",
    Status = status, MatchedBlocks = paired, MatchedWithRepeat = repeated, row.names = NULL)
  active <- if (exact && length(fit$person$ExtremeFlag) == enc$n_person)
    .mfrm_jml_informative_persons(fit)[enc$person0 + 1L]
  overlap <- .mfrm_contrast_overlap(enc, facet, weights, response_id, active)
  report$SharedPersons <- overlap$persons
  report$SharedResponses <- overlap$responses
  report$JMLInformativeSharedPersons <- overlap$informative
  report$LinkBasis <- ifelse(report$Status == "fixed_by_design", "fixed constraints",
    if (length(enc$person_anchor)) "conditional on fixed abilities" else
    if (length(fixed) || NROW(enc$group_anchors)) "conditional on calibration anchors" else
    if (fit$method == "MML") "population model and observed rating design" else
    ifelse((if (exact) overlap$informative else report$SharedPersons) > 0, "shared persons", ifelse(report$Status == "provided",
      "indirect rating design", "no direct overlap")))
  design <- data.frame(Study = study_id, Model = fit$model, Estimator = fit$method,
    InputRows = if (!is.null(enc$retained_rows) && !is.null(enc$omitted_rows))
      length(enc$retained_rows) + length(enc$omitted_rows) else NA_integer_,
    RetainedRows = fit$n_obs, Persons = fit$n_person, Subsets = fit$connectivity$n_subsets,
    ScoreMin = fit$rating_min, ScoreMax = fit$rating_max, StepFacet = fit$step_facet %||% "shared",
    CenteringScope = enc$centering_policy %||% c("remainder or auto", "facet")[1L + (enc$centering_scope %||% 0L)],
    FacetNoncentered = as.logical(enc$facet_noncenter[index]),
    FixedLevels = length(fixed), GroupAnchorRows = if (NROW(enc$group_anchors)) sum(enc$group_anchors$Facet == facet) else 0L,
    RaterLevels = if ("Rater" %in% enc$base_facets) length(enc$facet_levels$Rater) else NA_integer_,
    PopulationMode = if (fit$method == "MML") fit$population$mode else NA_character_,
    CalibrationVersion = fit$package_version %||% NA_character_,
    CovarianceBasis = covariance_basis,
    ResponseIdentifier = response_id %||% NA_character_,
    BlockIdentifiers = paste(keys, collapse = ", "), stringsAsFactors = FALSE)
  exposure <- as.data.frame(table(factor(d[[facet]], levels = ids)), stringsAsFactors = FALSE)
  names(exposure) <- c("Level", "RetainedRows")
  if (!facet %in% names(d)) exposure$RetainedRows[] <- NA_integer_
  structure(list(estimates = .mfrm_contrast_output(report, tolerance), weights = weights, covariance = covariance, design = design,
       facet_counts = vapply(enc$facet_levels[enc$base_facets], length, integer(1)),
       exposure = exposure, overlap = overlap$table, steps = fit$steps, anchors = enc$anchor_application),
       class = c("mfrm_contrasts", "list"))
}


#' @rdname mfrm_contrasts
#' @export
summary.mfrm_contrasts <- function(object, ..., tolerance = NULL) {
  rlang::check_dots_empty()
  tab <- object$estimates
  if (is.null(tolerance) && "Note" %in% names(tab)) return(tab)
  .mfrm_contrast_output(tab, tolerance)
}

#' @rdname mfrm_contrasts
#' @export
print.mfrm_contrasts <- function(x, ..., row.names = FALSE) {
  cols <- c("Facet", "Contrast", "Estimate", "SE", "Lower", "Upper", "Level", "Status")
  tab <- summary(x)
  cols <- c(cols, "IntervalScope", intersect(c("ToleranceLower", "ToleranceUpper", "Decision"), names(tab)))
  if (any(nzchar(tab$Note))) cols <- c(cols, "Note")
  print(tab[cols], row.names = row.names, ...)
  invisible(x)
}

#' @rdname mfrm_contrasts
#' @export
coef.mfrm_contrasts <- function(object, ...) {
  rlang::check_dots_empty()
  stats::setNames(object$estimates$Estimate, object$estimates$Contrast)
}

#' @rdname mfrm_contrasts
#' @export
vcov.mfrm_contrasts <- function(object, ...) {
  rlang::check_dots_empty()
  object$covariance
}

#' @rdname mfrm_contrasts
#' @export
confint.mfrm_contrasts <- function(object, parm = NULL, level = object$estimates$Level[1L], ...) {
  rlang::check_dots_empty()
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
  withheld <- tab$Status != "provided"
  if (any(withheld))
    attr(bounds, "reason_code") <- stats::setNames(tab$Status[withheld], tab$Contrast[withheld])
  bounds
}

.mfrm_contrast_tables <- function(result) {
  long <- function(m, column, value) {
    tab <- expand.grid(Contrast = rownames(m), Other = colnames(m), stringsAsFactors = FALSE)
    names(tab)[2L] <- column
    tab[[value]] <- as.vector(m)
    tab
  }
  tables <- list("Main facet contrasts" = result$estimates, "Contrast weights" = long(result$weights, "Level", "Weight"),
       "Contrast covariance" = long(result$covariance, "OtherContrast", "Covariance"),
       "Contrast design" = result$design, "Facet exposure" = result$exposure,
       "Calibration steps" = result$steps)
  if (NROW(result$overlap)) tables[["Direct overlap"]] <- result$overlap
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
      totals <- rowsum(cbind(ScoreTotal = enc$score0[idx] + enc$rating_min,
        MinimumTotal = enc$step_cat_min[g] + enc$rating_min,
        MaximumTotal = enc$step_cat_max[g] + enc$rating_min), key, reorder = FALSE)
      levels <- split(as.character(d[[facet]][idx]), key)
      details[[i]] <- data.frame(Contrast = rownames(weights)[i], Person = as.character(d[[enc$person_col]][first]),
        Response = if (is.null(response_id)) NA_character_ else as.character(d[[response_id]][first]),
        Side = ifelse(w[first] > 0, "positive", "negative"),
        Levels = unname(vapply(levels, function(x) paste(sort(unique(x)), collapse = ", "), "")),
        Ratings = tabulate(key), totals, row.names = NULL)
    }
  }
  list(persons = persons, responses = responses, informative = informative, table = do.call(rbind, details))
}
