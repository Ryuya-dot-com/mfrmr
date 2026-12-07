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

Each rating contributes a squared residual to the rater's mean squares.
Plug-in fit evaluates the expected score and response variance at the
primary person estimate. For posterior Infit, the numerator sums
posterior expected squared residuals and the denominator sums posterior
expected response variances. Posterior Outfit averages the posterior
expected squared standardized residual for each rating. These sums and
averages use the rating weights. Each person's posterior uses all of
their retained ratings.

When comparing software, check whether residuals are formed for
individual ratings or for a person's total across criteria scored by the
same rater. Opposite residuals can cancel in the total. Use the
unrounded mean squares when applying a screening interval. A flagged
rater calls for inspection of the contributing ratings. A contrast for a
particular rater and criterion can be examined with
[`estimate_bias`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md).

Access `summary(diag)$fit_screen` for each facet level, or use
`summary(diag, include_person = TRUE)` to include persons. `Persons`
counts distinct persons and `RatingRows` counts retained rows with
positive weight. `Infit` and `Outfit` are unrounded on the selected
`Basis`. Strict comparisons with `Lower` and `Upper` give `below`,
`within` (including equality), or `above`. A finite value outside either
limit establishes `Flagged = TRUE`. If neither statistic establishes a
flag and either is missing, the result is `NA`. An unready calibration
withholds both classifications and records the reason. For older
diagnostic objects without a recorded basis, the summary and range plot
use plug-in values. Specify `fit_method` to override this choice.

Supply `rater_facet` and `criterion_facet` by name to
[`summary()`](https://rdrr.io/r/base/summary.html) for the observed
score frequencies and equal-score counts in `$rating_patterns`. Both use
the integer categories assigned during calibration. Frequencies are
counted by rater and category across all retained positive-weight rows,
regardless of input data grouping. By default a unit is one person's
work for one rater. For multiple tasks or occasions per person, pass the
corresponding retained identifier columns, e.g.
`unit = c("Task", "Occasion")`. `AllEqualUnits` counts units with
identical scores on at least two distinct observed criteria. Its
denominator is `MultiCriterionUnits`. Units with repeated entries for
one criterion are counted separately in `RepeatedCriterionUnits` and are
excluded from this denominator. These counts describe the
positive-weight rating rows even when fit is withheld. A shared score
can also reflect genuinely similar performance across criteria.

The CSV-ready table carries the actual classifications. Decimal CSV
readers can round values next to an endpoint. For numerical reanalysis,
save the object with [`saveRDS()`](https://rdrr.io/r/base/readRDS.html),
or add exact hexadecimal columns to the CSV as shown below. Keep the
decimal columns for reading.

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
to see the first contrast. When fit readiness requires review the plot
subtitle gives the reason.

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
s <- summary(diag, rater_facet = "Rater", criterion_facet = "Criterion")
subset(s$fit_screen, Facet == "Rater")
#>    Facet Level Persons RatingRows     Infit    Outfit InfitStatus OutfitStatus
#> 49 Rater   R01      16         47 0.9164849 0.9138059      within       within
#> 50 Rater   R02      19         56 1.0889891 1.1716864      within       within
#> 51 Rater   R03      17         50 1.1638217 1.1430048      within       within
#> 52 Rater   R04      16         47 1.0498685 1.0451123      within       within
#> 53 Rater   R05      15         44 0.7912581 0.7900855      within       within
#> 54 Rater   R06      13         38 0.9472955 0.9464262      within       within
#>    Flagged Lower Upper     Basis              Unit Reason
#> 49   FALSE   0.7   1.3 posterior individual rating       
#> 50   FALSE   0.7   1.3 posterior individual rating       
#> 51   FALSE   0.7   1.3 posterior individual rating       
#> 52   FALSE   0.7   1.3 posterior individual rating       
#> 53   FALSE   0.7   1.3 posterior individual rating       
#> 54   FALSE   0.7   1.3 posterior individual rating       
s$rating_patterns$units
#>   Level Units MultiCriterionUnits AllEqualUnits RepeatedCriterionUnits
#> 1   R01    16                  16             1                      0
#> 2   R02    19                  19             5                      0
#> 3   R03    17                  17             3                      0
#> 4   R04    16                  16             2                      0
#> 5   R05    15                  15             2                      0
#> 6   R06    13                  13             2                      0
# Preserve the stored double precision, including values next to an endpoint.
tab <- s$fit_screen
for (nm in c("Infit", "Outfit", "Lower", "Upper"))
  tab[[paste0(nm, "Exact")]] <- sprintf("%a", tab[[nm]])
path <- tempfile(fileext = ".csv")
utils::write.csv(tab, path, row.names = FALSE)
restored <- utils::read.csv(path, colClasses = "character")
identical(as.numeric(restored$InfitExact), tab$Infit)
#> [1] TRUE
```
