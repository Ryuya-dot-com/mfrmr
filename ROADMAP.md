# mfrmr roadmap

## From 0.4.5 to the stable 0.5.0 release

We plan to distribute the remaining 0.4.x releases through GitHub and
R-universe. Version 0.5.0 is the next planned stable release on CRAN.

### 0.4.5 · How do raters use the categories for different criteria?

In 0.4.4, `step_facet` selects shared steps or one facet, such as
`"Rater"` or `"Criterion"`. Version 0.4.5 also accepts `step_formula` in
[`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
directly or in `spec`. Use MML, two facets, and a common category range.
GMFRM uses both facets for discrimination.

| Step formula | What the model can represent |
|----|----|
| `~ Rater + Criterion` | A rater’s tendency to use middle categories carries across criteria. Each criterion also has its own step pattern. |
| `~ Rater:Criterion` | Each observed rater–criterion pair has its own step pattern. A rater may avoid middle categories for content alone. |

The additive model counts the common steps once. With a connected
assignment, it may predict steps for a pair that has never been
observed. The pair-specific model cannot estimate that pair’s steps from
other pairs. Both formulas describe steps. Rater severity, criterion
difficulty, and discrimination retain their own specifications.

[`mfrm_step_thresholds()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_step_thresholds.md)
reports the crossing of each pair of adjacent categories and its
pointwise interval. Check the status of projected crossings. Fixed
scoring requires an observed rater and criterion pair.

### Later 0.4.x releases · From individual ratings to shared assessments

