# Estimate Many-Facet Ordered-Response Measurement Models (RSM, PCM, and GMFRM)

Primary estimation entry point for Rating Scale (`"RSM"`), Partial
Credit (`"PCM"`), and Generalized Many-Facet Rasch Models (GMFRM,
selected with `model = "GPCM"`) across Marginal (`"MML"`), Joint
(`"JML"`), Jeffreys-penalized Joint (`"JML_jeffreys"`), and Conditional
(`"CML"`) Maximum Likelihood in C++. Supports element and group-mean
anchors, fixed or shared `step_constraints`, declarative
`category_support` for mixed binary/polytomous rubrics, explanatory
`facet_formulas` with element covariates, joint `facet_interactions`,
empirical Bayes or Laplace `facet_shrinkage`, Warm's (1989) `WLE`
scoring, and automatic pre-estimation connectivity and identifiability
checks.

## Usage

``` r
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
  step_formula = NULL)
```

## Arguments

- data:

  A `data.frame` of observed ratings in long format (one row per
  observed rating; missing assignments are absent rows rather than
  zeros).

- person:

  Character string naming the person (examinee/target) identifier
  column.

- formula:

  Optional named argument for a one-sided facet design. Use column names
  as categorical facets, `+` for main effects and `:` for two-way
  interactions. For example, `~ Rater + Task + Rater:Group` estimates
  rater severity, task difficulty and rater-specific departures by
  group. The interaction sums to zero over each margin; the Group main
  effect is fixed at zero. Include `+ Group` for a group main effect in
  the rating model. Use `population_formula` for group differences in
  the ability mean under MML. Supply `person` and `score` separately.
  The formula replaces `facets`, `facet_interactions` and
  `dummy_facets`. Main-effect facets retain their listed order, followed
  by interaction-only facets. Select steps separately with `step_facet`
  or `step_formula`. The location formula adds no intercept.

- step_formula:

  Optional named one-sided formula for two-facet MML. Use
  `~ Rater + Criterion` for additive steps or `~ Rater:Criterion` for
  distinct steps in each observed pair. Supply it once, directly or in
  `spec`, and omit `step_facet`. See
  [`mfrm_step_thresholds`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_step_thresholds.md)
  for the resulting crossings.

- facets:

  Character vector naming one or more non-person facet columns (e.g.,
  `c("Rater", "Criterion")`). By default, non-person facets carry
  negative sign (`Sign = -1`) so larger logit estimates represent higher
  rater severity or higher task/criterion difficulty.

- score:

  Character string naming the integer or numeric rubric score column.
  Convert factor labels to numeric rubric values before using the
  unified engine.

- model:

  `"GMFRM"` is accepted as an alias for `"GPCM"`; fitted objects retain
  the code `"GPCM"`. Measurement model family: `"RSM"` (shared step
  thresholds across elements), `"PCM"` (facet-specific step thresholds
  governed by `step_facet`), or `"GPCM"` (GMFRM with facet-specific
  discrimination and steps governed by `slope_facet` and `step_facet`).

- method:

  Estimation method: `"MML"` (Gauss-Hermite or Laplace-adaptive marginal
  ML), `"JML"` / `"JMLE"` (joint ML), `"JML_jeffreys"`
  (Jeffreys/Firth-penalized JML with finite extreme-score estimates and
  Block-Schur standard errors), or `"CML"` (conditional ML conditioning
  on person total scores for `"RSM"` and `"PCM"`).

- step_facet:

  One facet name from `facets` for PCM or GMFRM. Each level of this
  facet has its own centered step thresholds. Multiple names are an
  error. In GMFRM, `NULL` selects the last slope family and `"Common"`
  shares steps across all ratings.

- slope_facet:

  For GMFRM, names of the non-person facets whose levels have their own
  discrimination. Each rating's slope is the product of the slopes for
  its selected levels. Other columns in `facets` can contribute additive
  location effects. MML accepts more than two slope families. Evidence
  for recovery with these specifications is limited.

- rating_min:

  Optional integer lower bound of the rubric scale. Inferred from
  observed scores if `NULL`.

- rating_max:

  Optional integer upper bound of the rubric scale. Inferred from
  observed scores if `NULL`.

- weight:

  Optional character string naming a nonnegative observation case-weight
  column in `data`.

