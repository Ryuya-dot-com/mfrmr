# Extract Direct Calibration Anchor Tables from a Fitted Model

Extracts converged facet element location estimates (and optionally
person estimates) from a baseline
[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
object in the `data.frame(Facet, Level, Anchor)` format used by
[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).
Individual ability rows can be used in ordinary RSM/PCM JML
calibrations.

## Usage

``` r
make_anchor_table(
  fit, facets = NULL, include_person = FALSE, digits = NULL,
  readiness_policy = c("error", "review"))
```

## Arguments

- fit:

  A fitted baseline model object returned by
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).

- facets:

  Optional character vector of non-person facet names to include;
  defaults to all non-person facets.

- include_person:

  Logical; if `TRUE`, also exports finite person ability estimates in
  addition to the selected facets. Use `facets = character()` to export
  only abilities. The facet label is `"Person"`, or the measured ID
  column name if another facet already uses that label.

- digits:

  Optional nonnegative integer rounding precision applied to `Anchor`
  values.

- readiness_policy:

  `"error"` (default; rejects non-converged or non-inference-ready
  calibrations) or `"review"` (exports finite estimates for manual
  inspection).

## Value

A `data.frame` (or `tibble`) with columns `Facet`, `Level`, and
`Anchor`.

## See also

[`anchor_to_baseline`](https://ryuya-dot-com.github.io/mfrmr/reference/anchor_to_baseline.md),
[`detect_anchor_drift`](https://ryuya-dot-com.github.io/mfrmr/reference/detect_anchor_drift.md),
[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)

## Examples

``` r
ratings <- load_mfrmr_data("example_core")
fit_base <- fit_mfrm(ratings, person = "Person", facets = c("Rater", "Criterion"), score = "Score")

anchors <- make_anchor_table(fit_base, facets = "Criterion")
anchors
#> # A tibble: 4 × 3
#>   Facet     Level         Anchor
#>   <chr>     <chr>          <dbl>
#> 1 Criterion Accuracy      0.233 
#> 2 Criterion Content      -0.388 
#> 3 Criterion Language      0.0910
#> 4 Criterion Organization  0.0646
```
