# mfrmr

[GitHub](https://github.com/Ryuya-dot-com/mfrmr) ·
[Documentation](https://ryuya-dot-com.github.io/mfrmr/) · [Guide
index](https://ryuya-dot-com.github.io/mfrmr/articles/index.html)

How much of a score difference reflects the performance, and how much
reflects the raters or the rubric? `mfrmr` fits many-facet measurement
models in R. It places examinees, raters, criteria, and category steps
on a common logit scale and helps you plan how many ratings to collect.

## Installation

For the stable version on CRAN, run `install.packages("mfrmr")`. For the
latest source release on R-universe, run the following in R.

``` r

install.packages("remotes")
src <- download.packages("mfrmr", destdir = tempdir(), type = "source",
                         repos = "https://ryuya-dot-com.r-universe.dev")
remotes::install_local(src[1, 2], upgrade = "never")
```

Building from source requires Rtools on Windows, Xcode Command Line
Tools on macOS, or a development toolchain such as `r-base-dev` on
Debian or Ubuntu. For a specific version, download its source archive
from GitHub Releases and pass the file path to
`remotes::install_local()`. Check `packageVersion("mfrmr")` before using
features from a newer release.

## Quick start

The example contains ratings of 48 examinees by six raters on three
criteria. Fit a rating scale model (RSM) by joint maximum likelihood
(JML).

``` r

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

First check that the rating design is connected and the fit converged.
The rater table shows severity estimates, standard errors, Fair Average
scores, and Infit. The Wright map shows where raters and criteria fall
relative to the examinees.

![Wright map placing 48 examinees, six raters, three rubric criteria,
shared step offsets, and the Fair Average expected score scale on a
common logit axis.](reference/figures/readme-wright.png)

For comparisons with FACETS, use JML and match the rating rows, category
bounds, anchors, scale direction, and treatment of extreme scores. The
default `method = "MML"` supports population estimation and latent
regression. Use `method = "CML"` for rating scale or partial credit
calibration conditional on person totals.

## What you can do

- **Fit a measurement model.** Use
  [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  for rating scale, partial credit, or generalized many-facet Rasch
  models. Use
  [`fit_mfrm_drift()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_drift.md)
  for rater drift and
  [`fit_mfrm_testlet()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
  for dependence within performances.
- **Compare raters.** Check connectivity and rank with
  [`check_mfrm_connectivity()`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.md),
  estimate contrasts with
  [`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md),
  and examine differential facet functioning with
  [`analyze_dff()`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md).
- **Plan an assessment.** Use generalizability and decision studies to
  compare designs with different numbers of raters or tasks. Examine
  precision along the ability scale with
  [`compute_information()`](https://ryuya-dot-com.github.io/mfrmr/reference/compute_information.md).
- **Report results.** Extract tables with
  [`tidy()`](https://ryuya-dot-com.github.io/mfrmr/reference/tidy.md),
  [`glance()`](https://ryuya-dot-com.github.io/mfrmr/reference/glance.md),
  and
  [`augment()`](https://ryuya-dot-com.github.io/mfrmr/reference/augment.md).
  Use
  [`render_mfrm_report()`](https://ryuya-dot-com.github.io/mfrmr/reference/render_mfrm_report.md)
  for Markdown, HTML, or Word reports and
  [`export_facets_tables()`](https://ryuya-dot-com.github.io/mfrmr/reference/export_facets_tables.md)
  for FACETS-style Excel tables.

## Highlights in 0.4.5

- **Compare category use across raters and criteria.** With MML for PCM
  or GMFRM, use `step_formula = ~ Rater + Criterion` for additive steps
  or `step_formula = ~ Rater:Criterion` for separate steps in each
  observed pair. Specify locations independently.
- **Check the precision of each threshold.**
  [`mfrm_step_thresholds()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_step_thresholds.md)
  shows where adjacent categories are equally probable. Inspect the
  interval width, discrimination and category counts, especially when
  few people contribute to a rating.
- **Review limits on inference.** Check whether the model converged,
  whether the numerical checks passed and why an estimate or interval
  was withheld before comparing raters.

[Compare the two step models using writing
ratings](https://ryuya-dot-com.github.io/mfrmr/articles/two-facet-steps.html).

## Citation

Run `citation("mfrmr")` in R for citation details. Methodological
development benefited from input by Atsushi Mizumoto and Taichi
Yamashita.
