# ==============================================================================
# Tidy Extractors: tidy(), glance(), augment()
# ==============================================================================

#' Tidy a Many-Facet Model or Workflow Object
#'
#' Extracts tidy `tibble` summaries of parameters, rater diagnostics, persons,
#' thresholds, GPCM discrimination slopes, dynamic rater drift, or generalizability studies.
#'
#' @param x A `tidymfrm`, `mfrm_fit`, or `mfrm_gtheory` object.
#' @param component Component to extract: `"raters"`, `"facets"`, `"persons"`,
#'   `"steps"`, `"slopes"`, `"g_study"`, `"d_study"`, `"dff"`, or `"drift"`.
#' @param conf.level Confidence level for Wald intervals (default `0.95`).
#' @param use_real_se With the default TRUE, facet and person intervals use RealSE.
#'   Steps and slopes default to ModelSE.
#' @param se_type Optional explicit calibration interval basis: `"model"`,
#'   `"real"` (facets and persons) or `"sandwich"` (MML structural parameters).
#'   This takes precedence over `use_real_se`. With an explicit selector,
#'   `std.error` reports the selected SE. Otherwise it retains the historical
#'   ModelSE. `interval.se` and `interval_basis` always identify the interval.
#' @details Intervals use the public `confint()` contract, including
#'   exponentiated log-slope intervals for GPCM. Check inference status and reason.
#'   A review normally gives missing limits. When weak scale identification is
#'   the only issue in unpenalized GMFRM JML with joint information, structural
#'   Wald intervals are shown with a warning for review. Fixed person abilities and fixed facet locations retain their specified values, with
#'   `fixed_by_design` status and missing standard errors and interval limits.
#'   Point estimates and SE columns remain descriptive outputs.
#' For workflow raters, `screen_flagged` is TRUE for a fit or location flag,
#' FALSE for no flag and NA for an unresolved screen. The `flag` column
#' describes that decision. Interval availability is reported separately.
#'   G-Study tables include `conf.low`, `conf.high`, and `interval_status`;
#'   see [mfrm_g_study()] for the approximation and reporting guard.
#' @param ... Additional arguments (unused).
#' @return A \ifelse{latex}{\code{tibble::tibble()}}{\code{\link[tibble:tibble]{tibble::tibble()}}}.
#' @examples
#' # Saved JML calibration of example_core; see fit_mfrm() for estimation.
#' saved <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))
#' ratings <- load_mfrmr_data(saved$dataset)
#' wf <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score",
#'                     fit = saved$fit) |>
#'   step_mfrm_diagnose()
#' tidy(wf, component = "raters")
#' glance(wf)
#' head(augment(wf))
#' @name tidy
#' @importFrom generics tidy
#' @export
generics::tidy

#' Glance at a Single-Row Summary of a Many-Facet Workflow or Fit
#'
#' Returns a one-row `tibble` summarizing graph connectivity, model convergence and inference readiness,
#' information criteria, latent EAP reliability, observed-score `G` and `Phi`,
#' and flagged rater counts.
#' For a diagnosed workflow, `evaluated_raters` and `unavailable_raters`
#' partition the panel. `evaluated_ratings` and `unavailable_ratings`
#' partition retained rows by whether a standardized residual is finite.
#' `flagged_raters` and `unexpected_ratings` are missing when their
#' respective denominators are zero. All six counts are missing before diagnosis.
#'
#' @param x A `tidymfrm` or `mfrm_fit` object.
#' @param ... Additional arguments (unused).
#' @return A single-row \ifelse{latex}{\code{tibble::tibble()}}{\code{\link[tibble:tibble]{tibble::tibble()}}}. `model` is the API code and
#'   `model_label` is the display name, including GMFRM discrimination facets.
#' @examples
#' # Saved JML calibration of example_core; see fit_mfrm() for estimation.
#' saved <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))
#' ratings <- load_mfrmr_data(saved$dataset)
#' wf <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score",
#'                     fit = saved$fit)
#' glance(wf)
#' @name glance
#' @importFrom generics glance
#' @export
generics::glance

