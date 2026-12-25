# mfrmr <img src="man/figures/logo.png" align="right" height="104" alt="mfrmr package hex logo" />

How much do raters differ in severity when they assess comparable
performances? `mfrmr` fits many-facet Rasch models in R to estimate
examinee ability, rater severity and criterion difficulty on a common
logit scale.

[Getting started](https://ryuya-dot-com.github.io/mfrmr/articles/get-started.html) · [Visual gallery](https://ryuya-dot-com.github.io/mfrmr/articles/visual-gallery.html) · [All guides](https://ryuya-dot-com.github.io/mfrmr/articles/index.html)

## Installation

Run `install.packages("mfrmr")` for the CRAN release. Documentation links
above describe the latest version shown in the site header.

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
  model = "RSM"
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
- **High-stakes individual pass/fail decisions?** Following `TAM`'s separation of `tam.mml()` (`EAP`) and `tam.wle()` (`WLE`), every `MML` fit computes both estimators. Use default `EAP` for cohort/population summaries (watch `EAP_WLE_Discordant` and `ExtremeShrinkageReversal` near extreme cutoffs), or pass `person_score = "WLE"` for finite, cohort-independent individual scores without any `xtreme` adjustment.
- **Unbalanced, nested, or fixed-facet G-theory?** Use `mfrm_g_study(..., method = "reml")` (or `g_method = "auto"` in workflows) for sparse-matrix REML with missing cells, fixed facets, boundary-zero profile-likelihood intervals, and positive-semidefinite multivariate components. Pass `plan = ...` to `mfrm_d_study()` to evaluate incomplete-block or partial double-scoring plans.
- **Criteria use different rating-scale step spacings?** Add `model = "PCM", step_facet = "Criterion"`.
- **Estimating discrimination slopes (GMFRM)?** Add `model = "GPCM", slope_facet = "Criterion"`.
- **Rubric endpoints never appeared in your sample?** Always pass `rating_min` and `rating_max` explicitly so the scale does not shrink silently.
- **Unassigned interaction cell, isolated extreme rater, or disconnected panels?** Use `spec = list(interaction_policy = "observed_cells")` (or `"regularized"` for `MML`/`JML`) to prevent a single missing interaction cell from blocking `Fair(M)` and unaffected predictions, and inspect `ElementStatus` / `ComponentId` with `readiness_scope = "partial"` in `diagnose_mfrm()` or `step_mfrm_diagnose()` to screen healthy raters within each connected component.
- **Solid histogram bars instead of Fair average colours on a Wright map?** Pass `person_fill = "constant"` to `plot(..., type = "wright")` (or add `fair_average = TRUE` to show both fill and numeric ruler).

## Choose your next step

- **Offline quick start.** Run `vignette("mfrmr-get-started", package = "mfrmr")` in R for a short walkthrough with data preparation, interpretation, real-data fixes, and a minimal reporting checklist.
- **Select a model.** [Compare estimators](https://ryuya-dot-com.github.io/mfrmr/articles/choosing-an-estimator.html) for calibration, population estimates or comparisons with FACETS.
- **Compare raters.** Examine the assignments with `check_mfrm_connectivity()`. For planned comparisons, `mfrm_contrasts()` is available in the [0.4.5 release](https://github.com/Ryuya-dot-com/mfrmr/releases/tag/v0.4.5) and later.
- **Plan or report an assessment.** [Browse the guides](https://ryuya-dot-com.github.io/mfrmr/articles/index.html) for generalizability studies, decision studies and reports.

## In development for 0.4.10

The following changes are unreleased. (Previous `0.4.9` updates are frozen on `main` at `55242dd9`.)

- **One-stop workflow & defaults:** `mfrm_analysis()` and `step_mfrm_measure()` now accept the full set of `fit_mfrm()` modeling options (`anchors`, `group_anchors`, `weight`, `formula`, `facet_interactions`, `step_formula`, `positive_facets`, `dummy_facets`, `missing_codes`, `spec`, `control`). All introductory and workflow examples now use the default `MML` estimator.
- **Wright maps:** `plot(..., type = "wright")` now colours person histogram tiles by Fair average by default (and shades rounded score bands for `person_display = "dots"`), keeping rater, criterion and step markers in dark neutral shapes without colour encoding. Pass `person_fill = "constant"` for solid bars.
- **Returning to a study?** Coming from CRAN `0.3.2`? Start with `?mfrmr_migration`, which separates settings you can reproduce via explicit arguments from intentional bug and inference fixes. JML now defaults to `xtreme = 0` (leaving unanchored extreme logit measures undefined while retaining verified extremes in interior cut-score denominators via monotone dominance and exact profile likelihood ratio), and `tidy()` now defaults to `ModelSE` for both `std.error` and confidence intervals (`use_real_se = TRUE` or `se_type = "real"` selects `RealSE`). See `?mfrmr_messages` for withheld results.
- **Planning a paired task?** Use `check_mfrm_connectivity(pair_plan = plan)` to check a schedule with one individual task and one shared activity. When passing observed ratings, supply both `rating_min` and `rating_max` explicitly. It checks assignments without estimating group effects.

## Other versions and citation

For a specific version, download its source from [GitHub Releases](https://github.com/Ryuya-dot-com/mfrmr/releases)
and use `remotes::install_local()` with the archive path.

<details>
<summary>Install the latest source release from R-universe</summary>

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
