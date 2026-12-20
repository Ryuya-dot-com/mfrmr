# Report a Calibration on the Normal (Scaled-Logistic) Metric

[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
estimates adjacent-category logits with scaling constant \\D = 1\\ (the
logistic, or L, metric). Equation (9) in Uto and Ueno (2020) uses this
convention. The Stan program in their Appendix multiplies the predictor
by \\D = 1.7\\ (the normal, or N, metric). `convert_mfrm_metric()`
rewrites the fitted parameters so that the same category probabilities
arise from the scaled logit. It is a reparameterization: the likelihood,
fitted probabilities, fit statistics, Fair(M) and readiness are
unchanged.

## Usage

``` r
convert_mfrm_metric(fit, constant = 1.7, preserve = c("ability", "slopes"))

# S3 method for class 'mfrm_metric_conversion'
print(x, ...)
```

## Arguments

- fit:

  A fitted object returned by
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).

- constant:

  The scaling constant \\D\\, for example `1.7` or `1.702`.

- preserve:

  What to keep fixed. `"ability"` keeps abilities (and, with
  full-predictor slopes, locations and steps) on the fitted scale and
  divides one slope family by \\D\\: the non-reference family when two
  facets carry slopes, so the reference geometric mean of one is kept.
  `"slopes"` keeps the slope normalization and divides abilities,
  locations, steps, population mean coefficients and SD by \\D\\. RSM
  and PCM require `"slopes"` because their slopes are fixed at one.

- x:

  A `mfrm_metric_conversion` object.

- ...:

  Unused.

## Details

With full-predictor slopes the converted model is \\D \alpha^\*
(\theta^\* - \beta^\* - \tau^\*\_k)\\; with ability-only slopes it is
\\D (\alpha^\* \theta^\* - \beta^\* - \tau^\*\_k)\\. Under `"ability"`
with ability-only slopes, locations and steps are also divided by \\D\\.
Standard errors are rescaled with their estimates. Comparing published
normal-metric estimates also requires the same identification: match the
slope reference, the facet that carries the overall location
(`noncenter_facet`) and whether the person distribution was fixed before
comparing values.

## Value

A list of class `mfrm_metric_conversion` with `metric`, `constant`,
`preserve`, `slope_type`, `slope_family` (the family divided by \\D\\,
if any), tibbles `person`, `facets`, `steps` and `slopes`, the rescaled
`population` list, `step_cumulative` and `notes`. For fits using
`step_formula`, the person table retains `StepCalibrationStatus` and the
individual `WLEStatus` values. For a model with joint facet
interactions, `interactions` gives each cell's estimate and standard
errors on the converted location scale. Add `Sign * Estimate` to the
signed facet effects for that cell. The interaction test statistics and
p-values keep their fitted values.

## References

Uto, M., and Ueno, M. (2020). A generalized many-facet Rasch model and
its Bayesian estimation using Hamiltonian Monte Carlo.
*Behaviormetrika*, 47, 469–496.
[doi:10.1007/s41237-020-00115-7](https://doi.org/10.1007/s41237-020-00115-7)

## See also

[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)

## Examples

``` r
ratings <- load_mfrmr_data("example_core")
fit <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                model = "GPCM", slope_facet = "Rater", step_facet = "Common")
normal <- convert_mfrm_metric(fit, constant = 1.7)
normal
#> mfrmr calibration on the normal metric (D = 1.7, preserve = "ability")
#> * Category probabilities use the scaled logit D * slope * (theta - location - step) with D = 1.7.
#> * Abilities keep the logistic scale; the Rater slopes are divided by D.
#> * The likelihood, fitted probabilities, fit statistics, Fair(M) and readiness are unchanged.
#> Tables: person, facets, steps, slopes, population.
normal$slopes[c("Level", "Estimate", "ModelSE")]
#> # A tibble: 4 × 3
#>   Level Estimate ModelSE
#>   <chr>    <dbl>   <dbl>
#> 1 R01      0.550  0.0721
#> 2 R02      0.632  0.0800
#> 3 R03      0.606  0.0790
#> 4 R04      0.569  0.0771
```
