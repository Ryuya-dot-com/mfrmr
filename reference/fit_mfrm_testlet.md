# Estimate 1-Stage and 2-Stage Hierarchical Random-Testlet MFRM Calibrations

Estimates many-facet Rating Scale (`"RSM"`) and Partial Credit (`"PCM"`)
models by marginal maximum likelihood with one nested person-block
random effect (for example `testlet = "Rater"` for within-performance
rater halo or `testlet = "Task"` for prompt/essay dependence) or a
two-stage hierarchical tree of nested random effects (for example
`testlet = c("Task", "Rater")`), using recursive Cai-Yang-du Toit (2011)
dimension-reduced Gauss-Hermite quadrature in C++.
`mfrm_testlet_batch_fit()` reuses pre-encoded hierarchical assignment
structures and warm-starts across columns of `score_matrix` for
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
  repeated_ratings = c("review", "independent"))

mfrm_testlet_batch_fit(
  data, score_matrix, person = "Person", testlet = NULL,
  facets = NULL, score = "Score", model = c("RSM", "PCM"),
  step_facet = NULL, rating_min = NULL, rating_max = NULL,
  anchors = NULL, fixed_population_mean = NULL,
  fixed_person_variance = NULL, fixed_testlet_variance = NULL,
  quad_points = 21L, inner_quad_points = 15L,
  leaf_quad_points = inner_quad_points, verify_quadrature = FALSE,
  maxit = 250L, reltol = 1e-07,
  on_unmatched_anchor = c("error", "warn"),
  repeated_ratings = c("review", "independent"))

# S3 method for class 'mfrm_testlet'
summary(object, level = 0.95, se_type = c("model", "sandwich"), ...,
  facet_contrasts = NULL, contrast_facet = "Rater", response_id = NULL, conf.level = level, tolerance = NULL)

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

  Optional column name of nonnegative observation weights.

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

  Logical; when `TRUE`, re-evaluates the converged fit at
  `2 * order + 1` on every integration axis to verify log-likelihood,
  score, and posterior moment stability. When refinement leaves an
  estimated testlet variance at zero with a positive likelihood gradient
  outside the convergence tolerance, the solver can reopen it and check
  the updated fit. Specified fixed values are retained.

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
  optional `Weight`) for `type = "fair_score"`; `NULL` evaluates at the
  centered reference origin.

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
EAP and testlet-marginalized `FairM` intervals, observed-information and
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
`mfrm_testlet_batch_fit()` returns a list of `"mfrm_testlet"` objects.

## See also

[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
[`fit_mfrm_drift`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_drift.md),
[`mfrm_contrasts`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)

## Examples

``` r
ratings <- load_mfrmr_data("example_core")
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
#>  InferenceReady
#>            TRUE
#> 
#> Variance components:
#>              Component Estimate    SD ModelSE SandwichSE AtBoundary
#>         PopulationMean   -0.003    NA   0.151      0.151      FALSE
#>         PersonVariance    0.965 0.982   0.250      0.196      FALSE
#>  TestletVariance:Rater    0.040 0.200   0.062      0.057      FALSE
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
mfrm_contrasts(fit_t, list(r1_vs_r2 = c(R01 = 1, R02 = -1)), facet = "Rater")$estimates
#>   Study Facet Contrast  Estimate        SE      Lower     Upper Level
#> 1  <NA> Rater r1_vs_r2 0.1272881 0.1409806 -0.1490288 0.4036051  0.95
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
```
