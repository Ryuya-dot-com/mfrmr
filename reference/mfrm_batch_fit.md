# Multi-Threaded C++ Batch MFRM Estimator for Monte Carlo and Bootstrap Studies

Executes tens to thousands of Many-Facet model calibrations, person
scorings, and fit diagnostics in parallel across native C++
`std::thread` workers without R interpreter or garbage-collection
contention. Accepts either a shared template `data.frame` paired with a
replicated `score_matrix` (`nrow(data) x R`) or a list of heterogeneous
rating `data.frame`s.

## Usage

``` r
mfrm_batch_fit(
  data, person, facets, score = "score", score_matrix = NULL,
  model = c("RSM", "PCM", "GPCM"),
  method = c("MML", "JML", "JML_jeffreys", "CML"),
  step_facet = NULL, slope_facet = NULL, slope_reference = NULL,
  slope_type = c("full_predictor", "ability_only"),
  gpcm_mml_identification = c("free_population",
    "fixed_standard_normal", "unconstrained_slopes"),
  gpcm_scale_unit = c("auto", "constraints"),
  person_score = c("auto", "EAP", "WLE"),
  rating_min = NULL, rating_max = NULL, anchors = NULL,
  group_anchors = NULL, dummy_facets = NULL,
  population_formula = NULL, person_data = NULL, step_constraints = NULL,
  category_support = NULL, facet_formulas = NULL, facet_data = NULL,
  slope_prior_sd = NULL, quad_points = 31L,
  mml_integration = c("auto", "fixed", "adaptive"), xtreme = 0,
  whexact = FALSE, bias_facets = NULL, maxit = 400L, reltol = 1e-9,
  threads = 1L, return_fits = TRUE, weight = NULL,
  noncenter_facet = "Person", positive_facets = NULL,
  centering_scope = c("auto", "remainder", "facet"), person_id = NULL,
  population_sd = NULL, facet_interactions = NULL,
  facet_shrinkage = c("none", "empirical_bayes", "laplace"),
  facet_prior_sd = NULL, on_unmatched_anchor = "error", repeated_ratings = "review",
  missing_codes = NULL)
```

## Arguments

- data:

  A template `data.frame` (when `score_matrix` is supplied) or a list of
  `data.frame`s of observed ratings.

- person:

  Character string naming the person identifier column.

- facets:

  Character vector of non-person facet column names.

- score:

  Character string naming the numeric rating column.

- score_matrix:

  Optional integer/numeric matrix (`nrow(data) x R`) of replicated
  scores. Missing scores are omitted per column. Unless supplied
  explicitly, the common rubric spans retained ratings across columns
  and declared category support.

- missing_codes:

  Missing-code policy as in
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
  applied before row selection in each replicate.

- model:

  `"GMFRM"` is accepted as an alias for `"GPCM"`; fitted objects retain
  the code `"GPCM"`. Measurement model family (`"RSM"`, `"PCM"`, or
  `"GPCM"`).

- method:

  Estimation method (`"MML"`, `"JML"`, `"JML_jeffreys"`, or `"CML"`).

- step_facet:

  Facet owning thresholds when `model` is `"PCM"` or `"GPCM"`.

- slope_facet:

  Facet(s) owning discrimination slopes when `model = "GPCM"`.

- slope_reference:

  Reference slope facet constrained to geometric mean 1 in 2-family
  `GPCM`.

- slope_type:

  GPCM parameterization: `"full_predictor"` or `"ability_only"`.

- gpcm_mml_identification:

  Scale identification rule for GPCM MML estimation.

- gpcm_scale_unit:

  How distinct anchors interact with the GPCM scale constraints; see
  `spec` in
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).

- person_score:

  Primary person ability estimator (`"auto"`, `"EAP"`, or `"WLE"`).

- rating_min:

  Minimum integer rubric score.

- rating_max:

  Maximum integer rubric score.

- on_unmatched_anchor:

  An unobserved anchor level raises an error. Use `"warn"` to continue
  with an explicit warning and inference review.

- repeated_ratings:

  Use `"review"` to flag repeated person-facet assignments or
  `"independent"` for known independent repeat occasions.

- anchors:

  Ordinary RSM/PCM JML accepts person and script benchmarks as in
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).
  Optional element anchor table.

- group_anchors:

  Optional group-mean anchor table.

- dummy_facets:

  Optional dummy facets fixed at 0.

- population_formula:

  Optional latent-regression formula for `MML`.

- person_data:

  Optional person covariate `data.frame` (or list of `data.frame`s).

- step_constraints:

  Optional step-constraint declarations.

- category_support:

  Optional per-level category support bounds.

- facet_formulas:

  Optional explanatory facet covariate formulas.

- facet_data:

  Optional covariate tables for explanatory facets.

- slope_prior_sd:

  Optional log-normal prior SD regularizing GPCM log-slopes.

- quad_points:

  Integer number of quadrature points, at least five, for `MML` (default
  `31L`).

