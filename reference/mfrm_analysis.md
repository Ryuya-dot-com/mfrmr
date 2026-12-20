# One-Stop End-to-End Many-Facet Measurement, Generalizability, and Audit

Executes the complete three-pillar performance-assessment workflow in a
single call:

1.  **Connectivity & Many-Facet Measurement**: Verifies multi-facet
    graph connectivity and fits `RSM`, `PCM`, or a Generalized
    Many-Facet Rasch Model (GMFRM, selected with `model = "GPCM"`) via
    `MML`, `JML`, `JML_jeffreys`, or `CML` in C++ (`EAP` and Warm's
    `WLE`, optional dynamic Markov rater drift via `occasion`,
    `step_constraints`, `category_support`, and explanatory
    `facet_formulas`).

2.  **G-Study & D-Study Planning**: Decomposes observed rating variance
    (`urGENOVA` Henderson Method 1 across crossed, nested, and
    multivariate composite designs) and identifies minimal designs
    meeting target \\G\\ and \\\Phi\\.

3.  **Rater Diagnostics, Fair(M), Real SE, Bias, & DFF Screening**:
    Screens rater fit and severity, computes `RajuSA-Welch` pairwise
    bias, extracts unexpected ratings, and optionally screens
    group-level DFF and cutoffs.

## Usage

``` r
mfrm_analysis(
  data,
  person,
  facets,
  score,
  model = c("RSM", "PCM", "GPCM"),
  method = c("MML", "JML", "JML_jeffreys", "CML"),
  step_facet = NULL,
  slope_facet = NULL,
  slope_reference = NULL,
  slope_type = c("full_predictor", "ability_only"),
  slope_prior_sd = NULL,
  occasion = NULL,
  person_score = c("auto", "EAP", "WLE"),
  rater_facet = NULL,
  rating_min = NULL,
  rating_max = NULL,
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
  nesting = NULL,
  g_scores = NULL,
  g_weights = NULL,
  d_study_grid = NULL,
  target_g = 0.8,
  target_phi = 0.8,
  mnsq_range = c(0.7, 1.3),
  zstd_limit = 2,
  fit_method = c("auto", "posterior", "plugin"),
  bias_df_method = c("facets", "classical"),
  dff_group = NULL,
  dff_method = c("mml_lrt", "cml_lrt", "raju_welch", "mh", "logistic"),
  cut_scores = NULL,
  bootstrap = 0L,
  threads = 1L,
  gpcm_mml_identification = NULL,
  g_facets = NULL,
  expected_design = NULL,
  rater_panels = NULL,
  g_data = NULL,
  population_sd = NULL,
  g_facet_roles = NULL,
  g_fixed_weights = NULL,
  dff_min_obs = 2L,
  dff_focal = NULL,
  dff_p_adjust = "holm",
  dff_repeated = c("screen", "withhold"),
  dff_reference = NULL
)

tidymfrm(
  data,
  person,
  facets,
  score,
  model = c("RSM", "PCM", "GPCM"),
  method = c("MML", "JML", "JML_jeffreys", "CML"),
  step_facet = NULL,
  slope_facet = NULL,
  slope_reference = NULL,
  slope_type = c("full_predictor", "ability_only"),
  slope_prior_sd = NULL,
  occasion = NULL,
  person_score = c("auto", "EAP", "WLE"),
  rater_facet = NULL,
  rating_min = NULL,
  rating_max = NULL,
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
  nesting = NULL,
  g_scores = NULL,
  g_weights = NULL,
  d_study_grid = NULL,
  target_g = 0.8,
  target_phi = 0.8,
  mnsq_range = c(0.7, 1.3),
  zstd_limit = 2,
  fit_method = c("auto", "posterior", "plugin"),
  bias_df_method = c("facets", "classical"),
  dff_group = NULL,
  dff_method = c("mml_lrt", "cml_lrt", "raju_welch", "mh", "logistic"),
  cut_scores = NULL,
  bootstrap = 0L,
  threads = 1L,
  gpcm_mml_identification = NULL,
  g_facets = NULL,
  expected_design = NULL,
  rater_panels = NULL,
  g_data = NULL,
  population_sd = NULL,
  g_facet_roles = NULL,
  g_fixed_weights = NULL,
  dff_min_obs = 2L,
  dff_focal = NULL,
  dff_p_adjust = "holm",
  dff_repeated = c("screen", "withhold"),
  dff_reference = NULL
)
```

