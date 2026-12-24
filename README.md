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

Fit a rating scale model to 282 ratings of 48 examinees on three criteria.
This example specifies joint maximum likelihood (`method = "JML"`) for
FACETS-aligned calibration. Omitting `method` uses the package default,
marginal maximum likelihood (`method = "MML"`), which estimates a latent
population distribution.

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

<img src="man/figures/readme-wright.png" alt="Wright map comparing the locations of 48 examinees, six raters, three criteria and category steps. Higher rater locations indicate stricter scoring." width="100%" />

## Choose your next step

- **Select a model.** [Compare estimators](https://ryuya-dot-com.github.io/mfrmr/articles/choosing-an-estimator.html) for calibration, population estimates or comparisons with FACETS.
- **Compare raters.** Examine the assignments with `check_mfrm_connectivity()`. For planned comparisons, `mfrm_contrasts()` is available in the [0.4.5 release](https://github.com/Ryuya-dot-com/mfrmr/releases/tag/v0.4.5) and later.
- **Plan or report an assessment.** [Browse the guides](https://ryuya-dot-com.github.io/mfrmr/articles/index.html) for generalizability studies, decision studies and reports.

## In development for 0.4.8

The following changes are unreleased.

- **Returning to a study?** Coming from CRAN `0.3.2`? Start with `?mfrmr_migration`, which separates settings you can reproduce via explicit arguments from intentional bug and inference fixes. JML now defaults to `xtreme = 0`, and `tidy()` now defaults to `ModelSE` for both `std.error` and confidence intervals (`use_real_se = TRUE` or `se_type = "real"` selects `RealSE`). See `?mfrmr_messages` for withheld results.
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
