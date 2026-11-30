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

The example below uses simulated ratings on a four-point rubric. Each
row records one person’s score from one rater on one criterion.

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

**Upgrading from 0.3.2?** This source tree contains the unreleased
0.4.0. The default calibration now estimates the mean and spread of the
examinee population for the usual rating scale and partial credit models
fitted by marginal maximum likelihood. See the [release
notes](https://ryuya-dot-com.github.io/mfrmr/NEWS.md) before refitting
an earlier analysis.

For a citation, run `citation("mfrmr")`. The package benefited from
methodological input from Atsushi Mizumoto and Taichi Yamashita.