- **Group assessment.** Implement the MFRM-GA of [Jin and Eckes
  (2024)](https://doi.org/10.1111/jedm.12375) to account for dependence
  between examinees who interact in the same group. Compare an
  individual score across different group assignments.
- **Latent regression.** Extend inference for the existing
  `population_formula` model. Report uncertainty for regression
  coefficients and adjusted group differences when the rating design
  identifies them.
- **Testlets and random facets.** Combine dependence among ratings of a
  single performance with random effects shared across examinees, such
  as a rater who judges many performances. Distinguish predictions for a
  known rater from predictions for a new one.

### 0.5.0 · Stable interfaces and reproducible analyses

The stable release will consolidate these extensions across fitting,
prediction, uncertainty estimates, and reporting. We plan to provide a
migration guide for 0.3.2 analyses, including changes to population
defaults and anchors, and examples of how to reproduce earlier results.
The documentation will identify which combinations of models and
estimators have been validated and when an interval cannot be reported.

## Version 0.4.4

### Which raters entered the group comparison?

Differential facet functioning (DFF) asks whether the same rater scores
one group more strictly than another. A contrast between two raters
answers a different question.

[Direct
screening](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.html)
requires ten ratings per group by default. The
[workflow](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_diagnose.html)
uses two. Two people scored on four criteria contribute eight ratings.
That rater can therefore enter one analysis and be excluded from the
other. Changing the set of tests can change the Holm-adjusted p-values
for other raters.

The [worked
example](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-workflow.html#which-raters-entered-the-group-comparison)
uses `dff_min_obs` to match the thresholds. It shows which raters enter
the adjustment, how to report the contrast and its uncertainty, and why
a test can be unavailable even after both groups meet the threshold.

### How can I check every rater in a large panel?

For a two-group [DFF
analysis](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.html),
use `summary(dff)$support` to review all raters, including those who did
not meet the rating minimum. The [support
plot](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.html)
shows the first 25 levels in saved order by default. The contrast plot
ranks up to 25 eligible levels by absolute contrast. These views can
show different raters. To inspect a subset, pass rater labels to
`level`.

``` r

raters <- unique(summary(dff)$support$Level)
plot(dff, type = "support", top_n = length(raters))
```

**Large panels.** Use `plot(dff, type = "support", per_page = 10)` to
keep both groups together for every rater. Return advances to the next
page on an interactive graphics device. Scripts and PDF devices run
without prompts. Set `page = 2` to retrieve the second page on its own.
The
[workflow](https://ryuya-dot-com.github.io/mfrmr/reference/plot.tidymfrm.html)
supports the same options. Pages share a viridis scale for counts.
Contrast plots preserve the original adjustment family, and precision
plots repeat variance components alongside successive sets of locations.

### Which parts of the assessment will change?

[G-study
planning](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.html)
allows a fixed rubric or a common set of tasks while sampling new
raters. It requires complete crossed data and at least one random facet.
The
[D-study](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_d_study.html)
retains fixed levels and counts their contribution to workload. This
choice concerns observed scores. Estimating crossed random rater effects
in the response model requires separate validation, including
predictions for raters held out of calibration.

[Facet precision
plots](https://ryuya-dot-com.github.io/mfrmr/reference/plot.tidymfrm.html)
show the G-study components alongside individual facet locations. The
corresponding [testlet
plot](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.html)
distinguishes nested block variance from between-person variance on the
latent scale. [Check
replication](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_testlet_design.html)
before interpreting the hierarchy. A rater block can span several tasks
within a person. Nesting the rater under the task changes which ratings
share an effect.

### How sensitive are the conclusions to shared impressions?

A worked example pairs [residual
diagnostics](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.html)
on multiply scored performances with a [comparison of ordinary and
testlet
models](https://ryuya-dot-com.github.io/mfrmr/reference/compare_mfrm.html).
It shows changes in rater contrasts and individual decisions separately.
Correlated residuals alone cannot identify the psychological cause.

**Research in progress.** We are investigating DFF tests that account
for dependence among scores given by the same rater on one performance.
The current DFF interface compares two groups. Testlet-adjusted tests
and joint tests for three or more groups remain experimental. We plan to
check parameter recovery, false positives, power and interval coverage
under different assignments before recommending a method. Comparisons
with TAM, immer, eRm and ACER ConQuest are part of validation. Users can
run the package without installing those programs.

## Version 0.4.3

### What can the assignment tell us?

**Check each contrast separately.** Two panels can share every essay and
still have no identifiable difference. The same data can support
comparisons within each panel. Run `example(mfrm_contrasts)` for a
worked example.

Inspect [observed
assignments](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.html)
before fitting a model. Compare shared persons with shared scripts or
recordings. Check which criteria the raters share.

Use `design_rank = TRUE` to check the additive RSM or PCM location
design without retaining a graph. The check accounts for known person
abilities, fixed facet levels and group means. Fixing one criterion per
panel can resolve a rank deficit that remains when both fixed criteria
belong to the same panel. The observed assignments stay the same.

After fitting, inspect [signed
contrasts](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.html).
In eligible ordinary JML fits, `NonuniqueValue` shows one solution when
different values give the same predictions. The printed warning explains
why its sign and size cannot be interpreted. Only
`print(x, details = TRUE)` prints this value in the console summary. The
estimate, interval and tolerance decision remain withheld for that
contrast.

For a connected additive rating scale model, full CML can now report
within-panel contrasts when the panel difference remains unidentified.
This requires a finite conditional solution and verified covariance
including the common step parameters. Check each row’s status before
using an interval. A wide interval can still leave the decision on hold.

Read `Decision` alongside `Interpretation` and `NextCheck`. For a hold,
the display distinguishes a missing estimate from a usable interval that
includes a tolerance limit. A fixed difference is labelled separately.

### Follow-up on panel contrasts

1.  Evaluate interval performance across assignments. Keep conditional
    likelihood boundaries separate from cases with an unidentified
    origin.
2.  Check whether readers can explain why a panel difference is
    unidentified and why a within-panel interval can still leave a
    decision open. Use their answers to refine examples and reports.

## Version 0.4.2

Review missing scores and unfilled assignments by facet level with [the
data
summary](https://ryuya-dot-com.github.io/mfrmr/reference/describe_mfrm_data.html).
Inspect score spread and residual patterns within each rater and
criterion in [the diagnostic
summary](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.html).
These checks describe the available data. They cannot identify why
ratings are missing or how many distinct abilities the rubric measures.

For additive MML RSM and PCM fits, compare the first residual eigenvalue
with simulated refits on the retained rows using
[`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md).
Compare same-rater and different-rater residual correlations on the same
performances with the same refits. Review the contributions and shared
ratings before interpreting a contrast. For a shared impression across
criteria, use [the model
comparison](https://ryuya-dot-com.github.io/mfrmr/reference/compare_mfrm.html)
to examine how accounting for this dependence changes person scores and
rater contrasts on the same performances. Use [paired classification
probabilities](https://ryuya-dot-com.github.io/mfrmr/reference/classification_table.html)
to estimate the benefits and risks of assigning an additional judge at a
given initial score under conditional independence.

Multidimensional GMFRM and joint response and missingness models for
nonignorable missing data are planned for research after 0.5.0.

## Version 0.4.1

For an ordinary JML rating scale or partial credit model,
[`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
reports a specified difference between raters or panels, its standard
error and the performances the raters scored in common. When the ratings
leave the difference unidentified or allow it to grow indefinitely, the
result includes the reason for withholding it. [Release
notes](https://ryuya-dot-com.github.io/mfrmr/news/index.html) · [Facet
contrasts](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.html)

For planning with calibrated panels,
[`mfrm_plan_comparison()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_plan_comparison.md)
places observed-score D-Study coefficients (`G`, `Phi`, and `SEM`)
beside latent-scale test information, conditional standard error at a
cut score, and expected rubric scores on the same named assignments, and
[`simulate()`](https://rdrr.io/r/stats/simulate.html) generates
model-based responses on supplied designs. For operational scoring
across waves,
[`mfrm_calibration_bundle()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md)
and
[`score_mfrm_bundle()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md)
freeze a versioned calibration and record input and output fingerprints
in reports.
[`mfrmr_output_guide()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr_output_guide.md)
and
[`export_facets_tables()`](https://ryuya-dot-com.github.io/mfrmr/reference/export_facets_tables.md)
map and export FACETS Tables 7, 13, and 14. [Plan
comparison](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_plan_comparison.html)
· [Fixed-calibration
scoring](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.html)

When several criterion marks share an essay, rating occasion, or nested
performance hierarchy,
[`fit_mfrm_testlet()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
and
[`mfrm_testlet_batch_fit()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
estimate 1-stage (`Person -> Block`, such as within-performance rater
halo or essay dependence) and 2-stage hierarchical
(`Person -> Block1 -> Block2`, such as `Person -> Task -> Rater`)
random-testlet `RSM` and `PCM` models by dimension-reduced marginal
maximum likelihood. They report observed-information and
person-clustered sandwich covariances, signed facet contrasts via
[`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md),
testlet-marginalized `FairM` intervals, examinee posterior intervals,
and held-out block log-predictive scores via
[`predict()`](https://rdrr.io/r/stats/predict.html).

Separating examinee ability from block variation requires repeated
blocks per person and repeated ratings within blocks. If each person
provides only one essay, the data cannot separate stable ability from
the effect of that essay. An additive model can still adjust scores for
the observed fixed facets. The simulation compares both models on the
same ratings for coverage of new examinees’ scores, estimation of rater
severity and prediction of a further judge or task. [Hierarchical
testlet
calibration](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.html)
· [Hierarchical RSM and PCM
study](https://github.com/Ryuya-dot-com/mfrmr/blob/main/inst/validation/testlet-rsm/hierarchical/README.md)
· [Essay prediction
study](https://github.com/Ryuya-dot-com/mfrmr/blob/main/inst/validation/testlet-rsm/essay-study/README.md)

## Version 0.4.0

The 0.4.0 source package and installation instructions are available
from [GitHub Releases](https://github.com/Ryuya-dot-com/mfrmr/releases).

Version 0.4.0 changes some default calibrations, so the same script can
give different estimates, person scores and likelihoods:

- With the usual centered facets and steps, RSM and PCM fits by MML
  estimate the mean and SD of the person distribution. Pass
  `population_sd = 1` and omit `population_formula` to reproduce the
  0.3.2 population assumption.
- An anchored element or group mean sets the origin of its facet.
- In GMFRM, anchors, the person distribution or slope constraints
  identify the scale. Linking carries the baseline slope and rubric
  settings to the next wave. A convergence or readiness flag describes
  the fitted solution. Different starting slopes can lead to distinct
  local maxima on the same ratings.
- Model comparisons check that likelihoods are comparable. For MML, BIC
  counts independent people. Batch fits and reports trace the ratings
  used back to input rows.

The release notes explain which analyses to refit and how to recover the
earlier population and centering assumptions. The calibration help
explains how to assign slope families to selected facets and how to
interpret their scale. [Release
notes](https://ryuya-dot-com.github.io/mfrmr/news/index.html) ·
[Calibration
help](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.html)

In 0.4.0,
[`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
also accepts a named facet formula. For example,
`~ Rater + Task + Rater:Group` estimates rater-specific group
differences with the overall group effect fixed at zero. [Worked
guide](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-workflow.html)

**Interpreting rater differences.** When one rater scores several
criteria on the same performance, even person-clustered intervals can be
too narrow. Short panels can inflate ordinary JML rater contrasts.
Compare flagged elements with the original ratings and the scoring
assignment. [Assessment
guide](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-assessment.html)

## Longer-term research on ratings and speaking tasks

1.  **Distinguish rater discrimination from local variance in GMFRM.**
    Determine whether slope estimates and within-performance testlet
    variance can be separated under realistic rater assignments before
    offering slope-based comparisons under local dependence.
2.  **Paired speaking and interactional competence.** For the same
    number of ratings, which tells us more about a learner’s performance
    with a new partner: a second judge scoring the same conversation, or
    a second conversation with another partner? This question can be
    studied with unit slopes. If the intended score describes the pair,
    their jointly achieved performance matters in its own right. Unlike
    [`fit_mfrm_testlet()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md),
    which integrates blocks within each person independently, modelling
    a session effect shared by both speakers requires linking different
    examinees’ scores.

### Research planned after 0.5.0

- **Multidimensional GMFRM.** Start with two prespecified domains and
  ask whether their scores add information beyond the total and whether
  they can be distinguished for a person rated by the same panel.
  [Haberman, 2008](https://doi.org/10.3102/1076998607302636)
- **Joint modeling of responses and nonignorable missingness (MNAR).**
  Separate unassigned cells from planned ratings that are missing.
  Evaluate which assumptions identify the response and missingness
  processes and how sensitive estimates and intervals are to those
  assumptions.
- **Ordered rating scales.** We will investigate cumulative and
  sequential logits as alternatives to adjacent-category models. Does
  the rubric ask whether a performance reaches a given score, or whether
  it passes the next stage after reaching the previous one? For each
  candidate we will check category probabilities, agreement in the
  binary case, recovery of known parameters and interval coverage when
  upper scores are rare. These are research questions for measurement
  models. The existing logistic DFF screen compares groups on a fitted
  assessment.

### Other planned work on model choice, new-rater uncertainty and field applications

- **Choosing a step, testlet, and slope structure.** Decide when shared
  steps, criterion-specific steps, nested testlet effects, or
  discrimination on one facet improve prediction, interval coverage, or
  a cut-score decision, using held-out ratings, new examinees, decision
  error and interval availability. A methods guide is the intended
  result.
- **Projecting uncalibrated new raters.** Extend known-panel planning
  with a first-order severity-variance projection for newly sampled
  uncalibrated raters before evaluating crossed random-effects
  predictions. Assignment search for ratings not yet collected belongs
  to the separate `mfrmplanr` project.
- **Field examples.** Apply the rater-feedback workflow to an assessment
  with recoverable score records and assignments.

Features available in 0.3.2

## Public architecture in `mfrmr 0.3.2`

`mfrmr 0.3.2` provides direct numerical functions and standard R S3
generics ([`predict()`](https://rdrr.io/r/stats/predict.html),
[`coef()`](https://rdrr.io/r/stats/coef.html),
[`vcov()`](https://rdrr.io/r/stats/vcov.html),
[`confint()`](https://rdrr.io/r/stats/confint.html),
[`anova()`](https://rdrr.io/r/stats/anova.html),
[`plot()`](https://rdrr.io/r/graphics/plot.default.html),
[`fitted()`](https://rdrr.io/r/stats/fitted.values.html),
[`residuals()`](https://rdrr.io/r/stats/residuals.html),
[`logLik()`](https://rdrr.io/r/stats/logLik.html),
[`AIC()`](https://rdrr.io/r/stats/AIC.html),
[`BIC()`](https://rdrr.io/r/stats/AIC.html),
[`nobs()`](https://rdrr.io/r/stats/nobs.html),
[`summary()`](https://rdrr.io/r/base/summary.html), and
[`print()`](https://rdrr.io/r/base/print.html)), backed by a unified C++
engine (`cpp11`):

- **Design & connectivity:**
  [`describe_mfrm_data()`](https://ryuya-dot-com.github.io/mfrmr/reference/describe_mfrm_data.md),
  [`check_mfrm_connectivity()`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.md),
  [`load_mfrmr_data()`](https://ryuya-dot-com.github.io/mfrmr/reference/load_mfrmr_data.md)
- **Measurement & longitudinal drift:**
  [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
  [`fit_mfrm_drift()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_drift.md),
  [`mfrm_batch_fit()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_batch_fit.md),
  [`compare_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/compare_mfrm.md),
  [`compute_information()`](https://ryuya-dot-com.github.io/mfrmr/reference/compute_information.md),
  [`apply_empirical_bayes_shrinkage()`](https://ryuya-dot-com.github.io/mfrmr/reference/apply_empirical_bayes_shrinkage.md)
- **Diagnostics, Fair(M), bias, DFF, & classification:**
  [`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md),
  [`fair_average_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/fair_average_table.md),
  [`estimate_bias()`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md),
  [`analyze_dff()`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md),
  [`compute_person_fit_indices()`](https://ryuya-dot-com.github.io/mfrmr/reference/compute_person_fit_indices.md),
  [`classification_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/classification_table.md),
  [`interrater_agreement()`](https://ryuya-dot-com.github.io/mfrmr/reference/interrater_agreement.md)
- **Equating & scale linking:**
  [`make_anchor_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/make_anchor_table.md),
  [`anchor_to_baseline()`](https://ryuya-dot-com.github.io/mfrmr/reference/anchor_to_baseline.md),
  [`detect_anchor_drift()`](https://ryuya-dot-com.github.io/mfrmr/reference/detect_anchor_drift.md)
- **Generalizability & Decision Studies:**
  [`mfrm_g_study()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md),
  [`mfrm_d_study()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_d_study.md)

The same package provides:

- Single-call
  ([`mfrm_analysis()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md))
  and pipeable
  ([`mfrm_workflow()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_workflow.md)
  \|\>
  [`step_mfrm_measure()`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_measure.md)
  \|\>
  [`step_mfrm_gtheory()`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_gtheory.md)
  \|\>
  [`step_mfrm_diagnose()`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_diagnose.md))
  orchestration across all three pillars,
- [`tidy()`](https://ryuya-dot-com.github.io/mfrmr/reference/tidy.md),
  [`glance()`](https://ryuya-dot-com.github.io/mfrmr/reference/glance.md),
  and
  [`augment()`](https://ryuya-dot-com.github.io/mfrmr/reference/augment.md)
  tibble extractors, and
- Reproducible APA-style Markdown, HTML, and optional `docx` /
  `flextable` / `kableExtra` reports
  ([`render_mfrm_report()`](https://ryuya-dot-com.github.io/mfrmr/reference/render_mfrm_report.md),
  [`format_mfrm_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/format_mfrm_table.md)).

External-software wrapper functions (`TAM`, `ACER ConQuest`, and
`FACETS` file importers/exporters) were removed in `0.3.2` to keep the
core package lean, self-contained, and fast.

## Supported measurement models and estimation paths (`0.3.2`)

The **Generalized Many-Facet Rasch Model (GMFRM)** extends the ordinary
many-facet Rasch model by estimating discrimination. Following Uto and
Ueno (2020), `mfrmr` uses this name for the supported many-facet GPCM
and its shared-step rating-scale form (many-facet RS-GPCM). Select
`model = "GPCM"` and specify which facets carry discrimination and
steps.

| Response model | Supported estimators in [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md) | Scope and inferential notes |
|----|----|----|
| Rating Scale (`RSM`) & Partial Credit (`PCM`) | `"MML"` (fixed or estimated normal population, `population_formula` latent regression, `EAP` and Warm’s `WLE`), `"JML"`, `"JML_jeffreys"` (Jeffreys/Firth penalized JML with exact Block-Schur inverse-information `ModelSE` and `RealSE`), and `"CML"` (elementary symmetric polynomials with conditional covariance and `WLE`) | Supports fixed/group anchors (`anchors`, `group_anchors`), affine `step_constraints` (fixed values and shared thresholds with Wald, sandwich, and 1D profile `confint(..., se_type = "profile")` plus [`anova()`](https://rdrr.io/r/stats/anova.html) LRTs), declarative `category_support`, and linear explanatory `facet_formulas` + `facet_data`. |
| GMFRM with discrimination by one facet | `"MML"` and `"JML"` (`EAP` and Warm GPCM `WLE`) | One `slope_facet` with geometric-mean-one identification (`sum(log(alpha)) = 0`), optional log-normal regularization (`control = list(slope_prior_sd = ...)`), `"full_predictor"` or `"ability_only"` slope placement, observed and person-clustered sandwich SEs, and nested LRTs against `PCM`/`RSM` via [`anova()`](https://rdrr.io/r/stats/anova.html). |
| GMFRM with discrimination by two facets | `"MML"` (`EAP` and Warm GPCM `WLE`) | Two named `slope_facet` columns with `spec = list(slope_reference = ...)` naming the reference facet whose slopes have geometric mean one (`Uto & Ueno, 2020`). Verify local Hessian conditioning ([`vcov()`](https://rdrr.io/r/stats/vcov.html)) and category exposure before interpreting small-sample slope intervals. |
| Dynamic Markov rater-severity drift | [`fit_mfrm_drift()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_drift.md) (`"PCM"` or `"RSM"`) | Non-Bayesian Laplace-marginalized Empirical Bayes (`Louis, 1982`; `Kass & Steffey, 1989`; adapted from `Uto, 2023`) across ordered rating occasions (`time`), propagating log-drift-SD uncertainty into `TotalSE` alongside `ConditionalSE`. |

## Assessment planning (`G-Study` and `D-Study`)

Keep latent-scale IRT/MFRM conditional precision and classical
observed-score generalizability distinct:

Henderson component covariance uses the actual assignment pattern and a
Gaussian plug-in model; Satterthwaite and delta intervals are
approximate, especially near variance boundaries. Unidentified component
systems are rejected. Model inference readiness is reported separately
from optimizer convergence, and weighted common reference-plan scores
are conditional plug-in predictions. Use `fair_se = TRUE` for
original-scale intervals conditional on the calibration and reference
plan.

| Planning question | Public route | What the comparison supports |
|----|----|----|
| Precision for **known calibrated** rater/task panels | [`compute_information()`](https://ryuya-dot-com.github.io/mfrmr/reference/compute_information.md) and `plot(..., type = "information")` | Conditional test information and `SEM(theta)` over the logit continuum under observed or planned calibrated exposures. Does not propagate calibration uncertainty or predict uncalibrated raters. |
| Sample-size allocation for **raters/tasks sampled from a future population** | `mfrm_g_study(..., method = "urgenova")`, [`mfrm_d_study()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_d_study.md), [`confint()`](https://rdrr.io/r/stats/confint.html), and [`plot()`](https://rdrr.io/r/graphics/plot.default.html) | Crossed, nested (`nesting = c(Child = "Parent")`), and multivariate composite (`scores`, `weights`) Henderson Method 1 variance components, projected relative `G` and absolute `Phi`, and Satterthwaite / delta-method intervals (`Brennan, 2001`). |

## Rater diagnostics, bias, DFF, and visualizations

- **Rater fit and fair averages:**
  [`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md)
  and
  [`fair_average_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/fair_average_table.md)
  report `Infit`/`Outfit` `MnSq` and Wilson-Hilferty `ZSTD`,
  separation/reliability (using the Bayesian EAP variance decomposition
  under `MML`), `ModelSE` vs misfit-inflated `RealSE`, and
  reference-panel `FairM` alongside raw `ObsAvg`.
- **Pairwise bias
  ([`estimate_bias()`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md)):**
  The default `df_method = "facets"` uses the von Davier correction and
  truncates the result to an integer for the RajuSA-Welch test.
  `df_method = "classical"` uses the untruncated Welch-Satterthwaite
  approximation. FACETS introduced the correction in 4.3.3 and the Table
  14 name in 4.5.2. [FACETS version
  history](https://www.winsteps.com/facgood.htm) · [Degrees of
  freedom](https://www.winsteps.com/facetman64/t-statistics.htm)
- **Differential facet functioning
  ([`analyze_dff()`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md)):**
  Supports parallel warm-started C++ split-element `"mml_lrt"` (with
  optional latent-regression group-impact adjustment and sandwich SEs),
  `"cml_lrt"`, `"raju_welch"`, Mantel-Haenszel (`"mh"`), and ordinal
  logistic (`"logistic"`) tests.
- **Unified `ggplot2` graphics
  ([`plot()`](https://rdrr.io/r/graphics/plot.default.html)):** All
  [`plot()`](https://rdrr.io/r/graphics/plot.default.html) methods
  return editable `ggplot` objects (omitting canvas titles/footnotes by
  default and storing notes in `attr(p, "mfrm_notes")`) using
  color-vision-safe `"okabe_ito"`, `"viridis"`, or strict `R == G == B`
  `"monochrome"` palettes paired with distinct point shapes and line
  types.

## Bayesian estimation

mfrmr does not import Bayesian posterior bundles or generate Stan or
brms models. Bayesian estimation and its R interface are developed in
the separate `BayesianMGMFRM.jl` project. A future `mfrmr` integration
would read compatible results from that interface. Existing bundles
should be read with the version of the software that created them.

The planned interface will preserve posterior draws and enough model
metadata to check that the parameterization matches the supported
`mfrmr` scoring and reporting methods. Initial support will focus on
explicitly matched unidimensional models. Prediction and diagnostics
will be available only where the imported model and observed-rating data
support their interpretation; multidimensional models will need
dimension-aware summaries and plots.

## Future research candidates

New model families are introduced only after identification rules,
independent numerical reference checks, and finite-sample inferential
properties are established:

- **Rating-process and scoring-time models:** Joint review of rating
  outcomes and rater/examinee timing processes without duplicating
  single-event durations across multiple analytic criteria.
- **Graded response models:** Cumulative-link ordinal alternatives kept
  distinct from adjacent-category `RSM`/`PCM`/`GPCM`.

## References

- Brennan, R. L. (2001). *Generalizability Theory*. Springer.
  <https://doi.org/10.1007/978-1-4757-3456-0>
- Eckes, T. (2015). *Introduction to Many-Facet Rasch Measurement* (2nd
  ed.). Peter Lang. <https://doi.org/10.3726/978-3-653-04844-5>
- Haberman, S. J. (2008). When can subscores have value? *Journal of
  Educational and Behavioral Statistics*, 33(2), 204-229.
  <https://doi.org/10.3102/1076998607302636>
- Linacre, J. M. (1989). *Many-Facet Rasch Measurement*. MESA Press.
- Raju, N. S. (1990). Determining the significance of estimated signed
  and unsigned areas between two item response functions. *Applied
  Psychological Measurement*, 14(2), 197-207.
- Uto, M. (2023). A Bayesian many-facet Rasch model with Markov modeling
  for rater severity drift. *Behavior Research Methods*, 55, 3910-3928.
  <https://doi.org/10.3758/s13428-022-01997-z>
- Uto, M., & Ueno, M. (2020). A generalized many-facet Rasch model and
  its Bayesian estimation using Hamiltonian Monte Carlo.
  *Behaviormetrika*, 47, 469-496.
  <https://doi.org/10.1007/s41237-020-00115-7>
- Warm, T. A. (1989). Weighted likelihood estimation of ability in item
  response theory. *Psychometrika*, 54(3), 427-450.
