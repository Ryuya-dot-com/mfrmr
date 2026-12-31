# ==============================================================================
# Tidy Extractors: tidy(), glance(), augment()
# ==============================================================================

#' Extract estimates and diagnostic tables for analysis
#'
#' Choose one table from a fit, workflow or planning study.
#' `tidy(fit, "facets")` returns one row per facet level.
#' `tidy(wf, "raters")` adds the screening decision for each rater
#' after diagnosis. In facet and rater tables from ordinary and testlet
#' fits, `higher_estimate` gives the direction of the main effect with
#' other fitted terms fixed. Higher rater locations predict lower grades
#' by default. With `direction` set, `higher_toward` names the endpoint
#' for persons, raters and facet levels. Read it with the original rubric.
#' @param x A `tidymfrm`, `mfrm_fit`, `mfrm_gtheory`, `mfrm_testlet`, or `mfrm_drift` object.
#' @param component A table name. A calibration and a workflow both default
#'   to `"facets"`. Both also support `"persons"`, `"steps"`, `"slopes"`,
#'   `"population"`, `"explanatory"` and `"interactions"` where fitted.
#'   In a workflow, `"category_use"` gives the retained row count for each
#'   rater and grade. Distinguish unused grades from grades outside every
#'   assigned ladder. Counts ignore weight magnitudes. `RangeSource` identifies
#'   inferred endpoints. Use `summary(wf)$category_use` to check the step status.
#'   Select `"raters"` explicitly for the earlier workflow screen.
#'   Other workflow tables include `"dff"`, `"dff_pairwise"`, `"drift"`,
#'   `"testlet"` and the planning tables `"g_study"` and `"d_study"`.
#'   A G-study defaults to `"g_study"`. For a standalone testlet model
#'   use `"variance"` for variance components. A drift model defaults to
#'   `"severity"` and also supports `"rater_drift"`. See the method
#'   signatures for each object's available tables.
#' @param conf.level Nominal level for supported intervals (default `0.95`).
#' Extracting stored DFF and D-study tables does not recompute intervals.
#' @param use_real_se Defaults to `FALSE`. When `TRUE`, facet, rater and
#'   person `std.error` and intervals use `RealSE` instead of `ModelSE`.
#'   Steps and slopes always default to `ModelSE`.
#' @param fit_method For facets or persons from a fit, use posterior integration
#'   for MML and plug-in statistics otherwise, or select a basis explicitly.
#'   Workflows use the choice in [step_mfrm_diagnose()].
#' @param se_type For an ordinary fit or a workflow calibration, choose
#' `"model"`, `"real"` (facets and persons) or `"sandwich"`
#' (MML structural parameters). This overrides `use_real_se`.
#' Inspect `interval_basis` and `interval.se` for those tables.
#' Standalone testlet models allow model or sandwich intervals for
#' structural parameters and use posterior SD for persons.
#' Drift models accept `"total"` or `"conditional"`.
#' @details
#' \subsection{Reading uncertainty}{
#'   Look at `interval_basis` and `interval.se` before quoting limits.
#'   Use `inference_reason` to investigate a withheld interval.
#'   In the standard person table, `calibration_status` can be ready while
#'   `person_interval_status` is review (verify the records), conditional
#'   (given the declared process), withheld, fixed by design or not assessed.
#'   An unresolved record review changes a ready person `inference_status`
#'   to `review_required` without erasing a conditional interval.
#'   Check [glance()] for the separate review of person intervals and
#'   inspect `person_intervals$by_person` on the fit. Model-based EAP
#'   intervals condition on calibration. Use [mfrm_contrasts()] to compare
#'   raters with their covariance.
#'
#'   Intervals follow `confint()`, including
#'   exponentiated log-slope intervals for GPCM. Check inference status and reason.
#'   For slopes, `family_gm` is the unweighted geometric mean across all levels
#'   of the same facet. Divide the fitted slope by this mean to obtain
#'   `relative_slope`. A ratio above one indicates a steeper response within
#'   that family. It does not establish rater quality. The `scale_constraint`
#'   column describes the fitted unit. SEs and intervals refer to the fitted
#'   slope only. Sparse assignments can reduce interval coverage.
#'   A calibration hold normally gives missing limits. When weak scale identification is
#'   the only issue in unpenalized GMFRM JML with joint information, structural
#'   Wald intervals are shown with a warning for review. Fixed person
#'   abilities and fixed facet locations retain their specified values, with
#'   `fixed_by_design` status and missing standard errors and interval limits.
#'   Point estimates and SE columns remain descriptive outputs.
#'
#'   For a drift fit, `conf.low` and `conf.high` describe one severity.
#'   Use `change_std.error` for the difference from the first occasion and
#'   `confint(fit, "contrasts")` for its limits. The `change_basis` column
#'   names the model. In `tidy(wf, "drift")` read `ChangeSE` and `ChangeBasis`.
#' }
#' \subsection{Distinguishing fit from location}{
#' For raters, facets and persons, check `fit_basis` before comparing
#' `infit_mnsq`, `infit_zstd`, `outfit_mnsq` and `outfit_zstd`. These use the
#' selected method. The `plugin_` columns use one ability estimate per person.
#' The `post_` columns integrate over each person's posterior distribution
#' under MML. Unavailable values stay missing. Real SE uses plug-in Infit.
#'
#' A fit flag alone cannot establish bias. For workflow raters,
#' `screen_flagged` is `TRUE` for a fit or location flag, `FALSE` for
#' no flag and `NA` for an unresolved screen. The `flag` column
#' describes that decision (`"No fit flag (location N/A)"` when five or fewer
#' finite raters are present), and `location_screen` reports the location
#' rule status separately. Interval availability is reported separately.
#' }
#' \subsection{Planning tables}{
#'   Univariate urGENOVA and REML G-study variance tables include
#'   `conf.low`, `conf.high` and `interval_status`. See [mfrm_g_study()]
#'   for the approximation and the reporting guard below one degree of freedom.
#' }
#' @seealso [glance()] for a one-row overview, [augment()] for individual
#'   ratings and [format_mfrm_table()] for rounded presentation tables.
#' @param ... Reserved for other methods. Omit for these objects.
#' @return A tibble for the selected component when available. A workflow needs
#' diagnosis for `"raters"`. Absent DFF results give an empty table.
#' Before the G-study step, `"g_study"` gives an empty table and
#' `"d_study"` gives `NULL`.
#' @examples
#' ratings <- load_mfrmr_data("example_core")
#' wf <- mfrm_analysis(ratings, "Person", c("Rater", "Criterion"), "Score",
#'   rating_min = 1, rating_max = 4)
#' head(tidy(wf, "persons")[c("term", "calibration_status", "person_interval_status",
#'                              "inference_reason")])
#' # The calibration includes both raters and criteria.
#' facets <- tidy(wf, "facets")
#' table(facets$facet)
#' # Compare the diagnostic decision and the status of each interval.
#' raters <- tidy(wf, component = "raters")
#' raters[c("term", "estimate", "higher_estimate", "interval_basis", "conf.low", "conf.high",
#'          "inference_status", "inference_reason")]
#' raters[c("term", "fit_basis", "infit_mnsq", "location_screen", "flag")]
#' # Four raters cannot trigger the location rule. Check the fit screen separately.
#' table(raters$screen_flagged, useNA = "always")
#' glance(wf)[c("flagged_raters", "evaluated_raters", "unavailable_raters")]
#' head(augment(wf)[c("Rater", "StdResidual", "UnexpectedFlag")])
#' @order 1
#' @name tidy
#' @importFrom generics tidy
#' @export
generics::tidy

