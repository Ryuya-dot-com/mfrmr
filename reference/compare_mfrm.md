# Compare Many-Facet Models via Information Criteria and Affine-Subspace LRT

Compares two or more fitted Many-Facet models by log-likelihood, `AIC`,
`BIC`, and (when `nested = TRUE` or called via
[`anova()`](https://rdrr.io/r/stats/anova.html)) formal likelihood-ratio
tests after algebraically verifying affine parameter-subspace nesting
across facet locations, step constraints, and GPCM log-slopes.
Individual `AIC` and `BIC` values are always retained, whereas
`DeltaAIC` and `DeltaBIC` are reported only when all compared models
share the same unpenalized `MML` or `CML` likelihood, identical retained
observations and weights, compatible integration settings, and
numerically eligible converged calibrations.

## Usage

``` r
compare_mfrm(
  ..., labels = NULL, warn_constraints = TRUE, nested = FALSE)
```

## Details

For RSM and PCM MML, the nesting test includes containment of
person-level mean designs and any restriction on the log SD. With
centered facets, a specified zero mean and positive SD impose two
restrictions relative to a free common mean and SD. An estimated mean
with the same fixed SD imposes one. Automatic quadrature with the same
starting order can converge at different final orders. Both fits must
meet the numerical readiness checks.

## Arguments

- ...:

  Two or more fitted model objects from
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).

- labels:

  Optional character vector of model labels.

- warn_constraints:

  Logical; whether to warn when compared models lack comparable
  likelihoods (for example differing in estimation method, retained
  observations, weights, integration settings, or numerical readiness)
  or when `nested = TRUE` finds non-nested parameter subspaces.

- nested:

  Logical; if `TRUE`, verifies affine subspace containment via SVD and
  computes sequential chi-square likelihood-ratio tests for nested `MML`
  or `CML` models.

## Value

An S3 object of class `"mfrm_comparison"` containing `table` (`Model`,
`Family`, `Method`, `N`, `FreeParams`, `LogLik`, `AIC`, `BIC`,
`DeltaAIC`, `DeltaBIC`), `lrt` (sequential LRT table when
`nested = TRUE` and models are verified nested), and `comparison_basis`.
The table also names the BIC sample size (`BIC_N`) and unit (`BICUnit`).
The summary and formatted comparison omit the IC columns when methods
differ.

## See also

[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
[`mfrmr-s3-methods`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr-s3-methods.md)

## Examples

``` r
ratings <- load_mfrmr_data("example_core")
fit_rsm <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score", model = "RSM")
fit_pcm <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                    model = "PCM", step_facet = "Criterion")

cmp <- compare_mfrm(fit_rsm, fit_pcm, labels = c("RSM", "PCM"), nested = TRUE)
cmp$table
#>   Model Family Method   N FreeParams    LogLik      AIC      BIC Converged
#> 1   RSM    RSM    MML 768         10 -899.9969 1819.994 1838.706      TRUE
#> 2   PCM    PCM    MML 768         16 -893.2439 1818.488 1848.427      TRUE
#>   BICUnit BIC_N DeltaAIC DeltaBIC
#> 1 persons    48 1.505979 0.000000
#> 2 persons    48 0.000000 9.721227
cmp$lrt
#>   Simpler Complex FreeParamsSimpler FreeParamsComplex df    ChiSq     pValue
#> 1     RSM     PCM                10                16  6 13.50598 0.03566876
```
