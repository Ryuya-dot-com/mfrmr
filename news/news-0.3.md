# Version 0.3

## mfrmr 0.3.0

- Consolidate related S3 method and `mfrm_report()` component help pages
  into shared reference topics while preserving all help aliases,
  formulas, scale and identification notes, unavailable-result states
  and runnable examples. Extended historical and benchmark discussions
  move to website articles.

- Reuse matching PCA-free diagnostics in optional diagnostic-screening
  reports. Report audit fields and optimization replay remain unchanged;
  report work remains outside the replicate’s `ElapsedSec` value.

- Return a typed, zero-row component index for empty saved plot data
  instead of failing in `plot_data_components()`. Existing plot data
  remain unchanged.

- Use `score_comparison_table(..., screen = "williamson2012")` instead
  of the former `automated_scoring_table()` interface. The generic
  default still applies no thresholds. Score/reference column names
  replace the earlier automated/human names; see
  `mfrmr_api_migration_030` for argument and output mappings. Earlier
  saved result lists remain readable.

- Consolidate facet statistics, precision, bias iteration/pairwise, DFF,
  checklist and reference-review reports in
  `mfrm_report(x, type = ...)`. Their dedicated entry functions are
  removed; specialized help and old help aliases remain. Result classes,
  calculation defaults and saved-result methods are retained. Use
  complete named component options; unsupported or duplicate options are
  rejected, including options formerly ignored by `dif_report()`. See
  `mfrmr_api_migration_030` for the seven replacement calls.

- Use `mfrm_report(..., type = "iterations")` for replayed estimation
  diagnostics and `type = "bias_interaction"` for ranked
  interaction-bias reports. The former dedicated entries are removed.
  Replay still runs optimization; saved bias estimates can be reported
  without recalibration. Result classes and methods remain available.

- Compare D-study plans through
  `compare_mfrm(d, assumption = "normal", ...)`. The former
  `mfrm_multivariate_d_compare()` entry is removed; result classes,
  paired covariance, inference scope and saved-result methods are
  retained.

- Prevent integer overflow when comparing large future rating counts.
  Integer- and double-stored counts now yield the same comparison
  calculations.

- Consolidate specification, data-quality, category-structure and
  category-curve reports in `mfrm_report(fit, type = ...)`. Their
  dedicated entry functions are removed; see `mfrmr_api_migration_030`
  for replacements. Named component options, defaults, result classes,
  summaries and plots retain their meanings. Collected-result reports
  continue to use `mfrm_report(res)`.

