# Freeze a calibration and score a new cohort

Save a versioned calibration with
[`saveRDS()`](https://rdrr.io/r/base/readRDS.html), then use it to score
people assessed on the same rubric by calibrated facet levels. Each
score report identifies its calibration and incoming ratings by SHA-256.

## Usage

``` r
mfrm_calibration_bundle(fit, version)

score_mfrm_bundle(bundle, newdata, leave_one_out = NULL, cut_scores = NULL)
# S3 method for class 'mfrm_calibration_bundle'
predict(object, newdata, type = "wle", ...)
```

## Arguments

- object:

  A calibration bundle.

- type:

  Scoring method. The bundle supports `"wle"`.

- ...:

  Additional arguments are rejected.

- fit:

  A single calibration from
  [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  with fit-time provenance.

- version:

  A nonempty character label identifying this calibration, for example
  `"writing-2026-v1"`. Use a new label when recalibrating.

- bundle:

  A calibration bundle returned by `mfrm_calibration_bundle()`.

- newdata:

  Nonempty long-format data frame with the original person, facet, score
  and any designated weight column.

- leave_one_out:

  Optional name of a calibrated facet, such as `"Item"` or `"Rater"`.
  Omit each observed level in turn and rescore affected people.

- cut_scores:

  Optional strictly increasing finite WLE cut points in logits. Category
  1 is below the first cut. Equality enters the higher category.

## Value

`predict(bundle, newdata)` returns the score table from
`score_mfrm_bundle()`. `mfrm_calibration_bundle()` returns a list with a
format version, calibration label, SHA-256, specification, actual solver
controls, manifest and scoring parameters. `score_mfrm_bundle()` checks
bundle integrity and returns `scores` (Person, Estimate, SE and Status),
`manifest` (a named character vector) and `row_events` keyed to
one-based incoming row numbers. With `cut_scores`, `scores$Category`
uses unrounded converged estimates. With `leave_one_out`, `influence`
compares each exposed person's WLE and conditional SE before and after
removing all retained rows for a level. `Change` is the reduced estimate
minus the original. When cuts are supplied, `DecisionChanged` compares
ordered categories. If either score is unavailable the comparison is
missing. `influence_summary` counts affected, comparable and unavailable
people by omitted level. Absolute changes and movement counts use
comparable pairs. A person can contribute to multiple levels. These are
sensitivity checks with the original calibration held fixed. A change
alone does not establish a scoring error or justify exclusion. Pass this
result to
[`render_mfrm_report()`](https://ryuya-dot-com.github.io/mfrmr/reference/render_mfrm_report.md)
for Markdown, HTML or Word.

## Details

For two-facet steps, the bundle stores the mapping of observed pairs.
Fixed scoring requires an observed pair on every retained row.

The bundle contains the specification, frozen facet and interaction
locations, slopes, cumulative steps and category bounds. Original
calibration ratings and fitted person scores are omitted. Use the
captured readiness status when deciding whether to adopt the
calibration. Fits saved before provenance was recorded and fits returned
by the simulation batch runner require a fresh
[`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
call to create a bundle.

Input fingerprints cover the model columns in role order, with rows in
input order. They preserve storage type, factor levels and missing
values, use UTF-8 for character values, and ignore data-frame row names
and unrelated columns. Retained fingerprints use normalized identifier
labels, integer categories represented as doubles, and numerical
observation weights. Hashes use SHA-256 on R version-2 serialized
objects with the serialization header skipped. The specification records
the resolved fitting arguments. Actual solver controls and any fitted
covariate designs have separate fingerprints so that a data change can
be traced to its source.

Scoring applies the calibration's missing-code, identifier and weight
rules. Each retained row must have known facet levels and a valid
category for its step group. Scores and SEs use Warm's weighted
likelihood with calibration fixed. SEs condition on the saved parameter
values. Structural separation and non-identification states are stored
in the bundle; persons whose incoming ratings cannot be placed on a
finite identified common scale receive missing measures and SEs with the
withholding reason in `Status`. Identified persons with no usable rows
receive missing measures and status `no_usable_ratings`. The score
fingerprint uses unrounded estimates, SEs and status. Software or
platform differences can change floating-point results slightly.

## Examples

``` r
ratings <- load_mfrmr_data("example_core")
incoming <- ratings$Person %in% c("P001", "P002")
fit <- fit_mfrm(ratings[!incoming, ], "Person", c("Rater", "Criterion"), "Score")
bundle <- mfrm_calibration_bundle(fit, "writing-v1")
path <- tempfile(fileext = ".rds")
saveRDS(bundle, path)
batch <- score_mfrm_bundle(readRDS(path), ratings[incoming, ])
batch$scores
#>   Person  Estimate        SE    Status
#> 1   P001 0.6424503 0.3167672 converged
#> 2   P002 1.5619559 0.3797722 converged
review <- score_mfrm_bundle(bundle, ratings[incoming, ], leave_one_out = "Rater", cut_scores = 0)
review$influence_summary
#>   Facet Level Affected Comparable Unavailable MeanAbsChange MaxAbsChange Higher
#> 1 Rater   R01        2          2           0     0.3184492    0.4112700      0
#> 2 Rater   R02        2          2           0     0.1926981    0.3392994      0
#> 3 Rater   R03        2          2           0     0.2432890    0.3595499      0
#> 4 Rater   R04        2          2           0     0.3041512    0.3411630      0
#>   Lower Changed
#> 1     0       0
#> 2     0       0
#> 3     0       0
#> 4     0       0
render_mfrm_report(review)
#> [1] "# Fixed-calibration scoring report\n\n- 32 of 32 incoming ratings contributed to WLE scoring. SEs condition on calibration `writing-v1`.\n- WLE cuts in logits (use unrounded scores, equality enters the higher category): 0.\n- Omit each level of `Rater` in turn, holding calibration fixed. Counts include only affected people. Review changes and unavailable comparisons before acting.\n\n## Person scores (logits)\n\n| Person | Estimate | SE | Status | Category |\n| --- | --- | --- | --- | --- |\n| P001 | 0.642 | 0.317 | converged | 2 |\n| P002 | 1.562 | 0.380 | converged | 2 |\n\n## Score sensitivity by omitted level\n\n| Facet | Level | Affected | Comparable | Unavailable | MeanAbsChange | MaxAbsChange | Higher | Lower | Changed |\n| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |\n| Rater | R01 | 2 | 2 | 0 | 0.318 | 0.411 | 0 | 0 | 0 |\n| Rater | R02 | 2 | 2 | 0 | 0.193 | 0.339 | 0 | 0 | 0 |\n| Rater | R03 | 2 | 2 | 0 | 0.243 | 0.360 | 0 | 0 | 0 |\n| Rater | R04 | 2 | 2 | 0 | 0.304 | 0.341 | 0 | 0 | 0 |\n\n## Reproducibility manifest\n\n| Field | Value |\n| --- | --- |\n| bundle_version | writing-v1 |\n| bundle_sha256 | 953c08e2d48486cc91d939e54a854ac4e6ad8312ff89399d40c8f3af6d3ebaf0 |\n| calibration_mfrmr | 0.4.5 |\n| calibration_R | 4.6.2 |\n| model | RSM |\n| estimator | MML |\n| calibration_person_score | EAP |\n| calibration_readiness | ready |\n| optimizer_maxit | 400 |\n| optimizer_reltol | 1e-09 |\n| integration | auto |\n| final_quad_points | 127 |\n| population | estimated |\n| calibration_input_rows | 736 |\n| calibration_retained_rows | 736 |\n| specification_sha256 | ab6eae8e6dbdae917bd1c2e2f17431307c3e49518af4d69bfa3687030dcc1bb4 |\n| actual_control_sha256 | 8e3460dfb17a5e841fd287c2cbaaf5e42a8911a1183c897a9bbfebb0c810dc41 |\n| calibration_input_sha256 | a0475229fa6ee73f0b80c2e015cd530be4190c2f4c89def6dbb622771f407ae4 |\n| calibration_retained_sha256 | 8ec3930843da5922cbd1c62cdb5a665dfd51ba3fc6189c8f20a435aefda19e01 |\n| parameters_sha256 | e6a605e38bf9b5cfda4727c02bf644d683db1b441e5bdb53098c0d283bf15fa5 |\n| scoring_mfrmr | 0.4.5 |\n| scoring_R | 4.6.2 |\n| scoring_method | WLE |\n| scoring_SE | Conditional on fixed calibration |\n| scoring_input_rows | 32 |\n| scoring_retained_rows | 32 |\n| scoring_input_sha256 | d266ed212765a072c54cb3c185e12b9d29417b2e58ad20dd4035549e4d259788 |\n| scoring_retained_sha256 | d37e0c83b85abf4e8da5cece1be38261a268b064fe6e1ea43c424f579715dfce |\n| scores_sha256 | d85db9ba5f473e64a2ac4277e160279fe2415ff60f80c5efd8e172dfc66738dc |\n| decision_sha256 | 23efbeaa5a5ae5ef8fec2ad6d9ab1fc29eaaf8a61c8ef3a5c173fd5d3dad94b3 |"
unlink(path)
```