- anchors:

  Optional `data.frame` with columns `Facet`, `Level`, and `Anchor`
  fixing individual facet elements to known logit values. Ordinary
  RSM/PCM JML also accepts individual abilities. Use `Facet = "Person"`
  or the name of the `person` column, with its observed ID in `Level`
  (see
  [`make_anchor_table`](https://ryuya-dot-com.github.io/mfrmr/reference/make_anchor_table.md)).

- group_anchors:

  Optional `data.frame` with columns `Facet`, `Level`, `Group`, and
  `GroupValue` constraining subset means of facet elements.

- population_formula:

  Optional one-sided latent-regression formula (e.g., `~ Group`) for
  person ability means under `method = "MML"`. With centered RSM/PCM
  facets the default estimates a common normal mean and variance,
  equivalent to `~ 1`. If a noncentered facet can absorb the common
  location, its location sets the mean to zero. Specify `~ 0` to
  estimate only the variance. With no formula,
  `spec = list(population_sd = 1)` reproduces the earlier fixed
  standard-normal fit. A positive `population_sd` without a formula
  fixes a zero-mean normal distribution. With a formula it holds the SD
  fixed while estimating the identifiable mean coefficients. For
  example, `population_formula = ~ 1, population_sd = 0.5` estimates a
  common mean at SD 0.5.

- person_data:

  Optional `data.frame` of person-level covariates with one row per
  person ID when `population_formula` is supplied. Missing or non-finite
  values in referenced covariates are rejected before estimation with a
  list of affected person IDs.

- population_sd:

  Optional positive scalar fixing the person ability standard deviation
  (in logits) under `method = "MML"`. With `population_formula = NULL`,
  `population_sd = 1` fixes a standard normal \\N(0, 1)\\ distribution
  (matching `mfrmr` 0.3.2 and `TAM` defaults). With a
  `population_formula` (e.g.,
  `population_formula = ~ 1, population_sd = 0.5`), the mean
  coefficients are estimated conditional on that SD.

- facet_interactions:

  Optional list of length-2 character vectors (e.g.,
  `list(c("Rater", "Criterion"))`) estimating sum-to-zero 2-way
  interaction terms jointly with main effects.

- step_constraints:

  Optional `data.frame` with columns `Level`, `From`, `To`, and `Value`
  or `Group` fixing or tying step transitions across levels while
  preserving within-ladder sum-to-zero identification.

- category_support:

  Optional `data.frame` with columns `Level`, `Min`, and `Max` declaring
  inclusive per-level category bounds on the original rubric scale for
  mixed binary/polytomous rubrics.

- category_policy:

  Optional character string matching
  [`describe_mfrm_data`](https://ryuya-dot-com.github.io/mfrmr/reference/describe_mfrm_data.md):
  `"preserve"` (default when `NULL`) retains integer rubric spacing
  across unobserved intermediate scores. `"collapse"` is rejected in
  `fit_mfrm()` so empty rubric categories are never merged silently.

- facet_formulas:

  Optional named list of one-sided covariate formulas (e.g.,
  `list(Rater = ~ Experience)`) decomposing facet locations via
  explanatory linear predictors.

- facet_data:

  Optional named list of element-level covariate `data.frame`s
  corresponding to `facet_formulas`, with one row per element ID in each
  table.

- person_score:

  Primary person ability estimator stored in `fit$person$Estimate`:
  `"auto"` (`"EAP"` for `MML`, `"WLE"` for `CML`, `"JML"` for `JML`),
  `"EAP"`, or `"WLE"` (Warm, 1989).

- warn_connectivity:

  Logical; if `TRUE` (default), audits multi-facet graph connectivity,
  design rank, and interior category support prior to optimization and
  emits a warning if disconnected subsets or rank deficiencies are
  detected.

- spec:

  Optional named list of advanced model specification settings,
  including `slope_reference` (reference slope family for the
  geometric-mean constraints described below), `slope_type`
  (`"full_predictor"` or `"ability_only"`), `gpcm_mml_identification`
  (`"free_population"`, `"fixed_standard_normal"`, or
  `"unconstrained_slopes"`; free slopes need a fixed population SD or
  distinct anchors, otherwise the fit stops because the scale is not
  identified), `gpcm_scale_unit` (`"auto"` or `"constraints"`; under
  full-predictor slopes, distinct anchored values within a facet or
  fixed nonzero steps fix the scale unit, so `"auto"` releases the slope
  geometric mean of a single or the non-reference family, or the default
  fixed SD, and estimates the cohort SD; `"constraints"` keeps the
  former constraints as an additional restriction), `noncenter_facet`,
  `positive_facets`, `dummy_facets`, and `centering_scope`. Under the
  default `"auto"`, an applied individual or group anchor sets the
  origin of its facet and the other elements on that facet are free.
  Unanchored facets keep their specified identification. With two or
  more GPCM slope families and no population specification, an applied
  anchor also frees the cohort mean and SD; supply `population_sd` to
  keep a fixed cohort distribution. Use `"remainder"` to impose a zero
  sum on the remaining free elements or `"facet"` to impose a zero sum
  on the entire partially anchored facet.

- control:

  Optional named list of numerical and regularization controls,
  including `quad_points` (default `31`), `mml_integration` (`"auto"`
  (default for MML), `"fixed"`, or `"adaptive"`), `facet_shrinkage`
  (`"none"`, `"empirical_bayes"`, or `"laplace"`), `facet_prior_sd`,
  `slope_prior_sd` (normal priors, in logits, on facet locations and
  log-slopes; each log-slope is penalized around its family's mean and
  an anchored facet around its own mean, so the priors move with the
  scale unit and anchored origin), `xtreme`, `whexact`, `maxit`, and
  `reltol`.

- ...:

  Additional supported specification or control arguments, supplied by
  name. In particular, `missing_codes` recodes specified values before
  retaining complete rating rows: an explicit vector applies to the
  score and identifier columns; `TRUE` or `"default"` applies the
  default codes (99, 999, -1, N, NA, n/a, period, blank) to scores only.

## Value

An object of class `"mfrm_fit"` containing:

- `person`: `data.frame` of person ability estimates (`Estimate`,
  `ModelSE`, `RealSE`, `WLE`, `WLE_SE`, `WLEStatus`, `FairM`, `FairZ`,
  `InfitMnSq`, `OutfitMnSq`, `ExtremeFlag`).

- `facets`: `data.frame` of non-person facet location estimates,
  `ModelSE`, `RealSE`, `SandwichSE`, `FairM`, and fit statistics. A
  fixed location can have zero model SE in this calibration table
  because it has no free parameter. To report estimated uncertainty, use
  [`tidy`](https://ryuya-dot-com.github.io/mfrmr/reference/tidy.md) or
  [`diagnose_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md).
  Both mark fixed locations and return missing estimated SEs.
  Uncertainty in an externally supplied anchor is outside this
  conditional calibration.

- `steps`: Andrich step estimates and model-based standard errors. For
  ordinary JML, a free step's `ModelSE` is the square root of the
  corresponding diagonal of `vcov(fit, component = "steps")`. The
  default Wald interval uses this SE and respects the within-ladder
  constraints. Without a custom step map, `TransitionSE` retains the
  single-transition information approximation previously reported as
  `ModelSE`.

- `slopes`: `data.frame` of GPCM discrimination estimates (`Estimate`,
  `LogEstimate`, `ModelSE`, `SandwichSE`) when `model = "GPCM"`.

- `local_bias`: when `bias_facets` is specified, cell shifts with facet
  and element labels, target direction, individual unadjusted 95% t
  intervals, active row counts, weighted score bounds, signed endpoint
  corrections, category use and inference reasons. See
  [`estimate_bias`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md)
  for the finite-solution and weight rules.

- `population`, `connectivity`, `summary`: latent distribution summary,
  connectivity audit, and model fit indices (`loglik`, `aic`, `bic`).

For ordinary unpenalized RSM and PCM JML, `fit$summary` and
`summary(fit)$overview` report three counts of rating rows: `N` after
input filtering, `CalibrationRows` in the joint likelihood, and
`FitDiagnosticRows` in the plug-in Infit/Outfit calculations. Each
positive-weight row counts once. A free person with an extreme total
contributes no calibration rows, even when a finite extreme score is
reported. A person at a supplied fixed ability contributes their
ratings. A row can enter calibration and have too little predicted score
variance for fit diagnostics. The element tables' `ObsCount` is a
diagnostic weight total. For older compatible fits, `summary(fit)`
reconstructs the counts where possible. The diagnostic row count is
unavailable for older fits with non-unit weights. Supports
[`summary()`](https://rdrr.io/r/base/summary.html),
[`plot()`](https://rdrr.io/r/graphics/plot.default.html),
[`predict()`](https://rdrr.io/r/stats/predict.html),
[`coef()`](https://rdrr.io/r/stats/coef.html),
[`vcov()`](https://rdrr.io/r/stats/vcov.html),
[`confint()`](https://rdrr.io/r/stats/confint.html),
[`anova()`](https://rdrr.io/r/stats/anova.html),
[`logLik()`](https://rdrr.io/r/stats/logLik.html),
[`AIC()`](https://rdrr.io/r/stats/AIC.html),
[`BIC()`](https://rdrr.io/r/stats/AIC.html),
[`fitted()`](https://rdrr.io/r/stats/fitted.values.html), and
[`residuals()`](https://rdrr.io/r/stats/residuals.html).

For RSM or PCM MML with a fixed person distribution, calibration emits a
`mfrm_fixed_population_warning`. The fixed mean, SD and reason code are
recorded in `fit$population$fixed_assumption`. Facet and step intervals
from an inference-ready fit are conditional on these values. With a
supplied SD and fitted mean, the fixed assumption names the SD and
intervals remain available for identifiable mean coefficients.

## Details

**Two-facet steps.** Use two distinct facet columns in PCM or GMFRM with
MML and a single category range. Specify `rating_min` and `rating_max`
to retain rubric endpoints even when unused. GMFRM requires both columns
in `slope_facet` and full-predictor slopes. The two facets must be
connected through observed pairs. A location interaction requires every
pair to be observed and must be requested separately. For example,
`formula = ~ Rater + Criterion + Rater:Criterion` can be combined with
`step_formula = ~ Rater + Criterion`. Only a single plus sign or colon
joining two names is accepted in `step_formula`. Mixed category bounds,
custom step constraints, dummy facets, group anchors, facet regression,
latent regression, and shrinkage are unavailable with this option.

The `steps` table contains centered offsets. For the ability at which
adjacent categories have equal probability use
[`mfrm_step_thresholds`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_step_thresholds.md).
An unobserved pair of known levels can be projected under additivity.
Fixed-calibration scoring requires observed pairs in both models.

For two-facet steps, `fit$person$StepCalibrationStatus` records the
calibration status alongside `WLEStatus`, which describes the numerical
solution of each person's score equation. A root can converge even if
the calibration is unidentified. In that case the person table retains
diagnostic estimates, and `predict(fit, type = "wle")` withholds scores
and reports the reason. Use `as.data.frame(fit, component = "person")`
to retrieve the status from earlier saved fits that stored it only in
the step calibration.

### Starting point and argument layout

Specify `model = "RSM", method = "JML"` for a standard `FACETS`-aligned
baseline, or omit `method` to use the package default `"MML"` (which
estimates cohort ability mean and SD and supports `GMFRM`). Use the
named top-level arguments for common data and model choices (including
`population_sd` and `formula`), `spec = list(...)` for advanced
identification settings (such as `noncenter_facet`, `positive_facets`,
or `gpcm_mml_identification`), and `control = list(...)` for numerical
and optimizer settings (such as `quad_points`, `mml_integration`, or
`maxit`). Passing a `spec` or `control` entry directly via `...` is
accepted as an interactive shorthand; do not supply the same setting in
two places.

### Input filtering, repeated ratings, and rubric bounds

Person and facet identifiers are trimmed before matching. Blank IDs,
invalid score text and negative weights raise errors. Missing or
zero-weight rows are counted and omitted. The encoding records their
original row numbers. Its `row_events` table gives the one-based input
row, column, reason and retention flag for each affected field or
additional repeated observation. A row with multiple reasons can appear
several times. Repeated person-facet cells retain all ratings and
require inference review unless `repeated_ratings = "independent"` is
specified. Gaps preserve the rubric. Unobserved anchor levels raise an
error with candidate spellings. Use `on_unmatched_anchor = "warn"`
(directly or in `spec`) to retain the fit for review. A partially
observed group mean cannot be applied.

On a five-category rubric, specify `rating_min = 1, rating_max = 5` even
if a rater never uses 5. Common thresholds draw on all raters. With free
rater-specific thresholds, the missing endpoint can put the fit on a
likelihood boundary. Likewise, if every score on one criterion is 4, the
data cannot calibrate its own unrestricted threshold ladder. Inspect
`fit$steps` and `fit$readiness$reason_codes`. Use `category_support` for
limits imposed by the rubric. To inspect observed ranges and
within-level variation, see
[`describe_mfrm_data`](https://ryuya-dot-com.github.io/mfrmr/reference/describe_mfrm_data.md).

### Anchors, centering, and scale identification

For ordinary unpenalized RSM/PCM JML, benchmark ratings enter the joint
likelihood at their supplied ability, including all-minimum and
all-maximum totals. Other persons follow the usual JML extreme-score
policy. For a calibrated script, set `person` to a unique script
identifier. For a person's common ability, set it to the examinee
identifier. A fixed person value applies to every retained rating with
that ID. With `centering_scope = "auto"` and the default
`noncenter_facet`, the first active non-person facet is allowed a free
origin. Put the rater facet first to estimate absolute severity on the
benchmark scale, or name the intended facet in `noncenter_facet`.
Explicit facet/step anchors and centering constraints still apply.
Person group means are unsupported. Fixed persons have
`ScoreMethod = "fixed_anchor"` and missing individual standard errors
and interval limits. The remaining estimates and intervals condition on
the supplied values. Prior calibration uncertainty is excluded.

For ordinary JML with `xtreme = 0`, unanchored extreme persons are
excluded from calibration. Positive `xtreme` in unpenalized RSM/PCM
adjusts their subsequent person scores. The GPCM and penalized JML
solver includes adjusted extreme persons in joint calibration when
`xtreme > 0`. Comparisons across these settings require a common
extreme-score policy. Under the default one-slope-family GMFRM MML
identification, an anchored facet leaves the cohort mean estimable when
all other facet origins are set. With full-predictor slopes, moving a
severity origin and the cohort mean by the same amount preserves
response probabilities. For ability-only slopes the ability coefficient
depends on the rating context, so an additive shift in severity need not
have that interpretation. With partial anchors and a population design
that restricts the common mean, the fit reports that the remaining
estimates condition on that restriction. An explicit zero cohort mean is
a substantive assumption. In GMFRM and Laplace-penalized JML the mean of
the active person estimates is free when the facet origins are set.
Choosing a freely translatable noncentered facet instead sets the active
person mean to zero. The parameter count and joint covariance use this
constraint. For full-predictor GMFRM JML, anchors defining the unit
release the geometric-mean constraint on one slope family by default.
Use `spec = list(gpcm_scale_unit = "constraints")` to retain it. A
fixed-population GMFRM MML fit reports when both the cohort mean and all
facet origins are constrained. To allow an unanchored facet to carry a
common location shift, specify it in `noncenter_facet`. Empirical Bayes
postprocessing adds `ShrunkEstimate` and `ShrunkSE` (a plug-in posterior
SD) alongside the likelihood calibration. Predictions, fair averages,
diagnostics, likelihoods and intervals use that original calibration.

Fixed anchors for levels absent from the retained ratings are recorded
with `Status = "not_observed"` in `summary(fit)$anchor_application`.
Unknown facets, nonfinite values, and conflicting duplicates are errors.
A wholly absent anchor group is recorded. Partially observed anchor
groups are rejected because the declared mean applies to the full member
set.

A deficit in the constrained facet-location design after projecting out
centered person-location contrasts is also flagged: MML comparisons then
rely on population assumptions when effective anchors do not resolve the
deficit. This conditional location check is not a proof of global
identifiability for all nonlinear slope or threshold structures.

The Generalized Many-Facet Rasch Model (GMFRM) is a unidimensional
adjacent-category model that estimates discrimination. The name follows
Uto and Ueno (2020), who use GMFRM for an extension of the many-facet
Rasch model. In the ordinary many-facet Rasch model, discrimination is
held constant. In this package, GMFRM covers a many-facet generalized
partial credit model (GPCM; Muraki, 1992) with facet-specific category
steps and a rating-scale form (many-facet RS-GPCM) with common category
steps. These descriptions refer to the fitted step structure. The
response equation depends on the step ownership and slope placement
selected for the analysis.

For the response model in Uto and Ueno (2020, equation 9), set
`step_facet = "Rater"`, `slope_facet = c("Task", "Rater")` and
`spec = list(slope_reference = "Task", slope_type = "full_predictor")`.
In unanchored MML with a standard normal population, task locations sum
to zero and task slopes multiply to one. Each rater has a severity, a
slope and a set of steps that sum to zero across transitions. MML
integrates over ability. The paper uses Bayesian estimation with
Hamiltonian Monte Carlo. The printed equation uses a unit multiplier. To
compare slopes with the Appendix Stan code, use
[`convert_mfrm_metric`](https://ryuya-dot-com.github.io/mfrmr/reference/convert_mfrm_metric.md)
with `constant = 1.7` and `preserve = "ability"`.

For example, a design may have six non-person facets and estimate
separate slopes only for raters and criteria. With unanchored MML, a
fixed standard normal population and multiple slope families, the first
family in `slope_facet` other than `slope_reference` carries the overall
discrimination. Each remaining family has geometric mean one. Comparing
slopes across levels within a family avoids attributing the common
multiplier to a particular facet. Confounded assignments can still
prevent estimation of separate effects. Report the step facet, slope
placement, scale identification, and estimation method when describing
the fitted model. Estimates use the logistic metric (scaling constant
\\D = 1\\);
[`convert_mfrm_metric`](https://ryuya-dot-com.github.io/mfrmr/reference/convert_mfrm_metric.md)
reports the same calibration on the normal metric (for example \\D =
1.7\\) for comparison with normal-metric GMFRM or IRT results.
`summary(fit)$model_label` gives the display label for a fitted model;
the model code is `"GPCM"`.

### Estimators, quadrature checks, and boundary audits

Non-unit observation weights leave point estimates available but
withhold inferential reporting because the supported weight
interpretation has not been validated. CML requires unit weights on
retained ratings and rejects Laplace facet regularization. Its
finite-MLE check uses score patterns at the observed person totals. A
detected likelihood boundary withholds inferential results. The fitted
optimizer values remain available for review.

`method = "JML_jeffreys"` requires invertible joint information to
compute the penalty and standard errors. If two rater panels share
criteria but rate separate sets of persons, the panel severity
difference requires a link such as a commonly rated person or sufficient
external anchors. The fit raises an R error if the joint information is
numerically singular.

When the initial fit converges but its two-facet step calibration is
unavailable, automatic quadrature stops before comparing expected
scores. The fit retains the audit and reports
`step_calibration_unavailable` in `quadrature_check$status`. Inspect
`readiness` and
[`mfrm_step_thresholds`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_step_thresholds.md)
before interpreting the fit. For two-facet steps,
`mfrm_step_thresholds(fit)$unused_categories` locates gaps by facet
level and observed pair. A gap within one pair can coexist with an
identified additive calibration.

With `mml_integration = "auto"` (the MML default), fixed quadrature fits
at \\q\\ and \\2q+1\\ points are compared. Refinement continues until
stable, nonconverged, or the next order exceeds `max(255, 2*q+1)` for
the initial q. If the fixed sequence is unstable, the adaptive sequence
restarts at the initial q using the best available starting estimates
and the same regular order limit. If the last adaptive fit converges and
all sensitivity measures are finite but the check remains unstable, one
additional order is allowed. The result records both the regular and
effective order limits with the comparison history. Relative
free-parameter changes, absolute expected-score changes, and
log-likelihood changes per rating are checked against `1e-4`, `1e-4`,
and `1e-6`, respectively. Relative structural SE changes and covariance
changes scaled by the outer product of refined SEs must each be at most
`1e-3`. When all calibration parameters and the population distribution
are fixed, the three structural changes are zero. Automatic quadrature
also checks the maximum absolute EAP change (`1e-4`) and maximum
relative posterior SD change (`1e-3`) across persons in this case,
including when WLE is the primary score. Person intervals remain
conditional on the supplied calibration and population assumptions. The
results and selected order are retained in `quadrature_check`. With
large discrimination products, category probabilities can change sharply
between nodes. If stability is unconfirmed, use the reported log
likelihood and information criteria for diagnostics only. A failed check
withholds inferential reporting; increase `quad_points` and inspect
stability. Agreement at these two orders is a sensitivity check, not a
bound on integration error, global-optimum guarantee, or coverage
validation.

`Converged` reports the optimizer stopping condition. Separately,
`summary$InferenceReady` and `readiness$reason_codes` report failed
connectivity, convergence, finite-parameter, or positive-definite
information checks. If the graph is connected but the fitted location
check finds a rank deficit, the printed result explains the affected
comparisons. For MML, some comparisons depend on population assumptions.
For JML and CML, some effects cannot be separated under the fitted
model. This check uses the fitted model's constraints and can differ
from the pre-fit assignment check in
[`check_mfrm_connectivity`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.md).
For a connected graph with such a finding and a recognized active rater
facet, `summary(fit)$rater_links` describes groups of raters linked by
persons or by each other active facet separately.

For unified RSM and PCM MML, the population location terms must be
identifiable together with the constrained facet effects. A
rank-deficient joint design cannot identify these effects separately.
Recheck the rating assignments, fixed reference values and population
formula. For unpenalized RSM/PCM MML, `boundary_audit` uses the required
dependency lpSolve to seek a structural direction that improves every
observed category probability without changing person ability. A
certified direction implies no finite structural MLE and makes inference
unavailable. Failure to find this sufficient condition is not a general
proof of existence; GPCM boundaries and all population-boundary
directions are not covered by this particular test. An unsuccessful
numerical boundary check keeps inference unavailable.

When a declared category has no observations, the MML step check uses
the actual facet constraints and free population location terms, holding
slopes and population scale fixed. A supported step that can vary along
a direction preserving or increasing all observed category probabilities
is withheld. A fixed location or fixed population can anchor a finite
step even when an endpoint category has no observations. These checks do
not establish finite-sample coverage.

### Standard errors, fit statistics, and saved objects

For unpenalized GMFRM JML, model SEs for structural parameters (facet
locations, steps and discrimination) include uncertainty from the fitted
abilities. A singular joint information matrix withholds this
covariance. Person scoring SEs condition on the fitted calibration.
Earlier saved GMFRM JML fits retain their original SEs. Refit the
ratings for joint SEs. The fit summary labels the structural covariance
used by new GMFRM JML fits. Short panels can still give Wald intervals
with below-nominal coverage. When a log-discrimination SE exceeds 3 and
all other checks pass,
[`confint()`](https://rdrr.io/r/stats/confint.html) and
[`tidy()`](https://ryuya-dot-com.github.io/mfrmr/reference/tidy.md) show
structural Wald limits for review. The fit retains `review_required`
status. If the solver fails to converge or the joint information is
singular, treat the numerical coordinates as optimizer endpoints. The
warning class is `mfrm_interval_warning`. Inspect
`summary(fit)$readiness` and the overlap of the rating assignments.

Standard-error columns serve distinct purposes: `ModelSE` is the
model-based inverse-information SE under conditional independence (and
for MML `EAP` person scores in `fit$person$ModelSE`, the posterior SD
conditional on the calibration); `RealSE` multiplies `ModelSE` by
\\\max(1, \sqrt{\mathrm{InfitMnSq}})\\ as a descriptive misfit
inflation; `SandwichSE` (MML structural tables) is a person-clustered
Huber-White SE robust to within-person dependence; and `WLE_SE` is
Warm's conditional ability SE at each person's `WLE`. Note:
`as.data.frame(fit)` returns non-person facets by default; use
`as.data.frame(fit, component = "person")` or `fit$person` for person
estimates. When converting R help pages to plain text programmatically,
set `tools::Rd2txt_options(underline_titles = FALSE)` so terminal
title-underline escapes do not strip underscores from argument names.

Person and facet point-estimate fit statistics (`InfitMnSq`,
`InfitZSTD`, `OutfitMnSq`, `OutfitZSTD`), expected averages,
`FairM`/`FairZ`, `RealSE` (`ModelSE * sqrt(max(1, InfitMnSq))`), and
local-bias diagnostics use the primary person score (`EAP` or `WLE` for
MML, matching
[`TAM::msq.itemfitWLE`](https://rdrr.io/pkg/TAM/man/msq.itemfit.html)
when `person_score = "WLE"`, and `JML` for FACETS compatibility). In
addition, `method = "MML"` populates deterministic posterior-integrated
fit columns (`PostInfitMnSq`, `PostInfitZSTD`, `PostOutfitMnSq`,
`PostOutfitZSTD`) integrating squared residuals and conditional moments
over each person's quadrature posterior \\P(\theta \mid
\mathbf{y}\_p)\\, matching
[`TAM::msq.itemfit`](https://rdrr.io/pkg/TAM/man/msq.itemfit.html)
without sparse point-substitution downward shift (for non-MML estimators
these four columns are `NA`). Selecting MML `person_score = "WLE"`
changes plug-in quantities as well as `person$Estimate`; the EAP and
posterior SD remain available in separate columns.

All estimators return the same `mfrm_fit` schema and work with
`mfrm_workflow(fit = ...)`. The encoding retains the source row
positions in `fit$encoding$retained_rows`. The implementation is
selected internally. Refit saved objects from older versions using their
original data and model specification. Relabelling their class does not
convert the underlying parameter and covariance layout.

## References

Muraki, E. (1992). A generalized partial credit model: Application of an
EM algorithm. *Applied Psychological Measurement, 16*(2), 159–176.
[doi:10.1177/014662169201600206](https://doi.org/10.1177/014662169201600206)
.

Uto, M., and Ueno, M. (2020). A generalized many-facet Rasch model and
its Bayesian estimation using Hamiltonian Monte Carlo. *Behaviormetrika,
47*, 469–496.
[doi:10.1007/s41237-020-00115-7](https://doi.org/10.1007/s41237-020-00115-7)
.

## Item response models without raters

For one independent response per person and item, set `facets = "Item"`
with the actual item column name. Keep the person identifier separate.
Several ratings of one response require a design accounting for the
raters.

- Use `model = "RSM"` for the binary Rasch model or for a shared rating
  scale with more categories.

- For a partial credit model use `model = "PCM"` and
  `step_facet = "Item"`. Add the item location to a centered step to
  obtain the adjacent-category threshold.

- For item-specific discrimination, use `model = "GPCM"`,
  `method = "MML"`, and set both `slope_facet` and `step_facet` to
  `"Item"`. With binary scores this gives a two-parameter logistic model
  (2PL). For a standard normal ability distribution with free item
  locations and slopes, also specify `population_sd = 1` and
  `spec = list(noncenter_facet = "Item", gpcm_mml_identification = "unconstrained_slopes")`.

An item location is a difficulty by default. Match the estimation
method, origin, unit and person scoring rule before comparing
calibrations. Low discrimination can make item difficulty intervals
unreliable in small samples. Examine the fitted slopes, uncertainty and
readiness. See the item-only examples in
[`vignette("mfrmr-workflow", package = "mfrmr")`](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-workflow.md).

## See also

[`mfrm_analysis`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md),
[`check_mfrm_connectivity`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.md),
[`diagnose_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md),
[`estimate_bias`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md),
[`analyze_dff`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md),
[`plot.mfrm_fit`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md),
[`convert_mfrm_metric`](https://ryuya-dot-com.github.io/mfrmr/reference/convert_mfrm_metric.md)

## Examples

``` r
# Load bundled 4-rater x 4-criterion analytic rubric ratings (1 row = 1 rating)
ratings <- load_mfrmr_data("example_core")

# 1. Standard FACETS-aligned baseline: RSM via JML
fit_jml <- fit_mfrm(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "RSM",
  method = "JML"
)
fit_jml$facets[, c("Facet", "Level", "Estimate", "RealSE", "FairM", "InfitMnSq")]
#>       Facet        Level    Estimate     RealSE    FairM InfitMnSq
#> 1     Rater          R01 -0.19574635 0.09972770 2.640718 1.0505515
#> 2     Rater          R02 -0.32878127 0.09769556 2.726812 0.9226018
#> 3     Rater          R03  0.19108968 0.09724039 2.385967 0.9642965
#> 4     Rater          R04  0.33343794 0.09939661 2.292377 1.0365355
#> 5 Criterion     Accuracy  0.24872653 0.09839346 2.347981 1.0198669
#> 6 Criterion      Content -0.41504436 0.09851041 2.781838 1.0078349
#> 7 Criterion     Language  0.09731791 0.10100407 2.447907 1.0805232
#> 8 Criterion Organization  0.06899992 0.09714619 2.466622 0.8664858

# 2. MML calibration with formula interface and Warm's WLE person scoring
fit_mml <- fit_mfrm(
  ratings,
  person = "Person",
  formula = ~ Rater + Criterion,
  score = "Score",
  model = "RSM",
  method = "MML",
  person_score = "WLE"
)
fit_mml$facets[, c("Facet", "Level", "Estimate", "RealSE", "FairM", "InfitMnSq")]
#>       Facet        Level    Estimate     RealSE    FairM InfitMnSq
#> 1     Rater          R01 -0.18292095 0.08200060 2.637956 0.9944853
#> 2     Rater          R02 -0.30735561 0.08308526 2.723215 0.8716036
#> 3     Rater          R03  0.17863661 0.08192437 2.386005 0.9139543
#> 4     Rater          R04  0.31163995 0.08305055 2.293618 0.9824158
#> 5 Criterion     Accuracy  0.23250790 0.08234058 2.348482 0.9638320
#> 6 Criterion      Content -0.38809704 0.08410675 2.777733 0.9536911
#> 7 Criterion     Language  0.09102646 0.08264095 2.447198 1.0268331
#> 8 Criterion Organization  0.06456268 0.08148501 2.465699 0.8187822

# 3. GMFRM with criterion-specific discrimination and predicted scores
fit_gpcm <- fit_mfrm(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "GPCM",
  step_facet = "Criterion",
  slope_facet = "Criterion",
  control = list(quad_points = 21L)
)
fit_gpcm$slopes[, c("Facet", "Level", "Estimate", "ModelSE")]
#>       Facet        Level  Estimate   ModelSE
#> 1 Criterion     Accuracy 0.9137136 0.1211395
#> 2 Criterion      Content 0.9226405 0.1286745
#> 3 Criterion     Language 1.0682775 0.1473626
#> 4 Criterion Organization 1.1103843 0.1456419
predict(fit_gpcm, newdata = data.frame(theta = 0, Rater = "R01", Criterion = "Content"))
#> [1] 2.879796

# Rater steps with two slope families (the criteria play the task role).
by_rater <- fit_mfrm(
  ratings, "Person", c("Criterion", "Rater"), "Score",
  model = "GMFRM", method = "MML",
  step_facet = "Rater", slope_facet = c("Criterion", "Rater"),
  spec = list(slope_reference = "Criterion", slope_type = "full_predictor")
)
by_rater$steps[, c("ScaleLevel", "FromCategory", "ToCategory", "Estimate")]
#>    ScaleLevel FromCategory ToCategory    Estimate
#> 1         R01            1          2 -1.12222071
#> 2         R01            2          3 -0.27748553
#> 3         R01            3          4  1.39970624
#> 4         R02            1          2 -1.50219527
#> 5         R02            2          3 -0.08247292
#> 6         R02            3          4  1.58466819
#> 7         R03            1          2 -1.26527729
#> 8         R03            2          3  0.10109088
#> 9         R03            3          4  1.16418641
#> 10        R04            1          2 -1.19155321
#> 11        R04            2          3  0.12978019
#> 12        R04            3          4  1.06177303
convert_mfrm_metric(by_rater, 1.7, preserve = "ability")$slopes
#> # A tibble: 8 × 9
#>   Facet     SlopeFacet   Level  LogEstimate Estimate ModelSE SandwichSE ObsCount
#>   <chr>     <chr>        <chr>        <dbl>    <dbl>   <dbl>      <dbl>    <dbl>
#> 1 Criterion Accuracy     Accur…     -0.0739    0.929  0.121      0.144       192
#> 2 Criterion Content      Conte…     -0.0440    0.957  0.127      0.120       192
#> 3 Criterion Language     Langu…     -0.0590    0.943  0.131      0.128       192
#> 4 Criterion Organization Organ…      0.177     1.19   0.150      0.150       192
#> 5 Rater     R01          R01        -0.649     0.523  0.0991     0.102       192
#> 6 Rater     R02          R02        -0.561     0.570  0.106      0.0879      192
#> 7 Rater     R03          R03        -0.489     0.613  0.114      0.105       192
#> 8 Rater     R04          R04        -0.543     0.581  0.110      0.109       192
#> # ℹ 1 more variable: Formula <chr>

# 4. Anchored benchmark scripts (ordinary JML)
benchmarks <- data.frame(Facet = "Person", Level = c("P001", "P002"),
                         Anchor = c(-1, 1))
panel <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                  method = "JML", anchors = benchmarks)
panel$person[panel$person$ScoreMethod == "fixed_anchor",
             c("Person", "Estimate", "ModelSE")]
#>   Person Estimate ModelSE
#> 1   P001       -1      NA
#> 2   P002        1      NA

# 5. Binary Rasch calibration without raters (CML)
set.seed(42)
items <- paste0("I", 1:8)
responses <- expand.grid(Person = 1:400, Item = items, stringsAsFactors = FALSE)
theta <- rnorm(400)
difficulty <- seq(-1.4, 1.4, length.out = 8)
eta <- theta[responses$Person] - difficulty[match(responses$Item, items)]
responses$Score <- rbinom(nrow(responses), 1, plogis(eta))
rasch <- fit_mfrm(responses, "Person", "Item", "Score",
                  model = "RSM", method = "CML", rating_min = 0, rating_max = 1)
rasch$facets[, c("Level", "Estimate", "ModelSE")]
#>   Level     Estimate   ModelSE
#> 1    I1 -1.504868166 0.1211615
#> 2    I2 -0.908276532 0.1083694
#> 3    I3 -0.365557145 0.1028928
#> 4    I4 -0.084839656 0.1021239
#> 5    I5  0.008355469 0.1021647
#> 6    I6  0.645964467 0.1063636
#> 7    I7  0.827896709 0.1088404
#> 8    I8  1.381324854 0.1201001
```
