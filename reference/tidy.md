# Tidy a Many-Facet Model or Workflow Object

Extracts tidy `tibble` summaries of parameters, rater diagnostics,
persons, thresholds, GPCM discrimination slopes, dynamic rater drift, or
generalizability studies.

## Usage

``` r
tidy(x, ...)

# S3 method for class 'tidymfrm'
tidy(
  x,
  component = c("raters", "facets", "persons", "steps", "slopes",
    "population", "explanatory", "interactions", "g_study", "d_study",
    "dff", "drift"),
  conf.level = 0.95,
  use_real_se = TRUE,
  ...,
  se_type = NULL
)

# S3 method for class 'mfrm_fit'
tidy(
  x,
  component = c("facets", "persons", "steps", "slopes", "population",
    "explanatory", "interactions"),
  conf.level = 0.95,
  use_real_se = TRUE,
  ...,
  se_type = NULL
)

# S3 method for class 'mfrm_gtheory'
tidy(x, component = c("g_study", "d_study"), conf.level = 0.95, ...)
```

## Arguments

- x:

  A `tidymfrm`, `mfrm_fit`, or `mfrm_gtheory` object.

- ...:

  Additional arguments (unused).

- component:

  Component to extract: `"raters"`, `"facets"`, `"persons"`, `"steps"`,
  `"slopes"`, `"population"`, `"explanatory"`, `"interactions"`,
  `"g_study"`, `"d_study"`, `"dff"`, or `"drift"`.

- conf.level:

  Confidence level for Wald intervals (default `0.95`).

- use_real_se:

  With the default TRUE, facet and person intervals use RealSE. Steps
  and slopes default to ModelSE.

- se_type:

  Explicit calibration interval basis: `"model"`, `"real"` (facets and
  persons) or `"sandwich"` (MML structural parameters). This takes
  precedence over `use_real_se`. With an explicit selector, `std.error`
  reports the selected SE. Otherwise it retains the historical ModelSE.
  `interval.se` and `interval_basis` always identify the interval.

## Value

A
[`tibble::tibble()`](https://tibble.tidyverse.org/reference/tibble.html).

## Details

Intervals follow [`confint()`](https://rdrr.io/r/stats/confint.html),
including exponentiated log-slope intervals for GPCM. Check
`inference_status` and `inference_reason` alongside the limits. A review
normally gives missing limits. When weak identification of the scale is
the only issue in an unpenalized GMFRM JML fit with joint information,
structural Wald intervals are shown with a warning for review. Fixed
person abilities and fixed facet locations retain their specified
values, with `fixed_by_design` status and missing standard errors and
interval limits. Point estimates and SE columns remain descriptive
outputs. G-Study tables include `conf.low`, `conf.high`, and
`interval_status`; see
[`mfrm_g_study`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md)
for the approximation and the reporting guard for degrees of freedom
below one.

## Examples

``` r
# Saved JML calibration of example_core; see fit_mfrm() for estimation.
saved <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))
ratings <- load_mfrmr_data(saved$dataset)
wf <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score",
                    fit = saved$fit) |>
  step_mfrm_diagnose()
tidy(wf, component = "raters")
#> # A tibble: 4 × 30
#>   facet term  estimate std.error real.se sandwich.se interval.se interval_basis
#>   <chr> <chr>    <dbl>     <dbl>   <dbl>       <dbl>       <dbl> <chr>         
#> 1 Rater R01     -0.196    0.0973  0.0997      0.0848      0.0997 real          
#> 2 Rater R02     -0.329    0.0977  0.0977      0.0859      0.0977 real          
#> 3 Rater R03      0.191    0.0972  0.0972      0.0848      0.0972 real          
#> 4 Rater R04      0.333    0.0976  0.0994      0.0859      0.0994 real          
#> # ℹ 22 more variables: conf.low <dbl>, conf.high <dbl>, inference_status <chr>,
#> #   inference_reason <chr>, fair_m <dbl>, infit_mnsq <dbl>, infit_zstd <dbl>,
#> #   outfit_mnsq <dbl>, outfit_zstd <dbl>, post_infit_mnsq <dbl>,
#> #   post_infit_zstd <dbl>, post_outfit_mnsq <dbl>, post_outfit_zstd <dbl>,
#> #   fit_basis <chr>, observed_sd <dbl>, observed_min <dbl>, observed_max <dbl>,
#> #   at_minimum <int>, at_maximum <int>, score_pattern <chr>, flag <chr>,
#> #   action <chr>
glance(wf)
#> # A tibble: 1 × 19
#>   model method score_method n_obs n_person connected n_subsets converged
#>   <chr> <chr>  <chr>        <int>    <int> <lgl>         <int> <lgl>    
#> 1 RSM   JML    JML            768       48 TRUE              1 TRUE     
#> # ℹ 11 more variables: inference_ready <lgl>, inference_status <chr>,
#> #   logLik <dbl>, eap_reliability <dbl>, g_coef <dbl>, phi_coef <dbl>,
#> #   flagged_raters <int>, unavailable_raters <int>, unexpected_ratings <int>,
#> #   elapsed_sec <dbl>, model_label <chr>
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
