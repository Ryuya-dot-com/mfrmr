\name{fit_mfrm}
\alias{fit_mfrm}
\title{Estimate Ability, Rater Severity and Task Difficulty from Ratings}
\description{
Supply one row per rating and the full set of allowed grades.
Use this function for a calibration. For an analysis that also runs
diagnostics and prepares report tables, use \code{\link{mfrm_analysis}}.
Include the scorer column in \code{facets}. Use \code{rater_facet} and
\code{response_id} in \code{\link{check_mfrm_connectivity}} to check
shared performances. The \code{step_facet} argument controls which
levels have their own category thresholds.
Check \code{glance(fit)} before interpreting \code{fit$facets} or
\code{fit$person}. By default a higher rater location predicts lower ratings
for the same performance. Estimates are in logits and \code{FairM} is
on the rubric scale.
}
\usage{
fit_mfrm(
  data, person = NULL, facets = NULL, score = NULL,
  model = c("RSM", "PCM", "GPCM"),
  method = c("MML", "JML", "JMLE", "JML_jeffreys", "CML"),
  step_facet = NULL, slope_facet = NULL, rating_min = NULL,
  rating_max = NULL, weight = NULL, anchors = NULL, group_anchors = NULL,
  population_formula = NULL, person_data = NULL, population_sd = NULL,
  facet_interactions = NULL, step_constraints = NULL,
  category_support = NULL, category_policy = NULL,
  facet_formulas = NULL, facet_data = NULL,
  person_score = c("auto", "EAP", "WLE"),
  warn_connectivity = TRUE, spec = NULL, control = list(), ..., formula = NULL,
  step_formula = NULL, rating_levels = NULL, rating_records = NULL, direction = NULL)
}
\arguments{
  \item{data}{A \code{data.frame} of observed ratings in long format (one row per observed rating; missing assignments are absent rows rather than zeros).}
  \item{person}{Name of the person identifier column. Import long person and
    facet IDs and IDs with leading zeros as text in every table. Numeric IDs
    must retain their value when converted to labels and have absolute value
    below \eqn{2^{53}}.}
  \item{formula}{Optional named argument for a one-sided facet design. Use column
    names as categorical facets, \code{+} for main effects and \code{:} for
    two-way interactions. For example, \code{~ Rater + Task + Rater:Group}
    estimates rater severity, task difficulty and rater-specific departures by
    group. The interaction sums to zero over each margin; the Group main effect
    is fixed at zero. Include \code{+ Group} for a group main effect in the
    rating model. Use \code{population_formula} for group differences in the
    ability mean under MML. Supply \code{person} and \code{score} separately.
    The formula replaces \code{facets}, \code{facet_interactions} and
    \code{dummy_facets}. Main-effect facets retain their listed order, followed
    by interaction-only facets. Select steps separately with \code{step_facet}
    or \code{step_formula}. The location formula adds no intercept.}
  \item{step_formula}{Optional named one-sided formula for two-facet MML.
    Use \code{~ Rater + Criterion} for additive steps or
    \code{~ Rater:Criterion} for distinct steps in each observed pair.
    Supply it once, directly or in \code{spec}, and omit \code{step_facet}.
    See \code{\link{mfrm_step_thresholds}} for the resulting crossings.}
  \item{facets}{Character vector naming one or more non-person facet columns (e.g., \code{c("Rater", "Criterion")}). By default, non-person facets carry negative sign (\code{Sign = -1}) so larger logit estimates represent higher rater severity or higher task/criterion difficulty.}
  \item{score}{Name of a plain integer or numeric rubric score column. Numeric
    text and logical scores are also accepted. Convert factor labels explicitly.
    Dates, times, durations, raw bytes and classed score vectors are rejected.
    Check the original units, signedness and missing codes before converting a
    foreign or labelled column. Valid scores range from \eqn{-2147483647} to
    \eqn{2147483647}. Set \code{rating_min} and \code{rating_max} to the intended
    rubric endpoints to detect values outside that scale. For decimal grades
    on an ordered rubric, supply \code{rating_levels}.}
  \item{model}{\code{"GMFRM"} is accepted as an alias for \code{"GPCM"}; fitted objects retain the code \code{"GPCM"}. Measurement model family: \code{"RSM"} (shared step thresholds across elements), \code{"PCM"} (facet-specific step thresholds governed by \code{step_facet}), or \code{"GPCM"} (GMFRM with facet-specific discrimination and steps governed by \code{slope_facet} and \code{step_facet}).}
  \item{method}{Estimation method: \code{"MML"} (Gauss-Hermite or Laplace-adaptive marginal ML), \code{"JML"} / \code{"JMLE"} (joint ML), \code{"JML_jeffreys"} (Jeffreys/Firth-penalized JML with finite extreme-score estimates and Block-Schur standard errors), or \code{"CML"} (conditional ML conditioning on person total scores for \code{"RSM"} and \code{"PCM"}).}
  \item{step_facet}{For RSM omit this argument for shared thresholds.
    For PCM with multiple facets, specify \code{step_facet} (or
    \code{step_formula}) explicitly; single-facet PCM uses that sole facet.
    For GMFRM with one \code{slope_facet}, omitting \code{step_facet} defaults
    to that slope facet; with multiple \code{slope_facet} families, specify
    \code{step_facet} (or \code{"Common"} / \code{step_formula}) explicitly.
    In RSM and GMFRM, \code{"Common"} and \code{"RSM"} request shared
    thresholds.}
  \item{slope_facet}{For GMFRM, names of the non-person facets whose levels have their own discrimination. Required when \code{model = "GPCM"} has multiple facets; single-facet GMFRM uses that sole facet. Each rating's slope is the product of the slopes for its selected levels. Other columns in \code{facets} can contribute additive location effects. MML accepts more than two slope families. Evidence for recovery with these specifications is limited.}
  \item{rating_records}{Optional named list of assignment records and assumptions.
    See the section on person intervals below.}
  \item{direction}{Optional named list with \code{construct}, \code{low_label},
    \code{high_label} and optional \code{decision}. Declare both endpoints
    or supply all \code{rating_levels}. Labels describe the input as recorded.
    The default with labels is \code{"none"} for no pass/fail decision.
    Choose \code{"higher"} or \code{"lower"} to allow inclusive Fair(M)
    cuts in the workflow. See \code{\link{mfrm_analysis}} for speech ratings.}
  \item{rating_levels}{All numeric rubric grades in strictly increasing
    order, including unused grades. For ordered half points use
    \code{seq(1, 4, by = 0.5)}. Omit \code{rating_min} and \code{rating_max}
    when declaring grades. Each adjacent transition is one model step.}
  \item{rating_min}{Optional integer lower bound of the rubric scale. Inferred from observed scores if \code{NULL}.}
  \item{rating_max}{Optional integer upper bound of the rubric scale. Inferred from observed scores if \code{NULL}.}
  \item{weight}{Optional character string naming a nonnegative observation case-weight column in \code{data}.}
  \item{anchors}{Optional \code{data.frame} with columns \code{Facet}, \code{Level}, and \code{Anchor} fixing individual facet elements to known logit values. Ordinary unpenalized RSM/PCM JML and MML also accept individual abilities. Use \code{Facet = "Person"} or the name of the \code{person} column, with its observed ID in \code{Level} (see \code{\link{make_anchor_table}}).}
  \item{group_anchors}{Optional \code{data.frame} with columns \code{Facet}, \code{Level}, \code{Group}, and \code{GroupValue} constraining subset means of facet elements.}
  \item{population_formula}{For two-group RSM comparisons with one numeric covariate, see \code{\link{mfrm_group_contrasts}}. Optional one-sided latent-regression formula (e.g., \code{~ Group}) for person ability means under \code{method = "MML"}. With centered RSM/PCM facets the default estimates a common normal mean and variance, equivalent to \code{~ 1}. If a noncentered facet can absorb the common location, its location sets the mean to zero. Specify \code{~ 0} to estimate only the variance. With no formula, \code{spec = list(population_sd = 1)} reproduces the earlier fixed standard-normal fit. A positive \code{population_sd} without a formula fixes a zero-mean normal distribution. With a formula it holds the SD fixed while estimating the identifiable mean coefficients. For example, \code{population_formula = ~ 1, population_sd = 0.5} estimates a common mean at SD 0.5.}
  \item{person_data}{Optional \code{data.frame} of person-level covariates with one row per person ID when \code{population_formula} is supplied. Missing or non-finite values in referenced covariates are rejected before estimation with a list of affected person IDs.}
  \item{population_sd}{Optional positive scalar fixing the person ability standard deviation (in logits) under \code{method = "MML"}. With \code{population_formula = NULL}, \code{population_sd = 1} fixes a standard normal \eqn{N(0, 1)} distribution (as in \code{mfrmr} 0.3.2). With a \code{population_formula} (e.g., \code{population_formula = ~ 1, population_sd = 0.5}), the mean coefficients are estimated conditional on that SD.}
  \item{facet_interactions}{Optional list of length-2 character vectors (e.g., \code{list(c("Rater", "Criterion"))}) estimating sum-to-zero 2-way interaction terms jointly with main effects. Both facets need at least two observed levels. Declare a pair once, in either order. Its colon-separated name must be distinct from existing facet names.}
  \item{step_constraints}{Optional \code{data.frame} with columns \code{Level}, \code{From}, \code{To}, and \code{Value} or \code{Group} fixing or tying step transitions across levels while preserving within-ladder sum-to-zero identification.}
  \item{category_support}{Optional data frame of inclusive grade bounds
    \code{Min} and \code{Max} in the original rubric units. Use one row
    with \code{Level = "Common"} for shared steps. For separate steps
    supply one row per restricted \code{Level} of the step facet.
    Other levels use the full scale. Bounds do not change the step model.}
  \item{category_policy}{Optional character string matching \code{\link{describe_mfrm_data}}: \code{"preserve"} (default when \code{NULL}) retains integer rubric spacing across unobserved intermediate scores. \code{"collapse"} is rejected in \code{fit_mfrm()} so empty rubric categories are never merged silently.}
  \item{facet_formulas}{Optional named list of one-sided covariate formulas (e.g., \code{list(Rater = ~ Experience)}) decomposing facet locations via explanatory linear predictors.}
  \item{facet_data}{Optional named list of element-level covariate \code{data.frame}s corresponding to \code{facet_formulas}, with one row per element ID in each table.}
  \item{person_score}{Primary ability score in \code{fit$person$Estimate}.
    With MML, \code{"auto"} selects the posterior mean (\code{"EAP"}).
    This minimizes posterior expected squared error under the fitted
    model. Scores shrink toward the fitted population mean for that
    person's covariates. The SD of EAP scores omits within-person posterior
    uncertainty. With a common population mean, use the fitted population
    SD for cohort dispersion. With latent regression, this SD measures
    residual variation conditional on the predictors.
    Choose \code{"WLE"} (Warm, 1989, Penfield and Bergeron, 2005) to score
    without using a cohort prior in the scoring step. The MML calibration
    still depends on its population model. MML keeps both scores for free
    persons. Distinct tied maxima leave the WLE and decision pending.
    CML uses WLE. Joint estimation uses the fitted joint score, including
    any Jeffreys penalty or extreme-score adjustment. Use \code{"auto"}
    for joint estimation. CML rejects \code{"EAP"} and uses \code{"WLE"}.}
  \item{warn_connectivity}{Logical; if \code{TRUE} (default), audits multi-facet graph connectivity, design rank, and interior category support prior to optimization and emits a warning if disconnected subsets or rank deficiencies are detected.}
  \item{spec}{Optional named list of advanced model specification settings, including \code{interaction_policy} (\code{"strict"} default, \code{"observed_cells"} restricting the interaction basis to observed cells while masking only unobserved cells during prediction, or \code{"regularized"} applying an interaction-only L2 prior for \code{MML}/\code{JML}), \code{slope_reference} (reference slope family for the geometric-mean constraints described below), \code{slope_type} (\code{"full_predictor"} or \code{"ability_only"}), \code{gpcm_mml_identification} (\code{"free_population"}, \code{"fixed_standard_normal"}, or \code{"unconstrained_slopes"}; free slopes need a fixed population SD or distinct anchors, otherwise the fit stops because the scale is not identified), \code{gpcm_scale_unit} (\code{"auto"} or \code{"constraints"}; under full-predictor slopes, distinct anchored values within a facet or fixed nonzero steps fix the scale unit, so \code{"auto"} releases the slope geometric mean of a single or the non-reference family, or the default fixed SD, and estimates the cohort SD; \code{"constraints"} keeps the former constraints as an additional restriction), \code{noncenter_facet}, \code{positive_facets}, \code{dummy_facets}, and \code{centering_scope}. Under the default \code{"auto"}, an applied individual or group anchor sets the origin of its facet and the other elements on that facet are free. Unanchored facets keep their specified identification. With two or more GPCM slope families and no population specification, an applied anchor also frees the cohort mean and SD; supply \code{population_sd} to keep a fixed cohort distribution. Use \code{"remainder"} to impose a zero sum on the remaining free elements or \code{"facet"} to impose a zero sum on the entire partially anchored facet.}
  \item{control}{Optional named list of numerical and regularization controls, including \code{quad_points} (default \code{31}), \code{mml_integration} (\code{"auto"} (default for MML), \code{"fixed"}, or \code{"adaptive"}), \code{facet_shrinkage} (\code{"none"}, \code{"empirical_bayes"}, or \code{"laplace"}), \code{facet_prior_sd}, \code{interaction_prior_sd} (positive normal prior SD in logits for interaction terms only, requiring \code{spec = list(interaction_policy = "regularized")}; defaults to \code{2.0}), \code{slope_prior_sd} (prior SD for dimensionless log-slopes, whereas \code{facet_prior_sd} is in logits. Each log-slope is penalized around its family's mean and an anchored facet around its own mean, so the priors move with the scale unit and anchored origin), \code{xtreme}, \code{whexact}, \code{facets_compat} (logical preset for unpenalized \code{JML}: sets \code{xtreme = 0.3} and \code{whexact = FALSE} unless explicitly overridden, matching \code{FACETS} table conventions while flagging adjusted extremes in \code{MeasureState} and keeping cut-score uncertainty on the profile likelihood ratio / discrete one-sided boundary tail probability), \code{maxit}, and \code{reltol}.
The iteration limit also covers the JML refinement steps. A small limit
can leave the optimizer short of convergence. Check \code{fit$readiness}
before interpreting tests or intervals.
Set \code{control = list(whexact = TRUE)} to include the Wilson-Hilferty
\eqn{q/3} term in plug-in ZSTD. Its default is \code{FALSE}.
Posterior-integrated ZSTD always includes this term.}
  \item{...}{Additional supported specification or control arguments, supplied by name. Use \code{missing_codes = list(score = c(99, 999))} to recode only scores before row selection.
    A plain vector also removes matching person and facet IDs, with a warning naming affected columns and IDs.
    \code{TRUE} or \code{"default"} applies the default codes (99, 999, -1, N, NA, n/a, period, blank) to scores only.
    A missing code must fall outside the declared grades, including grades defined through \code{category_support}.
    With one integer bound, the check extends through the opposite observed endpoint after recoding.
    A code may hide an unobserved endpoint. Supply both limits or all \code{rating_levels} for a complete check.}
}
\value{
An object of class \code{"mfrm_fit"} containing:
\itemize{
  \item \code{person_intervals} reports the status, identification assumptions,
    checks, missing and unexpected cells, and per-person exceptions.
  \item \code{person}: \code{data.frame} of person ability estimates (\code{Estimate}, \code{ModelSE}, \code{RealSE}, \code{WLE}, \code{WLE_SE}, \code{WLEStatus}, \code{FairM}, \code{FairZ}, \code{InfitMnSq}, \code{OutfitMnSq}, \code{ExtremeFlag}, \code{MeasureState}, \code{ComponentId}). \code{MeasureState} distinguishes \code{"interior"}, \code{"extreme_max"}, \code{"extreme_min"}, \code{"extreme_max_adjusted"}, \code{"extreme_min_adjusted"}, \code{"fixed_anchor"}, and \code{"unobserved"} (and \code{"support_blocked"} when calibration support is not verified).
  \item \code{facets}: \code{data.frame} of non-person facet location estimates, \code{ModelSE}, \code{RealSE}, \code{SandwichSE}, \code{FairM}, fit statistics, \code{ComponentId}, and \code{ElementStatus} (\code{"ready"}, \code{"locally_identified"}, \code{"within_component_ready"}, \code{"boundary_separated"}, \code{"rank_unidentified"}, \code{"fixed_by_design"}, \code{"unobserved"}, or \code{"review_required"}). A fixed location can have zero model SE in this calibration table because it has no free parameter. To report estimated uncertainty, use \code{\link{tidy}} or \code{\link{diagnose_mfrm}}. Both mark fixed locations and return missing estimated SEs. Uncertainty in an externally supplied anchor is outside this conditional calibration.
  \item \code{steps}: Andrich step estimates and model-based standard errors.
For ordinary JML, a free step's \code{ModelSE} is the square root of the
corresponding diagonal of \code{vcov(fit, component = "steps")}. The default
Wald interval uses this SE and respects the within-ladder constraints.
Without a custom step map, \code{TransitionSE} retains the single-transition
information approximation previously reported as \code{ModelSE}.
  \item \code{slopes}: GPCM discrimination estimates (\code{Estimate},
  \code{LogEstimate}, \code{ModelSE}, \code{SandwichSE}). For interpretation,
  \code{summary(fit)$slopes} adds the geometric mean within the slope family
  (\code{FamilyGM}), the ratio to that mean (\code{RelativeSlope}) and the
  scale constraint (\code{ScaleConstraint}).
  \item \code{local_bias}: when \code{bias_facets} is specified, cell shifts with facet and element labels, target direction, individual unadjusted 95\% t intervals, active row counts, weighted score bounds, signed endpoint corrections, category use and inference reasons. See \code{\link{estimate_bias}} for the finite-solution and weight rules.
  \item \code{population}, \code{connectivity}, \code{local_readiness}, \code{summary}: latent distribution summary, connectivity audit, element- and component-level localized readiness summary (\code{overall_status}, \code{facets}, \code{persons}, \code{components}), and model fit indices (\code{LogLik}, \code{AIC}, \code{BIC} in \code{fit$summary}).
  \item \code{provenance} stores the specification, effective controls
  and a manifest with the fitting software versions and input fingerprints.
  Save the original ratings and analysis code as well.
}
For ordinary unpenalized RSM and PCM JML, \code{fit$summary} and
\code{summary(fit)$overview} report three counts of rating rows:
\code{N} after input filtering, \code{CalibrationRows} in the joint
likelihood, and \code{FitDiagnosticRows} in the plug-in Infit/Outfit
calculations. Each positive-weight row counts once. A free person with
an extreme total contributes no calibration rows, even when a finite
extreme score is reported. A person at a supplied fixed ability contributes
their ratings. A row can enter calibration and have too little predicted
score variance for fit diagnostics. The element tables' \code{ObsCount}
is a diagnostic weight total.
For older compatible fits, \code{summary(fit)} reconstructs the counts
where possible. The diagnostic row count is unavailable for older fits
with non-unit weights.
Supports \code{summary()}, \code{plot()}, \code{predict()}, \code{coef()}, \code{vcov()}, \code{confint()}, \code{anova()}, \code{logLik()}, \code{AIC()}, \code{BIC()}, \code{fitted()}, and \code{residuals()}.

For RSM or PCM MML with a fixed person distribution, calibration emits a
\code{mfrm_fixed_population_warning}. The fixed mean, SD and reason code
are recorded in \code{fit$population$fixed_assumption}. Facet and step
intervals from an inference-ready fit are conditional on these values. With a supplied SD and fitted mean, the fixed assumption names the SD and intervals remain available for identifiable mean coefficients.
}
\details{
\subsection{Choose the model and check the result}{
The default rating scale model (RSM) shares steps. For distinct
steps, use a partial credit model (PCM) and identify what varies in
\code{step_facet}. For varying discrimination, use \code{model = "GPCM"}
and specify the slope facet. RSM and PCM allow marginal (MML), joint
(JML), Jeffreys-penalized joint or conditional (CML) maximum likelihood.
GPCM supports MML and ordinary JML.

Specify anchors and group means only when the values and reference
scale are defensible. For mixed rubrics check \code{category_support}.
Use \code{step_constraints} for fixed or shared transitions,
\code{facet_formulas} for explanatory models, \code{facet_interactions}
for joint effects and \code{facet_shrinkage} for pooling.

Check \code{fit$readiness$reason_codes} for calibration problems and
\code{fit$person_intervals$checks} for requirements that apply to
individual intervals. Compare two raters with \code{\link{mfrm_contrasts}}
so that the covariance is included. A connected assignment graph by
itself does not validate a contrast or an individual interval.
}

\strong{Ordered decimal grades.} Declare the complete rubric directly or
in \code{spec = list(rating_levels = ...)}. Supply one category per rating.
A mean across judges, a percentage or a continuous value does not establish
an ordered rubric. Values must match a declared grade to floating-point
precision (at most eight machine epsilons at the grade scale, capped at
\eqn{10^{-8}} in grade units). Declare missing codes in the original
units. They must not overlap the rubric.

The fitted \code{rating_levels} records the mapping. The model uses indices
from zero to the number of steps internally, including for \code{rating_min},
\code{rating_max}, conditional totals, local bias adjustments and standardized
fit residuals. Declare \code{category_support} and \code{step_constraints}
endpoints using the original grades. For response predictions and Fair(M),
the expected grade is the sum of each grade times its category probability,
even for unequal spacings. Abilities and severity stay in logits. Supply
original grades again for new ratings. See \code{\link{classification_table}}
for the distinction between grade sums and ordinal totals.


\strong{Reading a first fit.}
Check the declared rubric and retained person and rating counts in
\code{summary(fit)$overview}. Read \code{Converged} and
\code{InferenceReady} separately. The same calibration flag appears as
\code{glance(fit)$inference_ready} and \code{summary(fit)$readiness$ready}.
An absent field returns \code{NULL}, which is not a readiness decision.
For a held result inspect
\code{summary(fit)$readiness$reason_codes} before reporting uncertainty.
With the default rater sign, higher rater locations predict lower
ratings, holding other effects fixed. A higher person measure predicts
higher grades. If 9 indicates a strong perceived accent, higher person
measures point toward stronger perceived accent. No ranking of speaking
quality follows from this convention. See \code{summary(fit)$direction_note}.
For a recognized rater facet, inspect \code{summary(fit)$category_use}
and \code{plot(fit, "category_use")}. The plot also accepts an explicit
\code{facet} for a nonstandard rater column. To compare two raters, use
\code{\link{mfrm_contrasts}} with their joint covariance. A difference
in severity alone does not establish scoring error.

Report the rubric, assignments, identification constraints, estimator,
population assumptions, scoring method and uncertainty basis.
\code{summary(fit)$methods_specification} records a starting description.
Check it against your study and any excluded ratings.

Use unique names for the selected columns. A facet and level can produce
the same coefficient name as a threshold or population term. For example,
level \code{SD} of facet \code{Pop} conflicts with the estimated population
standard deviation \code{Pop:SD}. Rename the facet or level and refit.
The check includes both reported and free parameter names. A model facet
named \code{theta} remains a facet when predicting new ratings.

\strong{Two-facet steps.} Use two distinct facet columns in PCM or GMFRM
with MML and a single category range. Specify \code{rating_min} and
\code{rating_max} to retain rubric endpoints even when unused. GMFRM
requires both columns in \code{slope_facet} and full-predictor slopes.
The two facets must be connected through observed pairs. A location
interaction requires every pair to be observed and must be requested
separately. For example, \code{formula = ~ Rater + Criterion + Rater:Criterion}
can be combined with \code{step_formula = ~ Rater + Criterion}.
Only a single plus sign or colon joining two names is accepted in
\code{step_formula}. Mixed category bounds, custom step constraints,
dummy facets, group anchors, facet regression, latent regression, and
shrinkage are unavailable with this option.

The \code{steps} table contains centered offsets. For the ability at
which adjacent categories have equal probability use
\code{\link{mfrm_step_thresholds}}. An unobserved pair of known levels
can be projected under additivity. Fixed-calibration scoring requires
observed pairs in both models.

For two-facet steps, \code{fit$person$StepCalibrationStatus} records
the calibration status alongside \code{WLEStatus}, which describes the
numerical search for a weighted likelihood maximum. Tied maxima give
\code{"multiple_maxima"} and missing WLE and SE. A maximum can be found
even if the calibration is unidentified. In that case the person table
retains diagnostic estimates, and \code{predict(fit, type = "wle")}
withholds scores and reports the reason. Use \code{as.data.frame(fit,
component = "person")} to retrieve the status from earlier saved fits
that stored it only in the step calibration.

\subsection{Starting point and argument layout}{
Specify \code{model = "RSM", method = "JML"} for a standard \code{FACETS}-aligned
baseline, or omit \code{method} to use the package default \code{"MML"} (which
estimates the ability mean and SD in the default centered RSM and PCM
and supports \code{GMFRM} under its own identification constraints).
Use the named top-level arguments for common data and model choices (including
\code{population_sd} and \code{formula}), \code{spec = list(...)} for advanced
identification settings (such as \code{noncenter_facet}, \code{positive_facets},
\code{interaction_policy}, or \code{gpcm_mml_identification}), and \code{control = list(...)} for numerical
and optimizer settings (such as \code{quad_points}, \code{mml_integration}, or
\code{maxit}). Passing a \code{spec} or \code{control} entry directly via
\code{...} is accepted as an interactive shorthand. Each setting has one
source. For example, supplying \code{method} directly and in \code{spec}
is an error. This also applies to repeated controls, matching values and
explicit \code{NULL} arguments.

Use \code{population_formula}, \code{person_data}, \code{person_id}
and \code{population_sd} only with MML. JML and CML do not fit a
population distribution. RSM and PCM have unit slopes. Omit
\code{slope_facet}, \code{slope_reference} and \code{slope_prior_sd}
and leave \code{slope_type} at its default for these models. To estimate
discrimination, use \code{model = "GPCM"}.
}

\subsection{Covariate transformations}{
Both \code{population_formula} and \code{facet_formulas} must give each
new person or facet level the same design row whether predicted alone or in
a batch. Use columns, factor contrasts, interactions, row-wise operations
such as \code{I(z^2)}, or a transformation that saves its calibration basis.
For example, \code{~ scale(z, scale = FALSE)} saves the calibration mean.
The expression \code{~ I(z - mean(z))} would recompute it on the new rows
and is rejected. For other unsupported functions, prepare a column in
advance and reuse the same constants on new data.
These regressions do not support \code{offset()}. A covariate with an
estimated coefficient has a different interpretation from an offset with
a fixed coefficient of one. Refit older calibrations that used offsets and
recreate their scoring bundles.
}
\subsection{Argument groups}{
\describe{
  \item{Core inputs}{\code{data}, \code{person}, \code{facets} (or \code{formula}), \code{score}, \code{model}, \code{method}, \code{person_score}.}
  \item{Model structure}{\code{step_facet}, \code{step_formula}, \code{slope_facet}, \code{facet_interactions}, \code{step_constraints}.}
  \item{Anchors and rubric}{\code{anchors}, \code{group_anchors}, \code{rating_min}, \code{rating_max}, \code{rating_levels}, \code{category_support}, \code{category_policy}, \code{weight}.}
  \item{Population and covariates}{\code{population_formula}, \code{person_data}, \code{population_sd}, \code{facet_formulas}, \code{facet_data}.}
  \item{Advanced specification and controls}{\code{spec}, \code{control}, \code{warn_connectivity}, \code{...}.}
}
}

\subsection{Input filtering, repeated ratings, and rubric bounds}{
Person and facet identifiers are trimmed before matching. Blank IDs, invalid score text and negative weights raise errors. Missing or zero-weight rows are counted and omitted. The encoding records their original row numbers. Its \code{row_events} table gives the one-based input row, column, reason and retention flag for each affected field or additional repeated observation. A row with multiple reasons can appear several times. Repeated person-facet cells retain all ratings and require inference review unless \code{repeated_ratings = "independent"} is specified. Gaps preserve the rubric. Unobserved anchor levels raise an error with candidate spellings. Use \code{on_unmatched_anchor = "warn"} (directly or in \code{spec}) to retain the fit for review. A partially observed group mean cannot be applied.

On a five-category rubric, specify \code{rating_min = 1, rating_max = 5}
even if a rater never uses 5. Common thresholds draw on all raters. With
free rater-specific thresholds, the missing endpoint can put the fit on a
likelihood boundary. Likewise, if every score on one criterion is 4, the
data cannot calibrate its own unrestricted threshold ladder. Inspect
\code{fit$steps} and \code{fit$readiness$reason_codes}. Use
\code{category_support} for limits imposed by the rubric. To inspect
observed ranges and within-level variation, see \code{\link{describe_mfrm_data}}.
}

\subsection{Anchors, centering, and scale identification}{
For ordinary unpenalized RSM/PCM JML and MML, benchmark ratings enter the
likelihood directly at their supplied ability (without quadrature integration
under MML), including all-minimum and all-maximum totals. Other persons follow
the usual JML extreme-score policy or MML population integration.
For a calibrated script, set \code{person} to a unique script identifier.
For a person's common ability, set it to the examinee identifier. A fixed
person value applies to every retained rating with that ID.
With \code{centering_scope = "auto"} and the default \code{noncenter_facet},
the first active non-person facet is allowed a free origin. Put the rater
facet first to estimate absolute severity on the benchmark scale, or name the
intended facet in \code{noncenter_facet}. Under MML with a mix of anchored and
unanchored persons, the default population model keeps an intercept so the
unanchored cohort mean and SD are estimated on the benchmark scale. When all
observed persons are anchored under MML, no population distribution is
estimated (\code{population$mode = "fixed_anchors"},
\code{quadrature_check$status = "exact_fixed_abilities"}). Explicit facet/step
anchors and centering constraints still apply. Person group means are
unsupported. Fixed persons have \code{MeasureState = "fixed_anchor"},
\code{ScoreMethod = "fixed_anchor"}, \code{WLEStatus = "fixed_anchor"}, and
missing individual standard errors and interval limits. The remaining estimates
and intervals condition on the supplied values. Prior calibration uncertainty
is excluded.

Direct, batch and workflow JML fits default to \code{xtreme = 0}. Supply one
finite nonnegative number in weighted total-score units. With zero adjustment,
unanchored extreme totals have no finite measure, Fair average or person
interval. An endpoint prediction for the recorded ratings does not replace
a missing Fair average. Ordinary unpenalized RSM/PCM JML omits
unanchored extreme persons from calibration. A positive adjustment moves
their subsequent scoring target inward from the observed endpoint. The
adjustment must be strictly smaller than both half the person's weighted
score range and the smallest positive weight among that person's ratings
with at least two allowed categories. This preserves ordering relative to
the adjacent attainable score and the opposite endpoint on the same plan.
Laplace-penalized JML includes adjusted persons in joint calibration.
When discrimination is freely estimated, a positive adjustment for any
unanchored extreme total can make calibration depend on the scale origin.
Such fits stop. Use \code{xtreme = 0}. See \code{\link{mfrmr_migration}}.

Use \code{summary(fit)$panel_size} to count people by the number of
retained positive-weight rating rows per person. Each row counts once
regardless of its weight. Multiple criteria on one performance may be
dependent. The table covers the calibration sample, including people
with fixed abilities. It does not measure overlap for a specific contrast.
\code{FixedPersons} and \code{UnanchoredPersons} partition \code{Persons}.
For ordinary unpenalized RSM or PCM JML, \code{OrdinaryJMLPersons}
counts those contributing to calibration at each length. An extreme
total excludes a person with a free ability, but a person with a fixed
ability still contributes. A missing assignment in an older fit can
make the table unavailable. There is no universal safe panel length.

Short panels can inflate JML differences even when numerical checks pass.
Adding people while keeping the number of ratings per person fixed
adds one nuisance ability per person. The resulting incidental-parameter
bias can persist. A Jeffreys penalty can reduce point bias while
intervals still miss too often. With freely estimated discriminations,
check slopes as well as locations. Fixing steps can affect the two
differently. MML integrates over ability and depends on the population
model. CML conditions on totals in supported RSM and PCM designs. With
varying discriminations, ordinary totals generally do not remove ability.
WLE scoring and adjustments to MML slope intervals do not correct joint
calibration bias.
Report the ratings per person, shared persons for each contrast and whether
steps were estimated or fixed. An interval conditions on supplied anchors.
The status \code{ready} does not establish nominal interval coverage.
Under the default one-slope-family GMFRM MML identification, an anchored facet leaves the cohort mean estimable when all other facet origins are set. With full-predictor slopes, moving a severity origin and the cohort mean by the same amount preserves response probabilities. For ability-only slopes the ability coefficient depends on the rating context, so an additive shift in severity need not have that interpretation.
With partial anchors and a population design that restricts the common mean, the fit reports that the remaining estimates condition on that restriction. An explicit zero cohort mean is a substantive assumption.
In GMFRM and Laplace-penalized JML the mean of the active person estimates is free when the facet origins are set. Choosing a freely translatable noncentered facet instead sets the active person mean to zero. The parameter count and joint covariance use this constraint.
For full-predictor GMFRM JML, anchors defining the unit release the
geometric-mean constraint on one slope family by default. Use
\code{spec = list(gpcm_scale_unit = "constraints")} to retain it.
A fixed-population GMFRM MML fit reports when both the cohort mean and
all facet origins are constrained. To allow an unanchored facet to carry
a common location shift, specify it in \code{noncenter_facet}.
Empirical Bayes postprocessing adds \code{ShrunkEstimate} and \code{ShrunkSE} (a plug-in posterior SD) alongside the likelihood calibration. Predictions, fair averages, diagnostics, likelihoods and intervals use that original calibration.

Fixed anchors for levels absent from the retained ratings are recorded with
\code{Status = "not_observed"} in \code{summary(fit)$anchor_application}.
Unknown facets, nonfinite values, and conflicting duplicates are errors.
A wholly absent anchor group is recorded. Partially observed anchor groups
are rejected because the declared mean applies to the full member set.

A deficit in the constrained facet-location design after
projecting out person locations is also flagged. MML allows one free
location per person in this check, including with unequal panel sizes.
The fit-wide check credits a common origin only if a free facet can
shift without changing any level differences. For example, if one rater
alone serves as teacher and always serves in that role, fixing the
population mean can permit convergence while comparisons of that rater
with peers still depend on the restriction.
Use \code{\link{mfrm_contrasts}} for contrast-specific
support and compare a plausible \code{population_alternative} on the
same ratings. Even full rank can coexist with sensitivity to the assumed
group means when few persons link the panels. This location check is not a proof of global
identifiability for all nonlinear slope or threshold structures.

The Generalized Many-Facet Rasch Model (GMFRM) is a unidimensional
adjacent-category model that estimates discrimination. The name follows Uto
and Ueno (2020), who use GMFRM for an extension of the many-facet Rasch model.
In the ordinary many-facet Rasch model, discrimination is held constant.
In this package, GMFRM covers a many-facet generalized partial credit model
(GPCM; Muraki, 1992) with facet-specific category steps and a rating-scale
form (many-facet RS-GPCM) with common category steps. These descriptions refer
to the fitted step structure. The response equation depends on the step
ownership and slope placement selected for the analysis.

To investigate discrimination, first choose the step pattern. Compare
common steps with an RSM or facet-specific steps with the matching PCM
on the same ratings. A rater's narrow observed category range alone
does not establish a shallow slope. Check shared persons and tasks,
category spacing, uncertainty and changes in predicted probabilities.
For predictions about new speakers, hold out each speaker's complete
set of ratings and refit on the others. Use the training population to
integrate over each held-out speaker's ability. Convergence and a lower
AIC do not guarantee that these predictions improve.

Let \eqn{c} denote the sum of the subtracted locations and the step.
With \code{slope_type = "full_predictor"} the adjacent log odds are
\eqn{\alpha(\theta-c)}. With \code{"ability_only"} they are
\eqn{\alpha\theta-c}. The two categories have equal probability at
\eqn{\theta=c} and \eqn{\theta=c/\alpha}, respectively. A positive
slope points toward higher recorded categories as the person measure
increases. Whether higher grades are desirable depends on the rubric.

For the response model in Uto and Ueno (2020, equation 9), set
\code{step_facet = "Rater"}, \code{slope_facet = c("Task", "Rater")} and
\code{spec = list(slope_reference = "Task", slope_type = "full_predictor")}.
In unanchored MML with a standard normal population, task locations sum to
zero and task slopes multiply to one. Each rater has a severity, a slope
and a set of steps that sum to zero across transitions. MML integrates over
ability. The paper uses Bayesian estimation with Hamiltonian Monte Carlo.
The printed equation uses a unit multiplier. To compare slopes with the
Appendix Stan code, divide the non-reference slope family by \eqn{D = 1.7}
while keeping ability fixed (see the normal-metric rescaling recipe in the
\emph{GMFRM in Practice} guide).

For example, a design may have six non-person facets and estimate separate
slopes only for raters and criteria. With unanchored MML, a fixed standard
normal population and multiple slope families, the first family in
\code{slope_facet} other than \code{slope_reference} carries the overall
discrimination. Each remaining family has geometric mean one. Comparing
slopes across levels within a family avoids attributing the common multiplier
to a particular facet. Confounded assignments can still prevent estimation
of separate effects. Report the step facet,
slope placement, scale identification, and estimation method when
describing the fitted model. Estimates use the logistic metric (scaling
constant \eqn{D = 1}); see the \emph{GMFRM in Practice} guide for the exact
reparameterization to the normal metric (for example \eqn{D = 1.7}) for
comparison with normal-metric GMFRM or IRT results. \code{summary(fit)$model_label} gives the
display label for a fitted model. The model code is \code{"GPCM"}.

Under the usual unanchored one-family MML specification, the slope
geometric mean is one and the population mean and SD are estimated.
With two families, multiplying all slopes in one by a constant and
dividing those in the other by the same constant leaves their product
unchanged. In \code{tidy(fit, "slopes")}, check \code{scale_constraint}
and compare \code{relative_slope} within the same family. This point
estimate divides each slope by \code{family_gm}. For example, 1.2 means
a 20 percent steeper change in adjacent log odds than at the family
reference. It says nothing about a rater's accuracy. The confidence
limits apply to the original fitted slope. See
\code{\link{confint.mfrm_fit}} for limitations in sparse designs.
}

\subsection{Estimators, quadrature checks, and boundary audits}{
Non-unit observation weights leave point estimates available but withhold
inferential reporting because the supported weight interpretation has not
been validated. CML requires unit weights on retained ratings and rejects
Laplace facet regularization. Its finite-MLE check uses score patterns at
the observed person totals. A numerical failure in the direction search
can trigger a retry without scaling. A verified candidate is recorded in
\code{boundary_audit$unscaled_retry}. A retry alone cannot establish a
finite solution. A detected boundary or an unresolved check withholds
inferential results. The fitted optimizer values remain available for review.

The CML boundary check can verify separation even when the optimizer
fails to converge. After a detected boundary, inspect
\code{summary(fit)$readiness$category_bounds} for category counts at an
attainable limit with the observed assignments and person totals fixed.
For MML, \code{summary(fit)$readiness$variance_check} describes a hold
on the population variance. See \code{\link{mfrmr_messages}} for the
distinction between weak precision and a limit at zero.

The \code{JML_jeffreys} option is implemented for RSM and PCM.
It aims to reduce bias. Consistency with a fixed number of observations
per person is not guaranteed.
\code{method = "JML_jeffreys"} requires invertible joint information to
compute the penalty and standard errors. If two rater panels share criteria
but rate separate sets of persons, the panel severity difference requires a
link such as a commonly rated person or sufficient external anchors. The
fit raises an R error if the joint information is numerically singular.

When the initial fit converges but its two-facet step calibration is
unavailable, automatic quadrature stops before comparing expected scores.
The fit retains the audit and reports \code{step_calibration_unavailable}
in \code{quadrature_check$status}. Inspect \code{readiness} and
\code{\link{mfrm_step_thresholds}} before interpreting the fit.
For two-facet steps, \code{mfrm_step_thresholds(fit)$unused_categories}
locates gaps by facet level and observed pair. A gap within one pair
can coexist with an identified additive calibration.

With \code{mml_integration = "auto"} (the MML default), fixed quadrature
fits at \eqn{q} and \eqn{2q+1} points are compared. Refinement continues until
stable, nonconverged, or the next order exceeds \code{max(255, 2*q+1)}
for the initial q. If the fixed sequence is unstable, the adaptive sequence
restarts at the initial q using the best available starting estimates and
the same regular order limit. If the last adaptive fit converges and all
sensitivity measures are finite but the check remains unstable, one additional
order is allowed. The result records both the regular and effective order
limits with the comparison history. Relative free-parameter
changes, absolute expected-score changes, and log-likelihood changes per rating
are checked against \code{1e-4}, \code{1e-4}, and \code{1e-6}, respectively.
Relative structural SE changes and covariance changes scaled by the outer
product of refined SEs must each be at most \code{1e-3}.
When all calibration parameters and the population distribution are fixed,
the three structural changes are zero. For both estimated and fixed
calibrations, automatic quadrature checks the maximum absolute EAP change
(\code{1e-4} logits) and maximum relative posterior SD change (\code{1e-3})
across observed persons with free abilities, including when WLE is the
primary score. Person intervals remain conditional on
the supplied calibration and population assumptions.
The results and selected order are retained in \code{quadrature_check}.
With large discrimination products, category probabilities can change
sharply between nodes. If stability is unconfirmed, use the reported
log likelihood and information criteria for diagnostics only.
A failed check withholds inferential reporting; increase \code{quad_points} and
inspect stability. Agreement at these two orders is a sensitivity check, not a
bound on integration error, global-optimum guarantee, or coverage validation.

With \code{mml_integration = "fixed"} or \code{"adaptive"}, the requested
order and fitted calibration are retained. Holding that calibration and
the population parameters fixed, the fit compares each EAP and posterior
SD to adaptive 63-point integration and checks the adaptive 31-point rule
against the same reference. \code{person_quadrature_check$differences}
records the larger change in each moment, in the units above. A failed or
missing check withholds EAP uncertainty for the affected persons
(\code{person_quadrature_not_verified}), including limits derived from
the EAP for Fair Average. Inspect \code{person_quadrature_check$blocked}
and refit with automatic integration. Raw moments in \code{person} are
retained for numerical diagnosis. The check does not establish the
accuracy of the calibration at the requested order or evaluate WLE precision.

\code{Converged} reports the optimizer stopping condition. Separately,
\code{summary$InferenceReady} and \code{readiness$reason_codes} report failed
connectivity, convergence, finite-parameter, or positive-definite information checks.
If the graph is connected but the fitted location check finds a rank
deficit, the printed result explains the affected comparisons. For MML,
some comparisons depend on population assumptions. For JML and CML,
some effects cannot be separated under the fitted model. This check
uses the fitted model's constraints and can differ from the pre-fit
assignment check in \code{\link{check_mfrm_connectivity}}.
For JML, inspect \code{boundary_audit} even when optimization converges.
An interaction can separate the scores even if each facet has balanced
marginal totals. The check includes fitted interactions and excludes
unanchored extreme persons omitted from calibration. With unpenalized
full-predictor GMFRM and no adjusted extreme scores, positive discrimination
preserves the signs of the probability comparisons used to check directions
in abilities, locations and steps. With free ability-only slopes or adjusted
extreme scores the GMFRM check holds abilities fixed. Neither check rules
out divergence involving changes in discrimination. A detected direction
withholds interaction standard errors, Wald tests and confidence intervals.
The estimates retained in this case are optimizer endpoints.
For a connected graph with such a finding and a recognized active rater
facet, \code{summary(fit)$rater_links} describes groups of raters linked
by persons or by each other active facet separately.

For unified RSM and PCM MML, the population location terms must be
identifiable together with the constrained facet effects. A rank-deficient
joint design cannot identify these effects separately. Recheck the rating
assignments, fixed reference values and population formula.
For unpenalized RSM/PCM MML, \code{boundary_audit} uses the required dependency \pkg{lpSolve}
to seek a structural direction that improves every observed category probability
without changing person ability. A certified direction implies no finite structural
MLE and makes inference unavailable. Failure to find this sufficient condition is
not a general proof of existence; GPCM boundaries and all population-boundary
directions are not covered by this particular test. An unsuccessful numerical boundary check keeps inference unavailable.

When a declared category has no observations, the MML step check uses the
actual facet constraints and free population location terms, holding slopes
and population scale fixed. A supported step that can vary along a direction
preserving or increasing all observed category probabilities is withheld.
A fixed location or fixed population can anchor a finite step even when an
endpoint category has no observations. These checks do not establish finite-sample coverage.
}

\subsection{Standard errors, fit statistics, and saved objects}{
For unpenalized GMFRM JML, model SEs for structural parameters (facet
locations, steps and discrimination) include uncertainty from the fitted
abilities. A singular joint information matrix withholds this covariance.
Person scoring SEs condition on the fitted calibration. Earlier saved
GMFRM JML fits retain their original SEs. Refit the ratings for joint SEs.
The fit summary labels the structural covariance used by new GMFRM JML fits.
Short panels can still give Wald intervals with below-nominal coverage.
When a log-discrimination SE exceeds 3 and all other checks pass,
\code{confint()} and \code{tidy()} show structural Wald limits for review.
The fit retains \code{review_required} status. If the solver fails to
converge or the joint information is singular, treat the numerical
coordinates as optimizer endpoints. The warning class is
\code{mfrm_interval_warning}. Inspect \code{summary(fit)$readiness}
and the overlap of the rating assignments.

Standard-error columns serve distinct purposes: \code{ModelSE} is the
model-based inverse-information SE under conditional independence (and for MML
\code{EAP} person scores in \code{fit$person$ModelSE}, the posterior SD
conditional on the calibration); \code{RealSE} multiplies \code{ModelSE} by
\eqn{\max(1, \sqrt{\mathrm{InfitMnSq}})} as a descriptive misfit inflation;
\code{SandwichSE} (MML structural tables) is a person-clustered Huber-White SE
that allows within-person dependence but relies on enough independent
persons contributing to the target. \code{WLE_SE} is Warm's conditional
ability SE at each person's \code{WLE}. \code{as.data.frame(fit)} returns
non-person facets by default; use \code{as.data.frame(fit, component = "person")}
or \code{fit$person} for person estimates. When converting R help pages to plain
text programmatically, set \code{tools::Rd2txt_options(underline_titles = FALSE)}
so terminal title-underline escapes do not strip underscores from argument names.

Person and facet point-estimate fit statistics (\code{InfitMnSq}, \code{InfitZSTD},
\code{OutfitMnSq}, \code{OutfitZSTD}), expected averages, \code{FairM}/\code{FairZ},
\code{RealSE} (\code{ModelSE * sqrt(max(1, InfitMnSq))}), and local-bias
diagnostics use the primary person score (\code{EAP} or \code{WLE} for MML). In addition, \code{method = "MML"} populates deterministic
posterior-integrated fit columns (\code{PostInfitMnSq}, \code{PostInfitZSTD},
\code{PostOutfitMnSq}, \code{PostOutfitZSTD}) integrating squared residuals and
conditional moments over each person's quadrature posterior \eqn{P(\theta \mid \mathbf{y}_p)},
with \code{NA} for these four columns under non-MML estimators. Differences
from plug-in values need not have the same direction for all elements.
See \code{\link{diagnose_mfrm}} for comparisons with TAM. Selecting MML
\code{person_score = "WLE"} changes plug-in quantities as well as \code{person$Estimate};
the EAP and posterior SD remain available in separate columns.
In \code{summary(fit)$facets}, the usual fit columns display the
posterior-integrated statistics when these are available. Check
\code{summary(fit)$fit_basis} before comparing them with the plug-in
columns in \code{fit$facets}.

All estimators return the same \code{mfrm_fit} schema and work with
\code{mfrm_workflow(fit = ...)}. The encoding retains the source row positions
in \code{fit$encoding$retained_rows}. The implementation is selected internally.
Refit saved objects from older versions
using their original data and model specification. Relabelling their class
does not convert the underlying parameter and covariance layout.
}
}
\references{
Muraki, E. (1992). A generalized partial credit model: Application of an EM
algorithm. \emph{Applied Psychological Measurement, 16}(2), 159--176.
\doi{10.1177/014662169201600206}.

Uto, M., and Ueno, M. (2020). A generalized many-facet Rasch model and its
Bayesian estimation using Hamiltonian Monte Carlo. \emph{Behaviormetrika, 47},
469--496. \doi{10.1007/s41237-020-00115-7}.
}
\section{What supports person intervals?}{
Use \code{\link{describe_mfrm_data}} before fitting, then pass the same
\code{rating_records} to the fit. Check \code{fit$person_intervals} or
\code{diagnose_mfrm(fit)$person_intervals}. A converged calibration alone
cannot establish that the retained ratings identify the intended ability
or that the reported uncertainty is reliable.

\describe{
  \item{\code{plan}}{The original assignment roster, one row per person
    and combination of fitted facets. Include assigned readings with missing
    scores and people with no scores. Exclude unassigned combinations. Use the
    input column names. The fit keeps the identifiers and selection flags.
    When two rosters are supplied, their person and facet keys must
    match irrespective of order. Selection flags on either roster are used
    and must agree by key when supplied on both.
    An export of the observed rows alone cannot reveal lost assignments.}
  \item{\code{rater}}{Name of the rater facet. This takes precedence over
    column names in agreement, rater tables, linkage warnings and plots.
    For example, use \code{rating_records = list(rater = "Teacher")} when
    the column \code{RaterTask} identifies tasks. Inspect \code{by_person} for
    observed rater counts and additional rows per rater. Check whether the
    same impression could affect multiple criteria on the same performance.}
  \item{\code{dependence}}{\code{"independent"} assumes conditional
    independence. Use \code{"halo"} for known shared impressions. The
    number of criteria alone cannot distinguish these cases.}
  \item{\code{missing}}{Use \code{"none"} for complete assigned records,
    \code{"random"} for random loss independent of the scores, or
    \code{"score"} if retention depends on an unobserved rating.}
  \item{\code{sharing}}{Use \code{"none"} for no extra readings,
    \code{"random"} for random assignment, \code{"score"} for an initial
    score rule or \code{"quota"} for a fixed quota. For either selection
    rule, supply logical \code{Initial} and \code{Selected} in the plan.
    Record one initial rater per person, one decision repeated across
    all their rows, and additional assignments to other raters only
    for selected people. With \code{"none"}, either a non-initial
    assignment or a positive selection flag contradicts the declaration,
    even when only one of the two logical columns is supplied.
    Include unselected people and keep the original
    ratings under their original keys.}
  \item{\code{cutoff}}{Optional with \code{"score"}. A person is selected
    when the sum of all initial grades in original rubric units is at or
    below this value. Other rules, including quota ties, require review.}
}

The last three process declarations default to \code{"unknown"}. The
assignment check cannot detect a grade overwritten under the original key,
prove random loss or verify the absence of a halo effect. Check source logs.
For more than one independent decision per person, review each route
separately. The single-decision check cannot establish their validity.

Read \code{identification} for calibration, observation process and independence.
Read \code{checks} for reasons and actions, and \code{by_person} for individual
exceptions, including people with no usable ratings. Under score or quota
selection, compare \code{InitialPlanned} with \code{InitialObserved} and
\code{AdditionalPlanned} with \code{AdditionalObserved} when the plan
identifies first readings. These counts refer to assigned rating cells.
\code{Selected} records a decision even if no additional mark survives.
\code{review} leaves otherwise available intervals visible while assumptions
are unresolved. \code{withheld} suppresses person precision and common-plan
Fair intervals. Examples include known dependence, score-dependent loss,
contradictory plans and missing first scores under selective extra reading.
A shared calibration can affect everyone. Treat remaining point scores as
descriptive. Check facet assumptions separately. \code{conditional} means
the available checks passed under the declarations. Individual numerical
or identification problems can still block an interval.

With \code{dependence = "halo"}, the numerical solution can still be
\code{ready}. Shared impressions cannot count as independent evidence.
Model and sandwich SEs, calibration tests, local bias tests and G or D
projections using those records are withheld. Review the point estimates
as descriptions. A hypothetical plan assuming independent scores cannot
certify precision in this sample.

Loss that depends on the unobserved grade can bias the shared calibration.
For example, retaining high marks less often for one rater can look like
greater severity. With \code{missing = "score"}, \code{score_dependent_missing}
blocks calibration inference across estimators unless all assignments
and retained rows match without omissions. Even with complete records,
the declaration still triggers a review that withholds person precision.

When a score or quota determines further readings, a lost first mark can
remove the very information that explains who received another rating.
The fit then withholds calibration inference with
\code{initial_ratings_unavailable}. A separate ledger supplied later to
\code{\link{mfrm_contrasts}} cannot restore a mark to the fitted likelihood.
Restore the original ratings and refit.

If all first marks are retained and additional marks alone are lost independently of
scores, MML can still use the observed ratings. Supply the full plan and
\code{missing = "random"}. This requires a valid population and rating
model, selection based on recorded history and separate selection parameters.

For ordinary CML, choosing additional ratings by the first score or a
score quota can change the possible allocations at a given person total.
This affects the shared calibration, even if every first score is kept.
The fit retains descriptive coefficients but withholds inference, including
person intervals and facet comparisons, with \code{cml_score_selection}
or \code{cml_quota_selection}. A verified rule that cannot vary with the
score (for example, a cutoff at the highest possible total) does not
trigger this hold. Refit saved CML results that predate this check with
their original assignment records. See \code{\link{mfrm_contrasts}}.

No correction is estimated for the observation process. Even with a complete
roster, EAP intervals can miss more often in either ability tail. The
common-plan transformation holds the fitted curve fixed. No interval is
provided for observed-design Fair(M). A nominal level cannot guarantee
coverage for a specific examinee.
}

\section{Item response models without raters}{
For one independent response per person and item, set \code{facets = "Item"}
with the actual item column name. Keep the person identifier separate.
Several ratings of one response require a design accounting for the raters.
\itemize{
  \item Use \code{model = "RSM"} for the binary Rasch model or for a
  shared rating scale with more categories.
  \item For a partial credit model use \code{model = "PCM"} and
  \code{step_facet = "Item"}. Add the item location to a centered step
  to obtain the adjacent-category threshold.
  \item For item-specific discrimination, use \code{model = "GPCM"},
  \code{method = "MML"}, and set both \code{slope_facet} and
  \code{step_facet} to \code{"Item"}. With binary scores this gives a
  two-parameter logistic model (2PL). For a standard normal ability
  distribution with free item locations and slopes, also specify
  \code{population_sd = 1} and
  \code{spec = list(noncenter_facet = "Item",
  gpcm_mml_identification = "unconstrained_slopes")}.
}
An item location is a difficulty by default. Match the estimation method,
origin, unit and person scoring rule before comparing calibrations.
Low discrimination can make item difficulty intervals unreliable in small
samples. Examine the fitted slopes, uncertainty and readiness. See the
item-only examples in \code{vignette("mfrmr-workflow", package = "mfrmr")}.
}

\seealso{
Use \code{\link{check_mfrm_connectivity}} before fitting.
For a fitted model see \code{\link{diagnose_mfrm}},
\code{\link{mfrm_contrasts}}, \code{\link{estimate_bias}},
\code{\link{analyze_dff}} and \code{\link{plot.mfrm_fit}}.
For earlier settings and saved fits see \code{\link{mfrmr_migration}}.
}
\examples{
# One row is one rating. Four raters score 48 people on four criteria.
ratings <- load_mfrmr_data("example_core")
# Estimate rater severity with a common four-category scale.
fit_default <- fit_mfrm(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "RSM", rating_min = 1, rating_max = 4
)
s <- summary(fit_default)
s$panel_size
stopifnot(with(s$panel_size, sum(Ratings * Persons)) == fit_default$n_obs)
s$overview[c("Persons", "N", "RatingRangeSource", "Converged", "InferenceReady")]
# Higher rater estimates mean greater severity. FairM is on the rubric scale.
fit_default$facets[, c("Facet", "Level", "Estimate", "RealSE", "FairM", "InfitMnSq")]

# The calibration is ready. Individual intervals still need records of
# assignment, missing marks, shared readings and conditional independence.
glance(fit_default)[c("inference_status", "person_interval_status")]
fit_default$person_intervals$checks
stopifnot(fit_default$readiness$ready,
          fit_default$person_intervals$status == "review")

# Keep decimal grades in rubric units. Matching category ranks preserve
# the calibration and the expected mark follows the linear recoding.
half <- ratings
half$Score <- 1 + (half$Score - 1) / 2
half_fit <- fit_mfrm(half, "Person", c("Rater", "Criterion"), "Score",
                     rating_levels = seq(1, 2.5, by = 0.5), missing_codes = 0)
head(half_fit$person$FairM)

stopifnot(isTRUE(all.equal(half_fit$person$FairM,
                           1 + (fit_default$person$FairM - 1) / 2)))

# Here the study design specifies every combination in advance.
# For real data use the assignment file, including people with no scores.
roster <- expand.grid(Person = unique(ratings$Person), Rater = unique(ratings$Rater),
                      Criterion = unique(ratings$Criterion))
records <- list(plan = roster, rater = "Rater", dependence = "halo",
                sharing = "random", missing = "none")
checked <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                    rating_records = records)
checked$person_intervals$checks
stopifnot(all(is.na(confint(checked, component = "person"))))

# Scoring under the same calibration
# Report the fitted population SD separately from the spread of EAP scores.
c(fitted_SD = unname(coef(fit_default, "population")["Pop:SD"]),
  EAP_spread = sd(fit_default$person$EAP))

# MML calibration with formula interface and Warm's WLE person scoring
fit_mml <- fit_mfrm(
  ratings,
  person = "Person",
  formula = ~ Rater + Criterion,
  score = "Score",
  model = "RSM", rating_min = 1, rating_max = 4,
  person_score = "WLE"
)
fit_mml$facets[, c("Facet", "Level", "Estimate", "RealSE", "FairM", "InfitMnSq")]
# The primary scores change. The fitted facet locations stay the same.
head(fit_mml$person[c("Person", "EAP", "PosteriorSD", "WLE", "WLE_SE", "WLEStatus")])
stopifnot(isTRUE(all.equal(coef(fit_default, "facets"), coef(fit_mml, "facets"))),
          isTRUE(all.equal(fit_mml$person$Estimate, fit_default$person$WLE)))

# GMFRM with criterion-specific discrimination and predicted scores
fit_gpcm <- fit_mfrm(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "GPCM", rating_min = 1, rating_max = 4,
  step_facet = "Criterion",
  slope_facet = "Criterion",
  control = list(quad_points = 21L)
)
# The confidence limits describe estimate. The ratio is a point estimate.
tidy(fit_gpcm, "slopes")[c("term", "estimate", "family_gm", "relative_slope",
                           "scale_constraint", "conf.low", "conf.high")]
predict(fit_gpcm, newdata = data.frame(theta = 0, Rater = "R01", Criterion = "Content"))

# Rater steps with two slope families (the criteria play the task role).
by_rater <- fit_mfrm(
  ratings, "Person", c("Criterion", "Rater"), "Score",
  model = "GMFRM", method = "MML", rating_min = 1, rating_max = 4,
  step_facet = "Rater", slope_facet = c("Criterion", "Rater"),
  spec = list(slope_reference = "Criterion", slope_type = "full_predictor")
)
by_rater$steps[, c("ScaleLevel", "FromCategory", "ToCategory", "Estimate")]
summary(by_rater)$slopes[, c("Facet", "Level", "Estimate", "FamilyGM",
                             "RelativeSlope", "ScaleConstraint")]
# Keep ability fixed and rescale only the non-reference slope family.
# Convert the SEs too, so all displayed slope quantities use D = 1.7.
r <- subset(by_rater$slopes, Facet == "Rater")
normal <- transform(r, Estimate = Estimate / 1.7, LogEstimate = LogEstimate - log(1.7),
                    ModelSE = ModelSE / 1.7, SandwichSE = SandwichSE / 1.7)
normal
stopifnot(isTRUE(all.equal(exp(normal$LogEstimate), normal$Estimate)))

# Same two ratings per person. Count discordant pairs before fitting.
pairs <- data.frame(Person = rep(1:60, 2), Rater = rep(c("A","B"), each = 60),
                    Score = rep(c(1,0,1,0,1,0,1), c(16,26,18,16,8,18,18)))
table(pairs$Score[pairs$Rater == "A"], pairs$Score[pairs$Rater == "B"])
paired_fit <- function(m) fit_mfrm(pairs,"Person","Rater","Score",method=m,
                                    rating_min=0, rating_max=1)
joint <- paired_fit("JML")
summary(joint)$panel_size  # 36 extreme totals leave 24 informative pairs
gap <- function(f) mfrm_contrasts(f, list(B_A=c(B=1,A=-1)), "Rater")
gap(joint)$estimates[c("Estimate","Lower","Upper","Note")]
conditional <- gap(paired_fit("CML"))
# This factor of two is specific to this paired binary design.
# Do not divide estimates from other designs by two.
stopifnot(abs(conditional$estimates$Estimate - log(16/8)) < 1e-6,
          abs(gap(joint)$estimates$Estimate - 2*log(16/8)) < 1e-6)

# Anchored benchmark scripts (ordinary MML or JML)
benchmarks <- data.frame(Facet = "Person", Level = c("P001", "P002"),
                         Anchor = c(-1, 1))
panel <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                  method = "MML", anchors = benchmarks, rating_min = 1, rating_max = 4)
# Fixed scores have no estimated SE. External benchmark uncertainty is excluded.
panel$person[panel$person$ScoreMethod == "fixed_anchor",
             c("Person", "Estimate", "ModelSE")]

# Binary Rasch calibration without raters (CML)
set.seed(42)
items <- paste0("I", 1:8)
responses <- expand.grid(Person = 1:400, Item = items, stringsAsFactors = FALSE)
theta <- rnorm(400)
difficulty <- seq(-1.4, 1.4, length.out = 8)
eta <- theta[responses$Person] - difficulty[match(responses$Item, items)]
responses$Score <- rbinom(nrow(responses), 1, plogis(eta))
rasch <- fit_mfrm(responses, "Person", "Item", "Score",
                  model = "RSM", method = "CML", rating_min = 0, rating_max = 1)
# Compare item difficulties on the same centered scale. CML conditioned
# on person totals and did not estimate the population variance.
item_table <- rasch$facets[, c("Level", "Estimate", "ModelSE")]
item_table$GeneratingDifficulty <- difficulty[match(item_table$Level, items)]
item_table
stopifnot(abs(sum(item_table$Estimate)) < 1e-8)
}