#' Check the design, inference status and reliability in one row
#'
#' Use `glance(wf)` on a workflow or `glance(fit)` on a fitted model.
#' First check the number of ratings used and the estimator. Then check
#' whether calibration and individual intervals each have enough support.
#' For a planning study, compare the coefficients `G` and `Phi`.
#'
#' @details
#' \subsection{Interpreting readiness}{
#' For a measurement fit or workflow, `inference_ready` refers to calibration.
#' Read `person_interval_status` and `person_interval_reason` separately.
#' A conditional or review status does not guarantee an interval for
#' every person. Inspect `person_intervals$by_person` on the fit.
#' If manual EAP integration is unverified, check the saved settings
#' and `person_quadrature_check`. A partial hold requires review.
#' If all free EAPs are affected, their intervals are withheld. Overall
#' EAP reliability is unavailable when any required check is missing or fails.
#' It requires at least two freely scored persons with verified posterior
#' precision for the whole group. Fixed ability anchors are excluded.
#' If `inference_ready` is false, inspect `summary(x)$readiness` on the
#' workflow or measurement fit. Record the estimator and scoring rule.
#'
#' }
#' \subsection{Choosing a reliability coefficient}{
#' Available fields depend on the object. For the workflow, `eap_reliability`
#' summarizes latent scores. The observed-score `g_coef` and `phi_coef`
#' address relative and absolute decisions under the G-study design.
#' For a G-study object the columns are `G` and `Phi`. Its `AIC` and `BIC`
#' require a finite REML log likelihood. For a measurement fit use `AIC(x)`
#' and `BIC(x)` directly.
#' }
#' \subsection{Counting flags}{
#' For a diagnosed workflow, `evaluated_raters` and `unavailable_raters`
#' partition the panel. `evaluated_ratings` and `unavailable_ratings`
#' partition retained rows by whether a standardized residual is finite.
#' `flagged_raters` and `unexpected_ratings` are missing when their
#' respective denominators are zero. All six counts are missing before diagnosis.
#' }
#' @seealso [tidy()] for the affected parameters, [augment()] for individual
#'   records and [step_mfrm_diagnose()] for the screening rules.
#'
#' @param x A `tidymfrm`, `mfrm_fit`, `mfrm_gtheory`, `mfrm_testlet`, or `mfrm_drift` object.
#' @param ... Reserved for other methods. Omit for these objects.
#' @return A single-row \ifelse{latex}{\code{tibble::tibble()}}{\code{\link[tibble:tibble]{tibble::tibble()}}}. For a fit
#'   or workflow, `model` is the API code and
#'   `model_label` is the display name, including GMFRM discrimination facets.
#' @examples
#' ratings <- load_mfrmr_data("example_core")
#' wf <- mfrm_analysis(ratings, "Person", c("Rater", "Criterion"), "Score",
#'   rating_min = 1, rating_max = 4)
#' # Review connectivity, convergence and readiness separately.
#' audit <- glance(wf)
#' audit[c("method", "score_method", "n_obs", "n_person", "connected",
#'         "converged", "inference_status")]
#' # The fit is ready here, but the scoring plan and dependence are undocumented.
#' audit$person_interval_status
#' audit$person_interval_reason
#' table(wf$fit$person_intervals$by_person$IntervalStatus, useNA = "always")
#' audit[c("unexpected_ratings", "evaluated_ratings", "unavailable_ratings")]
#' stopifnot(audit$evaluated_ratings + audit$unavailable_ratings == audit$n_obs)
#' # These address different definitions of reliability.
#' glance(wf$fit)[c("model_label", "eap_reliability")]
#' glance(wf$gtheory)[c("method_code", "G", "Phi")]
#' @order 1
#' @name glance
#' @importFrom generics glance
#' @export
generics::glance

