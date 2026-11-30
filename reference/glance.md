# Glance at a Single-Row Summary of a Many-Facet Workflow or Fit

Returns a one-row `tibble` summarizing graph connectivity, model
convergence and inference readiness, information criteria, latent EAP
reliability, observed-score `G` and `Phi`, and flagged rater counts.

## Usage

``` r
glance(x, ...)

# S3 method for class 'tidymfrm'
glance(x, ...)

# S3 method for class 'mfrm_fit'
glance(x, ...)
```

## Arguments

- x:

  A `tidymfrm` or `mfrm_fit` object.

- ...:

  Additional arguments (unused).

## Value

A single-row
[`tibble::tibble()`](https://tibble.tidyverse.org/reference/tibble.html).
`model` is the API code and `model_label` gives the display name,
including the facets carrying discrimination for a GMFRM.

## Examples

``` r
# Saved JML calibration of example_core; see fit_mfrm() for estimation.
saved <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))
ratings <- load_mfrmr_data(saved$dataset)
wf <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score",
                    fit = saved$fit)
glance(wf)
#> # A tibble: 1 × 19
#>   model method score_method n_obs n_person connected n_subsets converged
#>   <chr> <chr>  <chr>        <int>    <int> <lgl>         <int> <lgl>    
#> 1 RSM   JML    JML            768       48 TRUE              1 TRUE     
#> # ℹ 11 more variables: inference_ready <lgl>, inference_status <chr>,
#> #   logLik <dbl>, eap_reliability <dbl>, g_coef <dbl>, phi_coef <dbl>,
#> #   flagged_raters <int>, unavailable_raters <int>, unexpected_ratings <int>,
#> #   elapsed_sec <dbl>, model_label <chr>
```
