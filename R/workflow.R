# ==============================================================================
# Unified End-to-End & Pipeable Workflow: Connectivity -> MFRM -> G/D -> Audit
# Calls ONLY exported public functions of `mfrmr` (zero triple-colon calls)
# ==============================================================================

.tidymfrm_obs_col_name <- function(obs, key) {
  mc <- attr(obs, "metric_cols", exact = TRUE)
  if (!is.null(mc) && key %in% names(mc)) unname(mc[[key]]) else key
}

.tidymfrm_obs_col <- function(obs, key) {
  obs[[.tidymfrm_obs_col_name(obs, key)]]
}

# Calibration uses category indices. Keep the table shared with G studies,
# diagnostics and companion models on the declared rubric.
.tidymfrm_input <- function(data, person, facets, score, weight, rating_levels) {
  input <- .mfrm_ingest_ratings(data, person, facets, score, weight, rating_levels)
  if (!is.null(rating_levels)) input$data[[score]] <- rating_levels[input$score + 1L]
  input
}

# The design cache describes the allocation, not the values in the workflow.
.tidymfrm_checked_ratings <- function(data, person, facets, score, fit) {
  enc <- fit$encoding
  if (!identical(c(person, facets, score), c(enc$person_col, enc$base_facets, enc$score_col))) {
    stop("The fitted calibration must use the same person, facet, and score columns.", call. = FALSE)
  }
  weight <- enc$weight_col
  columns <- c(person, facets, score, weight)
  if (length(setdiff(columns, names(data))))
    stop("Supply all rating columns used for the fitted calibration.", call. = FALSE)
  if (nrow(data) != enc$n_obs) data <- .mfrm_recode_fit_input(data, person, facets, score, enc$missing_codes)
  input <- .tidymfrm_input(data, person, facets, score, weight, fit$rating_levels)
  data <- input$data
  complete <- input$keep
  same <- vapply(columns, function(column) {
    if (column == score) {
      identical(as.double(input$score[complete]), as.double(enc$retained_data[[score]]))
    } else if (column %in% weight) {
      identical(as.double(data[[column]][complete]), as.double(enc$retained_data[[column]]))
    } else {
      identical(as.character(data[[column]][complete]), as.character(enc$retained_data[[column]]))
    }
  }, logical(1))
  if (!all(same)) stop("Supply the same retained ratings in their original order. ",
                       "Run a new calibration for changed ratings.", call. = FALSE)
  input
}

.tidymfrm_retained_ratings <- function(wf) {
  sp <- wf$spec
  input <- .tidymfrm_input(wf$data, sp$person, sp$facets, sp$score,
                           wf$fit$encoding$weight_col, wf$fit$rating_levels)
  input$data[input$keep, , drop = FALSE]
}

.tidymfrm_case_rows <- function(obs, fields, limit) {
  row <- .tidymfrm_obs_col_name(obs, ".row_id")
  cal <- .tidymfrm_obs_col_name(obs, ".calibration_row")
  include_cal <- cal %in% names(obs) && any(obs[[row]] != obs[[cal]], na.rm = TRUE)
  selected <- intersect(unique(c(row, fields, if (include_cal) cal)), names(obs))
  out <- utils::head(obs[, selected, drop = FALSE], limit)
  for (key in c(row, if (include_cal) cal)) {
    label <- if (key == row) "InputRow" else "CalibrationRow"
    names(out)[names(out) == key] <- tail(make.unique(c(setdiff(names(out), key), label)), 1L)
  }
  out
}

.tidymfrm_observation_residuals <- function(data, person, facets, score, fit) {
  weight <- fit$encoding$weight_col
  if (!is.null(weight) && !weight %in% names(data)) {
    stop("Supply all rating columns used for the fitted calibration.", call. = FALSE)
  }
  mc <- fit$encoding$missing_codes
  if (!is.null(mc) && !isFALSE(mc) && nrow(data) != fit$encoding$n_obs) {
    data <- .mfrm_recode_fit_input(data, person, facets, score, mc)
  }
  input <- .tidymfrm_input(data, person, facets, score, weight, fit$rating_levels)
  keep <- input$keep
  d <- input$data[keep, , drop = FALSE]

  # The standard methods use the same conditional distribution. Do not
  # bypass subclasses or externally registered scoring methods.
  if (identical(class(fit), "mfrm_fit") && (is.null(fit$slopes) || isTRUE(nrow(fit$slopes) > 0L)) &&
      identical(utils::getS3method("fitted", "mfrm_fit"), fitted.mfrm_fit) &&
      identical(utils::getS3method("residuals", "mfrm_fit"), residuals.mfrm_fit)) {
    .mfrm_validate_fit(fit)
    ev <- .mfrm_fitted_rows(fit)
    exp_y <- as.numeric(.mfrm_response_mean(ev, fit$encoding$rating_levels))
    std_res <- as.numeric(.mfrm_row_residuals(ev, fit$encoding, "pearson"))
    probs <- ev$probs
  } else {
    exp_y <- as.numeric(stats::fitted(fit, type = "response"))
    std_res <- as.numeric(stats::residuals(fit, type = "pearson"))
    probs <- stats::fitted(fit, type = "probs")
  }
  y_idx <- as.integer(round(input$score[keep] - fit$rating_min)) + 1L
  prob_obs <- probs[cbind(seq_len(nrow(d)), y_idx)]
  obs_orig <- as.numeric(d[[score]])
  resid <- obs_orig - exp_y
  mod_sd <- if (is.null(fit$rating_levels)) {
    ifelse(is.finite(std_res) & abs(std_res) > 1e-12, abs(resid / std_res), NA_real_)
  } else {
    # The standardized diagnostic is on the model's category-index scale.
    sqrt(rowSums(probs * outer(exp_y, fit$rating_levels, "-")^2))
  }

  out <- tibble::as_tibble(d[, unique(c(person, facets, score)), drop = FALSE])
  raw_metrics <- list(
    .row_id = which(keep),
    .calibration_row = fit$encoding$retained_rows %||% rep(NA_integer_, nrow(d)),
    Observed = obs_orig,
    Expected = exp_y,
    Residual = resid,
    ModelSD = mod_sd,
    StdResidual = std_res,
    ObsProb = prob_obs,
    UnexpectedFlag = .mfrm_residual_flags(std_res)
  )
  m_nms <- tail(make.unique(c(names(out), names(raw_metrics))), length(raw_metrics))
  for (i in seq_along(raw_metrics)) {
    out[[m_nms[i]]] <- raw_metrics[[i]]
  }
  attr(out, "metric_cols") <- stats::setNames(m_nms, names(raw_metrics))
  out
}

#' Check a rating design or reuse a calibration
#'
#' Are the raters connected, and which planned ratings are absent?
#' Supply a table with one row per rating and name the person, facet
#' and score columns. Check `glance(wf)$connected` and, if you supplied
#' a plan, `summary(wf)$planned_coverage`. This step checks the design.
#' It leaves `wf$fit` empty unless you attach a calibration.
#'
#' @details
#' \subsection{Choosing the next step}{
#' [check_mfrm_connectivity()] checks the graph and category support.
#' A connected graph can still hide missing assignments, confounded
#' effects or unused categories. Declare the complete rubric, including
#' unobserved endpoints. Use a score-free plan to distinguish a missing
#' rating from a cell that was never assigned.
#'
#' Use [step_mfrm_measure()] to calibrate or attach a matching [fit_mfrm()]
#' result here to avoid refitting. Then run [step_mfrm_diagnose()] to review
#' raters. [step_mfrm_gtheory()] can also run before calibration. For all
#' three steps in one call, use [mfrm_analysis()].
#' }
#' \subsection{Reopening a saved analysis}{
#' Check `summary(wf)` for `gtheory_reason`, `dff_reason`, `drift_reason`
#' and `testlet_reason`. Changes to study scores, group labels, occasions
#' or blocks can invalidate one analysis even when the calibration still
#' applies. Rerun the affected step. Separate `g_data` retains its own
#' basis. In [augment()], `.row_id` indexes the current input and
#' `.calibration_row` indexes the original calibration when known.
#' }
#' @param data A data frame with one row per rating. Keep the original scores.
#' @param person Character string naming the person identifier column.
#' @param facets Character vector of non-person facet column names (e.g., `c("Rater", "Criterion")`).
#' @param score Character string naming the numeric rating column.
#' @param direction Optional named list with plain-text `construct`, `low_label`
#'   and `high_label`. Declare both rubric endpoints or all `rating_levels`.
#'   These labels describe the recorded grades. They never reverse scores.
#'   With labels, `decision` defaults to `"none"` and cuts are rejected.
#'   Select `"higher"` for Fair(M) at or above each cut or `"lower"` for
#'   Fair(M) at or below it. With `direction = NULL`, supplying cuts keeps
#'   the historical higher-passes rule. No cuts means no classifications.
#'   Attaching a fit preserves its labels. See [mfrm_analysis()] for an example.
#' @param rater_facet Column identifying the scorer. With multiple facets,
#'   specify it if no name or several names suggest a rater.
#'   When attaching a fit this must agree with the scorer already recorded
#'   in `rating_records$rater` or a saved workflow.
#' @param occasion Optional occasion column for the companion Markov
#'   model of changes in rater severity.
#' @param testlet One or two nested block columns within person,
#'   for example `"Rater"` or `c("Task", "Rater")`, for a companion
#'   [fit_mfrm_testlet()] analysis.
#' @param rating_min,rating_max Lower and upper integer grades allowed by the rubric.
#' @param rating_levels All allowed numeric grades in increasing order, including unused
#'   grades. Supply instead of integer bounds. An attached fit carries its rubric.
#' @param missing_codes Missing codes as in [fit_mfrm()] for the design check and measurement.
#'   Supply original ratings. Omit when attaching an existing fit.
#' @param fit Optional `mfrm_fit` calibration or its linked result from
#'   [anchor_to_baseline()]. Provide matching bounds and the same person,
#'   ordered facet, score and weight columns. Retained rows must match in their
#'   original order. Refit if required data are unavailable. See [mfrmr_migration].
#'   Continue directly with [step_mfrm_gtheory()] or [step_mfrm_diagnose()].
#' @param rater_panels Optional named character vector assigning rater IDs to panels for effective resistance.
#' @param expected_design Optional score-free roster of planned rating cells.
#'   After measurement, the fitted `rating_records$plan` supplies the roster
#'   if this argument is omitted.
#'   With a roster, `summary(wf)$missing_by_level` gives the full breakdown
#'   from [describe_mfrm_data()]. The report lists levels with assignment gaps.
#'   When attaching a fit, a conflicting roster retains the coverage check
#'   and withholds person inference until the assignments are reconciled.
#' @return A `tidymfrm` workflow with `$spec` (the column names and settings),
#'   `$connectivity`, and the supplied `$fit` if present.
#' @seealso [describe_mfrm_data()] for counts by level and
#'   [render_mfrm_report()] for a report after measurement.
#' @examples
#' # The planned assignments contain no scores. Keep them separate.
#' ratings <- load_mfrmr_data("example_operational")
#' plan <- load_mfrmr_data("example_operational_design")
#' wf0 <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score",
#'   rating_min = 1, rating_max = 4, expected_design = plan)
#' # All 48 people are connected, although six assigned cells are missing.
#' glance(wf0)[c("n_person", "connected", "n_subsets", "inference_status")]
#' summary(wf0)$planned_coverage[c("ExpectedCells", "MissingExpectedCells")]
#' stopifnot(is.null(wf0$fit), wf0$connectivity$connected,
#'           summary(wf0)$planned_coverage$MissingExpectedCells == 6)
#' # Locate missing assignments before deciding whether to collect more ratings.
#' gaps <- summary(wf0)$missing_by_level
#' head(gaps[c("Facet", "Level", "ExpectedCells", "AbsentCells", "ExcludedCells")])
#' @export
mfrm_workflow <- function(data,
                          person,
                          facets,
                          score,
                          rater_facet = NULL,
                          occasion = NULL,
                          rating_min = NULL,
                          rating_max = NULL,
                          fit = NULL,
                          expected_design = NULL,
                          rater_panels = NULL,
                          testlet = NULL,
                          rating_levels = NULL,
                          missing_codes = NULL, direction = NULL) {
  .tidymfrm_workflow(data, person, facets, score, rater_facet, occasion, rating_min,
                     rating_max, fit, expected_design, rater_panels, testlet,
                     rating_levels = rating_levels, missing_codes = missing_codes, direction = direction)
}

# Explicit workflow roles override name inference. Keep the original calibration
# unchanged if the role is already unambiguous, including after reattachment.
.tidymfrm_set_rater <- function(fit, rater) {
  if (!is.null(fit)) {
    fit$workflow_rater <- if (!identical(rater, infer_default_rater_facet(fit$encoding$base_facets))) rater
  }
  fit
}

# A standalone design check precedes calibration. In an end-to-end analysis the
# fit resolves codes, bounds and exclusions before the first design is built.
.tidymfrm_workflow <- function(data, person, facets, score, rater_facet, occasion,
                              rating_min, rating_max, fit, expected_design,
                              rater_panels, testlet, defer_design = FALSE,
                              rating_levels = NULL, missing_codes = NULL, direction = NULL) {
  if (!is.data.frame(data) || nrow(data) == 0L) {
    stop("`data` must be a non-empty data.frame.", call. = FALSE)
  }
  # Snapshot tables whose caller can update individual columns by reference.
  if (inherits(data, "data.table")) data <- as.data.frame(data)
  if (inherits(expected_design, "data.table")) expected_design <- as.data.frame(expected_design)
  source_fit <- if (inherits(fit, "mfrm_anchored_fit")) fit$fit else fit
  if (!is.null(source_fit))
    rater_facet <- .mfrm_rater_name(source_fit, rater_facet)
  if (is.null(rater_facet))
    rater_facet <- infer_default_rater_facet(facets, "rater_facet")
  if (!is.character(rater_facet) || length(rater_facet) != 1L || is.na(rater_facet) ||
      !rater_facet %in% facets) {
    stop("`rater_facet` must name one of the columns in `facets`.", call. = FALSE)
  }
  anchor_drift <- NULL
  if (inherits(fit, "mfrm_anchored_fit")) {
    anchor_drift <- fit$drift
    fit <- fit$fit
  }
  rating_levels <- .mfrm_rating_scale(rating_levels, rating_min, rating_max, missing_codes)
  if (!is.null(fit)) {
    .mfrm_validate_fit(fit)
    enc <- fit$encoding
    if (!is.null(missing_codes) && !identical(missing_codes, enc$missing_codes))
      stop("Use the fitted missing codes when attaching a calibration.", call. = FALSE)
    missing_codes <- enc$missing_codes
    if (!is.null(rating_levels) && !identical(rating_levels, fit$rating_levels))
      stop("Rating levels must match the fitted calibration.", call. = FALSE)
    rating_levels <- .mfrm_rating_scale(fit$rating_levels, rating_min, rating_max)
    data <- .tidymfrm_checked_ratings(data, person, facets, score, fit)$data
    if ((!is.null(rating_min) && rating_min != fit$rating_min) ||
        (!is.null(rating_max) && rating_max != fit$rating_max)) {
      stop("Rating bounds must match the fitted calibration.", call. = FALSE)
    }
    if (is.null(rating_levels)) {
      rating_min <- fit$rating_min
      rating_max <- fit$rating_max
    }
  }
  if (!defer_design) {
    if (!is.null(fit) && !is.null(direction) && is.null(fit[["direction"]]) &&
        !identical(.mfrm_rating_range_source(fit), "declared"))
      stop("Refit with the full declared rubric before adding direction labels.", call. = FALSE)
    direction <- .mfrm_direction(direction %||% fit[["direction"]], rating_levels, rating_min, rating_max)
    if (!is.null(fit[["direction"]]) && !identical(fit$direction, direction))
      stop("Use the original direction when attaching a fit.", call. = FALSE)
    if (!is.null(fit)) fit <- .mfrm_attach_direction(fit, direction)
  }
  design_data <- if (is.null(fit) && !defer_design)
    .mfrm_recode_fit_input(data, person, facets, score, missing_codes) else data
  conn <- if (defer_design) {
    NULL
  } else if (is.null(fit)) {
    check_mfrm_connectivity(
      data = design_data, person = person, facets = facets, score = score,
      rating_levels = rating_levels,
      rating_min = rating_min, rating_max = rating_max, rater_facet = rater_facet,
      network = TRUE, rater_panels = rater_panels
    )
  } else {
    c(.mfrm_connectivity_summary(enc), list(
      rater_linkage = .mfrm_rater_linkage(enc, rater_facet, network = TRUE, rater_panels = rater_panels)
    ))
  }
  plan <- expected_design %||% fit$encoding[["rating_records"]]$plan
  roster <- if (!defer_design && !is.null(plan)) {
    describe_mfrm_data(design_data, person, facets, score, rating_levels = rating_levels,
      rating_min = rating_min, rating_max = rating_max, weight = fit$encoding$weight_col, include_agreement = FALSE,
      expected_design = plan)
  }
  if (!is.null(fit) && !is.null(expected_design) && !is.null(roster))
    fit <- .tidymfrm_review_roster(fit, expected_design, rater_facet)
  structure(
    list(
      data = data,
      spec = list(
        person = person,
        facets = facets,
        score = score,
        rater_facet = rater_facet,
        occasion = occasion,
        testlet = testlet,
        rating_min = rating_min,
        rating_max = rating_max,
        rating_levels = rating_levels,
        missing_codes = missing_codes,
        rater_panels = rater_panels,
        expected_design = expected_design,
        direction = direction
      ),
      connectivity = conn,
      connectivity_calibrated = !is.null(fit),
      design_basis = .tidymfrm_design_basis(fit, expected_design),
      planned_coverage = roster$structural_missingness$summary,
      missing_by_level = roster$missing_by_level,
      fit = .tidymfrm_set_rater(fit, rater_facet),
      anchor_drift = anchor_drift,
      drift = NULL,
      drift_reason = NULL,
      testlet = NULL,
      testlet_reason = NULL,
      testlet_comparison = NULL,
      testlet_comparison_reason = NULL,
      method_comparison = NULL,
      bootstrap = NULL,
      gtheory = NULL,
      diagnostics = NULL,
      elapsed_sec = 0.0
    ),
    class = "tidymfrm"
  )
}

.tidymfrm_design_basis <- function(fit, plan = NULL) {
  plan <- plan %||% fit$encoding[["rating_records"]]$plan
  out <- fit$encoding[c("retained_rows", "weight_col", "missing_codes",
                       if (!is.null(fit$rating_levels)) "rating_levels")]
  if (!is.null(plan))
    out$roster <- .mfrm_sha256(list(plan, fit$encoding[["rating_records"]]))
  out
}

# A second roster can be useful for counting gaps. It cannot silently
# replace the assignment information that supported the calibration.
.tidymfrm_review_roster <- function(fit, plan, rater) {
  enc <- fit$encoding
  saved <- enc[["rating_records"]]
  ids <- c(enc$person_col, enc$base_facets)
  code <- "assignment_roster_conflict"
  if (code %in% fit$person_intervals$hold_codes ||
      identical(.mfrm_person_record_hold(fit), "rating_record_review_changed")) return(fit)
  conflict <- !is.null(saved$plan) && !.mfrm_same_roster(saved$plan, plan, ids)
  if (!conflict) {
    records <- .mfrm_record_options(saved, plan, rater, ids)
    if (identical(records, saved)) return(fit)
    candidate <- fit
    candidate$encoding$rating_records <- records
    review <- .mfrm_person_review(candidate)
    if (!length(setdiff(review$hold_codes, fit$person_intervals$hold_codes))) return(fit)
    cols <- intersect(c(ids, "Initial", "Selected"), names(records$plan))
    records$plan <- as.data.frame(records$plan)[cols]
    fit$encoding$rating_records <- records
  } else {
    review <- fit[["person_intervals"]] %||% .mfrm_person_review(fit)
    review$identification$observation_process <- "not_established"
    review$checks <- rbind(review$checks, data.frame(Status = "withheld", Reason = code,
      Action = "Reconcile the roster with the assignments used by the original calibration."))
    review$reason_codes <- c(review$reason_codes, code)
    review$hold_codes <- c(review$hold_codes, code)
  }
  # Keep fit-time provenance unchanged. A contradictory design cannot
  # authorize a refit or frozen scoring bundle from the attached copy.
  review$status <- "withheld"
  review$by_person$IntervalStatus <- "withheld"
  review$by_person$InferenceReason <- paste(review$hold_codes, collapse = "; ")
  .mfrm_store_person_review(fit, review)
}

