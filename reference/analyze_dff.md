# Differential Facet Functioning (Parallel Split-Element LRT, RajuSA-Welch, MH, and Logistic)

Screens Differential Facet Functioning (DFF) of raters, tasks, or
criteria across reference and focal groups via warm-started parallel C++
split-element `MML` LRT (with person-clustered sandwich SEs and
latent-regression group impact control), `CML` LRT, FACETS 4.5.3
`RajuSA-Welch` contrasts, stratified Mantel-Haenszel, or
cumulative-logit LRT.

## Usage

``` r
analyze_dff(
  fit, facet, group, data = NULL, focal = NULL,
  method = c("mml_lrt", "cml_lrt", "raju_welch", "mh", "logistic"),
  df_method = c("facets", "classical"), min_obs = 10, p_adjust = "holm",
  threads = 1L)
```

## Arguments

- fit :

  A fitted model object returned by
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).

- facet :

  Character string naming the model facet to screen for differential
  functioning (e.g., `"Rater"` or `"Criterion"`).

- group :

  Character string naming the grouping variable in `data` (e.g.,
  examinee cohort or demographic group).

- data :

  Optional `data.frame` containing `group` alongside the rating columns;
  defaults to the retained calibration data.

- focal :

  Optional character string specifying the focal group level in `group`.
  Positive `Contrast` indicates higher severity/difficulty against the
  focal group.

- method :

  DFF test family: `"mml_lrt"` (default C++ split-element MML
  likelihood-ratio test), `"cml_lrt"` (C++ split-element CML LRT),
  `"raju_welch"` (fixed-calibration pairwise contrast), `"mh"`
  (stratified mean-score Mantel-Haenszel), `"logistic"`
  (cumulative-logit uniform/non-uniform LRT).

- df_method :

  Degrees-of-freedom convention when `method = "raju_welch"` (`"facets"`
  or `"classical"`).

- min_obs :

  Minimum required ratings per group for an element to be tested
  (default `10`).

- p_adjust :

  Multiple-testing adjustment method passed to
  [`p.adjust`](https://rdrr.io/r/stats/p.adjust.html) (default
  `"holm"`).

- threads :

  Integer number of C++ worker threads for parallel split-element refits
  (default `1L`).

## Value

