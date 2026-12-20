# Standard S3 Extractor, Prediction, Inference, and Comparison Methods for mfrmr Objects

Standard R S3 methods (`predict`, `coef`, `vcov`, `confint`, `anova`,
`fitted`, `residuals`, `logLik`, `AIC`, `BIC`, `nobs`, `summary`,
`print`, and `as.data.frame`) for objects returned by mfrmr. In
particular, [`predict()`](https://rdrr.io/r/stats/predict.html)
evaluates expected scores, category probability matrices, linear
predictors, `Fair(M)`, or new-examinee `WLE` scores under arbitrary
user-supplied `newdata` conditions.

## Usage

``` r
# S3 method for class 'mfrm_dff'
print(x, ..., type = c("contrast", "support"))
# S3 method for class 'summary.mfrm_dff'
print(x, ..., type = c("contrast", "support"))
# S3 method for class 'mfrm_fit'
predict(object, newdata = NULL,
  type = c("response", "probs", "prob", "link", "fair", "wle", "eap"),
  person_data = NULL, facet_data = NULL, se.fit = FALSE, ...)
# S3 method for class 'mfrm_fit'
residuals(object,
  type = c("response", "pearson", "standardized"), ...)
# S3 method for class 'mfrm_fit'
coef(object,
  type = c("all", "facets", "locations", "steps", "slopes", "person", "persons",
    "explanatory", "interactions", "population", "free"), ...)
# S3 method for class 'mfrm_fit'
vcov(object,
  component = c("design", "facets", "steps", "slopes", "explanatory", "population"),
  se_type = c("model", "sandwich"), facet = NULL, ...)
# S3 method for class 'mfrm_fit'
confint(object, parm = NULL, level = 0.95,
  component = c("facets", "steps", "slopes", "person", "explanatory",
    "interactions", "population", "free"),
  se_type = c("model", "real", "sandwich", "profile"), ...)
# S3 method for class 'mfrm_fit'
anova(object, ..., nested = TRUE)
# S3 method for class 'mfrm_gtheory'
confint(object, parm = NULL, level = 0.95, ...)
```

## Arguments

- nested:

  Logical; request nested-model likelihood-ratio inference after
  eligibility checks.

- x:

  A DFF result or its summary.

- object:

  A fitted measurement model or G-Study object.

- newdata:

  Rating conditions containing the fitted base facet columns. An
  explicit numeric `theta` column sets ability (`Theta` is an alias when
  it is not a model facet; conflicting columns are rejected); otherwise
  known person IDs use the primary fitted score. Unknown persons use the
  fitted population mean if available, or zero. If a covariate table is
  supplied with some new IDs absent, predictions for those IDs are `NA`.
  `NULL` uses retained rating rows.

- type:

  For DFF printing, `"contrast"` shows the usual test results. Use
  `"support"` for group counts and score frequencies (see
  [`analyze_dff`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md)).
  For prediction: `"response"` returns expected rubric scores, `"probs"`
  (alias `"prob"`) category probabilities, `"link"` the unscaled
  ability-plus-facet predictor, `"fair"` stored person FairM, and
  `"eap"`/`"wle"` person score tables. EAP scores are retrieved from the
  fit with `newdata = NULL`. New-data WLE requires a Person ID and a
  finite integer score within the fitted category support on each row.
  WLE tables include `Status`: `"converged"` after a bracketed root with
  a small Warm score-equation residual, otherwise `"no_information"`,
  `"no_root"` or `"not_converged"` with `NA` estimate and SE. A
  calibration that cannot support scoring also yields missing estimates
  and SEs with a reason in `Status`. For
  [`residuals()`](https://rdrr.io/r/stats/residuals.html), `"response"`
  returns observed minus expected scores. Both `"pearson"` and
  `"standardized"` divide this difference by the model standard
  deviation of each rating. For
  [`coef()`](https://rdrr.io/r/stats/coef.html), selects a parameter
  table; `"free"` returns the identified free coordinates.

- person_data,facet_data:

  Optional covariate tables for unseen persons or explanatory facet
  levels, using the fitted model's column definitions.

- se.fit:

  For `"response"` or `"link"`, return a list with `fit` and conditional
  structural delta-method `se.fit`.

- component:

  Parameter block. `vcov(..., component = "design")` returns the full
  free-coordinate covariance, including estimated population
  coordinates. For G-Study intervals, `"coefficients"` selects G/Phi.

- se_type:

  `"model"` uses inverse information; `"sandwich"` uses person-clustered
  covariance for MML. Sandwich intervals require an MML structural or
  population parameter. `"real"` intervals use fit-inflated SEs for
  facets and persons. `"profile"` profiles selected free structural
  coordinates.

- facet:

  Optional facet name for covariance extraction.

- parm:

  Optional parameter names or indices selecting interval rows. Use row
  indices when a name matches multiple rows, as can happen when facet
  levels contain colons.

- level:

  A finite scalar confidence level strictly in \\(0,1)\\. Conflicting
  component selectors and unused interval arguments are rejected.

- ...:

  Additional fitted models for
  [`anova()`](https://rdrr.io/r/stats/anova.html); otherwise
  method-specific arguments.

## Details

For two-facet steps, supply both facet columns in `newdata`. For an
unobserved pair of known levels, additive response, probability and link
predictions give a warning. Pair-specific predictions and fixed WLE
scoring require observed pairs. Use
[`mfrm_step_thresholds`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_step_thresholds.md)
to identify projections, unknown levels and uncalibrated pairs row by
row.

If two-facet step calibration fails,
[`fitted()`](https://rdrr.io/r/stats/fitted.values.html) and all three
[`residuals()`](https://rdrr.io/r/stats/residuals.html) types stop with
the same reason as response predictions. Inspect
`mfrm_step_thresholds(fit)` for the affected transitions.
`coef(fit, type = "person")` and its `"persons"` alias warn when
returning diagnostic estimates from such a fit. To check whether WLE
scores can be used, inspect `predict(fit, type = "wle")$Status`.

For ordinary RSM/PCM JML,
`summary(fit, facet_contrasts = w, contrast_facet = "Rater")` includes
[`mfrm_contrasts`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
output in `contrasts`. Pass `response_id`, `conf.level` or `se_type` to
qualify the comparison. With `tolerance`, the contrast table also gives
the three-zone decision and its explanation. Full
[`vcov()`](https://rdrr.io/r/stats/vcov.html) is unavailable when the
JML calibration has unidentified parameters, a likelihood boundary, or
an incomplete boundary audit. The raw fitted coordinates are numerical
endpoints.

Printing a measurement summary reports the model, estimator, persons,
ratings, convergence and inference status. The named tables, including
`$steps` and `$facets`, remain accessible from the summary. Use
[`format_mfrm_table`](https://ryuya-dot-com.github.io/mfrmr/reference/format_mfrm_table.md)
for a publication table.

For a fixed rater contrast, obtain the full rater covariance with
`vcov(fit, facet = "Rater", se_type = "sandwich")` and use \\\sqrt{c^T V
c}\\ for contrast weights \\c\\. This covariance clusters ratings of
each person. If several criteria share a person-by-rater impression, the
additive fit can also shift the estimated contrast. Changing the SE
retains that point estimate. Interpret interval coverage in light of the
number of persons and the rating assignments.

When the automatic MML quadrature check fails, `logLik(fit)`, `AIC(fit)`
and `BIC(fit)` warn and return the stored numerical results for
diagnostic use. Optimizer convergence can coexist with an inaccurate
likelihood at steep category transitions. Inspect `fit$quadrature_check`
and resolve the instability before comparing models. A manually selected
fixed or adaptive order has no automatic stability check.

The likelihood observation count for MML is the number of persons.
`nobs(fit)` gives the number of retained rating rows. `BIC(fit)` and
`BIC(logLik(fit))` use the same likelihood count. Multi-fit
[`AIC()`](https://rdrr.io/r/stats/AIC.html) and
[`BIC()`](https://rdrr.io/r/stats/AIC.html) apply the IC eligibility
rules of
[`compare_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/compare_mfrm.md).
Comparable fits produce one row per input. An ineligible comparison
raises an error with the reason. Nonfinite ordinary JML person scores at
a rubric endpoint have no interval and are identified by the
row-specific reason `extreme_person_score`.

For an inference-ready RSM or PCM MML fit with a fixed person
distribution, `confint(fit, component = "population")` returns a
zero-row interval matrix with `attr(result, "reason_code")` equal to
`"population_variance_fixed"`. With an estimated mean and supplied SD,
mean intervals are available and the `Pop:SD` row contains missing
bounds with that named reason code. Specifying
`population_formula = ~ 0` estimates the SD and allows its interval to
be extracted.

**GMFRM joint maximum likelihood.** For unpenalized GMFRM JML fits using
joint observed information, `confint(fit, component = "slopes")` warns
that short panels can yield below-nominal Wald coverage. The nominal
level does not estimate coverage for this particular fit. If weak scale
identification is the only issue, structural Wald intervals remain
available for review with a warning and `attr(result, "reason_code")`.
With failed convergence or unusable joint information, the corresponding
Wald matrix retains parameter names and missing limits. Other readiness
checks still apply. For example, a profile request still needs a fit
that passes every readiness check. Use `tidy(fit, "slopes")` for values,
limits and status in one table. Check `summary(fit)` before interpreting
a flagged estimate.

**Profile limits.** For a selected item difficulty, for example
`confint(fit, parm = "Item:I1", se_type = "profile")`, each endpoint
requires a successful constrained likelihood search. If a limit cannot
be established the method warns and retains any available endpoint. An
unavailable limit is recorded as `NA`. It is not evidence that the
confidence set extends to infinity.

**Prediction uncertainty.** Response/link SEs use the full covariance of
free structural coordinates, including cross-facet covariances,
estimated steps, interactions, explanatory coefficients, and GPCM
log-slopes as applicable. Ability is held fixed at the supplied or
fitted score. For a new person predicted from a fitted population
regression, the SE includes uncertainty in its estimated mean.
Person-score uncertainty and future rating variance are excluded. The
transformation of covariates uses the fitting-time values in new fits
that store the transformation, such as centering and scaling constants.
These are SEs of conditional model predictions, not prediction intervals
for individual ratings. An unusable calibration gives `NA` SEs. `"link"`
is the unscaled predictor; its gradient excludes steps and slopes. For
an active empirical Bayes fit, `coef(type = "free")`,
[`vcov()`](https://rdrr.io/r/stats/vcov.html), and
`confint(component = "free")` describe the original unshrunk free
coordinates. Facet intervals (`confint(component = "facets")`) and
prediction SEs for the shrunk calibration are unavailable (`NA`). Its
`ShrunkSE` is conditional on the fitted shrinkage model, and the
original facet SEs remain available in `MLEModelSE`, `MLERealSE`, and
`MLESandwichSE`.

**Measurement-model intervals.** Model and sandwich intervals are local
normal approximations; slope intervals are formed on log-slopes then
exponentiated. For primary EAP scores the person SE is posterior SD
conditional on calibration, so the normal interval is an approximate
conditional posterior summary, not a calibration-inclusive frequentist
confidence interval. Fit-inflated `"real"` intervals are descriptive.
Numerically ineligible calibrations are rejected. For WLE, person
intervals use conditional score uncertainty with calibration parameters
treated as estimated constants. They do not propagate calibration
uncertainty. MML sandwich SEs cluster scores by person; they still
require independent persons and enough informative clusters for the
target parameter. A large total number of ratings does not compensate
for a facet level observed on very few persons. Sandwich SEs do not
repair biased point estimates or guarantee small-sample coverage.
Inspect interval availability separately from the coverage properties
established for the intended model and assignment.

**Nested likelihood comparisons.**
[`anova()`](https://rdrr.io/r/stats/anova.html) requires the same
retained responses, person/facet assignments, weights, category support
and numerical integration settings, unpenalized MML or CML, converged
eligible fits, and nested identified parameter spaces. It rejects
materially decreasing optimized likelihoods instead of reporting a zero
statistic. A failed check leaves `lrt = NULL` and an unavailable
`comparison_basis$lrt_status`. The chi-square reference remains an
asymptotic regular-interior approximation; passing computational checks
does not guarantee small-sample calibration. G-Study covariance and
interval assumptions are described in
[`mfrm_g_study`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md).

## Value

Standard S3 return values: numeric vectors or matrices for `predict`,
`coef`, `vcov`, `confint`, `fitted`, and `residuals`; `logLik` / scalar
criteria for `logLik`, `AIC`, `BIC`, and `nobs`; `mfrm_comparison`
tables for `anova`; and structured summaries for `summary` and `print`.

## Examples

``` r
ratings <- load_mfrmr_data("example_core")
fit_rsm <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score", model = "RSM")
fit_pcm <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                    model = "PCM", step_facet = "Criterion")

coef(fit_rsm, type = "facets")
#>              Rater:R01              Rater:R02              Rater:R03 
#>            -0.18292095            -0.30735561             0.17863661 
#>              Rater:R04     Criterion:Accuracy      Criterion:Content 
#>             0.31163995             0.23250790            -0.38809704 
#>     Criterion:Language Criterion:Organization 
#>             0.09102646             0.06456268 
confint(fit_rsm, component = "facets", se_type = "real")
#>                               2.5%       97.5%
#> Rater:R01              -0.34363918 -0.02220272
#> Rater:R02              -0.47019973 -0.14451149
#> Rater:R03               0.01806780  0.33920542
#> Rater:R04               0.14886386  0.47441603
#> Criterion:Accuracy      0.07112333  0.39389246
#> Criterion:Content      -0.55294324 -0.22325084
#> Criterion:Language     -0.07029283  0.25234575
#> Criterion:Organization -0.09514501  0.22427038
vcov(fit_rsm, facet = "Rater")
#>              R01          R02          R03          R04
#> R01  0.006724099 -0.002095528 -0.002277321 -0.002351249
#> R02 -0.002095528  0.006903161 -0.002347884 -0.002459748
#> R03 -0.002277321 -0.002347884  0.006711602 -0.002086396
#> R04 -0.002351249 -0.002459748 -0.002086396  0.006897394
predict(fit_rsm, newdata = data.frame(theta = 0, Rater = "R01", Criterion = "Content"))
#> [1] 2.898293
anova(fit_rsm, fit_pcm)
#> Model comparison
#> 
#> Fits
#>    Model Family Method   N FreeParams   LogLik      AIC      BIC Converged
#>  fit_rsm    RSM    MML 768         10 -899.997 1819.994 1838.706      TRUE
#>  fit_pcm    PCM    MML 768         16 -893.244 1818.488 1848.427      TRUE
#>  BICUnit BIC_N DeltaAIC DeltaBIC
#>  persons    48    1.506    0.000
#>  persons    48    0.000    9.721
#> 
#> Likelihood-ratio tests
#>  Simpler Complex FreeParamsSimpler FreeParamsComplex df  ChiSq pValue
#>  fit_rsm fit_pcm                10                16  6 13.506  0.036
```