#' Trace unexpected scores to individual rating records
#'
#' Supply a fitted model or calibrated workflow to recover the observed
#' and expected score for each retained rating. Start with `UnexpectedFlag`
#' and use `.row_id` on a workflow to locate the original record. A large
#' residual calls for review of the response and its scoring context.
#'
#' @details
#' `Residual` is `Observed - Expected` in rubric points. `ObsProb` is the
#' fitted probability of the observed category. `UnexpectedFlag` marks
#' an absolute standardized Pearson residual of at least 2. Use
#' `which(rows$UnexpectedFlag)` to select flagged rows. A nonfinite
#' standardized residual leaves the flag missing. Use
#' `is.na(rows$UnexpectedFlag)` to count those rows separately.
#' With a provisional calibration, residuals describe that provisional fit.
#' @seealso [glance()] for evaluated and unavailable counts after diagnosis
#'   and [stats::predict()] for predictions at specified ability levels.
#' @param x A `tidymfrm` or `mfrm_fit` object.
#' @param ... Reserved for other methods. Omit for these objects.
#' @return A tibble with one row per retained rating.
#'   `.row_id` indexes the workflow input or, for a fit alone, the retained
#'   table. `.calibration_row` indexes the original calibration input when
#'   available. If a metric name collides with an input column, inspect
#'   `attr(rows, "metric_cols")` for its actual name. With `rating_levels`,
#'   `ModelSD` uses category probabilities and original grades. `StdResidual`
#'   uses ordered category indices, so `Residual / ModelSD` can differ with
#'   unequal grade spacing. Otherwise `ModelSD` is recovered
#'   from the residual ratio and is missing when the standardized residual
#'   is nonfinite or effectively zero.
#' @examples
#' ratings <- load_mfrmr_data("example_core")
#' wf <- mfrm_analysis(ratings, "Person", c("Rater", "Criterion"), "Score",
#'   rating_min = 1, rating_max = 4)
#' rows <- augment(wf)
#' # Look up records for review. A positive residual means a higher score than fitted.
#' flagged <- which(rows$UnexpectedFlag)
#' head(rows[flagged, c(".row_id", "Rater", "Observed", "Expected",
#'                      "StdResidual", "ObsProb")])
#' table(rows$UnexpectedFlag, useNA = "always")
#' # The same calibration reproduces the fitted scores in retained order.
#' stopifnot(isTRUE(all.equal(rows$Observed, ratings$Score[rows$.row_id])),
#'           isTRUE(all.equal(rows$Expected, augment(wf$fit)$Expected)),
#'           isTRUE(all.equal(rows$Residual, rows$Observed - rows$Expected)))
#' @order 1
#' @name augment
#' @importFrom generics augment
#' @export
generics::augment

.mfrm_tidy_fit_indices <- function(df, basis) {
  selected <- .mfrm_on_fit_basis(df, basis)
  missing <- rep(NA_real_, nrow(df))
  tibble::tibble(
    fit_basis = selected$FitBasis,
    infit_mnsq = selected$InfitMnSq, infit_zstd = selected$InfitZSTD,
    outfit_mnsq = selected$OutfitMnSq, outfit_zstd = selected$OutfitZSTD,
    plugin_infit_mnsq = selected[["PluginInfitMnSq"]] %||% selected$InfitMnSq,
    plugin_infit_zstd = selected[["PluginInfitZSTD"]] %||% selected$InfitZSTD,
    plugin_outfit_mnsq = selected[["PluginOutfitMnSq"]] %||% selected$OutfitMnSq,
    plugin_outfit_zstd = selected[["PluginOutfitZSTD"]] %||% selected$OutfitZSTD,
    post_infit_mnsq = df[["PostInfitMnSq"]] %||% missing,
    post_infit_zstd = df[["PostInfitZSTD"]] %||% missing,
    post_outfit_mnsq = df[["PostOutfitMnSq"]] %||% missing,
    post_outfit_zstd = df[["PostOutfitZSTD"]] %||% missing
  )
}

