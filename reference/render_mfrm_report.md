# Render Reproducible APA-Style & Individual Rater Feedback Reports

Generates a structured Markdown, standalone HTML, or Word (`docx`)
report synthesizing multi-facet connectivity, Many-Facet Rasch and
Generalized Partial Credit Measurement (`RSM`/`PCM`/`GPCM` and optional
Markov rater drift), observed-score Generalizability and Decision
Studies (`G-Study`/`D-Study`), rater diagnostics (`Fair(M)`, `ModelSE`
vs `RealSE`, `Infit`/`Outfit`), optional `RajuSA-Welch` pairwise bias,
DFF, and cut-score sensitivity tables, and individual rater calibration
feedback cards. The opening summary shows calibration readiness, D-Study
plans at equal rating counts and the availability of rater screening. In
the unexpected ratings table, `InputRow` is the one-based row of the
supplied data frame.

Scoring batches report WLE, conditional SE, status, rating row events
and a reproducibility manifest. Requested cut points and score
sensitivity by omitted level are included. For these reports, supply
format, file, title or digits. Workflow reports include the calibration
manifest when the fit recorded one.

## Usage

``` r
render_mfrm_report(
  x,
  format = c("markdown", "html", "docx"),
  file = NULL,
  title = "Many-Facet Measurement, Generalizability, and Rater Audit Report",
  include_rater_cards = TRUE,
  max_unexpected = 10L,
  digits = 3L,
  rater = NULL,
  criterion_facet = NULL,
  reference_plan = NULL,
  fair_level = 0.95,
  se_type = NULL,
  conf.level = 0.95,
  facet_contrasts = NULL,
  contrast_facet = NULL,
  response_id = NULL,
  contrast_se_type = NULL,
  tolerance = NULL
)
```

## Arguments

- x:

  A workflow from
  [`mfrm_analysis()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md)
  or
  [`mfrm_workflow()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_workflow.md),
  or a fixed-calibration scoring batch from
  [`score_mfrm_bundle()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md).

- format:

  Output format: `"markdown"` (default), `"html"`, or `"docx"` (requires
  optional `officer` package in `Suggests`).

- file:

  Optional file path (use `tempfile(tmpdir = tempdir(), ...)` in
  examples and tests). Required when `format = "docx"`.

- title:

  Report heading string.

- include_rater_cards:

  Logical; if `TRUE` (default), appends individual actionable
  calibration feedback cards for each rater.

- max_unexpected:

  Maximum number of unexpected rating rows (`|StdResidual| >= 2`) to
  list (default `10L`).

- rater:

  Optional rater ID. Produce a focused feedback report for this rater.

- tolerance:

  Optional practical tolerance in logits. Supply a nonnegative
  half-width or a lower and upper limit containing zero.

- facet_contrasts:

  Optional named list of signed contrasts for the assessment report.

- contrast_facet:

  Facet for these contrasts. Defaults to the workflow rater facet.

- response_id:

  Optional performance identifier for direct overlap in
  [`mfrm_contrasts`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md).

- criterion_facet:

  Optional non-rater facet identifying criteria for within-criterion
  residual/expected-score correlations and matched residual
  associations. These descriptive correlations do not by themselves
  diagnose central tendency or halo. The residual-correlation null
  baseline depends on the fitted model and rating design; neither zero
  nor a fixed negative correction is a calibrated cutoff.

- reference_plan:

  Optional common rating plan for original-scale person Fair Average
  intervals in the assessment report. See
  [`fair_average_table`](https://ryuya-dot-com.github.io/mfrmr/reference/fair_average_table.md).

- se_type:

  Optional calibration interval tables using model, real or sandwich SE.
  Real SE covers facets. Model and MML sandwich SE also cover steps and
  slopes. A focused report shows the requested rater's location
  interval.

- contrast_se_type:

  Optional covariance basis (`"model"` or `"sandwich"`) for
  `facet_contrasts`. Defaults to `"sandwich"` when
  `se_type = "sandwich"`, and `"model"` otherwise (including when
  `se_type = "real"` is selected for individual elements).

- conf.level:

  Confidence level for these parameter intervals. Supplying a level
  alone selects model SE. Omit both arguments for the usual report.

- fair_level:

  Level of the conditional normal approximation for common-plan scores.

- digits:

  Rounding digits for formatted numeric tables (default `3L`).

## Value

Character string containing the formatted Markdown/HTML report, or the
output `.docx` file path (invisibly when `file` is supplied).

## Details

The assessment report includes estimator and scoring settings, agreement
and its conditional model expectation, reliability and homogeneity
screens, anchor displacement, observed design connectivity and available
multivariate G-Study results. The homogeneity test uses diagonal ModelSE
variances and is a screen. Group displacement is a conditional one-step
common location shift with other measures fixed. The method notes
describe the assumptions for each result.
`summary(wf, reference_plan = ..., fair_level = ...)` exposes the
metadata and these tables for programmatic use.

With a planned roster, the assignment gap table separates cells without
matching input rows from those with only unusable ratings. The
denominator is the number of planned cells for that level. Each facet
summarizes the same assignments. The rater table uses unweighted score
SDs and counts endpoints against the applicable rubric limits for each
rating.

A focused rater report describes severity rank in a connected panel,
rubric scores, fit, compression of scores toward the middle, matched
criterion residual correlations and the largest unexpected ratings. The
last two statistics use the matched contexts stated by the report.
Residual correlations are withheld when the corresponding observed
scores do not vary. Review the source rating records before interpreting
a screening result.

## Examples

``` r
# Saved JML calibration of example_core; see fit_mfrm() for estimation.
saved <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))
ratings <- load_mfrmr_data(saved$dataset)
wf <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score",
                    fit = saved$fit) |>
  step_mfrm_diagnose()
md <- render_mfrm_report(wf, format = "markdown")
tmp_html <- tempfile(tmpdir = tempdir(), fileext = ".html")
render_mfrm_report(wf, format = "html", file = tmp_html)
unlink(tmp_html)
```
