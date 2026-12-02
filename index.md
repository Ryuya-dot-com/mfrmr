# mfrmr

Two examiners can give the same essay different scores. With `mfrmr`,
you can estimate how strict each examiner was, compare students on a
common scale, and explore how much precision another examiner or rubric
criterion would add.

## Try it on a scored assessment

Install the CRAN release in R.

``` r

install.packages("mfrmr")
```

Building `mfrmr` from source (for example, from GitHub or before binary
packages are available for your R version) requires a C++ compiler:
install **Xcode Command Line Tools** (`xcode-select --install` in
Terminal) on macOS,
**[Rtools](https://cran.r-project.org/bin/windows/Rtools/)** on Windows,
or `r-base-dev` on Debian/Ubuntu.

The example below uses simulated ratings on a four-point rubric. Prepare
input data in long format:

- **One row per observed rating.** Leave unrated combinations out of the
  table (or code missing scores as `NA`), rather than entering `0`.
- **Identifiers as character (or factor) and scores as numeric
  integers.** Factor score columns are rejected so category labels are
  never silently re-indexed.
- **Explicit rubric endpoints when extremes are unused.** Pass
  `rating_min` and `rating_max` if the lowest or highest rubric category
  never appeared in the sample.

``` r

library(mfrmr)
ratings <- load_mfrmr_data("example_core")
head(ratings[c("Person", "Rater", "Criterion", "Score")], 3)

assessment <- mfrm_analysis(ratings, person = "Person",
                            facets = c("Rater", "Criterion"), score = "Score")
glance(assessment)[c("n_obs", "connected", "inference_status")]
tidy(assessment, "raters")[c("term", "estimate", "infit_mnsq")]
```

In this example, R04 has a higher severity estimate than R02. That means
R04 tended to give lower scores after accounting for who was scored and
on which criterion. Infit describes how closely each rater’s scores
follow the model’s expectations. If the inference status is
`review_required`, read `summary(assessment)$readiness` before
interpreting intervals.

## Explore your own assessment

| What do you want to learn? | Where to start |
|----|----|
| How do I score people and review unexpected ratings? | Run [`vignette("mfrmr-workflow", package = "mfrmr")`](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-workflow.md) for a worked analysis. |
| Would more raters or more criteria improve reliability? | Run [`vignette("mfrmr-gtheory", package = "mfrmr")`](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-gtheory.md) to compare rating plans. |
| Which model fits my rubric? | Open [`?fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md) for shared or criterion-specific category steps and for models where discrimination varies by facet. |

**Upgrading from earlier versions?** This source tree contains the
unreleased 0.4.0:

- **Population default:** Ordinary RSM and PCM fits by MML now estimate
  the mean and SD of examinee ability. Pass `population_sd = 1` (without
  `population_formula`) to reproduce the fixed `N(0, 1)` calibration
  used in 0.3.2 and `TAM`.
- **Extracting measures and tables:** `as.data.frame(fit)` returns
  non-person facets by default; use
  `as.data.frame(fit, component = "person")`, `tidy(fit, "persons")`, or
  `fit$person` for examinees, and
  [`format_mfrm_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/format_mfrm_table.md)
  to format calibration, latent-regression, diagnostic, bias, DFF, or
  G/D-Study tables.
- **Saved objects and older tutorials:** Refit pre-0.4.0 saved `.rds`
  objects from the original rating data with
  [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).
  Replace retired tutorial helpers `as_ggplot(x)` with `plot(x)` and
  `mfrm_report(wf)` with `render_mfrm_report(wf)`. See the [release
  notes](https://ryuya-dot-com.github.io/mfrmr/NEWS.md) for details.

For a citation, run `citation("mfrmr")`. The package benefited from
methodological input from Atsushi Mizumoto and Taichi Yamashita.
