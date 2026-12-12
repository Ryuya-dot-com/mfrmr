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
  response_id = NULL,
  tolerance = NULL,
  reference = NULL,
  digits = 3L,
  leave_one_out = "none",
  endpoint_adjustment = c("fixed", "facets")
)
```

## Arguments

- fit:

  A calibration from
  [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  or the result of
  [`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md).
  Pass diagnostics to include Fit settings, Fit summary and Fit checks
  for all persons and facet levels using the selected limits and basis.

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

- endpoint_adjustment:

  Local endpoint correction for Tables 13 and 14. See
  [`estimate_bias()`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md).
  The default keeps 0.3 weighted points. Use `"facets"` for half the
  smallest active weight in each cell.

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

- tolerance:

  Optional practical tolerance in logits. Supply a nonnegative
  half-width or a lower and upper limit containing zero.

- reference:

  Optional data frame of reported statistics as in
  [`summary()`](https://rdrr.io/r/base/summary.html) for
  [`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md).

- leave_one_out:

  Optional deletion unit as in mfrm_contrasts(). Requires
  criterion_contrasts. The Contrast influence sheet contains one row per
  contrast and eligible omission when such rows exist.

- digits:

  Decimal places for the rounding comparison only. Supplying a reference
  or specifying digits with a calibration also requests the diagnostic
  sheets, using the default diagnostic settings.

## Value

The workbook path, invisibly.

## Details

Table 7 includes persons and non-person facet elements in logits, Fair
averages on the rubric scale, and element inference status and reasons;
non-identified or separated measures and SEs are withheld as blank
cells. Fixed persons and facet levels are marked. Their supplied or
constrained locations have blank SEs. The sheet records the estimator
and person scoring method. Ordinary RSM and PCM JML also show retained,
calibration and fit diagnostic row counts. Tables 13 and 14 identify the
target sign and the effect of a positive shift on expected ratings.
Table 13 includes active row counts, weighted score bounds and totals,
the signed correction, and unused categories in the cell and applicable
calibration ladders. Table 14 lists each source cell status, row count
and weight sum, and the degrees of freedom before truncation. An
unavailable local measure leaves the dependent contrast blank and the
row gives the reason. Both use the local fixed-calibration screen and
the FACETS RajuSA-Welch df convention for pairwise contrasts. The
contrast uses the first context minus the second. Unadjusted and
adjusted probabilities have separate headings. Each table counts
available tests separately for each facet pair. Individual, unadjusted
95% t intervals use the displayed test degrees of freedom regardless of
the confidence level selected for main effects. A single non-person
facet produces empty bias sheets with headers. A blank numeric cell
means unavailable. Infinite estimates appear as signed text.

## Examples

``` r
if (requireNamespace("openxlsx", quietly = TRUE)) {
  fit <- readRDS(system.file("examples", "bias-jml.rds", package = "mfrmr"))$fit
  diag <- diagnose_mfrm(fit, mnsq_range = c(0.50, 1.50))
  path <- export_facets_tables(diag, digits = 2)
  openxlsx::getSheetNames(path)
}
#> [1] "Table 7 - Measures"       "Table 13 - Local bias"   
#> [3] "Table 14 - Pairwise bias" "Fit settings"            
#> [5] "Fit summary"              "Fit checks"              
```