#' @order 2
#' @rdname tidy
#' @export
tidy.tidymfrm <- function(x,
                          component = c("facets", "raters", "persons", "steps", "slopes",
                                        "population", "explanatory", "interactions",
                                        "g_study", "d_study", "dff", "dff_pairwise", "drift", "testlet", "category_use"),
                          conf.level = 0.95,
                          use_real_se = FALSE,
                          ..., se_type = NULL) {
  if (...length()) .mfrm_unused_arguments("tidy()", ...names(),
    "Use `component` for the table, `se_type` for the interval basis and `conf.level` for coverage.")
  if (!is.logical(use_real_se) || is.object(use_real_se) || !is.null(dim(use_real_se)) ||
      length(use_real_se) != 1L || is.na(use_real_se)) {
    stop("`use_real_se` must be TRUE or FALSE.", call. = FALSE)
  }
  if (missing(component)) .mfrm_facet_default_note()
  component <- match.arg(component)
  if (is.null(x$fit) && component %in% c("facets", "persons", "steps", "slopes", "population", "explanatory", "interactions"))
    stop("Run `step_mfrm_measure()` before extracting calibration results.", call. = FALSE)
  x <- .tidymfrm_refresh(x)

  if (component == "category_use") {
    if (is.null(x$fit)) stop("Run step_mfrm_measure() before extracting category use.", call. = FALSE)
    return(tibble::as_tibble(.mfrm_category_use(x$fit, x$spec$rater_facet, detail = TRUE)))
  }
  if (component %in% c("raters", "facets", "persons") && missing(use_real_se) &&
      is.null(se_type) && !is.null(x$fit)) {
    note <- .mfrm_interval_migration(.mfrm_calibration_version(x$fit))
    if (length(note)) message(note)
  }
  if (component == "raters") {
    if (is.null(x$diagnostics)) stop("No rater diagnostics found; run `step_mfrm_diagnose()`.", call. = FALSE)
    rt <- x$diagnostics$raters
    facets <- tidy.mfrm_fit(x$fit, "facets", conf.level, use_real_se, se_type = se_type)
    facets <- facets[facets$facet == x$spec$rater_facet, ]
    interval <- facets[match(rt$Level, facets$term), ]
    return(tibble::tibble(
      facet = rt$Facet,
      term = rt$Level,
      estimate = interval$estimate,
      std.error = interval$std.error,
      real.se = interval$real.se,
      sandwich.se = interval$sandwich.se, interval.se = interval$interval.se, interval_basis = interval$interval_basis,
      conf.low = interval$conf.low, conf.high = interval$conf.high,
      inference_status = interval$inference_status, inference_reason = interval$inference_reason,
      fair_m = interval$fair_m,
      .mfrm_tidy_fit_indices(rt, x$diagnostics$fit_method),
      observed_sd = rt$SDScore,
      observed_min = rt$ObservedMin,
      observed_max = rt$ObservedMax,
      at_minimum = rt$AtMinimum,
      at_maximum = rt$AtMaximum,
      score_pattern = rt$ScorePattern,
      location_screen = rt$LocationScreenStatus %||% rep(NA_character_, nrow(rt)),
      mnsq_flagged = rt$MnSqFlagged,
      joint_fit_flagged = rt$JointFitFlagged,
      mnsq_reason = rt$MnSqReason,
      joint_fit_reason = rt$JointFitReason,
      screen_flagged = rt$ScreenFlagged,
      flag = rt$DiagnosticFlag,
      action = rt$RecommendedAction,
      component_id = if ("ComponentId" %in% names(rt)) rt$ComponentId else interval$component_id,
      element_status = if ("ElementStatus" %in% names(rt)) rt$ElementStatus else interval$element_status,
      higher_estimate = interval$higher_estimate,
      higher_toward = interval[["higher_toward"]]
    ))
  }
  if (component %in% c("facets", "persons", "steps", "slopes", "population", "explanatory", "interactions")) {
    return(tidy.mfrm_fit(x$fit, component = component, conf.level = conf.level, use_real_se = use_real_se,
                         se_type = se_type, fit_method = if (component %in% c("facets", "persons"))
                           x$diagnostics$fit_method %||% "auto" else "auto"))
  }
  if (!is.null(se_type)) stop("se_type selects calibration intervals for raters, facets, persons, steps, slopes, population, explanatory or interactions.", call. = FALSE)
  if (component %in% c("g_study", "d_study") && is.null(x$gtheory) && !is.null(x$gtheory_reason))
    message(x$gtheory_reason)
  if (component == "g_study") {
    return(if (is.null(x$gtheory)) tibble::tibble() else tidy(x$gtheory, conf.level = conf.level))
  }
  if (component == "d_study") {
    if (!is.null(x$gtheory) && .mfrm_reference_only(x$gtheory)) message(.mfrm_reference_note)
    return(x$gtheory$d_study)
  }
  if (component == "dff") {
    if (is.null(x$diagnostics$dff)) return(tibble::tibble())
    return(x$diagnostics$dff)
  }
  if (component == "dff_pairwise") {
    if (is.null(x$diagnostics$dff_pairwise)) return(tibble::tibble())
    return(x$diagnostics$dff_pairwise)
  }
  if (component == "drift") {
    dr <- x[["drift"]]
    if (is.null(dr)) return(tibble::tibble())
    return(tibble::as_tibble(as.data.frame(dr, component = "severity")))
  }
  if (component == "testlet") {
    tl <- x[["testlet"]]
    if (is.null(tl)) return(tibble::tibble())
    return(tidy.mfrm_testlet(tl, component = "variance", conf.level = conf.level))
  }
}

