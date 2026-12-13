# Version 0.4

## mfrmr 0.4.0

Released December 4, 2026.

### Before refitting a 0.3.2 analysis

- **Population estimates.** Ordinary RSM and PCM fits by marginal
  maximum likelihood now estimate the examinee mean and SD. Rater and
  person estimates can change. Set `population_sd = 1` and omit
  `population_formula` to reproduce the earlier population assumption.
  Set `population_formula = ~ 1` with a positive `population_sd` to
  estimate the mean with the SD fixed.
- **Partial anchors.** A fixed element or group mean sets the facet
  origin. The other levels are free. Use
  `spec = list(centering_scope = "remainder")` to reproduce earlier
  centering of the remaining levels. Unobserved anchors now raise an
  error.
- **Linked or penalized calibrations.** Refit from the original ratings
  when using GMFRM anchors, baseline linking, multiple slope families or
  free slopes. If fixed anchors set the unit, use
  `spec = list(gpcm_scale_unit = "constraints")` to retain the earlier
  slope constraint. Baseline linking now preserves slopes and rubric
  settings. Also refit analyses using slope or facet penalties, active
  empirical Bayes shrinkage, or positive `xtreme` with GMFRM or
  penalized JML. Shrunk estimates and SEs have separate `ShrunkEstimate`
  and `ShrunkSE` columns.

### Scoring and reviewing raters

- Diagnostic summaries and plots use the same inclusive 0.70–1.30 Infit
  and Outfit limits. Summaries identify which statistic crossed a limit,
  in which direction and how many ratings were available. MML uses
  posterior-integrated mean squares by default. A saved diagnostic
  retains its chosen limits.
- Local bias tables report positive `BiasSize` for a stricter rater on
  the usual severity scale. Group contrasts use focal minus reference.
  When one rater scores several criteria on the same performance, even
  person-clustered intervals can be too narrow. [Assessment
  guide](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-assessment.html)
