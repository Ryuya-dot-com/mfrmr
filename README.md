# mfrmr <img src="man/figures/logo.png" align="right" height="104" alt="mfrmr package hex logo" />

How much do raters differ in severity when they assess comparable
performances? `mfrmr` fits many-facet Rasch models in R to estimate
examinee ability, rater severity and criterion difficulty on a common
logit scale.

[Getting started](https://ryuya-dot-com.github.io/mfrmr/articles/get-started.html) · [Visual gallery](https://ryuya-dot-com.github.io/mfrmr/articles/visual-gallery.html) · [All guides](https://ryuya-dot-com.github.io/mfrmr/articles/index.html)

## Installation

Run `install.packages("mfrmr")` for the current CRAN release (`0.3.2`).
The latest tagged GitHub release is `0.4.5`. R-universe builds from `main`.
Check `packageVersion("mfrmr")` to identify the version installed locally.
This guide describes the `0.4.19` development version. See `?mfrmr_migration`
before comparing new scores with an earlier calibration.

## Quick start

Fit a rating scale model (`RSM`) to 282 ratings of 48 examinees on three
criteria using the package default estimator, marginal maximum likelihood
(`MML`), which estimates the latent cohort ability distribution. Add
`method = "JML"` when matching `FACETS`.

```r
library(mfrmr)

ratings <- load_mfrmr_data("example_operational")
wf <- mfrm_analysis(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "RSM",
  rating_min = 1, rating_max = 4
)

glance(wf)[c("connected", "converged", "inference_status")]
tidy(wf, "raters")[c("term", "estimate", "std.error", "infit_mnsq")]
plot(wf, type = "wright")
```

**Read the status first.** Here the design is connected, the model
converged and the inference status is `"ready"`. If any check fails,
inspect `summary(wf)` and the rating assignments before comparing raters.

**Read the rater table.** In this example, a higher estimate means
stricter scoring. Infit describes how closely ratings follow model
expectations. A strict rater can still be consistent.

<img src="man/figures/readme-wright.png" alt="Wright map comparing the locations of 48 examinees, six raters, three criteria and category steps. Person histogram tiles are coloured by expected Fair average score, while rater, criterion and step markers use dark neutral shapes without colour encoding." width="100%" />

## Which function should I use?

Start with `mfrm_analysis()` unless your design specifically requires one of the specialized entry points below.

| What you want to do | Function | Key note |
| --- | --- | --- |
| Complete analysis in one call (fit, G-study, diagnostics, plots, report) | `mfrm_analysis()` | Default `RSM` + `MML`; forwards modeling options plus optional `occasion` drift and `testlet` halo audits |
| Reuse one calibrated fit while varying diagnostics or cut scores | `mfrm_workflow()` + `step_mfrm_*()` | Avoids refitting when tweaking screening thresholds or G-study roles |
| Direct model fitting or custom downstream scripts | `fit_mfrm()` | Returns an `mfrm_fit` object supporting `coef()`, `vcov()`, `confint()`, `predict()`, `tidy()`, and `mfrm_contrasts()` |
| Dependent ratings within performances (random testlet effects) | `fit_mfrm_testlet()` | Models one- or two-stage random blocks within persons (`RSM` / `PCM` / `GPCM`) with `anchors`, `group_anchors`, and `facet_interactions` |
| Dynamic rater severity drift across ordered waves | `fit_mfrm_drift()` | Laplace empirical Bayes Markov drift estimating cohort mean/SD by default, with optional facet and Wave-1 rater `anchors` |
| Audit connectivity, missing rosters, or fixed-pair schedules before fitting | `check_mfrm_connectivity()` | Pass `pair_plan = plan` (with both `rating_min` and `rating_max` for observed data) for paired tasks |

### When to change a default

- **Matching `FACETS` output?** Add `method = "JML", control = list(facets_compat = TRUE)` to match `FACETS` `Xtreme = 0.3` tables (while still tagging adjusted extremes in `MeasureState` and evaluating cut-score uncertainty without the arbitrary `0.3` Wald SE).
- **Individual decisions near a cutoff?** With `MML`, compare the default `EAP` with `person_score = "WLE"` to assess sensitivity to shrinkage toward the cohort mean. Review `EAP_WLE_Discordant` and `ExtremeShrinkageReversal`. When distinct maxima tie, WLE withholds the score and decision.
- **Unbalanced, nested, or fixed-facet G-theory?** Use `mfrm_g_study(..., method = "reml")` for sparse-matrix REML with missing cells, fixed facets, boundary-zero profile-likelihood intervals, and positive-semidefinite multivariate components. In workflows, `g_method = "auto"` selects REML for incomplete, nested or replicated designs with declared fixed facets. Pass `plan = ...` to `mfrm_d_study()` to evaluate incomplete-block or partial double-scoring plans.
- **How many ratings per person?** Set `target_g` for relative standing and `target_phi` for absolute decisions in `mfrm_g_study()` or `step_mfrm_gtheory()`. Both default to 0.80. Choose values that suit the intended use. `plot(wf, "dstudy")` shows the two projections separately. Use `view = "Phi", target_phi = .85` in that plot to preview a different absolute target while keeping the saved recommendations.
- **Criteria use different rating-scale step spacings?** Add `model = "PCM", step_facet = "Criterion"`.
- **Estimating discrimination slopes (GMFRM)?** Add `model = "GPCM", slope_facet = "Criterion"`.
- **Rubric endpoints never appeared in your sample?** Always pass `rating_min` and `rating_max` explicitly so the scale does not shrink silently.
- **Unassigned interaction cell, isolated extreme rater, or disconnected panels?** Use `spec = list(interaction_policy = "observed_cells")` (or `"regularized"` for `MML`/`JML`) to prevent a single missing interaction cell from blocking `Fair(M)` and unaffected predictions, and inspect `ElementStatus` / `ComponentId` with `readiness_scope = "partial"` in `diagnose_mfrm()` or `step_mfrm_diagnose()` to screen healthy raters within each connected component.
- **Read pass decisions.** With cutoffs, `plot(wf, "persons")` rings pending cases. For exact counts use `attr(plot(wf, "persons", draw = FALSE), "cut_table")`. Check `Target` in the data of the QC plot to trace a review flag.
- **Compare latent group means.** Use `plot(wf, "group_contrasts", group_contrasts = request)` with the same request as in `summary(wf)`. See `?mfrm_group_contrasts` for the observed ranges, interval comparison and sensitivity to rater assumptions.
- **Solid histogram bars instead of Fair average colours on a Wright map?** Pass `person_fill = "constant"` to `plot(..., type = "wright")` (or add `fair_average = TRUE` to show both fill and numeric ruler).

## Choose your next step

- **Work through a study.** [Five practical examples](https://ryuya-dot-com.github.io/mfrmr/articles/get-started.html) cover essay pass decisions, shared recordings, fixed speaking pairs, group comparisons and rater training. [Compare interval coverage on short panels](https://ryuya-dot-com.github.io/mfrmr/articles/choosing-an-estimator.html) before relying on a nominal 95% interval.
- **Offline quick start.** Run `vignette("mfrmr-get-started", package = "mfrmr")` in R for a short walkthrough with data preparation, interpretation, real-data fixes, and a minimal reporting checklist.
- **Select a model.** [Compare estimators](https://ryuya-dot-com.github.io/mfrmr/articles/choosing-an-estimator.html) for calibration, population estimates or comparisons with FACETS.
- **Compare raters.** Examine the assignments with `check_mfrm_connectivity()`. For planned comparisons, `mfrm_contrasts()` is available in the [0.4.5 release](https://github.com/Ryuya-dot-com/mfrmr/releases/tag/v0.4.5) and later.
- **Plan or report an assessment.** [Browse the guides](https://ryuya-dot-com.github.io/mfrmr/articles/index.html) for generalizability studies, decision studies and reports.

## In development for 0.4.19

When revisiting a calibration, reproduce the original tables in the
original environment. Then open the saved workflow in 0.4.19 and check
`summary(wf)$migration` for the calibration and reading versions.
For a fit calibrated and saved by 0.4.18, these should be 0.4.18 and
0.4.19, respectively, when you read it with this version.
Refit separately with the same ratings, assignment, scale and scoring
rules. Follow `?mfrmr_migration` to compare unrounded estimates, intervals,
eligible counts and held decisions.

**Shared recordings (0.4.17).** If two listeners hear different recordings of the same script, a
shared script can overstate their overlap. Supply the recording ID in
`response_id` to `check_mfrm_connectivity()`. Compare `summary(x)$pair_counts`
with `summary(x, unit = "response")$pair_counts`. In either view,
`without_common` shows which raters remain connected after removing
every unit scored by all raters. For change over time, check the
shared references in `mfrm_change_estimates()` and the evaluated rater
count in `fit_mfrm_drift()` before interpreting flags.

This development version includes the following changes since `0.4.5`.

- **Group differences in mean ability (0.4.15 and 0.4.16).** After an RSM
  MML fit with `population_formula = ~ X * Group` or `~ X + Group`, use
  `mfrm_group_contrasts()` to compare groups at one pre-score, over a
  common distribution or with each group's own composition. Choose
  `primary` in advance. Intervals are pointwise by default. Optional
  `adjust = "bonferroni"` counts all rows, including withheld ones.
  Check overlap, dependence on a single examinee and which raters are
  assumed invariant. Results apply to this panel. See
  `?mfrm_group_contrasts` for an example and `analyze_dff()` for
  group differences in rater severity.

- **Extreme-only bridge detection, two-group sandwich DFF, partial contrasts,
  and anchor displacement plots (0.4.14):** `check_mfrm_connectivity()` and
  `MML` readiness detect extreme-only person bridges;
  `analyze_dff(method = "mml_lrt")` provides approximate count-based *F* / *t*
  sandwich inference and cluster-based purification for both two-group and multi-group
  designs; `estimate_bias(method = "joint")` reports `EffectivePersons` and
  `LowSupport`; `mfrm_contrasts(..., readiness_scope = "partial")` recovers
  non-separated contrasts under isolated boundary separation;
  `plot(..., type = "anchors")` visualizes one-step anchor displacement; and
  sparse REML profile-likelihood intervals are warm-started and accelerated.
- **Scoring and decisions (0.4.14).** Warm scoring compares weighted
  likelihood maxima and withholds tied solutions. Testlet scoring matches
  both interaction levels and counts people with no usable ratings as
  pending. With designated DFF anchors, reporting thresholds leave the
  common scale unchanged.
- **Multi-group DFF, anchor purification, and updated guides (0.4.13):**
  `analyze_dff()` supports three or more groups natively across all five
  methods with omnibus testing, protected pairwise follow-ups (`$pairwise`,
  `tidy(wf, "dff_pairwise")`), person-clustered sandwich Wald tests
  (`SandwichStat`, `SandwichP`) for multi-group `mml_lrt`, and `purify` /
  `anchor_levels` for split-element LRTs. Operational guides now cover
  `GPCM`/testlet `classification_table()` (`$eap_normal`), frozen
  `mfrm_testlet` bundles, and multi-group DFF workflows.
- **`GPCM` and testlet classification & frozen scoring (0.4.12):**
  `classification_table()` supports `GPCM` and one-/two-stage `mfrm_testlet`
  calibrations (including `$eap_normal` shrinkage approximations and
  offset-based `severity_shift`), and `mfrm_calibration_bundle()` supports
  frozen `mfrm_testlet` EAP scoring with pre-readiness validation and SHA-256
  checks. Multi-facet `GPCM` requires explicit `slope_facet`.

- **Readable summaries and explicit `PCM` steps:** `summary(wf)` prints a
  compact overview with facet and step tables instead of a raw list,
  `summary(fit)` prints `LogLik`, `AIC`, and parameter tables, and multi-facet
  `model = "PCM"` requires an explicit `step_facet` (or `step_formula`).
- **Cleaner public API:** `mfrm_analysis()` keeps positions 1–7 (`data` to
  `step_facet`) and groups optional settings under `measure`, `gtheory`, and
  `diagnose` lists (named legacy arguments via `...` are still forwarded).
  `diagnose_mfrm()` attaches `$person_fit` automatically (`lz*` for unpenalized
  `JML`, uncorrected `lz` for `MML`/`EAP`). `export_facets_tables()` adds
  `format = "list"`, and `format_mfrm_table()` adds `engine = "data.frame"`.
  `mfrmr_output_guide()` and `convert_mfrm_metric()` moved into the guides;
  `tidymfrm()` and `apply_empirical_bayes_shrinkage()` emit deprecation
  warnings; and `render_mfrm_report(anonymize = ...)` was removed (replace IDs
  in input data before fitting).
- **Advanced / simulation batch engines:** `mfrm_batch_fit()` and
  `mfrm_testlet_batch_fit()` are grouped separately under `?mfrm_batch_fit`
  and `?fit_mfrm_testlet`.
- **Pre-estimation scale check:** Core estimation functions stop before
  optimization when an inferred scale contains suspected undeclared missing
  codes (such as `99` or `999`) or excessive sparse categories. Leave missing
  ratings blank (`NA`) and specify `rating_min` and `rating_max` explicitly.
- **Locale-safe non-ASCII input:** character IDs read with `read.csv()` that
  lack encoding marks (such as Japanese names) sort cleanly across core
  functions without modifying caller encodings.
- **Clearer boundary reporting:** `fit_mfrm_drift()` warns on near-boundary
  and all-extreme raters, `mfrm_analysis()` avoids duplicate near-boundary
  warnings, and `summary(fit)` lists every all-maximum and all-minimum level.
- **One-stop workflow & Wright maps:** `mfrm_analysis()` and
  `step_mfrm_measure()` accept the full set of `fit_mfrm()` modeling options,
  introductory examples use the default `MML` estimator, and Wright maps colour
  person histogram tiles by Fair average by default (`person_fill = "constant"`
  for solid bars).
- **Upgrading from CRAN `0.3.2`?** Start with `?mfrmr_migration`, which
  separates settings reproducible via explicit arguments from intentional
  inference fixes. See `?mfrmr_messages` for withheld results.
- **Planning a paired task?** Use `check_mfrm_connectivity(pair_plan = plan)`
  to check a schedule with one individual task and one shared activity (pass
  `rating_min` and `rating_max` explicitly for observed ratings).

## Other versions and citation

For a specific version, download its source from [GitHub Releases](https://github.com/Ryuya-dot-com/mfrmr/releases)
and use `remotes::install_local()` with the archive path.

<details>
<summary>Install the R-universe source build from main</summary>

Building from source requires Rtools on Windows, Xcode Command Line Tools
on macOS, or a development toolchain such as `r-base-dev` on Debian or Ubuntu.

```r
install.packages("remotes")
src <- download.packages("mfrmr", destdir = tempdir(), type = "source",
                         repos = "https://ryuya-dot-com.r-universe.dev")
remotes::install_local(src[1, 2], upgrade = "never")
```

</details>

Run `citation("mfrmr")` in R for citation details. Methodological
development benefited from input by Atsushi Mizumoto and Taichi Yamashita.
