# mfrmr <img src="man/figures/logo.png" align="right" height="104" alt="mfrmr package hex logo" />

[Get Started](https://ryuya-dot-com.github.io/mfrmr/articles/get-started.html) · [Models & Estimators](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.html) · [Guides](https://ryuya-dot-com.github.io/mfrmr/articles/index.html) · [Gallery](https://ryuya-dot-com.github.io/mfrmr/articles/visual-gallery.html) · [Reference](https://ryuya-dot-com.github.io/mfrmr/reference/index.html) · [Changelog](https://ryuya-dot-com.github.io/mfrmr/news/index.html)

`mfrmr` is an R package for many-facet Rasch measurement, rater diagnostics, and generalizability analysis of performance assessments.

- **Measurement models and C++ estimators**: Rating Scale (`RSM`), Partial Credit (`PCM`), Generalized Many-Facet Rasch (`GPCM` / `GMFRM`), dynamic Markov rater-drift, and hierarchical random-testlet models via Marginal (`MML`), Conditional (`CML`), Joint (`JML`), and Jeffreys-penalized (`JML_jeffreys`) maximum likelihood.
- **Assignment and contrast identification**: Person- and response-level connectivity graphs, anchor-aware design-matrix rank checks, and signed rater or panel contrasts (`mfrm_contrasts()`) with practical tolerance decisions.
- **Rater diagnostics and FACETS alignment**: Reference-standardized `FairM` scores, unrounded `Infit` / `Outfit` screening, `RajuSA-Welch` local and pairwise bias (`FACETS` Tables 7, 13, and 14), differential facet functioning (`analyze_dff()`), and Markdown/HTML/Word/Excel reporting.
- **Generalizability and decision planning**: Crossed, nested, and multivariate composite `G-Study` (`urGENOVA` Henderson Method 1) variance components, `D-Study` `G` and `Phi` projections, and conditional Fisher test information.
- **Standard R interfaces**: `S3` methods (`coef()`, `vcov()`, `confint()`, `predict()`, `anova()`, `simulate()`, `plot()`), `tidy()` / `glance()` / `augment()` extractors, and color-vision-safe `ggplot2` graphics.

## Installation

Install from [R-universe](https://ryuya-dot-com.r-universe.dev/mfrmr) (building from source requires [Rtools](https://cran.r-project.org/bin/windows/Rtools/) on Windows, Xcode Command Line Tools on macOS, or `r-base-dev` on Debian/Ubuntu):

```r
install.packages("remotes")
src <- download.packages("mfrmr", destdir = tempdir(), type = "source",
                         repos = "https://ryuya-dot-com.r-universe.dev")
remotes::install_local(src[1, 2], upgrade = "never")
```

To install a specific tagged release ([v0.4.3](https://github.com/Ryuya-dot-com/mfrmr/releases/tag/v0.4.3), [v0.4.2](https://github.com/Ryuya-dot-com/mfrmr/releases/tag/v0.4.2), or [v0.4.1](https://github.com/Ryuya-dot-com/mfrmr/releases/tag/v0.4.1)), download the release archive and run `remotes::install_local("mfrmr_0.4.3.tar.gz", upgrade = "never")`.

## Example

```r
library(mfrmr)

ratings <- load_mfrmr_data("example_operational")
wf <- mfrm_analysis(ratings, person = "Person",
                    facets = c("Rater", "Criterion"), score = "Score")

glance(wf)[c("n_obs", "n_person", "connected", "converged", "inference_status")]
tidy(wf, "raters")[c("term", "estimate", "std.error", "fair_m", "infit_mnsq")]
plot(wf, type = "wright")
```

<img src="man/figures/readme-wright.png" alt="Wright map placing 48 examinees, six raters, three rubric criteria, shared step offsets, and the Fair Average expected score scale on a common logit axis." width="100%" />

## In development for 0.4.4

When there are more than two groups, choose one pair with `reference`
and `focal` in `analyze_dff()`, or `dff_reference` and `dff_focal` in
the workflow. Adjustment covers that pair only.
For a group comparison, set `dff_min_obs = 10L` in the workflow to match
the per-group rating threshold of `analyze_dff()`. The workflow default
remains two. Inspect `summary(wf)$dff_screening` for each rater's status
and membership in the multiplicity adjustment. See the
[worked comparison](vignettes/mfrmr-workflow.Rmd#which-raters-entered-the-group-comparison).

For MH screening, read `summary(wf)$dff_mh_persons` across each row.
`Persons` counts the people rated in that group, `MatchedPersons` those
with the same rating plan and total as someone in the other group, and
`UsablePersons` those whose matched stratum has varying scores at the
level. For a direct analysis, use `summary(x)$mh_persons`. Rerun earlier
MH screens with the original ratings to obtain these counts.

For a complete crossed G-study, use
`facet_roles = c(Rater = "random", Criterion = "fixed")` to generalize
over raters while retaining the same rubric. The
[planning guide](vignettes/mfrmr-gtheory.Rmd#which-parts-of-the-assessment-will-change)
shows how to specify weights and compare designs.

Use `plot(wf, type = "facet_precision")` after measurement and G-study
steps to view score variances alongside individual facet locations and
their intervals. [Compare the same ratings under a testlet model](vignettes/mfrmr-gtheory.Rmd#which-variation-is-shared).
Its within-person block variance describes dependence among ratings.

Before fitting a testlet model, use `check_mfrm_testlet_design()` to see
which ratings share a random effect within each person. The
[task and rater example](vignettes/mfrmr-gtheory.Rmd#which-ratings-share-a-testlet)
shows how the two single-stage groupings can pass the replication check
while their two-stage hierarchy fails.

The [essay scoring example](vignettes/mfrmr-rating-dependence.Rmd)
shows how a shared rater impression can affect a panel comparison and
individual cut-score decisions differently. After installation, run
`vignette("mfrmr-rating-dependence", package = "mfrmr")` for the worked analysis.

## Documentation and citation

- **[Get Started](https://ryuya-dot-com.github.io/mfrmr/articles/get-started.html)** and **[Models, Estimators, and Standard Errors](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.html)**: Data layout, `RSM` / `PCM` / `GMFRM` equations, `MML` / `CML` / `JML` / `JML_jeffreys` likelihoods, `FairM`, and standard error formulas.
- **[Applied Guides](https://ryuya-dot-com.github.io/mfrmr/articles/index.html)**: [Applied Workflows: Contrasts, Testlets, and Bundles](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-workflow.html), [Rater Diagnostics and FACETS Alignment](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-assessment.html), and [Generalizability and Decision Studies](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-gtheory.html).
- **[Visualization Gallery](https://ryuya-dot-com.github.io/mfrmr/articles/visual-gallery.html)** and **[Function Reference](https://ryuya-dot-com.github.io/mfrmr/reference/index.html)**.

Run `citation("mfrmr")` in R for citation details. Methodological development benefited from input by Atsushi Mizumoto and Taichi Yamashita.
