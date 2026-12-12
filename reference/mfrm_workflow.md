# Initialize a Pipeable Many-Facet Assessment Workflow

Creates a `tidymfrm` workflow specification and immediately executes a
fast C++ graph connectivity and category-support audit via
[`mfrmr::check_mfrm_connectivity()`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.md).
Pipe into
[`step_mfrm_measure()`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_measure.md),
[`step_mfrm_gtheory()`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_gtheory.md),
[`step_mfrm_diagnose()`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_diagnose.md),
and
[`render_mfrm_report()`](https://ryuya-dot-com.github.io/mfrmr/reference/render_mfrm_report.md),
or run everything in one call with
[`mfrm_analysis()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md).

## Usage

``` r
mfrm_workflow(
  data,
  person,
  facets,
  score,
  rater_facet = NULL,
  occasion = NULL,
  rating_min = NULL,
  rating_max = NULL,
  fit = NULL,
  expected_design = NULL,
  rater_panels = NULL
)
```

## Arguments

- data:

  A `data.frame` of observed ratings.

- person:

  Character string naming the person identifier column.

- facets:

  Character vector of non-person facet column names (e.g.,
  `c("Rater", "Criterion")`).

- score:

  Character string naming the numeric rating column.

- rater_facet:

  Optional character string naming the rater facet; inferred
  automatically if `NULL`.

- occasion:

  Optional character string naming the rating occasion/wave column for
  Markov rater drift modeling.

- rating_min, rating_max:

  Optional integer rubric bounds.

- fit:

  Optional `mfrm_fit` calibration from
  [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
  or its linked result from
  [`anchor_to_baseline`](https://ryuya-dot-com.github.io/mfrmr/reference/anchor_to_baseline.md).
  All supported estimators use the same result schema. Older saved
  calibrations must be refitted from their original data and
  specification. Supply the same rating columns and retained rows in
  their original order. Continue with
  [`step_mfrm_gtheory()`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_gtheory.md)
  or
  [`step_mfrm_diagnose()`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_diagnose.md)
  directly.

- rater_panels:

  Optional named character vector assigning rater IDs to panels for
  effective resistance.

- expected_design:

  Optional score-free roster of planned rating cells. With a roster,
  `summary(wf)$missing_by_level` gives the full breakdown from
  [`describe_mfrm_data`](https://ryuya-dot-com.github.io/mfrmr/reference/describe_mfrm_data.md).
  The report lists levels with assignment gaps.

## Value

A `tidymfrm` workflow object.

## Examples

``` r
utils::data("mfrmr_example_core", package = "mfrmr")
wf0 <- mfrm_workflow(mfrmr_example_core, "Person", c("Rater", "Criterion"), "Score")
wf0$connectivity$connected
#> [1] TRUE
```