.tidymfrm_measure_records <- function(wf, records) {
  sp <- wf$spec
  ids <- c(sp$person, sp$facets)
  enc <- wf$fit$encoding
  prior <- enc[["rating_records"]]
  # An older attached fit may contain a hold but lack the roster that caused it.
  holds <- setdiff(enc[["rating_record_hold"]], enc[["cml_selection_hold"]])
  if (identical(.mfrm_person_record_hold(wf$fit), "rating_record_review_changed") ||
      "assignment_roster_conflict" %in% holds ||
      (length(holds) && is.null(sp$expected_design) &&
       length(setdiff(holds, .mfrm_person_review(wf$fit)$hold_codes))))
    stop("Reconcile the assignment records and start a new workflow from the original ratings.", call. = FALSE)
  if (is.null(records)) records <- prior
  else if (!is.null(prior) && is.list(records) && !is.data.frame(records) &&
           length(records) && !is.null(names(records))) {
    if (any(vapply(records, is.null, logical(1))))
      stop("Omit unchanged rating record fields. Supply explicit values to revise the recording assumptions.",
           call. = FALSE)
    records <- c(records, prior[setdiff(names(prior), names(records))])
    selected <- isTRUE(prior$sharing %in% c("score", "quota"))
    if (selected && (!identical(unname(records$sharing), prior$sharing) ||
        (!is.null(prior$cutoff) && !isTRUE(records$cutoff == prior$cutoff)) ||
        (!is.null(prior$rater) && !identical(records$rater, prior$rater))))
      stop("Start a new workflow from the original ratings to change the recorded selection rule.", call. = FALSE)
    # A reordered copy of the same roster may omit the original selection flags.
    flags <- setdiff(c("Initial", "Selected"), ids)
    if (selected || any(flags %in% names(prior$plan)))
      records <- .mfrm_record_options(records, prior$plan, sp$rater_facet, ids)
  }
  if (!is.null(records) || !is.null(sp$expected_design) ||
      !identical(sp$rater_facet, infer_default_rater_facet(sp$facets)))
    .mfrm_record_options(records, sp$expected_design, sp$rater_facet, ids)
}

# A G study may use different facets, scores and complete rows than the fit.
.tidymfrm_same_g_ratings <- function(g, data) {
  if (is.null(g$data)) return(FALSE)
  if (!is.null(g$design$ratings_per_cell)) {
    roles <- g$design$facet_roles
    data <- tryCatch(.mfrm_fixed_cells(data, g$person, names(roles), g$scores, roles,
                                      g$design$fixed_weights)$data, error = function(e) NULL)
  }
  cols <- c(g$person, g$facets, g$scores)
  if (!all(cols %in% names(data))) return(FALSE)
  keep <- stats::complete.cases(data[, cols, drop = FALSE])
  all(vapply(cols, function(k) {
    value <- if (k %in% g$scores) as.double else as.character
    identical(value(data[[k]][keep]), value(g$data[[k]]))
  }, logical(1)))
}

.tidymfrm_hold_study <- function(wf, reason) {
  wf["gtheory"] <- list(NULL)
  action <- if (identical(reason, "recovered_grade_mismatch"))
    "Check the grades against each retained assignment. For corrected grades, refit the measurement from the corrected records."
  else "Check independent units and restore missing assignments or supply a separate study."
  wf$gtheory_reason <- paste("G/D projections withheld for", paste0(reason, "."), action)
  wf
}

.tidymfrm_check_study <- function(wf) {
  g <- wf[["gtheory"]]
  if (is.null(g)) return(wf)
  separate <- identical(g$input_source, "supplied G-Study data")
  # Recheck the same input as the original G-study. Workflow rows can
  # retain complete grades excluded by zero or missing measurement weights.
  source <- if (separate) g[["planning_input"]] %||% g$data else if (identical(g$input_source, "ratings")) wf$data
  reason <- .mfrm_planning_hold(wf$fit, source, g$scores)
  if (!is.null(reason)) return(.tidymfrm_hold_study(wf, reason))
  if (!identical(g$input_source, "ratings")) return(wf)
  data <- wf$data
  if (is.null(wf$fit)) {
    sp <- wf$spec
    data <- .mfrm_recode_fit_input(data, sp$person, sp$facets, sp$score, sp$missing_codes)
    data <- .tidymfrm_input(data, sp$person, sp$facets, sp$score, NULL, sp$rating_levels)$data
  }
  if (!.tidymfrm_same_g_ratings(g, data)) {
    wf["gtheory"] <- list(NULL)
    wf$gtheory_reason <- "The G-study inputs changed. Run step_mfrm_gtheory() again."
  } else {
    wf$gtheory$input_rows <- nrow(data)
  }
  wf
}

# Recreate the ordered wave indexing used in the likelihood, including
# incomplete occasions and ordered factors. No parameters are re-estimated.
.tidymfrm_same_drift <- function(wf, keep) {
  input <- wf$drift$input
  cols <- input$columns
  if (is.null(input$data_hash) || !identical(cols$time, wf$spec$occasion)) return(FALSE)
  levels <- wf$fit$rating_levels
  current <- tryCatch(.drift_prepare_input(
    wf$data[keep, , drop = FALSE], cols$person, cols$rater, cols$time, cols$score, cols$facets,
    score_levels = if (is.null(levels)) input$score_levels, rating_levels = levels,
    missing = "omit", anchors = if (NROW(input$anchors)) input$anchors[c("Facet", "Level", "Anchor")]
  ), error = function(e) NULL)
  identical(current$data_hash, input$data_hash)
}

.tidymfrm_same_testlet <- function(wf, keep) {
  prep <- wf$testlet$prep
  cols <- prep$testlet_cols
  if (!length(cols) || !all(cols %in% names(wf$data))) return(FALSE)
  # A block can be missing even when its rating enters the primary fit.
  ids <- unique(c(prep$person_col, prep$facets, cols))
  data <- .mfrm_normalize_ids(wf$data, cols)$data
  use <- keep & stats::complete.cases(data[cols])
  all(vapply(ids, function(k) identical(as.character(data[[k]][use]),
                                      as.character(prep$retained_data[[k]])), logical(1)))
}

.tidymfrm_companion_hold <- function(fit) {
  reason <- .mfrm_observation_hold(fit)
  if (length(reason)) paste0("Companion inference withheld for ", reason, ".")
}

.tidymfrm_same_groups <- function(wf, keep) {
  dg <- wf$diagnostics
  group <- dg$dff_settings[["group"]]
  if (!is.null(group)) {
    return(group %in% names(wf$data) &&
      identical(trimws(as.character(wf$data[[group]][keep])), dg$dff_row_usage$Group))
  }
  if (!NROW(dg[["dff"]])) return(TRUE)
  # Early workflows kept only the DFF table. Do not guess which column
  # defined the groups if the accompanying calibration data have changed.
  enc <- wf$fit$encoding
  extra <- setdiff(names(enc$retained_data), c(enc$person_col, enc$base_facets,
                                               enc$score_col, enc$weight_col))
  all(vapply(extra, function(k) identical(as.character(wf$data[[k]][keep]),
                                         as.character(enc$retained_data[[k]])), logical(1)))
}

.tidymfrm_check_dependents <- function(wf, keep) {
  # A retained row has a current input position and an immutable calibration
  # position. Insertions and deletions of omitted rows affect only the former.
  dg <- wf$diagnostics
  if (!is.null(dg$report_statistics) &&
      !identical(dg$report_statistics[["agreement_key"]], .mfrm_agreement_key(wf$spec, wf$data, keep)))
    wf$diagnostics$report_statistics$agreement_basis <- NULL
  obs <- dg$observations
  if (!is.null(obs) && !identical(.tidymfrm_obs_col(obs, ".row_id"), which(keep))) {
    obs[[.tidymfrm_obs_col_name(obs, ".row_id")]] <- which(keep)
    wf$diagnostics$observations <- obs
    wf$diagnostics$unexpected <- .tidymfrm_unexpected(obs)
  }
  if (!.tidymfrm_same_groups(wf, keep)) {
    wf$diagnostics[startsWith(names(dg), "dff")] <- list(NULL)
    wf$diagnostics$split_dff_audited <- FALSE
    wf$diagnostics$dff_reason <- paste("The saved DFF groups cannot be matched to the retained ratings.",
                                       "Run step_mfrm_diagnose() again with dff_group.")
  }
  if (is.null(wf[["drift"]]) && is.null(wf[["testlet"]])) return(wf)
  hold <- .tidymfrm_companion_hold(wf$fit)
  if (!is.null(wf[["drift"]]) && (length(hold) ||
      (is.null(.tidymfrm_drift_unsupported(wf$fit)) && !.tidymfrm_same_drift(wf, keep)))) {
    wf["drift"] <- list(NULL)
    wf$drift_reason <- hold %||% "The drift inputs cannot be matched. Check the occasions and run step_mfrm_measure() again."
  }
  if (!is.null(wf[["testlet"]]) && (length(hold) || !.tidymfrm_same_testlet(wf, keep))) {
    wf[c("testlet", "testlet_comparison", "testlet_comparison_reason")] <- list(NULL)
    wf$testlet_reason <- hold %||% "The testlet assignments cannot be matched. Check the blocks and run step_mfrm_measure() again."
  }
  wf
}

# Preserve all input positions, including excluded cells. The calibration
# graph uses the encoding, whereas G studies select their own complete rows.
.tidymfrm_bind_design <- function(wf, fit) {
  sp <- wf$spec
  current <- mfrm_workflow(wf$data, sp$person, sp$facets, sp$score, sp$rater_facet,
    fit = fit, rater_panels = sp$rater_panels, expected_design = sp$expected_design)
  if (is.null(sp$expected_design) && is.null(fit$encoding[["rating_records"]]$plan) &&
      !is.null(wf$planned_coverage))
    warning("The saved workflow lacks its original expected_design. Supply the roster again to calculate planned coverage.", call. = FALSE)
  if (!is.null(wf$gtheory) && !identical(wf$gtheory$input_source, "supplied G-Study data")) {
    cols <- intersect(c(sp$person, wf$gtheory$facets %||% sp$facets, wf$gtheory$scores %||% sp$score),
                      c(sp$person, sp$facets, sp$score))
    previous <- if (is.null(wf$fit))
      .mfrm_recode_fit_input(wf$data, sp$person, sp$facets, sp$score, sp$missing_codes) else wf$data
    if (any(vapply(cols, function(k) any(xor(is.na(previous[[k]]), is.na(current$data[[k]]))), logical(1)))) {
      wf["gtheory"] <- list(NULL)
      wf$gtheory_reason <- "Missing codes changed the input. Run step_mfrm_gtheory() again."
    }
  }
  fields <- c("data", "fit", "connectivity", "connectivity_calibrated", "design_basis",
              "planned_coverage", "missing_by_level")
  wf[fields] <- current[fields]
  wf$spec$direction <- current$spec[["direction"]]
  wf$spec$rating_levels <- current$spec$rating_levels
  wf$spec$missing_codes <- current$spec$missing_codes
  if (any(fit$encoding$row_events$Reason %in% "missing_code"))
    wf$spec$recoded_missing <- TRUE
  .tidymfrm_check_study(wf)
}

.tidymfrm_refresh_design <- function(wf) {
  if (is.null(wf$fit$encoding)) return(.tidymfrm_check_study(wf))
  sp <- wf$spec
  if (!isTRUE(wf$connectivity_calibrated) ||
      !identical(wf[["design_basis"]], .tidymfrm_design_basis(wf$fit, sp$expected_design))) {
    wf <- .tidymfrm_bind_design(wf, wf$fit)
    input <- .tidymfrm_input(wf$data, sp$person, sp$facets, sp$score,
                             wf$fit$encoding$weight_col, wf$fit$rating_levels)
    if (!is.null(wf$diagnostics$report_statistics))
      wf$diagnostics$report_statistics$agreement_basis <- NULL
  } else {
    input <- .tidymfrm_checked_ratings(wf$data, sp$person, sp$facets, sp$score, wf$fit)
    wf$data <- input$data
    wf <- .tidymfrm_check_study(wf)
  }
  .tidymfrm_check_dependents(wf, input$keep)
}