#' @order 2
#' @rdname tidy
#' @export
tidy.mfrm_fit <- function(x, component = c("facets", "persons", "steps", "slopes", "population", "explanatory", "interactions"),
    conf.level = 0.95, use_real_se = FALSE,
    ..., se_type = NULL, fit_method = c("auto", "posterior", "plugin")) {
    if (...length()) .mfrm_unused_arguments("tidy()", ...names(),
        "Use `component` for the table, `se_type` for the interval basis and `conf.level` for coverage.")
    if (!is.logical(use_real_se) || is.object(use_real_se) || !is.null(dim(use_real_se)) ||
        length(use_real_se) != 1L || is.na(use_real_se)) {
        stop("`use_real_se` must be TRUE or FALSE.", call. = FALSE)
    }
    .mfrm_validate_fit(x)
    component <- match.arg(component)
    fit_method <- match.arg(fit_method)
    if (component %in% c("facets", "persons")) {
        fm <- .mfrm_resolve_fit_method(x$facets, x$method, fit_method)
    } else if (fit_method != "auto") {
        stop("Use `fit_method` with `component = 'facets'` or `'persons'`.", call. = FALSE)
    }
    explicit <- !is.null(se_type)
    if (!explicit && missing(use_real_se) && component %in% c("facets", "persons")) {
        note <- .mfrm_interval_migration(.mfrm_calibration_version(x))
        if (length(note)) message(note)
    }
    basis <- if (explicit) match.arg(se_type, c("model", "real", "sandwich")) else
        if (isTRUE(use_real_se) && component %in% c("facets", "persons")) "real" else "model"
    interval <- .mfrm_parameter_table(x, component, basis, conf.level)
    readiness <- .mfrm_readiness(x)
    pick_std_error <- function(mod_se, real_se = NULL, sw_se = NULL) {
        if (readiness$ready) return(interval$SE)
        switch(basis, model = mod_se, real = real_se, sandwich = sw_se)
    }
    status <- rep(readiness$status, nrow(interval))
    reason <- rep(paste(readiness$reason_codes, collapse = "; "), nrow(interval))
    unavailable <- readiness$ready & interval$Status != "Estimated"
    status[unavailable] <- "unavailable"
    reason[unavailable] <- interval$Status[unavailable]
    fixed <- interval$Status == "fixed_by_design" | startsWith(interval$Status, "Fixed by constraint")
    status[fixed] <- "fixed_by_design"
    reason[fixed] <- paste(c("fixed_by_design", readiness$reason_codes), collapse = "; ")
    if (component == "population") {
        tb <- .mfrm_check_facet_sandwich(x)$population$table
        mod_se <- if (!is.null(tb)) tb$ModelSE else rep(NA_real_, nrow(interval))
        sw_se <- if (!is.null(tb)) tb$SandwichSE else rep(NA_real_, nrow(interval))
        mod_se[fixed] <- sw_se[fixed] <- NA_real_
        reason[fixed] <- ifelse(interval$Level[fixed] == "SD", "population_variance_fixed", "population_mean_fixed")
        return(tibble::tibble(term = interval$Level, parameter = interval$Parameter, scale = interval$Scale,
            estimate = interval$Estimate, std.error = pick_std_error(mod_se, sw_se = sw_se),
            sandwich.se = sw_se, interval.se = interval$SE, interval_basis = basis,
            conf.low = interval$Lower, conf.high = interval$Upper,
            inference_status = status, inference_reason = reason))
    }
    if (component == "explanatory") {
        ex <- .mfrm_checked_explanatory(x, readiness)
        if (is.null(ex) || nrow(ex) == 0L) return(tibble::tibble())
        return(tibble::tibble(facet = ex$Facet, term = ex$Term, estimate = ex$Estimate,
            std.error = pick_std_error(ex$ModelSE, sw_se = ex$SandwichSE), sandwich.se = ex$SandwichSE,
            interval.se = interval$SE, interval_basis = basis, conf.low = interval$Lower, conf.high = interval$Upper,
            inference_status = status, inference_reason = reason))
    }
    if (component == "interactions") {
        it <- .mfrm_checked_interactions(x, readiness)
        if (is.null(it) || nrow(it) == 0L) return(tibble::tibble())
        return(tibble::tibble(interaction = it$Interaction, level_a = it$LevelA, level_b = it$LevelB,
            term = interval$Level, estimate = it$Estimate,
            std.error = pick_std_error(it$ModelSE, sw_se = it$SandwichSE), sandwich.se = it$SandwichSE,
            interval.se = interval$SE, interval_basis = basis, conf.low = interval$Lower, conf.high = interval$Upper,
            inference_status = status, inference_reason = reason))
    }
    if (component == "slopes") {
        sl <- .mfrm_slope_display(x, readiness)
        if (is.null(sl) || nrow(sl) == 0L)
            return(tibble::tibble())
        return(tibble::tibble(facet = sl$Facet, term = sl$Level, estimate = sl$Estimate, log.estimate = sl$LogEstimate,
            std.error = pick_std_error(sl$ModelSE, sw_se = sl$SandwichSE), sandwich.se = sl$SandwichSE, interval.se = interval$SE, interval_basis = basis, conf.low = interval$Lower, conf.high = interval$Upper,
            inference_status = status, inference_reason = reason, formula = sl$Formula,
            family_gm = sl$FamilyGM, relative_slope = sl$RelativeSlope, scale_constraint = sl$ScaleConstraint))
    }
    if (component == "facets") {
        fc <- .mfrm_report_facet_locations(x)
        lf <- readiness$local$facets
        idx_l <- if (!is.null(lf) && nrow(lf) == nrow(fc)) seq_len(nrow(fc)) else
            vapply(seq_len(nrow(fc)), function(i) {
                m <- which(lf$Facet == fc$Facet[i] & lf$Level == fc$Level[i])
                if (length(m)) m[1L] else NA_integer_
            }, integer(1))
        el_st <- if (!is.null(lf) && nrow(lf)) ifelse(is.na(idx_l), NA_character_, lf$ElementStatus[idx_l]) else rep(NA_character_, nrow(fc))
        cid <- if (!is.null(lf) && nrow(lf)) ifelse(is.na(idx_l), NA_integer_, lf$ComponentId[idx_l]) else rep(1L, nrow(fc))
        fc_with_st <- fc
        fc_with_st$ElementStatus <- el_st
        mask_info <- .mfrm_boundary_origin_rows(x, fc_with_st)
        mask_f <- mask_info$unest | mask_info$shifted
        est_out <- fc$Estimate
        se_out <- pick_std_error(fc$ModelSE, fc$RealSE, fc$SandwichSE)
        ise_out <- interval$SE
        lo_out <- interval$Lower
        hi_out <- interval$Upper
        if (any(mask_f)) {
            est_out[mask_f] <- NA_real_
            se_out[mask_f] <- NA_real_
            ise_out[mask_f] <- NA_real_
            lo_out[mask_f] <- NA_real_
            hi_out[mask_f] <- NA_real_
        }
        return(tibble::tibble(facet = fc$Facet, term = fc$Level, estimate = est_out, std.error = se_out,
            real.se = fc$RealSE, sandwich.se = fc$SandwichSE, interval.se = ise_out, interval_basis = basis, conf.low = lo_out, conf.high = hi_out, inference_status = status,
            inference_reason = reason, element_status = el_st, component_id = as.integer(cid), fair_m = fc$FairM, .mfrm_tidy_fit_indices(fc, fm),
            higher_toward = if (!is.null(x[["direction"]])) ifelse(fc$Sign < 0, x$direction$low_label, x$direction$high_label),
            higher_estimate = .mfrm_bias_direction(fc$Sign %||% rep(NA_real_, nrow(fc)))))
    }
    if (component == "persons") {
        pt <- .mfrm_fair_person_output(x, readiness = readiness)
        records <- .mfrm_glance_person(x, readiness)
        available <- is.finite(interval$Lower) & is.finite(interval$Upper)
        review <- status == "ready" & records$status != "conditional"
        status[review] <- "review_required"
        reason[review] <- if (is.na(records$reason)) "rating_records_not_assessed" else records$reason
        cid_p <- if ("ComponentId" %in% names(pt)) pt$ComponentId else if ("Subset" %in% names(pt)) pt$Subset else rep(1L, nrow(pt))
        return(tibble::tibble(term = pt$Person, estimate = pt$Estimate, std.error = pick_std_error(pt$ModelSE, pt$RealSE), real.se = pt$RealSE,
            wle = pt$WLE, wle.se = pt$WLE_SE, interval.se = interval$SE, interval_basis = basis, conf.low = interval$Lower, conf.high = interval$Upper, inference_status = status,
            inference_reason = reason, component_id = as.integer(cid_p), fair_m = pt$FairM, .mfrm_tidy_fit_indices(pt, fm),
            extreme_flag = pt$ExtremeFlag, calibration_status = readiness$status,
            higher_toward = x[["direction"]]$high_label,
            person_interval_status = ifelse(fixed, "fixed_by_design",
                ifelse(available, records$status, "withheld"))))
    }
    st <- .mfrm_refresh_steps(x)$steps
    tibble::tibble(scale = st$ScaleLevel, step = st$Step, estimate = st$Estimate, std.error = pick_std_error(st$ModelSE, sw_se = st$SandwichSE %||% rep(NA_real_, nrow(st))),
        interval.se = interval$SE, interval_basis = basis, conf.low = interval$Lower, conf.high = interval$Upper, inference_status = status, inference_reason = reason)
}

