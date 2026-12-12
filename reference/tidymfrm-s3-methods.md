# Standard S3 Methods for tidymfrm Workflow Objects

Standard S3 methods (`anova`, `predict`, `coef`, `vcov`, `confint`,
`summary`, and `print`) for `tidymfrm` workflow objects.

## Usage

``` r
# S3 method for class 'tidymfrm'
anova(object, ...)
```

## Arguments

- object:

  A calibrated `tidymfrm` workflow.

- ...:

  For [`anova()`](https://rdrr.io/r/stats/anova.html), additional
  calibrated `tidymfrm` workflows.

## Details

`summary(wf, facet_contrasts = w)` adds signed contrast estimates,
covariance and observed overlap to `report_tables`. The default contrast
facet is the workflow rater facet. Optional `contrast_facet`,
`response_id`, `tolerance`, `conf.level` and `se_type` specify the
comparison as in
[`mfrm_contrasts`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md).

[`anova()`](https://rdrr.io/r/stats/anova.html) compares separately
fitted models using the underlying `mfrmr` likelihood and nesting
checks. Compare fits with the same retained ratings, weights, likelihood
method, population and integration settings. Inspect `comparison_basis`
when `lrt` is unavailable. Information criteria are interpretable as
differences only for comparable likelihoods. `compare_methods` in
[`step_mfrm_measure()`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_measure.md)
addresses sensitivity to the estimator within a specified model.

## Value

Standard S3 return values delegated from the underlying fitted `mfrmr`
model or workflow summary.

## Examples

``` r
utils::data("mfrmr_example_core", package = "mfrmr")
wf <- mfrm_workflow(mfrmr_example_core, "Person", c("Rater", "Criterion"), "Score") |>
  step_mfrm_measure()
coef(wf)
#>              Rater:R01              Rater:R02              Rater:R03 
#>           -0.182920946           -0.307355612            0.178636609 
#>              Rater:R04     Criterion:Accuracy      Criterion:Content 
#>            0.311639948            0.232507895           -0.388097039 
#>     Criterion:Language Criterion:Organization          Common:Step_1 
#>            0.091026461            0.064562682           -1.212396174 
#>          Common:Step_2          Common:Step_3        Pop:(Intercept) 
#>           -0.056396294            1.268792469           -0.003129709 
#>                 Pop:SD 
#>            0.968381680 
confint(wf)
#>                               2.5%       97.5%
#> Rater:R01              -0.34363918 -0.02220272
#> Rater:R02              -0.47019973 -0.14451149
#> Rater:R03               0.01806780  0.33920542
#> Rater:R04               0.14886386  0.47441603
#> Criterion:Accuracy      0.07112333  0.39389246
#> Criterion:Content      -0.55294324 -0.22325084
#> Criterion:Language     -0.06881649  0.25086941
#> Criterion:Organization -0.09514501  0.22427038
head(predict(wf, type = "response"))
#> [1] 3.248921 3.598354 3.475045 3.342376 3.342376 2.014506
```