#' Calibrate a rating model in a workflow
#'
#' Use a [mfrm_workflow()] object to estimate person abilities, rater
#' severity and other facet effects. Inspect `glance(wf)` for the estimator,
#' scoring rule and calibration status. Read `tidy(wf, "facets")` for the
#' estimates in logits. Under the default sign, a higher rater location
#' lowers the expected score at a given ability.
#'
#' @details
#' \subsection{Model, estimator and scoring rule}{
#' [fit_mfrm()] performs the calibration. The rating scale model (RSM)
#' shares step spacings. The partial credit model (PCM) allows separate
#' step ladders. The generalized model (GMFRM, code `"GPCM"`) can estimate
#' discrimination as well. A larger discrimination gives a steeper
#' response to ability. Record the facets carrying steps and slopes,
#' the constraints on origin and scale, and the person scoring rule.
#'
#' Check `summary(wf)$readiness` before using parameter intervals.
#' Review `wf$fit$person_intervals` separately. A converged model can
#' still lack support for a rater contrast or a person's interval.
#' }
#' \subsection{Refitting and comparing calibrations}{
#' Linkage and planned coverage use retained ratings from the first
#' calibration onward. Missing codes are recoded in
#' the workflow data, preserving input row numbers. To reinterpret a code,
#' start with the original data. Re-estimation clears previous diagnostics
#' and comparisons and rechecks links using stored plans and panels.
#' Omitting a previously used `weight` warns and refits without weights.
#' To keep a calibration unchanged, attach it through [mfrm_workflow()]
#' and skip this step. The G-study selects its own rows. After refitting,
#' rerun [step_mfrm_diagnose()].
#'
#' With `compare_methods`, method aliases resolve before MML settings
#' apply. Comparisons match IDs. `PersonsCompared` and `FairCompared`
#' count finite pairs. `RatersCompared` counts finite locations on a
#' common scale in both fits, including anchored locations. A link based
#' only on an MML population assumption is insufficient. Check
#' `RatersExcluded`, `ComparisonNote`, shared ratings and anchors.
#' `RaterMaxDiff` is missing if none qualify. A within-panel difference
#' may still be estimable with [mfrm_contrasts()].
#' }
#' @param wf A `tidymfrm` workflow object from [mfrm_workflow()].
#' @param model `"RSM"`, `"PCM"` or `"GPCM"`. The alias `"GMFRM"` is stored as `"GPCM"`.
#' @param method Primary estimator. `"MML"` (default) and `"JML"` support
#' all three model families. Use `"CML"` or `"JML_jeffreys"` only
#' with the RSM or PCM.
#' @param step_facet Facet owning category thresholds when `model` is `"PCM"` or `"GPCM"`.
#'   For a GMFRM with common steps on a common rubric, use `"Common"`.
#' @param slope_facet Specify the discrimination facet or facets
#' for a multi-facet GPCM. With one slope facet, omitting `step_facet`
#' also assigns its levels separate threshold ladders. Use
#' `step_facet = "Common"` for shared steps.
#' @param gpcm_mml_identification Optional scale identification for GPCM MML.
#'   Use `"fixed_standard_normal"` when comparing against MML RSM/PCM fits with
#'   a fixed standard-normal population. `NULL` uses the `mfrmr` default.
#' @param slope_reference Reference slope facet constrained to geometric mean 1 when two facets have discrimination parameters.
#' @param slope_type For GPCM, apply discrimination to the full predictor
#'   (`"full_predictor"`) or just to person ability (`"ability_only"`).
#' @param slope_prior_sd Optional log-normal prior SD regularizing GPCM log-slopes.
#' @param occasion Optional rating occasion/wave column name to run dynamic Markov rater drift modeling.
#' @param testlet Optional character vector of length 1 or 2 naming nested random-testlet block column(s) within person for a companion [fit_mfrm_testlet()] audit.
#' @param drift_quad_points Integer quadrature order between `21L` and `201L`
#'   passed to [fit_mfrm_drift()] when `occasion` is supplied (default `81L`).
#' @param person_score With `"auto"` MML reports EAP scores, CML uses
#' WLE and ordinary JML reports joint estimates. For MML choose `"WLE"`
#' to score without the population prior at fixed calibration. When comparing
#' methods with MML, the scoring choice applies to MML. JML reports joint
#' estimates and CML reports WLE. A penalty on the primary JML fit does
#' not apply to an explicitly requested ordinary JML comparison.
#' @param compare_methods Optional character vector of additional estimators
#'   (e.g., `c("MML", "JML_jeffreys", "CML")`) for a sensitivity check.
#'   Rater locations need a common scale in both calibrations.
#' @param population_formula Optional latent-regression formula for `MML`. In mixed-estimator comparisons
#'   the formula, person covariates and population SD apply to the MML fit.
#' @param population_sd Optional positive fixed population SD for RSM/PCM MML. With a formula,
#'   its identifiable mean coefficients are estimated. Without a formula the mean
#'   is zero. The default estimates the mean and SD with centered facets.
#' @param person_data Optional person-level covariate table.
#' @param anchors Optional table of fixed locations as in [fit_mfrm()].
#'   Individual ability anchors require ordinary RSM/PCM JML or MML.
#'   With `occasion`, [fit_mfrm_drift()] receives applied time-invariant,
#'   negatively oriented facet and rater anchors. Person, occasion,
#'   group or positively oriented anchors withhold the drift fit.
#'   Inspect `drift_reason` in the workflow summary.
#' @param weight Optional observation weight column name forwarded to [fit_mfrm()].
#'   The companion drift model requires unit weights on retained rows.
#'   Non-unit weights, population or facet covariates and facet shrinkage
#'   withhold the companion fit. Inspect `summary(wf)$drift_reason`.
#' @param group_anchors Table fixing subset means for facet elements.
#'   Supply `Facet`, `Level`, `Group` and `GroupValue` as in [fit_mfrm()].
#'   Reapply these anchors when refitting. Omitting previously applied group
#'   anchors warns and releases the constraints.
#' @param facet_interactions Optional list of two-way facet interactions,
#'   such as `list(c("Rater", "Criterion"))`.
#' @param step_formula Optional formula for steps that depend on several facets.
#' @param formula Optional right-hand-side facet design as in [fit_mfrm()].
#' @param positive_facets Names of facets where higher locations raise expected scores.
#' @param dummy_facets Names of facets with locations fixed at zero.
#' @param missing_codes Missing-value codes as in [fit_mfrm()]. Declare them
#'   when starting the workflow to include them in the initial design check.
#' @param repeated_ratings Review duplicate person-facet cells (`"review"`).
#'   Use `"independent"` only for separate, conditionally independent ratings.
#' @param on_unmatched_anchor Handling of anchors for absent levels. Choose
#'   `"error"` or `"warn"`.
#' @param noncenter_facet Facet freed from zero-centering when anchors or
#'   covariates set the origin. Defaults to `"Person"`.
#' @param centering_scope Centering for partially anchored facets. Choose
#'   `"auto"`, `"facet"` or `"remainder"` as in [fit_mfrm()].
#' @param facet_shrinkage Shrinkage of facet locations. Choose `"none"`,
#'   `"empirical_bayes"` or `"laplace"` as in [fit_mfrm()].
#' @param spec Named model settings such as `list(model = "PCM",
#'   step_facet = "Criterion", method = "CML")`. Keep the workflow's person,
#'   facet and score columns. Supply rubric bounds here only if the workflow
#'   does not declare them.
#' @param control Named scoring or numerical options, for example
#'   `list(person_score = "WLE", quad_points = 41L)`. Specify each setting
#'   once. Repeating an option directly and inside a list is an error,
#'   even for matching values or explicit `NULL`.
#' @param rating_levels Optional ordered grades as in [fit_mfrm()]. Declare
#'   decimal grades in [mfrm_workflow()] for the initial design check.
#'   Measurement, companion models, diagnostics and bootstrap samples
#'   reuse this rubric.
#' @param step_constraints Optional step-constraint declarations (`data.frame`).
#' @param category_support Optional per-level category support bounds (`data.frame`).
#' @param facet_formulas,facet_data Optional explanatory facet covariate formulas and data.
#' @param quad_points Quadrature points for `MML` (default `31L`).
#' @param mml_integration `"auto"` (MML default), `"fixed"`, or `"adaptive"`. Automatic refinement compares
#'   estimates, predictions, SEs and covariance across orders. This does
#'   not bound integration error or guarantee coverage. See [fit_mfrm()].
#' @param whexact Add the Wilson-Hilferty q/3 term to plug-in ZSTD.
#'   Posterior-integrated ZSTD always includes it. This setting leaves
#'   mean squares, estimates and standard errors unchanged.
#' @param xtreme JML adjustment in weighted total-score units. The default
#'   `0` leaves unanchored extreme totals without finite logit measures
#'   (while cut-score decisions retain verified extremes at strictly interior
#'   cutoffs via monotone dominance and discrete one-sided boundary tail
#'   probability). Specify `control = list(facets_compat = TRUE)` (or
#'   `xtreme = 0.3`) to match the FACETS Xtreme = 0.3 adjustment.
#'   Table comparisons also require matching rows, rubric and scale constraints.
#'   See [fit_mfrm()] for the effect on calibration.
#' @param warn_connectivity If `TRUE` (default), warn before
#'   estimation if disconnected rating subsets or empty interior categories are detected.
#' @param bootstrap Number of conditional parametric bootstrap refits, either
#'   `0L` to skip or a finite integer of at least two. Simulation draws from
#'   fitted response probabilities with person measures fixed and refits
#'   each draw using the same model settings. Check requested and usable
#'   counts by level, `BootstrapStatus` and `bootstrap_reason`. Two usable
#'   refits suffice for a descriptive SD, which can be very unstable.
#'   Exploratory 2.5th and 97.5th percentiles (quantile type 6) require at
#'   least 4000 refits, all usable for that row, and distinct endpoints.
#'   This targets 100 expected draws per tail, about 10 percent relative
#'   Monte Carlo error in the tail frequency. Coverage is not guaranteed.
#'   Fixed locations retain their values with missing SEs, limits and usable
#'   counts. Memory is bounded by batching. Above 64 draws or a million
#'   generated ratings, the sequence for a given seed can differ from
#'   earlier versions.
#' @param rating_records Assignment roster and assumptions as in [fit_mfrm()].
#'   Supply one plan via `expected_design` or `rating_records$plan`.
#'   Remeasurement retains omitted fields of the previous record declaration.
#'   Keep initial and selection flags when reordering a roster. Start a new
#'   workflow to replace a recorded score or quota rule or resolve a conflict.
#'   A new roster must agree with `expected_design`. Companion testlet and drift
#'   models inherit person inference restrictions from the same rating records.
#'   With declared halo, the drift model keeps descriptive estimates and
#'   withholds all standard errors, intervals and flags. The testlet model
#'   retains its separate checks for the specified dependence structure.
#'   A score-dependent observation process that invalidates calibration also
#'   withholds both companion fits. Check `wf$fit$person_intervals$by_person`
#'   for restrictions. Refit older workflows from the original
#'   records before reusing a companion fit separately.
#' @param threads Number of C++ worker threads for `bootstrap` (default `1L`).
#' @return Updated `tidymfrm` workflow with `$fit` and, when requested and
#'   supported, `$testlet`, `$drift`, `$method_comparison` and `$bootstrap`.
#' @seealso [step_mfrm_diagnose()] for screening and
#'   [mfrm_calibration_bundle()] for scoring new performances.
#' @examples
#' ratings <- load_mfrmr_data("example_core")
#' design <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score",
#'                         rating_min = 1, rating_max = 4)
#' # The default model shares step spacings. Check calibration and people separately.
#' shared <- step_mfrm_measure(design)
#' glance(shared)[c("model", "method", "inference_status", "person_interval_status")]
#' head(tidy(shared, "facets")[c("facet", "term", "estimate", "inference_status")])
#'
#' # Start from the same design for one slope and one threshold ladder per rater.
#' wf <- step_mfrm_measure(design, model = "GPCM", method = "MML", slope_facet = "Rater")
#' glance(wf)[c("model_label", "score_method", "converged", "inference_status")]
#' slopes <- tidy(wf, component = "slopes")
#' slopes[c("term", "estimate", "interval_basis", "conf.low", "conf.high")]
#' slopes[c("term", "family_gm", "relative_slope", "scale_constraint")]
#' # Compare ratios within this facet. The intervals above refer to estimate.
#' # Discrimination is positive. The model uses log slopes internally.
#' stopifnot(isTRUE(all.equal(slopes$estimate, exp(slopes$log.estimate))))
#' @export
step_mfrm_measure <- function(wf,
                              model = c("RSM", "PCM", "GPCM"),
                              method = c("MML", "JML", "JML_jeffreys", "CML"),
                              step_facet = NULL,
                              slope_facet = NULL,
                              slope_reference = NULL,
                              slope_type = c("full_predictor", "ability_only"),
                              slope_prior_sd = NULL,
                              occasion = NULL,
                              person_score = c("auto", "EAP", "WLE"),
                              compare_methods = NULL,
                              population_formula = NULL,
                              person_data = NULL,
                              step_constraints = NULL,
                              category_support = NULL,
                              facet_formulas = NULL,
                              facet_data = NULL,
                              quad_points = 31L,
                              mml_integration = c("auto", "fixed", "adaptive"),
                              xtreme = 0,
                              warn_connectivity = TRUE,
                              bootstrap = 0L,
                              threads = 1L,
                              gpcm_mml_identification = NULL,
                              population_sd = NULL,
                              anchors = NULL,
                              whexact = FALSE,
                              drift_quad_points = 81L,
                              weight = NULL,
                              group_anchors = NULL,
                              facet_interactions = NULL,
                              step_formula = NULL,
                              formula = NULL,
                              positive_facets = NULL,
                              dummy_facets = NULL,
                              missing_codes = NULL,
                              repeated_ratings = c("review", "independent"),
                              on_unmatched_anchor = c("error", "warn"),
                              noncenter_facet = "Person",
                              centering_scope = c("auto", "facet", "remainder"),
                              facet_shrinkage = c("none", "empirical_bayes", "laplace"),
                              spec = NULL,
                              control = list(),
                              testlet = NULL,
                              rating_levels = NULL,
                              rating_records = NULL) {
  if (!inherits(wf, "tidymfrm")) stop("`wf` must be a `tidymfrm` object.", call. = FALSE)
  mc_step <- match.call(expand.dots = FALSE)
  supplied_step <- names(as.list(mc_step)[-1L])
  user_spec <- .mfrm_validate_spec_list(spec, "step_mfrm_measure()")
  user_ctrl <- .mfrm_validate_control_list(control, "step_mfrm_measure()")
  sp <- wf$spec
  bounds <- c("rating_min", "rating_max")
  fixed <- c("person", "facets", "score", bounds[!vapply(sp[bounds], is.null, logical(1))])
  .mfrm_check_setting_sources(c(supplied_step, fixed), user_spec, user_ctrl)

  # Bind a nested option to the same local value used by the primary fit,
  # estimator comparisons, companion models, the bootstrap and reporting.
  nested <- c(user_spec, user_ctrl)
  step_names <- names(formals(step_mfrm_measure))
  for (key in intersect(names(nested), step_names))
    assign(key, nested[[key]], envir = environment())
  supplied_step <- union(supplied_step, names(nested))
  if (!is.numeric(bootstrap) || is.complex(bootstrap) || !is.null(dim(bootstrap)) ||
      length(bootstrap) != 1L || !is.finite(bootstrap) ||
      bootstrap != floor(bootstrap) || bootstrap < 0 || bootstrap == 1 ||
      bootstrap > .Machine$integer.max) {
    stop("`bootstrap` must be `0` (to skip) or a finite integer of at least `2`.", call. = FALSE)
  }
  if (!is.numeric(drift_quad_points) || is.complex(drift_quad_points) ||
      !is.null(dim(drift_quad_points)) || length(drift_quad_points) != 1L ||
      !is.finite(drift_quad_points) || drift_quad_points != floor(drift_quad_points) ||
      drift_quad_points < 21L || drift_quad_points > 201L) {
    stop("`drift_quad_points` must be an integer between 21 and 201.", call. = FALSE)
  }
  drift_quad_points <- as.integer(drift_quad_points)
  bootstrap <- as.integer(bootstrap)
  t0 <- proc.time()[[3L]]
  model <- .mfrm_model_code(model)
  estimator_name <- function(x) {
    if (identical(x, "JMLE")) return("JML")
    match.arg(x, c("MML", "JML", "JML_jeffreys", "CML"))
  }
  method <- estimator_name(unname(method[1L]))
  if (length(compare_methods)) {
    compare_methods <- unique(vapply(compare_methods, estimator_name, "", USE.NAMES = FALSE))
  }
  slope_type <- match.arg(slope_type)
  person_score <- match.arg(person_score)
  mml_integration <- match.arg(mml_integration)
  repeated_ratings <- match.arg(repeated_ratings)
  on_unmatched_anchor <- match.arg(on_unmatched_anchor)
  centering_scope <- match.arg(centering_scope)
  facet_shrinkage <- match.arg(facet_shrinkage)
  occ_col <- occasion %||% sp$occasion
  if ((is.null(occ_col) || !nzchar(occ_col)) && !missing(drift_quad_points) && drift_quad_points != 81L) {
    warning("`drift_quad_points` is ignored because `occasion` was not supplied.", call. = FALSE)
  }

  if (!"MML" %in% c(method, compare_methods) &&
      (!is.null(population_formula) || !is.null(person_data) || !is.null(population_sd)))
    stop("Population settings require MML as the primary or a comparison estimator.", call. = FALSE)

  # Only collect explicitly requested settings. Leave method-dependent
  # defaults to fit_mfrm(), in particular FACETS compatibility and quadrature.
  direct <- intersect(supplied_step, step_names)
  model_spec <- user_spec
  spec_keys <- intersect(direct, .mfrm_fit_spec_keys())
  model_spec[spec_keys] <- mget(spec_keys, envir = environment(), inherits = FALSE)
  ctrl_keys <- intersect(direct, .mfrm_fit_control_keys())
  user_ctrl[ctrl_keys] <- mget(ctrl_keys, envir = environment(), inherits = FALSE)
  model_spec$person <- sp$person
  model_spec$score <- sp$score
  model_spec$model <- model
  model_spec$gpcm_mml_identification <- gpcm_mml_identification
  model_spec$rating_min <- sp$rating_min %||% model_spec$rating_min
  model_spec$rating_max <- sp$rating_max %||% model_spec$rating_max
  previous <- wf$fit$encoding
  model_spec$rating_records <- .tidymfrm_measure_records(wf, model_spec$rating_records)
  if (!is.null(missing_codes) && !identical(missing_codes, sp$missing_codes) &&
      (isTRUE(sp$recoded_missing) || any(previous$row_events$Reason %in% "missing_code")))
    stop("Missing codes were already recoded. Start a new workflow from the original ratings to change `missing_codes`.", call. = FALSE)
  model_spec$missing_codes <- missing_codes %||% sp$missing_codes
  if (!is.null(sp$rating_levels)) {
    if (!is.null(model_spec$rating_levels) &&
        !identical(.mfrm_rating_scale(model_spec$rating_levels), sp$rating_levels))
      stop("Rating levels must match the workflow rubric.", call. = FALSE)
    model_spec$rating_levels <- sp$rating_levels
  }
  if (!is.null(model_spec$rating_levels))
    .mfrm_rating_scale(model_spec$rating_levels, model_spec$rating_min, model_spec$rating_max)
  if (is.null(formula)) {
    model_spec$facets <- sp$facets
  } else if (!is.null(facet_interactions)) {
    stop("Specify facet interactions once, via `formula` or `facet_interactions`.", call. = FALSE)
  }
  measurement_data <- wf$data
  fit_with_method <- function(estimator, warn, comparison = FALSE) {
    spec_est <- model_spec
    spec_est$method <- estimator
    ctrl_est <- user_ctrl
    # Comparison labels specify their own penalty. Reusing a primary
    # Jeffreys penalty would fit it twice when the alternative is plain JML.
    if (comparison) ctrl_est$jml_penalty <- NULL
    if (estimator != "MML" && (comparison || "MML" %in% compare_methods))
      ctrl_est$person_score <- "auto"
    ctrl_est$warn_connectivity <- warn
    if (estimator != "MML" && "MML" %in% c(method, compare_methods)) {
      spec_est[c("population_formula", "person_data", "person_id", "population_sd")] <- NULL
      ctrl_est$mml_integration <- "fixed"
    }
    if (estimator != "JML" && "JML" %in% c(method, compare_methods))
      ctrl_est$xtreme <- 0
    fit_mfrm(measurement_data, spec = spec_est, control = ctrl_est, formula = formula, direction = sp[["direction"]])
  }
  if (is.null(weight) && !is.null(wf$fit$encoding$weight_col)) {
    warning("step_mfrm_measure() fits all eligible rows without the previous weight column '",
      wf$fit$encoding$weight_col, "'. Pass `weight = '", wf$fit$encoding$weight_col,
      "'` to retain observation weights, or attach the weighted fit with mfrm_workflow(fit = ...) and skip this step.",
      call. = FALSE)
  }
  prev <- wf$fit$encoding
  if (!is.null(prev) && ((!NROW(anchors) &&
      (any(unlist(prev$anchor_fixed) == 1L) || any(is.finite(prev$person_anchor)))) ||
      (!NROW(group_anchors) && NROW(prev$group_anchors) > 0L) ||
      (is.null(population_formula) && length(all.vars(prev$pop_formula)) > 0L) ||
      (is.null(facet_formulas) && length(prev$explanatory_meta) > 0L))) {
    warning("step_mfrm_measure() starts a new calibration. Previous anchors or covariate formulas were not supplied again. Check the new specification.", call. = FALSE)
  }
  fit <- fit_with_method(method, warn_connectivity)
  method <- fit$method
  if (!is.null(formula)) {
    design <- .mfrm_facet_formula(formula)
    facet_interactions <- design$facet_interactions
    model_spec$dummy_facets <- design$dummy_facets
  }
  wf <- .tidymfrm_bind_design(wf, fit)
  for (key in intersect(bounds, names(model_spec))) wf$spec[[key]] <- model_spec[[key]]
  wf[c("anchor_drift", "drift", "drift_reason", "testlet", "testlet_reason", "testlet_comparison",
       "testlet_comparison_reason", "method_comparison", "diagnostics")] <- list(NULL)
  wf$screen_reason <- wf$screen_migration <- NULL
  wf$spec$model <- model
  wf$spec$method <- method
  wf$spec$step_facet <- step_facet
  wf$spec$slope_facet <- slope_facet
  wf$spec$occasion <- occ_col
  wf$spec$quad_points <- fit$provenance$specification$quad_points %||% quad_points
  testlet_cols <- testlet %||% sp$testlet
  wf$spec$testlet <- testlet_cols
  companion_hold <- if (!is.null(testlet_cols) || !is.null(occ_col)) .tidymfrm_companion_hold(wf$fit)

  if (!is.null(testlet_cols)) {
    if (!is.character(testlet_cols) || length(testlet_cols) < 1L || length(testlet_cols) > 2L ||
        anyNA(testlet_cols) || any(!nzchar(trimws(testlet_cols))) || anyDuplicated(testlet_cols)) {
      stop("`testlet` must name 1 or 2 distinct block column(s) in `data`.", call. = FALSE)
    }
    testlet_cols <- trimws(testlet_cols)
    wf$spec$testlet <- testlet_cols
    miss_t <- setdiff(testlet_cols, names(wf$data))
    if (length(miss_t) > 0L) {
      stop("`testlet` column(s) not found in `data`: ", paste(miss_t, collapse = ", "), ".", call. = FALSE)
    }
    if (any(testlet_cols %in% c(sp$person, sp$score))) {
      stop("`testlet` columns must be distinct from `person` and `score`.", call. = FALSE)
    }
    enc_t <- fit$encoding
    has_res_sup <- any(enc_t$step_cat_min > 0L) || any(enc_t$step_cat_max < enc_t$n_cat - 1L)
    anc_app_t <- enc_t$anchor_application$individual
    has_person_anc_t <- any(is.finite(enc_t$person_anchor))
    incompat <- c(
      if (!is.null(step_constraints) || !is.null(step_formula) || has_res_sup) "custom step_constraints, step_formula, or restricted category_support",
      if (length(model_spec$dummy_facets) > 0L) "dummy_facets",
      if (!is.null(facet_formulas)) "facet_formulas",
      if (!is.null(population_formula)) "population_formula covariates",
      if (identical(enc_t$interaction_policy, "regularized") && length(enc_t$interaction_meta) > 0L) "interaction_policy = 'regularized'",
      if (!identical(facet_shrinkage, "none")) "facet_shrinkage",
      if (!is.null(slope_prior_sd)) "slope_prior_sd",
      if (has_person_anc_t) "individual person anchors"
    )
    if (length(companion_hold)) {
      wf$testlet_reason <- companion_hold
      warning("Random testlet: ", companion_hold, call. = FALSE)
    } else if (length(incompat) > 0L) {
      wf["testlet_reason"] <- list(paste0(
        "Companion random-testlet audit is withheld when incompatible option(s) are active: ",
        paste(incompat, collapse = ", "), "."
      ))
      warning("Random testlet: ", wf[["testlet_reason"]], call. = FALSE)
    } else {
      t_anc <- if (is.data.frame(anc_app_t) && nrow(anc_app_t) > 0L && any(anc_app_t$Status == "applied")) {
        sub_a <- anc_app_t[anc_app_t$Status == "applied" & anc_app_t$Facet %in% sp$facets,
                           c("Facet", "Level", "Anchor"), drop = FALSE]
        if (nrow(sub_a)) sub_a else NULL
      } else NULL
      t_int_policy <- if (identical(enc_t$interaction_policy, "observed_cells")) "observed_cells" else "strict"
      t_pos <- enc_t$base_facets[enc_t$facet_signs[seq_along(enc_t$base_facets)] > 0]
      t_pos <- if (length(t_pos)) t_pos else NULL
      t_data <- .tidymfrm_input(wf$data, sp$person, unique(c(sp$facets, testlet_cols)),
                                sp$score, weight, fit$rating_levels)$data
      already_nb <- fit$boundary_audit$near_boundary
      already_nb_ids <- if (is.data.frame(already_nb) && nrow(already_nb) > 0L) {
        paste0(already_nb$Facet, ":", already_nb$Level)
      } else character(0)
      t_fit <- tryCatch(
        withCallingHandlers(
          fit_mfrm_testlet(
            data = t_data,
            person = sp$person,
            testlet = testlet_cols,
            facets = sp$facets,
            score = sp$score,
            model = model,
            step_facet = enc_t$step_facet,
            slope_facet = if (identical(model, "GPCM")) enc_t$slope_facets else NULL,
            slope_type = slope_type,
            rating_levels = fit$rating_levels,
            rating_min = if (is.null(fit$rating_levels)) fit$rating_min,
            rating_max = if (is.null(fit$rating_levels)) fit$rating_max,
            anchors = t_anc,
            group_anchors = if (NROW(group_anchors) > 0L) group_anchors else NULL,
            facet_interactions = facet_interactions,
            interaction_policy = t_int_policy,
            positive_facets = t_pos,
            weight = weight,
            quad_points = min(as.integer(wf$spec$quad_points), 31L),
            missing = "omit",
            on_unmatched_anchor = on_unmatched_anchor,
            repeated_ratings = repeated_ratings
          ),
          warning = function(w) {
            msg <- conditionMessage(w)
            if (length(already_nb_ids) > 0L &&
                grepl("^Near-boundary extreme score concentration detected for ", msg)) {
              body <- sub("^Near-boundary extreme score concentration detected for (.*?)\\. Although not fully separated.*$", "\\1", msg)
              parts <- strsplit(body, ", ", fixed = TRUE)[[1L]]
              ids <- sub(" \\([0-9]+/[0-9]+ (minimum|maximum)\\)$", "", parts)
              if (length(ids) > 0L && all(ids %in% already_nb_ids)) {
                invokeRestart("muffleWarning")
              }
            }
          }
        ),
        error = identity
      )
      if (inherits(t_fit, "error")) {
        wf["testlet_reason"] <- list(conditionMessage(t_fit))
        warning("Random testlet unavailable: ", wf[["testlet_reason"]], call. = FALSE)
      } else {
        wf$testlet <- .tidymfrm_companion_records(t_fit, fit, fitted = TRUE)
        wf <- .tidymfrm_testlet_comparison(wf)
        if (!is.null(wf$testlet_comparison_reason))
          warning("Random testlet comparison unavailable: ", wf$testlet_comparison_reason, call. = FALSE)
      }
    }
  }

  if (!is.null(occ_col) && nzchar(occ_col)) {
    if (!occ_col %in% names(wf$data)) {
      stop("`occasion` column '", occ_col, "' not found in `data`.", call. = FALSE)
    }
    enc_fit <- fit$encoding
    has_restricted_support <- any(enc_fit$step_cat_min > 0L) ||
      any(enc_fit$step_cat_max < enc_fit$n_cat - 1L)
    non_rater_steps <- identical(enc_fit$model_code, 1L) && !identical(enc_fit$step_facet, sp$rater_facet)
    other_f <- setdiff(sp$facets, c(sp$rater_facet, occ_col))
    drift_allowed_facets <- c(sp$rater_facet, other_f)
    anc_app <- enc_fit$anchor_application$individual
    has_app_anc <- is.data.frame(anc_app) && nrow(anc_app) > 0L && any(anc_app$Status == "applied")
    anc_applied <- if (has_app_anc) anc_app[anc_app$Status == "applied", , drop = FALSE] else NULL
    bad_anc_facets <- if (!is.null(anc_applied)) setdiff(unique(anc_applied$Facet), drift_allowed_facets) else character(0)
    pos_f <- enc_fit$base_facets[enc_fit$facet_signs[seq_along(enc_fit$base_facets)] > 0]
    sign_conflict <- !is.null(anc_applied) && any(anc_applied$Facet %in% intersect(pos_f, drift_allowed_facets))
    unsupported <- companion_hold %||% .tidymfrm_drift_unsupported(fit)
    if (length(unsupported)) {
      wf["drift_reason"] <- list(unsupported)
      warning("Dynamic drift: ", unsupported, call. = FALSE)
    } else if (NROW(group_anchors) > 0L) {
      wf["drift_reason"] <- list("The dynamic drift estimator cannot apply the measurement calibration's group anchors.")
      warning("Dynamic drift: ", wf[["drift_reason"]], call. = FALSE)
    } else if (length(bad_anc_facets) > 0L) {
      wf["drift_reason"] <- list(sprintf(
        "The dynamic drift estimator cannot apply anchor(s) on %s; only time-invariant facets and '%s' (Wave-1 baseline) are supported.",
        paste(bad_anc_facets, collapse = ", "), sp$rater_facet
      ))
      warning("Dynamic drift: ", wf[["drift_reason"]], call. = FALSE)
    } else if (sign_conflict) {
      wf["drift_reason"] <- list(
        "The dynamic drift estimator cannot apply anchors on positively oriented facets."
      )
      warning("Dynamic drift: ", wf[["drift_reason"]], call. = FALSE)
    } else if (!is.null(step_constraints) || !is.null(step_formula) || has_restricted_support) {
      wf["drift"] <- list(NULL)
      wf["drift_reason"] <- list(
        "Dynamic drift modeling is withheld when custom `step_constraints`, `step_formula`, or restricted `category_support` bounds are active."
      )
      warning("Dynamic drift: ", wf[["drift_reason"]], call. = FALSE)
    } else if (length(facet_interactions) > 0L || length(enc_fit$interaction_meta) > 0L || length(model_spec$dummy_facets) > 0L) {
      wf["drift"] <- list(NULL)
      wf["drift_reason"] <- list(
        "Dynamic drift modeling is withheld when facet interactions or dummy facets are active."
      )
      warning("Dynamic drift: ", wf[["drift_reason"]], call. = FALSE)
    } else if (identical(model, "PCM") && non_rater_steps) {
      wf["drift"] <- list(NULL)
      wf["drift_reason"] <- list(sprintf(
        "Dynamic drift modeling is withheld because `fit_mfrm_drift()` supports shared ('RSM') or rater-specific ('%s') step thresholds, whereas the measurement PCM uses '%s'-specific thresholds.",
        sp$rater_facet, enc_fit$step_facet
      ))
      warning("Dynamic drift: ", wf[["drift_reason"]], call. = FALSE)
    } else {
      drift_anchors <- if (!is.null(anc_applied) && nrow(anc_applied) > 0L) {
        anc_applied[, c("Facet", "Level", "Anchor"), drop = FALSE]
      } else {
        NULL
      }
      drift_model <- if (identical(enc_fit$model_code, 0L)) "RSM" else "PCM"
      drift_person_sd <- if (!is.null(population_sd)) as.numeric(population_sd) else NULL
      wf$spec$drift_quad_points <- drift_quad_points
      already_nb_d <- fit$boundary_audit$near_boundary
      already_nb_d_ids <- if (is.data.frame(already_nb_d) && nrow(already_nb_d) > 0L) {
        paste0(already_nb_d$Facet, ":", already_nb_d$Level)
      } else character(0)
      wf[["drift"]] <- withCallingHandlers(
        fit_mfrm_drift(
          data = .tidymfrm_retained_ratings(wf),
          person = sp$person,
          rater = sp$rater_facet,
          time = occ_col,
          score = sp$score,
          facets = other_f,
          score_levels = if (is.null(fit$rating_levels)) seq.int(fit$rating_min, fit$rating_max),
          rating_levels = fit$rating_levels,
          model = drift_model,
          person_mean = NULL,
          person_sd = drift_person_sd,
          quad_points = drift_quad_points,
          missing = "omit",
          anchors = drift_anchors
        ),
        warning = function(w) {
          msg <- conditionMessage(w)
          if (length(already_nb_d_ids) > 0L &&
              grepl("^Near-boundary extreme score concentration detected for ", msg)) {
            body <- sub("^Near-boundary extreme score concentration detected for (.*?)\\. Although not fully separated.*$", "\\1", msg)
            parts <- strsplit(body, ", ", fixed = TRUE)[[1L]]
            ids <- sub(" \\([0-9]+/[0-9]+ (minimum|maximum)\\)$", "", parts)
            if (length(ids) > 0L && all(ids %in% already_nb_d_ids)) {
              invokeRestart("muffleWarning")
            }
          }
        }
      )
      wf$drift <- .tidymfrm_companion_records(wf$drift, fit)
      if (identical(model, "GPCM")) {
        sl_lbl <- paste(enc_fit$slope_facets, collapse = "/")
        wf["drift_reason"] <- list(if (non_rater_steps) {
          sprintf(
            "Companion Markov drift audit uses unit-slope PCM with '%s'-specific step thresholds (measurement GMFRM uses '%s'-specific thresholds and '%s' discrimination).",
            sp$rater_facet, enc_fit$step_facet, sl_lbl
          )
        } else {
          sprintf(
            "Companion Markov drift audit uses unit-slope %s (measurement GMFRM estimates '%s' discrimination).",
            drift_model, sl_lbl
          )
        })
        warning("Dynamic drift: ", wf[["drift_reason"]], call. = FALSE)
      }
    }
  }

  if (!is.null(compare_methods) && length(compare_methods) > 0L) {
    all_m <- unique(c(method, compare_methods))
    cmp_rows <- list()
    primary <- .mfrm_fair_person_output(fit)
    rater_locations <- function(x) {
      rows <- x$facets[x$facets$Facet == sp$rater_facet, , drop = FALSE]
      .mfrm_report_facet_locations(x, rows, comparison = TRUE)
    }
    rf0 <- rater_locations(fit)
    for (m in all_m) {
      fm <- if (identical(m, method)) {
        fit
      } else {
        fit_with_method(m, FALSE, comparison = TRUE)
      }
      persons <- .mfrm_fair_person_output(fm)[match(primary$Person, fm$person$Person), , drop = FALSE]
      ok_p <- is.finite(primary$Estimate) & is.finite(persons$Estimate)
      ok_f <- is.finite(primary$FairM) & is.finite(persons$FairM)
      rfm <- if (identical(m, method)) rf0 else rater_locations(fm)
      delta <- rf0$Estimate - rfm$Estimate[match(rf0$Level, rfm$Level)]
      ok_r <- is.finite(delta)
      missing_scores <- c(if (!any(ok_p)) "persons", if (!any(ok_f)) "fair scores")
      notes <- c(
        if (length(missing_scores)) paste("No shared finite estimates for", paste(missing_scores, collapse = ", ")),
        if (any(!ok_r)) "Rater locations without a common identified scale were excluded. Check shared ratings, anchors and population assumptions."
      )
      cmp_rows[[length(cmp_rows) + 1L]] <- data.frame(
        Method = fm$method,
        ScoreMethod = .mfrm_person_scoring_label(fm),
        Converged = fm$converged,
        InferenceStatus = .mfrm_workflow_overview(fm)$readiness$status,
        PopulationFormula = if (m == "MML" && !is.null(fm$encoding$pop_formula))
          deparse1(fm$encoding$pop_formula) else NA_character_,
        FixedSD = if (m == "MML" && (fm$encoding$pop_mode == 0L || isTRUE(fm$encoding$fix_pop_sd)))
          fm$population$sigma else NA_real_,
        ComparisonNote = if (length(notes)) paste(notes, collapse = ". ") else NA_character_,
        PersonsTotal = nrow(fit$person),
        PersonsCompared = sum(ok_p),
        FairCompared = sum(ok_f),
        RatersCompared = sum(ok_r),
        RatersExcluded = sum(!ok_r),
        Quadrature = if (m == "MML") fm$quadrature_check$selected_order %||% fm$control$quad_points else NA_integer_,
        Xtreme = if (m == "JML") fm$control$xtreme else NA_real_,
        PersonCor = if (sum(ok_p) >= 2L) stats::cor(primary$Estimate[ok_p], persons$Estimate[ok_p]) else NA_real_,
        PersonMAD = if (any(ok_p)) stats::median(abs(primary$Estimate[ok_p] - persons$Estimate[ok_p])) else NA_real_,
        FairM_MaxDiff = if (any(ok_f)) max(abs(primary$FairM[ok_f] - persons$FairM[ok_f])) else NA_real_,
        RaterMaxDiff = if (any(ok_r)) max(abs(delta[ok_r])) else NA_real_,
        ElapsedSec = fm$elapsed_sec,
        stringsAsFactors = FALSE
      )
    }
    wf$method_comparison <- tibble::as_tibble(do.call(rbind, cmp_rows))
  }

  wf["bootstrap"] <- list(NULL)
  wf$bootstrap_reason <- NULL
  if (is.numeric(bootstrap) && bootstrap >= 2L) {
    B <- as.integer(bootstrap)[1L]
    readiness <- .mfrm_test_readiness(fit, .mfrm_workflow_overview(fit)$readiness)
    if (!isTRUE(readiness$ready)) {
      wf$bootstrap_reason <- paste("The source calibration requires review:",
                                   paste(readiness$reason_codes, collapse = ", "))
    } else if (!is.null(step_formula)) {
      wf$bootstrap_reason <- "Bootstrap refitting does not support `step_formula` directly; express constraints via `step_constraints`."
    } else {
      probs <- stats::fitted(fit, type = "probs")
      if (any(!is.finite(probs)) || any(probs < 0) || any(rowSums(probs) <= 0)) {
        wf$bootstrap_reason <- "Some retained ratings have unavailable fitted category probabilities."
      } else {
        enc_fit <- fit$encoding
        ctrl_fit <- fit$control
        boot_interactions <- if (!is.null(facet_interactions)) {
          facet_interactions
        } else if (length(enc_fit$interaction_meta) > 0L) {
          lapply(enc_fit$interaction_meta, function(m) c(m$facet_a, m$facet_b))
        } else {
          NULL
        }
        boot_int_policy <- enc_fit$interaction_policy %||% model_spec$interaction_policy %||% "strict"
        boot_int_prior_sd <- if (identical(boot_int_policy, "regularized") &&
                                 is.finite(ctrl_fit$interaction_l2_pen %||% 0) &&
                                 (ctrl_fit$interaction_l2_pen %||% 0) > 0) {
          1.0 / sqrt(ctrl_fit$interaction_l2_pen)
        } else {
          user_ctrl$interaction_prior_sd
        }
        boot_noncenter <- model_spec$noncenter_facet %||% noncenter_facet
        boot_positive <- model_spec$positive_facets %||% positive_facets
        boot_dummy <- model_spec$dummy_facets %||% dummy_facets
        boot_centering <- model_spec$centering_scope %||% centering_scope
        boot_unmatched <- model_spec$on_unmatched_anchor %||% on_unmatched_anchor
        boot_repeated <- model_spec$repeated_ratings %||% repeated_ratings
        boot_missing <- model_spec$missing_codes %||% missing_codes
        boot_shrinkage <- user_ctrl$facet_shrinkage %||% facet_shrinkage
        boot_facet_prior_sd <- user_ctrl$facet_prior_sd
        boot_slope_prior_sd <- user_ctrl$slope_prior_sd %||% slope_prior_sd
        boot_quad <- ctrl_fit$quad_points %||% quad_points
        boot_mml_int <- if (method == "MML") {
          if (isTRUE(ctrl_fit$adaptive_quad)) "adaptive" else "fixed"
        } else {
          "fixed"
        }
        cats <- .mfrm_rating_values(enc_fit)
        # Bound the memory held by full fit objects. Draw every requested
        # replicate once, without restarting the RNG or replacing failures.
        ratings <- .tidymfrm_retained_ratings(wf)
        n_levels <- nrow(fit$facets)
        block <- function(size) {
          sampled <- vapply(seq_len(nrow(probs)), function(i) {
            sample(cats, size = size, replace = TRUE, prob = probs[i, ])
          }, numeric(size))
          smat <- t(matrix(sampled, nrow = size))
          bfits <- mfrm_batch_fit(
            ratings, person = sp$person, facets = sp$facets, score = sp$score,
            score_matrix = smat, model = model, method = method, step_facet = step_facet,
            anchors = anchors, group_anchors = group_anchors,
            weight = weight,
            slope_facet = slope_facet, slope_reference = model_spec$slope_reference %||% slope_reference,
            slope_type = model_spec$slope_type %||% slope_type,
            gpcm_mml_identification = enc_fit$gpcm_mml_identification,
            gpcm_scale_unit = enc_fit$gpcm_scale_unit %||% "auto",
            rating_levels = fit$rating_levels,
            rating_min = if (is.null(fit$rating_levels)) fit$rating_min,
            rating_max = if (is.null(fit$rating_levels)) fit$rating_max,
            person_score = if (method == "MML") person_score else "auto",
            population_formula = if (method == "MML") population_formula,
            person_data = if (method == "MML") person_data, population_sd = if (method == "MML") population_sd,
            person_id = if (method == "MML") model_spec$person_id,
            step_constraints = step_constraints, category_support = category_support,
            facet_formulas = facet_formulas, facet_data = facet_data,
            facet_interactions = boot_interactions,
            interaction_policy = boot_int_policy,
            interaction_prior_sd = boot_int_prior_sd,
            positive_facets = boot_positive,
            dummy_facets = boot_dummy,
            noncenter_facet = boot_noncenter,
            centering_scope = boot_centering,
            on_unmatched_anchor = boot_unmatched,
            repeated_ratings = boot_repeated,
            missing_codes = boot_missing,
            facet_shrinkage = boot_shrinkage,
            facet_prior_sd = boot_facet_prior_sd,
            slope_prior_sd = boot_slope_prior_sd,
            quad_points = boot_quad, mml_integration = boot_mml_int,
            xtreme = if (identical(method, "JML")) ctrl_fit$xtreme %||% xtreme else 0.0,
            whexact = isTRUE(ctrl_fit$whexact),
            facets_compat = isTRUE(ctrl_fit$facets_compat),
            maxit = fit$provenance$specification$maxit,
            reltol = fit$provenance$specification$reltol,
            threads = threads
          )
          vapply(bfits, function(bf) {
            if (!isTRUE(bf$converged) || !isTRUE(bf$readiness$ready))
              return(rep(NA_real_, n_levels))
            if (!identical(bf$facets$Facet, fit$facets$Facet) ||
                !identical(bf$facets$Level, fit$facets$Level))
              stop("Bootstrap refits must preserve the original facet levels.", call. = FALSE)
            bf$facets$Estimate
          }, numeric(n_levels))
        }
        size <- max(1L, min(64L, floor(1e6 / nrow(probs))))
        estimates <- matrix(NA_real_, n_levels, B)
        for (first in seq.int(1L, B, by = size)) {
          k <- min(size, B - first + 1L)
          estimates[, first - 1L + seq_len(k)] <- block(k)
        }
        fixed <- .mfrm_fixed_facet_rows(fit$encoding, fit$facets)
        limits <- lapply(seq_len(n_levels), function(i)
          .mfrm_boot_limits(estimates[i, ], B, fixed[i]))
        wf$bootstrap <- tibble::tibble(
          Facet = fit$facets$Facet,
          Level = fit$facets$Level,
          Fixed = fixed,
          Estimate = fit$facets$Estimate,
          ModelSE = replace(fit$facets$ModelSE, fixed, NA_real_),
          BootstrapSE = vapply(limits, function(x) x$se, 0),
          BootLower95 = vapply(limits, function(x) x$lower, 0),
          BootUpper95 = vapply(limits, function(x) x$upper, 0),
          BootstrapRequested = B,
          BootstrapAvailable = vapply(limits, function(x) x$n, 0L),
          BootstrapStatus = vapply(limits, function(x) x$status, "")
        )
        wf$bootstrap_reason <- .mfrm_boot_note(wf$bootstrap$BootstrapStatus)
      }
    }
  }

  wf$elapsed_sec <- wf$elapsed_sec + (proc.time()[[3L]] - t0)
  wf
}

