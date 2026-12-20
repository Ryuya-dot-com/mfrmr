# Estimate 2-Way and All-Pairs Facet Bias with FACETS 4.5.3 RajuSA-Welch Contrasts

Computes fast C++ fixed-measure 2-way local bias tables (FACETS Table
13) and pairwise contrasts (Table 14) for one facet pair or
`interaction_facets = "all"`, defaulting to the FACETS 4.5.2/4.5.3
`RajuSA-Welch` test with integer-truncated von Davier degrees of freedom
(von Davier, 2025; Raju, 1990), or fits a joint C++ interaction model
with omnibus likelihood-ratio test when `method = "joint"`.

## Usage

``` r
estimate_bias(
  fit, facet_a = NULL, facet_b = NULL,
  interaction_facets = NULL, method = c("local", "joint"),
  df_method = c("facets", "classical"), p_adjust = "holm",
  endpoint_adjustment = c("fixed", "facets"))
```

## Arguments

- fit :

  A fitted model object returned by
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).

- facet_a :

  Optional character string naming the first interaction facet.

- facet_b :

  Optional character string naming the second interaction facet.

- interaction_facets :

  Character vector of two facet names, or `"all"` to screen all 2-way
  non-person facet pairs.

- method :

  `"local"` (fixed-calibration post-hoc bias and pairwise contrasts) or
  `"joint"` (simultaneous C++ main-effect + sum-to-zero interaction
  refit with omnibus LRT).

- df_method :

  For pairwise contrasts, `"facets"` applies the von Davier correction
  and truncates the resulting degrees of freedom to an integer. A
  nonpositive result is unavailable. `"classical"` uses untruncated
  Welch-Satterthwaite degrees of freedom.

- p_adjust :

  Multiple-testing adjustment method passed to
  [`p.adjust`](https://rdrr.io/r/stats/p.adjust.html) (default
  `"holm"`).

- endpoint_adjustment :

  Local bias only. `"fixed"` moves the weighted total 0.3 points toward
  the interior. `"facets"` uses 0.5 times the smallest active weight in
  that cell. This choice is independent of `df_method` and does not
  change the main calibration.

## Value

An S3 object of class `c("mfrm_bias", "mfrm_bundle")` containing `table`
(cell-level bias estimates, `BiasSE`, `t`, `df`, `pValue`, `pAdj`),
`pairwise` (pairwise context contrasts with `TestType`, `df`,
`dfUnrounded`, `pAdj`), `summary`, and (when `method = "joint"`) `lrt`
and `joint_fit`.

## Details

For each facet pair, `table$pValue` tests one local cell and
`table$pAdj` applies Holm across that pair's cells by default. The
pairwise contrasts form a separate adjustment family. In the local
tables, `NTested` counts the available unadjusted p-values within that
table and facet pair. It is zero when all tests are withheld. The
summary counts tests before selecting the rows shown by `top_n`. With
few ratings per cell, a nonsignificant result can be compatible with
substantial bias. Inspect the active row counts and interval widths.
`Lower95` and `Upper95` give individual, unadjusted 95% t intervals for
`BiasSize` or `Contrast` using the reported `df`. They condition on the
calibration and person estimates. They can exclude zero even when the
adjusted p-value exceeds 0.05. With insufficient degrees of freedom the
point can remain available without an interval or test. The returned
`p_adjust` records the selected method. FACETS `Prob.` corresponds to
the two-sided, unadjusted `pValue`. A cell flag depends on the number of
tests and on how precisely the cell was rated. `BiasSize` is the extra
local shift on the facet's logit scale after fitting the additive
calibration. For negative-sign facets (`Sign = -1`, such as rater
severity or task difficulty), a positive `BiasSize` means the cell is
stricter or harder than baseline. Positive `ObsExpAvg` means that
observed ratings exceeded expected ratings on the original rubric. An
endpoint correction can move the fitted target past the expected score.
Read the shift direction directly from the fitted shift and target sign.
The `TargetSign` and `PositiveDirection` columns describe the target in
each row. With `TargetSign = +1`, a positive cell shift raises expected
ratings. For FACETS Table 13, compare a negative-sign target with
`Bias=Difficulty` and a positive-sign target with `Bias=Ability`. For
Table 14, match the target facet direction reported under `Positive=`.
Pairwise `Contrast` equals `Measure1 - Measure2` (`Context1` minus
`Context2`) in logits. A severity increase planted before calibration
also changes the fitted main effects. Use the joint model for a
zero-margin interaction and the omnibus test for evidence anywhere in
the interaction.