An S3 object of class `"mfrm_dff"` containing `table` (`Facet`, `Level`,
`ReferenceGroup`, `FocalGroup`, `ObsRef`, `ObsFocal`, `Contrast`, `SE`,
`Statistic`, `df`, `pValue`, `pAdj`, `Flagged`), `method`, `reference`,
and `focal`. Supports [`summary()`](https://rdrr.io/r/base/summary.html)
and [`plot()`](https://rdrr.io/r/graphics/plot.default.html).

## Details

When `_R_CHECK_LIMIT_CORES_` requests a core limit, native worker counts
are capped at two. The default remains one worker.

Split-likelihood tests support unified, unpenalized RSM/PCM calibrations
without anchors, custom facet/step constraints, non-Person
`noncenter_facet`, interactions or restricted category support.
Unsupported specifications are rejected rather than dropped; use
`method = "raju_welch"` to test DFF on the fixed calibration (preserving
`noncenter_facet`, anchors, or GMFRM scales), or `method = "mh"` /
`"logistic"` for observed-score screening. Across all methods,
`Contrast` is oriented as `Focal - Reference` on the target facet's
measure scale (for default `Sign = -1`, positive `Contrast` indicates
higher severity or difficulty against the focal group). Facet signs and
integration/optimizer controls are retained; observation weights are
retained for `method = "mml_lrt"`, whereas `method = "cml_lrt"` requires
unit observation weights on retained ratings. The selected test method
determines the refitting estimator. With `method = "mml_lrt"`, both
models are refitted by MML even if the supplied calibration was
estimated by JML. MML refits retain source population covariates and add
person-level group impact when linearly independent; a fixed-normal
source is explicitly extended to an estimated population. Both the
baseline and split models use this same population design. A group
varying within person cannot be a person-level impact covariate. CML
tests condition on person totals and do not use a population
distribution.

The MML likelihood-ratio statistic is checked across two quadrature
orders (the source calibration's validated order pair when automatic
refinement stabilized, or the source order and twice that order plus one
otherwise), using the same order and integration mode for both models in
each comparison. The two statistics must be finite and agree within
0.001 times the greater of one and the absolute refined statistic, with
both models converged at both orders. Inspect `quadrature_orders` and
`InferenceReason` if a test is withheld. Saved workflow likelihood-ratio
tables created before these refit checks retain descriptive contrasts
and withhold inferential columns. Run
[`step_mfrm_diagnose`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_diagnose.md)
with the original group and method to obtain current tests.

Both likelihood refits must pass numerical readiness and likelihood
checks. Otherwise `SE`, `Statistic`, `pValue`, `pAdj` and `Flagged` are
`NA`, with `InferenceStatus`/`InferenceReason`. `ElementsTested` in
summaries counts available tests; `ElementsUnavailable` counts
unavailable rows. An all-unavailable `Flagged` count is `NA`. These
checks do not establish finite-sample test size or power.

RajuSA-Welch analysis holds the source calibration fixed, including GPCM
slopes, and appends a zero-valued group context without recalibration.
`ReferenceCellStatus` and `FocalCellStatus` identify each local
solution. If either is unavailable its reason accompanies the missing
contrast. `ReferenceCrossedExpected` and `FocalCrossedExpected` mark
source cells whose fixed endpoint correction crossed the expected total.
Check those cells before interpreting a group contrast. Other
fixed-calibration screens also withhold inferential output if the source
is not ready. Supplied `data` must contain exactly the retained
calibration ratings and weights after applying the calibration
missing-code, ID and weight rules. Supply either the original table or
the retained ratings. Reordered ratings are matched by calibration
columns. For identical ratings with distinct group labels, supply the
original order if the labels cannot be matched to saved groups. The
`row_usage` table lists each retained calibration input row, its group
label, and its selection as reference, focal, missing group or other
group before element-specific eligibility checks. Original row numbers
are `NA` for older fits that did not store them.

## See also

[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
[`estimate_bias`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md),
[`plot.mfrm_fit`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md)

## Examples

``` r
# Saved JML calibration of example_bias, with planted Group x Criterion DFF.
saved <- readRDS(system.file("examples", "bias-jml.rds", package = "mfrmr"))
ratings <- load_mfrmr_data(saved$dataset)
fit <- saved$fit
# Fixed-calibration screen: no split-model refitting.
dff <- analyze_dff(fit, facet = "Criterion", group = "Group", data = ratings,
                   method = "raju_welch")
summary(dff)
#> Differential Facet Functioning Summary [raju_welch | Facet: Criterion | Group: Group (A vs B)]
#>   Elements tested: 4 | Unavailable: 0 | Flagged (pAdj < 0.05): 2 | Max |Contrast|: 0.9061
#>   Sign convention: Contrast = Focal (B) - Reference (A) (positive = stricter/harder for Focal, i.e., lower expected scores). 
#> 
#>      Facet        Level ReferenceGroup FocalGroup ObsRef ObsFocal
#>  Criterion     Accuracy              A          B     48       48
#>  Criterion      Content              A          B     48       48
#>  Criterion     Language              A          B     48       48
#>  Criterion Organization              A          B     48       48
#>  ReferenceCellStatus FocalCellStatus ReferenceCrossedExpected
#>            converged       converged                    FALSE
#>            converged       converged                    FALSE
#>            converged       converged                    FALSE
#>            converged       converged                    FALSE
#>  FocalCrossedExpected CrossedExpected  EstRef EstFocal Contrast     SE
#>                 FALSE           FALSE  0.1736   1.0796   0.9061 0.2899
#>                 FALSE           FALSE -0.2125  -0.2685  -0.0560 0.3026
#>                 FALSE           FALSE  0.0460  -0.7798  -0.8257 0.3124
#>                 FALSE           FALSE  0.0032  -0.1267  -0.1300 0.2989
#>  Statistic df dfUnrounded pValue   pAdj Flagged
#>     3.1252 93     93.9919 0.0024 0.0095    TRUE
#>    -0.1852 93     93.7815 0.8535 1.0000   FALSE
#>    -2.6428 92     92.5355 0.0097 0.0290    TRUE
#>    -0.4348 93     93.8310 0.6647 1.0000   FALSE
#>                                         Method InferenceStatus InferenceReason
#>  RajuSA-Welch (FACETS 4.5.3 / von Davier 2025)           ready                
#>  RajuSA-Welch (FACETS 4.5.3 / von Davier 2025)           ready                
#>  RajuSA-Welch (FACETS 4.5.3 / von Davier 2025)           ready                
#>  RajuSA-Welch (FACETS 4.5.3 / von Davier 2025)           ready                
plot(dff)
```
