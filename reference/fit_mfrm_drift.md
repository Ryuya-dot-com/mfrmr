# Estimate Dynamic Multi-Wave and Markov Rater Severity Drift Models

Estimates non-Bayesian dynamic rater-severity drift across ordered
scoring waves, sessions, or days without MCMC sampling (generalized from
Uto, 2023). Integrates person abilities by normal quadrature, computes
analytical Louis (1982) observed information for inner parameters, and
estimates rater-specific random-walk drift standard deviations by
Laplace-marginalized Empirical Bayes with Kass-Steffey (1989)
hyperparameter variance propagation (`TotalSE` vs `ConditionalSE`).

## Usage

``` r
fit_mfrm_drift(
  data, person, rater, time, score, facets = character(),
  score_levels = NULL, model = c("PCM", "RSM"),
  drift_mode = c("markov_hetero", "markov_homo", "independent", "static"),
  eb_method = c("em_laplace", "full_laplace"), mu_sigma = -2,
  delta_sigma = 1, beta1_sd = 1, step_sd = 1, person_sd = 1,
  logistic_scale = 1, quad_points = 81L, maxit = 60L, tol = 1e-06,
  missing = c("fail", "omit"), drift_threshold = 0.3, flag_se_ratio = 2)
```

## Arguments

- data :

  A `data.frame` of observed ratings across ordered waves or occasions.

- person :

  Character string naming the person identifier column.

- rater :

  Character string naming the rater identifier column whose severity may
  drift over `time`.

- time :

  Character string naming the ordered scoring wave, session, or day
  column.

- score :

  Character string naming the ordered rubric score column.

- facets :

  Optional character vector of additional time-invariant non-person
  facets (e.g., `"Criterion"`).

- score_levels :

  Optional sorted numeric/integer vector declaring the full ordered
  rubric categories.

- model :

  Category threshold structure: `"PCM"` (rater-specific step thresholds)
  or `"RSM"` (shared step thresholds).

- drift_mode :

  Temporal severity specification: `"markov_hetero"` (rater-specific
  Markov drift SDs), `"markov_homo"` (common Markov drift SD),
  `"independent"` (unsmoothed per-wave severities), or `"static"`
  (time-invariant baseline).

- eb_method :

  Hyperparameter optimization method: `"em_laplace"` (default) or
  `"full_laplace"`.

- mu_sigma :

  Prior mean for log-drift standard deviations (default `-2`).

- delta_sigma :

  Prior SD for log-drift standard deviations (default `1`).

- beta1_sd :

  Prior SD for initial Wave-1 rater severities (default `1`).

- step_sd :

  Weak regularizing prior SD on step parameters (default `1`).

- person_sd :

  Standard deviation of the normal person ability distribution (default
  `1`).

- logistic_scale :

  Multiplicative scale constant (default `1`; use `1.7` for normal-ogive
  scaling).

- quad_points :

  Number of normal quadrature grid points for person integration
  (default `81L`).

- maxit :

  Maximum outer optimization iterations (default `60L`).

- tol :

  Relative convergence tolerance (default `1e-06`).

- missing :

  Missing-value handling: `"fail"` or `"omit"`.

- drift_threshold :

  Absolute logit change threshold used to flag substantive wave-to-wave
  drift (default `0.3`).

- flag_se_ratio :

  Standardized `|Drift| / TotalSE` ratio threshold for flagging drift
  contrasts (default `2`).

## Value

An S3 object of class `"mfrm_drift"` supporting
[`summary()`](https://rdrr.io/r/base/summary.html),
[`plot()`](https://rdrr.io/r/graphics/plot.default.html),
[`confint()`](https://rdrr.io/r/stats/confint.html),
[`coef()`](https://rdrr.io/r/stats/coef.html),
[`vcov()`](https://rdrr.io/r/stats/vcov.html),
[`predict()`](https://rdrr.io/r/stats/predict.html), and
`as.data.frame(x, component = "severity")` (returning rater-by-wave
severity estimates, `ConditionalSE`, `TotalSE`, and drift flags). When
`checks$NumericalReady` is `FALSE`, inferential standard errors,
[`vcov()`](https://rdrr.io/r/stats/vcov.html), `FlaggedDrift`,
`Flagged`, and `FlaggedRaters` are set to `NA` rather than finite values
or `FALSE`/`0`; under `drift_mode = "static"`, wave drift flags are
identically `FALSE`. Reloading earlier saved `"markov_homo"` fits
refreshes hyperparameter curvature and total standard errors from stored
conditional components (or withholds total/hyper SEs and intervals as
`NA` if those components were removed).

## See also

[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
[`detect_anchor_drift`](https://ryuya-dot-com.github.io/mfrmr/reference/detect_anchor_drift.md),
[`plot.mfrm_fit`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md)

## Examples

``` r
ratings <- load_mfrmr_data("example_core")
ratings$Wave <- ifelse(as.integer(factor(ratings$Person)) <= 24L, "Day1", "Day2")

drift_fit <- fit_mfrm_drift(
  ratings,
  person = "Person",
  rater = "Rater",
  time = "Wave",
  score = "Score",
  facets = "Criterion",
  model = "RSM"
)
as.data.frame(drift_fit, component = "severity")
#>   Rater Time WaveIndex NObs Observed   Estimate ConditionalSE   TotalSE
#> 1   R01 Day1         1   96     TRUE -0.1731994     0.1743347 0.1744255
#> 2   R01 Day2         2   96     TRUE -0.1790278     0.1744634 0.1747576
#> 3   R02 Day1         1   96     TRUE -0.2872029     0.1751867 0.1759545
#> 4   R02 Day2         2   96     TRUE -0.3097771     0.1751666 0.1761456
#> 5   R03 Day1         1   96     TRUE  0.1270086     0.1783281 0.1903384
#> 6   R03 Day2         2   96     TRUE  0.2337189     0.1794943 0.1928693
#> 7   R04 Day1         1   96     TRUE  0.2756000     0.1768446 0.1834648
#> 8   R04 Day2         2   96     TRUE  0.3485322     0.1781725 0.1859377
#>   ChangeFromBaseline ChangeConditionalSE  ChangeSE       AbsZ FlaggedDrift
#> 1        0.000000000          0.00000000 0.0000000 0.00000000        FALSE
#> 2       -0.005828421          0.09941204 0.1006122 0.05792958        FALSE
#> 3        0.000000000          0.00000000 0.0000000 0.00000000        FALSE
#> 4       -0.022574200          0.10171313 0.1074476 0.21009506        FALSE
#> 5        0.000000000          0.00000000 0.0000000 0.00000000        FALSE
#> 6        0.106710284          0.12716302 0.1869875 0.57068126        FALSE
#> 7        0.000000000          0.00000000 0.0000000 0.00000000        FALSE
#> 8        0.072932153          0.11643000 0.1547650 0.47124442        FALSE
plot(drift_fit, type = "trajectory")
```