## Arguments

- data :

  A `data.frame` of observed ratings.

- person :

  Character string naming the person identifier column.

- facets :

  Character vector of non-person facet column names (e.g.,
  `c("Rater", "Criterion")`).

- score :

  Character string naming the numeric rating column.

- model :

  `"RSM"`, `"PCM"`, or `"GPCM"`.

- method :

  Primary estimation method: `"MML"`, `"JML"`, `"JML_jeffreys"`, or
  `"CML"`.

- step_facet :

  Facet owning category thresholds when `model` is `"PCM"` or `"GPCM"`.
  For a GMFRM with common steps on a common rubric, use `"Common"`.

- slope_facet :

  Facet(s) owning discrimination slopes when `model = "GPCM"`.

- slope_reference :

  Reference slope facet constrained to geometric mean 1 when two facets
  have discrimination parameters.

- slope_type :

  GPCM parameterization: `"full_predictor"` or `"ability_only"`.

- slope_prior_sd :

  Optional log-normal prior SD regularizing GPCM log-slopes.

- occasion :

  Optional character string naming the rating occasion/wave column for
  Markov rater drift modeling.

- person_score :

  `"auto"`, `"EAP"`, or `"WLE"`.

- rater_facet :

  Optional character string naming the rater facet; inferred
  automatically if `NULL`.

- rating_min, rating_max :

  Optional integer rubric bounds.

- rater_panels :

  Optional named character vector assigning rater IDs to panels for
  effective resistance.

- g_data :

  Optional separate rating table for the G-Study, such as one row per
  person and rater with scores in multiple columns. The measurement fit
  uses `data`.

