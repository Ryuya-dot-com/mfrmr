# mfrmr

Two examiners can give the same essay different scores. With `mfrmr`,
you can estimate how strict each examiner was, compare students on a
common scale, and explore how much precision another examiner or rubric
criterion would add.

## Install mfrmr

The 0.4.1 build on the author’s R-universe tracks `main`. Use this build
for known person or script abilities under ordinary RSM or PCM JML.
Install it in a fresh R session and check that the benchmark sensitivity
function is available.

``` r

install.packages("remotes")  # Run once
remotes::install_url(
  "https://ryuya-dot-com.r-universe.dev/src/contrib/mfrmr_0.4.1.tar.gz",
  upgrade = "never"
)
stopifnot("mfrm_anchor_sensitivity" %in% getNamespaceExports("mfrmr"))
```

To reproduce the December 8 tagged release, download its source archive
from [GitHub
Releases](https://github.com/Ryuya-dot-com/mfrmr/releases/tag/v0.4.1).
With that archive in the working directory, run the following in a fresh
R session.

``` r

remotes::install_local("mfrmr_0.4.1.tar.gz", upgrade = "never")
```

The source package needs a C++ compiler. Use Xcode Command Line Tools on
macOS, [Rtools](https://cran.r-project.org/bin/windows/Rtools/) on
Windows, or `r-base-dev` on Debian/Ubuntu. To install the version
available on CRAN, run `install.packages("mfrmr")`. [CRAN package
page](https://CRAN.R-project.org/package=mfrmr)

## Try it on a scored assessment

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
| Several criterion scores come from the same performance. How should I score a new person? | Open [`?fit_mfrm_testlet`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md) for shared performance effects, conditional intervals and prediction of a held-out block of ratings. |

For an example of reviewing a rater’s scores alongside the original
ratings, see the [assessment
guide](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-assessment.html).

**Upgrading from 0.3.2?** RSM and PCM fits by marginal maximum
likelihood now estimate the mean and SD of examinee ability. To
reproduce the earlier population assumption, set `population_sd = 1` and
omit `population_formula`. Refit saved analyses from the original
ratings to use the new calibration. [Migration
notes](https://ryuya-dot-com.github.io/mfrmr/news/index.html)

**Upgrading from 0.4.0?** For an ordinary JML fit, inspect the status of
each requested rater or panel contrast. Some sparsely linked panels have
no finite severity difference.
[`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
reports the reason and the overlap for each comparison. To score a
second cohort on an existing calibration, see
[`?mfrm_calibration_bundle`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md).
To compare the precision and workload of two rating plans, see
[`?mfrm_plan_comparison`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_plan_comparison.md).

For a citation, run `citation("mfrmr")`. The package benefited from
methodological input from Atsushi Mizumoto and Taichi Yamashita.
