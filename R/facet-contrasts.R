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
.mfrm_positive_location <- function(fit, sign) {
  direction <- fit[["direction"]]
  if (is.null(direction))
    return(if (sign < 0) "harder / more severe" else "easier / more lenient")
  endpoint <- if (sign < 0) direction$low_label else direction$high_label
  paste0("associated with ", tolower(.mfrm_bias_direction(sign)), " (toward ", endpoint, ")")
}

#' Compare raters or panels on a calibrated scale
#'
#' How far apart are two raters on the fitted scale? Supply a fit, name the
#' facet and give a named list of weights summing to zero for each
#' comparison. Give the rater of interest weight +1 and the reference
#' rater weight -1. In `summary()`,
#' check `Status` before reading `Estimate` and its interval in logits.
#' With a prespecified tolerance, `Decision` compares the entire interval
#' with the acceptable range.
#'
#' @concept rater severity
#' @concept rater comparison
#' @param fit A calibration from [fit_mfrm()] or [fit_mfrm_testlet()].
#' @param contrasts A uniquely named list of finite numeric weights named by
#'   levels of one facet. Each vector sums to zero.
#' @param facet Name of the fitted facet. Specify this explicitly if the levels
#'   with nonzero weights occur together in multiple facets. The condition
#'   `mfrm_ambiguous_contrast` lists the candidates.
#' @param tolerance Optional practical tolerance in logits. Supply a nonnegative
#'   half-width or a lower and upper limit containing zero.
#' @param study_id Optional study identifier, repeated in the estimates table.
#' @param level Confidence level for two-sided normal Wald intervals.
#' @param se_type Model-based covariance or, for MML, sandwich covariance.
#' @param response_id Optional retained-data column identifying a performance
#'   within person. Set this to the person column if one person supplies exactly
#'   one performance. Without it, shared persons are counted and shared
#'   performances are unspecified. If a script has several recordings,
#'   use the recording ID to check whether raters heard identical audio.
#' @param leave_one_out Choose "none" (default), "shared" for persons observed on both
#' sides of each contrast, "person" for all retained persons, or "response"
#' for each person and response_id combination. All ratings of the selected
#' unit are removed together, including ratings by other raters.
#' @param population_alternative Optional second RSM or PCM MML fit of the
#'   same ratings with different population mean terms or SD assumptions.
#'   Keep the measurement model, category support, anchors, facet constraints
#'   and integration settings the same. Both fits use the same contrast weights.
#' @param selection Optional assignment and second-reading rules as in
#'   [check_mfrm_connectivity()]. See Assignment and additional ratings
#'   below for when these rules require a review or prevent estimation.
#' @param readiness_scope `"strict"` (default) uses the usual calibration
#'   and contrast checks. With local separation in RSM or PCM fits,
#'   `"partial"` can recover model-based contrasts among non-separated
#'   levels using the spectral pseudoinverse of the observed information
#'   on the identified subspace. Free contrasts involving separated levels
#'   remain withheld as `"no_finite_contrast_mle"`.
#' @param type Return estimates, deletion influence, or the stored population
#'   comparison (`"population"`).
#' @param row.names Whether to print table row names.
#' @param details Expand long contrast definitions and print status codes for flagged rows and
#'   any arbitrary JML coordinates in a separate diagnostic table.
#' @param object,x A result from `mfrm_contrasts()`.
#' @param parm Optional contrast names or positive integer positions.
#' @param ... Formatting arguments for the printed table. Other methods accept no additional arguments.
#' @return An `mfrm_contrasts` list containing estimates, the full weight and contrast covariance
#'   matrices, design and scale metadata, calibration steps and constraints.
#'   Unavailable intervals have missing limits and an explicit status. Counts
#'   describe retained rows. A paired block contains all nonzero-weight levels
#'   for the same person, other facet levels and optional response identifier.
#'   `MatchedWithRepeat` counts matched blocks with repeat observations of a
#'   contributing level. Specify `response_id` to separate performances when
#'   several responses share the same fitted identifiers. Pointwise intervals
#'   condition on any anchors and step values fixed by design.
#' @details
#' \subsection{Reading decisions and tolerance bands}{
#' For weights +1 and -1, the variance is the sum of the two variances
#' minus twice their covariance. Comparing separate intervals for the two
#' locations ignores this covariance. For a panel mean, divide each side's
#' weights by the size of that panel to keep the contrast on the same
#' scale. Record the signed weights, facet direction, software version,
#' covariance basis, interval level and tolerance along with the status.
#'
#' The default strict checks include the contrast-specific exceptions
#' described below. The partial recovery procedure requires local separation
#' and identified directions. It is unavailable for sandwich intervals and
#' testlet fits. Under MML the full model can still carry a quadrature
#' warning because the complete covariance cannot be verified. Inspect
#' the quadrature history and check the stability of the specific estimate
#' and SE before drawing substantive conclusions.
#'
#' Check the status of the requested comparison before interpreting its
#' sign. If the design cannot identify the difference, the two estimates
#' alone cannot establish a difference in expected ratings.
#' The printed subtraction uses the signs of the weights, regardless of
#' input order. Read it with the direction given for a positive estimate.
#' When the fit specifies `direction`, `PositiveLocation` gives the expected
#' rating direction and rubric endpoint for the first side of a positive
#' contrast, holding other effects constant. For example, a positive
#' difference on a negatively oriented rater facet points toward lower
#' ratings. A lower rating can indicate less perceived accent. The
#' decision rule does not change the fitted contrast.
#' Inspect `x$weights` for the exact coefficients of each contrast.
#' Inspect `x$panel_size` for the full calibration sample and
#' `SharedPersons` for overlap in this comparison. See [fit_mfrm()].
#' The `Note` column explains withheld or flagged intervals and warns
#' about short series for JML and Jeffreys JML. When weak scale
#' identification is the only issue in an unpenalized GMFRM JML fit with joint
#' information, available Wald limits carry a warning and the status
#' `scale_weakly_identified`. These limits are for review only.
#' Only intervals with `provided` status can support tolerance decisions.
#' An interval wholly inside the closed band supports equivalence, an interval
#' strictly above or below prompts directional review, and other rows stay on hold.
#' Intervals are pointwise. Account for multiplicity when selecting contrasts.
#' Call `summary(result, tolerance = ...)` to apply a different band to the
#' stored limits.
#'
#' Read `Decision` beside `Interpretation`. A hold marked "Not identified"
#' has no unique estimate. Check the assignment and common criteria.
#' "Spans both limits" means an available interval extends beyond both
#' tolerance limits. "Includes lower limit" and "Includes upper limit"
#' identify the single limit preventing a decision, including contact from
#' outside the band. A narrow interval can also include a limit. These
#' labels use the unrounded endpoints. `NextCheck` gives follow-up checks,
#' including shared performances, calibration anchors on any facet and
#' population assumptions. Their presence in the fit does not establish
#' that a particular contrast requires those assumptions. Use `Status` and
#' `DecisionReason` for programmatic comparisons. Without a tolerance the
#' table describes interval availability and omits a practical decision.
#'
#' Where available, `calibration_note` explains a conditional category count
#' at its attainable limit or a population variance hold. A boundary in
#' the full fit alone cannot establish separation of this specific contrast.
#' Check [mfrmr_messages] for the individual diagnostics.
#'
#' `summary(cmp)` returns the contrast data frame directly. Extract
#' `summary(cmp)$Estimate` or `summary(cmp)$SE` without an extra list level.
#' Use `coef()` for named estimates
#' and `vcov()` for their joint covariance. `confint()` returns two-sided Wald
#' limits at the stored confidence level or a supplied level. Withheld and flagged intervals
#' carry named `reason_code` values.
#' }
#'
#' \subsection{Assignment and additional ratings}{
#' To supply `selection` for two raters, use the rater facet, one response per
#' person, declared common rating bounds or levels, and an unanchored
#' additive RSM or criterion PCM with unit weights and no deletion refits.
#' The rules and any first-score ledger are checked against the fitted rows.
#' A withheld method stops the contrast. A review warns and records
#' `SelectionStatus` and `SelectionReason`. A candidate still
#' requires model checks. With `NULL`, no additional rule is assumed.
#'
#' Score-dependent loss without verified complete retention, or known loss
#' of initial marks used for selection, blocks contrasts even when
#' `selection` is omitted or partial readiness is requested. A ledger
#' can verify random loss of additional ratings when the plan, decisions
#' and original marks agree. It cannot restore ratings omitted from the fit.
#' A first-score or quota rule recorded in `fit_mfrm(rating_records = ...)`
#' still applies. Do not override the recorded rule, initial rater or decision.
#' Check every initial rater and selection flag against the original roster.
#' A fixed quota covering all candidates does not select among them.
#'
#' For CML, when the sharing rule is unknown and reading counts vary,
#' `confint()`
#' attaches a `selection_review` reminder to the bounds. Check the original
#' assignments. Unequal counts alone cannot identify the rule.
#' Ordinary CML contrasts are withheld when selection can alter the conditional
#' denominator. This option neither adjusts estimates nor changes estimators.
#'
#' For background assignment, compare a justified population regression and
#' informative within-person links. First-score selection can invalidate ordinary
#' CML. When checking sensitivity to possible dependence, compare MML
#' sandwich and model SEs. Neither corrects a misspecified mean. With
#' declared halo effects, both intervals and decisions are withheld.
#' }
#'
#' \subsection{MML population assumptions}{
#' In a `fit_mfrm()` MML calibration, the estimated differences and intervals
#' depend on the specified ability distribution. With little overlap, a
#' difference in group ability can look like a difference in rater severity.
#' `ComparedPersons` counts distinct persons on either side. `SharedPersons`
#' counts those on both sides. The latter can be zero for an indirect link.
#'
#' `WithinPersonSupport` checks whether the location contrast is unchanged
#' under all changes to the fitted facet locations that can be absorbed by
#' unrestricted person locations. It uses the fitted constraints, holds
#' slopes and steps fixed, and is missing for a fixed contrast. A positive
#' check neither measures precision nor establishes robustness to population
#' assumptions. A negative check withholds the contrast. If the only
#' fit-wide flags are `population_assumption_linked` or
#' `disconnected_design` or both, a supported contrast within one
#' connected subset may use the full MML covariance in unpenalized additive
#' RSM and PCM fits with ordinary step and facet parameterizations.
#' The calibration as a whole stays under review. This exception does not
#' waive other readiness failures.
#'
#' For MML fits from `fit_mfrm()` or `fit_mfrm_testlet()`,
#' `SinglePerson` flags a contrast that
#' would lose identification if all ratings of one person were removed.
#' The check uses the joint design of population means and facet locations,
#' holding the fitted constraints, slopes, steps and contrast weights fixed.
#' It runs without refitting. A missing value means the check was not applied
#' (for example, to a fixed contrast). One shared person need not be decisive
#' when other ratings or anchors identify the same contrast. Repeated ratings
#' by the same person cannot supply a second independent link.
#' Rescaling all weights by the same positive factor rescales the estimate
#' and SE together. It does not turn a free contrast into a fixed one.
#'
#' With `SinglePerson = TRUE`, a model interval relies on the specified
#' model and the contribution of that one person. A person-clustered
#' sandwich comparison has status `single_person_facet`. Its estimate,
#' SE, limits and covariance row and column are withheld. Other supported
#' contrasts remain available. `confint()` names affected contrasts in the
#' `single_person` attribute. A negative check does not establish adequate
#' sample size or coverage. Seek additional independent links and check
#' the sensitivity to plausible population assumptions.
#'
#' Supply `population_alternative` to examine a plausible alternative
#' assumption. Read `summary(x, type = "population")` for both pointwise
#' intervals and statuses. Compare `SinglePerson` with `AlternativeSinglePerson`
#' to check the dependence under each specification.
#' `Change` is alternative minus original, in logits.
#' `SignReversed` flags strictly opposite signs. Both are missing unless
#' both intervals are provided. The comparison is descriptive and supplies
#' no interval for the change. Tolerance and deletion decisions still refer
#' to the original fit. The two population specifications are in `x$design`.
#' The same argument works with `facet_contrasts` in fit and workflow
#' summaries and in [render_mfrm_report()]. Recreate older saved contrast
#' tables from the calibration to apply both support checks.
#' }
#'
#' \subsection{Leave-one-out influence checks}{
#' Deletion checks refit additive RSM or PCM calibrations with ordinary
#' JML, CML or MML. The original category limits, level definitions and
#' constraints for remaining elements are retained. A shared person can
#' have different performances on the two sides. Use response_id and
#' "response" to examine individual performances. Refitting can be costly.
#' Summary methods use stored results, including when changing the tolerance.
#'
#' The optional influence table gives original and refitted intervals.
#' Change and SEChange subtract the original value from the refitted value.
#' SEChange describes how precision changes. It is not an SE for Change.
#' SharedPersons counts remaining direct links. LostDirectOverlap can be
#' true even when an indirect link, anchors or a population model still
#' support an interval. MissingStepCategories counts unobserved categories
#' within the declared step groups. Inspect Status and Detail for failures,
#' warnings and lost levels. With tolerance, DecisionChanged includes changes
#' of direction and is missing unless both intervals are usable. An empty
#' table means no eligible unit. A changed decision warrants inspection of
#' the ratings and design. It does not justify automatic deletion.
#' }
#'
#' \subsection{Identification audits under ordinary JML and full CML}{
#' For ordinary unpenalized RSM/PCM JML the audit uses the fitted category
#' ranges, free facet and step directions, and one free intercept per
#' unanchored non-extreme person. A fixed ability has zero displacement,
#' and its ratings contribute at any observed total. A flat likelihood direction that changes the target
#' gives `unidentified_contrast`. An increasing direction that changes an
#' identified target gives `no_finite_contrast_mle`. Both withhold the estimate
#' and interval. For a converged ordinary JML fit with only a flat alias,
#' `NonuniqueValue` shows the contrast computed from one set of fitted
#' coordinates. Other values give the same predictions. Printing the result
#' warns against interpreting its sign or size. This diagnostic is excluded
#' from `Estimate`, `coef()`, intervals and tolerance decisions. It is missing
#' for identified contrasts and when the audit detects a likelihood boundary.
#' With only a flat alias, an invariant contrast can use all
#' informative ratings and the inverse information on the identified subspace
#' after profiling persons and checking the likelihood score. If other
#' parameters diverge, a contrast with unverified covariance is withheld.
#' Old fits are reassessed from their encoding. A missing audit input calls for
#' refitting the original ratings. Penalized estimators and MML use their own
#' readiness checks. A contrast of fixed locations has zero sampling variance
#' and no sampling interval.
#'
#' In a connected RSM or PCM with the full category range on every ladder,
#' full CML can identify some contrasts even when location parameters
#' are confounded. Extreme person totals contribute no information.
#' The audit removes within-person constant directions and verifies
#' a finite conditional maximum, the score and joint information
#' including free steps. Only contrasts invariant to all removed
#' directions can receive model-based intervals. The full fit can
#' still require review. No extra anchors are imposed. A contrast
#' that varies along a flat direction has status `unidentified_contrast`
#' and no diagnostic value. Likelihood boundaries, other readiness
#' failures and unverified covariances still preclude these intervals.
#' This additional check for confounded locations requires unit weights.
#' For PCM or fitted interactions it requires unanchored, standard step
#' scales. Use [check_mfrm_connectivity()]
#' with `design_rank = TRUE` before fitting to inspect the assignment
#' and constraints. The rank alone cannot establish a finite solution.
#'
#' When each free person has few ratings, ordinary JML can exaggerate
#' between-panel differences and model-based Wald intervals can undercover
#' even with exact benchmarks. Check coverage for the intended assignment
#' and number of ratings per person. When the same small set of recordings
#' links whole panels, inspect `summary(x)$without_common` from a retained
#' [check_mfrm_connectivity()] graph. A panel difference specific to those
#' recordings can distort the estimated difference for the other recordings.
#' Compare the fit with CML for a supported RSM or PCM and assess the
#' population assumptions before using MML. If benchmark values were estimated,
#' these intervals also omit uncertainty from the external calibration.
#' }
#'
#' \subsection{Overlap counts}{
#' For MML, `exposure$Persons` counts distinct persons with positive-weight
#' ratings at each level. A person can contribute to several levels.
#' Person-clustered sandwich intervals can be too narrow with few independent
#' persons. Check the counts for the levels involved as well as the total.
#' `SharedPersons` counts persons scored by at least one level on each side
#' of the contrast. `SharedResponses` counts such person-performance pairs
#' with a supplied complete identifier. For CML, `CMLNonExtremeSharedPersons`
#' counts shared persons whose full retained total is strictly between its
#' attainable limits. The overlap table marks these persons with `CMLNonExtreme`.
#' The conditioning unit is the person, even with multiple performances.
#' The count alone cannot establish identification or interval precision.
#' The overlap table gives each side's
#' retained scores and possible totals. An indirect link may support a contrast
#' with zero directly shared performances. An anchor-supported comparison
#' conditions on the stated anchor values.
#' }
#' @seealso [mfrm_anchor_sensitivity()] for contrasts after releasing each
#'   ability benchmark, [analyze_dff()] for comparisons across groups.
#' @examples
#' # 1. Is R04 more severe than R02 by more than 0.30 logits?
#' ratings <- load_mfrmr_data("example_core")
#' fit <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
#'                 model = "RSM")
#' # Positive means that the first named rater is more severe here.
#' rater_weights <- list(
#'   R04_vs_R02 = c(R04 = 1, R02 = -1),
#'   R03_vs_R01 = c(R03 = 1, R01 = -1)
#' )
#' cmp <- mfrm_contrasts(fit, rater_weights, facet = "Rater", tolerance = 0.30)
#' print(cmp)
#' summary(cmp)[c("Contrast", "Status", "Estimate", "Lower", "Upper", "Decision")]
#' summary(cmp)[c("Interpretation", "NextCheck")]
#' # The first interval lies above 0.30. The second crosses 0.30 despite
#' # excluding zero. Reproduce the first SE using the joint covariance.
#' V <- vcov(fit, facet = "Rater")
#' se <- sqrt(V["R04", "R04"] + V["R02", "R02"] - 2 * V["R04", "R02"])
#' stopifnot(abs(se - cmp$estimates$SE[1]) < 1e-8)
#'
#' # 2. Leave-one-out person influence check on a small CML panel
#' small_panel <- expand.grid(Person = 1:8, Rater = c("A", "B"), Criterion = c("x", "y"))
#' small_panel$Score <- with(
#'   small_panel,
#'   (Person + as.integer(Rater) + as.integer(Criterion)) %% 3
#' )
#' fit_small <- fit_mfrm(small_panel, "Person", c("Rater", "Criterion"), "Score",
#'                       method = "CML")
#' loo <- mfrm_contrasts(
#'   fit_small,
#'   list(B_minus_A = c(A = -1, B = 1)),
#'   facet = "Rater",
#'   leave_one_out = "shared"
#' )
#' summary(loo, type = "influence", tolerance = 0.85)[
#'   c("OmittedPerson", "Change", "Status", "DecisionChanged")
#' ]
#'
#' # 3. Expect a rank warning. Disjoint criteria confound the panel difference
#' # even though differences within each panel remain identifiable.
#' split_data <- readRDS(system.file("examples", "split-panels.rds", package = "mfrmr"))
#' fit_split <- fit_mfrm(
#'   split_data,
#'   person = "Person",
#'   facets = c("Rater", "Criterion"),
#'   score = "Score",
#'   method = "CML",
#'   rating_min = 1,
#'   rating_max = 5
#' )
#' panel_weights <- list(
#'   PanelGap = c(A1 = -1, A2 = -1, A3 = -1, B1 = 1, B2 = 1, B3 = 1) / 3,
#'   A21 = c(A2 = 1, A1 = -1),
#'   B21 = c(B2 = 1, B1 = -1)
#' )
#' split_cmp <- mfrm_contrasts(
#'   fit_split,
#'   panel_weights,
#'   facet = "Rater",
#'   response_id = "Person",
#'   tolerance = 0.30
#' )
#' print(split_cmp)
#' stopifnot(split_cmp$estimates$Status[1] == "unidentified_contrast",
#'           all(split_cmp$estimates$Status[2:3] == "provided"))
#'
#' # 4. Two shared persons connect raters assigned primarily to different groups
#' panel <- subset(ratings, (Group == "A") == (Rater %in% c("R01", "R02")) |
#'                   Person %in% c("P001", "P002"))
#' common <- fit_mfrm(panel, "Person", c("Rater", "Criterion"), "Score", method = "MML")
#' grouped <- fit_mfrm(panel, "Person", c("Rater", "Criterion"), "Score", method = "MML",
#'                     population_formula = ~ Group,
#'                     person_data = unique(panel[c("Person", "Group")]))
#' gap <- list(PanelGap = c(R01 = -.5, R02 = -.5, R03 = .5, R04 = .5))
#' comparison <- mfrm_contrasts(common, gap, "Rater", population_alternative = grouped)
#' # The same ratings give opposite signs when group means are allowed to differ.
#' # The change is descriptive. It does not test which population model is correct.
#' sensitivity <- summary(comparison, type = "population")
#' sensitivity
#' stopifnot(sensitivity$SignReversed, comparison$estimates$SharedPersons == 2)
#'
#' # Keep only one shared person. Allowing separate group means now makes
#' # this person essential for the panel gap. R02 - R01 still has support.
#' one <- subset(panel, Person != "P002" |
#'                 (Group == "A") == (Rater %in% c("R01", "R02")))
#' f_one <- fit_mfrm(one, "Person", c("Rater", "Criterion"), "Score", method = "MML",
#'                   population_formula = ~ Group,
#'                   person_data = unique(one[c("Person", "Group")]),
#'                   warn_connectivity = FALSE)
#' w <- c(gap, list(A21 = c(R02 = 1, R01 = -1)))
#' robust <- mfrm_contrasts(f_one, w, "Rater", se_type = "sandwich")
#' summary(robust)[c("Contrast", "SinglePerson", "Status", "SE")]
#' stopifnot(identical(robust$estimates$Status, c("single_person_facet", "provided")))
#' @concept rater severity
#' @export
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
    PositiveLocation = .mfrm_positive_location(fit, tab$Sign[1L]),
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
  design <- data.frame(Study = study_id, Model = fit$model, Estimator = fit$method,
    InputRows = if (!is.null(enc$retained_rows) && !is.null(enc$omitted_rows))
      length(enc$retained_rows) + length(enc$omitted_rows) else NA_integer_,
    RetainedRows = fit$n_obs, Persons = fit$n_person, Subsets = fit$connectivity$n_subsets,
    ScoreMin = min(.mfrm_rating_values(fit)), ScoreMax = max(.mfrm_rating_values(fit)),
    StepFacet = if (!is.null(fit$step_formula)) .mfrm_step_label(fit$encoding) else fit$step_facet %||% "shared",
    CenteringScope = enc$centering_policy %||% c("remainder or auto", "facet")[1L + (enc$centering_scope %||% 0L)],
    FacetNoncentered = as.logical(enc$facet_noncenter[index]),
    FixedLevels = length(fixed), GroupAnchorRows = if (NROW(enc$group_anchors)) sum(enc$group_anchors$Facet == facet) else 0L,
    RaterLevels = if ("Rater" %in% enc$base_facets) length(enc$facet_levels$Rater) else NA_integer_,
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

#' @rdname mfrm_contrasts
#' @export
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

#' @rdname mfrm_contrasts
#' @export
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

#' @rdname mfrm_contrasts
#' @export
coef.mfrm_contrasts <- function(object, ...) {
  rlang::check_dots_empty()
  .mfrm_check_saved_mml_contrasts(object)
  stats::setNames(object$estimates$Estimate, object$estimates$Contrast)
}

#' @rdname mfrm_contrasts
#' @export
vcov.mfrm_contrasts <- function(object, ...) {
  rlang::check_dots_empty()
  .mfrm_check_saved_mml_contrasts(object)
  object$covariance
}

#' @rdname mfrm_contrasts
#' @usage \method{confint}{mfrm_contrasts}(
#'   object, parm = NULL, level = object$estimates$Level[1L], ...)
#' @export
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
