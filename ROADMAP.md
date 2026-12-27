# mfrmr roadmap

## In development for 0.4.19

This development version builds on 0.4.18. To check a saved analysis,
compare the original calibration version with the version reading it.
See `?mfrmr_migration` before regenerating reports.

Compare the saved cutoff rules, group screening counts and interval
basis before acting on a regenerated report. Use the getting-started
guide for examples with writing, recordings, pairs, group comparisons
and repeated assessments. Short rating panels can yield unreliable
intervals even when estimation converges.

Highlights since the `0.4.5` release include the following changes.

- **Shared performances and repeated assessments (0.4.17).** Count
  direct rater pairs at the person and response levels. Check whether
  removing all common performances leaves separate panels. Inspect
  unscored substitutes in paired tasks, references shared over time
  and the number of raters with evidence to assess drift.
- **D-study targets (0.4.16).** Save separate targets for relative
  standing and absolute decisions. The default of 0.80 for each is
  illustrative. Compare projections side by side, one at a time or
  overlaid. A change of reference in a figure leaves the saved
  recommendations intact.
- **Allocation and panel comparisons (0.4.16).** Explicit D-study
  plans use the fitted design and numeric weights. `PairG` accounts
  for differing assignments in raw score differences. REML checks
  whether its variance components can be separated. MML facet
  contrasts flag reliance on one person and withhold the affected
  person-clustered inference.
- **Two-group latent regression (0.4.15 and 0.4.16).**
  `mfrm_group_contrasts()` compares mean ability for a fixed panel of
  raters under an additive RSM fitted by MML with one numeric covariate
  and an optional group-by-covariate interaction. Specify a primary
  comparison and choose pointwise or Bonferroni-adjusted intervals.
  A joint check of the regression and facet design withholds sandwich
  results for contrasts that depend on one examinee. Splitting raters
  by group adds a sensitivity comparison with the original calibration.
  Assessment reports distinguish withheld comparisons and document
  the software versions used for the calibration, any refit and the report.
- **Scoring and decisions (0.4.14).** Warm scoring compares weighted
  likelihood maxima and withholds tied solutions. Testlet scoring matches
  both interaction levels and counts people with no usable ratings as
  pending. With designated DFF anchors, reporting thresholds leave the
  common scale unchanged.
- **Design-bridge diagnostics, small-sample sandwich DFF, partial contrasts,
  and performance (0.4.14).** `check_mfrm_connectivity()` and `MML` readiness
  detect extreme-only person bridges; `analyze_dff(method = "mml_lrt")` exposes
  approximate count-based *F* / *t* sandwich inference and cluster-based purification for
  both two-group and multi-group designs; `estimate_bias(method = "joint")`
  reports cell-level `EffectivePersons` and `LowSupport`;
  `mfrm_contrasts(..., readiness_scope = "partial")` recovers non-separated
  contrasts under isolated boundary separation; `plot(..., type = "anchors")`
  visualizes one-step anchor displacement; `tidy.mfrm_testlet()` adds
  `"population"`, `diagnose_mfrm()` allows omitting `criterion_facet`, and
  sparse REML profile-likelihood intervals are warm-started and accelerated.

- **Multi-group DFF, anchor purification, and operational guides (0.4.13).**
  `analyze_dff()` supports 3+ groups with omnibus testing, protected
  multiplicity-adjusted pairwise follow-ups, person-clustered sandwich Wald
  tests (`SandwichStat`, `SandwichP`) for multi-group `mml_lrt`, and stepwise
  `purify` / free-baseline `anchor_levels` for split-element LRTs. Guides and
  vignettes now walk through `GPCM`/testlet classification tables
  (`$eap_normal`), frozen testlet scoring bundles, and multi-group DFF.

- **Classification accuracy and frozen scoring for `GPCM` and testlet models.**
  `classification_table()` supports `GPCM` and one-/two-stage `mfrm_testlet`
  calibrations (with block-integrated summed-score PMFs, block-shrunk
  effective information, offset-based `severity_shift`, and integral-MAP
  `$eap_normal` shrinkage approximations for both `mfrm_testlet` and
  single-population `MML` `EAP` fits). `mfrm_calibration_bundle()`,
  `score_mfrm_bundle()`, and `render_mfrm_report()` support frozen
  `mfrm_testlet` EAP scoring with pre-readiness input validation,
  zero-variance guards, SHA-256 verification, and `leave_one_out` sensitivity
  checks. Multi-facet `GPCM` requires explicit `slope_facet`, and
  boundary-separated or origin-shifted elements are masked consistently across
  summaries, tables, and reports.

- **Streamlined public API and reporting.** `mfrm_analysis()` groups optional
  settings under `measure`, `gtheory`, and `diagnose` lists while keeping
  positions 1–7 identical to `0.3.2`; `diagnose_mfrm()` attaches `$person_fit`
  (`lz*` for unpenalized `JML`, uncorrected `lz` for `MML`/`EAP`);
  `export_facets_tables()` adds `format = "list"` with auto-sized Excel columns
  and 3-decimal display; `format_mfrm_table()` adds `engine = "data.frame"`;
  simulation batch engines are grouped separately; FACETS column mappings and
  normal-metric (`D = 1.7`) rescaling moved into the guides; `tidymfrm()` and
  `apply_empirical_bayes_shrinkage()` emit deprecation warnings; and the
  unreleased `anonymize` argument on `render_mfrm_report()` was removed.