#' @order 2
#' @rdname tidy
#' @usage \method{tidy}{mfrm_gtheory}(
#'   x, component = c("g_study", "d_study"), conf.level = 0.95, ...)
#' @export
tidy.mfrm_gtheory <- function(x, component = c("g_study", "d_study"), conf.level = 0.95, ...) {
  .mfrm_validate_gstudy(x)
  if (!x$method_code %in% c("urgenova", "reml")) {
    component <- match.arg(component)
    if (component == "d_study") {
        if (.mfrm_reference_only(x)) message(.mfrm_reference_note)
        return(tibble::as_tibble(.mfrm_set_gstudy_targets(x)$d_study))
    }
    rows <- lapply(names(x$components), function(source) {
      m <- x$components[[source]]
      ij <- which(upper.tri(m, diag = TRUE), arr.ind = TRUE)
      data.frame(Component = source, Score1 = rownames(m)[ij[,1L]],
        Score2 = colnames(m)[ij[,2L]], Estimate = m[ij],
        interval_status = "not_requested", stringsAsFactors = FALSE)
    })
    return(tibble::as_tibble(do.call(rbind, rows)))
  }
  component <- match.arg(component)
  x <- .mfrm_refresh_gstudy(x)
  if (component == "d_study") return(tibble::as_tibble(x$d_study))
  ci <- stats::confint(x, level = conf.level, component = "variance_components")
  out <- tibble::as_tibble(x$variance_components)
  out$conf.low <- ci[, 1L]
  out$conf.high <- ci[, 2L]
  out$interval_status <- unname(attr(ci, "status", exact = TRUE))
  out
}

