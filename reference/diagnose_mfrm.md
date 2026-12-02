# Compute Element Fit Diagnostics, Reliability, Separation, and Unexpected Cells

Summarizes facet- and person-level measurement quality from a fitted
Many-Facet model, including `Infit` and `Outfit` mean-square (`MnSq`)
and standardized (`ZSTD`) fit statistics, `ModelSE`- vs `RealSE`-based
separation, reliability, Strata, homogeneity chi-square tests, and
standardized unexpected response cells (`|StdResidual| >= 2`).

## Usage

``` r
diagnose_mfrm(
  fit,
  residual_pca = c("none", "overall", "facet", "both"),
  pca_max_factors = 10L,
  mnsq_range = c(0.7, 1.3),
  fit_method = c("auto", "posterior", "plugin"))
```

## Arguments

- fit:

  A fitted model object returned by
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).

- residual_pca:

  Optional residual principal-components mode (`"none"`, `"overall"`,
  `"facet"`, or `"both"`).

- pca_max_factors:

  Maximum number of residual PCA factors extracted when
  `residual_pca != "none"`.

- mnsq_range:

  Acceptable `MnSq` interval for `summary()$flagged_elements` (default
  `c(0.70, 1.30)`, matching
  [`step_mfrm_diagnose`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_diagnose.md)
  and
  [`plot.mfrm_fit`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md);
  use `c(0.50, 1.50)` for wider general-purpose screening).

- fit_method:

  Fit-statistic basis for element flagging: `"auto"`
  (posterior-integrated `PostInfitMnSq`/`PostOutfitMnSq` for `MML`,
  plug-in `InfitMnSq`/`OutfitMnSq` otherwise), `"posterior"`, or
  `"plugin"`. Both sets of columns are retained in `measures`. Under
  `MML`, report `PostInfitMnSq` (matching `TAM::msq.itemfit`) to account
  for ability uncertainty, or `InfitMnSq` when comparing directly
  against point-estimate JML/FACETS conventions.

## Value

An S3 diagnostic bundle of class `"mfrm_diagnostics"` containing
`reliability` (per-facet `ModelReliability`, `RealReliability`,
`ModelSeparation`, `RealSeparation`, `Strata`, and `HomogeneityChiSq`),
`measures` (element-level `Estimate`, `ModelSE`, `RealSE`, `FairM`,
plug-in `InfitMnSq`/`InfitZSTD`/`OutfitMnSq`/`OutfitZSTD`, and MML
posterior-integrated
`PostInfitMnSq`/`PostInfitZSTD`/`PostOutfitMnSq`/`PostOutfitZSTD`), and
`unexpected` (flagged rating rows sorted by `|StdResidual|`).

## See also

[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
[`compute_person_fit_indices`](https://ryuya-dot-com.github.io/mfrmr/reference/compute_person_fit_indices.md),
[`fair_average_table`](https://ryuya-dot-com.github.io/mfrmr/reference/fair_average_table.md),
[`plot.mfrm_fit`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md)

## Details

Unified diagnostics include `readiness`, independently of optimizer
convergence. When unready, homogeneity tests are withheld (`NA`) and
plots omit interval bars; descriptive estimates and fit statistics
remain available. Summary/print output and plot notes retain the
reasons, including after saving and reloading the diagnostic object.
Numerical readiness is not a guarantee of interval coverage or
fit-screening accuracy.

Residual PCA averages standardized residuals for each Person and
selected facet level or joint context. Results are exploratory. Missing
or non-positive semidefinite pairwise correlations are reported as
unavailable. For example, use
`plot(diagnose_mfrm(fit, residual_pca = "facet"), facet = "Criterion", type = "residual_pca")`
to see the first contrast.

For primary EAP person scores, model reliability is \\v/(v+s)\\, where
\\v\\ is the sample variance of finite EAP estimates (denominator
\\n-1\\) and \\s\\ is the mean squared posterior SD for the same
persons. Model separation is \\\sqrt{v/s}\\. This describes posterior
score separation conditional on the fitted calibration; it is not
repeated-sample classification accuracy. `RealReliability` substitutes
the fit-inflated `RealSE` and is a descriptive extension of that
formula. For WLE/JML person scores and facet estimates, true-score
variance is estimated as \\\max(0,v-s)\\ and reliability as
\\\max(0,v-s)/v\\. `ReliabilityBasis` identifies which construction is
used. Undefined quantities remain `NA`.

## Examples

``` r
ratings <- load_mfrmr_data("example_operational")
fit <- fit_mfrm(ratings, person = "Person", facets = c("Rater", "Criterion"), score = "Score")
diag <- diagnose_mfrm(fit)

# Inspect reliability/separation per facet and top unexpected rating rows
diag$reliability
#>       Facet  N                     ReliabilityBasis ModelReliability
#> 1    Person 48 EAP posterior variance decomposition        0.7298137
#> 2     Rater  6     Error-corrected measure variance        0.6997470
#> 3 Criterion  3     Error-corrected measure variance        0.8594467
#>   RealReliability ModelSeparation RealSeparation   Strata HomogeneityChiSq df
#> 1       0.7037451        1.643518       1.541257 2.388342        117.38608 47
#> 2       0.6997470        1.526606       1.526606 2.368807         16.58296  5
#> 3       0.8594467        2.472800       2.472800 3.630400         14.01838  2
#>         pValue InferenceStatus InferenceReason
#> 1 5.984077e-08           ready                
#> 2 5.362549e-03           ready                
#> 3 9.035407e-04           ready                
head(diag$unexpected, 5)
#>     Person Rater    Criterion Score Expected StdResidual
#> 90    P016   R02 Organization     4 1.733451    3.091554
#> 69    P012   R03 Organization     4 1.873285    2.738938
#> 282   P048   R06 Organization     4 2.074998    2.337698
#> 121   P021   R04      Content     1 2.813615   -2.112261
#> 145   P025   R04     Language     1 2.748569   -2.022906
summary(diag)
#> Many-Facet Diagnostics Summary
#>   Numerical inference: ready  
#>   Connected: YES (1 subset) | Unexpected responses: 6 | Misfit-flagged elements (posterior [0.70, 1.30]): 0
#> 
#>      Facet  N                     ReliabilityBasis ModelReliability
#>     Person 48 EAP posterior variance decomposition            0.730
#>      Rater  6     Error-corrected measure variance            0.700
#>  Criterion  3     Error-corrected measure variance            0.859
#>  RealReliability ModelSeparation RealSeparation Strata HomogeneityChiSq df
#>            0.704           1.644          1.541  2.388          117.386 47
#>            0.700           1.527          1.527  2.369           16.583  5
#>            0.859           2.473          2.473  3.630           14.018  2
#>  pValue InferenceStatus InferenceReason
#>   0.000           ready                
#>   0.005           ready                
#>   0.001           ready                
```
