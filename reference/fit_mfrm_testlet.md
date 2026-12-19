# Estimate 1-Stage and 2-Stage Hierarchical Random-Testlet MFRM Calibrations

Estimates many-facet Rating Scale (`"RSM"`) and Partial Credit (`"PCM"`)
models by marginal maximum likelihood with one nested person-block
random effect (for example `testlet = "Rater"` for within-performance
rater halo or `testlet = "Task"` for prompt/essay dependence) or a
two-stage hierarchical tree of nested random effects (for example
`testlet = c("Task", "Rater")`), using recursive Gauss-Hermite
quadrature in C++. For related dimension reduction methods see Cai
(2010) and Cai, Yang and Hansen (2011). `mfrm_testlet_batch_fit()`
reuses pre-encoded hierarchical assignment structures and, when
verification is off, warm-starts across columns of `score_matrix` for
simulation studies.

## Usage

``` r
fit_mfrm_testlet(
  data, person = "Person", testlet = NULL, facets = NULL,
  score = "Score", model = c("RSM", "PCM"), step_facet = NULL,
  rating_min = NULL, rating_max = NULL, anchors = NULL, weight = NULL,
  fixed_population_mean = NULL, fixed_person_variance = NULL,
  fixed_testlet_variance = NULL, quad_points = 31L,
  inner_quad_points = 15L, leaf_quad_points = inner_quad_points,
  verify_quadrature = TRUE, maxit = 300L, reltol = 1e-08,
  missing = c("omit", "fail"),
  on_unmatched_anchor = c("error", "warn"),
  repeated_ratings = c("review", "independent"), include_fair = TRUE)

mfrm_testlet_batch_fit(
  data, score_matrix, person = "Person", testlet = NULL,
  facets = NULL, score = "Score", model = c("RSM", "PCM"),
  step_facet = NULL, rating_min = NULL, rating_max = NULL,
  anchors = NULL, fixed_population_mean = NULL,
  fixed_person_variance = NULL, fixed_testlet_variance = NULL,
  quad_points = 31L, inner_quad_points = 15L,
  leaf_quad_points = inner_quad_points, verify_quadrature = TRUE,
  maxit = 300L, reltol = 1e-08,
  on_unmatched_anchor = c("error", "warn"),
  repeated_ratings = c("review", "independent"), include_fair = TRUE,
  FUN = NULL)

# S3 method for class 'mfrm_testlet'
summary(object, level = 0.95, se_type = c("model", "sandwich"), ...,
  facet_contrasts = NULL, contrast_facet = "Rater", response_id = NULL,
  conf.level = level, tolerance = NULL)

# S3 method for class 'mfrm_testlet'
anova(object, ..., nested = TRUE)

# S3 method for class 'mfrm_testlet'
predict(
  object, newdata = NULL,
  type = c("fair_score", "person", "log_predictive"),
  reference_plan = NULL, ci_level = 0.95, ...)

# S3 method for class 'mfrm_testlet'
confint(
  object, parm = c("facets", "variance", "steps"),
  level = 0.95, se_type = c("model", "sandwich"), ...)

# S3 method for class 'mfrm_testlet'
vcov(
  object, facet = NULL, se_type = c("model", "sandwich"), ...)

# S3 method for class 'mfrm_testlet'
coef(
  object, type = c("all", "facets", "steps", "variance", "person"), ...)

# S3 method for class 'mfrm_testlet'
as.data.frame(
  x, row.names = NULL, optional = FALSE,
  component = c("facets", "variance", "person", "steps"), ...)
```

## Arguments

- tolerance:

  Optional practical tolerance in logits. Supply a nonnegative
  half-width or a lower and upper limit containing zero.

- facet_contrasts:

  Named signed comparisons to include in the summary and its printed
  output.

- contrast_facet:

  Fixed facet to compare.

- response_id:

  Optional retained performance identifier for shared-response counts.

- conf.level:

  Confidence level for the summary intervals, including contrasts.
  Defaults to `level`.

- data:

  A `data.frame` of ordinal ratings.

- score_matrix:

  Integer or numeric matrix with `nrow(data)` rows and one column per
  replicate dataset for `mfrm_testlet_batch_fit()`.

- person:

  Character string naming the examinee identifier column (default
  `"Person"`).

- testlet:

  Character vector of length 1 (single random block within person, e.g.
  `"Rater"` or `"Task"`) or length 2 (two-stage nested random hierarchy
  within person, e.g. `c("Task", "Rater")` representing
  `Person -> Task -> Task:Rater`). Columns named in `testlet` may
  simultaneously appear in `facets` as fixed main effects.

