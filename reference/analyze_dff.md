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
  threads = 1L, repeated = c("screen", "withhold"), reference = NULL)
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
  With default facet orientation, positive `Contrast` indicates higher
  severity/difficulty against the focal group.

- reference :

  Optional reference label. Use one label per argument. If omitted, the
  first sorted group other than the focal group is used. The default
  focal label is the first remaining group. With more than two groups,
  omitting either label warns about the ratings excluded. Adjustment
  covers this pair only.

- method :

  DFF test family: `"mml_lrt"` (default C++ split-element MML
  likelihood-ratio test), `"cml_lrt"` (C++ split-element CML LRT),
  `"raju_welch"` (fixed-calibration pairwise contrast), `"mh"`
  (stratified mean-score Mantel-Haenszel), `"logistic"`
  (cumulative-logit uniform/non-uniform LRT).

- df_method :

  Degrees-of-freedom convention when `method = "raju_welch"` (`"facets"`
  or `"classical"`).

- repeated :

  `"screen"` retains the screening statistics. With `"withhold"`, if a
  person has multiple ratings at any one level of the target facet
  across the two selected groups, all inferential results for that
  comparison are withheld. Descriptive contrasts are retained.

- min_obs :

  Minimum required ratings per group for an element to be tested
  (default `10`). The workflow defaults to two. Set `dff_min_obs = 10L`
  there to match this default.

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

### Method choice, contrast direction, and input alignment

When `_R_CHECK_LIMIT_CORES_` requests a core limit, native worker counts
are capped at two. The default remains one worker.

Split-likelihood tests support unified, unpenalized RSM/PCM calibrations
without anchors, custom facet/step constraints, non-Person
`noncenter_facet`, interactions or restricted category support.
Unsupported specifications are rejected rather than dropped; use
`method = "raju_welch"` to test DFF on the fixed calibration (preserving
`noncenter_facet`, anchors, or GMFRM scales), or `method = "mh"` /
`"logistic"` for observed-score screening. For the default `Sign = -1`,
a positive contrast indicates greater severity or difficulty for the
focal group. Model contrasts are oriented as focal minus reference in
logits. MH reports a weighted within-stratum difference in score points
(reference minus focal for this sign). With positive orientation the
direction of the score difference reverses.

Supplied `data` must contain exactly the retained calibration ratings
and weights after applying the calibration missing-code, ID and weight
rules. Supply either the original table or the retained ratings.
Reordered ratings are matched by calibration columns. For identical
ratings with distinct group labels, supply the original order if the
labels cannot be matched to saved groups. The `row_usage` table lists
each retained calibration input row, its group label, and its selection
as reference, focal, missing group or other group before
element-specific eligibility checks. Original row numbers are `NA` for
older fits that did not store them.

### Eligibility, support counts, and repeated ratings

Both likelihood refits must pass numerical readiness and likelihood
checks. Otherwise `SE`, `Statistic`, `pValue`, `pAdj` and `Flagged` are
`NA`, with `InferenceStatus`/`InferenceReason`. `ElementsTested` in
summaries counts available tests; `ElementsUnavailable` counts
unavailable rows. The separate `eligibility` table covers all elements
in the retained calibration data. It shows rating counts (`ObsRef`,
`ObsFocal`), distinct person counts (`PersonsRef`, `PersonsFocal`),
`MinObs`, `Eligible` and `Reason`. Several criteria on one person's
performance can satisfy the rating threshold. Check person counts too. A
level absent from both selected groups has reason `no_selected_ratings`.
Zero ratings in one group give `no_reference_ratings` or
`no_focal_ratings`. Other shortfalls give `below_min_obs`. These levels
count toward `ElementsExcluded` in the summary and stay outside the test
table and multiplicity adjustment. Earlier results lack this
information. If no level qualifies, the `mfrm_dff_no_eligible` error
condition carries the same `eligibility` table. An all-unavailable
`Flagged` count is `NA`. These checks do not establish finite-sample
test size or power.