For local cells, `ActiveRows` counts the included ratings with positive
weights and usable person measures. `ObsCount` sums their weights.
`Endpoint` is `minimum` or `maximum` when every rating is at its own
allowed endpoint. `none` means neither endpoint and `constant` means
every active row has a single possible category. `MinPossibleScore`,
`ObsScore`, `MaxPossibleScore` and `AdjustedScore` are weighted totals
on the original rubric. `ScoreAdjustment` is positive at the minimum,
negative at the maximum, and zero for other or constant cells.
`AdjustmentRule` identifies the rule. The default fixed 0.3 points
preserves previous estimates, including
[`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)'s
inline `local_bias` table. Rescaling weights changes its relative size.
For `endpoint_adjustment = "facets"`, the correction is half
`MinActiveWeight`, the smallest positive weight among the rows used in
this cell. This reproduces the [FACETS bias
correction](https://www.winsteps.com/facetman64/xtremescore.htm) in the
PCM examples checked with version 4.5.4. It does not enable tests for
non-unit weights. Set the same option in
[`export_facets_tables`](https://ryuya-dot-com.github.io/mfrmr/reference/export_facets_tables.md).

`CrossedExpected` marks a finite estimate when the observed and adjusted
totals lie on opposite sides of `ExpScore`. The corrected shift can then
point against the original rating difference. Inspect the three totals
before interpreting the shift. An unavailable cell has `NA` in this
column. In a pair, `CrossedExpected1` and `CrossedExpected2` and the
corresponding `ScoreAdjustment1` and `ScoreAdjustment2` identify the
contributing contexts. The combined flag indicates an affected input,
not necessarily a reversal of the contrast. The diagnostic does not
change the solver status or p-values.

A finite local shift requires the corrected score to fall strictly
inside the attainable range, allowing for floating-point rounding at its
endpoints. `CellStatus` gives `adjusted_score_not_interior` if this
check fails, `constant_score_support` for a fixed category, and
`local_solver_unavailable` if the numerical solve fails. Full-predictor
GPCM also checks the slope-weighted score equation and can report
`adjusted_slope_score_not_interior`. In these cases the row retains its
counts and correction, with missing local measure, shift, SE and tests.
For the two contexts in a contrast, `ActiveRows1` and `ActiveRows2` give
row counts and `Obs1` and `Obs2` give weight sums. Contrasts retain both
source cell statuses and withhold the difference if either local measure
is unavailable. Non-unit weights can yield a descriptive point estimate
while inferential results are withheld.

`UnusedCellCategories` lists allowed rubric categories absent among the
active rows of the cell. `UnusedLadderCategories` lists categories
absent among all positive-weight calibration ratings for each applicable
threshold ladder. An empty string means all its allowed categories were
used. Inspect these columns with `InferenceReason`, `pValue` and `pAdj`.

Local GPCM calculations retain the fitted observation discrimination
products and the chosen full-predictor or ability-only formula. Their
cell curvature SEs condition on the calibration and person estimates;
pairwise SEs combine these conditional cell errors. They do not
propagate calibration uncertainty or guarantee finite-sample coverage.
RajuSA-Welch labels identify the contrast/df convention, not independent
validation of every GPCM extension.

Joint refits append only the declared zero-margin interaction to the
source encoding, retaining weights, anchors/constraints, population
covariates, discrimination specification and numerical controls. An
already included interaction or an empirically shrunk source is
rejected. The omnibus LRT is returned only when the common
nested-likelihood checks used by
[`anova()`](https://rdrr.io/r/stats/anova.html) are satisfied; otherwise
`lrt` is `NULL` and `comparison_basis` explains the restriction.

`InferenceStatus` and `InferenceReason` accompany the screening rows.
Unready calibrations retain descriptive estimates but return `NA` for
interval SEs and p-values. The number flagged is `NA` when no test is
available. Numerical readiness is not a guarantee of coverage or
diagnostic accuracy. Recompute local tables from a compatible saved fit
to obtain the new columns.

## See also

[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
[`analyze_dff`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md),
[`plot.mfrm_fit`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md)

## Examples

``` r
# Screen planted Rater x Criterion interaction (R04 x Accuracy) in example_bias
ratings <- load_mfrmr_data("example_bias")
fit <- fit_mfrm(ratings, person = "Person", facets = c("Rater", "Criterion"), score = "Score",
                 method = "JML")

bias <- estimate_bias(fit, interaction_facets = c("Rater", "Criterion"), df_method = "facets")
subset(bias$table, LevelA == "R04" & LevelB == "Accuracy",
       select = c(ObsExpAvg, BiasSize, PositiveDirection, Lower95, Upper95,
                  df, pValue, NTested, pAdj))
#>     ObsExpAvg BiasSize      PositiveDirection   Lower95  Upper95 df      pValue
#> 13 -0.4689232 1.102137 Lower expected ratings 0.4133376 1.790936 23 0.003055538
#>    NTested       pAdj
#> 13      16 0.04888861
plot(bias, type = "forest")


# Compare local endpoint rules without changing the calibration.
alt <- estimate_bias(fit, "Rater", "Criterion", endpoint_adjustment = "facets")
head(alt$table[c("Endpoint", "MinActiveWeight", "ScoreAdjustment",
                 "ObsScore", "ExpScore", "AdjustedScore", "CrossedExpected")])
#>   Endpoint MinActiveWeight ScoreAdjustment ObsScore ExpScore AdjustedScore
#> 1     none               1               0       76 67.09836            76
#> 2     none               1               0       74 76.95450            74
#> 3     none               1               0       76 77.88560            76
#> 4     none               1               0       71 75.06154            71
#> 5     none               1               0       62 59.01868            62
#> 6     none               1               0       69 69.33923            69
#>   CrossedExpected
#> 1           FALSE
#> 2           FALSE
#> 3           FALSE
#> 4           FALSE
#> 5           FALSE
#> 6           FALSE
```