- facets:

  Optional character vector of fixed-effect facet column names.

- score:

  Character string naming the integer rubric score column (default
  `"Score"`).

- model:

  Category threshold structure: `"RSM"` (common step thresholds) or
  `"PCM"` (step thresholds varying across `step_facet`).

- step_facet:

  Facet column owning step thresholds when `model = "PCM"`.

- rating_min, rating_max:

  Optional integer lower and upper rubric bounds.

- anchors:

  Optional `data.frame` with columns `Facet`, `Level`, and `Anchor`
  fixing selected facet locations.

- weight:

  Optional column name of nonnegative observation weights. Zero weights
  exclude a row. Inference and prediction require unit weights on
  retained rows. Raising a category probability to an observation weight
  generally changes the sum across possible scores.

- fixed_population_mean:

  Optional fixed examinee ability mean.

- fixed_person_variance:

  Optional fixed examinee ability variance (`>= 0`).

- fixed_testlet_variance:

  Optional fixed testlet variance (nonnegative scalar, or length-2
  vector for two-stage models where `NA` leaves one stage free; `0`
  recovers ordinary additive MML).

- quad_points:

  Integer Gauss-Hermite quadrature order for examinee ability
  integration.

- inner_quad_points:

  Integer Gauss-Hermite quadrature order for Level-1 testlet integration
  (default `15L`).

- leaf_quad_points:

  Integer Gauss-Hermite quadrature order for Level-2 nested sub-testlet
  integration when `length(testlet) == 2L`.

- verify_quadrature:

  When `TRUE`, checks log-likelihood, score and posterior moment
  stability by varying active axes separately and together. At the
  maximum of 243 nodes the check uses the interlaced 242-node rule.
  Other active axes use higher orders. If a free person or testlet
  variance is zero and the likelihood gradient there is positive beyond
  the convergence tolerance, the solver can re-estimate it and check the
  updated fit. Specified fixed values are retained. The solver also
  tries free variances at zero and a start with larger variances. A
  competing solution must improve the log likelihood by more than
  \\10^{-4}\\ on a common higher-order grid. This search can take longer
  and does not guarantee a global maximum. Verified batch fits use
  independent starts across columns. A free person variance at zero or a
  parameter at its search limit can cause inference to be withheld. Both
  entry points default to `TRUE`. With `FALSE`, estimates and log
  likelihood are diagnostic only. Stability is unknown, inference and
  person scores are withheld and column order may affect batch
  estimates.

- maxit:

  Maximum `L-BFGS-B` iterations per start.

- reltol:

  Projected gradient convergence tolerance.

- missing:

  `"omit"` (default) drops incomplete rows; `"fail"` raises an error.

- on_unmatched_anchor:

  `"error"` (default) rejects anchor rows whose levels are absent from
  retained ratings; `"warn"` warns and withholds inference.

- repeated_ratings:

  `"review"` (default) flags duplicate rating cells across
  `(person, testlet, facets)` for review and withholds inference;
  `"independent"` declares them independent repeat occasions.

