# Link and Calibrate New Ratings Against Baseline Facet Anchors

Extracts element anchors from a baseline calibration (`baseline_fit`),
calibrates a new rating cohort (`new_data`) on the baseline logit scale,
and optionally compares benchmark elements to estimates linked through
declared stable reference anchors.

## Usage

``` r
anchor_to_baseline(
  new_data, baseline_fit, person, facets, score, anchor_facets = NULL,
  include_person = FALSE, weight = NULL, model = NULL, method = NULL,
  anchor_policy = "warn", mml_integration = NULL, centering_scope = NULL,
  ..., drift_reference = NULL)
```

## Arguments

- new_data:

  A `data.frame` of observed ratings from the new administration or
  wave.

- baseline_fit:

  A fitted baseline model object from
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).

- person:

  Character string naming the person identifier column in `new_data`.

- facets:

  Character vector naming non-person facet columns in `new_data`.

- score:

  Character string naming the numeric score column in `new_data`.

- anchor_facets:

  Optional subset of `facets` to anchor to `baseline_fit` (defaults to
  all common non-person facets). Facet sign orientation
  (`positive_facets`) is inherited automatically from `baseline_fit` for
  common facets; conflicting explicit sign overrides are rejected.

- include_person:

  If `TRUE`, also fix matching person or script abilities to their
  finite baseline estimates using ordinary RSM/PCM JML. Use
  `anchor_facets = character()` to use ability benchmarks alone.
  Intervals condition on the supplied baseline values.

- weight:

  Optional observation weight column name in `new_data`.

- model:

  Optional model family override; defaults to `baseline_fit`'s model.

- method:

  Optional estimation method override; defaults to `baseline_fit`'s
  method.

- anchor_policy:

  Policy for anchors absent from `new_data` (`"warn"`, `"error"`, or
  `"silent"`).

- mml_integration:

  Optional MML quadrature mode override.

- centering_scope:

  Optional centering scope. The default `"auto"` uses applied anchors to
  set the origin on each anchored facet. See
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  for the explicit `"remainder"` and `"facet"` constraints.

- drift_reference:

  Optional data frame of stable baseline anchor IDs with columns `Facet`
  and `Level`, for the unified engine. Reference elements set the origin
  for non-reference elements in the same facet.

- ...:

  Additional arguments forwarded to
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).

## Value

An S3 object of class `"mfrm_anchored_fit"` containing `fit` (new cohort
calibrated on the baseline scale), `diagnostics`, `baseline_anchors`,
and `drift` (element-by-element change on the linked scale). For Rasch
MML, the linked fit inherits a fixed baseline SD and its mean
specification when neither population option is supplied. Supply person
covariates for the new cohort when the inherited formula requires them.
With the same model and two-facet steps, the fit inherits the baseline
step formula and any location interaction unless explicitly overridden.
It re-estimates steps for the new ratings. Use
[`mfrm_calibration_bundle`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md)
to freeze the full calibration for scoring. Drift reference comparisons
are unavailable for two-facet steps. For a GMFRM baseline, slope
placement, slope facets, and the reference facet are inherited
independently. Repeating the same slope facets retains the baseline
placement and reference. When changing the families, a baseline
reference still present among multiple families remains the reference.
For the same response model and step owner, common levels retain their
baseline category bounds. New levels use the global bounds. Pass
`category_support` to supply the replacement rubric for the new wave.
For unified fits without an independent reference, `Drift` and `Flag`
are unavailable. In supported additive RSM/PCM fits, the comparison is
conditional on the supplied baseline reference and uses the new-fit
standard error. It is distinct from the local conditional displacement
reported for a fixed element or group in a single fitted calibration.
Supports [`summary()`](https://rdrr.io/r/base/summary.html).

## See also

[`make_anchor_table`](https://ryuya-dot-com.github.io/mfrmr/reference/make_anchor_table.md),
[`detect_anchor_drift`](https://ryuya-dot-com.github.io/mfrmr/reference/detect_anchor_drift.md),
[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)

## Examples

``` r
ratings <- load_mfrmr_data("example_core")
wave1 <- subset(ratings, Group == "A")
wave2 <- subset(ratings, Group == "B")

base_fit <- fit_mfrm(wave1, person = "Person", facets = c("Rater", "Criterion"), score = "Score")
linked <- anchor_to_baseline(
  wave2,
  baseline_fit = base_fit,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  anchor_facets = "Criterion"
)
linked$drift
#>       Facet        Level   Baseline NewFree SE_New Drift SE_Diff Drift_SE_Ratio
#> 1 Criterion     Accuracy  0.2061372      NA     NA    NA      NA             NA
#> 2 Criterion      Content -0.4908097      NA     NA    NA      NA             NA
#> 3 Criterion     Language  0.1332069      NA     NA    NA      NA             NA
#> 4 Criterion Organization  0.1514656      NA     NA    NA      NA             NA
#>   Flag                         Status
#> 1   NA independent_reference_required
#> 2   NA independent_reference_required
#> 3   NA independent_reference_required
#> 4   NA independent_reference_required
```