#' Compare rating plans for rank ordering and absolute decisions
#'
#' Use the scores in a [mfrm_workflow()] object to estimate how much
#' variation comes from each source. Read `tidy(wf, "d_study")` for
#' the projected reliability of each candidate plan. Use `G` when
#' relative standing matters and `Phi` when the actual score matters.
#' This step needs observed ratings and can run before calibration.
#' @param wf A `tidymfrm` workflow object.
#' @param g_facets Optional facet vector for G-Study (defaults to all facets in `wf`).
#'   Supply a subset explicitly if the workflow has more than four facets.
#' @param nesting Optional named character vector `c(Child = "Parent")` declaring nested facets.
#' @param g_scores Optional character vector of score columns for multivariate G-Study.
#' @param g_weights Composite weights for `g_scores`, separate from measurement
#' row weights. The weights apply as supplied. For two scores, `c(.5, .5)`
#' forms an average. See `mfrm_g_study()` for estimator-specific restrictions.
#' @param g_facet_roles Named fixed and random roles for the observed-score
#'   G-study only. See [mfrm_g_study()]. With `g_method = "auto"` or `"reml"`,
#'   fixed facets allow missing, unbalanced, nested, or replicated designs.
#'   Moment-based methods (`"urgenova"`, `"anova"`, `"minque0"`) require complete crossing.
#' @param g_fixed_weights Optional named list of level weights for fixed G-study
#'   facets. Each vector must name all its levels and sum to one.
#' @param g_method Choose `"auto"` (default), `"urgenova"`, `"reml"`,
#'   `"anova"` or `"minque0"`. Automatic selection uses `"reml"`
#'   for fixed facets with missing, unbalanced, nested or replicated
#'   ratings and `"urgenova"` otherwise.
#' @param d_interval For REML count grids, choose `"none"` (point projections),
#'   `"mls"` (approximate individual intervals), or `"mean_square_region"`
#'   (conservative simultaneous intervals). See [mfrm_d_study()] for assumptions.
#' @param d_level Confidence level for the D-study intervals, strictly between zero and one.
#' @param d_study_grid Optional candidate design grid `data.frame`.
#' @param target_g Target generalizability coefficient \eqn{G} (default `0.80`).
#' @param g_data Optional separate table for G-Study scores and facets.
#' @param target_phi Target dependability index \eqn{\Phi}{Phi} (default `0.80`).
#' @details
#' \subsection{Choosing plans}{
#' The G-study estimates variance components in squared score units
#' for the specified facet roles, nesting and scores. The D-study
#' projects dimensionless coefficients for alternative counts under
#' those same assumptions. Record the grid, estimator and input rows.
#' A plan that clears a point target still needs independent evaluation.
#' Check `FacetSampling` for what can vary, then `TotalRatingsPerPerson`
#' against the budget. Four randomly sampled criteria can change across
#' assessments. To require the same four criteria, declare them fixed in
#' `g_facet_roles` and put only random facets in the grid.
#' `SelectionRule` screens point projections within the supplied grid.
#' An omitted count may also satisfy the target.
#' `MeetsTargetG` and `MeetsTargetPhi` compare unrounded projections with
#' `TargetG` and `TargetPhi`. Unavailable projections have missing flags.
#' `MeetsG80` and `MeetsPhi80` retain the fixed 0.80 benchmark.
#' }
#' \subsection{Checking rows and identifiability}{
#'   A connected rating design can support calibration while failing to
#'   identify separate G-Study variance components. Keep the calibrated workflow
#'   in a named object before running this step. If planning fails, use that
#'   object with [step_mfrm_diagnose()] and [render_mfrm_report()] to review the
#'   ratings while you check the assignment and nesting assumptions.
#'   Measurement missing codes apply to the model columns in the workflow.
#'   Prepare additional scores and any separate `g_data` before this step.
#'   Zero or missing measurement weights do not exclude otherwise complete
#'   scores from the G-study. Supply retained ratings as `g_data` to match rows.
#'   The G-Study uses rows complete for its selected identifiers and scores.
#'   The report gives the number of rows included and omitted.
#'   A known halo effect, informative loss or selective assignment can
#'   invalidate a projection from those ratings. Inspect the workflow field
#'   gtheory_reason. For score-dependent loss, supply the full roster with
#'   recovered original grades in `g_data`. The original score column must
#'   contain valid grades under the declared rubric, without missing codes.
#'   Match each retained grade by person and all facet IDs. Reordering
#'   whole rows is safe. Changing a known grade withholds the projection
#'   (`recovered_grade_mismatch`). For intentional corrections, start a
#'   new measurement with the corrected records. Complete workflow scores
#'   remain eligible for this check even with zero measurement weights.
#'   The workflow retains the assignment and score columns needed to repeat
#'   this check before averaging fixed levels. A separate pilot must have distinct
#'   person identifiers and independently justified sampling assumptions.
#'   Read `summary(wf)$g_study_provenance` to check which version and estimator
#'   produced the variance components, independently of any Rasch calibration.
#' }
#' @seealso [mfrm_g_study()] for estimator assumptions and [mfrm_d_study()]
#'   for projections and uncertainty under a different rating plan.
#' @return Updated `tidymfrm` workflow with `$gtheory`. Its
#'   `recommended_for_g` and `recommended_for_phi` minimize ratings per
#'   person among evaluated plans meeting each target separately.
#'   Ties favor the higher coefficient. Empty results mean no candidate met
#'   that target. These comparisons use point projections. For ANOVA and
#'   MINQUE(0), recommendations refer to the first composite (equal weights
#'   by default). Inspect all scores and composites in the D-study table.
#' @examples
#' ratings <- load_mfrmr_data("example_core")
#' # Hold the number of sampled criteria at four and vary the number of raters.
#' grid <- data.frame(Rater = c(1, 2, 4), Criterion = 4)
#' wf <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score") |>
#'   step_mfrm_gtheory(d_study_grid = grid, target_g = .80, target_phi = .75)
#' summary(wf)$g_study_provenance
#' tidy(wf, "g_study")[c("Component", "Estimate", "interval_status")]
#' # Compare the observed design with projections using fewer raters.
#' glance(wf$gtheory)[c("method_code", "G", "Phi")]
#' plans <- tidy(wf, "d_study")
#' plans$WithinEightRows <- plans$TotalRatingsPerPerson <= 8
#' plans[c("Rater", "Criterion", "FacetSampling", "TotalRatingsPerPerson", "WithinEightRows")]
#' plans[c("Rater", "G", "TargetG", "MeetsTargetG", "Phi", "TargetPhi",
#'         "MeetsTargetPhi", "MeetsPhi80")]
#' # Four raters exceed eight rows. The grid omitted three raters.
#' # With this budget, no listed point projection reaches Phi = .80.
#' stopifnot(!any(plans$WithinEightRows & plans$MeetsPhi80))
#' # Two raters reach the chosen Phi target of .75 but fall short of .80.
#' two <- which(plans$Rater == 2)
#' stopifnot(length(two) == 1L, plans$MeetsTargetPhi[two], !plans$MeetsPhi80[two])
#' # A declaration about these ratings also applies to an earlier projection.
#' held <- step_mfrm_measure(wf, rating_records = list(dependence = "halo"))
#' held$gtheory_reason
#' stopifnot(is.null(held$gtheory))
#' @export
step_mfrm_gtheory <- function(wf,
                              g_facets = NULL,
                              nesting = NULL,
                              g_scores = NULL,
                              g_weights = NULL,
                              d_study_grid = NULL,
                              target_g = 0.80,
                              target_phi = 0.80,
                              g_data = NULL,
                              g_facet_roles = NULL,
                              g_fixed_weights = NULL,
                              g_method = c("auto", "urgenova", "reml", "anova", "minque0"),
                              d_interval = "none", d_level = 0.95) {
  if (!inherits(wf, "tidymfrm")) stop("`wf` must be a `tidymfrm` object.", call. = FALSE)
  g_method <- match.arg(g_method)
  t0 <- proc.time()[[3L]]
  wf <- .tidymfrm_refresh_design(wf)
  sp <- wf$spec
  use_facets <- g_facets %||% sp$facets
  use_scores <- g_scores %||% sp$score

  design_data <- if (is.data.frame(g_data)) as.data.frame(g_data) else g_data
  if (is.null(design_data)) {
    rows <- if (is.null(wf$fit))
      .mfrm_recode_fit_input(wf$data, sp$person, sp$facets, sp$score, sp$missing_codes) else wf$data
    design_data <- .tidymfrm_input(rows, sp$person, sp$facets, sp$score, NULL, sp$rating_levels)$data
  } else if (is.data.frame(design_data)) {
    ids <- intersect(c(sp$person, use_facets), names(design_data))
    design_data <- .mfrm_normalize_ids(design_data, ids, warn = TRUE)$data
  }
  reason <- .mfrm_planning_hold(wf$fit, design_data, use_scores)
  if (!is.null(reason)) return(.tidymfrm_hold_study(wf, reason))
  resolved_g_method <- if (identical(g_method, "auto")) {
    has_fixed <- !is.null(g_facet_roles) && any(g_facet_roles == "fixed")
    if (has_fixed) {
      req_cols <- unique(c(sp$person, use_facets, use_scores))
      sub_d <- if (all(req_cols %in% names(design_data))) design_data[, req_cols, drop = FALSE] else NULL
      use_reml <- isTRUE(length(nesting) > 0L) || is.null(sub_d) || anyNA(sub_d)
      if (!use_reml) {
        id_cols <- c(sp$person, use_facets)
        n_exp <- prod(vapply(id_cols, function(cc) length(unique(sub_d[[cc]])), integer(1)))
        use_reml <- anyDuplicated(sub_d[, id_cols, drop = FALSE]) > 0L || nrow(sub_d) != n_exp
      }
      if (use_reml) "reml" else "urgenova"
    } else {
      "urgenova"
    }
  } else {
    g_method
  }
  gt <- mfrm_g_study(
    data = design_data,
    scores = use_scores,
    person = sp$person,
    facets = use_facets,
    nesting = nesting,
    weights = g_weights,
    facet_roles = g_facet_roles,
    fixed_weights = g_fixed_weights,
    method = resolved_g_method,
    missing = "omit",
    d_study_grid = d_study_grid,
    target_g = target_g,
    target_phi = target_phi,
    d_interval = d_interval, d_level = d_level
  )
  gt$input_rows <- nrow(g_data %||% wf$data)
  gt$input_source <- if (is.null(g_data)) "ratings" else "supplied G-Study data"
  # A later measurement can add a hold. Keep the original assignment keys
  # and grades if averaging fixed levels or selecting facets removed them.
  if (!is.null(g_data)) {
    cols <- intersect(c(sp$person, sp$facets, use_scores), names(design_data))
    if (!is.null(gt$design$ratings_per_cell) || !all(cols %in% names(gt$data)))
      gt$planning_input <- design_data[cols]
  }
  gt$d_study <- tibble::as_tibble(gt$d_study)
  gt$variance_components <- tibble::as_tibble(gt$variance_components)

  wf$gtheory <- gt
  wf$gtheory_reason <- NULL
  wf$elapsed_sec <- wf$elapsed_sec + (proc.time()[[3L]] - t0)
  wf
}