- expected_design :

  Optional score-free roster of planned rating cells. With a roster,
  `summary(wf)$missing_by_level` gives the full breakdown from
  [`describe_mfrm_data`](https://ryuya-dot-com.github.io/mfrmr/reference/describe_mfrm_data.md).
  The report lists levels with assignment gaps.

- compare_methods :

  Optional character vector of additional estimators (e.g.,
  `c("MML", "JML_jeffreys", "CML")`) to cross-validate sensitivity.

- population_formula :

  Optional latent-regression formula for `MML`. In a mixed-estimator
  sensitivity check the formula, person covariates and population SD
  apply to the MML fit.

- population_sd :

  Optional positive fixed population SD for RSM/PCM MML. With a formula,
  its identifiable mean coefficients are estimated. Without a formula
  the mean is zero. The default estimates the mean and SD with centered
  facets.

- person_data :

  Optional person-level covariate table with one row per person ID.

- step_constraints :

  Optional step-constraint declarations (`data.frame`).

- category_support :

  Optional per-level category support bounds (`data.frame`).

- facet_formulas, facet_data :

  Optional explanatory facet covariate formulas and tables with one row
  per element ID.

- quad_points :

  Quadrature points for `MML` (default `31L`).

- mml_integration :

  `"auto"` (default for MML), `"fixed"`, or `"adaptive"`. Automatic
  integration compares two orders, including structural covariance and
  SE stability; it is not a bound on integration error or coverage.

- xtreme :

  Extreme-score adjustment for `JML` (default `0.3` for FACETS
  compatibility).

- warn_connectivity :

  Logical; if `TRUE` (default), emits a
  [`warning()`](https://rdrr.io/r/base/warning.html) before estimation
  if disconnected rating subsets or empty interior categories are
  detected.

- nesting :

  Optional named character vector `c(Child = "Parent")` declaring nested
  facets.

- g_facets :

  Optional facet vector for G-Study (defaults to all workflow facets).
  Supply a subset explicitly if the workflow has more than four facets.

- g_scores :

  Optional character vector of score columns for multivariate G-Study.

- g_facet_roles :

  Named fixed and random roles for the observed-score G-study only. See
  [`mfrm_g_study`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md).
  Fixed levels require complete crossing.

- g_fixed_weights :

  Optional named list of level weights for fixed G-study facets. Each
  vector must name all its levels and sum to one.

- g_weights :

  Optional nonnegative composite weights matching `g_scores`.

- d_study_grid :

  Optional candidate design grid `data.frame`.

- target_g :

  Target generalizability coefficient \\G\\ (default `0.80`).

- target_phi :

  Target dependability index \\\Phi\\ (default `0.80`).

- mnsq_range :

  Acceptable `Infit MnSq` interval for rater screening (default
  `c(0.70, 1.30)`).

- zstd_limit :

  Absolute `ZSTD` screening threshold (default `2.0`).

- fit_method :

  Fit-statistic basis used for rater screening: `"auto"` (default; uses
  posterior-integrated `PostInfitMnSq`/`PostInfitZSTD` matching
  [`TAM::msq.itemfit`](https://rdrr.io/pkg/TAM/man/msq.itemfit.html) for
  `MML`, and point-estimate plug-in `InfitMnSq`/`InfitZSTD` for
  `JML`/`CML`), `"posterior"`, or `"plugin"`. `RealSE` always uses
  plug-in `InfitMnSq`.

- bias_df_method :

  Degrees-of-freedom convention for 2-way pairwise bias screening:
  `"facets"` (FACETS 4.5.3 `RajuSA-Welch` / von Davier 2025) or
  `"classical"`.

- dff_group :

  Optional person-group column name in `data` for DFF screening. Inspect
  person overlap and score frequencies in `summary(wf)$dff_support`,
  group counts in `diagnostics$dff_eligibility` and decisions in
  `summary(wf)$dff_screening`. If no rater qualifies, the workflow warns
  and retains the exclusions without a test table.

- dff_min_obs :

  Minimum ratings per group for each rater. The workflow defaults to
  two. Use ten to match the default of
  [`analyze_dff()`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md).

- dff_focal :

  Optional focal group label passed to
  [`analyze_dff()`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md).

- dff_reference :

  Optional reference group label. Specify both labels when more than two
  groups are present.

- dff_repeated :

  Use `"screen"` to report the usual results or `"withhold"` to suppress
  inference for the comparison if any person has multiple ratings at a
  rater level in the selected groups. See
  [`analyze_dff`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md)
  for limitations.

- dff_p_adjust :

  Adjustment for primary DFF tests, passed to
  [`stats::p.adjust()`](https://rdrr.io/r/stats/p.adjust.html).

- dff_method :

  DFF estimator when `dff_group` is supplied (`"mml_lrt"`, `"cml_lrt"`,
  `"raju_welch"`, `"mh"`, or `"logistic"`).

- cut_scores :

  Optional finite numeric `Fair(M)` cutoffs on the rubric scale. The
  inverse averages expected category scores using each person's retained
  rating weights and step-group mix, with mean facet locations and the
  geometric reference discrimination used by `mfrmr`. `CutLogit` is `NA`
  when mixtures imply different thresholds; `CutLogitMin`/`CutLogitMax`
  give their range.

- bootstrap :

  Number of conditional parametric bootstrap replications (`0L` to
  skip). The calibrated response probabilities provide the draws, and
  each draw is refitted with the same model and estimation settings. The
  table gives the requested and usable refit counts per facet level.
  Bootstrap SEs and percentile intervals require at least two usable
  refits.

- threads :

  Number of C++ worker threads for `bootstrap` (default `1L`).

- gpcm_mml_identification :

  Optional scale identification for GPCM MML. Use
  `"fixed_standard_normal"` when comparing against MML RSM/PCM fits with
  a fixed standard-normal population. `NULL` uses the `mfrmr` default.

## Value

A completed `tidymfrm` object supporting
[`summary()`](https://rdrr.io/r/base/summary.html),
[`plot()`](https://rdrr.io/r/graphics/plot.default.html),
[`predict()`](https://rdrr.io/r/stats/predict.html),
[`coef()`](https://rdrr.io/r/stats/coef.html),
[`vcov()`](https://rdrr.io/r/stats/vcov.html),
[`confint()`](https://rdrr.io/r/stats/confint.html),
[`tidy()`](https://ryuya-dot-com.github.io/mfrmr/reference/tidy.md),
[`glance()`](https://ryuya-dot-com.github.io/mfrmr/reference/glance.md),
[`augment()`](https://ryuya-dot-com.github.io/mfrmr/reference/augment.md),
and
[`render_mfrm_report()`](https://ryuya-dot-com.github.io/mfrmr/reference/render_mfrm_report.md).

## Details

### Starting point and estimator choice

Specify `model = "RSM", method = "JML"` when you want direct numerical
alignment with `FACETS` Tables 4, 6, 7, 13, and 14. Use the function
default `method = "MML"` when you need cohort ability mean and SD
estimation, small-panel stability, `GMFRM` slopes, or `TAM` alignment,
or `method = "CML"` for distribution-free conditional calibration. Run
[`mfrmr_output_guide`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr_output_guide.md)
for an offline lookup of `FACETS` table terms and read the online Get
Started article (`articles/get-started.html`) or
[`vignette("mfrmr-workflow", package = "mfrmr")`](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-workflow.md)
for worked walkthroughs.

### Readiness checks, G-study fallback, and alias

Inspect `glance(wf)$inference_status` (and `summary(wf)$readiness` when
`"review_required"` appears) before interpreting confidence intervals.
If the G-Study design yields unavailable variance components, the
workflow warns, retains the calibration and rating diagnostics, and
stores the reason in `summary(wf)$gtheory_reason`. Supply `g_facets` to
declare a subset for planning when the full design contains more than
four non-person facets. The connectivity summary uses the category
support of the fitted calibration. `tidymfrm()` is an alias for
`mfrm_analysis()`.

## Examples

``` r
ratings <- load_mfrmr_data("example_core")

# 1. FACETS-aligned baseline (RSM + JML)
wf <- mfrm_analysis(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "RSM",
  method = "JML",
  cut_scores = c(2.5, 3.0)
)
glance(wf)[c("n_obs", "n_person", "connected", "converged", "inference_status")]
#> # A tibble: 1 × 5
#>   n_obs n_person connected converged inference_status
#>   <int>    <int> <lgl>     <lgl>     <chr>           
#> 1   768       48 TRUE      TRUE      ready           
tidy(wf, "raters")[c("term", "estimate", "std.error", "fair_m", "infit_mnsq", "flag")]
#> # A tibble: 4 × 6
#>   term  estimate std.error fair_m infit_mnsq flag      
#>   <chr>    <dbl>     <dbl>  <dbl>      <dbl> <chr>     
#> 1 R01     -0.196    0.0973   2.64      1.05  Acceptable
#> 2 R02     -0.329    0.0977   2.73      0.923 Acceptable
#> 3 R03      0.191    0.0972   2.39      0.964 Acceptable
#> 4 R04      0.333    0.0976   2.29      1.04  Acceptable
predict(wf, newdata = data.frame(theta = 0, Rater = "R01", Criterion = "Content"))
#> [1] 2.903336

# 2. Default MML workflow with cohort distribution and Wright map
wf_mml <- mfrm_analysis(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score"
)
plot(wf_mml, type = "wright")
```
