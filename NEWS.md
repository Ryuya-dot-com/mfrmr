# mfrmr 0.4.19

Unreleased.

- The migration guide shows how to distinguish the version that
  calibrated saved ratings from the version displaying the results.
  Opening an earlier fit leaves the calibration unchanged.

# mfrmr 0.4.18

Merged into the main branch without a release tag.

- Inspect `summary(x)$migration` on a fitted model or workflow to identify
  the original calibration, the current reader and any missing settings.
  Earlier tables may have used a different interval basis. Normal 95%
  plot limits now use the full quantile. Word tables retain the requested
  decimal places for measurements and rates across wide table sections.
- Cutoff tables distinguish finite measures, finite 95% model intervals,
  eligible decisions and pending cases. Recover the minimum rating count
  before reusing decisions from a workflow that lacks it.
- Earlier group screens keep recorded counts and identify missing rules.
  A saved D-study without target information labels 0.80 as a reference.
- See `?mfrmr_migration` for how to check what raters shared when
  revisiting a calibration with multiple recordings per script.

# mfrmr 0.4.17

Merged into the main branch without a release tag.

- **Check what actually links the raters.** With a retained graph,
  `summary()` counts pairs sharing a person or the same response.
  `without_common` removes all units assessed by every observed rater
  together. The components plot and workflow notes flag splits and
  raters left with no ratings when other units remain.
- **Keep unscored substitutes visible.** Fixed-pair audits retain these
  raters in the comparison denominator. A planned gap supplies neither
  a rating nor a substitute.
- **See which groups contributed.** Multi-group DFF reviews in saved
  workflows and reports now show the available counts per group and
  identify comparisons restricted to a subset of groups.
- **Check support for change.** `mfrm_change_estimates()` distinguishes
  shared references across occasions from overlap across contrast signs.
  Drift flags require an observed or anchored baseline and an observed
  follow-up. A prediction alone cannot trigger a flag.
- See `?mfrmr_migration` for how to recover the planning targets used
  in a saved D-study and check whether a figure shows different targets.

# mfrmr 0.4.16

Merged into the main branch without a release tag.

- **Choose separate D-study targets.** Set `target_g` for relative
  standing and `target_phi` for absolute decisions in `mfrm_g_study()`
  or `step_mfrm_gtheory()`. Both default to 0.80. `MeetsTargetG` and
  `MeetsTargetPhi` check the chosen values. `MeetsG80` and `MeetsPhi80`
  retain the fixed 0.80 comparison. Unavailable projections give `NA`.
  D-study plots now separate G and Phi by default. Use `view = "G"`,
  `"Phi"` or `"overlay"` for one coefficient or a shared panel.
  Targets supplied to `plot()` change only the display.
- **Keep observed and planned counts separate.** ANOVA and MINQUE(0)
  now report observed G and Phi at the actual rating counts even when
  a candidate grid starts with a different plan. Each subscore appears
  once in the observed summary. For incomplete or unbalanced MINQUE(0)
  designs, observed coefficients are unavailable. A supplied grid still
  projects the proposed balanced designs.
- **Recompute D-study assignments.** ANOVA and MINQUE(0) now use
  the actual facet cells for residual variation. Supply numeric row
  weights. Compare `PairG` for differences between raw scores with `G`
  for relative standing under common conditions. REML checks that the
  design separates the requested variance components before fitting.
- **Check single-person dependence in MML facet contrasts.** Inspect
  `SinglePerson` and `Status`. When a single person is essential for
  identification, the person-clustered interval is withheld. Other
  estimable contrasts retain their own intervals.
- **Read pending decisions on person plots.** With cutoffs, rings mark
  pending decisions. The dashboard uses the same rule. Inspect
  `attr(p, "person_decisions")` to include people without finite
  coordinates. The rating minimum is validated even before a cutoff
  is supplied. Recreate diagnostics if a noninteger minimum was used.
- **Plot latent group comparisons.** Use `type = "group_contrasts"` on
  a fitted model or workflow with the same request as in `summary()`.
  Compare model and person-clustered intervals, inspect both observed
  ranges and check sensitivity to a specified rater split. Reports with
  plots include the requested comparisons and retain withheld rows.
- **Trace diagnostic flags.** The four QC panels show their rules and
  denominators. Inspect `Target` in the plot data to locate a flagged
  level, person, step or rating. Compact legends and dashboard labels
  make the plots easier to read at manuscript size. The new group plots,
  person plots, QC and dashboards default to viridis. Specify
  `palette = "okabe_ito"` for the earlier colour scheme.

- **Check the denominator in cut-score figures.** Workflow plots and
  embedded report figures now follow `min_obs_for_decision` from
  diagnostics. Previously, plots could use two ratings even when a
  stricter rule excluded people from the summary. Recreate affected
  figures and check `DecisionEligible` at each cutoff. Plot labels
  and summary notes give the range when the number of eligible people
  changes across cutoffs. A plot of a fit accepts the
  same argument explicitly.
- **Select a confidence level for paired D-study comparisons.**
  `compare_mfrm()` now accepts `level` for multivariate D-study plans
  under the normal approximation. The default remains 0.95.
- **Read and reproduce the examples.** The help pages now show how
  to read estimates and withheld results. The group comparison example
  distinguishes a fixed pre-score, common weights and each group's
  observed pre-scores. See `?mfrmr_migration` for earlier analyses.

- **Recheck two-group sandwich results.** Run `mfrm_group_contrasts()`
  again on an eligible 0.4.15 fit. The combined regression and facet
  design can depend on one examinee even when the regression alone
  remains full rank. Affected sandwich rows are now withheld as
  `single_person_regression`. The `single_person` attribute flags the
  same dependence for model-based intervals. For earlier fits, see
  `?mfrmr_migration`.
- **Plan comparisons.** `primary` labels one comparison. Pointwise
  intervals remain the default. Optional `adjust = "bonferroni"`
  counts every requested row, including withheld comparisons.
- **Check rater assumptions.** A split refit adds a `sensitivity` table
  comparing the specified invariant raters with all shared raters on
  the same ratings. Each estimate retains its own eligibility checks.
- **Report the analysis.** Short summaries retain the primary comparison
  and reasons for withholding results. Assessment reports distinguish
  the original calibration, optional group refit and report versions.

# mfrmr 0.4.15

Merged into the main branch without a release tag.

- Use `mfrm_group_contrasts()` for two-group RSM latent regressions.
  Compare at a common pre-score, standardize to a specified distribution,
  or retain each group's observed composition. Unsupported extrapolations
  are withheld. Designated invariant raters enable a separate split refit.
- Fit summaries, workflow summaries and assessment reports accept
  `group_contrasts`. Refit older latent regressions for this feature.
  Default estimation and individual scoring remain unchanged.

# mfrmr 0.4.14

Merged into the main branch without a release tag.

## Scoring and decision safeguards

- Warm scoring compares competing maxima of the weighted likelihood.
  Distinct tied maxima return `multiple_maxima` and no score, SE or category.
- Testlet fits, new-person scores, frozen calibrations, reference plans and
  classification probabilities identify interactions by both facet levels.
  Colons in level names no longer cause two cells to share an estimate.
- New-data testlet person and decision tables include `Status` and retain
  identifiable people with zero usable ratings as `no_usable_ratings`.
  They count toward `PendingCount` and stay outside the pass-rate denominator.
- With designated DFF anchors, non-anchor levels observed in multiple groups
  have group-specific locations even when too sparse to report a test.
  Changing eligibility can still change multiplicity-adjusted results.

## Diagnostics, inference, and S3 consistency

- **Extreme-only bridge detection.** `check_mfrm_connectivity(..., design_rank = TRUE)`
  now reports `$informative_connectivity` (iteratively excluding unanchored
  extreme-score persons and extreme active facet levels from the informative
  linking graph while leaving `$design_rank` unchanged) and flags
  `extreme_only_bridge` when facet subsets are connected only through extreme
  persons or extreme facet levels. `fit_mfrm(method = "MML")` evaluates
  within-person location rank on informative rows (comparing against
  non-extreme base-facet rank when raw-separated levels exist) so extreme-only
  bridges trigger `population_assumption_linked` consistently across
  `summary(fit)`, `coef(fit)`, and `mfrm_contrasts()`.