#' Augment Observation Rows with Expected Scores and Standardized Residuals
#'
#' Appends observation-level expected rubric scores, raw and standardized Pearson
#' residuals, observed category probabilities, and unexpected-response flags
#' (`|StdResidual| >= 2.0`) to the analyzed rating rows.
#' `UnexpectedFlag` is missing for a nonfinite standardized residual.
#' Use `which(rows$UnexpectedFlag)` to select flagged rows. Use
#' `is.na(rows$UnexpectedFlag)` to inspect unavailable cases.
#'
#' @param x A `tidymfrm` object.
#' @param ... Additional arguments (unused).
#' @return A \ifelse{latex}{\code{tibble::tibble()}}{\code{\link[tibble:tibble]{tibble::tibble()}}} of observation-level expectations and residuals. `.row_id` indexes workflow input and `.calibration_row` indexes calibration input (NA if unavailable).
#' @examples
#' # Saved JML calibration of example_core; see fit_mfrm() for estimation.
#' saved <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))
#' ratings <- load_mfrmr_data(saved$dataset)
#' wf <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score",
#'                     fit = saved$fit)
#' head(augment(wf))
#' @name augment
#' @importFrom generics augment
#' @export
generics::augment

#' @rdname tidy
#' @export
tidy.tidymfrm <- function(x,
                          component = c("raters", "facets", "persons", "steps", "slopes",
                                        "population", "explanatory", "interactions",
                                        "g_study", "d_study", "dff", "drift"),
                          conf.level = 0.95,
                          use_real_se = TRUE,
                          ..., se_type = NULL) {
  if (...length()) .mfrm_unused_arguments("tidy()", ...names(),
    "Use `component` for the table, `se_type` for the interval basis and `conf.level` for coverage.")
  component <- match.arg(component)
  x <- .tidymfrm_refresh(x)

  if (component == "raters") {
    if (is.null(x$diagnostics)) stop("No rater diagnostics found; run `step_mfrm_diagnose()`.", call. = FALSE)
    rt <- x$diagnostics$raters
    facets <- tidy.mfrm_fit(x$fit, "facets", conf.level, use_real_se, se_type = se_type)
    facets <- facets[facets$facet == x$spec$rater_facet, ]
    interval <- facets[match(rt$Level, facets$term), ]
    post_in_r <- if ("PostInfitMnSq" %in% names(rt)) rt$PostInfitMnSq else rep(NA_real_, nrow(rt))
    post_inz_r <- if ("PostInfitZSTD" %in% names(rt)) rt$PostInfitZSTD else rep(NA_real_, nrow(rt))
    post_out_r <- if ("PostOutfitMnSq" %in% names(rt)) rt$PostOutfitMnSq else rep(NA_real_, nrow(rt))
    post_outz_r <- if ("PostOutfitZSTD" %in% names(rt)) rt$PostOutfitZSTD else rep(NA_real_, nrow(rt))
    fbasis_r <- if ("FitBasis" %in% names(rt)) rt$FitBasis else rep(x$diagnostics$fit_method %||% "plugin", nrow(rt))
    return(tibble::tibble(
      facet = rt$Facet,
      term = rt$Level,
      estimate = rt$Estimate,
      std.error = interval$std.error,
      real.se = interval$real.se,
      sandwich.se = interval$sandwich.se, interval.se = interval$interval.se, interval_basis = interval$interval_basis,
      conf.low = interval$conf.low, conf.high = interval$conf.high,
      inference_status = interval$inference_status, inference_reason = interval$inference_reason,
      fair_m = rt$FairM,
      infit_mnsq = rt$InfitMnSq,
      infit_zstd = rt$InfitZSTD,
      outfit_mnsq = rt$OutfitMnSq,
      outfit_zstd = rt$OutfitZSTD,
      post_infit_mnsq = post_in_r,
      post_infit_zstd = post_inz_r,
      post_outfit_mnsq = post_out_r,
      post_outfit_zstd = post_outz_r,
      fit_basis = fbasis_r,
      observed_sd = rt$SDScore,
      observed_min = rt$ObservedMin,
      observed_max = rt$ObservedMax,
      at_minimum = rt$AtMinimum,
      at_maximum = rt$AtMaximum,
      score_pattern = rt$ScorePattern,
      screen_flagged = rt$ScreenFlagged,
      flag = rt$DiagnosticFlag,
      action = rt$RecommendedAction
    ))
  }
  if (component %in% c("facets", "persons", "steps", "slopes", "population", "explanatory", "interactions")) {
    return(tidy.mfrm_fit(x$fit, component = component, conf.level = conf.level, use_real_se = use_real_se, se_type = se_type))
  }
  if (!is.null(se_type)) stop("se_type selects calibration intervals for raters, facets, persons, steps, slopes, population, explanatory or interactions.", call. = FALSE)
  if (component == "g_study") {
    return(if (is.null(x$gtheory)) tibble::tibble() else tidy(x$gtheory, conf.level = conf.level))
  }
  if (component == "d_study") {
    return(x$gtheory$d_study)
  }
  if (component == "dff") {
    if (is.null(x$diagnostics$dff)) return(tibble::tibble())
    return(x$diagnostics$dff)
  }
  if (component == "drift") {
    dr <- x[["drift"]]
    if (is.null(dr)) return(tibble::tibble())
    return(tibble::as_tibble(as.data.frame(dr, component = "severity")))
  }
}