- Make
  [`mfrmr_output_guide()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr_output_guide.md)
  show the five central analysis routes by default. Use `scope = "all"`
  for the full specialist catalogue. Explicit scopes, including the
  six-row `"public"` and `"beginner"` routes, keep their meanings.

- Share standard summary-table assembly and printing while preserving
  table order, conversion rules, reporting roles, descriptions and
  console output.

- Retain both series and their colours in appendix-role plot legends and
  correct their ggplot conversion, including older saved plot data. Keep
  appendix preset names separate from visual style settings. Older plot
  data with only one recorded colour use the default for the missing
  series; recreate the plot from its original bundle and palette for
  both custom colours.

- Keep posterior contrasts with different parameter quantities or scales
  out of a shared plot axis. Mixed summaries and reports remain
  available; select a common quantity and scale for each figure. Label
  slope contrasts and log-slope contrasts separately from location
  contrasts. Recreate plots from saved posterior results; no new
  sampling is required.

- Correct unavailable-plot status and missing uncertainty reasons when
  corrected JML finds no supported point solution. Valid points remain
  available when only RootSE is unavailable. Recreate results and
  reports from a saved fit to update the status; refitting is
  unnecessary.

- Speed up two-family GPCM EM fitting by omitting unused reporting
  tables during likelihood evaluations. Numerical controls and returned
  results are unchanged.

- Update imputed-feature validation tests for the logical-class
  restoration in `mice` 3.20.0. Clustering behavior and input validation
  are unchanged.

- Connect rating-plan comparisons with rater feedback and saved results
  in the visual tour. Clarify uncertainty and draft-completeness
  messages while preserving estimates, availability decisions and saved
  field names. Decision text is consistent in tables, print and HTML,
  including redisplayed older saved decisions. Rating-plan links open
  the comparison directly. The G-theory saving example retains resource
  reviews, report context and edited ggplot figures alongside the
  corresponding studies.

- Allow
  [`compute_information()`](https://ryuya-dot-com.github.io/mfrmr/reference/compute_information.md)
  to evaluate an explicit per-Person rating plan for supported additive
  MML fits, using fitted facet levels and rating counts. Saved plots
  retain the plan, its fixed-calibration interpretation and any use of
  exploratory GPCM coordinates. The default observed-exposure
  calculation is unchanged.

- Add separate limiting-likelihood point estimates for supported one-
  and two-family GPCM MML fits with one globally unused endpoint
  category. Original data and full-model boundary status are retained.
  Available slopes, original category labels, reduced-coordinate tables
  and numerical failures are carried through summaries and reports.
  Limiting curves include the unused endpoint at probability zero;
  ordinary intervals remain unavailable. Displaying an old saved fit
  does not trigger a refit.

- Correct MML boundary reporting for unpenalized RSM/PCM and GPCM fits
  with provable improving likelihood paths from extreme free facet
  levels or unused endpoint categories, including centered facets with a
  free compensating location or population mean. Finite Person EAPs no
  longer label these full models as having a finite maximum. Saved-fit
  summaries explain retained optimizer coordinates, and ordinary
  structural intervals are withheld on boundary evidence. Likelihood
  calculations and category recoding defaults are unchanged. Two-family
  GPCM no longer reports endpoint-boundary optimizer values as primary
  point estimates. Rebuild affected saved result collections from their
  saved fits; model refitting is unnecessary for this reporting
  correction. Boundary optimizer values are not used for fitted curves
  or rater estimates.

- Label empty exact-F confidence sets explicitly in D-study interval
  plots, distinguishing them from numerical unavailability and an
  estimate of zero. Estimates and interval calculations are unchanged.

- Clarify the inputs, returned objects and first tables to read for
  model summaries, diagnostics, result collection, reports and bias
  screening. Consolidate repeated explanations while retaining
  uncertainty and availability conditions. Explain estimate direction,
  posterior SD versus structural SE, fit-adjusted reliability and GPCM
  working versus primary values. Clarify one-step displacement,
  diagnostic averaging, cumulative-logit coefficient direction and
  observed-score covariance units. Numerical calculations are unchanged.

- Shorten the
  [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  entry help around inputs, results and a first analysis. Detailed
  argument definitions, equations and estimator-specific conditions
  remain available in the installed `fit_mfrm_technical_details`
  reference. Fitting behavior and defaults are unchanged.

- Refine the shared plotting theme with a white canvas, lighter grids
  and more spacing. Axis and legend text now scale with ordinary ggplot
  theme edits. Existing presets and palettes remain available; saved
  statistical plot data are unchanged. The visual guide explains
  customization, export dimensions and saving edited ggplot objects.

- Wright-map group distributions now use a common, adjustable density
  bandwidth and retain Person-level rug marks, empirical CDF values,
  counts and exclusion reasons. Conflicting group labels are rejected,
  and the main map’s Person exclusions also apply to the group display.
  These are descriptive distributions of fitted estimates, not latent
  population densities or DIF/DFF tests.

- Correct unified report text and exported figure descriptions that
  labelled saved profile-likelihood intervals as normal intervals.
  Mixed-method reports retain each interval’s method and distinguish
  source estimates from reoptimized profile centers; estimates, bounds
  and availability are unchanged.

- `ordinal_logistic_table()` now accepts two or more groups, retaining
  the existing two-group results. It separates omnibus uniform,
  nonuniform and joint tests from reference/focal point odds ratios, and
  records each group’s counts and ranges. All groups must share a
  positive-width matching range; repeated Person-target ratings remain
  unsupported. The extension does not establish small-sample error rates
  or account for matching-score uncertainty.

- `mantel_haenszel_table()` now offers explicit `method = "gmh"` for
  matched multi-category and multi-group association tests. It retains
  declared categories, group counts, excluded responses and unavailable
  tests; binary MH defaults are unchanged. GMH requires asymptotic
  inference and independent Persons within each target, and does not
  estimate a severity difference or a common odds ratio.

- `mfrm_facet_intervals()` now supports native-scale main effects and
  contrasts in RSM/PCM MML models with one fitted two-facet interaction.
  Intervals use full joint covariance, retain dependent levels and
  numerical refusals, and distinguish equal-level average severity
  differences from criterion-specific differences. This does not
  establish small-sample coverage.

- Simplify package and reference help around analysis questions, inputs
  and results. Keep worked procedures in existing tutorials and
  calculation/uncertainty specifications in specialist help. Consolidate
  data review, screening, plotting, intervals, reporting and
  saved-analysis guidance, preserving model conditions. Remove
  development-stage language from comparison guidance; clarify CML
  scope, diagnostic screening, conditional uncertainty and displacement
  calculations. Repair PCA and workflow plot-data examples. Align
  plotting and saved-posterior instructions with the current interface.
  Measurement, observed-score planning and rater feedback remain
  optional analysis branches.

- Reject diagnostics from a differently sized fitted dataset with the
  intended mismatch message, without unrelated factor-comparison
  warnings.

- Speed up continuous Person intervals in fitted-object and
  portable-calibration scoring by reusing integrated probability masses
  to bracket the endpoints. Integration tolerances, tail checks and
  scoring qualification are unchanged.

- Speed up `score_mfrm_persons()` for ordinary RSM fits by reusing the
  native response-likelihood calculation. Continuous integration,
  interval checks, cut-score probabilities and calibration-conditional
  uncertainty are retained.

- Refresh the bundled example diagnostics with the affected-response
  counts used by the ZSTD safeguards, retaining their fitted models.

- Consolidate plotting documentation around public
  [`plot()`](https://rdrr.io/r/graphics/plot.default.html) methods and
  the migration guide. Internal renderer topics no longer appear in
  installed help; view controls, interpretation and available result
  tables remain documented.

- Use reproducible saved synthetic fits in centrality and Person-scoring
  examples so readers can focus on the reported quantities without
  recalibrating models.

- Direct RSM/PCM MML with an intercept-only normal population and direct
  anchors on the noncentered facet can now estimate population SD. Fixed
  or adaptive integration is supported. Model-based facet/population
  intervals can include supplied independent-source anchor covariance,
  including its contribution to estimated log variance. Shared Persons,
  drift, source-to-new population mean contrasts and profile/sandwich
  extensions remain outside this route; numerical checks do not
  guarantee interval coverage.

### Migration from 0.2.4

- [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  groups advanced model choices in `spec` and numerical settings in
  `control`. Existing flat calls and `do.call(fit_mfrm, ...)` remain
  supported when arguments use their complete names. Only the first four
  positional arguments (`data`, `person`, `facets`, `score`) retain
  their old positions; name later arguments. Abbreviations routed
  through `...`, such as `quad_point`, must become `quad_points` or
  `control = list(quad_points = ...)`. See `?mfrmr_api_migration_030`. A
  named `spec` can be reused across
  [`describe_mfrm_data()`](https://ryuya-dot-com.github.io/mfrmr/reference/describe_mfrm_data.md),
  `review_mfrm_anchors()`,
  [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  and `export_mfrm_model()` within their respective supported scopes; a
  valid native specification need not be exportable. Detailed equations,
  identification rules and return-object provenance are in
  `?fit_mfrm_technical_details`.

Because this development series removes 35 overlapping public entry
points in favor of arguments and standard S3 methods, this
interface-changing release is versioned as `0.3.0`. Update scripts using
the former names before upgrading:

- Use `mfrm_cluster(x, k, method = "pam")`, choosing `"pam"`,
  `"hierarchical"`, or `"kmeans"` as the method. The default remains
  PAM; method-specific geometry, settings and result classes are
  unchanged. The three method-specific names are no longer exported.
- Use `update(calibration, status = "validated")`, choosing
  `"validated"`, `"frozen"`, `"superseded"`, or `"retired"` as the
  target state. The four former transition functions are no longer
  exported. Validation requirements, permitted transitions and immutable
  frozen records are retained.
- Use `normalize_conquest_overlap_tables(..., input = "files")` for
  extracted table files; `input = "tables"` keeps the existing
  data-frame route. The former `normalize_conquest_overlap_files()` is
  no longer exported.
- Use `mml_quadrature_sensitivity()` for supported MML families and
  `read_facets_results()` for FACETS Scorefiles and fit tables (pass the
  returned `mfrm_facets_results` object or file path directly to
  `facets_fit_review()`). The former
  `gpcm_mml_quadrature_sensitivity()`, `import_facets_fit_table()`, and
  `read_facets_fit_table()` names are no longer exported.
- Use `import_irt_fit(fit, model = ..., source = "auto")` to import
  supported `mirt`, `TAM`, and `eRm` fits; `import_mirt_fit()`,
  `import_tam_fit()`, and `import_erm_fit()` are no longer exported
  separately.
- Use
  [`mfrmr_output_guide()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr_output_guide.md)
  with `scope = "intervals"`, `"visual_templates"`,
  `"gpcm_capabilities"`, or `"calibration_capabilities"` for the static
  route and capability matrices formerly exported as
  `mfrmr_interval_guide()`, `visual_reporting_template()`,
  `gpcm_capability_matrix()`, and `mfrm_calibration_capabilities()`.