- **Two-group sandwich DFF, approximate small-sample *F*/*t* tests, and tiny-group guards.**
  `analyze_dff(method = "mml_lrt")` now returns person-clustered sandwich
  statistics (`SandwichStat`, `SandwichF`, `SandwichDf1`, `SandwichDf2`,
  `SandwichP`, `SandwichPAdj`, `SandwichFlagged`; pairwise `SandwichDf` and
  `SandwichP` in multi-group follow-ups) and supports cluster-based `purify = TRUE`
  (`criterion = "sandwich"`) in two-group designs as well as multi-group
  designs. The correction operates on contrasts and uses the smallest
  contributing group count for the covariance multiplier and reference
  degrees of freedom. This count approximation can be conservative.
  It does not estimate cluster leverages. Unavailable sandwich tests
  cannot trigger a purification split through an ordinary LRT.
  Elements with a single-person
  group are withheld (`single_person_group`) from both LRT and sandwich tests
  (and from `purify = TRUE` splitting); groups with 2-4 persons carry a
  small-group caution note in printed summaries.
- **Sparse interaction cell support.** `estimate_bias(method = "joint")` adds
  `EffectivePersons` (distinct non-extreme or person-anchored positive-weight
  persons per cell) and `LowSupport` (`EffectivePersons < 15`) with a summary
  note without discarding the omnibus likelihood-ratio test.
- **Partial-readiness contrasts.** `mfrm_contrasts(..., readiness_scope = "partial")`
  computes model-based contrasts among non-separated levels in unpenalized
  additive `RSM`/`PCM` fits when readiness failures come solely from boundary
  separation, using the spectral pseudoinverse of the stored observed
  information matrix (`fit$xi_information`). Contrasts touching separated
  elements remain withheld as `"no_finite_contrast_mle"`; the default remains
  `readiness_scope = "strict"`.
- **Anchor displacement plot.** `plot(fit, type = "anchors")` and
  `plot(wf, type = "anchors")` display one-step anchor displacements with
  conditional Wald intervals and a configurable `displacement_band` (default
  `0.50` logits). When a facet has only 1 or 2 observed anchors, a caption
  warns that drift can be absorbed into the population mean or split across both
  anchors and stay inside the band.
- **S3 and documentation consistency.** Added `tidy(fit_testlet, "population")`,
  clarified `confint.mfrm_testlet()`'s `parm` argument when `component` is
  supplied by mistake, allowed `diagnose_mfrm(fit, rater_facet = ...)` without
  `criterion_facet` for rater-level concentration summaries, and noted
  `mfrm_g_study()`'s positional arguments (`scores` is argument 2, `facets` is
  argument 8).

## Performance

- Accelerated sparse REML profile-likelihood confidence intervals
  (`confint.mfrm_gtheory()`) by warm-starting inner optimizations and
  precomputing sparse `ZtZ` scaling indices (which also speeds up the G-theory
  vignette).
- Streamlined representative example grids and the CRAN-light test selection in
  `tests/testthat.R` without removing live numerical, S3, or boundary checks;
  exhaustive historical regressions remain in the test suite under
  `NOT_CRAN=true`.

# mfrmr 0.4.13

Released on branch (untagged).

## Multi-group DFF

- **`analyze_dff()` now supports three or more groups natively.**
  When `group` has three or more levels and `focal = NULL`, all five methods
  (`"mml_lrt"`, `"cml_lrt"`, `"raju_welch"`, `"mh"`, and `"logistic"`) run a
  multi-group omnibus test across all groups and store multiplicity-adjusted
  pairwise follow-ups in `$pairwise` (protected by the omnibus flag).
  - `"mml_lrt"` and `"cml_lrt"` fit nested split-element models across all
    observed groups (retaining `MML` group impact covariates and shared `PCM`
    step thresholds), and `"mml_lrt"` adds person-clustered sandwich omnibus
    Wald tests (`SandwichStat`, `SandwichP`, `SandwichPAdj`, `SandwichFlagged`)
    for robustness under within-person dependence (such as halo).
  - **`purify = TRUE` and `anchor_levels`** are now supported for both
    two-group and multi-group `"mml_lrt"` and `"cml_lrt"` tests to prevent
    anchor contamination under unbalanced DFF. `purify = TRUE` performs
    stepwise sequential purification (retaining details including `criterion`
    in `$purification`). In multi-group `"mml_lrt"` with repeated
    within-person ratings, purification automatically uses the
    person-clustered sandwich flag (`criterion = "sandwich"`) to avoid
    halo-induced false splits; `anchor_levels` runs a free-baseline LRT holding
    only the named levels invariant across groups.
  - `"raju_welch"` computes Welch's heteroscedastic one-way omnibus *F*;
    `"mh"` computes the generalized Cochran-Mantel-Haenszel mean-score test
    with strata-connectivity checks; and `"logistic"` computes multi-df
    cumulative-logit uniform and non-uniform LRTs.
  - Two-group inputs and explicit `reference` + `focal` pairs remain
    unchanged. See `?analyze_dff`, `print(x, type = "pairwise")`,
    `format_mfrm_table(x, component = "pairwise")`, `summary(wf)$dff_pairwise`,
    and `tidy(wf, "dff_pairwise")`.

## Operational guides and workflow consistency

- Updated operational guides and vignettes (`cut-scores-and-rescoring`,
  `mfrmr-rating-dependence`, `mfrmr-workflow`, and `troubleshooting-readiness`)
  to cover `GPCM` and `mfrm_testlet` `classification_table()` (`$eap_normal`),
  frozen `mfrm_testlet` calibration bundles, and multi-group DFF with
  `purify` / `anchor_levels`.
- `render_mfrm_report()` (Markdown, HTML, and Word) now defaults to
  `style = "apa"` (APA 7th Edition layout grounded in MFRM reporting
  guidelines, with *Executive Summary*, *Model Specification and Scale
  Identification*, core `Table 1..` vs. appendix `Table S1..` with readable
  column headers, split Word wide tables, optional rater feedback cards, and
  styling for focused rater cards and scoring batches). Pass
  `style = "default"` for the legacy diagnostic layout. It includes a factual
  *Model Specification and Scale Identification (Methods Draft)* paragraph
  summarizing model, estimator, package version, rubric range (distinguishing
  declared vs. observed bounds), observation weights, empirical Bayes shrinkage,
  ridge penalties, facet polarity, centering and person-population origin
  constraints, anchors, `GPCM` scale-unit identification, and workflow DFF,
  drift, and testlet settings (also exposed as
  `summary(fit)$methods_specification`, `summary(wf)$methods_specification`,
  `summary(fit_testlet)$methods_specification`, and
  `summary(fit_drift)$methods_specification`), *Anchor constraints* and
  *DFF purification and anchors* tables, APA-formatted DFF/sandwich p-values,
  and opt-in `include_plots = TRUE` figure embedding (including multi-group
  DFF pairwise contrast forest plots).
- `plot.mfrm_dff()` now supports `type = "pairwise"` (multi-group pairwise
  contrast forest plot) and optional `level` filtering on `"contrast"` and
  `"pairwise"`; `plot.tidymfrm()` adds `type = "dff_contrast"` and
  `"dff_pairwise"`.
- Under isolated boundary separation, `summary(fit)` now advises anchoring a
  non-extreme element to inspect healthy locations or refitting without the
  separated element(s) before calling `mfrm_contrasts()`.
- `step_mfrm_diagnose()` and `mfrm_analysis(diagnose = list(...))` now forward
  `dff_purify` and `dff_anchor_levels` (retaining `purification` and
  `anchor_levels` in `wf$diagnostics$dff_settings`), and
  `as.data.frame(wf, component = "dff_pairwise")` matches
  `tidy(wf, "dff_pairwise")`.

# mfrmr 0.4.12

## Operational and inference extensions

- **`classification_table()` supports `GPCM` and `mfrm_testlet`.**
  - Ordinary `GPCM` (`"full_predictor"` and `"ability_only"`) fits use
    discrimination-weighted Fisher information for Rudner's SEM and exact
    category probabilities for Lee's summed-score PMF. Paired forecasts with
    `additional_plan` accept `GPCM` when both `score_cuts` and
    `combined_score_cuts` are supplied.
  - One- and two-stage `mfrm_testlet` fits (`RSM`, `PCM`, `GPCM`) integrate
    summed-score PMFs over block random effects using the saved Gauss-Hermite
    quadrature rule, compute block-shrunk effective information for Rudner's
    SEM (noting Laplace approximation behavior at large testlet variance), and
    add `$eap_normal` to approximate shrunk EAP decisions matching
    `predict(..., type = "decision")` and `score_mfrm_bundle()`. Supports
    `theta_weights = "fitted"` and disjoint Level-1 `additional_plan`
    comparisons.
- **Frozen `mfrm_testlet` scoring in `mfrm_calibration_bundle()`.**
  - `fit_mfrm_testlet()` now records fit-time provenance (omitting raw ratings
    and person scores from bundles), allowing `mfrm_calibration_bundle()`,
    `score_mfrm_bundle()`, `predict()`, and `render_mfrm_report()` to freeze and
    score `mfrm_testlet` calibrations with EAP estimates and posterior SDs,
    `cut_scores`, `leave_one_out` sensitivity checks, and SHA-256 verification.
  - `predict.mfrm_calibration_bundle()` defaults `type` to `"wle"` for
    `mfrm_fit` bundles and `"eap"` for `mfrm_testlet` bundles.
- **Consistent summary tables, origin-shift masking, and Excel formatting.**
  - `summary(fit)` (both printed output and `$facets`) now uses
    posterior-integrated `InfitMnSq` / `OutfitMnSq` (and `ZSTD`) for `MML`
    fits, matching `summary(wf)`, `tidy()`, and `diagnose_mfrm()`, while
    `fit$facets` retains raw plug-in values.
  - `summary(fit)`, `summary(wf)`, and `tidy()` mark/withhold
    boundary-separated, rank-unidentified, or unobserved elements as
    `"not estimable"` (and `NA` in `tidy()`) and mask unanchored siblings
    whose sum-to-zero origin is shifted in the same facet as
    `"origin shifted"` (with guidance to use `mfrm_contrasts()` or anchor a
    non-extreme element).
  - `summary(fit)` and `summary(wf)` apply `max_rows` per facet so large
    facets do not hide later facets, and accept `max_rows = Inf`. Both
    arguments are documented in `?mfrmr-s3-methods` and `?tidymfrm-s3-methods`.
  - `export_facets_tables()` merges note/detail header rows 1–2 so Excel auto
    column sizing keeps Column A compact, and Table 7 states explicitly that
    it reports plug-in fit (`FACETS` convention).
- **Explicit `slope_facet` required for multi-facet `GPCM`.**
  - `fit_mfrm()` and `fit_mfrm_testlet()` now require `slope_facet` when
    `model = "GPCM"` has multiple facets (and `step_facet` when `slope_facet`
    names multiple families in `fit_mfrm()`), eliminating silent dependence on
    `facets` argument order; `check_mfrm_connectivity(model = "GPCM")` keeps
    working without `slope_facet`. See `?mfrmr_migration`.
- **Aligned companion testlet specification in `mfrm_analysis()`.**
  - Companion `fit_mfrm_testlet()` calls now forward `wf$fit`'s resolved
    `step_facet` and `slope_facet`, and any `compare_mfrm()` failure is
    surfaced via warning and `$testlet_comparison_reason` instead of being
    silently dropped.
- **Boundary, reporting, bundle-validation, and classification fixes.**
  - Unpenalized fits with `boundary_separated` elements (including
    `anchors` paired with `centering_scope = "facet"`) now mark
    `readiness$ready = FALSE` (`"structural_likelihood_boundary"`) and
    withhold finite `confint()` intervals.
  - `summary(fit)` now preserves plug-in fit columns alongside
    posterior-integrated defaults, fixing the `fit_method = "plugin"`
    regression in `summary(wf)` and `render_mfrm_report()`.
  - Boundary-separated and origin-shifted facet masking (including
    `centering_scope = "facet"` and `group_anchors` groups containing a
    separated element) is now applied consistently across `summary(fit)$facets`,
    `print(summary(fit))`, `summary(wf)`, `tidy()`, `format_mfrm_table()`, and
    `render_mfrm_report()` (Markdown, HTML, and Word).
  - Testlet `score_mfrm_bundle()` now validates scores, weights, facet levels,
    interactions, steps, and slopes before short-circuiting on non-ready
    bundles; calibrations with `person_variance <= 0` are flagged
    `"person_variance_zero_for_eap_scoring"` in bundles and rejected in
    `predict.mfrm_testlet(..., type = "decision")`.
  - `classification_table()` now provides `$eap_normal` and the EAP-shrinkage
    note for ordinary single-population MML `EAP` calibrations as well as
    `mfrm_testlet`, corrects the testlet SEM note and adds a penalized-GPCM
    note, and shifts response offsets rather than `theta` for `severity_shift`
    so GPCM `ability_only` shifts are not multiplied by discrimination slopes.

# mfrmr 0.4.11

## Public API and documentation cleanup

- **Concise `summary(wf)` and `summary(fit)` output.** `summary(wf)` now
  returns a `"summary.tidymfrm"` object with a compact printed summary instead
  of dumping the raw list, and `summary(fit)` prints `LogLik`, `AIC`, rounded
  person summaries, and compact facet, step, and slope tables.
- **Explicit `step_facet` for multi-facet `PCM`.** `fit_mfrm()`,
  `mfrm_analysis()`, `check_mfrm_connectivity()`, and `fit_mfrm_testlet()` now
  require `step_facet` (or `step_formula`) when `model = "PCM"` has multiple
  facets, preventing facet argument order from silently changing the model.
- **`mfrm_analysis()` grouped into stage lists.** Positions 1–7 (`data`,
  `person`, `facets`, `score`, `model`, `method`, `step_facet`) match `0.3.2`.
  Arguments after `step_facet` must be named or passed via `measure`,
  `gtheory`, or `diagnose` lists.
- **Person fit attached by `diagnose_mfrm()`.** `diagnose_mfrm()` attaches
  `$person_fit` (`include_person_fit = TRUE`) and prints a one-line summary.
  Converged unpenalized `JML` with unit weights uses ability-corrected `lz*`;
  the default `MML` (`EAP`) estimator falls back to uncorrected `lz`, which is
  conservative and has lower detection power than `JML` `lz*`.
  `compute_person_fit_indices(diag)` reuses `$person_fit`.
- **Unexported helpers moved to guides.** `mfrmr_output_guide()` moved to the
  Fair Average guide and `convert_mfrm_metric()` moved to the GMFRM practice
  guide; see `?mfrmr_migration`.
- **Lighter table and report export.** `export_facets_tables()` adds
  `format = "list"` (no `openxlsx` required) and keeps auto column widths and
  3-decimal numeric display in Excel. `format_mfrm_table()` adds
  `engine = "data.frame"`. Word tables via `render_mfrm_report()` keep
  readable spaced headers and proportional column widths.
- **Removed `render_mfrm_report(anonymize = ...)`.** This unreleased argument
  has been removed. Replace identifier columns in the input data before fitting
  to share an anonymized report.
- **Deprecations.** `tidymfrm()` warns and delegates to `mfrm_analysis()`
  (the `"tidymfrm"` S3 class stays active).
  `apply_empirical_bayes_shrinkage()` warns and points to
  `fit_mfrm(..., facet_shrinkage = "empirical_bayes")`.
- **Batch engines separated.** `mfrm_batch_fit()` and
  `mfrm_testlet_batch_fit()` are grouped in a dedicated reference section.

# mfrmr 0.4.10

## Bug fixes and reliability

- **Pre-estimation guard for suspected undeclared missing-value codes and overly sparse scales.**
  - `fit_mfrm()`, `fit_mfrm_testlet()`, `fit_mfrm_drift()`, `mfrm_analysis()`,
    and `mfrm_batch_fit()` now stop immediately before optimization when an
    inferred rating scale contains isolated sentinel values (such as `99` or
    `999`) or spans more than 25 sparse categories (or more than 50 ultra-sparse
    categories when declared; overridable via `control = list(max_categories = ...)`).
    Exploratory `describe_mfrm_data()` warns instead of stopping. Pass
    `missing_codes = TRUE` (or an explicit code vector) to drop sentinel codes.
- **Unified internal ratings preparation across data inspection and estimation.**
  - `describe_mfrm_data()`, `check_mfrm_connectivity()`, and `fit_mfrm()` now
    share one preparation core for missing-code recoding, ID trimming, row
    filtering, roundoff normalization, category bounds, and radix level ordering,
    eliminating silent divergence risk between inspection and calibration.
- **Unmarked non-ASCII / Japanese CSV input no longer errors during sorting.**
  - Character columns read with `read.csv()` that carry `"unknown"` encoding
    (such as Japanese examinee, rater, or criterion names) previously failed
    under radix sorting with `"Character encoding must be UTF-8, Latin-1 or bytes"`.
    All internal radix sorting now prepares an encoding-safe temporary sort key
    while preserving original caller values and encodings.
- **Near-boundary extreme score concentration warnings are consistent and non-duplicated.**
  - `fit_mfrm_drift()` now detects and warns about near-boundary (and
    all-extreme) unanchored raters and near-boundary fixed facets, storing the
    table in `near_boundary` and printing it in `print()` and `summary()`.
  - `mfrm_analysis(testlet = ...)` and `mfrm_analysis(occasion = ...)` no
    longer emit duplicate near-boundary warnings for elements already warned by
    the main calibration.
- **`summary(fit)` now lists every all-maximum and all-minimum facet level.**
  - Previously, only the first fully extreme level per side was reported in the
    explanation note when multiple raters gave exclusively maximum or minimum
    scores.

## Robustness

- **Exact attribute matching.** Internal attribute lookups now enforce exact
  name matching so custom user attributes sharing a prefix with package
  attributes cannot collide with package metadata.

# mfrmr 0.4.9

## Breaking changes

- **Locale-independent default reference group in `analyze_dff()`.**
  Character sorting now uses C/ASCII (radix) ordering regardless of system
  locale. In non-C locales (e.g., Japanese or English UTF-8), mixed-case labels
  such as `"native"` vs `"Non-native"` now select `"Non-native"` as the
  default reference group, which can reverse the default DFF contrast sign
  relative to `0.4.8`. Supply `reference = ...` in `analyze_dff()` (or
  `dff_reference = ...` in `step_mfrm_diagnose()` / `mfrm_analysis()`) to
  reproduce the previous direction.
- **`fit_mfrm_drift()` estimates cohort mean and SD by default.**
  `fit_mfrm_drift()` now defaults to `person_mean = NULL, person_sd = NULL`
  (see New features below). Pass `person_mean = 0, person_sd = 1` to reproduce
  the pre-`0.4.9` fixed `N(0, 1)` specification.

## New features

- **Individual person/script ability anchors in MML (`Facet = "Person"`).**
  - Ordinary unpenalized `RSM` and `PCM` `MML` calibrations now accept fixed
    person or script ability anchors (`anchors = data.frame(Facet = "Person", ...)`).
    Anchored persons bypass Gauss-Hermite quadrature and contribute their exact
    conditional likelihood, gradient, Hessian, and person-clustered sandwich
    score rows at the supplied logit value (with zero contribution to population
    mean/SD parameters).
  - Under `centering_scope = "auto"`, the first active non-person facet carries
    a free origin while the unanchored cohort mean and SD are estimated on the
    benchmark scale. When all observed persons are anchored, no population
    distribution is estimated (`population$mode = "fixed_anchors"`,
    `quadrature_check$status = "exact_fixed_abilities"`).
  - Fixed persons report `MeasureState = "fixed_anchor"`,
    `ScoreMethod = "fixed_anchor"`, `WLEStatus = "fixed_anchor"`, `ModelSE = NA`,
    `RealSE = NA`, `PosteriorSD = NA`, `WLE_SE = NA`, finite `FairM`, Dirac-delta
    posterior fit indices (`PostInfitMnSq`/`PostOutfitMnSq`), and
    `reason_code = "fixed_by_design"` in `confint()` / `tidy()`.
  - `mfrm_anchor_sensitivity()`, `anchor_to_baseline(include_person = TRUE)`,
    `mfrm_contrasts()`, `simulate()`, `mfrm_analysis()`, and
    `step_mfrm_measure()` support MML individual ability anchors consistently.
    Disjoint MML panels linked via benchmarks are recognized as identified
    (`LinkBasis = "conditional on fixed abilities"`).
- **Anchor support and free cohort population estimation in `fit_mfrm_drift()`.**
  - Freely estimates the cohort ability mean and SD via exact analytic
    gradients and Louis (1982) observed information in C++ (with Wave-1 rater
    sum-to-zero centering when unanchored, `Wave1Centered = TRUE`).
  - Added `population_table`, `model_summary$PersonMean`,
    `checks$PopSDAtBoundary`, `checks$Wave1Centered`, and `"population"`
    support across `coef()`, `confint()` (Wald for `Mean`, log-normal for
    `SD`), `as.data.frame()`, `tidy()`, `glance()`, `print()`, and `summary()`.
  - Accepts an optional `anchors` table (`Facet`, `Level`, `Anchor`) for
    time-invariant facets and Wave-1 rater baselines. Anchored rows report
    `Anchored = TRUE` or `Constraint = "fixed_anchor"` and
    `inference_status = "fixed_by_design"` in `tidy()`.
  - `step_mfrm_measure()` and `mfrm_analysis()` forward applied time-invariant
    facet and rater anchors (and explicit `population_sd`, when fixed) to
    `fit_mfrm_drift()` when `occasion` is supplied.
- **`model = "GPCM"`, `group_anchors`, and `facet_interactions` in
  `fit_mfrm_testlet()`.**
  - `fit_mfrm_testlet()` and `mfrm_testlet_batch_fit()` now support
    `model = "GPCM"` (alias `"GMFRM"`) with exact analytic gradients and
    person-clustered sandwich scores for both `slope_type = "full_predictor"`
    and `"ability_only"`. Weak scale identification (`scale_weakly_identified`)
    is flagged when any log-slope or log-SD SE exceeds 3.
  - Added `group_anchors`, zero-margin `facet_interactions`
    (`interaction_policy = c("strict", "observed_cells")`), and
    `positive_facets`, plus extended S3 support across `summary()`, `print()`,
    `coef()`, `confint()`, `as.data.frame()`, `tidy()`, `predict()`, `fitted()`,
    `residuals()`, `anova()`, `compare_mfrm()`, and `plot()`.
- **Profile-likelihood testlet variance CIs and workflow testlet auditing.**
  - `confint(fit_testlet, parm = "variance", interval = "profile")` computes
    exact profile-likelihood confidence intervals including one-sided `[0, U]`
    bounds at zero-variance boundaries (`Status = "Profile boundary"`).
  - `predict(..., type = "decision", cut_scores = ...)` classifies examinees
    against logit cut scores with posterior exceedance probabilities and
    denominator summaries.
  - `mfrm_workflow()`, `step_mfrm_measure()`, and `mfrm_analysis()` add an
    optional `testlet` argument to run a companion `fit_mfrm_testlet()` audit
    and decision-flip comparison via `compare_mfrm()`.
- **Wright map, connectivity, and DFF review enhancements.**
  - Added grouped/overlay densities and rater highlights to Wright maps
    (`density_overlay`, `person_group` accepting a retained column name or
    person-ID-named vector, `group_layout`, `highlight_raters`,
    `rater_display`), group names in interactive hover labels, strict rejection
    of unrecognized `...` arguments across plot types, and automatic `"viridis"`
    palette forwarding through `plot(wf, type = "dashboard")`.
  - Added DFF review explanations to focused rater cards and reports, surfaced
    all-maximum / all-minimum rater observations in unready scopes and rater
    cards, improved wide Word table splitting, and added connectivity
    overlap/assignment tile plots (`type = "heatmap"`, `"overlap"`, `raters`,
    `collapse`).

## Bug fixes and improvements

- **Removed `dplyr` and `tidyr` from `Imports`.** Internal data wrangling now
  uses pure base R with deterministic C/ASCII ordering, preserving exact
  numerical parity while speeding up repeated description and anchor-audit
  workflows.
- Guarded MML population-variance boundary cases against zero-SD point-mass
  likelihood equivalence (`"population_variance_not_resolved"`), including
  balanced zero-variance panels under any person ordering and fits with weakly
  identified `Pop:log_sd` SEs (`> 3`), and deduplicated reason codes.
- Added near-boundary extreme concentration warnings (`fit_mfrm()`,
  `fit_mfrm_testlet()`, `summary()`, and `classification_table()`) for active
  unanchored levels where nearly all ratings fall at one rubric endpoint (e.g.,
  191/192 minimum scores), emitted once per call and surfaced in `print()`,
  `summary()`, and reports.
- Fixed `fit_mfrm_testlet()` interaction sign alignment when
  `positive_facets` includes the first facet in a pair (across estimation,
  `predict()`, `fitted()`, and `residuals()`), aligned anchored default
  `Fair(M)` shifts with `fit_mfrm()`, retained finite person estimates and
  `Fair(M)` on converged RSM fits with unused outer rubric categories, and
  corrected the `model = 'RSM'` review advice.
- Hardened `analyze_dff(method = "logistic")` and `interrater_agreement(fit)`
  against `1e-9` floating-point score perturbations, and replaced
  delimiter-based element matching in `anchor_to_baseline()` and
  `detect_anchor_drift()` with exact `(Facet, Level)` key matching so labels
  containing `/` cannot collide.
- Updated `interrater_agreement(categories = NULL)` to warn whenever observed
  integer scores have any gap greater than 1 (including `{1, 5}`, `{2, 4, 6}`,
  and `{10, 20, 30}`), while retaining scale-invariant estimates.
- `step_mfrm_diagnose()` / `mfrm_analysis()` pass-rate `decisions` no longer
  withhold pass rates when an MML fit's structural boundary direction lies
  strictly in unused top or interior step thresholds.
- `anova()` with `mfrm_testlet` / `mfrm_fit` objects now withholds `AIC`,
  `BIC`, `LRStat`, and `PValue` as `NA` with a warning for penalized MML fits
  and labels `interaction`, `explanatory`, and `penalized` MML models
  accurately. `AIC()` / `BIC()` enforce the same penalization check.
- `anchor_to_baseline()` now inherits `slope_prior_sd` (for `GPCM` baselines)
  and `facet_shrinkage` / `facet_prior_sd` (under the same estimator) unless
  explicitly overridden.
- `fit_mfrm_drift()` no longer substitutes a floored surrogate precision when
  hyperparameter curvature is non-positive (`!HyperCurvaturePositive`); total
  SEs, drift flags, and drift-SD intervals are withheld (`NA`) while conditional
  SEs remain inspectable.
- Added concise "Minimal starting recipe" sections to `?mfrm_analysis` and
  `?fit_mfrm_testlet`, plain-English next-step hints in `print.mfrm_testlet()`
  and `print.mfrm_drift()`, and updated introductory guides to base R
  `stats::reshape()`.

## Do I need to rerun an earlier analysis? (CRAN 0.3.2 -> 0.4.9)

Most scripts run against CRAN `0.3.2`. Start with `?mfrmr_migration` for full
details; this table separates defaults you can reproduce with explicit arguments
from intentional bug and inference fixes:

| Area | New default in 0.4.9 | Reproduce CRAN 0.3.2 behaviour |
| --- | --- | --- |
| MML population prior | Estimate latent mean and SD | `population_formula = NULL, population_sd = 1` |
| `fit_mfrm_drift()` population prior | Estimate cohort mean and SD (`person_mean = NULL, person_sd = NULL`) | `person_mean = 0, person_sd = 1` |
| MML quadrature | Automatic order check | `control = list(mml_integration = "fixed", quad_points = 31L)` |
| JML extreme scores | `xtreme = 0` (`FiniteMeasureCount` excludes extremes; interior cutoffs retain verified extremes via monotone dominance & profile LR) | `control = list(facets_compat = TRUE)` (or `xtreme = 0.3`, when order checks pass) |
| `tidy()` SE and CIs | `ModelSE` for both (`use_real_se = FALSE`) | `use_real_se = TRUE` (or `se_type = "real"`) |
| MML fit statistics | Posterior-integrated | `fit_method = "plugin"` (or `plugin_infit_*` columns) |
| Workflow DFF threshold | `dff_min_obs = 10L` (matches `analyze_dff()`) | `dff_min_obs = 2L` |
| Wright map fill | `person_fill = "fair_average"` + dark neutral facet/step markers | `person_fill = "constant"` (solid bars + right-hand ruler) |
| `check_mfrm_connectivity()` | `category_policy` precedes `facet_formulas` | Name `facet_formulas = ...` (positional formulas now error clearly) |

**Intentional fixes (not reproduced by flags):**

- `model = "RSM"` with `step_facet` and `category_support` now requires
  `model = "PCM"` for facet-specific step thresholds.
- Unverified extreme or separated scores, unobserved interaction cells, and
  unvalidated fixed-anchor bootstrap intervals are withheld rather than
  returned as finite values or zero-width intervals.
- `tidy()` no longer mixes `ModelSE` in `std.error` with `RealSE` in
  `conf.low`/`conf.high`.
- `augment(wf)$UnexpectedFlag` is `NA` (not `FALSE`) when a standardized
  residual is unavailable.

## Easier workflow & clearer graphics

- **Help argument grouping and complete core S3 methods (no new exported functions).**
  - `?mfrm_analysis` and `?fit_mfrm` now include a structured `\subsection{Argument groups}` overview separating core inputs, model structure, anchors/rubric, G/D-study, diagnostics/cut scores, and advanced `spec`/`control` settings.
  - Added forwarding and standard S3 methods across `tidymfrm` (`fitted`, `residuals`, `simulate`, `update`, `as.data.frame`, `mfrm_d_study`), `mfrm_fit` (`augment`, `formula`, `weights`, `deviance`), and `mfrm_gtheory` (`logLik`, `AIC`, `BIC`, `nobs`, `coef`, `glance`, `as.data.frame`). Exported function count remains unchanged at 46.
- **Localized readiness, interaction missing-cell policies, and component-scoped screening.**
  - `fit_mfrm()` attaches `local_readiness`, `ElementStatus` (`"ready"`, `"locally_identified"`, `"within_component_ready"`, `"boundary_separated"`, `"rank_unidentified"`, `"fixed_by_design"`, `"unobserved"`), and `ComponentId` to `fit$facets`, `fit$person`, and `tidy()` outputs. `summary(fit)` reports `overall_status = "partial"` when only isolated elements fail, and boundary review messages name the isolated element(s).
  - `fit_mfrm()` adds `spec = list(interaction_policy = c("strict", "observed_cells", "regularized"))` and `control = list(interaction_prior_sd = ...)` (default `"strict"`). `"observed_cells"` constructs an exact orthogonal interaction basis on observed cells only (returning `NA` only for unobserved interaction cells during prediction), and `"regularized"` applies an interaction-only L2 prior for `MML`/`JML` so unobserved cells shrink smoothly toward zero without blocking main effects or `Fair(M)`.
  - `diagnose_mfrm()` and `step_mfrm_diagnose()` add `readiness_scope = c("strict", "partial")` (default `"strict"`). Under `"partial"`, healthy elements and disconnected components are screened separately within each `ComponentId` (excluding separated raters from panel means and applying small-panel rules per component), while `mfrm_contrasts()` supports within-component `MML` contrasts on disconnected additive RSM/PCM fits and explicitly withholds cross-component comparisons (`"cross_subset_link_unverified"`).
- **Sparse REML G-theory, incomplete fixed facets, and arbitrary-plan D-study.**
  - `mfrm_g_study()` adds `method = "reml"` (sparse-Cholesky profiled REML via `Matrix`), providing MAR-consistent variance-component estimation across crossed, acyclic nested, unbalanced, missing, and replicated designs (up to four non-person facets).
  - Fixed facets in `facet_roles` now work with missing cells, unbalance, nesting, and replicates under `method = "reml"` by modeling fixed effects directly and applying `fixed_weights` post hoc. `step_mfrm_gtheory()` and `mfrm_analysis()` add `g_method = "auto"`, automatically selecting `"reml"` for incomplete or nested fixed-facet designs and keeping `"urgenova"` otherwise.
  - `confint()` on `"reml"` fits computes exact REML profile-likelihood intervals, including valid one-sided `[0, U]` intervals at boundary-zero estimates (`"reml_profile_boundary"`). Multivariate `"reml"` component matrices are projected to the nearest positive-semidefinite covariance matrix when needed (`PSDProjected`).
  - `mfrm_d_study(g, plan = ...)` accepts any arbitrary allocation plan `data.frame` (or named list of plans) to compute exact design-level and per-person (`attr(out, "person_sem")`) reliability and SEM for incomplete-block or partial double-scoring designs.
- **Decision & scoring layer separation (`MeasureState`, exact probabilities, `facets_compat`).**
  - `fit$person$MeasureState` separates `"interior"`, `"extreme_max"`, `"extreme_min"`, `"extreme_max_adjusted"`, `"extreme_min_adjusted"`, `"fixed_anchor"`, `"unobserved"`, and `"support_blocked"`.
  - Cut-score summaries split denominators into `DecisionEligible` (aliased as `PassAvailable`, including verified extreme totals at interior cutoffs via monotone dominance), `FiniteMeasureCount` (finite logit measures), and `PendingCount` (unobserved, blocked support, or below `min_obs_for_decision`). `ExtremeResolved`, `ExtremeExcluded`, `LowEvidenceExtreme`, `ClearPass_Model`, and `ClearFail_Model` make every classification transparent.
  - Borderline probabilities now use exact C++ posterior exceedance $P(\theta \ge \theta_c \mid y_p)$ for `MML` `EAP` and signed profile likelihood ratio (including exact closed-form deviance $-2\ell_p(\theta_c)$ for extreme totals) for `WLE`, `CML`, and `JML` (`ProbabilityBasis`).
  - Following `TAM`'s `EAP` vs `WLE` separation, `MML` `EAP` decisions automatically audit shrinkage sensitivity against the already-computed Warm `WLE` (`EAP_WLE_Discordant`, `ExtremeShrinkageReversal`, and reason `"extreme_shrinkage_reversal"`), recommending `person_score = "WLE"` for cohort-independent high-stakes pass/fail decisions.
  - `control = list(facets_compat = TRUE)` provides an explicit unpenalized `JML` preset (`xtreme = 0.3`, `whexact = FALSE` unless overridden) that reproduces `FACETS` table conventions while flagging adjusted extremes in `MeasureState` and keeping cut-score uncertainty free of the arbitrary `0.3` Wald SE.

- **No rewrite needed when stepping up from `mfrm_analysis()`.** Both
  `mfrm_analysis()` and `step_mfrm_measure()` now accept and forward
  `anchors`, `group_anchors`, `weight`, `formula` (allowing `facets = NULL`),
  `facet_interactions`, `step_formula`, `positive_facets`, `dummy_facets`,
  `missing_codes`, `repeated_ratings`, `on_unmatched_anchor`,
  `noncenter_facet`, `centering_scope`, `facet_shrinkage`, `drift_quad_points`,
  `spec`, and `control`. Conflicting duplicate settings between direct
  arguments and `spec`/`control` raise an immediate error.
- **Fair average Wright maps by default.** `plot(..., type = "wright")` now
  defaults to `person_fill = "fair_average"` for `"histogram"` (individual
  person tiles coloured by expected score) and `"dots"` (rounded score bands),
  while drawing rater, criterion, and step markers in dark neutral shapes
  without colour encoding. Pass `person_fill = "constant"` for solid bars and
  the right-hand ruler, or add `fair_average = TRUE` to show both.
- **Examples aligned with the default estimator.** `README.md`, `get-started`,
  general `man/*.Rd` examples, and the visual gallery now run the default
  `MML` estimator (adding `method = "JML"` only where required for individual
  person anchors or explicit `FACETS` comparisons).
- **Clearer next steps.** `print()` on workflows, fits, and fit summaries now
  prints a runnable `Next check:` line whenever inference requires review.
  `print()`, `summary()`, and `glance()` always show `rating_range_source`
  (`"declared"`, `"observed"`, or `"partly_declared"`), including for
  `mfrm_batch_fit()`.

## Consistent API, S3 methods & operational safeguards

- **Unified argument names and missing-value vocabulary.** Non-`tidy()`
  functions and S3 methods use `level` (`conf.level` and `ci_level` remain
  accepted with a `"mfrm_deprecated_arg"` warning); `tidy()` keeps
  `conf.level` per `generics::tidy()` conventions. `fit_mfrm_drift()` and
  `mfrm_g_study()` default to `missing = "error"` (`c("error", "omit")`);
  `fit_mfrm_testlet()` and `check_mfrm_testlet_design()` keep
  `missing = c("omit", "error")` (`"fail"` remains accepted as a deprecated
  alias).
- **Clearer rater screening & operational reports.** With five or fewer finite
  raters, workflow location screening is separated from Infit as
  `"No fit flag (location N/A)"` (`LocationScreenStatus` /
  `location_screen = "not_applicable_small_panel"`). Cut-score tables include
  `ExtremeExcluded` under JML `xtreme = 0`. `render_mfrm_report()` adds
  `anonymize = TRUE` to replace person and rater IDs with deterministic
  pseudonyms across Markdown, HTML, and Word reports (including PCM
  rater-specific steps, explanatory terms, comparison notes, and scoring
  batches) without corrupting short numeric/letter matches in English prose.
  Word `Rater Diagnostic Audit` tables now show `ModelSE` and `FitBasis`
  alongside `RealSE`. Fixed-facet `mfrm_g_study()` errors report missing and
  duplicate cell counts with three alternatives.
- **Expanded S3 methods.** Added `tidy()`, `glance()`, `fitted()`, and
  `residuals()` for `mfrm_testlet`, and `nobs()`, `logLik()`, `AIC()`, `BIC()`,
  `tidy()`, and `glance()` for `mfrm_drift`. Readiness in `tidy.mfrm_drift()`
  and `glance.mfrm_drift()` now requires `QuadratureStable` to match
  `logLik()`, `AIC()`, and `BIC()`.
- **Fixed-pair schedules, drift visibility & thread-safe interrupts.**
  `check_mfrm_connectivity(pair_plan = plan)` now requires both `rating_min`
  and `rating_max` when observed data are supplied (no implicit zero default).
  In `step_mfrm_measure()`, `occasion` dynamic drift warns when withheld or
  downgraded, appears in `print(wf)`, and accepts `drift_quad_points`
  (default `81L`). C++ solvers and parallel batches now support thread-safe
  user interruption (`Esc`/`Ctrl-C`) via cooperative cancellation flags,
  allowing non-standard unwind exceptions to propagate cleanly.

## Before refitting an analysis from GitHub 0.4.5

- **Check the pass-rate denominator.** Joint maximum likelihood (JML)
  now uses `xtreme = 0` in workflows, direct fits and batches. Unanchored
  extreme totals have no finite unadjusted ability or Fair average.
  Pass rates exclude them. Check the original setting before refitting.
  See `?mfrmr_migration` for settings used in 0.4.5 and 0.3.2.
- **Check category steps.** Rating scale models (RSM) always share
  steps. If a previous fit used separate criterion steps, specify
  `model = "PCM", step_facet = "Criterion"` and the original score bounds.
- **Recreate tables and reports used for decisions.** Missing ratings,
  unobserved interaction cells or separation can leave scores,
  predictions and intervals undetermined. Pass counts and rates are
  missing when nobody can be assessed. See `?mfrmr_messages` for
  explanations and checks to make before refitting.

## Check a fixed-pair schedule

- Use `check_mfrm_connectivity(pair_plan = plan)` for an individual task
  and one shared activity. Add observed ratings with both `rating_min`
  and `rating_max` (no implicit zero default) to check missing records,
  changes of rater and which comparisons remain identifiable. Inspect
  the result with `summary()`, `as.data.frame()` or `plot()`.
- In complete two-rater designs, the rotation table flags a separation
  pattern when switched pairs consistently receive opposite endpoint
  scores. Withhold that comparison and check the ratings and scale limits.
  The check does not estimate person scores or group variances.

## Compare raters and interpret reports

- **Check which raters share a scale.** Unidentified locations are
  withheld. Check `RatersExcluded` before reading the maximum difference
  between estimators. Fixed anchors have no bootstrap interval.
- For marginal maximum likelihood (MML), `mfrm_contrasts()` identifies
  which contrasts depend on population assumptions. In additive RSM and
  PCM fits, supported contrasts can retain intervals. Supply a second
  fit as `population_alternative` to examine sensitivity to group means
  or standard deviations. Testlet summaries also check the assignment
  and anchors.
- **Check the fit basis.** In `tidy()` and diagnostic tables, Infit and
  Outfit now follow the selected method. MML defaults to posterior
  integration. Use `plugin_infit_zstd` for the previous point-based value.
- Use `tidy(wf, "raters")$screen_flagged` for screening. A missing value
  means the decision is unresolved. Location flags use deviations from
  the panel mean. The location rule cannot flag a rater with five or
  fewer finite rater estimates. Infit is assessed separately.
- Missing standardized residuals give `NA` in `augment(wf)$UnexpectedFlag`.
  Use `glance(wf)` to check how many ratings were evaluated. Reports
  distinguish weight totals from rating counts, flag disconnected
  panels and explain withheld tests. Check for identifiers before sharing
  a report, even when individual cards are omitted.

## Fit models and reuse results

- **Additional consistency & safeguard fixes:**
  - Regularized-interaction (`interaction_policy = "regularized"`) and slope-prior `GPCM` fits now audit unpenalized base facets for boundary separation and withhold `Fair(M)` and pass-rate denominators (`NA` rather than `0%`) when a rater assigns only extreme scores. Decision-table blocking now checks the actual readiness codes (`structural_likelihood_boundary`, `no_finite_calibration`, `nonfinite_calibration`, `solver_error`), and non-interior boundary cutoffs no longer resolve unanchored JML extremes by monotone dominance.
  - `AIC()` and `BIC()` now reject comparisons mixing regularized-interaction `mfrm_fit` objects with `mfrm_testlet` objects, and `mfrm_contrasts(..., population_alternative = ...)` enforces matching `interaction_l2_pen` and `slope_l2_pen`.
  - `mfrm_d_study(..., plan = ...)` on fixed-facet REML G-studies now errors if any person is assigned only zero-weight fixed levels or omits any positive-weight fixed-facet combination.
  - `interrater_agreement()` on raw data frames with `categories = NULL` now uses sorted observed distinct scores (preserving scale invariance under uniform rescaling such as 10-point steps) and warns when unequal step spacing may hide unobserved rubric categories.
  - `anchor_to_baseline()` now inherits baseline `facet_interactions` (with `interaction_policy` and `interaction_prior_sd`) and `person_score` (`"EAP"` / `"WLE"` under the same estimator) unless explicitly overridden.
- Input checks catch ambiguous column or parameter names, numeric IDs
  at risk of losing digits and dates or durations supplied as ratings
  or anchors. Specify `rater_facet` when the scorer is ambiguous.
- JML checks extreme-score adjustments for changes to score order and
  discrimination. Adjusted scores near the endpoints and predictions
  based on them may change, including when weights sum to less than
  one. Separation checks use the ratings retained for calibration.
- Interaction tests and intervals are withheld when the required
  inference checks fail. Joint bias comparisons adjust for multiple
  tests within the requested facet pair.
- `predict()` flags missing IDs in a supplied person column. Correct
  the roster or specify `theta`. Missing predictors for new people
  also yield missing predictions. Prediction, data-frame and tidy
  methods reject unused arguments.
- `update()` reuses the encoded design of a direct fit. Workflows now
  support `logLik()`, `nobs()`, `AIC()` and `BIC()`. For MML, `nobs()`
  counts ratings and BIC uses the number of people.
- For MML, use `vcov(f, component = "reported_population")` for the
  standard deviation scale. The `"population"` component keeps the
  log scale. JML and CML reject requests for population estimates
  or sandwich covariance. Abbreviated MML calls now use automatic
  integration by default. Specify the original grid to repeat a fixed
  integration setting.
- In batch analyses, use `return_fits = FALSE` for summaries or `FUN`
  for custom output. Use `replicate_id` across blocks and
  `on_error = "record"` to retain failures. Named person tables match
  by ID. Invalid columns no longer change the inferred score range.

## Plot scores and uncertainty

- Wright maps show counts for crowded points. Use `compact = TRUE`
  for narrow figures. With `person_fill = "fair_average"`, colours apply
  only to examinees. Add `person_display = "dots"` for background bands
  or `fair_average = TRUE` to restore the score ruler.
- Person plots accept `level` for intervals. Explicit `cut_scores`
  replace workflow cutoffs. Use `NULL` to hide them. Dashboard maps and
  curves use the same rating context. GPCM curves follow the fitted
  model by default.

# mfrmr 0.4.5

Released December 20, 2026.

- `mfrm_step_thresholds()` now prints optimizer convergence, fit readiness,
  interval counts and the widest available crossing interval. The result
  is a list of class `mfrm_step_thresholds` with a new `converged` field.
  Use `$table` for every crossing and `$covariance` for requested covariances.
- After a failed automatic MML quadrature check, printed fits and
  summaries mark likelihood criteria as diagnostic. Single-fit
  `logLik()`, `AIC()` and `BIC()` warn and retain their numerical values.
- Adaptive MML now bisects the search interval when Newton steps for
  a person's posterior mode repeatedly cross the midpoint. This prevents
  oscillation at steep category transitions in small GMFRM panels.
- `mfrm_step_thresholds()` now reports the discrimination for each pair
  and the interval width for each crossing. A small discrimination can
  leave a crossing poorly determined even after convergence.
- `fit_mfrm()` accepts `step_formula = ~ Rater + Criterion` and
  `step_formula = ~ Rater:Criterion` for two-facet PCM and GMFRM with MML.
  The location formula remains separate. Additive predictions warn when
  projecting to an unobserved pair. Frozen WLE scoring requires observed pairs.
- `mfrm_step_thresholds()` reports adjacent-category crossings, pointwise
  intervals, optional joint covariance, category counts, and reasons for
  withholding estimates. The design ranks show whether the observed pairs
  can distinguish the two step structures.
- Two-facet step diagnostics identify unused categories by facet level
  and observed pair. MML contrasts report distinct persons per level and
  flag the risk of overly narrow sandwich intervals with few persons.
  Local bias summaries count tested contrasts before truncating the
  display and explain how sparse cells can limit detection.
- When two-facet steps are unidentified, automatic MML quadrature returns
  the calibration diagnostics. Fitted values, residuals and pass rates
  based on Fair(M) are unavailable.
  Person tables distinguish step calibration status from WLE convergence.
  Requesting person coefficients from such a fit warns that the estimates
  are for diagnostic review only.
- Automatic MML quadrature now checks EAP and posterior SD directly when
  the calibration and population distribution are fully fixed. Empty
  parameter and covariance arrays no longer block person intervals.

# mfrmr 0.4.4

Released December 19, 2026.

- `fit_mfrm()` now rejects multiple `step_facet` names instead of silently
  using the first. The GMFRM example pairs rater-specific steps with task
  and rater slopes and explains the two metrics in Uto and Ueno (2020).

- Henderson G-studies with at most 800 ratings and 10 variance components
  can reuse a centered covariance matrix to compute component standard errors.
  Larger studies and cases near interval decision thresholds use the original
  block calculation.
- MH summaries and workflow reports count distinct people at each level
  and group before matching, in shared strata and in strata with score
  variation. See `summary(x)$mh_persons` or `summary(wf)$dff_mh_persons`.
- MH screening shows `MirrorLevel` when a pair of levels relies on the
  same two ratings per person and the same single shared plan. The
  opposite contrasts describe one comparison. Test values and adjustment
  families are unchanged.
- `classification_table()` identifies the planned and observed number of
  ratings and the source of the summed-score cutoffs. The default cutoffs
  retain their previous values when only the logit boundaries change.
- Select a DFF pair with `reference` and `focal` or the workflow's
  `dff_reference` and `dff_focal`. Implicit selection among more than
  two groups warns about omitted ratings. Printed output names the
  minimum ratings per group. DFF plots use viridis by default and label
  the actual adjustment. Page counts appear in captions.
- MH screening now matches the selected ratings by exact total and rating
  plan, including repeated facet combinations. The former switch to ability
  quintiles above 25 totals is removed. Sparse designs can yield fewer
  comparisons. Check `summary(x)$screening` for contributing counts and
  rerun older MH results on the original calibration.
- Standalone DFF results, printed summaries and workflows now withhold
  split-model tests when saved refit checks cannot be verified. Descriptive
  contrasts remain available. Recreate old summaries from checked results
  or rerun the analysis on the original ratings.
- Verified testlet fits retry a free testlet variance if the likelihood
  increases away from zero on the last quadrature refinement. This can
  recover a fit previously flagged for a large projected gradient.
  User-specified zero variances remain fixed.
- New testlet panels are checked separately for numerical integration
  accuracy, including both terms for conditional log prediction. Fitted
  person tables respect the requested interval level for fair scores.
  Methods withhold inference from older unchecked or self-checked fits.
- Cumulative logit DFF checks rank and separation before estimation.
  A failed interaction screen alone does not suppress the uniform test.
  Re-run earlier logistic screens to apply these checks. Summaries,
  workflow reports and tables withhold saved logistic contrasts and
  tests when the separation check version is unknown. Support counts
  remain available.
- Single and batch testlet fits retain FairM, FairLower and FairUpper in
  `fit$person`. Set `include_fair = FALSE` to defer scoring to `predict()`.
  Both paths now verify quadrature by default with the same starting orders
  and optimizer controls. This may increase batch run time. Skipping verification
  withholds inference, person scores and predictions. Refit previously saved
  unverified fits and fits at the quadrature limit before using their intervals.
- A testlet axis at 243 nodes is checked against 242 nodes. The largest
  discrepancy across single-axis and joint checks determines stability.
  AIC and BIC count free variances estimated at zero. Negative constraints,
  invalid batch controls and factor-coded prediction weights are rejected.
  Retained prediction rows require unit observation weights.
- DFF summaries identify repeated ratings for the same person and level.
  `analyze_dff(repeated = "withhold")` or `dff_repeated = "withhold"` in
  workflows keeps descriptive contrasts and withholds tests when this occurs.
  The default remains a screen sensitive to unmodelled local dependence.
- Batch fits accept `FUN` to retain just the result of a function applied
  to each fit, including failed replicates.
- Testlet searches reuse quadrature rules, skip exact zero weights and
  avoid projecting individual scores at intermediate optimization steps.
  Verification still compares zero and broad starts on a common grid.

- Verified testlet fits now compare additional zero-variance and broad
  starts on a common quadrature grid. This can reveal a better solution
  at a boundary and withhold previously reported inference. Verified batch
  fits use independent starts across columns.

- Two-stage testlet fits reuse conditional integrals for repeated single
  ratings with the same design and score. Each parent block keeps its
  own weights, including when re-estimating a variance initially at zero.

- Testlet MML now re-estimates a free person variance when it reaches
  zero and the refined likelihood increases away from zero. This can
  restore inference after a coarse quadrature fit. Fixed variances are retained.

- Page through DFF support, contrasts and facet precision plots with
  `per_page`. Print the result to advance with Return on an interactive
  graphics device, set `ask = FALSE` for continuous output, or request a
  single `page`. Scales are shared across pages. A limited DFF plot
  now shows how many levels are displayed.

- Use `print(dff, type = "support")`, `summary(dff)$support` or
  `plot(dff, type = "support")` to inspect distinct persons, overlap and
  score frequencies in both groups, including excluded elements. The same
  counts appear in `summary(wf)$dff_support` and `plot(wf, type = "dff_support")`.
  These plots default to viridis. DFF tests are unchanged.

- Testlet summaries now separate optimizer convergence, readiness for
  inference and the availability of each variance interval. Use
  `summary(fit)$variance_intervals` or `confint(fit, "variance")` to
  distinguish fixed values, zero estimates and upper search limits.
  Comparisons with additive MML include the testlet intervals and design.
  `AtMinimum` flags stages that just meet a replication requirement.
  These diagnostics leave the estimation and replication rules unchanged.

- `mfrm_testlet_batch_fit()` validates integer scores before conversion.
  A fractional score can no longer be silently truncated. Invalid later
  columns retain their position and report `invalid_replicate_score`.
  The first column still needs to be valid to set up the shared design.

- `check_mfrm_testlet_design()` maps retained rows to within-person blocks
  and counts pairs sharing each stage before estimation. Testlet summaries
  and precision plots now report the observed group sizes. The replication
  rules are unchanged. Failures give the observed counts for each stage.
  Testlet weights must be numeric. Factor codes can no longer be
  mistaken for observation weights.

- `plot(wf, type = "facet_precision")` pairs observed-score G-study variances
  with calibrated facet locations and their uncertainty. `plot()` on a
  testlet fit pairs latent person and block variances with facet locations.
  Both plots distinguish unavailable intervals and fixed parameters.

- For complete crossed ratings, `mfrm_g_study()` accepts named
  `facet_roles` and optional `fixed_weights`. D-study plans retain every
  fixed level, vary only random facets and count the original rating rows.
  Use `g_facet_roles` and `g_fixed_weights` in the workflow. Omitting the
  new arguments preserves existing analyses.

- `analyze_dff()` now records the number of ratings and distinct persons
  by group for every calibrated level. Check `$eligibility` for exclusions
  before testing and `InferenceReason` for unavailable tests. Workflow
  reports include the same counts. `summary()` identifies the tests in
  the adjustment and distinguishes missing shared strata from constant
  scores in a Mantel-Haenszel screen. Set `dff_min_obs`, `dff_focal` and
  `dff_p_adjust` to match a direct analysis. The defaults remain two
  ratings per group in workflows and ten in direct analyses. When no
  rater qualifies, workflows warn and retain the exclusions.

- A new guide, `vignette("mfrmr-rating-dependence")`, follows 60 essays
  through residual diagnostics, rater contrasts and individual decisions.
  The reference manual now keeps long calls within the printed examples
  and directs readers to help pages in the current package.

# mfrmr 0.4.3

Released December 13, 2026.

- A shared essay alone cannot establish a panel difference. Use
  `check_mfrm_connectivity()` with `keep_graph = TRUE` to inspect rater
  groups through persons and each active facet. Supply `response_id` for
  performance-level views. The optional RSM and PCM design rank check
  accounts for fixed abilities, facet levels and group means. Anchors
  leave observed links unchanged.

- Full CML can now return intervals for identified contrasts in a
  connected additive rating scale model with confounded locations.
  This requires a finite conditional solution and verified information
  including the free common steps. Likelihood boundaries still preclude
  these intervals. The extension does not cover PCM or interactions.

- `mfrm_contrasts()` and reports lead with the result for each comparison
  or counts for larger sets. Read `Interpretation` and `NextCheck` to
  distinguish an unidentified contrast from a usable interval crossing
  one or both tolerance limits. Run `example(mfrm_contrasts)` to see both.

- For an unidentified contrast in a converged ordinary JML fit with
  a flat likelihood and no boundary issue, `print(x, details = TRUE)`
  shows one arbitrary `NonuniqueValue` with a warning. This value cannot
  support an estimate, interval or tolerance decision.

# mfrmr 0.4.2

Released December 12, 2026.

- **Upgrading from the 0.4.1 tag.** This release includes the December 11
  update for known person abilities and facet contrasts. Supply benchmark
  abilities through `anchors` in ordinary RSM or PCM JML. Use
  `mfrm_anchor_sensitivity()` to check how each benchmark affects a contrast.

- **Local endpoint corrections.** `estimate_bias()` and
  `export_facets_tables()` accept `endpoint_adjustment = "facets"` to use
  half the smallest active weight in each cell. The default remains 0.3
  weighted points. `CrossedExpected` flags corrections that move the total
  past its expectation. Inspect the marked cells and related contrasts
  before interpreting their direction. Non-unit weights still withhold tests.
- **External reference scripts.** `check_mfrm_connectivity()` accepts
  `peer_benchmarks` to separate fixed reference work from peer assignments.
  The peer audit counts reference scripts by judge and reports how many
  span groups. The observed linkage graph keeps all assignments.
- **Operational severity.** `classification_table()` accepts
  `severity_shift` for the initial and additional ratings together or
  separately. Paired forecasts keep pilot scoring rules fixed and report
  overclassification and underclassification before and after extra ratings.
- **Missing ratings and peer assignments.** `describe_mfrm_data()`
  reports unavailable cells by other raters' scores on the same work.
  `check_mfrm_connectivity()` adds per-person peer counts, including
  reciprocal partners and cross-group assignments.
- **Score concentration.** `describe_mfrm_data()` reports raw and weighted
  percentages at the scale endpoints and in the top and bottom two
  categories. `diagnose_mfrm()` breaks down counts by rater and criterion
  using each rating's allowed range.
- **Peer assessment.** `check_mfrm_connectivity()` accepts `peer_ids` and
  optional `peer_groups` to count self-ratings, reciprocal pairs and
  assignments within and across groups. The graph is unchanged.
- **Additional ratings.** `classification_table()` accepts
  `theta_weights = "fitted"` for a pilot MML population. Use
  `shared_fraction` to assess how dependence between the two totals
  changes the predicted reduction in classification errors. The default
  retains conditional independence.
- **Sparse rating categories.** When a single rating borders a gap in
  the observed scale, `describe_mfrm_data()` now identifies its original
  input row in the warning and returns the score distribution. This also
  works after missing or zero-weight rows have been removed.

- **Uncertainty in additional ratings.** Use `calibration_reps` in
  `classification_table()` with an MML pilot and population weights to
  resample the pilot and refit all calibration parameters jointly. The
  initial and combined scoring rules stay fixed. The optional output
  includes a bootstrap SE, exploratory percentile limits and paired draws
  by initial total. A warning flags possible undercoverage. The default
  point forecasts are unchanged.

- **Rater fit plots.** Diagnosed workflows now respect
  `fit_statistic = "outfit"` and `"both"` in rater plots and dashboards.
  Each panel uses its own available mean squares and corresponding ZSTD.
  The workflow table retains its Infit-based diagnostic flags. Comparing
  plug-in and posterior methods no longer carries those flags onto
  other statistics. Fixed locations and unavailable standard errors have
  no interval bars. A nonfinite rater location no longer prevents
  screening other raters.

- **Plot labels.** Residual PCA, bias plots and interactive plots now
  omit automatic titles, subtitles and captions by default. Use
  `p + ggplot2::labs(title = "Study 1", caption = "First session")` for
  your own text. Read `attr(p, "mfrm_notes")` or set `show_notes = TRUE`
  to display the notes, including on dashboard panels and below widgets.
  Messages flag fits needing review in residual PCA and unavailable
  estimates in bias plots. Legend titles can now be renamed with
  `ggplot2::labs()`. Give all aesthetics for the same variable the
  same title to keep one legend.

- **Missing person diagnostics.** Person plots mark unavailable Infit
  separately and retain points without a usable Real SE. The quality
  control plot uses finite ability and Outfit for the person panel,
  shows the available panels even if all Infit values are missing, and
  records the numbers contributing to each fit statistic in its notes.

- **Additional ratings.** Supply `additional_plan` to `classification_table()`
  to forecast how often retaining the initial ratings and adding more
  would correct a decision or introduce an error. Population weights
  also give forecasts conditional on each initial total. Paired
  decisions use WLE or two explicit sets of summed-score thresholds.

- **Sensitivity to shared rating effects.** Use `compare_mfrm()` with
  an additive and a testlet MML fit to match person EAPs, posterior SDs
  and facet estimates. Supply `cut_scores` to count crossings in each
  direction and `facet_contrasts` to compare intervals and optional
  tolerance decisions. Unavailable comparisons are counted separately.
- Testlet contrasts now match the covariance matrix by level name when
  the facet table has been reordered. Quadrature refinement can reopen
  an estimated variance at zero when the refined likelihood increases
  into the interior. Fixed variance constraints are preserved.

- **Paired residuals.** Supply `rater_facet` and `criterion_facet` to
  `diagnose_mfrm()` to compare correlations for the same and different
  raters on the same performances. The mean difference shares the
  simulated refits requested with `pca_reps`. The diagnostic summary
  also supports a descriptive comparison without simulation.

- **Residual contrasts.** In `diagnose_mfrm()`, set `pca_reps` and
  optionally `pca_seed` to compare the first residual eigenvalue with
  simulated MML RSM or PCM refits on the same assignments. The summary
  and plot report usable refits. Component contributions are available
  alongside the loadings, including without simulation.

- **Missing ratings.** The summary of `describe_mfrm_data()` now counts
  original NAs and declared missing codes separately and together. It could
  previously report no missing values when all omissions used codes.
  Use `missing_by_level` to compare missing score rates. With an assignment
  roster, distinguish absent rows from cells with no usable ratings.
  Workflow reports also show assignment gaps by level.
- **Score spread.** Supply the rater and criterion facets to the summary
  of `diagnose_mfrm()` for SDs, endpoint counts and residual versus
  expected-score correlations in `rating_patterns$by_criterion`. Workflow
  endpoint counts now respect each rating's category bounds when criteria
  use different scales. `tidy(wf, "raters")` includes `observed_sd`.
- **Tests without raters.** The workflow guide and `fit_mfrm()` help now
  show how to fit Rasch, RSM, PCM, 2PL and GPCM models with an item facet.
- **Precision by item or rater.** Use `compute_information(by = "Item")`
  or another facet to see category probabilities, each level's contribution
  to information and the conditional SE after removing it.
- **Sensitivity of individual scores.** With `leave_one_out = "Rater"` or
  another facet, `score_mfrm_bundle()` shows how each deletion changes WLE
  scores on the same scale. Supply `cut_scores` to flag category changes.
  `render_mfrm_report()` summarizes these checks by omitted level.
- **Profile likelihood intervals.** A failed MML evaluation during a wide
  profile search could terminate R. A failed endpoint now leaves the
  other limit available with a warning. Profile calculations also support
  fits using WLE person scores.

- **Influence on a contrast.** Use `leave_one_out` in `mfrm_contrasts()`
  or `export_facets_tables()` to inspect changes after omitting a shared
  person, any person or one performance. The influence table separates
  changed decisions, loss of direct overlap and unavailable comparisons.
  The default does no extra fitting.

- **GMFRM joint estimation.** Unpenalized JML now includes estimated
  abilities in structural model SEs. Refit older calibrations to use the
  new covariance. Weak identification alone retains structural Wald limits
  with a warning and a review flag. Singular joint information gives missing
  limits and a reason. Short panels can still yield below-nominal coverage.
- **Independent reference grades.** Pass `reference` to
  `interrater_agreement()` to compare ordered grades with a benchmark.
  Use `by` to report counts, exact and adjacent agreement, absolute error
  and signed differences by examiner, criterion or occasion.
- **Screening changes.** Set `p_adjust = "holm"` in `mfrm_change_estimates()`
  to adjust two-sided tests of zero change over all planned individuals
  or groups. Pointwise intervals and tolerance decisions stay unchanged.
- **Comparing FACETS reports.** Ordinary RSM and PCM JML now distinguish
  retained, calibration and fit diagnostic rating counts. Table 7 marks fixed
  locations and leaves their estimated standard errors blank. Reliability
  tables give the number of elements used with each error estimate.
- **Fit decisions at the reporting limit.** `diagnose_mfrm()` accepts
  `zstd_limit`. Its summary shows separate ZSTD checks alongside the existing
  mean-square screen. Supply `reference` and `digits` to `summary()` to compare
  reported decisions before and after rounding. Pass the diagnostic object
  to `export_facets_tables()` to include these checks in Excel.
- **Shared persons in CML.** `mfrm_contrasts()` now counts shared persons
  whose totals lie strictly between their attainable limits. A minimum or
  maximum total contributes no information to the conditional likelihood.
- **Reading local bias.** Tables 13 and 14 in R and Excel show the target
  direction, individual 95% t intervals and the number of tests per facet
  pair. Forest plots use the same degrees of freedom as the unadjusted tests.
  The joint interaction model retains its Wald intervals.
- **Extreme cells.** A correction that reaches or crosses the other end of
  the attainable range could produce a spurious finite shift. The affected
  cell and its dependent contrasts now carry a reason for withholding the
  estimate. The default correction remains 0.3 weighted score points.
- **Changes in rater severity.** Use `mfrm_change_design()` to define a
  before–after comparison and `mfrm_change_estimates()` to estimate it.
  Planned comparisons stay in the table even when a rater misses a session.
- **Interpreting contrast intervals.** Tables explain why an interval is
  unavailable. Set `tolerance` in logits to flag practical equivalence,
  a change beyond either limit, or an inconclusive result. These decisions
  use individual, unadjusted intervals in saved contrast summaries,
  assessment reports and Excel workbooks.

# mfrmr 0.4.1

## December 11 update on main and R-universe

- **Known abilities.** Ordinary RSM and PCM JML can fix person or script
  abilities with `anchors`. Even extreme scores from those scripts contribute
  to calibration. Panel intervals condition on the supplied values. Use
  `mfrm_anchor_sensitivity()` to see what changes when each benchmark is freed.
- **Extracting results.** Use `coef()`, `vcov()` and `confint()` on facet
  contrasts, or request contrasts in `summary()` for ordinary and testlet
  fits. Use `predict()` on a saved calibration bundle to score a new cohort.

## Tagged release

Released December 8, 2026.

- **Comparing raters or panels.** `mfrm_contrasts()` reports the signed
  difference, interval and overlap. In ordinary JML, sharing an essay can
  still leave a panel difference without a finite estimate. Check the status
  for each comparison, including when reopening an older fit.
- **Ratings from the same performance.** `fit_mfrm_testlet()` fits one or
  two levels of dependence for RSM and PCM. Use `predict()` with
  `type = "log_predictive"` to evaluate predictions for held-out ratings.
- **Planning and scoring.** Compare precision and expected rubric scores
  across plans with `mfrm_plan_comparison()`. Use `simulate()` to generate ratings
  or `mfrm_calibration_bundle()` with `score_mfrm_bundle()` to apply an
  existing calibration to a new cohort.
- **FACETS tables.** `mfrmr_output_guide()` explains Tables 7, 13 and 14.
  `export_facets_tables()` writes the corresponding Excel worksheets.
- **Diagnostics and fitting.** Residual PCA keeps facet labels and explains
  when results need review. Batch fits reuse calculations. Jeffreys-penalized
  JML reports an R error if the joint information matrix is numerically singular.
- **Reproducing 0.3.2.** For the former RSM/PCM MML defaults, omit
  `population_formula` and set `population_sd = 1` and
  `control = list(quad_points = 31L, mml_integration = "fixed")`.

[Full December 8 release notes](https://github.com/Ryuya-dot-com/mfrmr/blob/v0.4.1/NEWS.md#mfrmr-041)

# mfrmr 0.4.0

Released December 4, 2026.

## Before refitting a 0.3.2 analysis

- **Population estimates.** Ordinary RSM and PCM fits by marginal maximum
  likelihood now estimate the examinee mean and SD. Rater and person estimates
  can change. Set `population_sd = 1` and omit `population_formula` to reproduce
  the earlier population assumption. Set `population_formula = ~ 1` with a
  positive `population_sd` to estimate the mean with the SD fixed.
- **Partial anchors.** A fixed element or group mean sets the facet origin. The other levels are free. Use `spec = list(centering_scope = "remainder")` to
  reproduce earlier centering of the remaining levels. Unobserved anchors now
  raise an error.
- **Linked or penalized calibrations.** Refit from the original ratings when
  using GMFRM anchors, baseline linking, multiple slope families or free
  slopes. If fixed anchors set the unit, use
  `spec = list(gpcm_scale_unit = "constraints")` to retain the earlier slope
  constraint. Baseline linking now preserves slopes and rubric settings.
  Also refit analyses using slope or facet penalties, active empirical Bayes
  shrinkage, or positive `xtreme` with GMFRM or penalized JML. Shrunk estimates
  and SEs have separate `ShrunkEstimate` and `ShrunkSE` columns.

## Scoring and reviewing raters

- Diagnostic summaries and plots use the same inclusive 0.70–1.30 Infit
  and Outfit limits. Summaries identify which statistic crossed a limit,
  in which direction and how many ratings were available. MML uses
  posterior-integrated mean squares by default. A saved diagnostic retains
  its chosen limits.
- Local bias tables report positive `BiasSize` for a stricter rater on the
  usual severity scale. Group contrasts use focal minus reference. When one
  rater scores several criteria on the same performance, even person-clustered
  intervals can be too narrow. [Assessment guide](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-assessment.html)
- `fit_mfrm()` accepts facet formulas. For example,
  `~ Rater + Task + Rater:Group` estimates rater-specific group differences
  with the overall group effect fixed at zero.
- Warm's weighted likelihood estimates (WLEs) follow the calibrated origin.
  `WLEStatus` explains missing scores. Use `convert_mfrm_metric()` to change
  reporting units while preserving category probabilities. For comparisons
  across waves, `detect_anchor_drift()` accounts for uncertainty in alignment.

## Comparing models and reporting results

- Fits report weak identification and unsupported category steps. MML checks
  integration stability. Model comparisons check likelihood comparability.
  MML BIC counts people and `nobs()` counts retained ratings.
- Batch fits, group comparisons and reports trace omitted or repeated ratings
  back to the input. `fit_mfrm()` accepts `population_sd` and `category_policy`
  directly and identifies people with missing population covariates.
- Use `tidy(fit, "persons")` for person scores and `format_mfrm_table()` for
  population, fit, bias or DFF tables. Wright maps can show expected rubric
  scores. Use `plot(..., show_notes = TRUE)` to display notes. Use
  `render_mfrm_report()` to save a report.
- G-study and D-study calculations handle unequal nested replication and
  accept composite weights and singular or plural plan counts.

# mfrmr 0.3.2

- Loading mfrmr defers data-manipulation dependencies until they are needed.
  Examples for extraction and display reuse supplied calibrations; estimation
  examples continue to fit the supplied rating data.


- Expand method abbreviations in the package description and correct the
  reference identifier for Raju (1990).

- Clarify the drift model's normal quadrature grid and the available D-Study
  result accessors. `lpSolve` is now required for MML structural-boundary
  audits, keeping inference-eligibility checks available in standard installs.
- Posterior-bundle import and Stan/brms model-generation tools are not included
  in 0.3.2. Read saved bundles with their producer version; BayesianMGMFRM.jl
  interoperability is planned for a later release.
- Print common-reference Fair Average scores and intervals, pairwise bias
  contrasts and joint-model LRTs. Word fallback tables use the document default
  style. Reports reuse reliability results only for the matching calibration.
- Cut-score inversion follows the same finite facet means and reference
  discrimination as Fair(M); excluded persons no longer hide a common cut logit.
- Dataset loading covers all 13 bundled tables and provides
  `load_mfrmr_data("list", details = TRUE)` for their different column roles.
- Package citations include the CRAN DOI.


- Estimation, diagnostics, and G-Study results use `mfrm_fit`,
  `mfrm_diagnostics`, and `mfrm_gtheory`. Refit saved calibration objects from
  earlier versions using their original data and model specifications; changing
  a class label does not convert a saved object.
- Profile-adjusted JML controls and comparison-only fit objects are no longer
  supported. `JML_jeffreys` is a distinct estimator and does not reproduce
  profile-adjusted JML results. Compare fitted models with `anova()` or
  `compare_mfrm()`.
- Bias and DFF analyses require a current fitted calibration. Select the test
  explicitly with `method`; former `residual` and `refit` switches no longer
  silently choose another procedure.
- MML automatic quadrature compares two orders and records numerical sensitivity;
  unstable checks withhold inferential reporting.
- ANOVA, MINQUE(0), and Henderson G-Study estimates use consistent result
  fields while retaining estimator-specific assumptions. Balanced ANOVA keeps
  MLS intervals; Henderson intervals with Satterthwaite degrees of freedom
  below one are withheld.
- Fair Average `confint()` returns conditional ability-based score intervals.
  Legacy calibration-bootstrap and joint-delta options are not supported.

- Person-fit tables use consistent columns across supported estimators,
  including `$table`, conditional JML ability correction, and matching
  summary/plot screening flags and unavailable-state reasons.
- Explicit composite weights retain their supplied scale and named order;
  omitted weights still define an equal-weight average.
- Fits with non-unit observation weights or facet locations linked only through
  population assumptions require review before inference.
- Rater cards report central-tendency correlations by criterion and explain
  why raw residual correlations alone do not establish halo.
- Markdown and HTML report tables preserve literal pipe/backslash characters
  and HTML-special characters in identifiers and diagnostic text.

- Tidy extractors use the shared `generics` interface, including when broom
  or tidymodels is attached.
- G-Study composite weights require explicit `method = "urgenova"`; they
  no longer override a requested ANOVA or MINQUE(0) estimator.
- Henderson component intervals with Satterthwaite degrees of freedom below
  one are withheld with a reason in `confint()`, tidy tables, and reports.
- Workflows accept all supported fitted calibrations. Diagnostics are reported
  only when they match the calibration attached to the workflow.

- Calibration and new-data prediction reject duplicate identifiers in the
  person or facet covariate tables they use.
- Workflow score bounds and extreme-score flags use the fitted calibration's
  category support, including when an earlier saved workflow is reopened.
- A G-Study above four non-person facets reports its limit and leaves the
  calibration and diagnostics available in the one-call workflow.

- The unified calibration and design check reject factor-valued score
  columns before R can substitute their internal codes. Saved unified fits
  with such inputs are marked for review.
- Unified RSM and PCM MML detect rank deficiency in the joint design
  for population means and free facet locations before estimation. Saved
  fits are reviewed for the same issue when used for inference.

- Re-estimating a workflow clears diagnostics and estimator comparisons from
  the previous calibration. Saved diagnostics that disagree with the attached
  calibration are withheld until diagnostics are run again.
- New-data WLE checks person IDs and category support before scoring. EAP
  prediction with supplied ratings now explains that this scoring path is
  unavailable. Omit `newdata` to retrieve fitted EAP scores.

- Fitted models with discrimination estimates display as Generalized
  Many-Facet Rasch Model (GMFRM), with the facets carrying discrimination.
  Following Uto and Ueno (2020), this name denotes an extension of the
  constant-discrimination many-facet Rasch model. Use `model = "GMFRM"` or its retained code `"GPCM"`
  in code. The display label is available as `summary(fit)$model_label`.

- `mfrm_analysis()` connects calibration, diagnostics, G-Study and D-Study,
  plots, and Markdown, HTML, and optional Word reporting in `mfrmr`.
  The workflow steps, `tidy()`, `glance()`, `augment()`, and
  `render_mfrm_report()` are available from the same package. Saved workflows
  retain their class, and `tidymfrm()` is a compatibility alias.

- Assessment reports share estimator notes, facet separation, agreement with
  model expectations, extreme-score proportions, anchor displacement, and
  multivariate G-Study covariance and effective weights across formats.
  A common reference plan can include conditional original-scale intervals.
  Select a rater for a focused feedback report. Connectivity audits can also
  report algebraic connectivity and panel effective resistance.
- Baseline drift screening uses declared stable reference anchors for linked
  comparisons. Unqualified comparisons with separately centered estimates are
  reported as unavailable. Anchor displacement is reported separately as a
  conditional one-step diagnostic.

- Rating plans now apply their counts to information curves for fitted calibrations.
  Observed exposure can also be reported per person. The original
  one-per-context reference curve remains available by default.
- The design check reports Person-by-rater components and individual linking
  persons separately from the multi-facet graph.
- Pathway plots can show Infit and Outfit side by side. Residual PCA is
  available on request for fitted calibrations, with a first-contrast plot.

- Fits from a shared-design score matrix retain the ratings from their own
  replication for residuals, diagnostics, and reuse. The batch fitter checks
  every column against the common design and rubric.
- An unidentified urGENOVA variance decomposition or too few complete
  observations signals `mfrm_gstudy_unavailable` for callers that retain
  results from other analyses.

- Local GPCM bias calculations retain fitted discrimination products and slope
  formulas. Joint bias refits preserve the source model specification and use
  the common nested-likelihood checks. Unsupported split-DFF specifications are
  rejected; supported refits retain weights, population covariates and controls.
- Bias, DFF and diagnostic outputs distinguish unavailable inference from a
  negative screen, including summaries, plots and reasons for missing values.
  Split DFF checks both refits; fixed-calibration methods check the source.
- G-Study and D-Study return NA with a reason for zero total variance or invalid
  projected variance, preserving a defined zero coefficient where appropriate.
  Saved G-Study displays recalculate these states from stored variances.

- GPCM Wald slope intervals now use log-slope uncertainty and exponentiation,
  matching their documentation and retaining positive endpoints. Model and
  person-clustered sandwich intervals both use this construction.
  Slope plots use these intervals too. Unified person, facet and slope plots
  withhold interval bars when calibration is not ready, retaining descriptive
  points and the reasons in plot notes.
- The measurement tutorial uses matching 31-point integration for nested
  RSM/PCM/GPCM comparisons. The G-Study tutorial explains equal-budget planning,
  relative versus absolute decisions, and the limitations of interval and
  design projections.

- Correct uncertainty and validation in the unified engine:
  - Reject unidentified G-Study designs; use the actual assignment pattern in
    Gaussian plug-in component covariances, including unbalanced observations.
    Honor `missing = "error"` and require positive integer D-Study counts.
  - Require matching observations, weights, likelihood settings and eligible
    fits for nested LRTs. Record optimizer convergence separately from inference
    readiness; detected structural MML boundary directions prevent intervals
    and ordinary classification.
  - Use posterior variance decomposition for EAP reliability and recompute
    diagnostics and fair scores from the selected primary EAP/WLE score.
  - Include full structural covariance, steps, slopes and interactions in
    conditional prediction SEs; person-score uncertainty remains excluded.
  - Apply `missing_codes` before unified estimation, honor weighted common
    `reference_plan` scoring, and reject duplicate unit-rater ratings in
    agreement calculations. Common-plan unified scores are plug-in predictions;
    request a conditional interval with `fair_se = TRUE`. The interval holds
    the calibration and reference plan fixed. The point prediction is not a
    posterior mean of the transformed score.
  - Document category support as `Level`, `Min`, `Max`, and add explicit S3
    method signatures, uncertainty definitions and eligibility conditions.

- Consolidate the public API around the analysis workflow and standard R S3
  methods (`predict()`, `coef()`, `vcov()`, `confint()`, `anova()`, `plot()`,
  `fitted()`, `residuals()`, `logLik()`, `AIC()`, `BIC()`, `nobs()`, `summary()`,
  and `print()`), removing external-software wrappers (`TAM`, `ConQuest`, and
  `FACETS` importers/crosswalk guides).
- Upgrade `fit_mfrm()` (unified C++ estimation),
  `check_mfrm_connectivity()`, and `mfrm_batch_fit()`:
  - Native C++ solvers for Joint Maximum Likelihood (`"JML"`), Jeffreys/Firth
    penalized JML (`"JML_jeffreys"` with exact Block-Schur inverse-information
    SEs), Marginal Maximum Likelihood (`"MML"` with observed and person-clustered
    sandwich covariances, `EAP`, and Warm's 1989 `WLE`), Conditional Maximum
    Likelihood (`"CML"` for `"RSM"` and `"PCM"` via elementary symmetric
    polynomials with full conditional covariance and `WLE`), and GMFRM
    (`model = "GPCM"`, `"MML"` for one or two discrimination facets and
    `"JML"` for one discrimination facet, with `"full_predictor"` and `"ability_only"`
    slope parameterizations, `slope_prior_sd` log-normal regularization, Warm
    GPCM `WLE`, and 4-level nested affine LRTs).
  - Full C++ support for `group_anchors`, `facet_shrinkage` (`"empirical_bayes"`
    and `"laplace"`), multi-facet collinearity rank checks, and MML latent-regression
    boundary separation checks (`lpSolve`).
  - Automatic pre-estimation connectivity and interior-category support warnings
    (`warn_connectivity = TRUE`).
  - Extended `step_constraints` (fixed and shared thresholds across `MML` with
    fixed or estimated normal populations, `CML`, `JML`, and `JML_jeffreys`,
    with Wald, sandwich, and 1D profile-likelihood `confint(..., se_type = "profile")`
    intervals and affine-subspace `anova()` / `compare_mfrm(nested = TRUE)` LRTs).
  - Declarative `category_support` for mixed binary/polytomous criteria with
    exact zero probability outside supported categories.
  - Explanatory `RSM`/`PCM` (`facet_formulas` + `facet_data`) for linear
    covariate decomposition of facet locations, including `predict()` on unseen
    facet levels and nested LRTs.
- Accelerate `estimate_bias()` and `analyze_dff()` in C++:
  - `estimate_bias()` supports single-pair and `interaction_facets = "all"` C++
    bias tables, defaulting to the FACETS 4.5.2/4.5.3 `RajuSA-Welch`
    (von Davier, 2025; Raju, 1990) integer-truncated degrees of freedom
    (`df_method = "facets"`, with `"classical"` Welch-Satterthwaite also
    available), plus joint C++ interaction refits (`method = "joint"`).
  - `analyze_dff()` adds warm-started parallel C++ split-element `"mml_lrt"`
    (with latent-regression impact control and sandwich SEs), `"cml_lrt"`,
    `"raju_welch"`, `"mh"`, and `"logistic"`.
- Unify `mfrm_g_study()` (adding non-iterative Henderson Method 1
  `method = "urgenova"` for crossed and nested multi-facet designs, multivariate
  composite `weights`, and Satterthwaite/delta-method `confint()`) and
  `interrater_agreement()` (exact/adjacent agreement, weighted kappa, Gwet's
  `AC2`, Krippendorff's `alpha`, and `ICC`).
- Unify all `plot()` S3 methods on `ggplot2` (including `"wright"`, `"pathway"`,
  `"steps"`, `"category_curves"`, `"persons"`, `"raters"`, `"person_fit"`,
  `"residual_qq"`, `"slopes"`, and `"qc"`) with color-vision-safe `"okabe_ito"`,
  `"viridis"`, and strict `R == G == B` `"monochrome"` palettes paired with
  redundant point `shape` and `linetype` encodings.

# mfrmr 0.3.1

- Add `fit_mfrm_drift()` (`"mfrm_drift"`) for non-Bayesian Markov
  rater-severity drift modeling across ordered scoring waves, sessions, or days
  without MCMC sampling (adapted and generalized from Uto, 2023). Examinee
  abilities are integrated by normal quadrature, inner parameters use the exact
  analytical Louis (1982) observed information matrix with optional sum-to-zero
  fixed facets (`facets`) and shared (`"RSM"`) or rater-specific (`"PCM"`) steps,
  and rater-specific log-drift SDs are estimated by Laplace-marginalized
  Empirical Bayes with Kass-Steffey (1989) hyperparameter covariance propagation
  (`TotalSE` vs `ConditionalSE`), cross-wave bridge-person checks, reference-wave
  `FairM` prediction (`predict()`), and CVD-safe trajectory, contrast, and
  drift-SD plots (`plot()`, `plot_data()`, `as_ggplot()`).

- Supplying either rating bound now preserves the rubric by default. Use
  `category_policy = "collapse"` to reproduce earlier fits with gaps. Facet
  interval tables from MML fits carry the source fit and identification status.

- ZSTD comparisons retain unavailable decisions. Design simulations count
  exact values of -2 and 2 in the ZSTD screening rate. `fit_measures_table()`
  shows both strict and inclusive ZSTD flags at the requested cutoff and
  preserves the df convention of saved diagnostics. Rebuild older fit tables
  from their diagnostics to update the companion columns.
- Dashboard MnSq screening includes both endpoints in the review band. Rebuild
  saved dashboards from the fit and diagnostics to update their flags.
  Diagnostic summaries and misfit casebooks accept `lower` and `upper`.

- Reject additive RSM/PCM MML fits when the observed ratings and latent
  regression permit population or facet locations to diverge. Designs requiring
  a numerical boundary check use the suggested package `lpSolve`. Recalculating
  adjusted scores from an affected saved fit also reports the boundary.

- Direct RSM and PCM MML fits support fixed and partially shared centered
  step offsets through `spec$step_constraints`, including estimated normal
  `population_formula` designs, affine step-subspace nested likelihood-ratio
  tests in `compare_mfrm(..., nested = TRUE)`, and reuse in a new R session.
- `diagnose_mfrm()` computes MML `Person` separation and reliability from the
  Bayesian EAP posterior-variance decomposition
  `Var(EAP) / (Var(EAP) + mean(SE^2))` rather than unshrunk variance
  subtraction. Recreate saved MML diagnostics to update `Person` reliability.
- `fair_average_table()` supports `reference_plan` on native additive RSM/PCM
  MML fits (returning strictly monotone EAP plug-in scores plus conditional
  quadrature `PosteriorExpectedScore` and `PosteriorScoreSD`) and records
  `pcm_exposure_audit` when incomplete PCM step-scale exposure causes
  measure-vs-fair rank inversions.
- `compute_information()` adds `exposure_basis = "per_person_average"` to scale
  observed context weights and `ConditionalSEM` to one active Person without
  constructing a manual rating plan.
- `plot(x, type = "fit_pathway", fit_scale = "zstd")` keeps dimensionless
  FACETS fourth-moment df primary in its plot payload when
  `zstd_method = "facets"`.
- Upgrade `ggplot2` diagnostics and color-vision accessibility across presets:
  - `standard`, `publication`, and `compact` use Okabe-Ito and Paul Tol
    color-vision-safe palettes paired with redundant point shapes, line types,
    and direct status markers; `monochrome` uses pure neutral grayscale with a
    monotonic luminance ramp for diverging correlation and residual heatmaps.
  - `plot(fit, type = "wright", renderer = "facets")` renders the FACETS Table
    6 star, signed-facet, and scale-threshold layout directly as a `ggplot`
    object, and native Wright maps show facet orientation polarity (`(+)` vs
    `(-)`).
  - Dedicated `ggplot2` converters replace generic tabular fallbacks for
    `"facet"`, `"person"`, `"step"`, `"person_fit"` (both `"meansquare"`
    Infit-vs-Outfit bubble scatters with marginal histograms and `"loglik"`
    ranked `lz*`/`lz` lollipops), `"marginal_fit"`, `"marginal_pairwise"`,
    `"unexpected"`, `"facets_chisq"`, `"guttman"`, `"residual_matrix"`,
    `"trajectory"`, `"reliability"`, `"shrinkage"` (`view = "funnel"`), and
    named-facet design grids.
  - `plot(fit, type = "qc")` renders all nine documented diagnostic panels;
    `plot(fit, type = "apa_summary")` adds a structured model-and-readiness
    summary card; `plot(fit, type = "pathway")` places step markers on the
    expected-score curve; `plot(fit, type = "thresholds")` offsets disordered
    step crossings with dashed brackets and triangle markers;
    `plot(fit, type = "residual_qq")` adds a 95% normal order-statistic
    pointwise reference band; category-curve and `mfrm_d_study()` projections
    pair colors with distinct line types and integer facet-count ticks;
    `preset` is now accepted across `facet_equivalence`, `facet_dashboard`,
    `run_qc_pipeline()`, `compute_information()`, and report bundles; and
    composite dashboards suppress outer coordinate axes when restyled with
    `ggplot2` themes.
- D-study planning tables now show the facet counts for each scenario,
  including comparisons saved with 0.3.0.
- Peer-review design summaries count reciprocal pairs between distinct students.
  For earlier summaries, rerun `review_peer_design()` on the saved simulation.
- Casebook person views include person fit flags. Warnings and source counts
  include element fit. Unexpected-response tables retain their columns when
  no evaluated rows are flagged.
- Data preparation shows why ratings were dropped. Fixed-facet reports show
  the recorded reasons when intervals are unavailable.
- Fit summaries point to identification and interval eligibility. `mfrm_report(...,
  style = "rater")` now supports native additive one-family GPCM fits alongside
  RSM/PCM and two-family GPCM, withholding working values when primary slope
  estimates are unavailable.
- Replace internal `stringr` helpers with base R equivalents and remove `stringr`
  from `Imports`, avoiding runtime failures when optional `stringi` binaries are
  unavailable.

# mfrmr 0.3.0

- Consolidate related S3 method and `mfrm_report()` component help pages into
  shared reference topics while preserving all help aliases, formulas, scale
  and identification notes, unavailable-result states and runnable examples.
  Extended historical and benchmark discussions move to website articles.

- Reuse matching PCA-free diagnostics in optional diagnostic-screening reports.
  Report audit fields and optimization replay remain unchanged; report work
  remains outside the replicate's `ElapsedSec` value.

- Return a typed, zero-row component index for empty saved plot data instead
  of failing in `plot_data_components()`. Existing plot data remain unchanged.

- Use `score_comparison_table(..., screen = "williamson2012")` instead of the
  former `automated_scoring_table()` interface. The generic default still
  applies no thresholds. Score/reference column names replace the earlier
  automated/human names; see `mfrmr_api_migration_030` for argument and output
  mappings. Earlier saved result lists remain readable.

- Consolidate facet statistics, precision, bias iteration/pairwise, DFF,
  checklist and reference-review reports in `mfrm_report(x, type = ...)`.
  Their dedicated entry functions are removed; specialized help and old help
  aliases remain. Result classes, calculation defaults and saved-result methods
  are retained. Use complete named component options; unsupported or duplicate
  options are rejected, including options formerly ignored by `dif_report()`.
  See `mfrmr_api_migration_030` for the seven replacement calls.

- Use `mfrm_report(..., type = "iterations")` for replayed estimation diagnostics
  and `type = "bias_interaction"` for ranked interaction-bias reports. The former
  dedicated entries are removed. Replay still runs optimization; saved bias
  estimates can be reported without recalibration. Result classes and methods
  remain available.

- Compare D-study plans through `compare_mfrm(d, assumption = "normal", ...)`.
  The former `mfrm_multivariate_d_compare()` entry is removed; result classes,
  paired covariance, inference scope and saved-result methods are retained.

- Prevent integer overflow when comparing large future rating counts.
  Integer- and double-stored counts now yield the same comparison calculations.

- Consolidate specification, data-quality, category-structure and category-curve
  reports in `mfrm_report(fit, type = ...)`. Their dedicated entry functions are
  removed; see `mfrmr_api_migration_030` for replacements. Named component options,
  defaults, result classes, summaries and plots retain their meanings.
  Collected-result reports continue to use `mfrm_report(res)`.

- Make `mfrmr_output_guide()` show the five central analysis routes by default.
  Use `scope = "all"` for the full specialist catalogue. Explicit scopes,
  including the six-row `"public"` and `"beginner"` routes, keep their meanings.

- Share standard summary-table assembly and printing while preserving table order, conversion rules, reporting roles, descriptions and console output.

- Retain both series and their colours in appendix-role plot legends and
  correct their ggplot conversion, including older saved plot data. Keep
  appendix preset names separate from visual style settings. Older plot data
  with only one recorded colour use the default for the missing series;
  recreate the plot from its original bundle and palette for both custom colours.

- Keep posterior contrasts with different parameter quantities or scales out
  of a shared plot axis. Mixed summaries and reports remain available;
  select a common quantity and scale for each figure. Label slope contrasts
  and log-slope contrasts separately from location contrasts. Recreate plots
  from saved posterior results; no new sampling is required.

- Correct unavailable-plot status and missing uncertainty reasons when
  corrected JML finds no supported point solution. Valid points remain
  available when only RootSE is unavailable. Recreate results and reports
  from a saved fit to update the status; refitting is unnecessary.

- Speed up two-family GPCM EM fitting by omitting unused reporting tables
  during likelihood evaluations. Numerical controls and returned results
  are unchanged.

- Update imputed-feature validation tests for the logical-class restoration
  in `mice` 3.20.0. Clustering behavior and input validation are unchanged.

- Connect rating-plan comparisons with rater feedback and saved results in
  the visual tour. Clarify uncertainty and draft-completeness messages while
  preserving estimates, availability decisions and saved field names.
  Decision text is consistent in tables, print and HTML, including redisplayed
  older saved decisions. Rating-plan links open the comparison directly.
  The G-theory saving example retains resource reviews, report context and
  edited ggplot figures alongside the corresponding studies.

- Allow `compute_information()` to evaluate an explicit per-Person rating
  plan for supported additive MML fits, using fitted facet levels and rating
  counts. Saved plots retain the plan, its fixed-calibration interpretation
  and any use of exploratory GPCM coordinates. The default observed-exposure
  calculation is unchanged.

- Add separate limiting-likelihood point estimates for supported one- and
  two-family GPCM MML fits with one globally unused endpoint category.
  Original data and full-model boundary status are retained. Available slopes,
  original category labels, reduced-coordinate tables and numerical failures
  are carried through summaries and reports. Limiting curves include the
  unused endpoint at probability zero; ordinary intervals remain unavailable.
  Displaying an old saved fit does not trigger a refit.

- Correct MML boundary reporting for unpenalized RSM/PCM and GPCM fits with provable
  improving likelihood paths from extreme free facet levels or unused endpoint categories,
  including centered facets with a free compensating location or population mean.
  Finite Person EAPs no longer label these full models as having a finite maximum.
  Saved-fit summaries explain retained optimizer coordinates, and ordinary
  structural intervals are withheld on boundary evidence. Likelihood calculations
  and category recoding defaults are unchanged.
  Two-family GPCM no longer reports endpoint-boundary optimizer values as
  primary point estimates. Rebuild affected saved result collections from
  their saved fits; model refitting is unnecessary for this reporting correction.
  Boundary optimizer values are not used for fitted curves or rater estimates.

- Label empty exact-F confidence sets explicitly in D-study interval plots,
  distinguishing them from numerical unavailability and an estimate of zero.
  Estimates and interval calculations are unchanged.

- Clarify the inputs, returned objects and first tables to read for model
  summaries, diagnostics, result collection, reports and bias screening.
  Consolidate repeated explanations while retaining uncertainty and
  availability conditions. Explain estimate direction, posterior SD versus
  structural SE, fit-adjusted reliability and GPCM working versus primary
  values. Clarify one-step displacement, diagnostic averaging, cumulative-logit
  coefficient direction and observed-score covariance units. Numerical
  calculations are unchanged.

- Shorten the `fit_mfrm()` entry help around inputs, results and a first
  analysis. Detailed argument definitions, equations and estimator-specific
  conditions remain available in the installed `fit_mfrm_technical_details`
  reference. Fitting behavior and defaults are unchanged.

- Refine the shared plotting theme with a white canvas, lighter grids and
  more spacing. Axis and legend text now scale with ordinary ggplot theme
  edits. Existing presets and palettes remain available; saved statistical
  plot data are unchanged. The visual guide explains customization, export
  dimensions and saving edited ggplot objects.

- Wright-map group distributions now use a common, adjustable density bandwidth
  and retain Person-level rug marks, empirical CDF values, counts and exclusion
  reasons. Conflicting group labels are rejected, and the main map's Person
  exclusions also apply to the group display. These are descriptive distributions
  of fitted estimates, not latent population densities or DIF/DFF tests.

- Correct unified report text and exported figure descriptions that labelled
  saved profile-likelihood intervals as normal intervals. Mixed-method reports
  retain each interval's method and distinguish source estimates from
  reoptimized profile centers; estimates, bounds and availability are unchanged.

- `ordinal_logistic_table()` now accepts two or more groups, retaining the
  existing two-group results. It separates omnibus uniform, nonuniform and
  joint tests from reference/focal point odds ratios, and records each group's
  counts and ranges. All groups must share a positive-width matching range;
  repeated Person-target ratings remain unsupported. The extension does not
  establish small-sample error rates or account for matching-score uncertainty.

- `mantel_haenszel_table()` now offers explicit `method = "gmh"` for matched
  multi-category and multi-group association tests. It retains declared
  categories, group counts, excluded responses and unavailable tests; binary
  MH defaults are unchanged. GMH requires asymptotic inference and independent
  Persons within each target, and does not estimate a severity difference or
  a common odds ratio.

- `mfrm_facet_intervals()` now supports native-scale main effects and contrasts
  in RSM/PCM MML models with one fitted two-facet interaction. Intervals use
  full joint covariance, retain dependent levels and numerical refusals, and
  distinguish equal-level average severity differences from criterion-specific
  differences. This does not establish small-sample coverage.

- Simplify package and reference help around analysis questions, inputs and
  results. Keep worked procedures in existing tutorials and calculation/uncertainty
  specifications in specialist help. Consolidate data review, screening, plotting,
  intervals, reporting and saved-analysis guidance, preserving model conditions.
  Remove development-stage language from comparison guidance; clarify CML scope,
  diagnostic screening, conditional uncertainty and displacement calculations.
  Repair PCA and workflow plot-data examples. Align plotting and saved-posterior
  instructions with the current interface. Measurement, observed-score planning
  and rater feedback remain optional analysis branches.

- Reject diagnostics from a differently sized fitted dataset with the intended
  mismatch message, without unrelated factor-comparison warnings.

- Speed up continuous Person intervals in fitted-object and portable-calibration
  scoring by reusing integrated probability masses to bracket the endpoints.
  Integration tolerances, tail checks and scoring qualification are unchanged.

- Speed up `score_mfrm_persons()` for ordinary RSM fits by reusing the native
  response-likelihood calculation. Continuous integration, interval checks,
  cut-score probabilities and calibration-conditional uncertainty are retained.

- Refresh the bundled example diagnostics with the affected-response counts
  used by the ZSTD safeguards, retaining their fitted models.

- Consolidate plotting documentation around public `plot()` methods and the
  migration guide. Internal renderer topics no longer appear in installed help;
  view controls, interpretation and available result tables remain documented.
- Use reproducible saved synthetic fits in centrality and Person-scoring examples
  so readers can focus on the reported quantities without recalibrating models.

- Direct RSM/PCM MML with an intercept-only normal population and direct
  anchors on the noncentered facet can now estimate population SD. Fixed or
  adaptive integration is supported. Model-based facet/population intervals
  can include supplied independent-source anchor covariance, including its
  contribution to estimated log variance. Shared Persons, drift, source-to-new
  population mean contrasts and profile/sandwich extensions remain outside
  this route; numerical checks do not guarantee interval coverage.

## Migration from 0.2.4

- `fit_mfrm()` groups advanced model choices in `spec` and numerical settings
  in `control`. Existing flat calls and `do.call(fit_mfrm, ...)` remain
  supported when arguments use their complete names. Only the first four
  positional arguments (`data`, `person`, `facets`, `score`) retain their old
  positions; name later arguments. Abbreviations routed through `...`, such
  as `quad_point`, must become `quad_points` or
  `control = list(quad_points = ...)`. See `?mfrmr_api_migration_030`.
  A named `spec` can be reused across `describe_mfrm_data()`,
  `review_mfrm_anchors()`, `fit_mfrm()` and `export_mfrm_model()` within their
  respective supported scopes; a valid native specification need not be
  exportable. Detailed equations, identification rules and return-object
  provenance are in `?fit_mfrm_technical_details`.

Because this development series removes 35 overlapping public entry points in
favor of arguments and standard S3 methods, this interface-changing release is versioned as
`0.3.0`. Update scripts using the former names before upgrading:

- Use `mfrm_cluster(x, k, method = "pam")`, choosing `"pam"`,
  `"hierarchical"`, or `"kmeans"` as the method.
  The default remains PAM; method-specific geometry, settings and result
  classes are unchanged. The three method-specific names are no longer exported.
- Use `update(calibration, status = "validated")`, choosing `"validated"`,
  `"frozen"`, `"superseded"`, or `"retired"` as the target state.
  The four former transition functions are no longer exported. Validation
  requirements, permitted transitions and immutable frozen records are retained.
- Use `normalize_conquest_overlap_tables(..., input = "files")` for extracted
  table files; `input = "tables"` keeps the existing data-frame route. The
  former `normalize_conquest_overlap_files()` is no longer exported.
- Use `mml_quadrature_sensitivity()` for supported MML families and
  `read_facets_results()` for FACETS Scorefiles and fit tables (pass the
  returned `mfrm_facets_results` object or file path directly to
  `facets_fit_review()`). The former `gpcm_mml_quadrature_sensitivity()`,
  `import_facets_fit_table()`, and `read_facets_fit_table()` names are no
  longer exported.
- Use `import_irt_fit(fit, model = ..., source = "auto")` to import supported
  `mirt`, `TAM`, and `eRm` fits; `import_mirt_fit()`, `import_tam_fit()`, and
  `import_erm_fit()` are no longer exported separately.
- Use `mfrmr_output_guide()` with `scope = "intervals"`, `"visual_templates"`,
  `"gpcm_capabilities"`, or `"calibration_capabilities"` for the static route
  and capability matrices formerly exported as `mfrmr_interval_guide()`,
  `visual_reporting_template()`, `gpcm_capability_matrix()`, and
  `mfrm_calibration_capabilities()`.
- Read `fit$config$anchor_review` (or call `review_mfrm_anchors()`) and
  `diagnostics$precision_review` (or call `precision_review_report()`) directly;
  the `anchor_review()` and `precision_review()` wrapper accessors are no longer
  exported.
- Use `analyze_dff()` for the former `analyze_dif()` alias, and
  `review_mfrm_imputations(..., impute_ids = ids)` for the former
  `mfrm_response_imputations(..., impute = ids)` alias. These aliases are no
  longer exported; the latter reviews supplied completions and does not impute.

See `help("mfrmr_api_migration_030")` for exact replacements. Existing saved
result classes (including legacy `mfrm_design_evaluation_plot_data` and
`mfrm_signal_detection_plot_data` objects) retain their `summary()`, `plot()`,
and `as_ggplot()` methods. These interface changes do not change the underlying
statistical targets or inference eligibility.

## New capabilities and fixes

- Withhold standardized Infit/Outfit (ZSTD) when a diagnostic scope contains
  finite JML optimizer proxies for infinite primary Person estimates, or when
  the selected standardization has fewer than one degree of freedom. Such
  values could otherwise become spuriously large and positive. Mean squares,
  row counts and point estimates retain their existing definitions; affected
  summaries explain the missing ZSTD. Recompute diagnostics from saved fits
  without refitting before reusing affected older reports.

- Adaptive quadrature uses the original R calculation if the native posterior-mode
  search cannot bracket a root or converge. An unfinished search no longer returns
  a finite endpoint as a successful mode; non-finite evaluations remain explicit errors.

- Numerical regression checks now allow explicitly bounded floating-point
  differences when adaptive moments or sampling covariances are recomputed
  with alternative BLAS/LAPACK implementations. Diagnostic decisions and
  saved-object identity remain checked separately; estimation algorithms and
  convergence criteria are unchanged by this portability fix.

- A website-only ICNALE GRA essay-rating workflow connects licensed-data
  preprocessing, RSM/PCM and GPCM comparisons, local rater feedback and a
  fixed-CAF observed-score assessment plan. It includes common-scale location
  and descriptive Pathway plots, and bounded TAM/ConQuest comparisons.
  The source repository supplies code;
  corpus data and individual results are not redistributed or run during
  package checks or website builds.

- Direct RSM/PCM and GPCM MML can now use a bounded curvature restart for
  up to 200 free parameters, including adaptive integration and estimated
  normal populations. This addresses relative-likelihood stopping before
  the gradient criterion is met. Positive curvature, objective and gradient
  checks remain required; numerical accuracy thresholds are unchanged.

- RSM/PCM location intervals no longer reject every target solely because
  individual raters leave categories unused. All categories must remain
  supported in each fitted step scope, and the full joint information,
  stationarity, boundary and finer-quadrature checks must still pass.
  Local sparse-category warnings remain visible; available Wald intervals
  are model-based approximations, not a finite-sample coverage guarantee.

- Individual two-family GPCM rater sheets now distinguish saved limiting
  estimates from full-model working values when no finite maximum exists.
  Unidentified or unevaluated targets are shown as unavailable; binary step
  offsets fixed by constraint remain zero. Sheets retain the limiting location
  reference, distinguish original and retained exposure, and do not transfer
  full-model intervals or residuals to the limiting analysis. Recreate older
  sheets from their saved results to obtain the corrected reporting.

- D-Study plan differences from `confint(..., method = "mean_square_region",
  reference = ...)` now retain shared error-component cancellations. Bounds
  can be narrower under the same normal-model simultaneous confidence region;
  point estimates and individual-plan intervals are unchanged. Diagnostics
  retain the refinement and any reason for using the preceding enclosure.

- Joint RSM/PCM interaction-cell intervals now support direct MML with an
  estimated normal population (including latent regression) and adaptive
  integration. Full-information covariance includes estimated population
  parameters. Existing fixed-standard-normal EM/hybrid support is retained;
  numerical eligibility does not establish small-sample coverage or rater bias.

- `mfrm_facet_intervals(..., method = "profile")` adds an experimental,
  explicitly requested pairwise contrast for direct RSM/PCM MML with an
  estimated normal ability population. Residual variance may reach zero and
  is reoptimized throughout the interval. Source and profile estimates remain
  separate; quadrature retries, refusals and unqualified coverage follow
  saved plots and reports. Adaptive integration handles concentrated Person
  likelihoods, while weighted matrix products reduce repeated curvature work;
  the zero-variance calculation and numerical acceptance criteria are retained. This does not replace the default Wald procedure
  or supply a general small-sample correction.

- Two-family GPCM `confint(fit, parm = "steps")` now supplies experimental
  pointwise intervals for sum-zero step offsets using full joint marginal
  information. Dependent steps retain cross-covariances; binary fixed steps
  have zero SE by constraint and no inferential interval. Numerical refusals,
  coverage qualifications and step identities persist in plots, reports and
  exports. These are not location-inclusive category boundaries or ordering tests.

- Two-family GPCM summaries and reports now distinguish numerical interval
  availability from unestablished coverage, and identify Person posterior SDs
  as conditional on fitted calibration. The scope guide explains target-specific
  uncertainty and the constraint transformation used for step intervals. This
  clarification does not change existing estimates or intervals.

- Facet count reviews now separate distinct persons from rating rows and show
  per-person exposure, marginal facet crossings and category counts, including
  unused categories. Numeric count bands replace qualitative console/plot
  labels; existing `N`, `SampleCategory` and threshold names remain supported.
  Two-family GPCM summaries and reports expose the same descriptive counts,
  separately for full-model and limiting-fit data. Counts do not certify
  precision or a sufficient sample size.
- Two-family GPCM reports point estimates separately from SE and interval
  eligibility. Converged finite solutions populate `PrimaryEstimate` with
  their numerical status; automatic integration checks no longer require
  a full covariance matrix and do not certify local curvature. All-low or
  all-high levels of any facet identify a sufficient condition for no finite
  joint maximum, independently of location centering. Supported boundary cases
  retain separately fitted limiting estimates for the remaining targets,
  including rater-owned steps and an extreme criterion without slopes.
  The reduction requires one affected facet outside the reference slope family,
  at least two remaining levels and retention of all other facet levels.
  When the affected facet owns steps or has no slopes, full-model optimization is skipped;
  unidentified slopes/steps of removed levels and binary steps fixed at zero have distinct
  status in summaries and saved reports. Deliberately skipped optimization is
  reported as `not_run`, separately from numerical failure. Boundary summaries
  direct curves to an available limiting fit and retain unavailable intervals. Numerical
  failures retain optimizer traces. Summaries, result tables and reports
  preserve these distinctions; older saved fits are not silently upgraded.
- Experimental two-family GPCM MML now accepts two slope facets among
  additional fixed additive facets. In `spec`, `slope_reference` names the
  geometric-mean-one family, independently of `step_facet` and
  `noncenter_facet`. The original full-predictor response equation, fixed
  N(0,1) population and experimental inference limits remain unchanged.
  The supported path connects fitting, checked intervals, curves, response
  diagnostics, reports and conditional new-Person scoring. Extended portable
  calibrations use format 7; original two-facet format 6 artifacts and legacy
  fits retain their meaning. Stan export from an existing fit now preserves
  extended roles through posterior reload, contrasts, intervals, plots and
  reports. Log-slope priors remain tied to the source slope reference;
  changing that reference with fresh priors changes the Bayesian model.
  Two-family simulation, JML, direct data/spec export, brms and new-Person
  posterior scoring remain unsupported. This extension is included in the
  planned `0.3.0` release.
  Numerical convergence does not establish a unique finite optimum or
  adequate estimation precision for every rating design.
- Unanchored two-family Stan bundles omit per-rating `eta` and
  `effective_slopes` from saved output. These are deterministic work vectors;
  parameter draws, `log_lik`, `y_rep`, diagnostics and posterior replay remain
  available. Previously saved bundles retain their replay path.
- Reloaded two-family fits now load the sparse-matrix arithmetic methods before
  producing a rater report in a fresh R session. Location constraints in
  reports and experimental intervals follow `noncenter_facet`, independently
  of which facet owns slopes or category steps.

- Estimated-normal-population RSM/PCM fits now record a conditional analytic
  identification check in
  `fit$data_review$estimability$normal_population_identification`. It uses
  the constrained design of Persons with repeated ratings and states its
  assumptions and unsupported cases explicitly. This separates identification
  evidence from numerical audit limits without changing interval eligibility
  or formal-inference restrictions; see `?fit_mfrm_technical_details`.

- Plotting help and supplementary examples now describe the `ggplot` return
  value consistently and use `plot_data()` to retrieve tables and notes.
- Threshold ladders now draw the stored step thresholds instead of an empty
  display. Missing steps remain unconnected, and `highlight_disorder = FALSE`
  is preserved when saving and redrawing a plot.

- Information plots now draw only the requested information or conditional
  SEM series. `type = "both"` uses separate panels and vertical scales;
  numerical values and the complete `plot_data()` payload are unchanged.
  The visual tour explains how these exposure-weighted curves differ from
  per-Person information, separation reliability, agreement and G/Phi.

- Five core tutorials remain available through `browseVignettes("mfrmr")`:
  workflow, model choice, G theory, visual diagnostics and reporting.
  Specialized tutorials are provided on the documentation website for the
  corresponding version; their source and worked calculations are retained.
  Help pages and output guides link to these articles directly instead of
  suggesting unavailable local `vignette()` calls. The workflow help explains
  how to distinguish published website documentation from development help.

- `recommend_mfrm_design()` now accepts a saved paired D-study comparison
  with scenario-keyed costs, resource limits and G/Phi/SEM point targets.
  `summary(result, planning = TRUE)` separates feasibility, point attainment
  and paired interval direction, retaining every plan and unavailable value.
  Reports, plots and appendix exports keep the review and its assumptions.
  The observed-score two-crossed-facet scope is unchanged; no winner or
  selection-adjusted guarantee is supplied. Simulation recommendations retain
  their existing behavior and do not use these new planning arguments.

- Posterior scoring now checks predictive category probabilities and
  calibration variation in expected scores at both quadrature orders,
  including Persons with no observed ratings. Predictive rows carry their
  own `IntegrationMaxDiff`, `Status`, and `Reason`; inaccurate predictions
  are withheld while valid ability summaries remain available. Increasing
  `quad_points` can resolve a failed predictive check.
- The introductory RSM example explicitly estimates population mean and SD
  and reports the current inference restriction for that route. Help explains
  the substantive location/spread constraints in the unchanged fixed N(0,1)
  defaults, CML BIC's sensitivity to extreme-score Person counts, and the
  distinction between numerical readiness and finite-sample validity.
- Optional CmdStanR execution and test dependencies (`cmdstanr`, `jsonlite`,
  `posterior`) are declared, including the CmdStanR repository. A required
  release verification command records actual live Stan execution and rejects
  skipped tests; see `CONTRIBUTING.md`.


- `export_mfrm_model(..., format = "stan")` now accepts optional
  `run_cmdstan = TRUE` and `cmdstan_args = list(...)` when `cmdstanr` and a
  configured CmdStan toolchain are available, compiling and sampling via
  `inst/model-export/run-stan.R`, saving `fit.rds`, `predictive-draws.rds`,
  `posterior-summary.rds`, and `posterior-draws.rds`, and returning the
  validated `mfrm_posterior_summary` on `$posterior` (failing closed before
  writing files when `cmdstanr` or CmdStan is absent). In addition,
  `predict(object, newdata, ...)` (`predict.mfrm_posterior_summary()`) scores
  out-of-sample Persons for calibrated ordinary RSM/PCM and one-family GPCM
  bundles (fixed standard-normal populations; also estimated intercept-only
  normal populations for one-family GPCM in Stan), separating
  calibrated-posterior marginalization (`conditioning = "posterior"`, with
  law-of-total-variance `WithinSD`, `BetweenSD`, `SD`, and
  `CalibrationVarShare`) from fixed posterior-mean plug-in scoring
  (`conditioning = "plugin_mean"`), latent ability intervals from future rating
  posterior predictive distributions (`type = c("ability", "predictive",
  "both")`), and optional cut-score classification probabilities (`cut_scores`),
  with downstream `summary()`, `confint()`, `as.data.frame()`, `plot()`,
  `mfrm_report()`, `apa_table()`, and `export_summary_appendix()` support.

- Exported Bayesian summaries (`summarize.R`) now save a checksum-bound
  chain-by-iteration draw array (`posterior-draws.rds`) alongside
  `posterior-summary.rds` without requiring the `posterior` package during
  replay. `read_mfrm_posterior(path, draws = c("auto", "require", "none"))`
  validates free-to-constrained affine/Helmert basis identities and connects
  saved joint draws to shared-calibration facet, step-transition, and slope
  contrasts, arbitrary equal-tailed credible levels, empirical draw views, and
  reports across `summary(x, contrasts = ..., level = ...)`, `confint()`,
  `as.data.frame()`, `plot(..., quantity = "contrast", view = c("intervals",
  "draws"))`, `mfrm_report()`, `apa_table(..., which = "contrasts")`, and
  `export_summary_appendix()`, while keeping lightweight summary-only
  `posterior-summary.rds` workflows unchanged. Operations requiring joint draws fail explicitly
  when those draws are absent.

- All `plot()` S3 methods now render with `ggplot2` (`ggplot2 (>= 3.4.0)` in
  `Imports`) under a unified scientific theme (`preset = "standard"`,
  `"publication"`, `"compact"`, or `"monochrome"`) and invisibly return a
  `ggplot` object (`draw = FALSE` builds the `ggplot` without opening a
  graphics device). Extract underlying tables, matrices, and figure cautions
  with `plot_data(p)` and `plot_data_components(p)` instead of `p$data$...`;
  `plot_data()` and `as_ggplot()` preserve backward compatibility with saved
  `0.2.x` `mfrm_plot_data`, `mfrm_design_evaluation_plot_data`, and
  `mfrm_signal_detection_plot_data` RDS objects. Two-continuous-variable
  scatterplots—including the new `plot(dif, type = "scatter")` route after
  `analyze_dff()`, paired and extended model comparisons, fit pathway, fair
  average, bias, PCA scores, displacement, person-fit, and recovery
  scatterplots—support aligned X/Y marginal histograms via
  `marginal = c("auto", "histogram", "none")` computed strictly over the finite
  plotted pairs (`"auto"` enables histograms for single-panel views with at
  least eight finite pairs while keeping `unavailable` / fixed-anchor exclusions
  explicit).

- `export_mfrm_model()` now accepts long-format rating `data` and a model
  specification list `spec` directly, without running native MML optimization,
  Hessian evaluation or EAP scoring first. Ordinary RSM/PCM require a fixed
  standard-normal ability population in both Stan and brms. One-family GPCM
  additionally supports an estimated intercept-only normal population in Stan;
  its fixed-standard-normal specification supports Stan and brms. Supported
  fixed non-Person anchors and group means are retained. Population regression
  and non-Person facet interactions remain outside the export scope. Existing `mfrm_fit`
  export remains unchanged, and `write_json = TRUE` (`format = "stan"`) adds
  CmdStanR-compatible `model-data.json` alongside `model-data.rds` and CSV
  label/category maps without requiring `cmdstanr` or `jsonlite`.

- Compiled C++ (`cpp11`) evaluation kernels now accelerate fixed-grid and
  adaptive Gauss-Hermite MML estimation and information/covariance routines,
  2D Gauss-Hermite quadrature in `fit_mfrm_testlet()`, conditional JML, CML
  elementary symmetric functions, and marginal fit expectations, while sparse
  co-rating aggregation removes $O(R^2)$ table expansion in
  `describe_mfrm_data()` and `diagnose_mfrm()`. Estimands, quadrature rules,
  convergence criteria, CML existence checks, GPCM profile-likelihood curvature
  checks, and pure-R reference evaluation
  (`options(mfrmr.use_cpp11_backend = FALSE)`) are unchanged.

- FACETS terminology, coverage, visual and fit-df guides now use
  `facets_guide(topic = ...)`. Their explanations and return structures are
  retained. The legacy `mfrmRFacets()` name is replaced by `run_mfrm_facets()`;
  use the same arguments. See `?mfrmr_api_migration_030` for script migration.

- Reports now recognize the historical `JMLE` label as the same estimator as
  `JML` when matching a saved fit to freshly computed diagnostics. Estimates
  are unchanged, and diagnostics from a different fitted analysis still fail.


# mfrmr 0.2.4

**Published on CRAN: 2026-10-30.** This release connects rating analysis, assessment
planning and reporting. You can move from a fitted model or rating plan to
figures, tables and an editable report while keeping its assumptions visible.

## What is easier now?

- **Turn an analysis into a report.** `mfrm_report()` now brings generalizability
  and decision studies (G/D studies),
  anchor/linking reviews, individual or batch bias screens and model-choice reviews into
  the shared reporting workflow. Editable templates help you write the Methods
  and Results, and exports keep the underlying tables and analysis. You can
  record what high scores mean alongside the results.
  See [reporting examples](https://github.com/Ryuya-dot-com/mfrmr/blob/v0.2.5/vignettes/mfrmr-reporting-and-apa.Rmd).
- **Compare plans before collecting more ratings.** Examine how specified
  rater/task counts affect the precision of a score, weighted composite or
  difference. G/D-study reports connect sources of variation to plan tables,
  figures and supported intervals. Simulation recommendations now show their
  target, criteria and candidate outcomes in summaries, plots and reports.
  See [assessment planning](https://github.com/Ryuya-dot-com/mfrmr/blob/v0.2.5/vignettes/mfrmr-gtheory.Rmd).
- **Find rating patterns that need attention.** Check assignment links before
  fitting, examine observed agreement, and prepare supported rater feedback.
  Network and residual analyses connect to tables, plots and reports; their
  exploratory findings prompt investigation, not automatic rater exclusion.
  See [agreement](https://github.com/Ryuya-dot-com/mfrmr/blob/v0.3.2/website-archive/articles/mfrmr-rating-agreement.Rmd)
  and [networks and reporting](https://github.com/Ryuya-dot-com/mfrmr/blob/v0.3.2/website-archive/articles/mfrmr-networks-and-reporting.Rmd).

Continue a default single-family GPCM analysis in Stan while retaining its
estimated normal population and supported fixed anchors. `export_mfrm_model()`
writes the code, data and parameter maps with explicit priors.
RSM/PCM and fixed-population single-family GPCM also support brms;
two-family GPCM supports Stan. `read_mfrm_posterior()` brings saved summaries,
including population mean/SD, back to figures and reports with credible
intervals and sampling review. Population regression remains unsupported.
See [model export](https://github.com/Ryuya-dot-com/mfrmr/blob/v0.2.5/man/export_mfrm_model.Rd).

Supported MML models can show fitting progress and automatically increase
numerical integration accuracy up to a user-set maximum. Two-family GPCM
retains experimental inference limits.
The [GPCM guide](https://github.com/Ryuya-dot-com/mfrmr/blob/v0.3.2/website-archive/articles/mfrmr-gpcm-scope.Rmd)
and [detailed changes](https://github.com/Ryuya-dot-com/mfrmr/blob/main/inst/NEWS-0.2.4-details.md) explain these features,
calibration reuse, external-software comparisons and numerical improvements.

The [visual gallery](https://github.com/Ryuya-dot-com/mfrmr/blob/v0.3.2/website-archive/articles/visual-gallery.Rmd)
adds ggplot2 examples with interactive Plotly views, static figures and the
underlying values for rater feedback, assessment planning and score probabilities.

Source installation requires cpp11 0.5.4 or later for compatible C++ headers.

Complete worked examples remain in the help pages. Short primary workflows run
normally; supplementary examples show how to execute them explicitly with
`example("topic", run.dontrun = TRUE)`, including their printed results. Related short summary and plot methods are
documented with their generating function; their existing help aliases remain.

Model setup, residual PCA, Q3, residual plots, halo analyses and agreement
summaries avoid calculations that their requested results do not use. The same
input checks, numerical settings and interpretation limits apply.
Simulation specifications and design reviews also avoid repeated calculations,
with unchanged design tables, recommendation rules and numerical settings.
Testlet fitting and scoring avoid redundant calculations. Scoring also avoids
work for design patterns unused by the requested Persons. Quadrature, continuous
posterior integration and accuracy checks are unchanged.
RSM and PCM marginal maximum likelihood calculations reuse response
probabilities for repeated rating conditions on a shared quadrature grid.
Integration and convergence settings are unchanged.
Model comparisons reject stale or nonstationary MML solutions before expensive
uncertainty calculations, while retaining the existing eligibility criteria.

## Before reusing an older analysis

**Installing 0.2.4 does not update saved calculations.** Corrections affect
some fit statistics, bias/fair-score calculations, uncertainty and comparisons.
Keep your original inputs, fitted objects and settings, then use the
[updating guide](https://github.com/Ryuya-dot-com/mfrmr/blob/main/inst/NEWS-0.2.4-details.md#updating-saved-analyses) to identify
which results need rebuilding. `help("mfrmr_workflow_methods")` explains the
applicable checks; not every correction requires refitting.

Simulation files also check the package implementation and numerical environment
before loading or resuming a run. An implementation change can make an older
file incompatible even when its stored numerical values remain readable.
Retain the original package installation and environment to continue that run;
use a new file path when recomputing after an update. The default
`file_refit = "never"` rejects mismatches without replacing the saved file.

Use `plot()` on result objects instead of retired standalone drawing helpers;
`help("mfrmr_plot_migration")` lists replacements. Model comparisons now reject
likelihood-ratio tests when the larger model omits terms from the smaller one;
recreate affected comparisons from the existing fits.

The detailed change record is also installed at
`system.file("NEWS-0.2.4-details.md", package = "mfrmr")`.

# mfrmr 0.2.3.1

mfrmr 0.2.3.1 was a focused CRAN maintenance release. It did not change the
public R API or fitted-model contracts introduced in 0.2.3.

* Corrected the compiled-header configuration used under link-time
  optimization so all C++ translation units use R's configured `Rboolean`
  definition.
* Removed expired FACETS/Winsteps hyperlinks while retaining the substantive
  model distinctions and bibliographic references.

# mfrmr 0.2.3

mfrmr 0.2.3 improves the reliability and interpretation of the existing
many-facet workflows, with particular emphasis on the bounded GPCM introduced
before this release. No existing exported function has been removed.

## Bounded GPCM

* Clarified the supported GPCM as an aligned, single-owner relative-slope
  model. A slope multiplies the complete adjacent-category predictor, including
  the ability, facet, interaction, and owned-step terms. This is distinct from
  loading-only GPCM variants and multiplicative generalized MFRM families.
* Corrected the default scale identification for GPCM marginal maximum
  likelihood fits. When no population formula is supplied, an intercept-only
  population model now provides the latent location and scale while relative
  slopes use their documented geometric-mean constraint.
* Added parameter-level status for free GPCM slopes. Standard errors and
  confidence intervals are reported as ordinary inferential results only when
  the fitted solution and the parameter both satisfy the relevant readiness
  checks. Optimizer- and Hessian-based quantities remain available as clearly
  labelled diagnostic evidence when formal inference is not supported.
* Improved handling of extreme response patterns. Free JML Person estimates
  remain infinite for all-minimum or all-maximum responses; finite optimizer
  values are computational traces. Optional adjusted-score tables and plot
  placements do not replace the fitted estimates. Prior-regularized marginal
  EAP estimates remain available but do not override a blocked source fit.
* Added `gpcm_mml_quadrature_sensitivity()` for explicit same-data comparison of
  a fitted GPCM-MML result across quadrature grids. It reports changes in the
  marginal likelihood, relative slopes, raw observed-information quantities,
  population scale, and fitted probabilities without silently refitting during
  `summary()` or `print()`. Results support `summary()`, `print()`,
  `as.data.frame()`, and `apa_table()`.

## Estimation and readiness

* Added pre-fit checks for category and step support and strengthened
  constrained-estimability checks for sparse many-facet designs. Unsupported
  step contrasts and structurally unidentified comparisons now stop or fail
  closed before they can be presented as ordinary estimates.
* Strengthened numerical and boundary reporting for JML and GPCM fits.
  Optimizer convergence, terminal gradients, local rank, curvature, boundary
  evidence, and formal inference readiness are retained as separate concepts.
* Corrected the alignment of MML Person EAP estimates and posterior standard
  deviations when observations or Person rows are filtered during fitting.
* Fit-level readiness is propagated to Person results, plots, model-choice
  reviews, reports, and exported tables. A finite value from a blocked fit is
  no longer presented as an unrestricted inferential estimate.

## Summaries, diagnostics, and plots

* `print()` and `summary()` for fitted models now begin with a plain-language
  interpretation status, the availability of formal inference, the main reason
  for any hold, and a suggested next action.
* Formal-inference reporting now distinguishes satisfied fit-readiness
  requirements from the
  separate precision contract. A fit-only summary does not claim formal
  inference until matching diagnostics support the standard-error,
  confidence-interval, and reliability basis.
* GPCM uncertainty labels are consistent across fitted objects, summaries, and
  plots. Intervals calculated for observation-table Wright or facet displays
  are labelled `screening_only` and are not described as confidence intervals.
* PCM/GPCM model-choice reviews retain comparison warnings and keep information
  criteria, automatic preferences, and likelihood-ratio results unavailable
  when the compared fits do not share an eligible basis. Model-choice warnings
  can also be included in exported summary appendices.
* Differential-facet-functioning refits now replay the baseline response
  family, scoring range, estimator, weighting, and numerical settings. They
  fail closed for model structures that do not yet have a valid subgroup replay
  and linking contract. `min_obs` remains a computability guard rather than a
  claim about power or adequate sample size.
* Residual-PCA results now carry machine-readable exploratory-use guards.
  Returned components and warnings are descriptive diagnostics and do not
  automatically support dimensionality or subscore decisions.
* Corrected Person-involving bias-screen collection for explicitly requested
  facet pairs and expanded machine-readable FACETS feature-coverage guidance.
* FACETS table import retains the reported numeric text and displayed decimal
  precision so rounded output is not silently treated as hidden full-precision
  data.
* The Infit-versus-measure pathway now places Infit on the horizontal axis and
  the fitted measure on the vertical axis by default. GPCM category curves
  retain estimated step-facet slopes and now state
  explicitly that additive facet effects and interactions are fixed at zero.
  Multiple GPCM curve groups are shown in separate panels with category
  legends instead of as unlabelled overlaid traces.
* Native Wright maps label every retained facet level using displaced text and
  leader lines. Step thresholds are displayed as a vertical ladder with the
  score transition and fitted logit in each label.

## Reporting and reproducibility

* Reproducibility manifests describe inputs through semantic summaries such as
  class, dimensions, fields, and missingness instead of environment-sensitive
  serialization hashes. The `digest` package is no longer required by the
  distributed package.
* Reporting, APA tables, model summaries, and plots use the same readiness and
  estimate-use vocabulary. Added fields may affect code that assumes an exact
  number of rows or columns in a summary component; selecting fields by name is
  recommended.
* APA output is described as an APA/JARS-informed drafting aid rather than a
  compliance certificate. The reporting guide now lists study-level fields
  that the fitted model cannot supply, and weighted-method prose distinguishes
  row-level likelihood weighting from replicated Person response patterns.
* External programs are not required to install or use mfrmr. Comparisons with
  FACETS, ConQuest, TAM, or immer remain model- and estimator-specific and are
  not general interchangeability claims.

## Scope

* This release does not add unrestricted GPCM, loading-only or multiplicative
  generalized MFRM estimation, native multidimensional estimation, or new
  public multivariate G-theory and D-study functionality.

# mfrmr 0.2.2

* Standardized the package's canonical joint-maximum-likelihood label as
  `"JML"` across fitted objects, engine state, manifests, and replay scripts.
  `method = "JMLE"` remains accepted only as a backward-compatible input alias
  and now resolves immediately to `"JML"`.

* Revised first-contact guides and result guidance to use reader-facing
  wording while retaining documented API and status vocabulary.

* Clarified that `maxit` is a prespecified computational ceiling rather than a
  result-selection control. Iteration-limited fits now direct users to keep the
  specification fixed, follow a prespecified ceiling sequence, and withhold
  interpretation until the numerical-readiness criteria are satisfied.

* Replaced blanket `\dontrun{}` and `@examplesIf interactive()` guards with
  checkable examples or `\donttest{}` blocks. Only the two workflows that need
  separately generated ConQuest files remain `\dontrun{}`, and only the local
  Shiny viewer remains interactive-only. This makes most examples executable
  while keeping workflows that require separately generated files clearly
  marked.
- Corrected bounded-GPCM score-side delta-method uncertainty to use the
  expected-score derivative `ScoreSlope * Var`. `ScoreSideLogitSE` remains the
  logit-side component SE, while `ScoreSideSE` and its interval columns now
  apply `ScoreSlope * Var * ScoreSideLogitSE` on the expected-score scale.
- Refit DFF/DIF contrasts are now explicitly exploratory: separate-subgroup
  plug-in standard errors are labeled as conditional on baseline anchors and
  as omitting baseline-anchor uncertainty and cross-refit covariance. Refit
  rows no longer receive ETS A/B/C, formal-inference, or primary-reporting
  eligibility.
- Bias summaries and multi-pair bias collections now use `ScreenPositive` as
  the primary label and expose explicit screening-only eligibility metadata.
  Historical `Significant` names remain as compatibility aliases.
- `import_erm_fit()` now reads the current `eRm` `Person Parameter` /
  `Std.Error` schema as well as historical estimate labels, preserves usable
  person IDs, and rejects ambiguous or misaligned schemas instead of silently
  returning empty or recycled person rows.
- `q3_statistic()` and its print method now identify the result as mfrmr's
  standardized, Person-by-level aggregated-residual Q3-style screen. Legacy
  `YenFlag` names remain for compatibility, while fixed 0.20/0.30 rules are
  explicitly described as uncalibrated heuristics rather than raw-residual
  Yen Q3 critical values.
- `as_kable.apa_table(format = "pipe")` now appends an APA note once after the
  complete Markdown table. Previously the vectorized append could repeat the
  same note after every rendered table line.
- Added the package hex sticker.
- Tightened the FACETS positioning contract against the current 64-bit 4.5.1
  software target: coverage rows describe package-native surfaces, not
  external numerical equivalence, and mixed models, multiple scales,
  threshold anchoring, and fixed-calibration scoring remain outside 0.2.2.
- Corrected the `interrater_agreement_table()` documentation: `ExpectedExact`
  is computed from fitted category-probability vectors, not marginal-frequency
  chance agreement.
- Clarified that exact Person-by-facet duplicate rows are retained but place
  Data readiness under review; legitimate repeated ratings should carry a
  distinguishing event or occasion facet.

- Design, signal-detection, and population-prediction summaries now expose a
  deterministic named-facet review as `structural_design_review`. The review
  reports design balance, coverage, connectivity, and readiness without
  implying Monte Carlo performance or arbitrary-facet simulation support.

## Estimation performance

- A code-zero solution whose terminal gradient still requires review now
  triggers a bounded warm-started polish ladder when the portable tolerance
  setting is at least as strict as the public default. Each stage records its
  optimizer, portable setting, native L-BFGS-B controls when applicable,
  objective, terminal gradient, maximum parameter change, evaluations, and
  elapsed time; the best non-worsening stage is retained rather than assuming
  that stricter controls improve every fit monotonically.
- Direct, hybrid, and EM MML engines now apply the same terminal-gradient check
  to `InferenceReady`. EM relative log-likelihood convergence remains visible
  as an engine-specific stopping condition but no longer overrides the common
  numerical-readiness contract.
- `fit_mfrm()` now shares likelihood and analytical-gradient work at an
  identical parameter vector. MML direct and EM paths reuse quadrature
  probabilities and posterior quantities, while JML reuses category
  probabilities and stable observed log probabilities.
- The compiled cpp11 probability kernels are now the default for supported
  RSM/PCM MML work, with automatic pure-R fallback. Set
  `options(mfrmr.use_cpp11_backend = FALSE)` for an explicit reference-path
  comparison; GPCM continues to use its validated R kernel.
- `optimizer = "auto"` selects limited-memory L-BFGS-B for MML and for large
  JML parameter vectors; `"BFGS"` and `"L-BFGS-B"` remain explicit choices.
  The requested and actual methods are recorded for summaries, exports, and
  replay. The portable `reltol` setting is mapped to L-BFGS-B `factr` and
  `pgtol`; actual stage controls are recorded alongside the requested and
  selected-stage settings.
- Repeated likelihood calculations reuse work within each fit without
  enlarging saved fit objects or sharing cached values across parallel fits.
- Measurement-graph component detection now avoids repeated row-wise lookups
  while preserving the established subset labels and ordering. This reduces
  first-fit overhead for larger long-format rating designs.

## Summary workflow

- Fit summaries now separate Numerical, Data, Design, Stability, Diagnostics,
  and Reporting readiness. Disconnected measurement graphs and
  boundary-constant or single-level facet support remain explicit reporting
  holds even when numerical optimization succeeds.
- Wright, FACETS-style Wright, pathway, and related fit plots carry additive
  fit-readiness metadata. Review-only displays remain available for diagnosis
  but warn, mark their returned subtitle and drawn title, and do not silently
  promote availability to interpretability.
- `plot_apa_figure_one()` now emits one consolidated readiness warning per
  call, retains the readiness table and interpretation note on the composite,
  and visibly labels a non-ready result as a manuscript-oriented draft for
  review rather than a finished publication figure.
- Native and FACETS-style Wright maps now share a robust automatic range when
  boundary-separated facet levels are diagnosed. Exact estimates and CI bounds
  remain in the returned tables; ruler-end triangles, clipping metadata, and
  plot footers prevent truncated intervals from being read as complete, while
  the native returned legend uses the same keys as the rendered legend.
- `summary(fit)` now supports `profile = "fit"`, `"facets"`, and
  `"reporting"`. The default fit profile remains fast and does not compute
  diagnostics. The opt-in FACETS profile organizes fitted measures, fit,
  precision, categories, steps, and plot routes in a familiar reading order;
  it does not imply that FACETS was run or that its estimates are numerically
  equivalent.
- FACETS and reporting profiles can reuse a matching `mfrm_diagnostics`
  object. The returned summary records provenance and section availability,
  and `compute = "never"` prevents automatic diagnostic computation.
- Bias/DIF, residual PCA, and anchor-drift or linking analyses remain explicit
  follow-up decisions because their interpretation depends on the study
  design.
- `detail = "brief"` gives a selective console view without person
  identifiers. Full structured results remain available through the returned
  object.
- The concise summary presents the visual workflow in order: the required
  native Wright map with facet uncertainty and labelled step locations, the
  optional FACETS-style Wright ruler, and the optional Infit pathway. Person
  rows in the pathway remain opt-in.

## Examples and teaching data

- `example_operational` adds a reproducible 48-person teaching dataset with a
  connected two-rater assignment, moderate workload imbalance, and six
  planned omissions. It is the primary applied tutorial dataset;
  `example_core` remains an explicitly idealized complete-crossing
  example, and `example_bias` remains the planted-effect diagnostic example.
- `mfrmr_example_operational_design` declares the 288 planned assignment cells
  separately from the 282 observed scores. `describe_mfrm_data()` can compare
  an explicit `expected_design` with observed cells, report planned omissions
  and unexpected observations, review Person-facet graph components, summarize
  sparse links and duplicate cells, and keep person labels out of its default
  compact output. Without a roster, structural missingness is reported as not
  assessed rather than inferred from a hypothetical complete crossing.
- `list_mfrmr_data(details = TRUE)` now explains the design and intended role
  of every bundled synthetic dataset. The compact examples can be regenerated
  with fixed seeds. Combined-study
  objects now explain that relabeling prevents identifier collisions but does
  not establish a common scale without an explicit anchor/linking design.
- Precomputed vignette tables now follow the same successful operational MML
  route as the displayed workflow and record their source dataset, schema,
  MD5 checksum, and package version.

## Safer first analyses

- The public default remains `reltol = 1e-9` for the initial optimizer stage;
  bounded polishing is invoked only when `reltol <= 1e-9` and code zero
  precedes the terminal-gradient check. The fitted object records requested and
  selected-stage controls for replay. Model specification, design,
  identification, and inferential assumptions remain separate review
  questions.
- Non-finite scores or weights, blank person/facet identifiers, and fractional
  `maxit` or `quad_points` values now fail before expensive optimization with a
  focused correction. Duplicate Person-by-facet cells warn once per fit,
  report both affected rows and duplicate cells, and propagate a Data review
  state downstream.
- `missing_codes = TRUE` now applies the conventional sentinel set to scores
  while preserving person and facet IDs. An explicit character vector remains
  an explicit request to apply those codes across all selected model columns;
  the review records the scope used for each column.
- On-the-fly ConQuest overlap examples now use the same `1e-9` tolerance.
  Their bundle summaries, settings, written README files, and compact console
  summaries report the actual mfrmr fit controls, MML engine, terminal
  gradient, convergence state, and inference readiness. A fit requiring
  convergence review is clearly withheld from the external comparison step.
- `fit_mfrm()` now gives focused guidance for common undeclared missing-value
  codes and records score-category recoding in the fitted object. It also
  distinguishes an explicitly silent anchor policy from policies that report
  anchor review information.
- Partial-credit fits infer the step facet only when a familiar item-like role
  is unambiguous. Otherwise, the warning shows how to set `step_facet`
  explicitly. Rating-scale fits report that `step_facet` and `slope_facet` are
  not used.
- Direct data-frame input to `mfrm_results()` is limited to data with
  recognizable measurement roles. Ambiguous columns now lead to an explicit
  `fit_mfrm(..., method = "MML")` instruction instead of a guessed analysis.
- `describe_mfrm_data()` computes agreement automatically only when a
  rater-like facet is present. Agreement output names the facet actually used
  and avoids presenting a generic facet as a rater.
- Latent regression rejects a non-person-centered parameterization that would
  confound the population intercept with the measurement scale.
## Interpretation and compatibility boundaries

- Optimizer code zero is no longer treated as sufficient evidence of a clean
  solution when the terminal gradient remains large. Summaries label this
  state as requiring review and explain the diagnostic basis.
- `facets_feature_coverage()` and `gpcm_capability_matrix()` now present concise
  user-facing capability, limitation, and recommended-route information.
  Only documented user-facing columns are returned.
- FACETS-style plots reproduce a reading convention, not FACETS numerical
  estimation. ConQuest comparison helpers cover documented unidimensional MML
  overlap and do not automate ConQuest or claim general numerical equivalence.
- The generated ConQuest overlap command now states quadrature MML explicitly
  and requests four machine-readable CSV outputs.
  `normalize_conquest_overlap_exports()` reads those files, reconstructs the
  sum-constrained item location, trims fixed-width person identifiers, and
  prepares them for `review_conquest_overlap()`.
- The documented binary, item-only, one-covariate MML handoff was compared in
  a matched 31-node run with ConQuest 5.47.5 Demonstration Version. The result
  supports that narrow handoff and is not a claim of general numerical
  equivalence.
- `export_mfrm_results()` now labels every preset as a potentially identifying
  analysis archive, warns before writing unless the risk is explicitly
  acknowledged, and records privacy status in its summary, HTML index, and
  written-files manifest. Fit-level `export_mfrm_bundle()` archives follow the
  same warning and metadata contract, and the lower-level `export_mfrm_tables()` CSV
  writer now records per-file handling metadata. ConQuest overlap bundles
  likewise warn on file export and include an artifact-level privacy inventory
  for response, covariate, and case-EAP files.

## First-use workflow

- The recommended workflow is now data -> `fit_mfrm()` -> fit summary ->
  required Wright map -> focused diagnostics -> `mfrm_report()` or
  `export_mfrm_results()`.
- `summary(mfrm_results(...), view = "brief")` and
  `summary(mfrm_report(...), view = "reader")` provide stable, concise views
  over the corresponding structured objects.
- `export_mfrm_results(preset = "starter")` writes a reader-first result
  folder with an index, required Wright-map image, selected tables, report
  files, replay code, and a reproducibility manifest.
- The README, workflow vignette, and help pages now begin with the same compact
  analysis route and direct specialist questions to focused follow-up
  helpers.

## Wright maps and fit pathways

- Wright maps retain the native renderer as the default. Native maps can show
  facet SE or confidence-interval whiskers alongside fitted step locations with
  `show_ci = TRUE`, while fitted coordinates remain unchanged.
- `renderer = "facets"` adds an opt-in FACETS Table 6-style visual grammar:
  a shared logit ruler, person-frequency asterisks, signed facet columns, all
  fitted facet levels, horizontal score-transition lines, and optional rubric
  labels. The renderer reproduces a display convention, not FACETS estimation
  or numerical output.
- Both Wright renderers return tidy draw-free data for custom graphics. The
  native `top_n` display remains compact; the FACETS-style data retain every
  fitted location.
- `plot(..., type = "fit_pathway")` adds a separate fit-oriented display with
  Infit or Outfit on the x-axis and measure logits on the y-axis. Screening
  bands, measure intervals, and optional ZSTD companions are explicit.
- Person rows can be added to the fit pathway with bounded selection and
  independent person/facet label controls. The existing expected-score
  `type = "pathway"` is unchanged.

## Reporting and migration support

- `facets_term_crosswalk()` and `facets_visual_contract()` document the
  correspondence between FACETS terminology and mfrmr outputs while keeping
  visual compatibility separate from numerical equivalence.
- `plot_data()`, `plot_data_components()`, and `as_ggplot()` make plot
  coordinates, annotations, reference lines, and guidance available for
  custom R graphics.
- Plot helpers consistently support `preset = "monochrome"` for
  print-friendly figures.
- `export_mfrm_bundle(..., include = "html")` provides a fit-level
  HTML/CSV/replay bundle without first creating an `mfrm_results` object.
- Model-comparison output can be routed through
  `build_model_choice_review()` and `build_summary_table_bundle()`, with
  explicit guidance for equal-weighting RSM/PCM models, bounded GPCM
  sensitivity analyses, and latent-regression reporting.

# mfrmr 0.2.1

## Results, reports, and export

- `mfrm_results()` adds a comprehensive first-screen object for an existing
  fit, a `run_mfrm_facets()` result, or a long-format data frame. It gathers
  diagnostics, available tables, plot routes, status information, next
  actions, and reproducible code without replacing the lower-level helpers.
- `mfrm_results(include = ...)` supports purpose presets for publication,
  FACETS migration, validation, bias, local misfit, linking, network review,
  and bounded GPCM review.
- `mfrm_report()` converts an `mfrm_results` object into a navigable reporting
  plan. Its first screen, report index, template index, evidence boundaries,
  cautious wording, and next actions keep detailed tables available without
  turning diagnostics into pass/fail decisions.
- `export_mfrm_results()` writes selected result tables, report files,
  draw-free plot data, images, replay code, RDS output, and a written-files
  manifest. `export_mfrm_bundle()` remains the broader fit-centered archive.
- `launch_mfrmr_viewer()` provides an optional Shiny reader over an existing
  `mfrm_results` object. It displays stored results and does not refit the
  model or change diagnostics.
- `mfrmr_output_guide("public")` maps the shortest fit, results, report,
  viewer, export, and specialist routes. Additional guides cover FACETS,
  ConQuest, binary data, simulation, linking, response time, and R-first
  visualization.

## Interpretation and reporting accuracy

- APA output now describes mean-square fit relative to the selected screening
  band instead of labeling overall fit “acceptable” or “elevated.” Band
  position is presented as a review signal, not a validity decision.
- MML reports state that person measures are EAP estimates and that
  residual-based fit statistics are evaluated at those measures. Comparisons
  intended to match JMLE-based FACETS output should use `method = "JML"` and
  aligned settings.
- Small-df ZSTD values are withheld when the transformation is unstable.
  FACETS/Winsteps output may still show a value under different sparse-cell
  conventions; such pairs are labeled as availability or standardization
  differences rather than automatically as fit differences.
- MML person separation and reliability are based on EAP measures and
  posterior SDs. They are kept distinct from JMLE-based FACETS reliability and
  from observed inter-rater agreement.
- APA tables and narratives report the measure-CI basis and fitted sign
  convention when available. Separation reliability, agreement, fit, and
  validity remain separate reporting claims.
- `precision_review_report()`, `fit_measures_table()`, and
  `facets_fit_review()` expose the fit, ZSTD, df, separation, and uncertainty
  bases needed before drafting technical conclusions.

## Focused review and planning

- Result and report objects can carry explicit bias, local-misfit/pathway,
  linking/anchor, precision, network, and response-time sections. Missing or
  unrequested sections remain visible as such.
- Recovery summaries expose `reading_order`, `condition_review`, and
  fit/separation operating characteristics. Bounded-GPCM `slope_regime`
  labels and extended sensitivity evidence remain separate from recovery
  metrics, convergence, and uncertainty availability; they are not automatic
  adequacy decisions.
- Resampling and simulation tools add person-clustered subsampling/bootstrap,
  sparse linked rating designs, connectedness summaries, and peer-assessment
  assignment checks. These are stability, design, or operating-characteristic
  diagnostics rather than calibrated tests or automatic decisions.

# mfrmr 0.2.0

## Scope and compatibility

- This version strengthens mathematical identification, uncertainty
  reporting, diagnostic tables, recovery tools, and draw-free visual output
  for RSM, PCM, and the documented bounded GPCM implementation.
- Breaking change: former exported `*_audit*` helper names, compatibility
  classes, and duplicate output fields were removed in favor of the canonical
  `*_review*` names. Stable accessors include `anchor_review()` and
  `precision_review()`.
- `facets_positioning_guide()`, `facets_feature_coverage()`, and
  `facets_output_contract_review()` describe supported FACETS-style tables,
  migration routes, and known differences. mfrmr estimates remain
  package-native unless external FACETS output is supplied for comparison.
- `mfrmr_output_guide("facets")`, `mfrmr_output_guide("conquest")`, and
  `mfrmr_output_guide("r")` provide focused entry points for users moving from
  FACETS or ConQuest and for users who want reusable R plot data.
- `write_mfrm_residual_file()` and `write_mfrm_subset_file()` add standalone
  residual and connected-subset files for external review.

## Estimation and fit statistics

- RSM, PCM, and bounded GPCM step profiles now use the correct sum-to-zero
  parameter count. MML structural covariance output provides uncertainty for
  non-person facets, steps, and bounded-GPCM slopes when the observed
  information is available.
- Measure tables record confidence level, interval method, eligibility, and
  interpretation basis. `compare_mfrm()` records the BIC sample-size basis,
  including weighted fits, and withholds unsupported likelihood-ratio tests
  with an explicit reason.
- Bounded-GPCM simulation and fitting use the same geometric-mean-one
  relative-slope identification. Expected scores, information, category
  curves, fair averages, and bias screening use slope-aware probabilities.
- `fair_average_table(fair_se = TRUE)` adds structural delta-method
  uncertainty where supported. `estimate_bias()` uses slope-aware information
  and can report conditional profile-likelihood screening quantities.
- `diagnose_mfrm(fit_df_method = "engine" | "facets" | "both")` exposes the
  package and FACETS-style df/ZSTD conventions separately.
  `facets_fit_review()` and `read_facets_fit_table()` support row-aligned
  comparison with existing FACETS tables without treating convention
  differences as estimation errors.
- `compute_person_fit_indices()` computes polytomous `lz` from observed
  category probabilities. Snijders-corrected `lz_star` is reported for
  compatible JML/fixed-effect person estimates and remains unavailable for
  MML/EAP scores. The incorrectly named `ECI4` output was removed; use
  `OutfitZSTD` for the corresponding standardized chi-square quantity.

## Diagnostics and visualization

- `fit_measures_table()` adds FACETS-style element fit tables, configurable
  threshold profiles, measure intervals, df-sensitivity summaries, and
  draw-free fit plots.
- `data_quality_report()` reports row retention, score-support gaps,
  zero/sparse category use by facet level, restricted response patterns,
  quality flags, original-to-internal score mapping, and dashboard plot data.
- `analyze_residual_pca(parallel = TRUE)` adds residual-permutation parallel
  analysis and dedicated plots. It remains exploratory dimensionality
  evidence.
- `category_curves_report()` adds category probabilities, cumulative
  probabilities, total information, category-specific information, boundary
  summaries, and overview/focused plots.
- `plot_data()` and `plot_data_components()` expose long-form data,
  annotations, styles, and settings from supported `draw = FALSE` plots;
  monochrome and interval guides support print-oriented reporting.
- Response-time QC, design connectedness, rater-effect networks, and halo
  screening receive dedicated summaries and plots. They remain descriptive
  evidence, not speed parameters, logit estimates, or automatic exclusions.
- `mfrm_d_study()` extends observed-score generalizability output to planned
  rater/facet-count comparisons. Its residual-scaling assumptions are
  reported explicitly; it is not a substitute for an unidentified
  interaction decomposition.

## Recovery, model choice, and reporting

- `evaluate_mfrm_recovery()` and `assess_mfrm_recovery()` report parameter
  recovery, convergence, coverage, Monte Carlo precision, uncertainty
  availability, score support, and user-specified practical thresholds in
  separate summaries and plots.
- `build_model_choice_review()` combines fitted-model comparisons, model-role
  guidance, downstream support, cautious wording, and optional weighting
  review for RSM, PCM, and bounded GPCM candidates.
- `build_summary_table_bundle()` and `export_summary_appendix()` accept a
  broader set of fit, recovery, person-fit, precision, and comparison objects
  for report and appendix handoff.
- DIF plots add comparable scales, value labels, flag thresholds, confidence
  intervals, and interpretation metadata. Input validation for DFF/DIF
  helpers now fails earlier with clearer messages.
- Citation and interpretation corrections clarify mean-square screening
  ranges, Q3 residual conventions, sample-size guidance, ICC bands,
  shrinkage uncertainty, and the limits of pairwise bias SE approximations.

## Bounded GPCM boundary

- `gpcm_capability_matrix()` is the authoritative support map. Supported,
  caveated, and unavailable routes include a recommended alternative and the
  evidence needed for broader use.
- Direct fitting, posterior scoring, information, category plots, recovery,
  fair averages, conditional bias screening, and selected reporting/planning
  helpers are available where marked.
- Full unrestricted discrimination structures, full FACETS score-side
  equivalence, posterior-predictive checks, and heavy Bayesian backends are
  outside this version's supported scope.
- Structured `mfrmr_gpcm_scope_error` conditions identify the unsupported
  area and recommended route instead of returning a partial result.

## Defaults and performance

- No defaults changed from 0.1.6:
  `quad_points = 31`, `diagnostic_mode = "both"`,
  `plot(fit)` showing the Wright map, and `keep_original = FALSE`.
- Users upgrading directly from 0.1.5 should note that these defaults were
  introduced in 0.1.6.
- The cpp11 MML backend is used by default for supported RSM and PCM work;
  `options(mfrmr.use_cpp11_backend = FALSE)` selects the pure-R reference
  path. Unsupported kernels fall back automatically.

## 0.1.6

- Changed the default diagnostic mode from legacy-only to both legacy and
  strict-marginal diagnostics, increased MML quadrature points from 15 to 31,
  and made the Wright map the default `plot(fit)` output. The former overview
  remains available with `type = "bundle"`.
- Added estimated facet interactions, empirical-Bayes shrinkage,
  hierarchical/sample-adequacy review, missing-code preprocessing, APA output
  adapters, confidence intervals across major plots, Q3 diagnostics, expanded
  person-fit indices, observed-score generalizability helpers, import adapters
  for mirt/TAM/eRm, resumable MML fits, and additional diagnostic plots.
- Improved fit summaries, replay scripts, input validation, examples,
  large-design diagnostics, and the printable cheatsheet.

## 0.1.5

- Simplified the first-use fit, diagnostic, and reporting workflow.
- Added MML latent regression with EAP scoring, the first bounded-GPCM
  fitting route, binary and non-consecutive score support, strict-marginal
  follow-up plots, report/appendix helpers, and clearer uncertainty and
  support boundaries.
- Added focused overlap and handoff guidance for FACETS, ConQuest, mirt, TAM,
  and eRm.

## 0.1.4 to 0.1.1

- Improved metadata, references, help-page examples, output documentation,
  and cross-platform portability while preserving the public analysis
  workflow.

## 0.1.0

- Introduced package-native many-facet RSM/PCM estimation with MML and JML,
  arbitrary facet counts, FACETS-style bias and fixed-width reports,
  APA-oriented summaries, residual-PCA diagnostics, visual summaries,
  anchoring helpers, and synthetic example data.