.mfrm_classify_raters <- function(rf, fit_method_resolved, mnsq_range, zstd_limit,
                                  ready = TRUE, inference_reason = "",
                                  readiness_scope = "strict", local_readiness = NULL) {
  rf <- .mfrm_on_fit_basis(rf, fit_method_resolved)
  readiness_scope <- match.arg(readiness_scope %||% "strict", c("strict", "partial"))
  n <- nrow(rf)
  if (n == 0L) {
    rf$DiagnosticFlag <- character(0)
    rf$RecommendedAction <- character(0)
    rf$LocationScreenStatus <- character(0)
    return(rf)
  }
  use_partial <- identical(readiness_scope, "partial") && !isTRUE(ready) &&
    !is.null(local_readiness) && identical(local_readiness$overall_status, "partial")
  if (!isTRUE(ready) && !use_partial) {
    held <- .mfrm_fit_rules(rf, mnsq_range, zstd_limit, rep(FALSE, n),
                            paste(inference_reason, collapse = " | "))
    rf[names(held)] <- held
    rf$DiagnosticFlag <- rep("Review required", n)
    action <- rep(paste("Defer rater judgments.", .mfrm_review_action(inference_reason, local_readiness = local_readiness)), n)
    if ("ScorePattern" %in% names(rf)) {
      endpoint_hold <- which(!is.na(rf$ScorePattern) & nzchar(rf$ScorePattern))
      if (length(endpoint_hold)) {
        action[endpoint_hold] <- paste(
          rf$ScorePattern[endpoint_hold],
          "across retained rows. Check the original ratings and scoring rubric.",
          action[endpoint_hold]
        )
      }
    }
    rf$RecommendedAction <- action
    rf$LocationScreenStatus <- rep("review_required", n)
    return(rf)
  }
  if (use_partial) {
    lf <- local_readiness$facets
    idx_l <- vapply(seq_len(n), function(i) {
      m <- which(lf$Facet == rf$Facet[i] & lf$Level == rf$Level[i])
      if (length(m)) m[1L] else NA_integer_
    }, integer(1))
    comp_id <- ifelse(is.na(idx_l), 1L, lf$ComponentId[idx_l])
    el_status <- ifelse(is.na(idx_l), "review_required", lf$ElementStatus[idx_l])
    local_ok <- !is.na(idx_l) & lf$LocalReady[idx_l] %in% TRUE
    hold <- ifelse(!is.na(idx_l) & nzchar(lf$Reason[idx_l]), lf$Reason[idx_l], el_status)
    rf$ComponentId <- as.integer(comp_id)
    rf$ElementStatus <- el_status
  } else {
    comp_id <- if ("ComponentId" %in% names(rf)) as.integer(rf$ComponentId) else rep(1L, n)
    el_status <- if ("ElementStatus" %in% names(rf)) rf$ElementStatus else rep("ready", n)
    local_ok <- rep(TRUE, n)
    hold <- ""
  }
  rules <- .mfrm_fit_rules(rf, mnsq_range, zstd_limit, local_ok, hold)
  rf[names(rules)] <- rules
  flag <- rep("Review required", n)
  action <- rep(paste("Defer rater judgment.", .mfrm_review_action(inference_reason, local_readiness = local_readiness)), n)
  loc_status <- rep("review_required", n)
  for (i in which(!local_ok)) {
    if (identical(el_status[i], "boundary_separated")) {
      flag[i] <- "Boundary separated (isolated)"
      action[i] <- "Element is isolated at a score boundary (excluded from panel mean and screening). Verify its raw scores against the rubric."
    } else if (identical(el_status[i], "unobserved")) {
      flag[i] <- "Unobserved"
      action[i] <- "No positive-weight ratings were retained for this rater."
    } else if (identical(el_status[i], "fixed_by_design")) {
      flag[i] <- "Fixed by design"
      action[i] <- "Rater severity is fixed by an anchor constraint."
    }
  }
  for (cid in unique(comp_id[local_ok])) {
    idx_c <- which(local_ok & comp_id == cid)
    locations <- rf$Estimate[idx_c]
    locations <- locations[is.finite(locations)]
    n_finite <- length(locations)
    small_panel <- n_finite <= 5L
    panel_mean <- if (n_finite) mean(locations) else NA_real_
    sev_sd <- if (n_finite >= 2L) stats::sd(locations) else 0.0
    for (i in idx_c) {
      inf_m <- rf$InfitMnSq[i]
      joint <- rf$JointFitFlagged[i]
      deviation <- rf$Estimate[i] - panel_mean
      r_sign <- if ("Sign" %in% names(rf) && is.finite(rf$Sign[i])) rf$Sign[i] else -1.0
      sev_oriented <- if (r_sign > 0) -deviation else deviation
      loc_flag <- if (!is.finite(rf$Estimate[i])) {
        "unavailable"
      } else if (small_panel) {
        "not_applicable_small_panel"
      } else if (is.finite(sev_oriented) && sev_sd > 0 && abs(sev_oriented) > max(1.0, 2.0 * sev_sd)) {
        if (sev_oriented > 0) "flagged_severe" else "flagged_lenient"
      } else {
        "not_flagged"
      }
      loc_status[i] <- loc_flag
      if (!is.finite(inf_m)) {
        flag[i] <- "Infit MnSq unavailable"
        action[i] <- "Rater fit cannot be evaluated because the selected Infit MnSq is unavailable."
      } else if (isTRUE(joint) && inf_m > mnsq_range[2L]) {
        flag[i] <- "Above Upper Fit Bound"
        action[i] <- "Compare the observed scores with their model expectations and check the rating records. High Infit alone does not identify a cause."
      } else if (isTRUE(joint)) {
        flag[i] <- "Below Lower Fit Bound"
        action[i] <- "Inspect category-usage frequencies and paired-criterion residuals; low Infit does not by itself establish central tendency or halo."
      } else if (is.na(joint)) {
        flag[i] <- "Outside MnSq (ZSTD Unavailable)"
        action[i] <- "Infit MnSq lies outside screening bounds while ZSTD is unavailable; inspect unexpected ratings and category usage (joint MnSq + ZSTD screen not evaluable)."
      } else if (!is.finite(deviation)) {
        flag[i] <- "Location unavailable"
        action[i] <- "The location screen requires a finite rater estimate. Check the calibration and rating design."
      } else if (loc_flag %in% c("flagged_severe", "flagged_lenient")) {
        flag[i] <- if (identical(loc_flag, "flagged_severe")) "Markedly Severe" else "Markedly Lenient"
        action[i] <- "Review the difference from the panel mean using shared performances and rubric exemplars."
      } else {
        flag[i] <- if (small_panel) "No fit flag (location N/A)" else "No flag"
        action[i] <- if (small_panel) {
          "No Infit screening flag. Location screen is not applicable with five or fewer finite raters; use mfrm_contrasts() for planned rater comparisons."
        } else {
          "No screening flag. Continue routine review of rubric use."
        }
      }
    }
  }
  if ("ScorePattern" %in% names(rf)) {
    endpoint <- local_ok & flag != "Infit MnSq unavailable" & !is.na(rf$ScorePattern) & nzchar(rf$ScorePattern)
    action[endpoint] <- paste(action[endpoint], "Check the raw score records and rubric use for the observed endpoint concentration.")
    endpoint_hold <- !local_ok & !is.na(rf$ScorePattern) & nzchar(rf$ScorePattern)
    if (any(endpoint_hold)) {
      action[endpoint_hold] <- paste(
        rf$ScorePattern[endpoint_hold],
        "across retained rows. Check the original ratings and scoring rubric.",
        action[endpoint_hold]
      )
    }
  }
  rf$DiagnosticFlag <- flag
  rf$RecommendedAction <- action
  rf$LocationScreenStatus <- loc_status
  rf
}

