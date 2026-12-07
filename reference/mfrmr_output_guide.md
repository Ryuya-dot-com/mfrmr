# Look up FACETS report terms in mfrmr

Choose a table by the question it answers. The lookup names the returned
object and column, gives its units or interpretation, and identifies
terms that have no direct equivalent. The guide works offline.

## Usage

``` r
mfrmr_output_guide(table = NULL)
```

## Arguments

- table:

  A FACETS table number (7, 13 or 14), for example `13` or `"Table 13"`.
  Omit it for the index or use `"all"` for all terms.

## Value

A data frame. The index gives the question and official manual URL for
each table. A lookup gives the table number, FACETS term, mfrmr output
component and column, and a reading note. Missing components and columns
indicate that a term has no direct counterpart.

## Details

Table 7 describes each element. The guide uses non-person facets such as
raters. For person measures, inspect `fit$person` and its scoring
method. For numerical comparisons with ordinary FACETS calibration, use
ordinary JML and align sign, anchors, units, active ratings, category
rules and treatment of extremes. Infit and Outfit entries refer to
plug-in measures.

For Tables 13 and 14, use
[`estimate_bias()`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md)
with `method = "local"`. In
`interaction_facets = c("Rater", "Criterion")`, Rater is the target.
Table 13 asks how a rater departs from their overall severity on one
criterion. Table 14 compares the same rater on two criteria. Each
reported SE conditions on the calibration. Read `InferenceStatus` before
using a test. Match FACETS Prob. to `pValue` and report any multiplicity
adjustment.

The Table 13 manual describes count minus two as an approximation for
the cell test. In a unit-weight FACETS 4.5.3 JML run on the bundled
`example_bias` data, R04 on Accuracy had 24 ratings and 23 printed df.
mfrmr also returns 23. Table 14 uses a separate two-context df
calculation.

## References

Linacre, J. M. Facets online manual: [Table
7](https://www.winsteps.com/facetman64/table7.htm), [Table
13](https://www.winsteps.com/facetman64/table13.htm), [Table
14](https://www.winsteps.com/facetman64/table14.htm), and
[t-statistics](https://www.winsteps.com/facetman64/t-statistics.htm).

## Examples

``` r
mfrmr_output_guide()
#>   Table                                                     Question
#> 1     7 Where is each element on the scale and how well does it fit?
#> 2    13   How far does one cell depart from its overall calibration?
#> 3    14             How does one target differ between two contexts?
#>                                            Manual
#> 1  https://www.winsteps.com/facetman64/table7.htm
#> 2 https://www.winsteps.com/facetman64/table13.htm
#> 3 https://www.winsteps.com/facetman64/table14.htm
mfrmr_output_guide(13)[c("Term", "Output", "Column")]
#>              Term     Output    Column
#> 1   Observd Count bias$table  ObsCount
#> 2 Obs-Exp Average bias$table ObsExpAvg
#> 3       Bias Size bias$table  BiasSize
#> 4      Model S.E. bias$table    BiasSE
#> 5               t bias$table         t
#> 6            d.f. bias$table        df
#> 7           Prob. bias$table    pValue
fit <- readRDS(system.file("examples", "bias-jml.rds", package = "mfrmr"))$fit
bias <- estimate_bias(fit, interaction_facets = c("Rater", "Criterion"))
subset(bias$table, LevelA == "R04" & LevelB == "Accuracy",
       select = c(ObsCount, ObsExpAvg, BiasSize, df, pValue, pAdj))
#>    ObsCount  ObsExpAvg BiasSize df      pValue       pAdj
#> 13       24 -0.4689232 1.102137 23 0.003055538 0.04888861
```