#' @rdname tidy
#' @export
tidy.mfrm_fit <- function(x, component = c("facets", "persons", "steps", "slopes", "population", "explanatory", "interactions"),
    conf.level = 0.95, use_real_se = TRUE,
    ..., se_type = NULL) {
    if (...length()) .mfrm_unused_arguments("tidy()", ...names(),
        "Use `component` for the table, `se_type` for the interval basis and `conf.level` for coverage.")
    .mfrm_validate_fit(x)
    component <- match.arg(component)
    explicit <- !is.null(se_type)
    basis <- if (explicit) match.arg(se_type, c("model", "real", "sandwich")) else
        if (use_real_se && component %in% c("facets", "persons")) "real" else "model"
    interval <- .mfrm_parameter_table(x, component, basis, conf.level)
    readiness <- .mfrm_readiness(x)
    status <- rep(readiness$status, nrow(interval))
    reason <- rep(paste(readiness$reason_codes, collapse = "; "), nrow(interval))
    unavailable <- readiness$ready & interval$Status != "Estimated"
    status[unavailable] <- "unavailable"
    reason[unavailable] <- interval$Status[unavailable]
    fixed <- interval$Status == "fixed_by_design" | startsWith(interval$Status, "Fixed by constraint")
    status[fixed] <- "fixed_by_design"
    reason[fixed] <- paste(c("fixed_by_design", readiness$reason_codes), collapse = "; ")
    if (component == "population") {
        tb <- x$population$table
        mod_se <- if (!is.null(tb)) tb$ModelSE else rep(NA_real_, nrow(interval))
        sw_se <- if (!is.null(tb)) tb$SandwichSE else rep(NA_real_, nrow(interval))
        mod_se[fixed] <- sw_se[fixed] <- NA_real_
        reason[fixed] <- ifelse(interval$Level[fixed] == "SD", "population_variance_fixed", "population_mean_fixed")
        return(tibble::tibble(term = interval$Level, parameter = interval$Parameter, scale = interval$Scale,
            estimate = interval$Estimate, std.error = if (explicit) interval$SE else mod_se,
            sandwich.se = sw_se, interval.se = interval$SE, interval_basis = basis,
            conf.low = interval$Lower, conf.high = interval$Upper,
            inference_status = status, inference_reason = reason))
    }
    if (component == "explanatory") {
        ex <- x$explanatory
        if (is.null(ex) || nrow(ex) == 0L) return(tibble::tibble())
        return(tibble::tibble(facet = ex$Facet, term = ex$Term, estimate = ex$Estimate,
            std.error = if (explicit) interval$SE else ex$ModelSE, sandwich.se = ex$SandwichSE,
            interval.se = interval$SE, interval_basis = basis, conf.low = interval$Lower, conf.high = interval$Upper,
            inference_status = status, inference_reason = reason))
    }
    if (component == "interactions") {
        it <- .mfrm_checked_interactions(x, readiness)
        if (is.null(it) || nrow(it) == 0L) return(tibble::tibble())
        return(tibble::tibble(interaction = it$Interaction, level_a = it$LevelA, level_b = it$LevelB,
            term = interval$Level, estimate = it$Estimate,
            std.error = if (explicit) interval$SE else it$ModelSE, sandwich.se = it$SandwichSE,
            interval.se = interval$SE, interval_basis = basis, conf.low = interval$Lower, conf.high = interval$Upper,
            inference_status = status, inference_reason = reason))
    }
    if (component == "slopes") {
        sl <- x$slopes
        if (is.null(sl) || nrow(sl) == 0L)
            return(tibble::tibble())
        return(tibble::tibble(facet = sl$Facet, term = sl$Level, estimate = sl$Estimate, log.estimate = sl$LogEstimate,
            std.error = if (explicit) interval$SE else sl$ModelSE, sandwich.se = sl$SandwichSE, interval.se = interval$SE, interval_basis = basis, conf.low = interval$Lower, conf.high = interval$Upper,
            inference_status = status, inference_reason = reason, formula = sl$Formula))
    }
    if (component == "facets") {
        fc <- .mfrm_report_facet_locations(x$facets, fixed)
        p_in <- if ("PostInfitMnSq" %in% names(fc)) fc$PostInfitMnSq else rep(NA_real_, nrow(fc))
        p_iz <- if ("PostInfitZSTD" %in% names(fc)) fc$PostInfitZSTD else rep(NA_real_, nrow(fc))
        p_ou <- if ("PostOutfitMnSq" %in% names(fc)) fc$PostOutfitMnSq else rep(NA_real_, nrow(fc))
        p_oz <- if ("PostOutfitZSTD" %in% names(fc)) fc$PostOutfitZSTD else rep(NA_real_, nrow(fc))
        return(tibble::tibble(facet = fc$Facet, term = fc$Level, estimate = fc$Estimate, std.error = if (explicit) interval$SE else fc$ModelSE,
            real.se = fc$RealSE, sandwich.se = fc$SandwichSE, interval.se = interval$SE, interval_basis = basis, conf.low = interval$Lower, conf.high = interval$Upper, inference_status = status,
            inference_reason = reason, fair_m = fc$FairM, infit_mnsq = fc$InfitMnSq, infit_zstd = fc$InfitZSTD,
            outfit_mnsq = fc$OutfitMnSq, outfit_zstd = fc$OutfitZSTD, post_infit_mnsq = p_in, post_infit_zstd = p_iz,
            post_outfit_mnsq = p_ou, post_outfit_zstd = p_oz))
    }
    if (component == "persons") {
        pt <- .mfrm_checked_persons(x)
        p_in <- if ("PostInfitMnSq" %in% names(pt)) pt$PostInfitMnSq else rep(NA_real_, nrow(pt))
        p_iz <- if ("PostInfitZSTD" %in% names(pt)) pt$PostInfitZSTD else rep(NA_real_, nrow(pt))
        p_ou <- if ("PostOutfitMnSq" %in% names(pt)) pt$PostOutfitMnSq else rep(NA_real_, nrow(pt))
        p_oz <- if ("PostOutfitZSTD" %in% names(pt)) pt$PostOutfitZSTD else rep(NA_real_, nrow(pt))
        return(tibble::tibble(term = pt$Person, estimate = pt$Estimate, std.error = if (explicit) interval$SE else pt$ModelSE, real.se = pt$RealSE,
            wle = pt$WLE, wle.se = pt$WLE_SE, interval.se = interval$SE, interval_basis = basis, conf.low = interval$Lower, conf.high = interval$Upper, inference_status = status,
            inference_reason = reason, fair_m = pt$FairM, infit_mnsq = pt$InfitMnSq, infit_zstd = pt$InfitZSTD,
            post_infit_mnsq = p_in, post_infit_zstd = p_iz, post_outfit_mnsq = p_ou, post_outfit_zstd = p_oz,
            extreme_flag = pt$ExtremeFlag))
    }
    st <- .mfrm_refresh_steps(x)$steps
    tibble::tibble(scale = st$ScaleLevel, step = st$Step, estimate = st$Estimate, std.error = if (explicit) interval$SE else st$ModelSE,
        interval.se = interval$SE, interval_basis = basis, conf.low = interval$Lower, conf.high = interval$Upper, inference_status = status, inference_reason = reason)
}