#' Review rater fit, unexpected ratings and pass decisions
#'
#' Start with a calibrated workflow. Use `tidy(wf, "raters")` to find
#' records for review. A fit flag alone cannot establish unfairness.
#' If you give a Fair(M) cutoff in rubric points, read `summary(wf)$decisions`.
#' Report `PendingCount` alongside `PassRatePct`, which uses only
#' `DecisionEligible` people as its denominator.
#' @param wf A `tidymfrm` workflow object with a fitted `$fit`.
#' @param mnsq_range Inclusive `Infit MnSq` screening interval (default `c(0.70, 1.30)`).
#' @param zstd_limit Absolute `ZSTD` screening threshold (default `2.0`).
#' @param fit_method The default `"auto"` uses posterior-integrated
#'   `PostInfitMnSq` and `PostInfitZSTD` for MML. For JML and CML, it uses
#'   plug-in `InfitMnSq` and `InfitZSTD`. You can select the basis with
#'   `"posterior"` or `"plugin"`. The primary Infit and Outfit columns in
#'   [tidy()] follow this choice. Compare `fit_basis` before comparing values.
#'   Rater `RealSE` uses plug-in `InfitMnSq`.
#'   For the separate cutoff calculation, MML EAP uses finite posterior
#'   person Infit when available to inflate the Real scale, with plug-in
#'   person Infit as fallback.
#' @param bias_df_method Degrees-of-freedom convention for 2-way pairwise bias
#'   screening. Choose `"facets"` (FACETS RajuSA-Welch) or `"classical"`.
#' @param dff_group Optional person-group column name in `data` for DFF screening.
#'   Inspect person overlap and score frequencies in `summary(wf)$dff_support`,
#'   group counts in `summary(wf)$dff_eligibility` and decisions in
#'   `summary(wf)$dff_screening`. See `summary(wf)$dff_review` for each rater's
#'   primary decision, available group counts and suggested next check.
#'   If no rater qualifies, the workflow warns
#'   and retains the exclusions without a test table.
#' @param dff_min_obs Minimum ratings per group for each rater (default `10L`,
#'   matching [analyze_dff()]). Pass `dff_min_obs = 2L` for the pre-0.4.8
#'   permissive workflow threshold.
#' @param dff_focal Optional focal group label passed to [analyze_dff()].
#' @param dff_reference Optional reference group label passed to [analyze_dff()].
#'   With three or more groups and `dff_focal = NULL`, runs a multi-group
#'   omnibus test across all groups and stores pairwise follow-ups in
#'   `summary(wf)$dff_pairwise` and `tidy(wf, "dff_pairwise")`. Pass both
#'   `dff_reference` and `dff_focal` to restrict the screen to one pair.
#' @param dff_purify If `TRUE`, run sequential scale
#'   purification for `"mml_lrt"` or `"cml_lrt"` DFF tests. Cannot be combined
#'   with `dff_anchor_levels`.
#' @param dff_anchor_levels Optional character vector of rater levels designated
#'   as invariant anchors for free-baseline `"mml_lrt"` or `"cml_lrt"` DFF
#'   tests. Cannot be combined with `dff_purify = TRUE`.
#' @param dff_repeated Use `"screen"` for the usual screening results or
#'   `"withhold"` to suppress inference for the whole comparison if any
#'   person has multiple ratings at a level in the selected groups.
#' @param dff_p_adjust Adjustment for primary DFF tests, passed to \ifelse{latex}{\code{stats::p.adjust()}}{\code{\link[stats:p.adjust]{stats::p.adjust()}}}.
#' @param dff_method DFF estimator when `dff_group` is supplied (`"mml_lrt"`,
#'   `"cml_lrt"`, `"raju_welch"`, `"mh"`, or `"logistic"`).
#' @param min_obs_for_decision Minimum number of positive-weight ratings
#'   required for a person to enter the cut-score decision denominator (default
#'   `2L`). Pass `1L` explicitly to include people rated once. Persons
#'   with fewer ratings are held pending with reason `"insufficient_exposure"`.
#' @param readiness_scope Screening scope when calibration readiness is
#'   `"partial"`. The `"strict"` default holds all rater screens for review.
#'   `"partial"` isolates boundary-separated or unidentified raters and
#'   screens locally ready raters within each connected `ComponentId`.
#' @param cut_scores Optional finite Fair(M) cutoffs. Use `list(fair = 2.5)`
#'   for an explicit cutoff in rubric units. A numeric vector also uses these
#'   units. A logit list is rejected. Exact equality passes. For numerical
#'   ties see the cutoff rules below. The workflow's `direction$decision`
#'   selects the passing side. See [mfrm_workflow()].
#'   The inverse averages expected category scores using each person's retained
#'   rating weights and step-group mix, with mean facet locations and the
#'   geometric reference discrimination used by `mfrmr`. `CutLogit` is `NA` when
#'   mixtures imply different thresholds. `CutLogitMin` and `CutLogitMax` give their range.
#' @details
#' \subsection{Rater screens}{
#'   Inspect `summary(wf)$fit_rules` for the basis, thresholds, flag count
#'   and evaluated and withheld counts. A saved workflow can recover the
#'   basis and limits from its recorded rules. If records are incomplete
#'   or inconsistent, rerun this step with the original settings.
#'   Rater screens and intervals are withheld when calibration is not
#'   numerically ready. Distinguish `Review required` from `No flag`.
#'   A fit flag requires Infit outside the inclusive interval together
#'   with an absolute Infit ZSTD at least as large as the selected limit.
#' Use [augment()] to locate ratings with absolute standardized
#'   residuals of at least 2. The pairwise bias screen uses RajuSA-Welch.
#'   Differential facet functioning (DFF) asks whether severity changes
#'   across groups. For differences in mean ability, see [mfrm_group_contrasts()].
#' }
#' \subsection{Why a fit screen can be unavailable}{
#'   In `summary(wf)$rater_diagnostics`, `JointFitFlagged` applies the joint
#'   rule above. `MnSqFlagged` records Infit or Outfit outside the range,
#'   as in [diagnose_mfrm()]. `JointFitReason` and `MnSqReason` explain
#'   withheld checks. `ScreenFlagged` also takes rater location into account.
#'   A missing Infit MnSq on the selected basis gives `Infit MnSq unavailable`
#'   and excludes that rater from the evaluated and flagged counts.
#'   When MnSq is outside the range and ZSTD is unavailable, the joint
#'   screen is unresolved and also excluded from both counts.
#'   If neither a fit flag nor a fit hold applies, an unavailable rater location
#'   leaves the combined decision unresolved. A high Infit calls for checking
#'   the contributing records. It does not identify the cause.
#' }
#' \subsection{Severity and the number of raters}{
#'   Location flags compare each finite estimate to the unweighted mean
#'   of all finite rater locations, including fixed raters. The absolute
#'   difference must exceed both 1 logit and twice their sample SD.
#'   This descriptive rule cannot flag a location with five or fewer
#'   finite raters. Fit flags and unresolved screens take priority.
#'   `LocationScreenStatus` reports the location screen independently
#'   (`"not_applicable_small_panel"` when five or fewer finite raters are
#'   present, `"unavailable"`, `"flagged_severe"`, `"flagged_lenient"`, or
#'   `"not_flagged"`). With five or fewer finite raters, raters without an Infit
#'   flag are labelled `"No fit flag (location N/A)"`.
#'   For comparison with an external benchmark, specify a contrast.
#'   Rater SDs use the unweighted retained scores. Endpoint counts use the
#'   allowed minimum and maximum for each rating's step group.
#'   Lower-tail flags (`Below Lower Fit Bound`) prompt inspecting category-usage
#'   frequencies and paired-criterion residuals. A flag alone cannot establish
#'   central tendency.
#'   Under `readiness_scope = "partial"`, isolated boundary-separated or
#'   unidentified raters are marked for review while locally ready raters are
#'   screened strictly within their own `ComponentId`.
#'   See [analyze_dff()] for refit restrictions.
#' }
#' \subsection{Comparing with a testlet model}{
#'   With a companion testlet fit, `summary(wf)$testlet_comparison` compares
#'   both EAP scores at the current additive model's common finite logit
#'   cutoffs. The classification table counts persons eligible for all
#'   compared cutoffs with both scores available. The score summary also
#'   describes matched EAPs for persons pending a decision. Inspect
#'   `testlet_comparison_reason` for omissions. Setting `cut_scores = NULL`
#'   removes the classifications and preserves the score comparison.
#' }
#' \subsection{Numerical ties at a cutoff}{
#' In complete single-facet RSM panels with one unweighted rating per
#' level and no anchors, symmetry of the sufficient counts and rubric
#' can establish an exact middle score. This also holds for two centred
#' binary levels with JML, WLE or a fixed zero-centred EAP prior. Other
#' nonzero differences within the larger of machine epsilon to the power
#' 0.75 times the rubric span and eight times machine epsilon times the
#' larger absolute score or cut leave the decision pending
#' (`cut_numerically_unresolved`). This numerical guard does not
#' quantify statistical uncertainty.
#' }
#' \subsection{Cutoff uncertainty and denominators}{
#'   With a lower-passes rule the point comparison includes equality
#'   on the lower side and the probability screen uses the complementary
#'   tail. In testlet comparisons an exact tie enters the lower category.
#'   Up and Down refer to numerical score order. For higher-passes rules
#'   cutoff sensitivity uses conditional MML posterior exceedance
#'   \eqn{P(\theta \ge \theta_c \mid y_p)} for `MML` `EAP` fits and the signed
#'   profile likelihood ratio (or discrete one-sided boundary tail probability
#'   \eqn{\exp(\ell(\theta_c))} for extreme totals) for `WLE`, `CML`, and `JML`
#'   fits, as recorded in `ProbabilityBasis`. It conditions on the fitted
#'   calibration and does not include calibration uncertainty or guarantee
#'   coverage under misspecification.
#'   `CalibrationStatus` concerns the fit. Check `PersonIntervalStatus` and
#'   `PersonIntervalReason` before interpreting precision. A record review
#'   can flag a numerically available result. A hold can leave descriptive
#'   point decisions intact. `Borderline90_ModelSE` counts model screen
#'   values strictly between 0.05 and 0.95, independently of the plotted
#'   Real SE bars. Only the EAP screen is a posterior probability.
#'   `CutLogit` is the common finite inverse of `CutFairM` when it exists.
#'   Otherwise inspect the individual thresholds on the person plot.
#' }
#' \subsection{Who enters the pass rate?}{
#'   `Available_ModelSE`/`Available_RealSE` count persons contributing to each
#'   borderline count. A wholly unavailable count is `NA`, not zero. Cutoffs at
#'   or outside a person's attainable open Fair(M) range have no finite logit
#'   inverse. `DecisionEligible` (aliased as `PassAvailable`) counts persons
#'   eligible for pass/fail classification, including verified unanchored
#'   extreme totals at strictly interior cutoffs via monotone dominance
#'   (subject to `min_obs_for_decision`, default `2L`). `FiniteMeasureCount`
#'   counts finite logit measures. `ModelIntervalCount` counts persons with two
#'   finite 95% model interval endpoints, regardless of cutoff eligibility.
#'   `ExtremeResolved` counts unanchored JML
#'   extremes resolved by monotone dominance, and `ExtremeExcluded` counts
#'   extreme-score persons left pending. Without a finite Fair(M), an unanchored
#'   JML extreme stays pending at or beyond either endpoint of its attainable
#'   range. Thus `DecisionEligible` can vary by cutoff. `TotalPersons` counts the fitted
#'   cohort. `PendingCount` counts members of that cohort with unresolved
#'   decisions, including those with blocked scores or too few ratings.
#'   If the optimizer did not converge, all decisions remain pending.
#'   With `expected_design` or a fitted `rating_records$plan`, `ExpectedPersons` counts the roster,
#'   `ExpectedOnlyPersons` counts people absent from the fitted cohort and
#'   `UnexpectedPersons` counts fitted people outside the roster.
#'   These three counts are missing without a roster. The pass rate always
#'   uses eligible members of the fitted cohort. Review any roster mismatch.
#' }
#' \subsection{Sensitivity to extreme ratings and scoring rules}{
#'   `LowEvidenceExtreme` counts extreme totals with a cutoff probability
#'   strictly between 0.05 and 0.95. A missing cutoff probability can coexist
#'   with an available person interval.
#'   Under MML EAP, `EAP_WLE_Compared` counts people with decisions under
#'   both EAP and Warm WLE. `EAP_WLE_Discordant` counts disagreements among
#'   them and is missing if no decisions can be compared. Distinct tied
#'   maxima leave the WLE decision pending. `ExtremeShrinkageReversal`
#'   compares EAP with the attainable endpoint for an extreme total,
#'   independently of WLE. Check sensitivity with `person_score = "WLE"`
#'   at the same cutoff.
#'   When none qualify, `PassCount` and `PassRatePct` are missing.
#'   A missing standard error alone does not exclude a score from the pass count.
#' }
#' @seealso [diagnose_mfrm()] for individual checks on a fitted model
#'   and [render_mfrm_report()] for rater feedback.
#' @param threads Number of C++ worker threads for split-rater DFF refits (default `1L`).
#' @return Updated `tidymfrm` workflow with `$diagnostics`. Inspect
#'   `summary(wf)$rater_diagnostics` and, if requested, `summary(wf)$decisions`.
#'   The cut sensitivity plot inherits the diagnostic exposure rule.
#' @examples
#' ratings <- load_mfrmr_data("example_core")
#' wf <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score",
#'                     rating_min = 1, rating_max = 4) |>
#'   step_mfrm_measure(model = "RSM", method = "MML") |>
#'   step_mfrm_diagnose(cut_scores = list(fair = c(2.5, 3.0)), min_obs_for_decision = 2L)
#' # A small panel can have fit results even when location screening is unavailable.
#' tidy(wf, "raters")[c("term", "fit_basis", "infit_mnsq", "location_screen", "flag")]
#' # Report the eligible denominator and keep pending decisions separate.
#' decisions <- summary(wf)$decisions
#' decisions[c("CutFairM", "TotalPersons", "DecisionEligible", "PendingCount",
#'             "PassCount", "PassRatePct")]
#' decisions[c("CutFairM", "CutLogit", "ProbabilityBasis", "Available_ModelSE",
#'             "Borderline90_ModelSE")]
#' decisions[c("CalibrationStatus", "PersonIntervalStatus", "PersonIntervalReason")]
#' stopifnot(all(decisions$DecisionEligible + decisions$PendingCount ==
#'               decisions$TotalPersons))
#' @export
step_mfrm_diagnose <- function(wf,
                               mnsq_range = c(0.70, 1.30),
                               zstd_limit = 2.0,
                               bias_df_method = c("facets", "classical"),
                               dff_group = NULL,
                               dff_method = c("mml_lrt", "cml_lrt", "raju_welch", "mh", "logistic"),
                               cut_scores = NULL,
                               threads = 1L,
                               fit_method = c("auto", "posterior", "plugin"),
                               dff_min_obs = 10L,
                               dff_focal = NULL,
                               dff_p_adjust = "holm",
                               dff_repeated = c("screen", "withhold"),
                               dff_reference = NULL,
                               min_obs_for_decision = 2L,
                               readiness_scope = c("strict", "partial"),
                               dff_purify = FALSE,
                               dff_anchor_levels = NULL) {
  if (!inherits(wf, "tidymfrm") || is.null(wf$fit)) {
    stop("Run `step_mfrm_measure()` before `step_mfrm_diagnose()`.", call. = FALSE)
  }
  cut_scores <- .mfrm_cut_input(cut_scores, "fair", notify = TRUE)
  wf <- .tidymfrm_refresh_design(wf)
  t0 <- proc.time()[[3L]]
  mnsq_range <- .mfrm_validate_mnsq_range(mnsq_range)
  zstd_limit <- .mfrm_validate_zstd_limit(zstd_limit, joint = TRUE)
  bias_df_method <- match.arg(bias_df_method)
  dff_method <- match.arg(dff_method)
  dff_repeated <- match.arg(dff_repeated)
  fit_method <- match.arg(fit_method)
  readiness_scope <- match.arg(readiness_scope)
  sp <- wf$spec
  fit <- .mfrm_refresh_steps(wf$fit)
  wf$fit <- fit

  rf <- fit$facets[fit$facets$Facet == sp$rater_facet, , drop = FALSE]
  resolved_fit_method <- .mfrm_resolve_fit_method(rf, fit$method, fit_method)
  rf <- .mfrm_report_facet_locations(fit, rf)
  r_chk <- .mfrm_test_readiness(fit, .mfrm_workflow_overview(fit)$readiness)
  raters_tbl <- tibble::as_tibble(rf)

  obs_res <- .tidymfrm_observation_residuals(wf$data, sp$person, sp$facets, sp$score, fit)
  unexp <- .tidymfrm_unexpected(obs_res)

  bias_res <- NULL
  bias_reason <- NULL
  if (length(sp$facets) >= 2L) {
    bias_attempt <- tryCatch(
      estimate_bias(fit, interaction_facets = "all", df_method = bias_df_method),
      error = identity
    )
    if (inherits(bias_attempt, "error")) bias_reason <- conditionMessage(bias_attempt) else bias_res <- bias_attempt
  }

  dff_obj <- dff_tbl <- NULL
  if (!is.null(dff_group)) {
    dff_obj <- tryCatch(analyze_dff(
      fit = fit,
      facet = sp$rater_facet,
      group = dff_group,
      data = .tidymfrm_retained_ratings(wf),
      method = dff_method,
      df_method = bias_df_method,
      min_obs = dff_min_obs,
      focal = dff_focal,
      reference = dff_reference,
      p_adjust = dff_p_adjust,
      repeated = dff_repeated,
      purify = dff_purify,
      anchor_levels = dff_anchor_levels,
      threads = threads
    ), mfrm_dff_no_eligible = function(e) {
      warning(conditionMessage(e), call. = FALSE)
      e
    })
    if (!is.null(dff_obj$table)) dff_tbl <- tibble::as_tibble(dff_obj$table)
  }

  decisions_tbl <- if (length(cut_scores)) {
    # The refresh below computes the table from the verified fit and roster.
    tibble::tibble(CutFairM = cut_scores)
  } else {
    NULL
  }

  wf$diagnostics <- list(
    readiness = r_chk,
    fit_basis = .tidymfrm_diagnostic_fit_basis(fit),
    fit_method = resolved_fit_method,
    report_statistics = .mfrm_diagnostic_report_statistics(wf),
    raters = raters_tbl,
    observations = obs_res,
    unexpected = unexp,
    bias = bias_res,
    bias_reason = bias_reason,
    dff = dff_tbl,
    dff_pairwise = if (!is.null(dff_obj$pairwise)) tibble::as_tibble(dff_obj$pairwise) else NULL,
    dff_group_estimates = if (!is.null(dff_obj$group_estimates)) tibble::as_tibble(dff_obj$group_estimates) else NULL,
    dff_row_usage = dff_obj$row_usage,
    dff_eligibility = dff_obj$eligibility,
    dff_support = dff_obj[["support"]],
    dff_settings = dff_obj[intersect(names(dff_obj),
      c("method", "facet", "group", "reference", "focal", "p_adjust", "strata_counts", "sign_note", "facet_sign", "repeated",
        "logistic_audit", "mh_matching", "mh_persons", "design", "groups", "purification", "anchor_levels"))],
    split_dff_audited = .mfrm_split_audited(dff_obj),
    decisions = decisions_tbl,

    mnsq_range = mnsq_range,
    zstd_limit = zstd_limit,
    min_obs_for_decision = .tidymfrm_min_obs_for_decision(min_obs_for_decision),
    readiness_scope = readiness_scope
  )
  wf$elapsed_sec <- wf$elapsed_sec + (proc.time()[[3L]] - t0)
  .tidymfrm_refresh(wf)
}

