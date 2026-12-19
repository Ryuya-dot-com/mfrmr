# Step 2: Run Generalizability (G-Study) and Decision (D-Study) Planning

Decomposes observed rating variance via C++ `urGENOVA` (supporting
crossed, nested `nesting`, and multivariate composite `g_scores` /
`g_weights` designs) and evaluates candidate D-Study designs against
`target_g` and `target_phi`.

## Usage

``` r
step_mfrm_gtheory(
  wf,
  g_facets = NULL,
  nesting = NULL,
  g_scores = NULL,
  g_weights = NULL,
  d_study_grid = NULL,
  target_g = 0.8,
  target_phi = 0.8,
  g_data = NULL,
  g_facet_roles = NULL,
  g_fixed_weights = NULL
)
```

## Arguments

- wf:

  A `tidymfrm` workflow object.

- g_facets:

  Optional facet vector for G-Study (defaults to all facets in `wf`).
  Supply a subset explicitly if the workflow has more than four facets.

- nesting:

  Optional named character vector `c(Child = "Parent")` declaring nested
  facets.

- g_scores:

  Optional character vector of score columns for multivariate G-Study.

- g_facet_roles:

  Named fixed and random roles for the observed-score G-study only. See
  [`mfrm_g_study`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md).
  Fixed levels require complete crossing.

- g_fixed_weights:

  Optional named list of level weights for fixed G-study facets. Each
  vector must name all its levels and sum to one.

- g_weights:

  Optional nonnegative composite weights matching `g_scores`.

- d_study_grid:

  Optional candidate design grid `data.frame`.

- target_g:

  Target generalizability coefficient \\G\\ (default `0.80`).

- g_data:

  Optional separate table on which to fit the G-Study. Reported G-Study
  row counts refer to this input when supplied.

- target_phi:

  Target dependability index \\\Phi\\ (default `0.80`).

## Value

Updated `tidymfrm` workflow object with `$gtheory`.

## Details

A connected rating design can support calibration while failing to
identify separate G-Study variance components. Keep the calibrated
workflow in a named object before running this step. If planning fails,
use that object with
[`step_mfrm_diagnose()`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_diagnose.md)
and
[`render_mfrm_report()`](https://ryuya-dot-com.github.io/mfrmr/reference/render_mfrm_report.md)
to review the ratings while you check the assignment and nesting
assumptions. The G-Study uses rows complete for its selected identifiers
and scores. The report gives the number of rows included and omitted.

## Examples

``` r
utils::data("mfrmr_example_core", package = "mfrmr")
wf <- mfrm_workflow(mfrmr_example_core, "Person", c("Rater", "Criterion"), "Score") |>
  step_mfrm_gtheory(target_g = 0.80, target_phi = 0.75)
tidy(wf, component = "g_study")
#> # A tibble: 7 × 11
#>   Component Estimate RawEstimate      SE       df PercentVariance ContainsPerson
#>   <chr>        <dbl>       <dbl>   <dbl>    <dbl>           <dbl> <lgl>         
#> 1 Person     0.341       0.341   0.0794   37.0             34.4   TRUE          
#> 2 Rater      0.0279      0.0279  0.0256    2.37             2.81  FALSE         
#> 3 Criterion  0.0234      0.0234  0.0217    2.33             2.36  FALSE         
#> 4 Person:R…  0.0198      0.0198  0.0219    1.64             2.00  TRUE          
#> 5 Person:C…  0.00435     0.00435 0.0203    0.0923           0.438 TRUE          
#> 6 Rater:Cr…  0          -0.00621 0.00572  NA                0     FALSE         
#> 7 Person:R…  0.576       0.576   0.0396  423.              58.0   TRUE          
#> # ℹ 4 more variables: Truncated <lgl>, conf.low <dbl>, conf.high <dbl>,
#> #   interval_status <chr>
```