- include_fair:

  Keep `FairM`, `FairLower` and `FairUpper` in the person table by
  default. Set to `FALSE` to defer this calculation to
  [`predict()`](https://rdrr.io/r/stats/predict.html).

- FUN:

  Optional function of a single fit, called in column order even for
  failed replicates. Only its result is stored. A function error stops
  the batch. Use `NULL` to keep all fits.

- object, x:

  A fitted `"mfrm_testlet"` object.

- newdata:

  Optional `data.frame` of new or held-out ratings scored against frozen
  fixed calibration parameters.

- type:

  For [`predict()`](https://rdrr.io/r/stats/predict.html):
  `"fair_score"` returns testlet-marginalized expected rubric scores and
  conditional posterior intervals on a common reference plan (for fitted
  examinees or `newdata`), `"person"` returns examinee EAP scores and
  posterior standard deviations, and `"log_predictive"` evaluates exact
  conditional marginal log-predictive scores \\\log p(y\_{\mathrm{new}}
  \mid y\_{\mathrm{obs}}, \hat{\psi})\\ on `newdata`. For
  [`coef()`](https://rdrr.io/r/stats/coef.html): selects `"all"`,
  `"facets"`, `"steps"`, `"variance"`, or `"person"`.

- reference_plan:

  Optional `data.frame` specifying fixed-facet combinations (and
  optional finite positive numeric `Weight`) for `type = "fair_score"`
  and the optional fair-score columns of the fitted person table. `NULL`
  evaluates at the centered reference origin.

- ci_level, level:

  Two-sided interval confidence level in \\(0, 1)\\.

- parm:

  Parameter table for
  [`confint()`](https://rdrr.io/r/stats/confint.html): `"facets"`,
  `"variance"`, or `"steps"`.

- se_type:

  `"model"` uses observed information; `"sandwich"` uses
  person-clustered Huber-White covariance.

- facet:

  Optional fixed-facet name for
  [`vcov()`](https://rdrr.io/r/stats/vcov.html); `NULL` returns the
  covariance matrix of interior free coordinates.

- row.names, optional:

  Passed to
  [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html)
  conventions.

- component:

  Table extracted by
  [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html):
  `"facets"`, `"variance"`, `"person"`, or `"steps"`.

- nested:

  Request a likelihood-ratio test when the nesting and regularity of the
  two fits can be established.

- ...:

  Additional method arguments.

## Value

`fit_mfrm_testlet()` returns an S3 object of class `"mfrm_testlet"`
containing calibrated `facets`, `steps`, `variance_components`, `person`
EAP scores and posterior standard deviations, observed-information and
person-clustered sandwich covariances, design connectivity and
step-support audits, and numerical readiness checks (`readiness$ready`).
[`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
accepts `"mfrm_testlet"` objects directly for signed facet comparisons
under the fitted testlet model.
[`compare_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/compare_mfrm.md)
pairs an additive fit and a testlet fit to examine changes in EAP
scores, classifications and facet contrasts.
[`anova()`](https://rdrr.io/r/stats/anova.html) compares fits on the
same retained persons, ratings, assignments, category ranges and
weights. The comparison can include an additive `"MML"` fit. A
chi-square \\p\\-value requires nested hierarchical fits with verified
restrictions and interior free variances. Testing a variance fixed at
zero places the null on the boundary (Self & Liang, 1987). The
`LRTBasis` column records the reason when a \\p\\-value is withheld.
`mfrm_testlet_batch_fit()` returns a list of `"mfrm_testlet"` objects
or, if `FUN` is supplied, one function result per column, including any
`NULL` results.

## Details

### Pre-fit design checks and nesting

Use
[`check_mfrm_testlet_design`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_testlet_design.md)
before calibration to inspect the retained groups. Both the fit and its
summary provide `block_design` with counts of blocks, replicated blocks
and pairs of ratings at each stage. A stage with `AtMinimum` passes both
replication checks with at least one count exactly two. This flag alone
never withholds inference.

For multiple tasks, `testlet = "Rater"` groups across tasks within each
person. Use `c("Task", "Rater")` when a rater's block is specific to one
person's task and the task also has a shared effect.

### Convergence, quadrature verification, and variance intervals

The summary reports the optimizer flag `Converged` separately from
`InferenceReady`. For example, the optimizer can stop successfully at a
search limit. `quadrature_not_verified` means the check was skipped.
`quadrature_limit_unresolved` means the final check failed with an
active axis at the order limit. Verification compares the maximum
absolute differences across the checks to numerical tolerances of
\\10^{-4}\\ for log likelihood and \\10^{-3}\\ for free scores and
posterior moments. These are implementation choices. A passed check does
not establish finite-sample coverage or global optimality. See
`readiness$reason_codes` for fit-level reasons.

`summary(fit)$variance_intervals` reports the variance rows from
`confint(fit, "variance")` at the requested level and SE type. The
latter table also includes the population mean in logits. Variances are
in squared logits. `Fixed` marks a constraint, `AtBoundary` an estimated
variance of zero, and `AtUpperBound` an estimated variance at the
numerical upper limit (16, within \\10^{-5}\\). `Interval` indicates a
finite interval. `Status` explains unavailable limits. A positive
estimate with a Wald lower limit truncated to zero can still have an
interval. Use the full table or summary to check whether other
components remain available. Wald limits use a local normal
approximation. Near zero, truncation does not restore nominal coverage.
The nominal parameter count in `logLik`, AIC and BIC includes a freely
estimated variance even when its estimate is zero. A variance fixed by
design contributes no parameter. The covariance matrix uses interior
coordinates only. Interpret information criteria cautiously at
nonregular boundaries.

### Predictions and saved fits

Use `predict(fit, type = "fair_score")` for testlet-marginalized scores
and intervals. Its `Estimate`, `Lower` and `Upper` correspond to the
optional person table columns at the default reference and confidence
level. The calculation approximates the conditional ability distribution
by a normal distribution with the posterior mean and SD. It integrates
over new normal block effects and transforms normal limits on ability.
Calibration uncertainty is excluded. Predictions are withheld when
inference is unavailable. For fitted examinees,
`predict(fit, type = "person", ci_level = .8)` uses 80% limits for both
ability and any retained fair scores. The saved person table retains its
original default limits.

With `newdata`, predictions check the marginal log likelihood, EAP and
posterior SD for each examinee across integration rules. The ability
check uses a standard normal midpoint grid with successively finer
spacing and wider tails. Active block rules use higher Hermite orders,
or 242 at the 243-node limit. Checks vary each active axis separately
and then jointly. For known examinees both marginal likelihoods in the
log predictive ratio are checked. If any absolute change remains at
least \\10^{-6}\\ at the refinement limit, prediction stops. This
tolerance is a numerical diagnostic.

For saved fits, check `summary(fit)$readiness` before extracting
results. Refit objects with missing or skipped verification and older
objects that could compare a capped rule with itself. Current methods
withhold their inference and predictions. Reading the raw fields of a
serialized object bypasses these checks.

### Batch estimation for simulation studies

For batch estimation the first column must be valid to establish the
shared design and rating range. Set `rating_min` and `rating_max` to the
declared rubric bounds whenever the first column might omit an endpoint.
A later column containing a missing, nonfinite, noninteger or
out-of-range score returns a failed replicate with reason
`invalid_replicate_score`. Integer scores allow a rounding tolerance of
\\10^{-8}\\. A failed replicate's summary retains its error and
readiness without reporting estimates.

## References

Wang, W.-C. and Wilson, M. (2005). The Rasch testlet model.
[doi:10.1177/0146621604271053](https://doi.org/10.1177/0146621604271053)

Cai, L. (2010). A two-tier full-information item factor analysis model
with applications.
[doi:10.1007/s11336-010-9178-0](https://doi.org/10.1007/s11336-010-9178-0)

Cai, L., Yang, J. S. and Hansen, M. (2011). Generalized full-information
item bifactor analysis.
[doi:10.1037/a0023350](https://doi.org/10.1037/a0023350)

Self, S. G. and Liang, K.-Y. (1987). Asymptotic properties of maximum
likelihood estimators and likelihood ratio tests under nonstandard
conditions.
[doi:10.1080/01621459.1987.10478472](https://doi.org/10.1080/01621459.1987.10478472)

## See also

[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
[`fit_mfrm_drift`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_drift.md),
[`mfrm_contrasts`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)

## Examples

``` r
ratings <- load_mfrmr_data("example_core")

# 1. Check within-person block replication before fitting
design <- check_mfrm_testlet_design(
  ratings,
  person = "Person",
  testlet = "Rater",
  facets = c("Rater", "Criterion"),
  score = "Score"
)
design$stages
#>   Stage Block Parents SplitParents Blocks RepeatedBlocks WithinPairs
#> 1     1 Rater      48           48    192            192        1152
#>   DeepestPairs Replicated AtMinimum
#> 1         1152       TRUE     FALSE

# 2. Fit a 1-stage rater-within-person testlet model and inspect intervals
fit_t <- fit_mfrm_testlet(
  ratings,
  person = "Person",
  testlet = "Rater",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "RSM"
)
summary(fit_t)
#>  Model Testlet   N Persons FreeParams   LogLik      AIC      BIC EAPReliability
#>    RSM   Rater 768      48         11 -899.758 1821.516 1842.099           0.89
#>  Converged InferenceReady QuadratureVerified QuadratureStable
#>       TRUE           TRUE               TRUE             TRUE
#> 
#> Within-person blocks by stage:
#>  Stage Block Parents SplitParents Blocks RepeatedBlocks WithinPairs
#>      1 Rater      48           48    192            192        1152
#>  DeepestPairs Replicated AtMinimum
#>          1152       TRUE     FALSE
#> 
#> Variance components:
#> Population mean: -0.003 logits
#> 95% model intervals for variances (logits^2)
#>              Component Estimate    SE Lower Upper    Status
#>         PersonVariance    0.965 0.250 0.475 1.454 Estimated
#>  TestletVariance:Rater    0.040 0.062 0.000 0.162 Estimated
#> 
#> Fixed facets:
#>      Facet        Level Estimate    SE  Lower  Upper ConfidenceLevel SEType
#>      Rater          R01   -0.186 0.087 -0.355 -0.016            0.95  model
#>      Rater          R02   -0.313 0.088 -0.485 -0.140            0.95  model
#>      Rater          R03    0.182 0.087  0.012  0.352            0.95  model
#>      Rater          R04    0.316 0.088  0.144  0.488            0.95  model
#>  Criterion     Accuracy    0.237 0.083  0.074  0.400            0.95  model
#>  Criterion      Content   -0.396 0.086 -0.563 -0.228            0.95  model
#>  Criterion     Language    0.093 0.082 -0.069  0.254            0.95  model
#>  Criterion Organization    0.066 0.082 -0.095  0.227            0.95  model
summary(fit_t, level = 0.90, se_type = "sandwich")$variance_intervals
#>               Component   Estimate         SE     Lower     Upper AtBoundary
#> 2        PersonVariance 0.96491613 0.19583152 0.6428019 1.2870303      FALSE
#> 3 TestletVariance:Rater 0.04001545 0.05707378 0.0000000 0.1338935      FALSE
#>   ConfidenceLevel   SEType Fixed AtUpperBound Interval    Status
#> 2             0.9 sandwich FALSE        FALSE     TRUE Estimated
#> 3             0.9 sandwich FALSE        FALSE     TRUE Estimated
if (fit_t$readiness$ready) head(predict(fit_t, type = "fair_score"))
#>   Person Estimate   PlugIn    Lower    Upper
#> 1   P001 2.901804 2.909182 2.496574 3.265593
#> 2   P002 3.347596 3.362008 2.982514 3.631549
#> 3   P003 3.184400 3.196288 2.798596 3.503321
#> 4   P004 3.014080 3.023248 2.614791 3.361830
#> 5   P005 3.013109 3.022249 2.614037 3.360797
#> 6   P006 1.705240 1.691134 1.404091 2.085536
mfrm_contrasts(fit_t, list(R04_vs_R02 = c(R04 = 1, R02 = -1)), facet = "Rater")$estimates
#>   Study Facet   Contrast  Estimate        SE     Lower     Upper Level
#> 1  <NA> Rater R04_vs_R02 0.6290402 0.1449392 0.3449646 0.9131158  0.95
#>     Interval  Unit FacetSign     PositiveLocation   Status MatchedBlocks
#> 1 model Wald logit        -1 harder / more severe provided           192
#>   MatchedWithRepeat SharedPersons SharedResponses JMLInformativeSharedPersons
#> 1                 0            48              NA                          NA
#>                                             LinkBasis          IntervalScope
#> 1 testlet population model and observed rating design Pointwise (unadjusted)
#>       Interpretation
#> 1 Interval available
#>                                                                                                       NextCheck
#> 1 Check sensitivity to the population assumptions. Shared performances unverified. Check task and response IDs.
#>   Note
#> 1     

# 3. Compare two scoring scenarios on the same 12 people.
# In the second column, raise R04's ratings by one point up to the rubric limit.
pilot <- ratings[ratings$Person %in% head(unique(ratings$Person), 12L), ]
rescored <- with(pilot, pmin(4L, Score + (Rater == "R04")))
scenarios <- mfrm_testlet_batch_fit(
  pilot, score_matrix = cbind(pilot$Score, rescored),
  testlet = "Rater", facets = c("Rater", "Criterion"),
  rating_min = 1, rating_max = 4, include_fair = FALSE,
  FUN = function(f) list(
    ready = f$readiness$ready,
    reasons = f$readiness$reason_codes,
    R04 = with(f$facets, Estimate[Facet == "Rater" & Level == "R04"]),
    variance = f$testlet_variance
  )
)
scenarios
#> [[1]]
#> [[1]]$ready
#> [1] TRUE
#> 
#> [[1]]$reasons
#> NULL
#> 
#> [[1]]$R04
#> [1] 0.2353646
#> 
#> [[1]]$variance
#> Rater 
#>     0 
#> 
#> 
#> [[2]]
#> [[2]]$ready
#> [1] TRUE
#> 
#> [[2]]$reasons
#> NULL
#> 
#> [[2]]$R04
#> [1] -0.9857471
#> 
#> [[2]]$variance
#> Rater 
#>     0 
#> 
#> 
```
