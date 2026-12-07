# Export FACETS-style element, local bias and pairwise tables

Write one Excel worksheet for each of Tables 7, 13 and 14 from a fitted
mfrmr calibration.
[`mfrmr_output_guide()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr_output_guide.md)
explains the headings and links to the FACETS manual.

## Usage

``` r
export_facets_tables(
  fit,
  file = tempfile(fileext = ".xlsx"),
  format = "xlsx",
  interaction_facets = NULL,
  p_adjust = "holm",
  criterion_contrasts = NULL,
  criterion_facet = "Criterion",
  study_id = NA_character_,
  level = 0.95,
  se_type = "model",
  response_id = NULL
)
```

## Arguments

- fit:

  A calibration from
  [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).

- file:

  Output workbook path. The default creates a temporary file. An
  existing file at the chosen path is replaced on successful export.

- format:

  Workbook format, currently `"xlsx"` (requires **openxlsx**).

- interaction_facets:

  Target and context for the local bias analysis, as in
  [`estimate_bias()`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md).
  By default each distinct non-person facet pair is screened with the
  earlier facet in the fitted order as target.

- p_adjust:

  Multiplicity adjustment from
  [`stats::p.adjust()`](https://rdrr.io/r/stats/p.adjust.html). The
  default is Holm, applied separately to cells and to pairwise contrasts
  within each facet pair.

- criterion_contrasts:

  Optional signed main-effect contrasts as in
  [`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md).

- criterion_facet:

  Facet supplying the main-effect contrasts.

- study_id:

  Optional study identifier.

- level:

  Confidence level for main-effect intervals.

- se_type:

  Covariance basis for main effects.

- response_id:

  Optional performance identifier forwarded to
  [`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md).

## Value

The workbook path, invisibly.

## Details

Table 7 includes persons and non-person facet elements in logits, Fair
averages on the rubric scale, and element inference status and reasons;
non-identified or separated measures and SEs are withheld as blank
cells. The sheet records the estimator and person scoring method. Tables
13 and 14 use the local fixed-calibration screen and the FACETS
RajuSA-Welch df convention for pairwise contrasts. The contrast uses the
first context minus the second. Unadjusted and adjusted probabilities
have separate headings. A single non-person facet produces empty bias
sheets with headers. A blank numeric cell means unavailable. Infinite
estimates appear as signed text.

## Examples

``` r
if (requireNamespace("openxlsx", quietly = TRUE)) {
  fit <- readRDS(system.file("examples", "bias-jml.rds", package = "mfrmr"))$fit
  path <- export_facets_tables(fit, interaction_facets = c("Rater", "Criterion"))
  openxlsx::getSheetNames(path)
}
#> [1] "Table 7 - Measures"       "Table 13 - Local bias"   
#> [3] "Table 14 - Pairwise bias"
```
