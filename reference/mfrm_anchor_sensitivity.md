# Sensitivity of facet contrasts to individual ability benchmarks

Sensitivity of facet contrasts to individual ability benchmarks

## Usage

``` r
mfrm_anchor_sensitivity(fit, contrasts, facet = "Rater", level = 0.95, tolerance = NULL)
```

## Arguments

- fit:

  An ordinary unpenalized RSM or PCM JML calibration with fixed person
  or script abilities.

- contrasts:

  A named list of zero-sum contrast weights for one facet, as in
  [`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md).

- facet:

  Name of the facet whose locations are compared.

- tolerance:

  Optional practical tolerance in logits. Supply a nonnegative
  half-width or a lower and upper limit containing zero.

- level:

  Confidence level for two-sided model-based Wald intervals.

## Value

A data frame with one row per contrast in the original calibration
(`ReleasedID = NA`), followed by one per contrast after each individual
release. `AnchorTheta` is the released benchmark's original logit value.
`Change` is the estimate minus the original contrast, in logits. An
unavailable estimate makes the corresponding change missing. `Status`
gives the contrast-specific inference decision, and `Detail` records
refit warnings or errors. `RetainedRows` counts ratings before any JML
treatment of free persons with extreme totals.

## Details

The tolerance applies to the signed facet contrast under each
calibration. The Change column is the shift from the baseline contrast.
Each refit uses the same ratings, weights, threshold structure, facet
constraints and estimation controls. Only one ability is freed at a
time. All free parameters, including free thresholds, are re-estimated.
Releasing the last benchmark may leave absolute locations unidentified
while a relative contrast remains estimable. Each interval conditions on
the remaining fixed values. The range over refits measures sensitivity.

## See also

[`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
[`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md),
[`anchor_to_baseline()`](https://ryuya-dot-com.github.io/mfrmr/reference/anchor_to_baseline.md)

## Examples

``` r
d <- load_mfrmr_data("example_core")
a <- data.frame(Facet = "Person", Level = c("P001", "P002"), Anchor = c(-1, 1))
f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
              method = "JML", anchors = a)
w <- list(accuracy_content = c(Accuracy = 1, Content = -1))
mfrm_anchor_sensitivity(f, w, facet = "Criterion")
#>   ReleasedID AnchorTheta RemainingAnchors RetainedRows     Facet
#> 1       <NA>          NA                2          768 Criterion
#> 2       P001          -1                1          768 Criterion
#> 3       P002           1                1          768 Criterion
#>           Contrast  Estimate        SE     Lower     Upper Level   Status
#> 1 accuracy_content 0.6718659 0.1425505 0.3924720 0.9512597  0.95 provided
#> 2 accuracy_content 0.6637709 0.1417190 0.3860067 0.9415350  0.95 provided
#> 3 accuracy_content 0.6637709 0.1417190 0.3860067 0.9415350  0.95 provided
#>         Change Detail          IntervalScope     Interpretation NextCheck Note
#> 1  0.000000000   <NA> Pointwise (unadjusted) Interval available               
#> 2 -0.008094968   <NA> Pointwise (unadjusted) Interval available               
#> 3 -0.008094968   <NA> Pointwise (unadjusted) Interval available               
```
