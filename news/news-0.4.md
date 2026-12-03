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