#' Analyze ratings, compare rating plans and review raters
#'
#' Start with one row per rating and the names of the person, facet and
#' score columns. `mfrm_analysis()` checks the design, fits a many-facet
#' model, compares rating plans and screens raters. Read [glance()] first
#' for the number of ratings used, convergence and inference status.
#' Use `tidy(wf, "raters")` to identify raters whose records warrant review.
#'
#' @param facets Names of non-person facets such as `c("Rater", "Criterion")`.
#'   Omit when supplying `formula`.
#' @param formula Optional one-sided design, for example
#'   `~ Rater + Criterion`. Choose `facets` or `formula`, never both.
#' @param step_facet Facet carrying category thresholds in PCM or GPCM.
#'   Use `"Common"` to share GPCM steps. This remains the seventh
#'   argument for compatibility with older scripts.
#' @param rating_levels All allowed numeric grades in increasing order,
#'   including unused grades. Supply instead of integer bounds. The cutoffs
#'   and observed-score G-study use the original rubric.
#' @param missing_codes Optional missing values to recode as in [fit_mfrm()].
#'   Give a vector of codes or `TRUE` for the package defaults. Supply
#'   the original ratings.
#' @param ... Name every option after `step_facet`. Supply `expected_design`
#'   and `rater_panels` as in [mfrm_workflow()]. Named stage options are
#'   also accepted here. Supply each setting once. An explicit `NULL`
#'   still counts when checking for duplicates across arguments and lists.
#' @param measure Named [step_mfrm_measure()] options, for example
#'   `list(person_score = "WLE")`. Include `rating_records` here to document
#'   the scoring plan, dependence, selection and missingness.
#' @param gtheory Named [step_mfrm_gtheory()] options, for example
#'   `list(g_method = "reml", target_g = 0.85)`.
#' @param diagnose Named [step_mfrm_diagnose()] options, for example
#'   `list(mnsq_range = c(0.6, 1.4), fit_method = "plugin")`.
#' @param cut_scores Optional Fair(M) cutoffs in rubric points. Use
#'   `list(fair = c(2.5, 3))`. Check pending cases and the eligible
#'   denominator separately at each cutoff. A numeric vector also uses
#'   rubric points. A logit list is rejected.
#' @param dff_group Optional person-group column name for a screen of
#'   rater severity differences across groups. See [analyze_dff()].
#' @inheritParams mfrm_workflow
#' @inheritParams step_mfrm_measure
#' @details
#' \subsection{What does a higher rating mean?}{
#' Declare a common rubric even when individual raters use only part of it.
#' A higher person measure predicts higher ratings, other effects fixed.
#' For perceived accentedness this can mean a stronger perceived accent.
#' It says nothing on its own about intelligibility or performance quality.
#' With the default rater sign, higher rater locations predict lower ratings.
#' Changing `positive_facets` changes the coefficient convention only.
#'
#' Check `summary(wf)$category_use` for the observed range and unused
#' permitted grades by rater. Counts in `tidy(wf, "category_use")` include
#' zero cells. A shared step can be estimated from other raters. With
#' rater-specific steps, inspect `wf$fit$steps$Identified` and the readiness
#' reasons even when optimization converged. Never set `category_support`
#' from the sample minima and maxima.
#' }
#' \subsection{Which steps do you need?}{
#' Use [check_mfrm_connectivity()] to inspect the assignment alone.
#' Use [fit_mfrm()] for calibration alone. To reuse a fit, attach it
#' with `mfrm_workflow(..., fit = fit)`, skip [step_mfrm_measure()]
#' and run only the planning or diagnostic steps you need.
#'
#' Specify each setting once. For example, `method = "CML"` and
#' `measure = list(spec = list(method = "CML"))` select the same estimator.
#' For MML, `measure = list(control = list(person_score = "WLE"))` selects
#' WLE scoring. Verify `wf$fit$method`, `wf$fit$model`, `wf$fit$score_method`
#' and `nobs(wf)` before comparing results.
#'
#' The default rating scale model (RSM) shares step spacings and uses
#' marginal maximum likelihood (MML) with a modeled ability distribution.
#' For criterion-specific spacings and Warm scores, use `model = "PCM"`
#' and `measure = list(step_facet = "Criterion", person_score = "WLE")`.
#' For discrimination slopes, use `model = "GPCM"` and
#' `measure = list(slope_facet = "Criterion")`. Use `occasion` for
#' a companion [fit_mfrm_drift()] analysis or `testlet = "Rater"` for
#' a [fit_mfrm_testlet()] check of dependence within person-rater pairs.
#'
#' CML conditions on person totals and cannot estimate population variance.
#' For a FACETS comparison, use ordinary RSM JML with
#' `measure = list(control = list(facets_compat = TRUE))` for Xtreme = 0.3.
#' Match rating rows, category bounds, sign, centering, scoring and
#' extreme-score adjustment before comparing tables with [export_facets_tables()].
#' }
#' \subsection{Which scores enter each analysis?}{
#' Declare unobserved integer endpoints with `rating_min` and `rating_max`.
#' For a seven-category half-point rubric use `rating_levels = seq(1, 4, by = 0.5)`.
#' A mean across several ratings requires a separate measurement rationale.
#' The fitted category support informs the connectivity summary.
#'
#' `missing_codes` and `measure$spec$missing_codes` have the same effect
#' on shared columns. Separate `g_data` keeps its own coding. Measurement
#' row weights do not carry into the observed-score G-study. Use `g_weights`
#' in `gtheory` to combine score columns. Specify `gtheory = list(g_facets = ...)`
#' to select up to four non-person facets when the full design has more.
#' If variance components cannot be estimated, the workflow warns and
#' keeps calibration and diagnostics. Read `summary(wf)$gtheory_reason`.
#' }
#' \subsection{What can you report?}{
#' Check `summary(wf)$readiness` for calibration warnings and
#' `wf$fit$person_intervals$by_person` for individual restrictions.
#' A connected graph and a converged fit alone cannot verify the scoring
#' process. Review the original assignment and rating records before
#' interpreting conditional intervals. A screen can be unavailable even
#' when the corresponding point estimate is finite.
#'
#' `tidymfrm()` warns and calls `mfrm_analysis()`. Change the function
#' name in older scripts. The `tidymfrm` class and its methods remain
#' supported.
#' }
#' @return A `tidymfrm` workflow containing `$connectivity`, `$fit`,
#'   `$gtheory` when available and `$diagnostics`. Use `summary()` for
#'   decisions, [tidy()] for tables and [augment()] for rating rows.
#' @seealso [render_mfrm_report()] for a shareable report, [workflow methods][tidymfrm-s3-methods]
#'   for `plot()`, `predict()`, `coef()`, `vcov()`, `confint()`, `logLik()`,
#'   `nobs()`, `AIC()`, `BIC()` and comparisons, and
#'   `vignette("mfrmr-workflow", package = "mfrmr")` for a worked analysis.
#' @examples
#' ratings <- load_mfrmr_data("example_core")
#' # First check whether the default MML calibration supports inference.
#' wf <- mfrm_analysis(
#'   ratings, person = "Person", facets = c("Rater", "Criterion"), score = "Score",
#'   rating_min = 1, rating_max = 4, cut_scores = list(fair = c(2.5, 3.0))
#' )
#' audit <- glance(wf)
#' audit[c("n_obs", "n_person", "connected", "converged", "inference_status")]
#' # Calibration can be ready while the scoring process still needs review.
#' audit$person_interval_status
#' audit$person_interval_reason
#' tidy(wf, "raters")[c("term", "estimate", "std.error", "fair_m", "infit_mnsq", "flag")]
#' # Compare the number passing each cutoff with the eligible denominator.
#' rules <- summary(wf)$decisions
#' rules[c("CutFairM", "CutLogit", "PassCount", "DecisionEligible", "PendingCount")]
#' # Review these separately. Missing borderline counts cannot establish certainty.
#' rules[c("PersonIntervalStatus", "ModelIntervalCount", "Available_ModelSE",
#'         "Borderline90_ModelSE")]
#' # Predict for one particular rater and criterion at ability zero.
#' predict(wf, newdata = data.frame(theta = 0, Rater = "R01", Criterion = "Content"))
#' plot(wf, type = "wright", palette = "viridis")
#'
#' # Synthetic speech ratings. Everyone could use 1 to 9.
#' speech <- expand.grid(Speaker = 1:100, Rater = LETTERS[1:3], Task = 1:3,
#'                       stringsAsFactors = FALSE)
#' set.seed(426)
#' x <- rnorm(100)[speech$Speaker] + rnorm(nrow(speech), sd = 1.4)
#' speech$Accent <- pmax(2, pmin(8, round(5 + x))) +
#'   c(A = 0, B = -1, C = 1)[speech$Rater]
#' scale_info <- list(construct = "Perceived accentedness",
#'   low_label = "No perceived accent", high_label = "Strong perceived accent",
#'   decision = "none")
#' speech_wf <- mfrm_analysis(speech, "Speaker", c("Rater", "Task"), "Accent",
#'   rating_min = 1, rating_max = 9, direction = scale_info)
#' summary(speech_wf)$direction_note
#' summary(speech_wf)$category_use
#' subset(tidy(speech_wf, "category_use"), Status == "Unused")
#' plot(speech_wf, "category_use")
#' # The largest person measure points toward stronger perceived accent.
#' # On this rubric a positive rater location points toward weaker accent.
#' tidy(speech_wf, "raters")[c("term", "estimate", "higher_toward")]
#'
#' # For an external table comparison, declare both estimation and fit settings.
#' wf_jml <- mfrm_analysis(
#'   ratings, person = "Person", facets = c("Rater", "Criterion"), score = "Score",
#'   model = "RSM", method = "JML", rating_min = 1, rating_max = 4,
#'   measure = list(control = list(facets_compat = TRUE)),
#'   diagnose = list(fit_method = "plugin")
#' )
#' glance(wf_jml)[c("method", "converged", "inference_status")]
#'
#' # Migration check only. Suppress just the expected deprecation warning.
#' old <- withCallingHandlers(
#'   tidymfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
#'            rating_min = 1, rating_max = 4, cut_scores = list(fair = c(2.5, 3.0))),
#'   deprecatedWarning = function(w) invokeRestart("muffleWarning")
#' )
#' stopifnot(isTRUE(all.equal(coef(old), coef(wf))))
#' @export
mfrm_analysis <- function(data,
                          person,
                          facets = NULL,
                          score,
                          model = c("RSM", "PCM", "GPCM"),
                          method = c("MML", "JML", "JML_jeffreys", "CML"),
                          step_facet = NULL,
                          ...,
                          rater_facet = NULL,
                          occasion = NULL,
                          testlet = NULL,
                          rating_min = NULL,
                          rating_max = NULL,
                          formula = NULL,
                          missing_codes = NULL,
                          cut_scores = NULL,
                          dff_group = NULL,
                          measure = list(),
                          gtheory = list(),
                          diagnose = list(),
                          rating_levels = NULL, direction = NULL) {
  check_stage_list <- function(x, nm, allowed) {
    if (!is.list(x)) {
      stop("`", nm, "` must be a named list of options.", call. = FALSE)
    }
    if (!length(x)) return(list())
    nms <- names(x)
    if (is.null(nms) || anyNA(nms) || any(!nzchar(nms))) {
      stop("All entries in `", nm, "` must be named.", call. = FALSE)
    }
    if (anyDuplicated(nms)) {
      stop("Duplicate entries in `", nm, "`: ",
           paste(unique(nms[duplicated(nms)]), collapse = ", "), ".", call. = FALSE)
    }
    bad <- setdiff(nms, allowed)
    if (length(bad)) {
      stop("Unknown option(s) in `", nm, "`: ", paste(bad, collapse = ", "), ".", call. = FALSE)
    }
    x
  }

  wf_extra_names <- c("expected_design", "rater_panels")
  meas_names <- setdiff(names(formals(step_mfrm_measure)), "wf")
  g_names <- setdiff(names(formals(step_mfrm_gtheory)), "wf")
  diag_names <- setdiff(names(formals(step_mfrm_diagnose)), "wf")

  measure <- check_stage_list(measure, "measure", meas_names)
  gtheory <- check_stage_list(gtheory, "gtheory", g_names)
  diagnose <- check_stage_list(diagnose, "diagnose", diag_names)

  dots <- list(...)
  if (length(dots)) {
    dnms <- names(dots)
    if (is.null(dnms) || anyNA(dnms) || any(!nzchar(dnms))) {
      stop("Name arguments after 'step_facet' (or pass stage options via 'measure', 'gtheory', or 'diagnose').",
           call. = FALSE)
    }
    if (anyDuplicated(dnms)) {
      stop("Duplicate arguments passed via `...`: ",
           paste(unique(dnms[duplicated(dnms)]), collapse = ", "), ".", call. = FALSE)
    }
    all_allowed <- unique(c(wf_extra_names, meas_names, g_names, diag_names))
    bad_dots <- setdiff(dnms, all_allowed)
    if (length(bad_dots)) {
      stop("Unknown argument(s) in `mfrm_analysis()`: ",
           paste(bad_dots, collapse = ", "),
           ". Supply stage options via `measure`, `gtheory`, or `diagnose`.", call. = FALSE)
    }
  }

  check_dup <- function(stage_list, stage_name, incoming_names) {
    dup <- intersect(names(stage_list), incoming_names)
    if (length(dup)) {
      stop("Option(s) specified both at top level/`...` and in `", stage_name, "`: ",
           paste(dup, collapse = ", "), ".", call. = FALSE)
    }
  }

  # Preserve explicit NULLs for duplicate checks and avoid forcing omitted defaults.
  direct <- names(as.list(match.call(expand.dots = FALSE))[-1L])
  core_meas <- mget(intersect(direct, meas_names), envir = environment(), inherits = FALSE)
  check_dup(measure, "measure", c(names(core_meas), intersect(names(dots), meas_names)))

  core_diag <- mget(intersect(direct, diag_names), envir = environment(), inherits = FALSE)
  check_dup(diagnose, "diagnose", c(names(core_diag), intersect(names(dots), diag_names)))
  check_dup(gtheory, "gtheory", intersect(names(dots), g_names))

  meas_args <- c(core_meas, dots[intersect(names(dots), meas_names)], measure)
  g_args <- c(dots[intersect(names(dots), g_names)], gtheory)
  diag_args <- c(core_diag, dots[intersect(names(dots), diag_names)], diagnose)

  formula_use <- if ("formula" %in% names(meas_args)) meas_args$formula else formula
  occasion_use <- if ("occasion" %in% names(meas_args)) meas_args$occasion else occasion
  testlet_use <- if ("testlet" %in% names(meas_args)) meas_args$testlet else testlet

  facets_use <- facets
  if (!is.null(formula_use)) {
    if (!is.null(facets)) {
      stop("Specify the facet design once, via `facets` or `formula`.", call. = FALSE)
    }
    facets_use <- .mfrm_facet_formula(formula_use)$facets
  } else if (is.null(facets_use)) {
    stop("Supply `facets` or `formula`.", call. = FALSE)
  }

  records <- meas_args[["rating_records"]]
  if (is.null(records) && is.list(meas_args[["spec"]])) records <- meas_args$spec[["rating_records"]]
  if (is.null(rater_facet) && is.list(records)) rater_facet <- records[["rater"]]
  wf <- .tidymfrm_workflow(
    data = data,
    person = person,
    facets = facets_use,
    score = score,
    rater_facet = rater_facet,
    occasion = occasion_use,
    testlet = testlet_use,
    rating_min = rating_min,
    rating_max = rating_max,
    expected_design = dots$expected_design,
    rater_panels = dots$rater_panels,
    fit = NULL, defer_design = TRUE, direction = direction
  )
  wf <- do.call(step_mfrm_measure, c(list(wf = wf), meas_args))
  wf <- tryCatch(
    do.call(step_mfrm_gtheory, c(list(wf = wf), g_args)),
    mfrm_gstudy_unavailable = function(e) {
      wf$gtheory_reason <- conditionMessage(e)
      warning("G-Study unavailable: ", wf$gtheory_reason, call. = FALSE)
      wf
    }
  )
  measured_weight <- wf$fit$encoding$weight_col
  if (!is.null(measured_weight) && !is.null(wf$gtheory)) {
    warning("`mfrm_analysis()` fitted a weighted measurement model (`weight = '", measured_weight,
            "'`), but the companion G-Study ran unweighted. `g_weights` combines scores, not rating rows.",
            call. = FALSE)
  }
  wf <- do.call(step_mfrm_diagnose, c(list(wf = wf), diag_args))
  wf
}

#' @rdname mfrm_analysis
#' @export
tidymfrm <- function(...) {
  .Deprecated("mfrm_analysis", package = "mfrmr")
  mfrm_analysis(...)
}

#' @export
predict.tidymfrm <- function(object, newdata = NULL,
                             type = c("response", "probs", "link", "fair", "wle", "eap"), ...) {
  if (is.null(object$fit)) stop("Run `step_mfrm_measure()` before `predict()`.", call. = FALSE)
  stats::predict(.tidymfrm_refresh_design(object)$fit, newdata = newdata, type = match.arg(type), ...)
}

#' @export
coef.tidymfrm <- function(object, ...) {
  if (is.null(object$fit)) stop("Run `step_mfrm_measure()` before `coef()`.", call. = FALSE)
  stats::coef(object$fit, ...)
}

#' @export
vcov.tidymfrm <- function(object, ...) {
  if (is.null(object$fit)) stop("Run `step_mfrm_measure()` before `vcov()`.", call. = FALSE)
  stats::vcov(object$fit, ...)
}

#' @export
confint.tidymfrm <- function(object, parm = NULL, level = 0.95, ...) {
  if (is.null(object$fit)) stop("Run `step_mfrm_measure()` before `confint()`.", call. = FALSE)
  stats::confint(.tidymfrm_refresh_design(object)$fit, parm = parm, level = level, ...)
}

.tidymfrm_calibration <- function(x) {
  if (!inherits(x, "tidymfrm"))
    stop("Supply calibrated tidymfrm workflows together. Do not mix workflows and fits.", call. = FALSE)
  if (is.null(x$fit))
    stop("Run step_mfrm_measure() for every workflow before comparing models.", call. = FALSE)
  .tidymfrm_refresh_design(x)$fit
}

#' @export
logLik.tidymfrm <- function(object, ...) {
  rlang::check_dots_empty()
  stats::logLik(.tidymfrm_calibration(object))
}

#' @export
nobs.tidymfrm <- function(object, ...) {
  rlang::check_dots_empty()
  stats::nobs(.tidymfrm_calibration(object))
}

#' @export
AIC.tidymfrm <- function(object, ..., k = 2) {
  fits <- lapply(c(list(object), list(...)), .tidymfrm_calibration)
  .mfrm_information_criteria(fits, match.call(expand.dots = FALSE), "AIC", k)
}

#' @export
BIC.tidymfrm <- function(object, ...) {
  fits <- lapply(c(list(object), list(...)), .tidymfrm_calibration)
  .mfrm_information_criteria(fits, match.call(expand.dots = FALSE), "BIC")
}

#' @export
anova.tidymfrm <- function(object, ..., nested = TRUE) {
  if (!is.logical(nested) || length(nested) != 1L || is.na(nested))
    stop("`nested` must be TRUE or FALSE.", call. = FALSE)
  if (!...length()) stop("Supply at least two calibrated tidymfrm workflows to anova().", call. = FALSE)
  fits <- lapply(c(list(object), list(...)), .tidymfrm_calibration)
  labels <- make.unique(vapply(fits, `[[`, character(1), "model"))
  names(fits) <- labels
  fit_env <- list2env(fits, parent = environment())
  comparison <- do.call(stats::anova, c(lapply(labels, as.name), list(nested = nested)), envir = fit_env)
  comparison$table$InferenceStatus <- vapply(fits, function(fit) .mfrm_workflow_overview(fit)$readiness$status, character(1))
  comparison
}

#' @export
fitted.tidymfrm <- function(object, type = c("response", "probs", "prob"), ...) {
  type <- match.arg(type)
  stats::fitted(.tidymfrm_calibration(object), type = type, ...)
}

#' @export
residuals.tidymfrm <- function(object, type = c("response", "pearson", "standardized"), ...) {
  type <- match.arg(type)
  stats::residuals(.tidymfrm_calibration(object), type = type, ...)
}

#' @export
simulate.tidymfrm <- function(object, nsim = 1L, seed = NULL, ...) {
  stats::simulate(.tidymfrm_calibration(object), nsim = nsim, seed = seed, ...)
}

#' @export
update.tidymfrm <- function(object, ..., control = list(), evaluate = TRUE) {
  fit <- .tidymfrm_calibration(object)
  res <- stats::update(fit, ..., control = control, evaluate = evaluate)
  if (!isTRUE(evaluate)) {
    # Keep the validated controls but dispatch on the caller's workflow, not the local fit.
    res$object <- substitute(object)
    return(res)
  }
  object$screen_reason <- object$screen_migration <- NULL
  object$fit <- res
  if (res$method == "MML") object$spec$quad_points <- res$provenance$specification$quad_points
  object[c("diagnostics", "anchor_drift", "drift", "drift_reason", "testlet", "testlet_reason",
           "testlet_comparison", "testlet_comparison_reason", "bootstrap", "bootstrap_reason",
           "method_comparison")] <- list(NULL)
  .tidymfrm_refresh(object)
}

#' @export
as.data.frame.tidymfrm <- function(x, row.names = NULL, optional = FALSE,
                                   component = c("facets", "raters", "persons", "steps", "slopes",
                                                 "population", "explanatory", "interactions",
                                                 "g_study", "d_study", "dff", "dff_pairwise", "drift", "testlet", "category_use"), ...) {
  if (missing(component)) .mfrm_facet_default_note()
  component <- match.arg(component)
  out <- as.data.frame(tidy.tidymfrm(x, component = component, ...))
  if (!is.null(row.names)) {
    if (length(row.names) != NROW(out))
      stop("`row.names` needs one name per row.", call. = FALSE)
    row.names(out) <- row.names
  }
  out
}

#' @export
mfrm_d_study.tidymfrm <- function(x, design_grid = NULL, ..., plan = NULL) {
  x <- .tidymfrm_refresh_design(x)
  if (is.null(x$gtheory))
    stop(x$gtheory_reason %||% "Run `step_mfrm_gtheory()` before `mfrm_d_study()`.", call. = FALSE)
  mfrm_d_study(x$gtheory, design_grid = design_grid, ..., plan = plan)
}