- [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  accepts facet formulas. For example, `~ Rater + Task + Rater:Group`
  estimates rater-specific group differences with the overall group
  effect fixed at zero.
- Warm’s weighted likelihood estimates (WLEs) follow the calibrated
  origin. `WLEStatus` explains missing scores. Use
  [`convert_mfrm_metric()`](https://ryuya-dot-com.github.io/mfrmr/reference/convert_mfrm_metric.md)
  to change reporting units while preserving category probabilities. For
  comparisons across waves,
  [`detect_anchor_drift()`](https://ryuya-dot-com.github.io/mfrmr/reference/detect_anchor_drift.md)
  accounts for uncertainty in alignment.

### Comparing models and reporting results

- Fits report weak identification and unsupported category steps. MML
  checks integration stability. Model comparisons check likelihood
  comparability. MML BIC counts people and
  [`nobs()`](https://rdrr.io/r/stats/nobs.html) counts retained ratings.
- Batch fits, group comparisons and reports trace omitted or repeated
  ratings back to the input.
  [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  accepts `population_sd` and `category_policy` directly and identifies
  people with missing population covariates.
- Use `tidy(fit, "persons")` for person scores and
  [`format_mfrm_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/format_mfrm_table.md)
  for population, fit, bias or DFF tables. Wright maps can show expected
  rubric scores. Use `plot(..., show_notes = TRUE)` to display notes.
  Use
  [`render_mfrm_report()`](https://ryuya-dot-com.github.io/mfrmr/reference/render_mfrm_report.md)
  to save a report.
- G-study and D-study calculations handle unequal nested replication and
  accept composite weights and singular or plural plan counts.

## mfrmr 0.4.1

### December 11 update on main and R-universe

- **Known abilities.** Ordinary RSM and PCM JML can fix person or script
  abilities with `anchors`. Even extreme scores from those scripts
  contribute to calibration. Panel intervals condition on the supplied
  values. Use
  [`mfrm_anchor_sensitivity()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_anchor_sensitivity.md)
  to see what changes when each benchmark is freed.
- **Extracting results.** Use
  [`coef()`](https://rdrr.io/r/stats/coef.html),
  [`vcov()`](https://rdrr.io/r/stats/vcov.html) and
  [`confint()`](https://rdrr.io/r/stats/confint.html) on facet
  contrasts, or request contrasts in
  [`summary()`](https://rdrr.io/r/base/summary.html) for ordinary and
  testlet fits. Use [`predict()`](https://rdrr.io/r/stats/predict.html)
  on a saved calibration bundle to score a new cohort.

### Tagged release

Released December 8, 2026.

- **Comparing raters or panels.**
  [`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
  reports the signed difference, interval and overlap. In ordinary JML,
  sharing an essay can still leave a panel difference without a finite
  estimate. Check the status for each comparison, including when
  reopening an older fit.
- **Ratings from the same performance.**
  [`fit_mfrm_testlet()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
  fits one or two levels of dependence for RSM and PCM. Use
  [`predict()`](https://rdrr.io/r/stats/predict.html) with
  `type = "log_predictive"` to evaluate predictions for held-out
  ratings.
- **Planning and scoring.** Compare precision and expected rubric scores
  across plans with
  [`mfrm_plan_comparison()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_plan_comparison.md).
  Use [`simulate()`](https://rdrr.io/r/stats/simulate.html) to generate
  ratings or
  [`mfrm_calibration_bundle()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md)
  with
  [`score_mfrm_bundle()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md)
  to apply an existing calibration to a new cohort.
- **FACETS tables.**
  [`mfrmr_output_guide()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr_output_guide.md)
  explains Tables 7, 13 and 14.
  [`export_facets_tables()`](https://ryuya-dot-com.github.io/mfrmr/reference/export_facets_tables.md)
  writes the corresponding Excel worksheets.
- **Diagnostics and fitting.** Residual PCA keeps facet labels and
  explains when results need review. Batch fits reuse calculations.
  Jeffreys-penalized JML reports an R error if the joint information
  matrix is numerically singular.
- **Reproducing 0.3.2.** For the former RSM/PCM MML defaults, omit
  `population_formula` and set `population_sd = 1` and
  `control = list(quad_points = 31L, mml_integration = "fixed")`.

[Full December 8 release
notes](https://github.com/Ryuya-dot-com/mfrmr/blob/v0.4.1/NEWS.md#mfrmr-041)

## mfrmr 0.4.2

Released December 12, 2026.

- **Upgrading from the 0.4.1 tag.** This release includes the December
  11 update for known person abilities and facet contrasts. Supply
  benchmark abilities through `anchors` in ordinary RSM or PCM JML. Use
  [`mfrm_anchor_sensitivity()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_anchor_sensitivity.md)
  to check how each benchmark affects a contrast.

- **Local endpoint corrections.**
  [`estimate_bias()`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md)
  and
  [`export_facets_tables()`](https://ryuya-dot-com.github.io/mfrmr/reference/export_facets_tables.md)
  accept `endpoint_adjustment = "facets"` to use half the smallest
  active weight in each cell. The default remains 0.3 weighted points.
  `CrossedExpected` flags corrections that move the total past its
  expectation. Inspect the marked cells and related contrasts before
  interpreting their direction. Non-unit weights still withhold tests.

- **External reference scripts.**
  [`check_mfrm_connectivity()`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.md)
  accepts `peer_benchmarks` to separate fixed reference work from peer
  assignments. The peer audit counts reference scripts by judge and
  reports how many span groups. The observed linkage graph keeps all
  assignments.

- **Operational severity.**
  [`classification_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/classification_table.md)
  accepts `severity_shift` for the initial and additional ratings
  together or separately. Paired forecasts keep pilot scoring rules
  fixed and report overclassification and underclassification before and
  after extra ratings.

- **Missing ratings and peer assignments.**
  [`describe_mfrm_data()`](https://ryuya-dot-com.github.io/mfrmr/reference/describe_mfrm_data.md)
  reports unavailable cells by other raters’ scores on the same work.
  [`check_mfrm_connectivity()`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.md)
  adds per-person peer counts, including reciprocal partners and
  cross-group assignments.

- **Score concentration.**
  [`describe_mfrm_data()`](https://ryuya-dot-com.github.io/mfrmr/reference/describe_mfrm_data.md)
  reports raw and weighted percentages at the scale endpoints and in the
  top and bottom two categories.
  [`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md)
  breaks down counts by rater and criterion using each rating’s allowed
  range.

- **Peer assessment.**
  [`check_mfrm_connectivity()`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.md)
  accepts `peer_ids` and optional `peer_groups` to count self-ratings,
  reciprocal pairs and assignments within and across groups. The graph
  is unchanged.

- **Additional ratings.**
  [`classification_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/classification_table.md)
  accepts `theta_weights = "fitted"` for a pilot MML population. Use
  `shared_fraction` to assess how dependence between the two totals
  changes the predicted reduction in classification errors. The default
  retains conditional independence.

- **Sparse rating categories.** When a single rating borders a gap in
  the observed scale,
  [`describe_mfrm_data()`](https://ryuya-dot-com.github.io/mfrmr/reference/describe_mfrm_data.md)
  now identifies its original input row in the warning and returns the
  score distribution. This also works after missing or zero-weight rows
  have been removed.

- **Uncertainty in additional ratings.** Use `calibration_reps` in
  [`classification_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/classification_table.md)
  with an MML pilot and population weights to resample the pilot and
  refit all calibration parameters jointly. The initial and combined
  scoring rules stay fixed. The optional output includes a bootstrap SE,
  exploratory percentile limits and paired draws by initial total. A
  warning flags possible undercoverage. The default point forecasts are
  unchanged.

- **Rater fit plots.** Diagnosed workflows now respect
  `fit_statistic = "outfit"` and `"both"` in rater plots and dashboards.
  Each panel uses its own available mean squares and corresponding ZSTD.
  The workflow table retains its Infit-based diagnostic flags. Comparing
  plug-in and posterior methods no longer carries those flags onto other
  statistics. Fixed locations and unavailable standard errors have no
  interval bars. A nonfinite rater location no longer prevents screening
  other raters.

- **Plot labels.** Residual PCA, bias plots and interactive plots now
  omit automatic titles, subtitles and captions by default. Use
  `p + ggplot2::labs(title = "Study 1", caption = "First session")` for
  your own text. Read `attr(p, "mfrm_notes")` or set `show_notes = TRUE`
  to display the notes, including on dashboard panels and below widgets.
  Messages flag fits needing review in residual PCA and unavailable
  estimates in bias plots. Legend titles can now be renamed with
  [`ggplot2::labs()`](https://ggplot2.tidyverse.org/reference/labs.html).
  Give all aesthetics for the same variable the same title to keep one
  legend.

- **Missing person diagnostics.** Person plots mark unavailable Infit
  separately and retain points without a usable Real SE. The quality
  control plot uses finite ability and Outfit for the person panel,
  shows the available panels even if all Infit values are missing, and
  records the numbers contributing to each fit statistic in its notes.

- **Additional ratings.** Supply `additional_plan` to
  [`classification_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/classification_table.md)
  to forecast how often retaining the initial ratings and adding more
  would correct a decision or introduce an error. Population weights
  also give forecasts conditional on each initial total. Paired
  decisions use WLE or two explicit sets of summed-score thresholds.

- **Sensitivity to shared rating effects.** Use
  [`compare_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/compare_mfrm.md)
  with an additive and a testlet MML fit to match person EAPs, posterior
  SDs and facet estimates. Supply `cut_scores` to count crossings in
  each direction and `facet_contrasts` to compare intervals and optional
  tolerance decisions. Unavailable comparisons are counted separately.

- Testlet contrasts now match the covariance matrix by level name when
  the facet table has been reordered. Quadrature refinement can reopen
  an estimated variance at zero when the refined likelihood increases
  into the interior. Fixed variance constraints are preserved.

- **Paired residuals.** Supply `rater_facet` and `criterion_facet` to
  [`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md)
  to compare correlations for the same and different raters on the same
  performances. The mean difference shares the simulated refits
  requested with `pca_reps`. The diagnostic summary also supports a
  descriptive comparison without simulation.

- **Residual contrasts.** In
  [`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md),
  set `pca_reps` and optionally `pca_seed` to compare the first residual
  eigenvalue with simulated MML RSM or PCM refits on the same
  assignments. The summary and plot report usable refits. Component
  contributions are available alongside the loadings, including without
  simulation.

- **Missing ratings.** The summary of
  [`describe_mfrm_data()`](https://ryuya-dot-com.github.io/mfrmr/reference/describe_mfrm_data.md)
  now counts original NAs and declared missing codes separately and
  together. It could previously report no missing values when all
  omissions used codes. Use `missing_by_level` to compare missing score
  rates. With an assignment roster, distinguish absent rows from cells
  with no usable ratings. Workflow reports also show assignment gaps by
  level.

- **Score spread.** Supply the rater and criterion facets to the summary
  of
  [`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md)
  for SDs, endpoint counts and residual versus expected-score
  correlations in `rating_patterns$by_criterion`. Workflow endpoint
  counts now respect each rating’s category bounds when criteria use
  different scales. `tidy(wf, "raters")` includes `observed_sd`.

- **Tests without raters.** The workflow guide and
  [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  help now show how to fit Rasch, RSM, PCM, 2PL and GPCM models with an
  item facet.

- **Precision by item or rater.** Use `compute_information(by = "Item")`
  or another facet to see category probabilities, each level’s
  contribution to information and the conditional SE after removing it.

- **Sensitivity of individual scores.** With `leave_one_out = "Rater"`
  or another facet,
  [`score_mfrm_bundle()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md)
  shows how each deletion changes WLE scores on the same scale. Supply
  `cut_scores` to flag category changes.
  [`render_mfrm_report()`](https://ryuya-dot-com.github.io/mfrmr/reference/render_mfrm_report.md)
  summarizes these checks by omitted level.

- **Profile likelihood intervals.** A failed MML evaluation during a
  wide profile search could terminate R. A failed endpoint now leaves
  the other limit available with a warning. Profile calculations also
  support fits using WLE person scores.

- **Influence on a contrast.** Use `leave_one_out` in
  [`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
  or
  [`export_facets_tables()`](https://ryuya-dot-com.github.io/mfrmr/reference/export_facets_tables.md)
  to inspect changes after omitting a shared person, any person or one
  performance. The influence table separates changed decisions, loss of
  direct overlap and unavailable comparisons. The default does no extra
  fitting.

- **GMFRM joint estimation.** Unpenalized JML now includes estimated
  abilities in structural model SEs. Refit older calibrations to use the
  new covariance. Weak identification alone retains structural Wald
  limits with a warning and a review flag. Singular joint information
  gives missing limits and a reason. Short panels can still yield
  below-nominal coverage.

- **Independent reference grades.** Pass `reference` to
  [`interrater_agreement()`](https://ryuya-dot-com.github.io/mfrmr/reference/interrater_agreement.md)
  to compare ordered grades with a benchmark. Use `by` to report counts,
  exact and adjacent agreement, absolute error and signed differences by
  examiner, criterion or occasion.

- **Screening changes.** Set `p_adjust = "holm"` in
  [`mfrm_change_estimates()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_change_design.md)
  to adjust two-sided tests of zero change over all planned individuals
  or groups. Pointwise intervals and tolerance decisions stay unchanged.

- **Comparing FACETS reports.** Ordinary RSM and PCM JML now distinguish
  retained, calibration and fit diagnostic rating counts. Table 7 marks
  fixed locations and leaves their estimated standard errors blank.
  Reliability tables give the number of elements used with each error
  estimate.

- **Fit decisions at the reporting limit.**
  [`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md)
  accepts `zstd_limit`. Its summary shows separate ZSTD checks alongside
  the existing mean-square screen. Supply `reference` and `digits` to
  [`summary()`](https://rdrr.io/r/base/summary.html) to compare reported
  decisions before and after rounding. Pass the diagnostic object to
  [`export_facets_tables()`](https://ryuya-dot-com.github.io/mfrmr/reference/export_facets_tables.md)
  to include these checks in Excel.

- **Shared persons in CML.**
  [`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
  now counts shared persons whose totals lie strictly between their
  attainable limits. A minimum or maximum total contributes no
  information to the conditional likelihood.

- **Reading local bias.** Tables 13 and 14 in R and Excel show the
  target direction, individual 95% t intervals and the number of tests
  per facet pair. Forest plots use the same degrees of freedom as the
  unadjusted tests. The joint interaction model retains its Wald
  intervals.

- **Extreme cells.** A correction that reaches or crosses the other end
  of the attainable range could produce a spurious finite shift. The
  affected cell and its dependent contrasts now carry a reason for
  withholding the estimate. The default correction remains 0.3 weighted
  score points.

- **Changes in rater severity.** Use
  [`mfrm_change_design()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_change_design.md)
  to define a before–after comparison and
  [`mfrm_change_estimates()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_change_design.md)
  to estimate it. Planned comparisons stay in the table even when a
  rater misses a session.

- **Interpreting contrast intervals.** Tables explain why an interval is
  unavailable. Set `tolerance` in logits to flag practical equivalence,
  a change beyond either limit, or an inconclusive result. These
  decisions use individual, unadjusted intervals in saved contrast
  summaries, assessment reports and Excel workbooks.

## mfrmr 0.4.3

Released December 13, 2026.

- A shared essay alone cannot establish a panel difference. Use
  [`check_mfrm_connectivity()`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.md)
  with `keep_graph = TRUE` to inspect rater groups through persons and
  each active facet. Supply `response_id` for performance-level views.
  The optional RSM and PCM design rank check accounts for fixed
  abilities, facet levels and group means. Anchors leave observed links
  unchanged.

- Full CML can now return intervals for identified contrasts in a
  connected additive rating scale model with confounded locations. This
  requires a finite conditional solution and verified information
  including the free common steps. Likelihood boundaries still preclude
  these intervals. The extension does not cover PCM or interactions.

- [`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
  and reports lead with the result for each comparison or counts for
  larger sets. Read `Interpretation` and `NextCheck` to distinguish an
  unidentified contrast from a usable interval crossing one or both
  tolerance limits. Run `example(mfrm_contrasts)` to see both.

- For an unidentified contrast in a converged ordinary JML fit with a
  flat likelihood and no boundary issue, `print(x, details = TRUE)`
  shows one arbitrary `NonuniqueValue` with a warning. This value cannot
  support an estimate, interval or tolerance decision.
