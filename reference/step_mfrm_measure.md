# Step 1: Estimate Many-Facet Rasch or Generalized Partial Credit Model

Fits `RSM`, `PCM`, or a Generalized Many-Facet Rasch Model (GMFRM,
selected with `model = "GPCM"`) via
[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
on the C++ engine, with optional dynamic Markov rater drift
(`occasion`), multi-method sensitivity comparison (`compare_methods`),
and parametric bootstrap (`bootstrap`). Re-estimation clears the
previous calibration's diagnostics and comparisons. Run
[`step_mfrm_diagnose()`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_diagnose.md)
again to attach diagnostics for the new calibration.

## Usage

``` r
step_mfrm_measure(
  wf,
  model = c("RSM", "PCM", "GPCM"),
  method = c("MML", "JML", "JML_jeffreys", "CML"),
  step_facet = NULL,
  slope_facet = NULL,
  slope_reference = NULL,
  slope_type = c("full_predictor", "ability_only"),
  slope_prior_sd = NULL,
  occasion = NULL,
  person_score = c("auto", "EAP", "WLE"),
  compare_methods = NULL,
  population_formula = NULL,
  person_data = NULL,
  step_constraints = NULL,
  category_support = NULL,
  facet_formulas = NULL,
  facet_data = NULL,
  quad_points = 31L,
  mml_integration = c("auto", "fixed", "adaptive"),
  xtreme = 0.3,
  warn_connectivity = TRUE,
  bootstrap = 0L,
  threads = 1L,
  gpcm_mml_identification = NULL,
  population_sd = NULL,
  anchors = NULL
)
```

## Arguments

- wf:

  A `tidymfrm` workflow object from
  [`mfrm_workflow()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_workflow.md).

- model:

  `"GMFRM"` is accepted as an alias for `"GPCM"`; fitted objects retain
  the code `"GPCM"`. `"RSM"`, `"PCM"`, or `"GPCM"`.

- method:

  Primary estimation method: `"MML"`, `"JML"`, `"JML_jeffreys"`, or
  `"CML"`.

- step_facet:

  Facet owning category thresholds when `model` is `"PCM"` or `"GPCM"`.
  For a GMFRM with common steps on a common rubric, use `"Common"`.

- slope_facet:

  Facet(s) owning discrimination slopes when `model = "GPCM"`.

- slope_reference:

  Reference slope facet constrained to geometric mean 1 when two facets
  have discrimination parameters.

- slope_type:

  GPCM parameterization: `"full_predictor"` or `"ability_only"`.

- slope_prior_sd:

  Optional log-normal prior SD regularizing GPCM log-slopes.

- occasion:

  Optional rating occasion/wave column name to run dynamic Markov rater
  drift modeling.

- person_score:

  `"auto"`, `"EAP"`, or `"WLE"`.

- compare_methods:

  Optional character vector of additional estimators (e.g.,
  `c("MML", "JML_jeffreys", "CML")`) to cross-validate sensitivity.

- population_formula:

  Optional latent-regression formula for `MML`. In a mixed-estimator
  sensitivity check the formula, person covariates and population SD
  apply to the MML fit.

- population_sd:

  Optional positive fixed population SD for RSM/PCM MML. With a formula,
  its identifiable mean coefficients are estimated. Without a formula
  the mean is zero. The default estimates the mean and SD with centered
  facets.

- person_data:

  Optional person-level covariate table.

- anchors:

  Optional element anchor table for
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).
  Individual ability anchors require ordinary RSM/PCM JML.

- step_constraints:

  Optional step-constraint declarations (`data.frame`).

- category_support:

  Optional per-level category support bounds (`data.frame`).

- facet_formulas, facet_data:

  Optional explanatory facet covariate formulas and data.

- quad_points:

  Quadrature points for `MML` (default `31L`).

- mml_integration:

  `"auto"` (default for MML), `"fixed"`, or `"adaptive"`. Automatic
  integration compares two orders, including structural covariance and
  SE stability; it is not a bound on integration error or coverage.

- xtreme:

  Extreme-score adjustment for `JML` (default `0.3` for FACETS
  compatibility).

- warn_connectivity:

  Logical; if `TRUE` (default), emits a
  [`warning()`](https://rdrr.io/r/base/warning.html) before estimation
  if disconnected rating subsets or empty interior categories are
  detected.

- bootstrap:

  Number of conditional parametric bootstrap replications (`0L` to skip,
  or a finite integer of at least `2L`). The calibrated response
  probabilities provide the draws, and each draw is refitted with the
  same model and estimation settings. The table gives the requested and
  usable refit counts per facet level. Bootstrap SEs and percentile
  intervals require at least two usable refits.

- threads:

  Number of C++ worker threads for `bootstrap` (default `1L`).

- gpcm_mml_identification:

  Optional scale identification for GPCM MML. Use
  `"fixed_standard_normal"` when comparing against MML RSM/PCM fits with
  a fixed standard-normal population. `NULL` uses the `mfrmr` default.

## Value

Updated `tidymfrm` workflow object with `$fit` (and optional `$drift`,
`$method_comparison`, and `$bootstrap`).

## Examples

``` r
utils::data("mfrmr_example_core", package = "mfrmr")
wf <- mfrm_workflow(mfrmr_example_core, "Person", c("Rater", "Criterion"), "Score") |>
  step_mfrm_measure(model = "GPCM", method = "MML", slope_facet = "Rater")
tidy(wf, component = "slopes")
#> # A tibble: 4 × 13
#>   facet term  estimate log.estimate std.error sandwich.se interval.se
#>   <chr> <chr>    <dbl>        <dbl>     <dbl>       <dbl>       <dbl>
#> 1 Rater R01      0.930     -0.0728      0.128       0.130       0.128
#> 2 Rater R02      0.998     -0.00227     0.134       0.134       0.134
#> 3 Rater R03      1.05       0.0508      0.144       0.159       0.144
#> 4 Rater R04      1.02       0.0243      0.144       0.149       0.144
#> # ℹ 6 more variables: interval_basis <chr>, conf.low <dbl>, conf.high <dbl>,
#> #   inference_status <chr>, inference_reason <chr>, formula <chr>
```
