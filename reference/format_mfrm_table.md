# Format Measurement Model and Workflow Tables

Formats calibration parameters, model comparisons and workflow tables in
Markdown, HTML or Word.

## Usage

``` r
format_mfrm_table(
  x,
  component = c("raters", "facets", "persons", "steps", "slopes",
    "population", "explanatory", "interactions", "fit", "measures",
    "reliability", "unexpected", "glance", "bias", "pairwise",
    "g_study", "d_study", "dff", "drift", "comparison"),
  engine = c("markdown", "kableExtra", "flextable"),
  digits = 3L, se_type = c("model", "real", "sandwich"), conf.level = 0.95,
  nested = FALSE
)
```

## Arguments

- x:

  A fitted `mfrm_fit`, named list of fitted models, `mfrm_diagnostics`,
  `mfrm_bias`, `mfrm_dff`, `mfrm_gtheory`, `mfrm_drift`, `tidymfrm`
  workflow, or `data.frame`.

- component:

  One fit defaults to `"facets"` (and also supports `"raters"`,
  `"persons"`, `"steps"`, `"slopes"`, `"population"` for latent
  regression coefficients and SD, `"explanatory"`, `"interactions"`,
  `"fit"` for element Infit/Outfit statistics, `"measures"`,
  `"reliability"`, `"unexpected"`, and `"glance"`). `mfrm_diagnostics`
  defaults to `"reliability"` (also `"measures"` / `"fit"`,
  `"unexpected"`, `"steps"`, `"slopes"`); `mfrm_bias` defaults to
  `"bias"` (also `"pairwise"`, `"glance"`); `mfrm_dff` defaults to
  `"dff"`; named fit lists default to `"comparison"`; workflows default
  to `"raters"`.

- engine:

  Table engine: `"markdown"` (zero extra dependencies), `"kableExtra"`
  (requires optional `knitr` and `kableExtra`), or `"flextable"`
  (requires optional `flextable`).

- se_type:

  Use model SE, fit-inflated real SE (facets/persons), or
  person-clustered sandwich SE (MML structural parameters).

- conf.level:

  Interval level for fitted parameter tables and workflow components
  that provide intervals. Workflow parameter tables use the defaults of
  [`tidy()`](https://ryuya-dot-com.github.io/mfrmr/reference/tidy.md)
  when the basis is omitted.

- nested:

  Request a nested likelihood-ratio test in a comparison of multiple
  models.

- digits:

  Number of decimal places for numeric columns (default `3L`).

## Value

A Markdown string, `kableExtra` object, or `flextable` object.

## Details

Parameters use the fitted facet sign and scale. Slope intervals use log
slopes and return to the ratio scale. EAP model intervals use posterior
SD conditional on calibration. Real-SE intervals are descriptive. Fixed
parameters, unsupported steps, missing intervals and withheld estimates
have distinct statuses. Named model columns show estimate (SE) \[lower,
upper\]. Parameter tables require matching observations and compatible
coding and identification. Shared steps and facet-specific steps occupy
separate rows. Comparison statistics and test eligibility follow
[`compare_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/compare_mfrm.md).

## Examples

``` r
# Saved JML calibration of example_core; see fit_mfrm() for estimation.
saved <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))
ratings <- load_mfrmr_data(saved$dataset)
wf <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score",
                    fit = saved$fit) |>
  step_mfrm_diagnose()
cat(format_mfrm_table(wf, component = "raters", engine = "markdown"))
#> | facet | term | estimate | std.error | real.se | sandwich.se | interval.se | interval_basis | conf.low | conf.high | inference_status | inference_reason | fair_m | infit_mnsq | infit_zstd | outfit_mnsq | outfit_zstd | post_infit_mnsq | post_infit_zstd | post_outfit_mnsq | post_outfit_zstd | fit_basis | observed_sd | observed_min | observed_max | at_minimum | at_maximum | score_pattern | flag | action |
#> | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
#> | Rater | R01 | -0.196 | 0.097 | 0.100 | 0.085 | 0.100 | real | -0.391 | -0.000 | ready |  | 2.641 | 1.051 | 0.531 | 1.045 | 0.457 | NA | NA | NA | NA | plugin | 0.986 | 1.000 | 4.000 | 31 | 39 |  | Acceptable | Maintain current rubric calibration. |
#> | Rater | R02 | -0.329 | 0.098 | 0.098 | 0.086 | 0.098 | real | -0.520 | -0.137 | ready |  | 2.727 | 0.923 | -0.846 | 1.042 | 0.430 | NA | NA | NA | NA | plugin | 0.914 | 1.000 | 4.000 | 21 | 38 |  | Acceptable | Maintain current rubric calibration. |
#> | Rater | R03 | 0.191 | 0.097 | 0.097 | 0.085 | 0.097 | real | 0.001 | 0.382 | ready |  | 2.386 | 0.964 | -0.386 | 0.970 | -0.318 | NA | NA | NA | NA | plugin | 0.987 | 1.000 | 4.000 | 40 | 30 |  | Acceptable | Maintain current rubric calibration. |
#> | Rater | R04 | 0.333 | 0.098 | 0.099 | 0.086 | 0.099 | real | 0.139 | 0.528 | ready |  | 2.292 | 1.037 | 0.384 | 1.018 | 0.186 | NA | NA | NA | NA | plugin | 1.007 | 1.000 | 4.000 | 47 | 29 |  | Acceptable | Maintain current rubric calibration. |
cat(format_mfrm_table(saved$fit, component = "steps"))
#> RSM (JML), 48 persons, 768 ratings
#> 
#> | Group | Level | Parameter | Scale | Estimate | Model SE | 95% lower | 95% upper | Status |
#> | --- | --- | --- | --- | --- | --- | --- | --- | --- |
#> | Shared steps | Common | 1 to 2 | Step offset (logits) | -1.325 | 0.119 | -1.558 | -1.091 | Estimated |
#> | Shared steps | Common | 2 to 3 | Step offset (logits) | -0.059 | 0.102 | -0.260 | 0.141 | Estimated |
#> | Shared steps | Common | 3 to 4 | Step offset (logits) | 1.384 | 0.119 | 1.152 | 1.617 | Estimated |
```
