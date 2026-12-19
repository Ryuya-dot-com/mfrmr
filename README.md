# mfrmr <img src="man/figures/logo.png" align="right" height="104" alt="mfrmr package hex logo" />

[Get Started](https://ryuya-dot-com.github.io/mfrmr/articles/get-started.html) · [Models & Estimators](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.html) · [Guides](https://ryuya-dot-com.github.io/mfrmr/articles/index.html) · [Gallery](https://ryuya-dot-com.github.io/mfrmr/articles/visual-gallery.html) · [Reference](https://ryuya-dot-com.github.io/mfrmr/reference/index.html) · [Changelog](https://ryuya-dot-com.github.io/mfrmr/news/index.html)

Two raters can assign different scores to the same essay or performance. `mfrmr` places examinees, raters, rubric criteria, and rating categories on a shared logit scale—aligned with `FACETS` calibration and bias tables and extended with marginal and conditional likelihoods, rater-group fairness checks, random-testlet models, and generalizability planning.

## Quick start

Run a `FACETS`-aligned Rating Scale Model (`RSM`) with Joint Maximum Likelihood (`JML`) on the bundled operational dataset (`48` examinees, `6` raters, `3` rubric criteria):

```r
library(mfrmr)

ratings <- load_mfrmr_data("example_operational")
wf <- mfrm_analysis(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "RSM",
  method = "JML"
)

glance(wf)[c("n_obs", "n_person", "connected", "converged", "inference_status")]
tidy(wf, "raters")[c("term", "estimate", "std.error", "fair_m", "infit_mnsq")]
plot(wf, type = "wright")
```

> Use `method = "JML"` to compare results with FACETS. Match the rating rows, category bounds, anchors, scale direction, and treatment of extreme scores first. The default `method = "MML"` supports cohort estimation and latent regression. For RSM and PCM calibration conditional on person totals, use `method = "CML"`.

<img src="man/figures/readme-wright.png" alt="Wright map placing 48 examinees, six raters, three rubric criteria, shared step offsets, and the Fair Average expected score scale on a common logit axis." width="100%" />

## Find the right guide

| What you want to do | Start here |
| --- | --- |
| Run your first `RSM` + `JML` analysis, read `FairM` / `Infit`, and check contrasts | [Get Started](https://ryuya-dot-com.github.io/mfrmr/articles/get-started.html) |
| Reshape wide sheets, chain workflow steps with the R pipe, use S3 / `tidy()` / `ggplot2`, and batch reports | [R User's Companion](https://ryuya-dot-com.github.io/mfrmr/articles/r-companion.html) |
| Visualize `JML` vs `MML` vs `CML` vs `JML_jeffreys` and pick the right estimator for your design | [Choosing an Estimator](https://ryuya-dot-com.github.io/mfrmr/articles/choosing-an-estimator.html) |
| Interpret `Fair(M)`, `Fair(Z)`, and common `reference_plan` scores and reconcile `FACETS` Table 7 | [Fair Average Scores & FACETS Table 7](https://ryuya-dot-com.github.io/mfrmr/articles/fair-average-guide.html) |
| Map `FACETS` Tables 4, 6, 7, 13, and 14 to `mfrmr`, check local bias, and export reports | [Rater Diagnostics & FACETS Alignment](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-assessment.html) · `mfrmr_output_guide()` |
| Link waves with facet/benchmark anchors, screen anchor drift, and model Markov rater drift | [Anchoring, Wave Linking, and Rater Drift](https://ryuya-dot-com.github.io/mfrmr/articles/anchoring-and-drift.html) |
| Review `RSM`, `PCM`, `GMFRM` equations, `JML`/`MML`/`CML` likelihoods, and SE formulas | [Models, Estimators, and Standard Errors](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.html) |
| Model variable rater or criterion discrimination (`GMFRM`), Fisher information, and `D = 1.7` | [GMFRM in Practice](https://ryuya-dot-com.github.io/mfrmr/articles/gmfrm-practice.html) |
| Audit group fairness (`analyze_dff()`), confounded panels, fixed scoring bundles, or item-only IRT | [Applied Workflows](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-workflow.html) |
| Check whether multiple marks on one essay move together (halo / random testlets) | [When Ratings on the Same Essay Move Together](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-rating-dependence.html) |
| Compare numbers of raters, tasks, and fixed rubric weights (`G-Study` / `D-Study`) | [Generalizability and Decision Studies](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-gtheory.html) |
| Forecast cut-score accuracy and targeted second scoring (`classification_table()`, `mfrm_plan_comparison()`) | [Cut-Score Accuracy & Second Scoring](https://ryuya-dot-com.github.io/mfrmr/articles/cut-scores-and-rescoring.html) |
| Test baseline-to-follow-up rater training or pre/post growth (`mfrm_change_design()`) | [Two-Occasion Change](https://ryuya-dot-com.github.io/mfrmr/articles/two-occasion-change.html) |
| Diagnose `review_required` flags, `NA` intervals, and `readiness$reason_codes` | [Troubleshooting Readiness](https://ryuya-dot-com.github.io/mfrmr/articles/troubleshooting-readiness.html) |
| Run C++ Monte Carlo coverage, power, and batch simulations (`simulate()`, `mfrm_batch_fit()`) | [Simulation & Batch Estimation](https://ryuya-dot-com.github.io/mfrmr/articles/simulation-and-batch.html) |
| Browse publication-ready `ggplot2` figures and the interactive category-curve explorer | [Visualization Gallery](https://ryuya-dot-com.github.io/mfrmr/articles/visual-gallery.html) |

## Installation

Install from [R-universe](https://ryuya-dot-com.r-universe.dev/mfrmr) (building from source requires [Rtools](https://cran.r-project.org/bin/windows/Rtools/) on Windows, Xcode Command Line Tools on macOS, or `r-base-dev` on Debian/Ubuntu):

```r
install.packages("remotes")
src <- download.packages("mfrmr", destdir = tempdir(), type = "source",
                         repos = "https://ryuya-dot-com.r-universe.dev")
remotes::install_local(src[1, 2], upgrade = "never")
```

To install a specific tagged release ([v0.4.3](https://github.com/Ryuya-dot-com/mfrmr/releases/tag/v0.4.3), [v0.4.2](https://github.com/Ryuya-dot-com/mfrmr/releases/tag/v0.4.2), or [v0.4.1](https://github.com/Ryuya-dot-com/mfrmr/releases/tag/v0.4.1)), download the source archive and run `remotes::install_local("mfrmr_0.4.3.tar.gz", upgrade = "never")`.

## Core capabilities

- **Measurement models**. Fit rating scale (`RSM`), partial credit (`PCM`), and generalized many-facet Rasch (`GPCM` or `GMFRM`) models with `fit_mfrm()`. See [Choosing an Estimator](https://ryuya-dot-com.github.io/mfrmr/articles/choosing-an-estimator.html) for supported combinations. Use `fit_mfrm_drift()` for Markov rater drift and `fit_mfrm_testlet()` for one- or two-stage random testlets under RSM or PCM.
- **Assignment and contrasts**. Check graph connectivity and design rank with `check_mfrm_connectivity()`. Estimate signed rater or panel contrasts with `mfrm_contrasts()` and specify a practical tolerance in logits.
- **Rater diagnostics and reporting**. Inspect `FairM`, unrounded `Infit` and `Outfit`, local bias, pairwise contrasts, and differential facet functioning. `render_mfrm_report()` creates Markdown, HTML, or Word reports. `export_facets_tables()` writes FACETS-style Tables 7, 13, and 14 to an Excel workbook.
- **Generalizability and decision studies**. Estimate variance components for crossed and nested designs, distinguish fixed and random facets, and project G and Phi for alternative rating plans. Use `compute_information()` to examine precision along the latent scale.
- **Standard R interfaces**. Use S3 methods such as `coef()`, `vcov()`, `confint()`, `predict()`, `anova()`, `simulate()`, and `plot()`. Extract tables with `tidy()`, `glance()`, or `augment()`.

## Highlights in 0.4.4

- **Group comparisons**. Select two groups with `reference` and `focal`. The [worked DFF comparison](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-workflow.html#which-raters-entered-the-group-comparison) distinguishes ratings from people and shows who contributes to the Mantel–Haenszel test. Set `repeated = "withhold"` to withhold the family of tests when repeated ratings are detected.
- **Fixed and random facets**. Use `facet_roles` and `fixed_weights` to hold the rubric fixed while generalizing over raters. [Generalizability and Decision Studies](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-gtheory.html#which-parts-of-the-assessment-will-change) compares these choices on the same ratings.
- **Testlet design**. Run `check_mfrm_testlet_design()` to check replication within each person. [When Ratings on the Same Essay Move Together](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-rating-dependence.html) shows how shared rater impressions affect contrasts and individual decisions.

See the [Changelog](https://ryuya-dot-com.github.io/mfrmr/news/index.html) for the full list of additions and numerical safeguards.

## Citation

Run `citation("mfrmr")` in R for citation details. Methodological development benefited from input by Atsushi Mizumoto and Taichi Yamashita.