#' @rdname tidy
#' @export
tidy.mfrm_gtheory <- function(x, component = c("g_study", "d_study"), conf.level = 0.95, ...) {
  .mfrm_validate_gstudy(x)
  if (x$method_code != "urgenova") {
    component <- match.arg(component)
    if (component == "d_study") return(tibble::as_tibble(mfrm_d_study(x)$coefficients))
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
  if (component == "d_study") return(tibble::as_tibble(mfrm_d_study(x)))
  ci <- stats::confint(x, level = conf.level, component = "variance_components")
  out <- tibble::as_tibble(x$variance_components)
  out$conf.low <- ci[, 1L]
  out$conf.high <- ci[, 2L]
  out$interval_status <- unname(attr(ci, "status"))
  out
}

#' @rdname glance
#' @export
glance.tidymfrm <- function(x, ...) {
  x <- .tidymfrm_refresh(x)
  fit_summary <- if (!is.null(x$fit)) summary(x$fit)
  readiness <- fit_summary$readiness
  dg <- x$diagnostics
  raters <- dg$raters$ScreenFlagged
  ratings <- .tidymfrm_obs_col(dg$observations, "UnexpectedFlag")
  tibble::tibble(
    model = if (!is.null(x$fit)) x$fit$model else NA_character_,
    method = if (!is.null(x$fit)) x$fit$method else NA_character_,
    score_method = if (!is.null(x$fit)) x$fit$score_method else NA_character_,
    n_obs = x$connectivity$n_obs,
    n_person = x$connectivity$n_person,
    connected = x$connectivity$connected,
    n_subsets = x$connectivity$n_subsets,
    converged = if (!is.null(x$fit)) x$fit$converged else NA,
    inference_ready = if (!is.null(readiness)) readiness$ready else NA,
    inference_status = if (!is.null(readiness)) readiness$status else "not_assessed",
    logLik = if (!is.null(x$fit)) x$fit$loglik else NA_real_,
    eap_reliability = if (!is.null(x$fit)) x$fit$population$eap_reliability else NA_real_,
    g_coef = if (!is.null(x$gtheory)) x$gtheory$g_study_summary$G else NA_real_,
    phi_coef = if (!is.null(x$gtheory)) x$gtheory$g_study_summary$Phi else NA_real_,
    flagged_raters = .mfrm_count_flags(raters),
    evaluated_raters = if (!is.null(dg)) sum(!is.na(raters)) else NA_integer_,
    unavailable_raters = if (!is.null(dg)) sum(is.na(raters)) else NA_integer_,
    unexpected_ratings = .mfrm_count_flags(ratings),
    evaluated_ratings = if (!is.null(dg)) sum(!is.na(ratings)) else NA_integer_,
    unavailable_ratings = if (!is.null(dg)) sum(is.na(ratings)) else NA_integer_,
    elapsed_sec = x$elapsed_sec,
    model_label = if (!is.null(fit_summary)) .tidymfrm_model_label(x$fit, fit_summary) else NA_character_
  )
}

#' @rdname glance
#' @export
glance.mfrm_fit <- function(x, ...) {
    .mfrm_validate_fit(x)
    fit_summary <- summary(x)
    readiness <- fit_summary$readiness
    tibble::tibble(model = x$model, method = x$method, score_method = x$score_method, n_obs = x$n_obs, n_person = x$n_person,
        connected = x$connectivity$connected, n_subsets = x$connectivity$n_subsets, converged = x$converged,
        inference_ready = readiness$ready, inference_status = readiness$status, logLik = x$loglik, eap_reliability = x$population$eap_reliability,
        elapsed_sec = x$elapsed_sec, model_label = .tidymfrm_model_label(x, fit_summary))
}

#' @rdname augment
#' @export
augment.tidymfrm <- function(x, ...) {
  if (...length()) .mfrm_unused_arguments("augment()", ...names(),
    "For predictions on new rows use predict(x, newdata = ...).")
  x <- .tidymfrm_check_diagnostics(x)
  if (!is.null(x$diagnostics$observations)) {
    return(x$diagnostics$observations)
  }
  if (is.null(x$fit)) stop("Run `step_mfrm_measure()` before `augment()`.", call. = FALSE)
  .tidymfrm_observation_residuals(x$data, x$spec$person, x$spec$facets, x$spec$score, x$fit)
}