.mfrm_glance_person <- function(fit, readiness) {
    review <- fit[["person_intervals"]]
    hold <- .mfrm_person_record_hold(fit)
    status <- review$status %||% "not_assessed"
    reasons <- review$reason_codes
    if (inherits(fit, "mfrm_fit")) {
        pending <- .mfrm_person_quadrature_blocked(fit)
        if (any(pending)) {
            if (all(pending[.mfrm_integrated_persons(fit)])) status <- "withheld"
            else if (status != "withheld") status <- "review"
            reasons <- unique(c(reasons, "person_quadrature_not_verified"))
        }
    }
    if (nzchar(hold) || identical(readiness$ready, FALSE)) {
        status <- "withheld"
        reasons <- unique(c(reasons, if (nzchar(hold)) strsplit(hold, "; ", fixed = TRUE)[[1L]],
                            readiness$reason_codes))
    }
    list(status = status, reason = if (length(reasons)) paste(reasons, collapse = "; ") else NA_character_)
}

#' @order 2
#' @rdname glance
#' @export
glance.tidymfrm <- function(x, ...) {
  x <- .tidymfrm_refresh(x)
  fit_summary <- if (!is.null(x$fit)) .mfrm_workflow_overview(x$fit)
  readiness <- fit_summary$readiness
  records <- .mfrm_glance_person(x$fit, readiness)
  dg <- x$diagnostics
  raters <- dg$raters$ScreenFlagged
  ratings <- .tidymfrm_obs_col(dg$observations, "UnexpectedFlag")
  tibble::tibble(
    model = if (!is.null(x$fit)) x$fit$model else NA_character_,
    method = if (!is.null(x$fit)) x$fit$method else NA_character_,
    score_method = if (!is.null(x$fit)) .mfrm_person_scoring_label(x$fit) else NA_character_,
    n_obs = x$connectivity$n_obs,
    n_person = x$connectivity$n_person,
    connected = x$connectivity$connected,
    n_subsets = x$connectivity$n_subsets,
    converged = if (!is.null(x$fit)) x$fit$converged else NA,
    inference_ready = if (!is.null(readiness)) readiness$ready else NA,
    inference_status = if (!is.null(readiness)) readiness$status else "not_assessed",
    logLik = if (!is.null(x$fit)) x$fit$loglik else NA_real_,
    eap_reliability = .mfrm_eap_reliability(x$fit, readiness),
    g_coef = if (!is.null(x$gtheory)) x$gtheory$g_study_summary$G else NA_real_,
    phi_coef = if (!is.null(x$gtheory)) x$gtheory$g_study_summary$Phi else NA_real_,
    flagged_raters = .mfrm_count_flags(raters),
    evaluated_raters = if (!is.null(dg)) sum(!is.na(raters)) else NA_integer_,
    unavailable_raters = if (!is.null(dg)) sum(is.na(raters)) else NA_integer_,
    unexpected_ratings = .mfrm_count_flags(ratings),
    evaluated_ratings = if (!is.null(dg)) sum(!is.na(ratings)) else NA_integer_,
    unavailable_ratings = if (!is.null(dg)) sum(is.na(ratings)) else NA_integer_,
    rating_range_source = .mfrm_rating_range_source(x$fit),
    elapsed_sec = x$elapsed_sec,
    model_label = if (!is.null(fit_summary)) .tidymfrm_model_label(x$fit, fit_summary) else NA_character_,
    person_interval_status = records$status, person_interval_reason = records$reason
  )
}

