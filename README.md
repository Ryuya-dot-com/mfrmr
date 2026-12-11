# mfrmr <img src="man/figures/logo.png" align="right" height="110" alt="mfrmr logo" />

Two examiners can give the same essay different scores. With `mfrmr`, you can
estimate how strict each examiner was, compare students on a common scale,
and explore how much precision another examiner or rubric criterion would add.

## Install mfrmr

In a fresh R session, install 0.4.1 from the author's R-universe.
Building from source requires Xcode Command Line Tools on macOS,
[Rtools](https://cran.r-project.org/bin/windows/Rtools/) on Windows, or
`r-base-dev` on Debian/Ubuntu.

```r
install.packages("remotes")  # Run once
remotes::install_url("https://ryuya-dot-com.r-universe.dev/src/contrib/mfrmr_0.4.1.tar.gz",
                     upgrade = "never")
```

## Compare raters on a four-point rubric

```r
library(mfrmr)
ratings <- load_mfrmr_data("example_core")
assessment <- mfrm_analysis(ratings, person = "Person",
                            facets = c("Rater", "Criterion"), score = "Score")
glance(assessment)[c("connected", "inference_status")]
tidy(assessment, "raters")[c("term", "estimate")]
```

R04 (+0.31 logits) was stricter than R02 (−0.31) after accounting for the
students and criteria each rater scored. If the status is `review_required`,
read `summary(assessment)$readiness` before interpreting intervals.

For your own data, use one row per rating, character or factor IDs, and
numeric whole-number scores. Omit missing ratings or enter `NA`. If an
endpoint of the rubric was never used, supply `rating_min` and `rating_max`.

## Guides

| Question | Guide |
| --- | --- |
| How do I score students or investigate an unexpected rating? | [Assessment walkthrough](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-assessment.html) or `vignette("mfrmr-workflow")` |
| Would adding raters or criteria improve reliability? | `vignette("mfrmr-gtheory")` |
| Which model fits my rubric? | `?fit_mfrm` |
| How do I score new students when several ratings share a performance? | `?fit_mfrm_testlet` |

**Which 0.4.1 build did I use?** The December 11 R-universe build supports
known person or script abilities in ordinary joint maximum likelihood (JML) fits.
To check your installation, run `"mfrm_anchor_sensitivity" %in% getNamespaceExports("mfrmr")`.
To reproduce the [December 8 tagged release](https://github.com/Ryuya-dot-com/mfrmr/releases/tag/v0.4.1),
download its source archive and run `remotes::install_local("mfrmr_0.4.1.tar.gz", upgrade = "never")`.
For earlier analyses, see the [migration notes](https://ryuya-dot-com.github.io/mfrmr/news/index.html).

For a citation, run `citation("mfrmr")`. The package benefited from
methodological input from Atsushi Mizumoto and Taichi Yamashita.
