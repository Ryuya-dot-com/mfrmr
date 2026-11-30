# Augment Observation Rows with Expected Scores and Standardized Residuals

Appends observation-level expected rubric scores, raw and standardized
Pearson residuals, observed category probabilities, and
unexpected-response flags (`|StdResidual| >= 2.0`) to the analyzed
rating rows.

## Usage

``` r
augment(x, ...)

# S3 method for class 'tidymfrm'
augment(x, ...)
```

## Arguments

- x:

  A `tidymfrm` object.

- ...:

  Additional arguments (unused).

## Value

A
[`tibble::tibble()`](https://tibble.tidyverse.org/reference/tibble.html)
of observation-level expectations and residuals. `.row_id` indexes the
supplied workflow table. `.calibration_row` indexes the table used to
estimate the model and is `NA` when unavailable in a saved fit.

## Examples

``` r
# Saved JML calibration of example_core; see fit_mfrm() for estimation.
saved <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))
ratings <- load_mfrmr_data(saved$dataset)
wf <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score",
                    fit = saved$fit)
head(augment(wf))
#> # A tibble: 6 × 13
#>   Person Rater Criterion Score .row_id .calibration_row Observed Expected
#>   <chr>  <chr> <chr>     <int>   <int>            <int>    <dbl>    <dbl>
#> 1 P001   R01   Content       3       1                1        3     3.28
#> 2 P002   R01   Content       3       2                2        3     3.66
#> 3 P003   R01   Content       4       3                3        4     3.53
#> 4 P004   R01   Content       3       4                4        3     3.38
#> 5 P005   R01   Content       2       5                5        2     3.38
#> 6 P006   R01   Content       3       6                6        3     1.93
#> # ℹ 5 more variables: Residual <dbl>, ModelSD <dbl>, StdResidual <dbl>,
#> #   ObsProb <dbl>, UnexpectedFlag <lgl>
```
