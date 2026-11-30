# Apply Empirical Bayes Shrinkage to Facet and Person Estimates

Applies post-estimation precision-weighted Empirical Bayes shrinkage
toward each facet's mean location using estimated between-element
variance \\\hat{\tau}^2 = \max(0, s\_{\hat{\beta}}^2 -
\overline{\mathrm{SE}^2})\\ (or a user-supplied `facet_prior_sd`),
stabilizing noisy estimates for low-exposure raters or tasks.

## Usage

``` r
apply_empirical_bayes_shrinkage(
  fit, facet_prior_sd = NULL, shrink_person = FALSE)
```

## Arguments

- fit:

  A fitted model object returned by
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).

- facet_prior_sd:

  Optional positive numeric prior standard deviation (in logits)
  overriding empirical \\\hat{\tau}\\.

- shrink_person:

  Logical; if `TRUE`, also computes shrunk person estimates in
  `fit$person` (default `FALSE`).

## Value

An updated fit object retaining original `Estimate` and adding
`ShrunkEstimate` and `ShrunkSE` columns in `fit$facets` (and
`fit$person` when `shrink_person = TRUE`).

## See also

[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)

## Examples

``` r
ratings <- load_mfrmr_data("example_operational")
fit <- fit_mfrm(
  ratings, person = "Person", facets = c("Rater", "Criterion"), score = "Score"
)

shrunk <- apply_empirical_bayes_shrinkage(fit)
cols <- c("Facet", "Level", "ObsCount", "Estimate", "ShrunkEstimate", "ShrunkSE")
shrunk$facets[, cols]
#>       Facet        Level ObsCount   Estimate ShrunkEstimate  ShrunkSE
#> 1     Rater          R01       47 -0.5898365    -0.40911991 0.1811267
#> 2     Rater          R02       56 -0.3906874    -0.28135879 0.1713472
#> 3     Rater          R03       50  0.1788523     0.13351786 0.1769794
#> 4     Rater          R04       47  0.1644793     0.12178049 0.1796939
#> 5     Rater          R05       44  0.2042343     0.14576840 0.1858127
#> 6     Rater          R06       38  0.4329580     0.28941195 0.1948804
#> 7 Criterion      Content       94 -0.3304829    -0.28344814 0.1021533
#> 8 Criterion     Language       94  0.1150222     0.09872391 0.0998724
#> 9 Criterion Organization       94  0.2154607     0.18472423 0.1009340
```