- Read `fit$config$anchor_review` (or call `review_mfrm_anchors()`) and
  `diagnostics$precision_review` (or call `precision_review_report()`)
  directly; the `anchor_review()` and `precision_review()` wrapper
  accessors are no longer exported.
- Use
  [`analyze_dff()`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md)
  for the former `analyze_dif()` alias, and
  `review_mfrm_imputations(..., impute_ids = ids)` for the former
  `mfrm_response_imputations(..., impute = ids)` alias. These aliases
  are no longer exported; the latter reviews supplied completions and
  does not impute.

See `help("mfrmr_api_migration_030")` for exact replacements. Existing
saved result classes (including legacy
`mfrm_design_evaluation_plot_data` and `mfrm_signal_detection_plot_data`
objects) retain their
[`summary()`](https://rdrr.io/r/base/summary.html),
[`plot()`](https://rdrr.io/r/graphics/plot.default.html), and
`as_ggplot()` methods. These interface changes do not change the
underlying statistical targets or inference eligibility.

### New capabilities and fixes

- Withhold standardized Infit/Outfit (ZSTD) when a diagnostic scope
  contains finite JML optimizer proxies for infinite primary Person
  estimates, or when the selected standardization has fewer than one
  degree of freedom. Such values could otherwise become spuriously large
  and positive. Mean squares, row counts and point estimates retain
  their existing definitions; affected summaries explain the missing
  ZSTD. Recompute diagnostics from saved fits without refitting before
  reusing affected older reports.

- Adaptive quadrature uses the original R calculation if the native
  posterior-mode search cannot bracket a root or converge. An unfinished
  search no longer returns a finite endpoint as a successful mode;
  non-finite evaluations remain explicit errors.

- Numerical regression checks now allow explicitly bounded
  floating-point differences when adaptive moments or sampling
  covariances are recomputed with alternative BLAS/LAPACK
  implementations. Diagnostic decisions and saved-object identity remain
  checked separately; estimation algorithms and convergence criteria are
  unchanged by this portability fix.

- A website-only ICNALE GRA essay-rating workflow connects licensed-data
  preprocessing, RSM/PCM and GPCM comparisons, local rater feedback and
  a fixed-CAF observed-score assessment plan. It includes common-scale
  location and descriptive Pathway plots, and bounded TAM/ConQuest
  comparisons. The source repository supplies code; corpus data and
  individual results are not redistributed or run during package checks
  or website builds.

- Direct RSM/PCM and GPCM MML can now use a bounded curvature restart
  for up to 200 free parameters, including adaptive integration and
  estimated normal populations. This addresses relative-likelihood
  stopping before the gradient criterion is met. Positive curvature,
  objective and gradient checks remain required; numerical accuracy
  thresholds are unchanged.

- RSM/PCM location intervals no longer reject every target solely
  because individual raters leave categories unused. All categories must
  remain supported in each fitted step scope, and the full joint
  information, stationarity, boundary and finer-quadrature checks must
  still pass. Local sparse-category warnings remain visible; available
  Wald intervals are model-based approximations, not a finite-sample
  coverage guarantee.

- Individual two-family GPCM rater sheets now distinguish saved limiting
  estimates from full-model working values when no finite maximum
  exists. Unidentified or unevaluated targets are shown as unavailable;
  binary step offsets fixed by constraint remain zero. Sheets retain the
  limiting location reference, distinguish original and retained
  exposure, and do not transfer full-model intervals or residuals to the
  limiting analysis. Recreate older sheets from their saved results to
  obtain the corrected reporting.

- D-Study plan differences from
  `confint(..., method = "mean_square_region", reference = ...)` now
  retain shared error-component cancellations. Bounds can be narrower
  under the same normal-model simultaneous confidence region; point
  estimates and individual-plan intervals are unchanged. Diagnostics
  retain the refinement and any reason for using the preceding
  enclosure.

- Joint RSM/PCM interaction-cell intervals now support direct MML with
  an estimated normal population (including latent regression) and
  adaptive integration. Full-information covariance includes estimated
  population parameters. Existing fixed-standard-normal EM/hybrid
  support is retained; numerical eligibility does not establish
  small-sample coverage or rater bias.

- `mfrm_facet_intervals(..., method = "profile")` adds an experimental,
  explicitly requested pairwise contrast for direct RSM/PCM MML with an
  estimated normal ability population. Residual variance may reach zero
  and is reoptimized throughout the interval. Source and profile
  estimates remain separate; quadrature retries, refusals and
  unqualified coverage follow saved plots and reports. Adaptive
  integration handles concentrated Person likelihoods, while weighted
  matrix products reduce repeated curvature work; the zero-variance
  calculation and numerical acceptance criteria are retained. This does
  not replace the default Wald procedure or supply a general
  small-sample correction.

- Two-family GPCM `confint(fit, parm = "steps")` now supplies
  experimental pointwise intervals for sum-zero step offsets using full
  joint marginal information. Dependent steps retain cross-covariances;
  binary fixed steps have zero SE by constraint and no inferential
  interval. Numerical refusals, coverage qualifications and step
  identities persist in plots, reports and exports. These are not
  location-inclusive category boundaries or ordering tests.

- Two-family GPCM summaries and reports now distinguish numerical
  interval availability from unestablished coverage, and identify Person
  posterior SDs as conditional on fitted calibration. The scope guide
  explains target-specific uncertainty and the constraint transformation
  used for step intervals. This clarification does not change existing
  estimates or intervals.

- Facet count reviews now separate distinct persons from rating rows and
  show per-person exposure, marginal facet crossings and category
  counts, including unused categories. Numeric count bands replace
  qualitative console/plot labels; existing `N`, `SampleCategory` and
  threshold names remain supported. Two-family GPCM summaries and
  reports expose the same descriptive counts, separately for full-model
  and limiting-fit data. Counts do not certify precision or a sufficient
  sample size.

- Two-family GPCM reports point estimates separately from SE and
  interval eligibility. Converged finite solutions populate
  `PrimaryEstimate` with their numerical status; automatic integration
  checks no longer require a full covariance matrix and do not certify
  local curvature. All-low or all-high levels of any facet identify a
  sufficient condition for no finite joint maximum, independently of
  location centering. Supported boundary cases retain separately fitted
  limiting estimates for the remaining targets, including rater-owned
  steps and an extreme criterion without slopes. The reduction requires
  one affected facet outside the reference slope family, at least two
  remaining levels and retention of all other facet levels. When the
  affected facet owns steps or has no slopes, full-model optimization is
  skipped; unidentified slopes/steps of removed levels and binary steps
  fixed at zero have distinct status in summaries and saved reports.
  Deliberately skipped optimization is reported as `not_run`, separately
  from numerical failure. Boundary summaries direct curves to an
  available limiting fit and retain unavailable intervals. Numerical
  failures retain optimizer traces. Summaries, result tables and reports
  preserve these distinctions; older saved fits are not silently
  upgraded.

- Experimental two-family GPCM MML now accepts two slope facets among
  additional fixed additive facets. In `spec`, `slope_reference` names
  the geometric-mean-one family, independently of `step_facet` and
  `noncenter_facet`. The original full-predictor response equation,
  fixed N(0,1) population and experimental inference limits remain
  unchanged. The supported path connects fitting, checked intervals,
  curves, response diagnostics, reports and conditional new-Person
  scoring. Extended portable calibrations use format 7; original
  two-facet format 6 artifacts and legacy fits retain their meaning.
  Stan export from an existing fit now preserves extended roles through
  posterior reload, contrasts, intervals, plots and reports. Log-slope
  priors remain tied to the source slope reference; changing that
  reference with fresh priors changes the Bayesian model. Two-family
  simulation, JML, direct data/spec export, brms and new-Person
  posterior scoring remain unsupported. This extension is included in
  the planned `0.3.0` release. Numerical convergence does not establish
  a unique finite optimum or adequate estimation precision for every
  rating design.

- Unanchored two-family Stan bundles omit per-rating `eta` and
  `effective_slopes` from saved output. These are deterministic work
  vectors; parameter draws, `log_lik`, `y_rep`, diagnostics and
  posterior replay remain available. Previously saved bundles retain
  their replay path.

- Reloaded two-family fits now load the sparse-matrix arithmetic methods
  before producing a rater report in a fresh R session. Location
  constraints in reports and experimental intervals follow
  `noncenter_facet`, independently of which facet owns slopes or
  category steps.

- Estimated-normal-population RSM/PCM fits now record a conditional
  analytic identification check in
  `fit$data_review$estimability$normal_population_identification`. It
  uses the constrained design of Persons with repeated ratings and
  states its assumptions and unsupported cases explicitly. This
  separates identification evidence from numerical audit limits without
  changing interval eligibility or formal-inference restrictions; see
  `?fit_mfrm_technical_details`.

- Plotting help and supplementary examples now describe the `ggplot`
  return value consistently and use `plot_data()` to retrieve tables and
  notes.

- Threshold ladders now draw the stored step thresholds instead of an
  empty display. Missing steps remain unconnected, and
  `highlight_disorder = FALSE` is preserved when saving and redrawing a
  plot.

- Information plots now draw only the requested information or
  conditional SEM series. `type = "both"` uses separate panels and
  vertical scales; numerical values and the complete `plot_data()`
  payload are unchanged. The visual tour explains how these
  exposure-weighted curves differ from per-Person information,
  separation reliability, agreement and G/Phi.

- Five core tutorials remain available through
  `browseVignettes("mfrmr")`: workflow, model choice, G theory, visual
  diagnostics and reporting. Specialized tutorials are provided on the
  documentation website for the corresponding version; their source and
  worked calculations are retained. Help pages and output guides link to
  these articles directly instead of suggesting unavailable local
  [`vignette()`](https://rdrr.io/r/utils/vignette.html) calls. The
  workflow help explains how to distinguish published website
  documentation from development help.

- `recommend_mfrm_design()` now accepts a saved paired D-study
  comparison with scenario-keyed costs, resource limits and G/Phi/SEM
  point targets. `summary(result, planning = TRUE)` separates
  feasibility, point attainment and paired interval direction, retaining
  every plan and unavailable value. Reports, plots and appendix exports
  keep the review and its assumptions. The observed-score
  two-crossed-facet scope is unchanged; no winner or selection-adjusted
  guarantee is supplied. Simulation recommendations retain their
  existing behavior and do not use these new planning arguments.

- Posterior scoring now checks predictive category probabilities and
  calibration variation in expected scores at both quadrature orders,
  including Persons with no observed ratings. Predictive rows carry
  their own `IntegrationMaxDiff`, `Status`, and `Reason`; inaccurate
  predictions are withheld while valid ability summaries remain
  available. Increasing `quad_points` can resolve a failed predictive
  check.

- The introductory RSM example explicitly estimates population mean and
  SD and reports the current inference restriction for that route. Help
  explains the substantive location/spread constraints in the unchanged
  fixed N(0,1) defaults, CML BIC’s sensitivity to extreme-score Person
  counts, and the distinction between numerical readiness and
  finite-sample validity.

- Optional CmdStanR execution and test dependencies (`cmdstanr`,
  `jsonlite`, `posterior`) are declared, including the CmdStanR
  repository. A required release verification command records actual
  live Stan execution and rejects skipped tests; see `CONTRIBUTING.md`.

- `export_mfrm_model(..., format = "stan")` now accepts optional
  `run_cmdstan = TRUE` and `cmdstan_args = list(...)` when `cmdstanr`
  and a configured CmdStan toolchain are available, compiling and
  sampling via `inst/model-export/run-stan.R`, saving `fit.rds`,
  `predictive-draws.rds`, `posterior-summary.rds`, and
  `posterior-draws.rds`, and returning the validated
  `mfrm_posterior_summary` on `$posterior` (failing closed before
  writing files when `cmdstanr` or CmdStan is absent). In addition,
  `predict(object, newdata, ...)` (`predict.mfrm_posterior_summary()`)
  scores out-of-sample Persons for calibrated ordinary RSM/PCM and
  one-family GPCM bundles (fixed standard-normal populations; also
  estimated intercept-only normal populations for one-family GPCM in
  Stan), separating calibrated-posterior marginalization
  (`conditioning = "posterior"`, with law-of-total-variance `WithinSD`,
  `BetweenSD`, `SD`, and `CalibrationVarShare`) from fixed
  posterior-mean plug-in scoring (`conditioning = "plugin_mean"`),
  latent ability intervals from future rating posterior predictive
  distributions (`type = c("ability", "predictive", "both")`), and
  optional cut-score classification probabilities (`cut_scores`), with
  downstream [`summary()`](https://rdrr.io/r/base/summary.html),
  [`confint()`](https://rdrr.io/r/stats/confint.html),
  [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html),
  [`plot()`](https://rdrr.io/r/graphics/plot.default.html),
  `mfrm_report()`, `apa_table()`, and `export_summary_appendix()`
  support.

- Exported Bayesian summaries (`summarize.R`) now save a checksum-bound
  chain-by-iteration draw array (`posterior-draws.rds`) alongside
  `posterior-summary.rds` without requiring the `posterior` package
  during replay.
  `read_mfrm_posterior(path, draws = c("auto", "require", "none"))`
  validates free-to-constrained affine/Helmert basis identities and
  connects saved joint draws to shared-calibration facet,
  step-transition, and slope contrasts, arbitrary equal-tailed credible
  levels, empirical draw views, and reports across
  `summary(x, contrasts = ..., level = ...)`,
  [`confint()`](https://rdrr.io/r/stats/confint.html),
  [`as.data.frame()`](https://rdrr.io/r/base/as.data.frame.html),
  `plot(..., quantity = "contrast", view = c("intervals", "draws"))`,
  `mfrm_report()`, `apa_table(..., which = "contrasts")`, and
  `export_summary_appendix()`, while keeping lightweight summary-only
  `posterior-summary.rds` workflows unchanged. Operations requiring
  joint draws fail explicitly when those draws are absent.

- All [`plot()`](https://rdrr.io/r/graphics/plot.default.html) S3
  methods now render with `ggplot2` (`ggplot2 (>= 3.4.0)` in `Imports`)
  under a unified scientific theme (`preset = "standard"`,
  `"publication"`, `"compact"`, or `"monochrome"`) and invisibly return
  a `ggplot` object (`draw = FALSE` builds the `ggplot` without opening
  a graphics device). Extract underlying tables, matrices, and figure
  cautions with `plot_data(p)` and `plot_data_components(p)` instead of
  `p$data$...`; `plot_data()` and `as_ggplot()` preserve backward
  compatibility with saved `0.2.x` `mfrm_plot_data`,
  `mfrm_design_evaluation_plot_data`, and
  `mfrm_signal_detection_plot_data` RDS objects. Two-continuous-variable
  scatterplots—including the new `plot(dif, type = "scatter")` route
  after
  [`analyze_dff()`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md),
  paired and extended model comparisons, fit pathway, fair average,
  bias, PCA scores, displacement, person-fit, and recovery
  scatterplots—support aligned X/Y marginal histograms via
  `marginal = c("auto", "histogram", "none")` computed strictly over the
  finite plotted pairs (`"auto"` enables histograms for single-panel
  views with at least eight finite pairs while keeping `unavailable` /
  fixed-anchor exclusions explicit).

- `export_mfrm_model()` now accepts long-format rating `data` and a
  model specification list `spec` directly, without running native MML
  optimization, Hessian evaluation or EAP scoring first. Ordinary
  RSM/PCM require a fixed standard-normal ability population in both
  Stan and brms. One-family GPCM additionally supports an estimated
  intercept-only normal population in Stan; its fixed-standard-normal
  specification supports Stan and brms. Supported fixed non-Person
  anchors and group means are retained. Population regression and
  non-Person facet interactions remain outside the export scope.
  Existing `mfrm_fit` export remains unchanged, and `write_json = TRUE`
  (`format = "stan"`) adds CmdStanR-compatible `model-data.json`
  alongside `model-data.rds` and CSV label/category maps without
  requiring `cmdstanr` or `jsonlite`.

- Compiled C++ (`cpp11`) evaluation kernels now accelerate fixed-grid
  and adaptive Gauss-Hermite MML estimation and information/covariance
  routines, 2D Gauss-Hermite quadrature in
  [`fit_mfrm_testlet()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md),
  conditional JML, CML elementary symmetric functions, and marginal fit
  expectations, while sparse co-rating aggregation removes $`O(R^2)`$
  table expansion in
  [`describe_mfrm_data()`](https://ryuya-dot-com.github.io/mfrmr/reference/describe_mfrm_data.md)
  and
  [`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md).
  Estimands, quadrature rules, convergence criteria, CML existence
  checks, GPCM profile-likelihood curvature checks, and pure-R reference
  evaluation (`options(mfrmr.use_cpp11_backend = FALSE)`) are unchanged.

- FACETS terminology, coverage, visual and fit-df guides now use
  `facets_guide(topic = ...)`. Their explanations and return structures
  are retained. The legacy `mfrmRFacets()` name is replaced by
  `run_mfrm_facets()`; use the same arguments. See
  `?mfrmr_api_migration_030` for script migration.

- Reports now recognize the historical `JMLE` label as the same
  estimator as `JML` when matching a saved fit to freshly computed
  diagnostics. Estimates are unchanged, and diagnostics from a different
  fitted analysis still fail.

## mfrmr 0.3.1

- Add
  [`fit_mfrm_drift()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_drift.md)
  (`"mfrm_drift"`) for non-Bayesian Markov rater-severity drift modeling
  across ordered scoring waves, sessions, or days without MCMC sampling
  (adapted and generalized from Uto, 2023). Examinee abilities are
  integrated by normal quadrature, inner parameters use the exact
  analytical Louis (1982) observed information matrix with optional
  sum-to-zero fixed facets (`facets`) and shared (`"RSM"`) or
  rater-specific (`"PCM"`) steps, and rater-specific log-drift SDs are
  estimated by Laplace-marginalized Empirical Bayes with
  Kass-Steffey (1989) hyperparameter covariance propagation (`TotalSE`
  vs `ConditionalSE`), cross-wave bridge-person checks, reference-wave
  `FairM` prediction
  ([`predict()`](https://rdrr.io/r/stats/predict.html)), and CVD-safe
  trajectory, contrast, and drift-SD plots
  ([`plot()`](https://rdrr.io/r/graphics/plot.default.html),
  `plot_data()`, `as_ggplot()`).

- Supplying either rating bound now preserves the rubric by default. Use
  `category_policy = "collapse"` to reproduce earlier fits with gaps.
  Facet interval tables from MML fits carry the source fit and
  identification status.

- ZSTD comparisons retain unavailable decisions. Design simulations
  count exact values of -2 and 2 in the ZSTD screening rate.
  `fit_measures_table()` shows both strict and inclusive ZSTD flags at
  the requested cutoff and preserves the df convention of saved
  diagnostics. Rebuild older fit tables from their diagnostics to update
  the companion columns.

- Dashboard MnSq screening includes both endpoints in the review band.
  Rebuild saved dashboards from the fit and diagnostics to update their
  flags. Diagnostic summaries and misfit casebooks accept `lower` and
  `upper`.

- Reject additive RSM/PCM MML fits when the observed ratings and latent
  regression permit population or facet locations to diverge. Designs
  requiring a numerical boundary check use the suggested package
  `lpSolve`. Recalculating adjusted scores from an affected saved fit
  also reports the boundary.

- Direct RSM and PCM MML fits support fixed and partially shared
  centered step offsets through `spec$step_constraints`, including
  estimated normal `population_formula` designs, affine step-subspace
  nested likelihood-ratio tests in `compare_mfrm(..., nested = TRUE)`,
  and reuse in a new R session.

- [`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md)
  computes MML `Person` separation and reliability from the Bayesian EAP
  posterior-variance decomposition `Var(EAP) / (Var(EAP) + mean(SE^2))`
  rather than unshrunk variance subtraction. Recreate saved MML
  diagnostics to update `Person` reliability.

- [`fair_average_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/fair_average_table.md)
  supports `reference_plan` on native additive RSM/PCM MML fits
  (returning strictly monotone EAP plug-in scores plus conditional
  quadrature `PosteriorExpectedScore` and `PosteriorScoreSD`) and
  records `pcm_exposure_audit` when incomplete PCM step-scale exposure
  causes measure-vs-fair rank inversions.

- [`compute_information()`](https://ryuya-dot-com.github.io/mfrmr/reference/compute_information.md)
  adds `exposure_basis = "per_person_average"` to scale observed context
  weights and `ConditionalSEM` to one active Person without constructing
  a manual rating plan.

- `plot(x, type = "fit_pathway", fit_scale = "zstd")` keeps
  dimensionless FACETS fourth-moment df primary in its plot payload when
  `zstd_method = "facets"`.

- Upgrade `ggplot2` diagnostics and color-vision accessibility across
  presets:

  - `standard`, `publication`, and `compact` use Okabe-Ito and Paul Tol
    color-vision-safe palettes paired with redundant point shapes, line
    types, and direct status markers; `monochrome` uses pure neutral
    grayscale with a monotonic luminance ramp for diverging correlation
    and residual heatmaps.
  - `plot(fit, type = "wright", renderer = "facets")` renders the FACETS
    Table 6 star, signed-facet, and scale-threshold layout directly as a
    `ggplot` object, and native Wright maps show facet orientation
    polarity (`(+)` vs `(-)`).
  - Dedicated `ggplot2` converters replace generic tabular fallbacks for
    `"facet"`, `"person"`, `"step"`, `"person_fit"` (both `"meansquare"`
    Infit-vs-Outfit bubble scatters with marginal histograms and
    `"loglik"` ranked `lz*`/`lz` lollipops), `"marginal_fit"`,
    `"marginal_pairwise"`, `"unexpected"`, `"facets_chisq"`,
    `"guttman"`, `"residual_matrix"`, `"trajectory"`, `"reliability"`,
    `"shrinkage"` (`view = "funnel"`), and named-facet design grids.
  - `plot(fit, type = "qc")` renders all nine documented diagnostic
    panels; `plot(fit, type = "apa_summary")` adds a structured
    model-and-readiness summary card; `plot(fit, type = "pathway")`
    places step markers on the expected-score curve;
    `plot(fit, type = "thresholds")` offsets disordered step crossings
    with dashed brackets and triangle markers;
    `plot(fit, type = "residual_qq")` adds a 95% normal order-statistic
    pointwise reference band; category-curve and
    [`mfrm_d_study()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_d_study.md)
    projections pair colors with distinct line types and integer
    facet-count ticks; `preset` is now accepted across
    `facet_equivalence`, `facet_dashboard`, `run_qc_pipeline()`,
    [`compute_information()`](https://ryuya-dot-com.github.io/mfrmr/reference/compute_information.md),
    and report bundles; and composite dashboards suppress outer
    coordinate axes when restyled with `ggplot2` themes.

- D-study planning tables now show the facet counts for each scenario,
  including comparisons saved with 0.3.0.

- Peer-review design summaries count reciprocal pairs between distinct
  students. For earlier summaries, rerun `review_peer_design()` on the
  saved simulation.

- Casebook person views include person fit flags. Warnings and source
  counts include element fit. Unexpected-response tables retain their
  columns when no evaluated rows are flagged.

- Data preparation shows why ratings were dropped. Fixed-facet reports
  show the recorded reasons when intervals are unavailable.

- Fit summaries point to identification and interval eligibility.
  `mfrm_report(..., style = "rater")` now supports native additive
  one-family GPCM fits alongside RSM/PCM and two-family GPCM,
  withholding working values when primary slope estimates are
  unavailable.

- Replace internal `stringr` helpers with base R equivalents and remove
  `stringr` from `Imports`, avoiding runtime failures when optional
  `stringi` binaries are unavailable.

## mfrmr 0.3.2

CRAN release: 2026-11-26

- Loading mfrmr defers data-manipulation dependencies until they are
  needed. Examples for extraction and display reuse supplied
  calibrations; estimation examples continue to fit the supplied rating
  data.

- Expand method abbreviations in the package description and correct the
  reference identifier for Raju (1990).

- Clarify the drift model’s normal quadrature grid and the available
  D-Study result accessors. `lpSolve` is now required for MML
  structural-boundary audits, keeping inference-eligibility checks
  available in standard installs.

- Posterior-bundle import and Stan/brms model-generation tools are not
  included in 0.3.2. Read saved bundles with their producer version;
  BayesianMGMFRM.jl interoperability is planned for a later release.

- Print common-reference Fair Average scores and intervals, pairwise
  bias contrasts and joint-model LRTs. Word fallback tables use the
  document default style. Reports reuse reliability results only for the
  matching calibration.

- Cut-score inversion follows the same finite facet means and reference
  discrimination as Fair(M); excluded persons no longer hide a common
  cut logit.

- Dataset loading covers all 13 bundled tables and provides
  `load_mfrmr_data("list", details = TRUE)` for their different column
  roles.

- Package citations include the CRAN DOI.

- Estimation, diagnostics, and G-Study results use `mfrm_fit`,
  `mfrm_diagnostics`, and `mfrm_gtheory`. Refit saved calibration
  objects from earlier versions using their original data and model
  specifications; changing a class label does not convert a saved
  object.

- Profile-adjusted JML controls and comparison-only fit objects are no
  longer supported. `JML_jeffreys` is a distinct estimator and does not
  reproduce profile-adjusted JML results. Compare fitted models with
  [`anova()`](https://rdrr.io/r/stats/anova.html) or
  [`compare_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/compare_mfrm.md).

- Bias and DFF analyses require a current fitted calibration. Select the
  test explicitly with `method`; former `residual` and `refit` switches
  no longer silently choose another procedure.

- MML automatic quadrature compares two orders and records numerical
  sensitivity; unstable checks withhold inferential reporting.

- ANOVA, MINQUE(0), and Henderson G-Study estimates use consistent
  result fields while retaining estimator-specific assumptions. Balanced
  ANOVA keeps MLS intervals; Henderson intervals with Satterthwaite
  degrees of freedom below one are withheld.

- Fair Average [`confint()`](https://rdrr.io/r/stats/confint.html)
  returns conditional ability-based score intervals. Legacy
  calibration-bootstrap and joint-delta options are not supported.

- Person-fit tables use consistent columns across supported estimators,
  including `$table`, conditional JML ability correction, and matching
  summary/plot screening flags and unavailable-state reasons.

- Explicit composite weights retain their supplied scale and named
  order; omitted weights still define an equal-weight average.

- Fits with non-unit observation weights or facet locations linked only
  through population assumptions require review before inference.

- Rater cards report central-tendency correlations by criterion and
  explain why raw residual correlations alone do not establish halo.

- Markdown and HTML report tables preserve literal pipe/backslash
  characters and HTML-special characters in identifiers and diagnostic
  text.

- Tidy extractors use the shared `generics` interface, including when
  broom or tidymodels is attached.

- G-Study composite weights require explicit `method = "urgenova"`; they
  no longer override a requested ANOVA or MINQUE(0) estimator.

- Henderson component intervals with Satterthwaite degrees of freedom
  below one are withheld with a reason in
  [`confint()`](https://rdrr.io/r/stats/confint.html), tidy tables, and
  reports.

- Workflows accept all supported fitted calibrations. Diagnostics are
  reported only when they match the calibration attached to the
  workflow.

- Calibration and new-data prediction reject duplicate identifiers in
  the person or facet covariate tables they use.

- Workflow score bounds and extreme-score flags use the fitted
  calibration’s category support, including when an earlier saved
  workflow is reopened.

- A G-Study above four non-person facets reports its limit and leaves
  the calibration and diagnostics available in the one-call workflow.

- The unified calibration and design check reject factor-valued score
  columns before R can substitute their internal codes. Saved unified
  fits with such inputs are marked for review.

- Unified RSM and PCM MML detect rank deficiency in the joint design for
  population means and free facet locations before estimation. Saved
  fits are reviewed for the same issue when used for inference.

- Re-estimating a workflow clears diagnostics and estimator comparisons
  from the previous calibration. Saved diagnostics that disagree with
  the attached calibration are withheld until diagnostics are run again.

- New-data WLE checks person IDs and category support before scoring.
  EAP prediction with supplied ratings now explains that this scoring
  path is unavailable. Omit `newdata` to retrieve fitted EAP scores.

- Fitted models with discrimination estimates display as Generalized
  Many-Facet Rasch Model (GMFRM), with the facets carrying
  discrimination. Following Uto and Ueno (2020), this name denotes an
  extension of the constant-discrimination many-facet Rasch model. Use
  `model = "GMFRM"` or its retained code `"GPCM"` in code. The display
  label is available as `summary(fit)$model_label`.

- [`mfrm_analysis()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md)
  connects calibration, diagnostics, G-Study and D-Study, plots, and
  Markdown, HTML, and optional Word reporting in `mfrmr`. The workflow
  steps,
  [`tidy()`](https://ryuya-dot-com.github.io/mfrmr/reference/tidy.md),
  [`glance()`](https://ryuya-dot-com.github.io/mfrmr/reference/glance.md),
  [`augment()`](https://ryuya-dot-com.github.io/mfrmr/reference/augment.md),
  and
  [`render_mfrm_report()`](https://ryuya-dot-com.github.io/mfrmr/reference/render_mfrm_report.md)
  are available from the same package. Saved workflows retain their
  class, and
  [`tidymfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md)
  is a compatibility alias.

- Assessment reports share estimator notes, facet separation, agreement
  with model expectations, extreme-score proportions, anchor
  displacement, and multivariate G-Study covariance and effective
  weights across formats. A common reference plan can include
  conditional original-scale intervals. Select a rater for a focused
  feedback report. Connectivity audits can also report algebraic
  connectivity and panel effective resistance.

- Baseline drift screening uses declared stable reference anchors for
  linked comparisons. Unqualified comparisons with separately centered
  estimates are reported as unavailable. Anchor displacement is reported
  separately as a conditional one-step diagnostic.

- Rating plans now apply their counts to information curves for fitted
  calibrations. Observed exposure can also be reported per person. The
  original one-per-context reference curve remains available by default.

- The design check reports Person-by-rater components and individual
  linking persons separately from the multi-facet graph.

- Pathway plots can show Infit and Outfit side by side. Residual PCA is
  available on request for fitted calibrations, with a first-contrast
  plot.

- Fits from a shared-design score matrix retain the ratings from their
  own replication for residuals, diagnostics, and reuse. The batch
  fitter checks every column against the common design and rubric.

- An unidentified urGENOVA variance decomposition or too few complete
  observations signals `mfrm_gstudy_unavailable` for callers that retain
  results from other analyses.

- Local GPCM bias calculations retain fitted discrimination products and
  slope formulas. Joint bias refits preserve the source model
  specification and use the common nested-likelihood checks. Unsupported
  split-DFF specifications are rejected; supported refits retain
  weights, population covariates and controls.

- Bias, DFF and diagnostic outputs distinguish unavailable inference
  from a negative screen, including summaries, plots and reasons for
  missing values. Split DFF checks both refits; fixed-calibration
  methods check the source.

- G-Study and D-Study return NA with a reason for zero total variance or
  invalid projected variance, preserving a defined zero coefficient
  where appropriate. Saved G-Study displays recalculate these states
  from stored variances.

- GPCM Wald slope intervals now use log-slope uncertainty and
  exponentiation, matching their documentation and retaining positive
  endpoints. Model and person-clustered sandwich intervals both use this
  construction. Slope plots use these intervals too. Unified person,
  facet and slope plots withhold interval bars when calibration is not
  ready, retaining descriptive points and the reasons in plot notes.

- The measurement tutorial uses matching 31-point integration for nested
  RSM/PCM/GPCM comparisons. The G-Study tutorial explains equal-budget
  planning, relative versus absolute decisions, and the limitations of
  interval and design projections.

- Correct uncertainty and validation in the unified engine:

  - Reject unidentified G-Study designs; use the actual assignment
    pattern in Gaussian plug-in component covariances, including
    unbalanced observations. Honor `missing = "error"` and require
    positive integer D-Study counts.
  - Require matching observations, weights, likelihood settings and
    eligible fits for nested LRTs. Record optimizer convergence
    separately from inference readiness; detected structural MML
    boundary directions prevent intervals and ordinary classification.
  - Use posterior variance decomposition for EAP reliability and
    recompute diagnostics and fair scores from the selected primary
    EAP/WLE score.
  - Include full structural covariance, steps, slopes and interactions
    in conditional prediction SEs; person-score uncertainty remains
    excluded.
  - Apply `missing_codes` before unified estimation, honor weighted
    common `reference_plan` scoring, and reject duplicate unit-rater
    ratings in agreement calculations. Common-plan unified scores are
    plug-in predictions; request a conditional interval with
    `fair_se = TRUE`. The interval holds the calibration and reference
    plan fixed. The point prediction is not a posterior mean of the
    transformed score.
  - Document category support as `Level`, `Min`, `Max`, and add explicit
    S3 method signatures, uncertainty definitions and eligibility
    conditions.

- Consolidate the public API around the analysis workflow and standard R
  S3 methods ([`predict()`](https://rdrr.io/r/stats/predict.html),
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
  [`print()`](https://rdrr.io/r/base/print.html)), removing
  external-software wrappers (`TAM`, `ConQuest`, and `FACETS`
  importers/crosswalk guides).

- Upgrade
  [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  (unified C++ estimation),
  [`check_mfrm_connectivity()`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.md),
  and
  [`mfrm_batch_fit()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_batch_fit.md):

  - Native C++ solvers for Joint Maximum Likelihood (`"JML"`),
    Jeffreys/Firth penalized JML (`"JML_jeffreys"` with exact
    Block-Schur inverse-information SEs), Marginal Maximum Likelihood
    (`"MML"` with observed and person-clustered sandwich covariances,
    `EAP`, and Warm’s 1989 `WLE`), Conditional Maximum Likelihood
    (`"CML"` for `"RSM"` and `"PCM"` via elementary symmetric
    polynomials with full conditional covariance and `WLE`), and GMFRM
    (`model = "GPCM"`, `"MML"` for one or two discrimination facets and
    `"JML"` for one discrimination facet, with `"full_predictor"` and
    `"ability_only"` slope parameterizations, `slope_prior_sd`
    log-normal regularization, Warm GPCM `WLE`, and 4-level nested
    affine LRTs).
  - Full C++ support for `group_anchors`, `facet_shrinkage`
    (`"empirical_bayes"` and `"laplace"`), multi-facet collinearity rank
    checks, and MML latent-regression boundary separation checks
    (`lpSolve`).
  - Automatic pre-estimation connectivity and interior-category support
    warnings (`warn_connectivity = TRUE`).
  - Extended `step_constraints` (fixed and shared thresholds across
    `MML` with fixed or estimated normal populations, `CML`, `JML`, and
    `JML_jeffreys`, with Wald, sandwich, and 1D profile-likelihood
    `confint(..., se_type = "profile")` intervals and affine-subspace
    [`anova()`](https://rdrr.io/r/stats/anova.html) /
    `compare_mfrm(nested = TRUE)` LRTs).
  - Declarative `category_support` for mixed binary/polytomous criteria
    with exact zero probability outside supported categories.
  - Explanatory `RSM`/`PCM` (`facet_formulas` + `facet_data`) for linear
    covariate decomposition of facet locations, including
    [`predict()`](https://rdrr.io/r/stats/predict.html) on unseen facet
    levels and nested LRTs.

- Accelerate
  [`estimate_bias()`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md)
  and
  [`analyze_dff()`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md)
  in C++:

  - [`estimate_bias()`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md)
    supports single-pair and `interaction_facets = "all"` C++ bias
    tables, defaulting to the FACETS 4.5.2/4.5.3 `RajuSA-Welch` (von
    Davier, 2025; Raju, 1990) integer-truncated degrees of freedom
    (`df_method = "facets"`, with `"classical"` Welch-Satterthwaite also
    available), plus joint C++ interaction refits (`method = "joint"`).
  - [`analyze_dff()`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md)
    adds warm-started parallel C++ split-element `"mml_lrt"` (with
    latent-regression impact control and sandwich SEs), `"cml_lrt"`,
    `"raju_welch"`, `"mh"`, and `"logistic"`.

- Unify
  [`mfrm_g_study()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md)
  (adding non-iterative Henderson Method 1 `method = "urgenova"` for
  crossed and nested multi-facet designs, multivariate composite
  `weights`, and Satterthwaite/delta-method
  [`confint()`](https://rdrr.io/r/stats/confint.html)) and
  [`interrater_agreement()`](https://ryuya-dot-com.github.io/mfrmr/reference/interrater_agreement.md)
  (exact/adjacent agreement, weighted kappa, Gwet’s `AC2`,
  Krippendorff’s `alpha`, and `ICC`).

- Unify all [`plot()`](https://rdrr.io/r/graphics/plot.default.html) S3
  methods on `ggplot2` (including `"wright"`, `"pathway"`, `"steps"`,
  `"category_curves"`, `"persons"`, `"raters"`, `"person_fit"`,
  `"residual_qq"`, `"slopes"`, and `"qc"`) with color-vision-safe
  `"okabe_ito"`, `"viridis"`, and strict `R == G == B` `"monochrome"`
  palettes paired with redundant point `shape` and `linetype` encodings.
