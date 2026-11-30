# Compute Reference-Standardized Fair(M) and Zero-Reference Fair(Z) Expected Scores

Translates latent logit parameter estimates for persons and non-person
facets back onto the original rubric score scale by computing
model-expected average ratings against a cohort-mean reference context
(`FairM`) and a zero-logit reference context (`FairZ`), alongside raw
observed averages (`ObsAvg`).

## Usage

``` r
fair_average_table(fit, diagnostics = NULL, facets = NULL, umean = 0,
  uscale = 1, fair_se = FALSE, ci_level = 0.95, reference_plan = NULL)
```

## Arguments

- fit:

  A fitted model object returned by
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).

- diagnostics:

  Optional precomputed
  [`diagnose_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md)
  object from the same calibration.

- facets:

  Optional character vector filtering which facets (including
  `"Person"`) to return.

- umean:

  Finite additive origin shift applied to reported logit measures
  `umean + uscale * Estimate` (default `0`).

- uscale:

  Finite strictly positive multiplicative scale factor applied to
  reported logit measures and `SE` (default `1`).

- fair_se:

  Logical; request uncertainty. Supply a common `reference_plan`.

- ci_level:

  Confidence level in `(0, 1)` when intervals are requested (default
  `0.95`).

- reference_plan:

  Optional common rating plan `data.frame` containing exactly all fitted
  base facet columns plus optional `Weight`. Levels must be known, cells
  unique and weights finite and strictly positive. Weights are
  normalized to sum to one.

## Value

An S3 object of class `"mfrm_fair_average"` containing `stacked`
(combined `data.frame` with `Facet`, `Level`, `ObsCount`, `ObsAvg`,
`ExpAvg`, `FairM`, `FairZ`, `Measure`, and `SE`) and `raw_by_facet`
(named list of per-facet `data.frame`s). When a plan is supplied, also
returns `reference_plan` with `NormalizedWeight`, and `reference_scores`
with one person per row.

## Details

Printing shows the common-plan `reference_scores`, including conditional
intervals when requested, before the observed-design Fair(M) tables.
Observed-design Fair(M) uses finite facet-level means, an
observation-weighted geometric reference discrimination for GMFRM, and
each person's weighted step-group mix. A geometric-mean-one
identification constraint is not itself a reference-panel definition.
Use an explicit `reference_plan` to compare people or models against the
same specified rating plan.

`confint(x, level = 0.95)` returns these conditional person-score
intervals for a fair-average table with a reference plan. These
intervals hold calibration parameters fixed; they do not propagate
estimated-anchor or calibration uncertainty. Legacy refit-bootstrap and
joint-delta arguments are not supported by this method.

For the unified engine, `reference_scores$Estimate` is the weighted mean
model-expected rating under the same supplied plan for every person,
conditional on that person's primary ability estimate. It is on the
original rubric scale (`Units = "original_score"`). The plan preserves
the fitted locations, steps, interactions and slopes; its scores can
therefore differ from FairM/FairZ. An EAP plug-in score is not the
posterior mean of the transformed score. With `fair_se = TRUE`, the
unified engine transforms the endpoints of a normal interval for the
primary person measure under the supplied plan. For EAP these are
conditional normal posterior approximations. Calibration and plan
weights are held fixed. The point estimate remains a plug-in expected
score. Unavailable bounds remain `NA` with an uncertainty status. The
`SE` column in the facet table stays on the latent measure scale.

## See also

[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
[`diagnose_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md)

## Examples

``` r
# Compare raw observed averages (ObsAvg) against rater-adjusted Fair(M) on incomplete panels
ratings <- load_mfrmr_data("example_operational")
fit <- fit_mfrm(ratings, person = "Person", facets = c("Rater", "Criterion"), score = "Score")

fair <- fair_average_table(fit, facets = c("Person", "Rater"))
head(fair$raw_by_facet$Person, 5)
#>    Facet Level ObsCount   ObsAvg   ExpAvg    FairM    FairZ    Measure
#> 1 Person  P001        5 3.000000 2.914255 2.617855 2.617855  0.1874298
#> 2 Person  P002        6 3.333333 3.196490 2.876839 2.876839  0.5350002
#> 3 Person  P003        6 2.833333 2.809014 2.444499 2.444499 -0.0415184
#> 4 Person  P004        6 3.000000 2.940188 2.583993 2.583993  0.1427692
#> 5 Person  P005        6 2.666667 2.676863 2.310316 2.310316 -0.2215300
#>          SE
#> 1 0.4608246
#> 2 0.4552081
#> 3 0.4263194
#> 4 0.4327309
#> 5 0.4226740
fair$raw_by_facet$Rater
#>   Facet Level ObsCount   ObsAvg   ExpAvg    FairM    FairZ    Measure        SE
#> 1 Rater   R01       47 2.765957 2.774295 2.771519 2.916313 -0.5898365 0.2160568
#> 2 Rater   R02       56 2.625000 2.628093 2.621728 2.770772 -0.3906874 0.1999965
#> 3 Rater   R03       50 2.300000 2.291947 2.197656 2.341829  0.1788523 0.2091174
#> 4 Rater   R04       47 2.297872 2.289235 2.207912 2.352489  0.1644793 0.2136370
#> 5 Rater   R05       44 2.159091 2.145668 2.179632 2.323060  0.2042343 0.2241445
#> 6 Rater   R06       38 2.026316 2.010066 2.022888 2.158072  0.4329580 0.2406213

# Put every person on the same weighted panel (original score scale).
plan <- data.frame(Rater = c("R01", "R04"),
                   Criterion = c("Content", "Language"), Weight = c(1, 3))
head(fair_average_table(fit, reference_plan = plan)$reference_scores)
#>   Person Estimate               Status                       Target
#> 1   P001 2.618734 eap_plug_in_estimate common_plan_expected_average
#> 2   P002 2.861906 eap_plug_in_estimate common_plan_expected_average
#> 3   P003 2.456855 eap_plug_in_estimate common_plan_expected_average
#> 4   P004 2.587103 eap_plug_in_estimate common_plan_expected_average
#> 5   P005 2.331300 eap_plug_in_estimate common_plan_expected_average
#> 6   P006 2.861974 eap_plug_in_estimate common_plan_expected_average
#>            Units  Uncertainty
#> 1 original_score not_computed
#> 2 original_score not_computed
#> 3 original_score not_computed
#> 4 original_score not_computed
#> 5 original_score not_computed
#> 6 original_score not_computed
```