Use `print(x, type = "support")` or `plot(x, type = "support")` to
inspect the counts behind a two-group comparison. The table
`summary(x)$support` includes excluded elements. For each group,
`GroupPersons` counts distinct persons across all elements. `Persons`
counts those observed at this element and `SharedPersons` counts how
many of them also appear at another element of the same facet within
this group. Each person contributes at most once per element and group.
`Ratings` and the `Score_` columns count unweighted retained ratings,
including repeated ratings of the same person. A zero frequency records
an unobserved score on the fitted scale. `CountStatus` records only
whether the group has no ratings, falls below `min_obs` or meets it. Use
`eligibility` and `screening` for the actual test decisions.

For workflows, use `summary(wf)$dff_support` or
`plot(wf, type = "dff_support")`. Even when all elements are excluded,
the workflow and the `mfrm_dff_no_eligible` condition retain the counts.
For older results that lack counts, rerun the DFF analysis to use this
display.

The screening column `RepeatedWithinPerson` and the overview count
`RepeatedLevels` identify opportunities for local dependence. Several
criterion ratings by one judge on one essay may share an impression
(halo). Repeated observations alone cannot establish halo. Conversely,
absence of a repeated pair cannot rule out other dependence. The default
tests do not estimate a person-by-rater halo term. Multiple-testing
adjustment cannot repair misspecified individual tests. For related
joint modelling see Farida et al. (2026),
[doi:10.1177/01466216261516341](https://doi.org/10.1177/01466216261516341)
. The conservative `repeated = "withhold"` option suppresses the entire
family because calibration is shared. It supplies no corrected test. An
excluded level can trigger this check if it occurs in the selected
ratings.

Inspect `summary(x)$screening` for each level's status, reason and
`InAdjustment`. The overview records the adjustment method and
`AdjustmentN`, the number of finite primary p-values included in the
adjustment (zero for `"none"`). Logistic `NonUniformP` is separate.
Earlier objects may lack eligibility and adjustment metadata, in which
case unknown counts are `NA`. For workflows see
`summary(wf)$dff_overview` and `summary(wf)$dff_screening`.

### Mantel-Haenszel exact plan matching and mirror pairs

MH matches persons on the exact unweighted total of selected ratings
(including the target) and the same rating plan. A plan records every
combination of fitted facet levels and how often it occurs, regardless
of row order. Each score is measured from the declared scale minimum.
Matching uses the same rule at all numbers of distinct totals. This
replaces pooled totals and the switch to ability quintiles above 25
totals. The test pools contributions only from shared strata with
variation. Check the overlap before interpreting the comparison. Exact
matching can leave few ratings even when the initial group counts are
large. Matching does not correct dependence between repeated ratings. MH
distinguishes `no_common_rating_plan`, `no_common_strata` and
`no_within_stratum_variation`.

In `summary(x)$screening`, `SharedPlans` counts plans represented in
both groups at a level. `SharedStrata` also requires a common total, and
`UsableStrata` requires within-stratum score variance above `1e-12`.
`UsableRef` and `UsableFocal` count ratings in those usable strata.

For distinct person counts, read `summary(x)$mh_persons` or
`summary(wf)$dff_mh_persons` by level and group. `Persons` counts IDs
with selected ratings, `MatchedPersons` counts IDs in shared strata, and
`UsablePersons` counts IDs in strata with within-stratum score variation
at this level. Each ID counts once per level and group even if the
number of ratings varies. An ID recorded in both groups can count in
both. The last two counts are zero when no strata qualify and `NA` for
levels excluded before matching. These counts describe the observed
scores even when inference is withheld. Check `screening` for test
availability.

The matching total includes the level being tested. A change at one
level can produce flags at other levels whose scoring has stayed the
same. For example, if two raters supply scores summing to 5, a score of
2 from one implies a score of 3 from the other. At that fixed total, the
two group differences have opposite signs and the same test statistic.
`MirrorLevel` in the screening table identifies the other level when
both have exactly one shared plan, it is the same plan, each person on
it has one rating at each level in a single group, and both have usable
strata. `MirrorPairs` counts these pairs. A missing label does not
establish independence. The pair alone cannot identify which level
changed. Keep both levels in the specified adjustment family. Use other
evidence to assess the source of a difference.

### Split-likelihood, cumulative logit, and RajuSA-Welch checks

Facet signs and integration/optimizer controls are retained; observation
weights are retained for `method = "mml_lrt"`, whereas
`method = "cml_lrt"` requires unit observation weights on retained
ratings. The selected test method determines the refitting estimator.
With `method = "mml_lrt"`, both models are refitted by MML even if the
supplied calibration was estimated by JML. MML refits retain source
population covariates and add person-level group impact when linearly
independent; a fixed-normal source is explicitly extended to an
estimated population. Both the baseline and split models use this same
population design. A group varying within person cannot be a
person-level impact covariate. CML tests condition on person totals and
do not use a population distribution.

The MML likelihood-ratio statistic is checked across two quadrature
orders (the source calibration's validated order pair when automatic
refinement stabilized, or the source order and twice that order plus one
otherwise), using the same order and integration mode for both models in
each comparison. The two statistics must be finite and agree within
0.001 times the greater of one and the absolute refined statistic, with
both models converged at both orders. Inspect `quadrature_orders` and
`InferenceReason` if a test is withheld.

For cumulative logit screening, a linear program checks whether a
direction can widen any observed category interval on the latent scale
without narrowing any other observed interval. Complete or
quasi-complete separation (`logistic_separation`), rank deficiency, an
inconclusive boundary check or an unstable fit withholds the primary
contrast and test. If only the interaction model fails, the uniform test
remains available and `NonUniformReason` records the reason for the
missing interaction test.

RajuSA-Welch analysis holds the source calibration fixed, including GPCM
slopes, and appends a zero-valued group context without recalibration.
`ReferenceCellStatus` and `FocalCellStatus` identify each local
solution. If either is unavailable its reason accompanies the missing
contrast. `ReferenceCrossedExpected` and `FocalCrossedExpected` mark
source cells whose fixed endpoint correction crossed the expected total.
Check those cells before interpreting a group contrast. Other
fixed-calibration screens also withhold inferential output if the source
is not ready.

### Saved objects from earlier versions

An MH result saved before plan matching cannot establish that its groups
were comparable; rerun it on the original ratings to replace
`saved_mh_needs_refit` and to populate `mh_persons` and `MirrorLevel`.
Saved split-model results, summaries and workflows without evidence of
quadrature verification retain descriptive contrasts and withhold
inference (`saved_split_refits_need_review`). Older standalone summaries
may lack this evidence even when the original result has it; recreate
the summary from the result if available, or rerun `analyze_dff()` or
[`step_mfrm_diagnose`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_diagnose.md)
with the original group and method. Logistic screens and workflows
record the version of the separation check; without that record, methods
withhold saved contrasts and inference (`saved_logistic_needs_refit`)
while keeping support counts available (including earlier builds with
the same package version; direct access to raw fields of an old object
still shows the original values).

## See also

[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
[`estimate_bias`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md),
[`plot.mfrm_fit`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md)

## Examples

``` r
# 1. Calibrate example_bias with RSM + JML and run a fixed-calibration DFF screen
ratings <- load_mfrmr_data("example_bias")
fit <- fit_mfrm(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "RSM",
  method = "JML"
)
dff <- analyze_dff(
  fit,
  facet = "Criterion",
  group = "Group",
  data = ratings,
  reference = "A",
  focal = "B",
  method = "raju_welch"
)
dff$eligibility
#>          Level ReferenceGroup FocalGroup ObsRef ObsFocal PersonsRef
#> 1     Accuracy              A          B     48       48         24
#> 2      Content              A          B     48       48         24
#> 3     Language              A          B     48       48         24
#> 4 Organization              A          B     48       48         24
#>   PersonsFocal MinObs RepeatedWithinPerson Eligible Reason
#> 1           24     10                 TRUE     TRUE       
#> 2           24     10                 TRUE     TRUE       
#> 3           24     10                 TRUE     TRUE       
#> 4           24     10                 TRUE     TRUE       
summary(dff)$screening
#>          Level      Status Reason InAdjustment RepeatedWithinPerson
#> 1     Accuracy     flagged                TRUE                 TRUE
#> 2      Content not_flagged                TRUE                 TRUE
#> 3     Language     flagged                TRUE                 TRUE
#> 4 Organization not_flagged                TRUE                 TRUE
plot(dff)


# 2. Inspect group person counts, score frequencies, and paginated support plots
print(dff, type = "support")
#> DFF support (SharedPersons also appear at another level within this group)
#>         Level Group GroupPersons Persons SharedPersons Ratings MinObs
#>      Accuracy     A           24      24            24      48     10
#>      Accuracy     B           24      24            24      48     10
#>       Content     A           24      24            24      48     10
#>       Content     B           24      24            24      48     10
#>      Language     A           24      24            24      48     10
#>      Language     B           24      24            24      48     10
#>  Organization     A           24      24            24      48     10
#>  Organization     B           24      24            24      48     10
#>  CountStatus Score_1 Score_2 Score_3 Score_4
#>          met       8      14      15      11
#>          met      10      15      15       8
#>          met       4      15      16      13
#>          met       1      12      17      18
#>          met       5      17      15      11
#>          met       1       5      21      21
#>          met       6      14      17      11
#>          met       4       6      23      15
plot(dff, type = "support", palette = "viridis")

plot(dff, type = "support", per_page = 2, page = 1)


# 3. Stratified Mantel-Haenszel screen and matched person counts
mh <- analyze_dff(fit, facet = "Rater", group = "Group", data = ratings, method = "mh")
summary(mh)$screening
#>   Level      Status Reason InAdjustment RepeatedWithinPerson SharedPlans
#> 1   R01 not_flagged                TRUE                 TRUE           3
#> 2   R02 not_flagged                TRUE                 TRUE           3
#> 3   R03 not_flagged                TRUE                 TRUE           3
#> 4   R04 not_flagged                TRUE                 TRUE           3
#>   SharedStrata UsableStrata UsableRef UsableFocal MirrorLevel
#> 1            4            4        16          16        <NA>
#> 2            4            4        16          16        <NA>
#> 3            5            5        20          24        <NA>
#> 4            3            3        12          16        <NA>
summary(mh)$mh_persons
#>   Level Group Persons MatchedPersons UsablePersons
#> 1   R01     A      12              4             4
#> 2   R01     B      12              4             4
#> 3   R02     A      12              4             4
#> 4   R02     B      12              4             4
#> 5   R03     A      12              5             5
#> 6   R03     B      12              6             6
#> 7   R04     A      12              3             3
#> 8   R04     B      12              4             4

# 4. Default split-element MML LRT and conservative repeated-rating guard
dff_mml <- analyze_dff(
  fit,
  facet = "Rater",
  group = "Group",
  data = ratings,
  reference = "A",
  focal = "B",
  method = "mml_lrt"
)
summary(dff_mml)$screening
#>   Level      Status Reason InAdjustment RepeatedWithinPerson
#> 1   R01 not_flagged                TRUE                 TRUE
#> 2   R02 not_flagged                TRUE                 TRUE
#> 3   R03 not_flagged                TRUE                 TRUE
#> 4   R04 not_flagged                TRUE                 TRUE

dff_guarded <- analyze_dff(
  fit,
  facet = "Rater",
  group = "Group",
  data = ratings,
  reference = "A",
  focal = "B",
  repeated = "withhold"
)
summary(dff_guarded)$screening
#>   Level      Status                Reason InAdjustment RepeatedWithinPerson
#> 1   R01 unavailable repeated_person_level        FALSE                 TRUE
#> 2   R02 unavailable repeated_person_level        FALSE                 TRUE
#> 3   R03 unavailable repeated_person_level        FALSE                 TRUE
#> 4   R04 unavailable repeated_person_level        FALSE                 TRUE
```