- **Pre-estimation safety and international input.** Core estimation functions
  stop before optimization when an inferred rating scale contains suspected
  undeclared missing-value codes (such as `99` or `999`) or excessive sparse
  categories; character IDs read by `read.csv()` without encoding marks (such
  as Japanese names) sort safely across platforms; `fit_mfrm_drift()` warns on
  near-boundary and all-extreme raters without duplicate warnings inside
  `mfrm_analysis()`; and `summary(fit)` lists every all-maximum and
  all-minimum level.

- **Anchor, interaction, and testlet GPCM parity.** `fit_mfrm()` accepts
  individual person/script ability anchors (`Facet = "Person"`) in ordinary
  unpenalized `RSM`/`PCM` `MML` calibrations. `fit_mfrm_drift()` estimates
  cohort ability mean and SD by default (`person_mean = NULL, person_sd = NULL`,
  with exact Wave-1 sum-to-zero centering when unanchored) and accepts
  `anchors` for time-invariant facets and Wave-1 rater baselines (with workflow
  forwarding from `step_mfrm_measure()` and `mfrm_analysis()`).
  `fit_mfrm_testlet()` and `mfrm_testlet_batch_fit()` add `model = "GPCM"`
  (with `"full_predictor"` and `"ability_only"` slopes), `group_anchors`,
  `positive_facets`, zero-margin `facet_interactions` (`"strict"` /
  `"observed_cells"`), exact profile-likelihood variance CIs
  (`interval = "profile"`), and `predict(..., type = "decision")`.
  `mfrm_workflow()`, `step_mfrm_measure()`, and `mfrm_analysis()` accept
  `testlet` for companion halo auditing and decision-flip comparisons.
- **Default MML workflow and complete option forwarding.** `mfrm_analysis()`
  and `step_mfrm_measure()` now accept the full set of `fit_mfrm()` modeling
  options (`anchors`, `group_anchors`, `weight`, `formula`,
  `facet_interactions`, `step_formula`, `missing_codes`, `spec`, `control`),
  and introductory guides align with the default `MML` estimator.
- **Fair average Wright maps.** `plot(..., type = "wright")` defaults to
  `person_fill = "fair_average"` with dark neutral facet and step markers.
- **Scoring and decision layer separation.** `fit$person$MeasureState`,
  three-layer denominators (`DecisionEligible`, `FiniteMeasureCount`,
  `PendingCount`), exact posterior exceedance and profile likelihood ratio /
  discrete boundary tail probabilities, `EAP` vs `WLE` shrinkage audits, and
  `control = list(facets_compat = TRUE)` for `FACETS` `Xtreme = 0.3` tables.
- **Sparse REML G-theory and arbitrary-plan D-study.** `mfrm_g_study()` adds
  `method = "reml"` (supporting missing, unbalanced, nested, replicated, and
  fixed-facet designs with boundary-zero profile-likelihood intervals and PSD
  multivariate components). `step_mfrm_gtheory()` and `mfrm_analysis()` add
  `g_method = "auto"`, and `mfrm_d_study(..., plan = ...)` evaluates arbitrary
  allocation plans with per-person SEMs.
- **Localized readiness and interaction missing-cell policies.** `fit_mfrm()`
  attaches `local_readiness`, `ElementStatus`, and `ComponentId`;
  `spec = list(interaction_policy = ...)` adds `"observed_cells"` and
  `"regularized"`; and `diagnose_mfrm()` / `step_mfrm_diagnose()` add
  `readiness_scope = "partial"` for component-scoped screening.
- **Consistent API, S3 coverage, and diagnostics.** Unified `level` and
  `missing` argument conventions, `dff_min_obs = 10L`, expanded S3 methods
  across `tidymfrm`, `mfrm_fit`, `mfrm_gtheory`, `mfrm_testlet`, and
  `mfrm_drift`, `check_mfrm_connectivity(pair_plan = plan)`, and thread-safe
  C++ interruption.
- **Revisit an earlier analysis.** See `?mfrmr_migration` for changes to
  defaults and `?mfrmr_messages` for steps to take when a result is withheld.

## Available in 0.4.5

Version [0.4.5](https://github.com/Ryuya-dot-com/mfrmr/releases/tag/v0.4.5)
supports additive and pair-specific category steps for raters and criteria
in selected MML models. The [worked example](https://ryuya-dot-com.github.io/mfrmr/articles/two-facet-steps.html)
shows how to compare these models and inspect threshold uncertainty.

## Before the next stable release

- Reproduce worked examples from the rating rows through decisions,
  figures and reports. Check migration from 0.3.2 and 0.4.5, saved
  calibrations, defaults and compatibility with companion software.
  The next planned stable release is 0.5.0, subject to these checks.

## Open questions

- **Group assessment.** When can individual and shared variation be
  estimated separately? How much does a second conversation help
  distinguish a persistent pair effect from an effect specific to one
  conversation? See
  [Jin and Eckes (2024)](https://doi.org/10.1111/jedm.12375) for the
  group assessment model.
- **Population assumptions.** How much uncertainty remains in rater
  comparisons after adjusting for differences between examinee groups?
- **New raters.** How does uncertainty change when someone outside the
  original panel scores a performance?

Early work on crossed random effects uses binary ratings to compare
predictions for returning and new raters. Extension to actual scoring
designs and uncertainty near zero variance still need study. Hierarchical
rater models require evidence that the repeat ratings identify the
parameters of interest. These studies are separate from the 0.5.0
release criteria. No release date is set.

## Reproducing an analysis

Save the package version, rating assignments, score bounds, anchors,
estimator and population settings. Check `packageVersion("mfrmr")` in R
and consult the [release history](https://ryuya-dot-com.github.io/mfrmr/news/index.html)
for changes affecting your results.
