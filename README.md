# mfrmr <img src="man/figures/logo.png" align="right" height="110" alt="mfrmr logo" />

Two examiners can give the same essay different scores. With `mfrmr`, you can
estimate how strict each examiner was, compare students on a common scale,
and explore how much precision another examiner or rubric criterion would add.

## Development branch for benchmark scripts

This branch starts from the 0.4.0 release and retains its package version.
It adds fixed person or script abilities for ordinary RSM and PCM JML,
inference for specified facet contrasts, and leave-one-benchmark-out sensitivity.
It also includes hierarchical testlet MML, fixed-calibration scoring,
plan comparison, fitted response simulation and FACETS workbook export.
Use `summary(fit, facet_contrasts = weights, contrast_facet = "Rater")` for
ordinary or testlet fits. A result from `mfrm_contrasts()` supports `coef()`,
`vcov()` and `confint()`. Use `predict(bundle, newdata)` to score new ratings
with a saved calibration.

Install the branch to use these additions:

```r
remotes::install_github("Ryuya-dot-com/mfrmr@development/0.4.0-fixed-abilities",
                        upgrade = "never")
```

See `?fit_mfrm`, `?mfrm_contrasts`, and `?mfrm_anchor_sensitivity`.

## Install the tagged mfrmr 0.4.0 release

Install the GitHub release and its R dependencies in a fresh R session.

```r
install.packages("remotes")  # Run once
remotes::install_url(
  "https://github.com/Ryuya-dot-com/mfrmr/releases/download/v0.4.0/mfrmr_0.4.0.tar.gz",
  upgrade = "never"
)
```

The source package needs a C++ compiler. Use Xcode Command Line Tools on
macOS, [Rtools](https://cran.r-project.org/bin/windows/Rtools/) on Windows,
or `r-base-dev` on Debian/Ubuntu. To install the version available on CRAN,
run `install.packages("mfrmr")`. [CRAN package page](https://CRAN.R-project.org/package=mfrmr)

## Try it on a scored assessment

The example below uses simulated ratings on a four-point rubric. Prepare input
data in long format:

- **One row per observed rating.** Leave unrated combinations out of the table
  (or code missing scores as `NA`), rather than entering `0`.
- **Identifiers as character (or factor) and scores as numeric integers.**
  Factor score columns are rejected so category labels are never silently
  re-indexed.
- **Explicit rubric endpoints when extremes are unused.** Pass `rating_min` and
  `rating_max` if the lowest or highest rubric category never appeared in the
  sample.

```r
library(mfrmr)
ratings <- load_mfrmr_data("example_core")
head(ratings[c("Person", "Rater", "Criterion", "Score")], 3)

assessment <- mfrm_analysis(ratings, person = "Person",
                            facets = c("Rater", "Criterion"), score = "Score")
glance(assessment)[c("n_obs", "connected", "inference_status")]
tidy(assessment, "raters")[c("term", "estimate", "infit_mnsq")]
```

In this example, R04 has a higher severity estimate than R02. That means
R04 tended to give lower scores after accounting for who was scored and on
which criterion. Infit describes how closely each rater's scores
follow the model's expectations. If the inference status
is `review_required`, read `summary(assessment)$readiness` before interpreting
intervals.

## Explore your own assessment

| What do you want to learn? | Where to start |
| --- | --- |
| How do I score people and review unexpected ratings? | Run `vignette("mfrmr-workflow", package = "mfrmr")` for a worked analysis. |
| Would more raters or more criteria improve reliability? | Run `vignette("mfrmr-gtheory", package = "mfrmr")` to compare rating plans. |
| Which model fits my rubric? | Open `?fit_mfrm` for shared or criterion-specific category steps and for models where discrimination varies by facet. |

For an example of reviewing a rater's scores alongside the original ratings,
see the [assessment guide](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-assessment.html).

**Upgrading from 0.3.2?** RSM and PCM fits by marginal maximum likelihood now
estimate the mean and SD of examinee ability. To reproduce the earlier
population assumption, set `population_sd = 1` and omit `population_formula`.
Refit saved analyses from the original ratings to use the new calibration.
[Migration notes](https://ryuya-dot-com.github.io/mfrmr/news/index.html)

For a citation, run `citation("mfrmr")`. The package benefited from
methodological input from Atsushi Mizumoto and Taichi Yamashita.
