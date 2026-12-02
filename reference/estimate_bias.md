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
  df_method = c("facets", "classical"), p_adjust = "holm")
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

## Value

An S3 object of class `c("mfrm_bias", "mfrm_bundle")` containing `table`
(cell-level bias estimates, `BiasSE`, `t`, `df`, `pValue`, `pAdj`),
`pairwise` (pairwise context contrasts with `TestType`, `df`,
`dfUnrounded`, `pAdj`), `summary`, and (when `method = "joint"`) `lrt`
and `joint_fit`.

## Details

For each facet pair, `table$pValue` tests one local cell and
`table$pAdj` applies Holm across that pair's cells by default. The
pairwise contrasts form a separate adjustment family. A cell flag
depends on the number of tests and on how precisely the cell was rated.
`BiasSize` is the extra local shift on the facet's logit scale after
fitting the additive calibration: for negative-sign facets (`Sign = -1`,
such as rater severity or task difficulty), a positive `BiasSize` means
the cell is stricter or harder than baseline, which has the opposite
sign of `ObsExpAvg = Observed - Expected` (where positive means higher
observed scores than expected). Pairwise `Contrast` equals
`Measure1 - Measure2` (`Context1` minus `Context2`) in logits. A
severity increase planted before calibration also changes the fitted
main effects. Use the joint model for a zero-margin interaction and the
omnibus test for evidence anywhere in the interaction.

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
interval SEs and p-values. All-unavailable screen counts are `NA`, not
zero. Numerical readiness is not a guarantee of coverage or diagnostic
accuracy. Older saved calibrations require refitting with the current
fit_mfrm().

## See also

[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
[`analyze_dff`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md),
[`plot.mfrm_fit`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md)

## Examples

``` r
# Screen planted Rater x Criterion interaction (R04 x Accuracy) in example_bias
ratings <- load_mfrmr_data("example_bias")
fit <- fit_mfrm(ratings, person = "Person", facets = c("Rater", "Criterion"), score = "Score")

bias <- estimate_bias(fit, interaction_facets = c("Rater", "Criterion"), df_method = "facets")
head(bias$table[order(-abs(bias$table$t)),
                c("LevelA", "LevelB", "ObsExpAvg", "BiasSize", "BiasSE", "t", "pAdj")], 5)
#>    LevelA       LevelB  ObsExpAvg   BiasSize    BiasSE         t      pAdj
#> 13    R04     Accuracy -0.4594156  0.8964253 0.3033700  2.954891 0.1136402
#> 1     R01     Accuracy  0.3560359 -0.6425320 0.2864714 -2.242919 0.5224927
#> 16    R04 Organization  0.3235532 -0.5658816 0.2740822 -2.064642 0.7057470
#> 4     R01 Organization -0.1839576  0.3398842 0.2716155  1.251343 1.0000000
#> 12    R03 Organization -0.1585235  0.2859851 0.2710086  1.055262 1.0000000
plot(bias, type = "forest")
```
