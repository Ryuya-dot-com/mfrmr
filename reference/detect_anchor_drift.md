# Screen Element Parameter Displacement and Anchor Drift Across Waves

Compares common facet element location estimates across two or more
separately calibrated administration waves against a designated
reference wave, flagging elements with large absolute displacement
(`|Drift| > drift_threshold`) or standardized displacement
(`|z| > flag_se_ratio`).

## Usage

``` r
detect_anchor_drift(
  fits, facets = NULL, drift_threshold = 0.5, flag_se_ratio = 2,
  reference = 1L, include_person = FALSE, alignment = c("mean", "median", "none"),
  independent_waves = NULL, unit_factors = NULL)
```

## Arguments

- fits:

  Named or unnamed list of two or more fitted
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  objects representing administration waves.

- facets:

  Optional character vector restricting drift screening to selected
  facets.

- drift_threshold:

  Absolute logit displacement threshold for flagging (default `0.5`).

- flag_se_ratio:

  Standardized `|Drift| / SE` threshold for flagging (default `2`).

- reference:

  Name or integer index of the reference wave in `fits` (default `1L`).

- independent_waves:

  By default, overlapping person IDs withhold inference. Set TRUE only
  when samples were independently drawn (for example when IDs restart in
  each cohort). FALSE requests point comparisons only.

- unit_factors:

  Optional positive multipliers for GMFRM waves. Each multiplier
  expresses one wave unit in reference units. Supply one per fit in fit
  order, or name them by wave. The reference multiplier is 1. For
  example, use `c(first = 1, second = 0.5)` when the second wave's fixed
  location spacings were doubled. Use externally established values.

- alignment:

  Per-facet alignment on the common levels. Use `"mean"` for analytic
  centered contrasts, `"median"` for a robust reference, or `"none"` for
  calibrations on a known common origin.

- include_person:

  Logical; whether to include common persons (default `FALSE`).

## Value

An S3 object of class `"mfrm_anchor_drift"` containing `table`
(per-element `EstRef`, `EstWave`, `Drift`, `SE`, `z`, `pValue`,
`Flagged`, and `Status`) and `reference`.

## Details

For full-predictor GMFRM, distinct common fixed element anchors
determine the multiplier from their spacings within each facet. All such
spacings must agree after rescaling. With the same slope families
normalized to geometric mean one over the same levels, the default
multiplier is one, assuming their average discrimination is stable
across waves. Other GMFRM calibrations require `unit_factors` when the
unit cannot be established this way. For ability-only slopes, the
multiplier applies to persons; facet intercepts already use logit units
and require comparable ability origins. `EstWave` is the original
estimate. The function multiplies it by `UnitFactor` before adding
`Offset` to produce `EstWaveAligned`. Wave covariance is multiplied by
the square of the same factor; intervals and tests condition on the unit
conversion. The default subtracts the mean wave difference over common
levels of each facet. It measures relative drift. A common shift of
every reference element is unidentifiable without an external origin.
With independent calibrations and common-element covariance matrices V1
and V2, the drift covariance is P(V1 + V2)P' where P subtracts the
common mean. The median option recenters 4,096 Gaussian null draws from
V1 + V2 to estimate the null SD and two-sided tail probability. Its
flags use that tail probability at the normal-equivalent cutoff. Use
comparable scales and independent samples for inference. Overlapping
wave samples require cross-wave covariance, which this calculation does
not estimate. For aligned person scores the joint covariance is
unavailable. Fewer than two common elements cannot support an aligned
test. Inspect Alignment, CommonN, Offset and Status along with the raw
and aligned estimates.

## See also

[`anchor_to_baseline`](https://ryuya-dot-com.github.io/mfrmr/reference/anchor_to_baseline.md),
[`fit_mfrm_drift`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_drift.md)

## Examples

``` r
ratings <- load_mfrmr_data("example_core")
f1 <- fit_mfrm(subset(ratings, Group == "A"), "Person", c("Rater", "Criterion"), "Score")
f2 <- fit_mfrm(subset(ratings, Group == "B"), "Person", c("Rater", "Criterion"), "Score")

drift_chk <- detect_anchor_drift(list(Wave1 = f1, Wave2 = f2), facets = "Rater")
drift_chk$table
#>     Reference  Wave Facet Level      EstRef    EstWave Alignment CommonN
#> R01     Wave1 Wave2 Rater   R01 -0.12911829 -0.2348094      mean       4
#> R02     Wave1 Wave2 Rater   R02 -0.22372787 -0.3856466      mean       4
#> R03     Wave1 Wave2 Rater   R03  0.09394098  0.2574805      mean       4
#> R04     Wave1 Wave2 Rater   R04  0.25890519  0.3629755      mean       4
#>     UnitFactor        Offset EstWaveAligned      Drift        SE          z
#> R01          1 -6.938894e-18     -0.2348094 -0.1056911 0.1644692 -0.6426193
#> R02          1 -6.938894e-18     -0.3856466 -0.1619187 0.1666386 -0.9716755
#> R03          1 -6.938894e-18      0.2574805  0.1635395 0.1649528  0.9914320
#> R04          1 -6.938894e-18      0.3629755  0.1040703 0.1669081  0.6235187
#>        pValue Flagged                 Status
#> R01 0.5204712   FALSE independent_waves_mean
#> R02 0.3312120   FALSE independent_waves_mean
#> R03 0.3214747   FALSE independent_waves_mean
#> R04 0.5329437   FALSE independent_waves_mean
```
