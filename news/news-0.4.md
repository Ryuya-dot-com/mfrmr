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

- Ordinary RSM and PCM JML accept known person or script abilities in
  `anchors`. Their ratings contribute to calibration even at extreme
  scores. Person tables identify fixed abilities, and panel contrasts
  condition on the supplied values.
  [`mfrm_anchor_sensitivity()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_anchor_sensitivity.md)
  releases each benchmark in turn and reports the resulting contrast,
  interval or reason for withholding it.
- Use [`coef()`](https://rdrr.io/r/stats/coef.html),
  [`vcov()`](https://rdrr.io/r/stats/vcov.html) and
  [`confint()`](https://rdrr.io/r/stats/confint.html) on signed facet
  contrasts. Ordinary and hierarchical testlet fits accept named
  contrasts in [`summary()`](https://rdrr.io/r/base/summary.html).
  [`predict()`](https://rdrr.io/r/stats/predict.html) on a saved
  calibration bundle returns the score table.

### Tagged release

Released December 8, 2026.

- [`fit_mfrm_testlet()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
  and
  [`mfrm_testlet_batch_fit()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
  estimate 1-stage (`Person -> Block`, such as within-performance rater
  halo or essay dependence) and 2-stage hierarchical
  (`Person -> Block1 -> Block2`, such as `Person -> Task -> Rater`)
  random-testlet `RSM` and `PCM` calibrations by recursive
  dimension-reduced Gauss-Hermite quadrature in C++, with observed
  information and person-clustered sandwich covariances,
  [`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
  support, testlet-marginalized `FairM` intervals, and held-out block
  log-predictive scoring via
  [`predict()`](https://rdrr.io/r/stats/predict.html). Model comparisons
  check the retained rating values, assignments, category bounds and
  weights. The likelihood-ratio table gives the reason when a chi-square
  p-value is unavailable.

- [`mfrm_plan_comparison()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_plan_comparison.md)
  places conditional latent-scale test information, standard error, and
  expected rubric scores with delta-method SEs at declared ability
  cutoffs alongside observed-score Henderson D-Study (`G`, `Phi`, and
  `SEM`) projections on the same named rating plans.

- [`simulate()`](https://rdrr.io/r/stats/simulate.html) generates
  ordered responses from fitted `RSM` and `PCM` calibrations conditional
  on supplied or fitted abilities or from `MML` population
  distributions, preserving row identifiers, declared category support,
  and missing assignments.

- [`mfrm_calibration_bundle()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md)
  freezes a versioned calibration for scoring a new cohort with
  [`score_mfrm_bundle()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md).
  Both workflow and fixed-calibration scoring reports record
  reproducibility manifests.
  [`mfrmr_output_guide()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr_output_guide.md)
  maps FACETS Tables 7, 13, and 14 headings to `mfrmr` outputs, and
  [`export_facets_tables()`](https://ryuya-dot-com.github.io/mfrmr/reference/export_facets_tables.md)
  writes the corresponding Excel worksheets when `openxlsx` is
  installed.

- Residual PCA preserves facet level labels such as `Person` during
  reshaping and constructs person-by-level residual matrices directly in
  base R. PCA plots identify fits that require review and give the
  readiness reason.

- [`mfrm_batch_fit()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_batch_fit.md)
  now refines automatic MML quadrature orders in warm-started C++
  batches across `threads`, reuses design-invariant location-rank and
  quadrature-invariant structural-boundary audits, deduplicates
  structural boundary contrast rows prior to linear programming, and
  vectorizes cached CML person sufficient-statistic aggregation.

- Ordinary JML now checks whether person, facet and step parameters can
  move together indefinitely while improving the RSM or PCM likelihood.
  A single shared essay can yield a wide, finite panel interval or no
  finite estimate, depending on its ratings. Reopening an older fit
  rechecks the stored design when using the inference methods.

- [`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
  reports signed facet comparisons, their covariance-based intervals and
  the observed overlap. Specify `response_id` to count shared
  performances within persons. On an unidentified panel scale, an
  estimable within-panel comparison can still use information from all
  informative ratings. For a likelihood boundary or unidentified scale,
  [`vcov()`](https://rdrr.io/r/stats/vcov.html) withholds the full
  covariance matrix. The fitted coordinates remain available for
  diagnostics. Use `facet_contrasts` in a calibration summary or
  assessment report to show the same comparisons.

- To reproduce the 0.3.2 default RSM/PCM MML calculation, use
  `population_sd = 1` and
  `control = list(quad_points = 31L, mml_integration = "fixed")`.
  Setting the SD alone restores the population assumption. The current
  automatic integration may refine the grid and change the last digits.

- Jeffreys-penalized JML now raises an R error when the joint
  information is numerically singular. Unlinked rater panels without
  sufficient anchors could previously terminate the R session during
  fitting.
