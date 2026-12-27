# mfrmr <img src="man/figures/logo.png" align="right" height="104" alt="mfrmr package logo" />

**Would a different rater give the same performance a lower score?**
A rater's average can be low because they score strictly, because they saw
weaker performances, or both. `mfrmr` uses a many-facet Rasch model in R
to estimate rater severity, examinee ability and criterion difficulty together.

[Get started](https://ryuya-dot-com.github.io/mfrmr/articles/get-started.html) · [Visual gallery](https://ryuya-dot-com.github.io/mfrmr/articles/visual-gallery.html) · [Guides by task](https://ryuya-dot-com.github.io/mfrmr/articles/index.html)

## Install in R

```r
install.packages("mfrmr")
```

Run this once. The example below works with the CRAN release 0.3.2
and with the development version described here.

## Compare two raters

The example contains 282 ratings of 48 people by six raters. Each row
records one score on one of three criteria. The rubric allows scores
from 1 to 4. Use the limits of your rubric even if nobody received
the lowest or highest score.

```r
library(mfrmr)

ratings <- load_mfrmr_data("example_operational")
head(ratings)
wf <- mfrm_analysis(
  ratings,
  person = "Person", facets = c("Rater", "Criterion"), score = "Score",
  rating_min = 1, rating_max = 4
)

glance(wf)[c("connected", "converged", "inference_status")]
tidy(wf, "raters")[c("term", "estimate", "std.error")]
plot(wf, type = "wright")
```

**Check the status.** The `glance()` row should show `TRUE`, `TRUE` and
`"ready"`. The ratings form a connected design and the model passed
its overall numerical checks. If you see a different status, read
`summary(wf)` and check who rated which performances before comparing raters.

**Find R01 and R06 in the rater table.** Higher estimates mean stricter
scoring in this model. Subtract R01's estimate from R06's. The gap is
about **1.02 logits**. For comparable work on the same criterion, the
model predicts lower scores from R06. Logits are units on the model's
scale, so this difference does not mean a loss of one rubric point.

**Read the map.** Find the same two labels in the rater column. The
histogram shows how the 48 people are distributed on the same scale.
A difference in severity alone cannot tell you whether either rater
scores inconsistently.

<img src="man/figures/readme-wright.png" alt="Wright map of 48 people, six raters, three criteria and category steps. R06 is on the stricter side of R01. The colours in the person histogram show expected rubric scores under common scoring conditions." width="100%" />

## What would you like to do next?

| Question | Where to start |
| --- | --- |
| How should I arrange my own spreadsheet? | [Prepare a rating sheet and fit a model](https://ryuya-dot-com.github.io/mfrmr/articles/get-started.html) |
| How precise is a difference between raters? | [Estimate the difference directly](https://ryuya-dot-com.github.io/mfrmr/articles/get-started.html#compare-raters). Each `std.error` above refers to one rater. |
| Who passed and whose score needs review? | [Interpret a cutoff and the uncertainty around it](https://ryuya-dot-com.github.io/mfrmr/articles/cut-scores-and-rescoring.html) |
| Would another rater improve the assessment? | [Compare plans for ranking and pass decisions](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-gtheory.html) |
| Which model should I use? | [Choose an estimator for your question](https://ryuya-dot-com.github.io/mfrmr/articles/choosing-an-estimator.html) |

The guides cover several versions. Run `packageVersion("mfrmr")` to see
which one you have. The two estimates above can vary slightly across versions
because the assumptions about the group of examinees changed.

## In development for 0.4.20

**Updating from CRAN 0.3.2?** Keep your original ratings, script and
saved results. After installing this version, run `?mfrmr_migration` in R
to see which scores, intervals and pass rates to check before rerunning
your analysis. For a summary of changes, run `news(package = "mfrmr")`.

Use the Rasch model to compare specific raters or estimate ability.
Use a [generalizability study](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-gtheory.html)
to ask how stable the average rubric score would be with other raters.
If you need scores to agree in absolute terms, check the interval for
Phi too. With only two tasks, a high estimate can still be very uncertain.
A reliability coefficient alone cannot tell you how often a pass
decision would change.

**Did two raters score the same work?** In `check_mfrm_connectivity()`,
supply the response ID, the criteria and `double_scoring = TRUE`. Check
`double_scoring$overview` for shared responses. Use `score = NULL` to
check a schedule before scoring. With a scoring round ID you can also
distinguish a second reading by the same rater from a duplicate entry.

**What if a rater were stricter?** Use `simulate_mfrm_ratings()` with
known abilities, severities and scoring steps, or `simulate(fit)` with
an existing calibration. To compare staffing, workload and shared
assignments across several plans, use `mfrmplanr`.

## Other versions and citation

For a specific version, download its source from [GitHub Releases](https://github.com/Ryuya-dot-com/mfrmr/releases)
and use `remotes::install_local()` with the archive path.

<details>
<summary>Install the R-universe source build from main</summary>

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