#' @export
print.tidymfrm <- function(x, ...) {
  x <- .tidymfrm_refresh(x)
  cat("== mfrmr assessment summary ==\n")
  .mfrm_print_rubric(.mfrm_workflow_direction(x), .mfrm_category_use(x$fit, x$spec$rater_facet))
  .mfrm_print_migration(.tidymfrm_migration(x))
  cut_note <- .tidymfrm_cut_note(x$diagnostics$decisions, x$fit)
  if (length(cut_note)) cat(strwrap(cut_note), sep = "\n")
  decisions <- x$diagnostics$decisions
  cut_review <- NROW(decisions) && (any(!decisions$InferenceStatus %in% "ready") ||
    any(decisions$DecisionEligible < decisions$TotalPersons, na.rm = TRUE))
  cat(sprintf(
    "* Design | %d ratings | %d persons | Subsets = %d (%s)\n",
    x$connectivity$n_obs, x$connectivity$n_person, x$connectivity$n_subsets,
    if (x$connectivity$connected) "connected across facets" else "disconnected, review links"
  ))
  cat(paste0("  ", .tidymfrm_linkage_notes(x), "\n"), sep = "")
  if (!is.null(x$fit)) {
    fit_summary <- summary(x$fit)
    cat(sprintf(
      "* Measurement | %s / %s (%s scores) | Converged = %s | logLik = %.2f\n",
      .tidymfrm_model_label(x$fit, fit_summary), x$fit$method, .mfrm_person_scoring_label(x$fit), x$fit$converged, x$fit$loglik
    ))
    rsrc <- .mfrm_rating_range_source(x$fit)
    if (!is.na(rsrc) && !is.null(x$fit$encoding$rating_min) && !is.null(x$fit$encoding$rating_max)) {
      grades <- .mfrm_rating_values(x$fit$encoding)
      cat(sprintf("  Scale [%g, %g] (%s)\n", min(grades), max(grades), rsrc))
    }
    readiness <- fit_summary$readiness
    panel <- .mfrm_jml_panel_note(x$fit, fit_summary$panel_size)
    if (length(panel)) cat(strwrap(panel, prefix = "  "), sep = "\n")
    action <- c(.mfrm_jml_extreme_note(x$fit), .tidymfrm_review_note(x, readiness))
    if (length(action) || cut_review)
      cat(strwrap(c(action, "See ?mfrmr_messages for checks and examples."), prefix = "  "), sep = "\n")
    .mfrm_print_fit_linkage(x$fit$connectivity, readiness, fit_summary$rater_links)
    cat("  Calibration inference:", readiness$status, paste(readiness$reason_codes, collapse = ", "), "\n")
    if (!NROW(x$diagnostics$decisions) && !is.null(fit_summary$person_intervals))
      cat("  Person intervals:", fit_summary$person_intervals$status,
          paste(fit_summary$person_intervals$reason_codes, collapse = ", "), "\n")
    nb <- fit_summary$near_boundary
    if (is.data.frame(nb) && nrow(nb) > 0L) {
      cat("  Near-boundary concentration:",
          paste(sprintf("%s:%s (%d/%d %s)", nb$Facet, nb$Level, nb$ExtremeCount, nb$ObsCount, nb$Endpoint),
                collapse = ", "), "\n")
    }
    if (!isTRUE(readiness$ready)) {
      next_cmd <- .mfrm_next_command(readiness$reason_codes, is_workflow = TRUE)
      if (!is.null(next_cmd)) cat("  Next check:", next_cmd, "\n")
    }
    if (cut_review) cat("  Cutoff decisions require review.\n")
    if (is.finite(.mfrm_eap_reliability(x$fit))) {
      cat(sprintf("  Latent EAP Reliability = %.4f (Pop SD = %.3f logits)\n",
                  .mfrm_eap_reliability(x$fit), x$fit$population$sigma))
    }
  }
  if (!is.null(x[["drift"]])) {
    qp <- x[["drift"]]$checks$QuadraturePoints %||% x[["drift"]]$settings$quad_points %||% x$spec$drift_quad_points
    has_qp <- is.numeric(qp) && length(qp) == 1L && is.finite(qp)
    q_stable <- x[["drift"]]$checks$QuadratureStable
    n_flag <- x[["drift"]]$model_summary$FlaggedRaters
    evaluated <- x[["drift"]]$model_summary$EvaluatedRaters
    parts <- c(
      if (has_qp) sprintf("quad_points = %d", as.integer(qp)),
      if (is.numeric(n_flag) && length(n_flag) == 1L && is.finite(n_flag))
        paste0("flagged = ", as.integer(n_flag), if (length(evaluated)) sprintf(" of %d evaluated", evaluated)),
      if (is.logical(q_stable) && length(q_stable) == 1L && isFALSE(q_stable)) "quadrature review needed"
    )
    detail <- if (length(parts)) paste0(" (", paste(parts, collapse = ", "), ")") else ""
    cat(sprintf("* Dynamic drift | fitted%s\n", detail))
    if (!is.null(x[["drift_reason"]])) {
      cat(strwrap(x[["drift_reason"]], prefix = "  "), sep = "\n")
    }
  } else if (!is.null(x[["drift_reason"]])) {
    cat("* Dynamic drift | withheld\n")
    cat(strwrap(x[["drift_reason"]], prefix = "  "), sep = "\n")
  }
  if (!is.null(x$testlet)) {
    tv <- x$testlet$testlet_variance
    tv_txt <- paste(sprintf("%s = %.3f", names(tv), as.double(tv)), collapse = ", ")
    t_rdy <- if (isTRUE(x$testlet$readiness$ready)) "ready" else "review_required"
    chg_n <- x$testlet_comparison$score_summary$Changed
    chg_txt <- if (is.numeric(chg_n) && length(chg_n) == 1L && is.finite(chg_n)) {
      sprintf(" | EAP decision flips = %d of %d", as.integer(chg_n),
              x$testlet_comparison$classification$Comparable[1L])
    } else ""
    cat(sprintf("* Random testlet | %s (%s%s)\n", tv_txt, t_rdy, chg_txt))
    if (!is.null(x$testlet_comparison_reason))
      cat(strwrap(x$testlet_comparison_reason, prefix = "  "), sep = "\n")
  } else if (!is.null(x$testlet_reason)) {
    cat("* Random testlet | withheld\n")
    cat(strwrap(x$testlet_reason, prefix = "  "), sep = "\n")
  }
  if (!is.null(x$gtheory)) {
    gs <- x$gtheory$g_study_summary
    if (!is.null(x$gtheory$design$facet_roles)) cat(x$gtheory$design$score_convention, "\n")
    cat(sprintf(
      "* Relative G = %.4f (RelSEM = %.3f) | Absolute Phi = %.4f (AbsSEM = %.3f)\n",
      gs$G, gs$RelSEM, gs$Phi, gs$AbsSEM
    ))
    status <- .mfrm_observed_status(x$gtheory)
    if (length(status)) cat(status, "\n")
    cat(.mfrm_d_target_note(x$gtheory), "\n")
  } else if (!is.null(x$gtheory_reason)) {
    cat("* G and D studies unavailable.", x$gtheory_reason, "\n")
  }
  if (!is.null(x$diagnostics)) {
    rt <- x$diagnostics$raters
    n_flg <- .mfrm_count_flags(rt$ScreenFlagged)
    unavailable <- sum(is.na(rt$ScreenFlagged))
    status <- if (is.na(n_flg)) "No evaluable rater screens" else
      sprintf("%d/%d raters flagged", n_flg, nrow(rt) - unavailable)
    cat(sprintf("* Rater screening | %s | %d unavailable | %s\n", status, unavailable,
                .tidymfrm_location_count(rt)))
    if (NROW(x$diagnostics$fit_rules)) cat(.mfrm_fit_rule_note(x$diagnostics$fit_rules), sep = "\n")
    note <- .tidymfrm_small_panel_note(x$diagnostics)
    if (length(note)) cat(strwrap(note, prefix = "  "), sep = "\n")
    if (!isTRUE(x$diagnostics$readiness$ready)) cat("  Residuals describe the provisional calibration only.\n")
    dg <- x$diagnostics
    if (!is.null(dg$dff) || !is.null(dg$dff_eligibility)) {
      ov <- .tidymfrm_dff_summary(dg)$overview
      lbl <- if (identical(ov$Design, "multigroup")) {
        sprintf("%d groups: %s", ov$GroupCount, ov$Groups)
      } else {
        sprintf("%s vs %s", ov$Reference, ov$Focal)
      }
      cat(sprintf("  DFF (%s) | %s\n", lbl, .mfrm_dff_counts(ov)))
      cat("  See summary(wf)$dff_review for decisions, group counts and next checks.\n")
    } else if (!is.null(dg$dff_reason)) {
      cat("  DFF unavailable:", dg$dff_reason, "\n")
    }
    cat(strwrap(.mfrm_residual_note(.tidymfrm_obs_col(dg$observations, "UnexpectedFlag")),
                prefix = "  "), sep = "\n")
    cat("* Category steps |", if (is.na(dg$step_disordered)) "unavailable" else
        if (dg$step_disordered) "disordered" else "ordered", "\n")
  }
  cat(sprintf("* Runtime %.4f sec\n", x$elapsed_sec))
  invisible(x)
}

#' @export
summary.tidymfrm <- function(object, ..., reference_plan = NULL, fair_level = 0.95,
                             facet_contrasts = NULL, contrast_facet = object$spec$rater_facet,
                             response_id = NULL, level = 0.95, se_type = "model", tolerance = NULL,
                             population_alternative = NULL, conf.level = NULL, group_contrasts = NULL) {
  rlang::check_dots_empty()
  level <- .mfrm_resolve_level(level, conf.level, "conf.level",
    level_supplied = !missing(level), alias_supplied = !missing(conf.level) && !is.null(conf.level))
  object <- .tidymfrm_refresh(object)
  if (!is.null(tolerance) && is.null(facet_contrasts)) stop("Supply facet_contrasts with tolerance.", call. = FALSE)
  if (!is.null(population_alternative) && is.null(facet_contrasts))
    stop("Supply facet_contrasts with population_alternative.", call. = FALSE)
  if ((!is.null(facet_contrasts) || !is.null(group_contrasts)) && is.null(object$fit)) stop("Fit the measurement model before requesting contrasts.", call. = FALSE)
  if (missing(contrast_facet)) .mfrm_contrast_target(object$fit, facet_contrasts, "contrast_facet")
  fit_summary <- if (!is.null(object$fit)) summary(object$fit, facet_contrasts = facet_contrasts,
    contrast_facet = contrast_facet, response_id = response_id, level = level, se_type = se_type,
    tolerance = tolerance, population_alternative = population_alternative)
  if (!is.null(group_contrasts))
    fit_summary$group_contrasts <- .mfrm_requested_groups(object$fit, group_contrasts,
      level, se_type, object$spec$rater_facet)
  dg <- object$diagnostics
  dff <- .tidymfrm_dff_summary(dg)
  tables <- .mfrm_report_tables(object, reference_plan, fair_level)
  if (!is.null(fit_summary$group_contrasts)) tables <- c(tables, .mfrm_group_tables(fit_summary$group_contrasts))
  if (!is.null(fit_summary$contrasts)) tables <- c(tables, .mfrm_contrast_tables(fit_summary$contrasts))
  structure(
    list(
      direction_note = .mfrm_workflow_direction(object),
      category_use = tables[["Category use by rater"]],
      readiness = fit_summary$readiness,
      person_intervals = fit_summary$person_intervals,
      overview = if (!is.null(fit_summary)) fit_summary$overview else NULL,
      near_boundary = if (!is.null(fit_summary)) fit_summary$near_boundary else NULL,
      metadata = .mfrm_report_metadata(object, fit_summary),
      migration = .tidymfrm_migration(object),
      g_study_provenance = .mfrm_gstudy_provenance(object$gtheory),
      variance_policy = .mfrm_variance_policy(object$gtheory),
      panel_size = fit_summary$panel_size,
      inference_scope = fit_summary$inference_scope,
      linkage_notes = .tidymfrm_linkage_notes(object),
      target_note = if (!is.null(object$gtheory) && .mfrm_reference_only(object$gtheory)) .mfrm_reference_note,
      report_tables = tables,
      model_label = if (!is.null(fit_summary)) .tidymfrm_model_label(object$fit, fit_summary),
      connectivity = object$connectivity,
      planned_coverage = object$planned_coverage,
      missing_by_level = object$missing_by_level,
      measurement_facets = if (!is.null(object$fit)) tibble::as_tibble(
        .mfrm_on_fit_basis(fit_summary$facets, dg$fit_method %||%
          .mfrm_resolve_fit_method(object$fit$facets, object$fit$method))),
      fit_basis = if (!is.null(object$fit)) (dg$fit_method %||%
        .mfrm_resolve_fit_method(object$fit$facets, object$fit$method)) else NULL,
      origin_shifted_facets = if (!is.null(fit_summary)) fit_summary$origin_shifted_facets else character(0),
      origin_shifted_rows = if (!is.null(fit_summary)) fit_summary$origin_shifted_rows else NULL,
      measurement_steps = if (!is.null(object$fit)) tibble::as_tibble(object$fit$steps) else NULL,
      measurement_slopes = if (NROW(fit_summary$slopes)) tibble::as_tibble(fit_summary$slopes) else NULL,
      slope_note = fit_summary$slope_note,
      drift = if (!is.null(object[["drift"]])) tibble::as_tibble(as.data.frame(object[["drift"]], component = "severity")) else NULL,
      drift_reason = object[["drift_reason"]],
      testlet = if (!is.null(object$testlet)) object$testlet$variance_components else NULL,
      testlet_reason = object$testlet_reason,
      testlet_comparison = object$testlet_comparison,
      testlet_comparison_reason = object$testlet_comparison_reason,
      explanatory = if (NROW(fit_summary$explanatory)) tibble::as_tibble(fit_summary$explanatory) else NULL,
      method_comparison = object$method_comparison,
      bootstrap = object$bootstrap,
      bootstrap_reason = object$bootstrap_reason,
      variance_components = if (!is.null(object$gtheory)) object$gtheory$variance_components else NULL,
      gtheory_reason = object$gtheory_reason,
      d_study = if (!is.null(object$gtheory)) object$gtheory$d_study else NULL,
      rater_diagnostics = if (!is.null(object$diagnostics)) object$diagnostics$raters else NULL,
      fit_rules = dg$fit_rules,
      rater_category_counts = object$diagnostics$category_counts,
      pairwise_bias = if (!is.null(object$diagnostics$bias)) tibble::as_tibble(object$diagnostics$bias$pairwise) else NULL,
      unexpected_top10 = if (!is.null(object$diagnostics)) utils::head(object$diagnostics$unexpected, 10L) else NULL,
      dff = dg$dff,
      dff_reason = dg[["dff_reason"]],
      dff_omnibus = if (identical(dff$overview$Design, "multigroup")) dg$dff else NULL,
      dff_pairwise = dg$dff_pairwise,
      dff_group_estimates = dg$dff_group_estimates,
      dff_overview = dff$overview,
      dff_eligibility = dg$dff_eligibility,
      dff_support = dg[["dff_support"]],
      dff_screening = dff$screening,
      dff_review = dff$review,
      dff_mh_persons = dff$mh_persons,
      decisions = if (!is.null(object$diagnostics)) object$diagnostics$decisions else NULL,
      methods_specification = if (!is.null(object$fit)) {
        .mfrm_methods_specification_text(object$fit, n_input_rows = nrow(object$data), wf = object,
                                         readiness = fit_summary$readiness)
      } else {
        NULL
      }
    ),
    class = c("summary.tidymfrm", "list")
  )
}

#' @export
print.summary.tidymfrm <- function(x, digits = 3L, max_rows = 12L, ...) {
  digits <- .mfrm_validate_count(digits, "digits", lower = 0L)
  max_rows <- .mfrm_validate_max_rows(max_rows)
  cal <- x$metadata$calibration
  if (.mfrm_gmfrm_unidentified(list(model = x$overview$Model, readiness = x$readiness)))
    x$measurement_facets <- .mfrm_clear_fair_scores(x$measurement_facets)
  cat("Many-Facet Workflow Summary\n")
  .mfrm_print_rubric(x[["direction_note"]], x[["category_use"]], max_rows)
  .mfrm_print_migration(x[["migration"]])
  if (length(x[["target_note"]])) cat(x$target_note, "\n")
  if (length(x[["linkage_notes"]]) > 1L) cat(x$linkage_notes[-1L], sep = "\n")
  if (length(x[["inference_scope"]])) cat("Note:", x$inference_scope, "\n")
  .mfrm_print_groups(x$report_tables[["Latent group contrasts"]], digits, max_rows)
  if (is.data.frame(cal) && nrow(cal)) {
    lbl <- x$model_label %||% cal$Model[1L]
    cat(sprintf("  Model: %s (%s, %s scores)", lbl, cal$Estimator[1L], cal$PersonScoring[1L]))
    ov <- x$overview
    if (is.data.frame(ov) && nrow(ov)) {
      if ("LogLik" %in% names(ov) && is.finite(ov$LogLik[1L]))
        cat(sprintf(" | LogLik: %.2f", ov$LogLik[1L]))
      if ("AIC" %in% names(ov) && is.finite(ov$AIC[1L]))
        cat(sprintf(" | AIC: %.2f", ov$AIC[1L]))
    }
    cat("\n")
  }
  if (!is.null(x$connectivity)) {
    cn <- x$connectivity
    cat(sprintf("  Design: %d ratings | %d persons | %d subset%s (%s)\n",
                cn$n_obs, cn$n_person, cn$n_subsets,
                if (identical(cn$n_subsets, 1L)) "" else "s",
                if (isTRUE(cn$connected)) "connected" else "disconnected"))
  }
  if (!is.null(x$readiness)) {
    rsn <- paste(x$readiness$reason_codes, collapse = ", ")
    cat(sprintf("  Calibration inference: %s%s\n", x$readiness$status,
                if (nzchar(rsn)) paste0(" (", rsn, ")") else ""))
  }
  .mfrm_print_person_intervals(x[["person_intervals"]])
  nb <- x$near_boundary
  if (is.data.frame(nb) && nrow(nb) > 0L) {
    cat("  Near-boundary concentration:",
        paste(sprintf("%s:%s (%d/%d %s)", nb$Facet, nb$Level, nb$ExtremeCount, nb$ObsCount, nb$Endpoint),
              collapse = ", "), "\n")
  }

  facet_title <- if (identical(x$fit_basis, "posterior")) {
    "Facet Estimates (posterior-integrated MML fit):"
  } else {
    "Facet Estimates:"
  }
  .mfrm_print_summary_table(
    facet_title, x$measurement_facets,
    c("Facet", "Level", "Estimate", "ModelSE", "FairM", "InfitMnSq", "OutfitMnSq"),
    "measurement_facets", "summary(wf)", digits, max_rows,
    by_facet = TRUE, use_posterior = FALSE,
    origin_shifted_facets = x$origin_shifted_facets %||% character(0),
    origin_shifted_rows = x$origin_shifted_rows
  )
  .mfrm_print_summary_table(
    "Category Steps:", x$measurement_steps,
    c("ScaleLevel", "Step", "Estimate", "ModelSE"),
    "measurement_steps", "summary(wf)", digits, max_rows
  )
  .mfrm_print_summary_table(
    "Discrimination Slopes:", x$measurement_slopes,
    c("Facet", "Level", "Estimate", "ModelSE", "FamilyGM", "RelativeSlope", "ScaleConstraint", "InferenceStatus"),
    "measurement_slopes", "summary(wf)", digits, max_rows
  )
  for (note in x$slope_note) cat("  ", note, "\n", sep = "")

  if (is.data.frame(x$variance_components) && nrow(x$variance_components)) {
    .mfrm_print_summary_table(
      "Generalizability (G-Study):", x$variance_components,
      c("Component", "Estimate", "PercentVariance", "SE"),
      "variance_components", "summary(wf)", digits, max_rows
    )
  } else if (!is.null(x$gtheory_reason)) {
    cat("\nG-Study unavailable:", x$gtheory_reason, "\n")
  }

  if (is.data.frame(x$rater_diagnostics) && nrow(x$rater_diagnostics)) {
    rt <- x$rater_diagnostics
    fl <- rt$ScreenFlagged
    n_unavail <- sum(is.na(fl))
    n_flag <- if (all(is.na(fl))) NA_integer_ else sum(fl, na.rm = TRUE)
    flag_txt <- if (is.na(n_flag)) "unavailable" else sprintf("%d/%d flagged", n_flag, sum(!is.na(fl)))
    cat(sprintf("\nRater Screening: %s (%d unavailable) | Unexpected shown: %d\n",
                flag_txt, n_unavail, NROW(x$unexpected_top10)))
    if (NROW(x$fit_rules)) {
      cat("  ", .tidymfrm_location_count(rt), ". Fit-only checks follow.\n", sep = "")
      cat(.mfrm_fit_rule_note(x$fit_rules), sep = "\n")
    }
  }
  roster_note <- .tidymfrm_cut_roster_note(x$decisions)
  if (length(roster_note)) cat(strwrap(roster_note), sep = "\n")
  .mfrm_print_summary_table(
    "Cut-Score Decisions:", x$decisions,
    c("CutFairM", "CutLogit", "DecisionEligible", "PendingCount", "PassCount", "PassRatePct",
      "Available_ModelSE", "Borderline90_ModelSE"),
    "decisions", "summary(wf)", digits, max_rows
  )
  if (NROW(x$decisions)) cat(strwrap(.tidymfrm_cut_context(x$decisions)), sep = "\n")
  if (is.data.frame(x$dff_overview) && nrow(x$dff_overview)) {
    cat(sprintf("\nDFF: %d row(s) in summary(wf)$dff_overview\n", nrow(x$dff_overview)))
  } else if (!is.null(x$dff_reason)) {
    cat("DFF unavailable:", x$dff_reason, "\n")
  }
  if (is.data.frame(x$testlet) && nrow(x$testlet)) {
    cat(sprintf("Testlet: %d variance component row(s) in summary(wf)$testlet\n", nrow(x$testlet)))
    if (!is.null(x$testlet_comparison_reason))
      cat(strwrap(x$testlet_comparison_reason, prefix = "  "), sep = "\n")
  } else if (!is.null(x$testlet_reason)) {
    cat("Testlet unavailable:", x$testlet_reason, "\n")
  }
  if (is.data.frame(x$drift) && nrow(x$drift)) {
    cat(sprintf("Drift: %d severity row(s) in summary(wf)$drift\n", nrow(x$drift)))
  } else if (!is.null(x$drift_reason)) {
    cat("Drift unavailable:", x$drift_reason, "\n")
  }
  invisible(x)
}
