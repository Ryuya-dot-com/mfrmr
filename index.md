# mfrmr

[Get
Started](https://ryuya-dot-com.github.io/mfrmr/articles/get-started.html)
· [Models &
Estimators](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.html)
· [Guides](https://ryuya-dot-com.github.io/mfrmr/articles/index.html) ·
[Gallery](https://ryuya-dot-com.github.io/mfrmr/articles/visual-gallery.html)
·
[Reference](https://ryuya-dot-com.github.io/mfrmr/reference/index.html)
· [Changelog](https://ryuya-dot-com.github.io/mfrmr/news/index.html)

`mfrmr` is an R package for many-facet Rasch measurement, rater
diagnostics, and generalizability analysis of performance assessments.

- **Measurement models and C++ estimators**: Rating Scale (`RSM`),
  Partial Credit (`PCM`), Generalized Many-Facet Rasch (`GPCM` /
  `GMFRM`), dynamic Markov rater-drift, and hierarchical random-testlet
  models via Marginal (`MML`), Conditional (`CML`), Joint (`JML`), and
  Jeffreys-penalized (`JML_jeffreys`) maximum likelihood.
- **Assignment and contrast identification**: Person- and response-level
  connectivity graphs, anchor-aware design-matrix rank checks, and
  signed rater or panel contrasts
  ([`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md))
  with practical tolerance decisions.
- **Rater diagnostics and FACETS alignment**: Reference-standardized
  `FairM` scores, unrounded `Infit` / `Outfit` screening, `RajuSA-Welch`
  local and pairwise bias (`FACETS` Tables 7, 13, and 14), differential
  facet functioning
  ([`analyze_dff()`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md)),
  and Markdown/HTML/Word/Excel reporting.
- **Generalizability and decision planning**: Crossed, nested, and
  multivariate composite `G-Study` (`urGENOVA` Henderson Method 1)
  variance components, `D-Study` `G` and `Phi` projections, and
  conditional Fisher test information.
- **Standard R interfaces**: `S3` methods
  ([`coef()`](https://rdrr.io/r/stats/coef.html),
  [`vcov()`](https://rdrr.io/r/stats/vcov.html),
  [`confint()`](https://rdrr.io/r/stats/confint.html),
  [`predict()`](https://rdrr.io/r/stats/predict.html),
  [`anova()`](https://rdrr.io/r/stats/anova.html),
  [`simulate()`](https://rdrr.io/r/stats/simulate.html),
  [`plot()`](https://rdrr.io/r/graphics/plot.default.html)),
  [`tidy()`](https://ryuya-dot-com.github.io/mfrmr/reference/tidy.md) /
  [`glance()`](https://ryuya-dot-com.github.io/mfrmr/reference/glance.md)
  /
  [`augment()`](https://ryuya-dot-com.github.io/mfrmr/reference/augment.md)
  extractors, and color-vision-safe `ggplot2` graphics.

## Installation

Install from [R-universe](https://ryuya-dot-com.r-universe.dev/mfrmr)
(building from source requires
[Rtools](https://cran.r-project.org/bin/windows/Rtools/) on Windows,
Xcode Command Line Tools on macOS, or `r-base-dev` on Debian/Ubuntu):

``` r

install.packages("remotes")
src <- download.packages("mfrmr", destdir = tempdir(), type = "source",
                         repos = "https://ryuya-dot-com.r-universe.dev")
remotes::install_local(src[1, 2], upgrade = "never")
```

To install a specific tagged release
([v0.4.3](https://github.com/Ryuya-dot-com/mfrmr/releases/tag/v0.4.3),
[v0.4.2](https://github.com/Ryuya-dot-com/mfrmr/releases/tag/v0.4.2), or
[v0.4.1](https://github.com/Ryuya-dot-com/mfrmr/releases/tag/v0.4.1)),
download the release archive and run
`remotes::install_local("mfrmr_0.4.3.tar.gz", upgrade = "never")`.

## Example

``` r

library(mfrmr)

ratings <- load_mfrmr_data("example_operational")
wf <- mfrm_analysis(ratings, person = "Person",
                    facets = c("Rater", "Criterion"), score = "Score")

glance(wf)[c("n_obs", "n_person", "connected", "converged", "inference_status")]
tidy(wf, "raters")[c("term", "estimate", "std.error", "fair_m", "infit_mnsq")]
plot(wf, type = "wright")
```

![Wright map placing 48 examinees, six raters, three rubric criteria,
shared step offsets, and the Fair Average expected score scale on a
common logit axis.](reference/figures/readme-wright.png)

## Documentation and citation

- **[Get
  Started](https://ryuya-dot-com.github.io/mfrmr/articles/get-started.html)**
  and **[Models, Estimators, and Standard
  Errors](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.html)**:
  Data layout, `RSM` / `PCM` / `GMFRM` equations, `MML` / `CML` / `JML`
  / `JML_jeffreys` likelihoods, `FairM`, and standard error formulas.
- **[Applied
  Guides](https://ryuya-dot-com.github.io/mfrmr/articles/index.html)**:
  [Applied Workflows: Contrasts, Testlets, and
  Bundles](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-workflow.html),
  [Rater Diagnostics and FACETS
  Alignment](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-assessment.html),
  and [Generalizability and Decision
  Studies](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-gtheory.html).
- **[Visualization
  Gallery](https://ryuya-dot-com.github.io/mfrmr/articles/visual-gallery.html)**
  and **[Function
  Reference](https://ryuya-dot-com.github.io/mfrmr/reference/index.html)**.

Run `citation("mfrmr")` in R for citation details. Methodological
development benefited from input by Atsushi Mizumoto and Taichi
Yamashita.