#' @order 2
#' @rdname glance
#' @export
glance.mfrm_fit <- function(x, ...) {
    .mfrm_validate_fit(x)
    fit_summary <- .mfrm_workflow_overview(x)
    readiness <- fit_summary$readiness
    records <- .mfrm_glance_person(x, readiness)
    tibble::tibble(model = x$model, method = x$method, score_method = .mfrm_person_scoring_label(x), n_obs = x$n_obs, n_person = x$n_person,
        connected = x$connectivity$connected, n_subsets = x$connectivity$n_subsets, converged = x$converged,
        inference_ready = readiness$ready, inference_status = readiness$status, logLik = x$loglik, eap_reliability = .mfrm_eap_reliability(x, readiness),
        rating_range_source = .mfrm_rating_range_source(x),
        elapsed_sec = x$elapsed_sec, model_label = .tidymfrm_model_label(x, fit_summary),
        person_interval_status = records$status, person_interval_reason = records$reason)
}

#' @order 2
#' @rdname glance
#' @export
glance.mfrm_gtheory <- function(x, ...) {
    .mfrm_validate_gstudy(x)
    if (x$method_code %in% c("anova", "minque0") && is.null(x$obs_component_denoms))
      x <- .mfrm_moment_observed(x)
    gs <- if (.mfrm_reml_failed(x)) .mfrm_withhold_reml(x$g_study_summary) else x$g_study_summary
    is_reml <- identical(x$method_code, "reml")
    ll <- if (is_reml) as.numeric(stats::logLik(x)) else NA_real_
    aic_v <- if (is_reml && is.finite(ll)) stats::AIC(x) else NA_real_
    bic_v <- if (is_reml && is.finite(ll)) stats::BIC(x) else NA_real_
    psd_proj <- if (!is.null(x$component_diagnostics) && "PSDProjected" %in% names(x$component_diagnostics)) {
        isTRUE(any(x$component_diagnostics$PSDProjected))
    } else FALSE
    tibble::tibble(
        method = x$method,
        method_code = x$method_code,
        n_obs = as.integer(x$n_obs),
        n_person = as.integer(x$n_person),
        G = as.numeric(gs$G[1L]),
        Phi = as.numeric(gs$Phi[1L]),
        RelSEM = as.numeric(gs$RelSEM[1L]),
        AbsSEM = as.numeric(gs$AbsSEM[1L]),
        logLik = ll,
        AIC = aic_v,
        BIC = bic_v,
        converged = if (is_reml) isTRUE(x$converged) else NA,
        psd_projected = psd_proj
    )
}

#' @order 2
#' @rdname augment
#' @export
augment.tidymfrm <- function(x, ...) {
  if (...length()) .mfrm_unused_arguments("augment()", ...names(),
    "For predictions on new rows use predict(x, newdata = ...).")
  x <- .tidymfrm_refresh_design(x)
  x <- .tidymfrm_check_diagnostics(x)
  if (!is.null(x$diagnostics$observations)) {
    return(x$diagnostics$observations)
  }
  if (is.null(x$fit)) stop("Run `step_mfrm_measure()` before `augment()`.", call. = FALSE)
  .tidymfrm_observation_residuals(x$data, x$spec$person, x$spec$facets, x$spec$score, x$fit)
}

#' @order 2
#' @rdname augment
#' @export
augment.mfrm_fit <- function(x, ...) {
  if (...length()) .mfrm_unused_arguments("augment()", ...names(),
    "For predictions on new rows use predict(x, newdata = ...).")
  .mfrm_validate_fit(x)
  enc <- x$encoding
  if (is.null(enc$retained_data))
    stop("Calibration does not retain observation rows for augment().", call. = FALSE)
  .tidymfrm_observation_residuals(.mfrm_original_ratings(enc), enc$person_col, enc$base_facets, enc$score_col, x)
}