- mml_integration:

  Integration mode: `"auto"` (MML default), `"fixed"`, or `"adaptive"`.
  See
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  for the automatic refinement limits and tolerances.

- xtreme:

  Extreme-score adjustment for `JML` (default `0`).

- whexact:

  Logical flag for exact Wilson-Hilferty `ZSTD` (default `FALSE`).

- bias_facets:

  Optional target and context facet names for local bias. Each returned
  fit identifies both elements, the target direction and the individual
  t interval.

- maxit:

  Maximum optimization iterations (default `400L`).

- reltol:

  Relative convergence tolerance (default `1e-9`).

- threads:

  Number of C++ worker threads (default `1L`). When the CRAN check
  environment variable `_R_CHECK_LIMIT_CORES_` is enabled, requests are
  capped at two workers.

- return_fits:

  Logical; if `TRUE`, returns the list of `mfrm_fit` objects; if
  `FALSE`, returns a compact per-replication summary `data.frame`.

- weight:

  Optional column name of nonnegative observation weights.

- noncenter_facet:

  Facet left uncentered to set the scale origin (default `"Person"`).

- positive_facets:

  Optional character vector of facets oriented positively (`Sign = +1`).

- centering_scope:

  Under `"auto"`, applied anchors set the origin of their facet.
  Explicit `"remainder"` centers the unanchored elements and `"facet"`
  centers the entire partially anchored facet. See
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).

- person_id:

  Optional person identifier column name in `person_data`.

- population_sd:

  Optional positive SD for a fixed zero-mean RSM/PCM MML population when
  no formula is supplied. With a formula, the SD stays fixed and
  identifiable mean coefficients are estimated. Fixing the SD emits one
  `mfrm_fixed_population_warning` per distinct assumption in the batch.
  With `return_fits = FALSE`, the compact result carries
  replicate-specific assumptions in
  `population_assumptions_by_replicate` when retained anchors differ, or
  the shared assumption in its `"fixed_population"` attribute. With
  centered facets, the default estimates the common population mean and
  SD. See
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).

- facet_interactions:

  Optional list of length-2 character vectors declaring joint
  zero-margin 2-way facet interactions.

- facet_shrinkage:

  Facet regularization mode: `"none"` (default), `"empirical_bayes"`, or
  `"laplace"`.

- facet_prior_sd:

  Optional prior SD for `facet_shrinkage`.

## Value

A list of `mfrm_fit` objects (when `return_fits = TRUE`) or a
`data.frame` of replication convergence, iteration counts,
log-likelihoods, and any per-replicate `Error` messages (when
`return_fits = FALSE`), with elapsed time on the full list.
Replicate-level solver or likelihood-boundary failures do not abort
successful replicates; their indices and messages are recorded in
`attr(result, "errors")`. The compact frame includes `RetainedRows`,
`OmittedRows`, `RepeatedRows` and an attribute `"row_events"` containing
one field-level event table per replicate.

## Details

The same rubric and anchor checks apply as in
[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).
CML requires unit observation weights on retained ratings and rejects
Laplace facet regularization. Nonfinite conditional likelihood solutions
are marked unavailable for inference. The compact output retains the
readiness status. For unpenalized GMFRM JML, the batch warns once for
each distinct joint information or convergence issue. Set
`return_fits = TRUE` to inspect each replicate with
[`summary()`](https://rdrr.io/r/base/summary.html) and
[`tidy()`](https://ryuya-dot-com.github.io/mfrmr/reference/tidy.md).
Empirical Bayes shrinkage uses the final calibration after quadrature
refinement.

## See also

[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)

## Examples

``` r
ratings <- load_mfrmr_data("example_core")
fit <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score", method = "CML")

# Simulate 4 parametric bootstrap replications from fitted category probabilities
probs <- fitted(fit, type = "probs")
cats <- as.integer(colnames(probs))
set.seed(123)
sim_mat <- replicate(4L, vapply(seq_len(nrow(probs)), function(i) {
  sample(cats, 1L, prob = probs[i, ])
}, integer(1)))

mfrm_batch_fit(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  score_matrix = sim_mat,
  method = "CML",
  rating_min = 1,
  rating_max = 4,
  threads = 1L,
  return_fits = FALSE
)
#>   Replicate RetainedRows OmittedRows RepeatedRows Converged Iterations
#> 1         1          768           0            0      TRUE          6
#> 2         2          768           0            0      TRUE          6
#> 3         3          768           0            0      TRUE          6
#> 4         4          768           0            0      TRUE          6
#>      LogLik   MaxAbsGrad InferenceReady QuadratureStatus Error
#> 1 -703.4531 3.044204e-12           TRUE      not_checked  <NA>
#> 2 -699.7191 1.486108e-10           TRUE      not_checked  <NA>
#> 3 -727.5640 1.455769e-11           TRUE      not_checked  <NA>
#> 4 -697.1468 2.736700e-12           TRUE      not_checked  <NA>
```
