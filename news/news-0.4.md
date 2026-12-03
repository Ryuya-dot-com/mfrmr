# Version 0.4

## mfrmr 0.4.0

Unreleased.

- Diagnostic summaries give each rater’s Infit and Outfit, flag
  direction, and evaluable rating counts. Fit-sensitivity plots use the
  same 0.70 to 1.30 limits by default and retain explicitly chosen
  ranges.

### Before refitting an earlier analysis

- **RSM and PCM population estimates.** With the usual centered facets
  and steps, marginal maximum likelihood (MML) now estimates both the
  mean and SD of the examinee population. Item and rater estimates,
  person scores and likelihoods can change. To reproduce the 0.3.2
  population assumption, set `population_sd = 1` and omit
  `population_formula`. To estimate the mean while fixing the SD, use,
  for example, `population_formula = ~ 1, population_sd = 0.5`. The
  workflow vignette fits the same ratings under all three assumptions.
- **Partial anchors.** Fixing a rater, task or group mean now sets the
  origin for that facet and leaves the remaining levels free. If an
  earlier fit also centered the remaining levels, add
  `spec = list(centering_scope = "remainder")` to reproduce that
  constraint. An anchor naming an unobserved level now raises an error.
- **GMFRM linking and scoring.** Refit analyses that used anchors,
  baseline linking, multiple discrimination families or unconstrained
  slopes. The fit now identifies the scale from the anchors, population
  SD or slope constraints. If fixed anchor spacings establish the unit,
  the default releases the redundant constraint. Use
  `spec = list(gpcm_scale_unit = "constraints")` to retain it. Baseline
  linking preserves the slope and rubric settings. See
  [`?fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  and
  [`?anchor_to_baseline`](https://ryuya-dot-com.github.io/mfrmr/reference/anchor_to_baseline.md)
  for the identification options.
- **Saved results.** Refit the original ratings to apply the new
  calibration. Also refit analyses that used slope or facet penalties,
  active empirical Bayes shrinkage, or positive `xtreme` with GMFRM or
  penalized JML. Post-fit shrinkage now has separate `ShrunkEstimate`
  and `ShrunkSE` columns.

### Scores, comparisons and diagnostics

- [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  accepts a one-sided facet formula. For example,
  `~ Rater + Task + Rater:Group` estimates rater-specific group
  differences with the overall group effect fixed at zero.
- Warm’s weighted likelihood estimate (WLE) now works on the calibrated
  scale, including when anchors shift its origin. When a finite score
  cannot be found, the person table reports the reason in `WLEStatus`.
  [`convert_mfrm_metric()`](https://ryuya-dot-com.github.io/mfrmr/reference/convert_mfrm_metric.md)
  expresses a fit on another reporting metric while preserving fitted
  category probabilities.
- A fit reports weak identification or an unsupported category step and
  withholds the affected inference. MML checks stability across
  integration orders. [`anova()`](https://rdrr.io/r/stats/anova.html),
  [`compare_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/compare_mfrm.md),
  [`AIC()`](https://rdrr.io/r/stats/AIC.html) and
  [`BIC()`](https://rdrr.io/r/stats/AIC.html) check whether the fitted
  likelihoods are comparable. MML BIC counts people, while
  [`nobs()`](https://rdrr.io/r/stats/nobs.html) counts retained ratings.
- Rater fit screening uses posterior-integrated Infit and Outfit
  (`PostInfitMnSq` / `PostOutfitMnSq`) by default under MML, and
  [`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md)
  now uses the same default `[0.70, 1.30]` `MnSq` screening band and
  `*MnSq` column names as `fit$facets`,
  [`step_mfrm_diagnose()`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_diagnose.md)
  and [`plot()`](https://rdrr.io/r/graphics/plot.default.html). Local
  bias cells (`BiasSize`, positive = stricter/harder on negative-sign
  facets, opposite in sign to `ObsExpAvg = Observed - Expected`),
  pairwise contrasts, and DFF tables (`Contrast = Focal - Reference`)
  state their sign convention explicitly. When ratings by the same rater
  on the same person are dependent, even person-clustered intervals can
  cover less often than their nominal level. See
  [`?estimate_bias`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md)
  and
  [`?fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  for interpretation.
- [`detect_anchor_drift()`](https://ryuya-dot-com.github.io/mfrmr/reference/detect_anchor_drift.md)
  aligns common elements and propagates uncertainty in that alignment.
  Check the reported assumptions when the same people appear in both
  waves.

### Working with results

- Batch fits, group comparisons and reports trace missing, excluded and
  repeated ratings back to their input rows. `population_sd` and
  `category_policy` are top-level arguments in
  [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
  missing covariates in `population_formula` are caught before
  optimization with affected person IDs, and omitted-facet warnings name
  candidate columns in `data`.
- [`format_mfrm_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/format_mfrm_table.md)
  also formats latent-regression parameters
  (`component = "population"`), element fit tables (`"fit"`),
  [`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md),
  [`estimate_bias()`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md)
  and
  [`analyze_dff()`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md)
  objects. `plot(..., show_notes = TRUE)` renders
  `attr(p, "mfrm_notes")` as a figure caption, and
  [`render_mfrm_report()`](https://ryuya-dot-com.github.io/mfrmr/reference/render_mfrm_report.md)
  returns invisibly whenever `file` is supplied.
- Wright maps can show person counts and an expected rating on the
  original rubric. Fit and cut-score sensitivity plots show how
  decisions change as you move a threshold. See
  [`vignette("mfrmr-workflow", package = "mfrmr")`](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-workflow.md).
- G-study and D-study calculations account for unequal replication in
  nested designs, accept both singular (`Rater`, `Criterion`) and plural
  (`Raters`, `Tasks`) plan count names, and accept composite `weights`
  in either
  [`mfrm_g_study()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md)
  or
  [`mfrm_d_study()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_d_study.md)
  across all estimators.
