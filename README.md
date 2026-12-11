# mfrmr <img src="man/figures/logo.png" align="right" height="110" alt="mfrmr logo" />

Two examiners can give the same essay different scores. With `mfrmr`, you can
estimate how strict each examiner was, compare students on a common scale,
and explore how much precision another examiner or rubric criterion would add.

## Install mfrmr

The author's R-universe builds mfrmr from the GitHub main branch. To install
that build and its dependencies in a fresh R session, use the source URL
for the version currently listed there.

```r
install.packages("remotes")  # Run once
repo <- "https://ryuya-dot-com.r-universe.dev"
version <- available.packages(contriburl = contrib.url(repo, type = "source"))["mfrmr", "Version"]
remotes::install_url(sprintf("%s/src/contrib/mfrmr_%s.tar.gz", repo, version),
                     upgrade = "never")
```

To reproduce the December 8 tagged release, download its source archive from
[GitHub Releases](https://github.com/Ryuya-dot-com/mfrmr/releases/tag/v0.4.1).
With that archive in the working directory, run the following in a fresh R session.

```r
remotes::install_local("mfrmr_0.4.1.tar.gz", upgrade = "never")
```

The source package needs a C++ compiler. Use Xcode Command Line Tools on
macOS, [Rtools](https://cran.r-project.org/bin/windows/Rtools/) on Windows,
or `r-base-dev` on Debian/Ubuntu.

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

## Did a rater become stricter between occasions?

Use one row per planned rating for a single criterion. Keep the original roster
when a rater misses a session. An unavailable grade can be recorded as `NA`.
In mfrmr 0.4.2, column names and the order of the two occasions are explicit.

```r
design <- mfrm_change_design(ratings, target = "TeacherID", reference = "RecordingID",
                             occasion = "Visit", occasions = c("Before", "After"))
fit <- fit_mfrm(design$data, "ChangeReference", "ChangeTarget", "Score",
                method = "JML", model = "RSM", rating_min = 0, rating_max = 2,
                control = list(jml_penalty = "none", xtreme = 0))
mfrm_change_estimates(fit, design, level = .95, tolerance = .30)
```

With the default facet direction, a positive change means stricter ratings at
follow-up. Choose the tolerance before inspecting the results. The example
uses ±0.30 logit. A 95% interval wholly inside that band supports practical
equivalence. An interval wholly above or below it prompts review in that
direction. The table explains which comparisons remain undecided. These
intervals apply to individual comparisons and are unadjusted for multiplicity.

## Explore your own assessment

| What do you want to learn? | Where to start |
| --- | --- |
| How do I score people and review unexpected ratings? | Run `vignette("mfrmr-workflow", package = "mfrmr")` for a worked analysis. |
| Would more raters or more criteria improve reliability? | Run `vignette("mfrmr-gtheory", package = "mfrmr")` to compare rating plans. |
| Which model fits my rubric? | Open `?fit_mfrm` for shared or criterion-specific category steps and for models where discrimination varies by facet. |
| Several criterion scores come from the same performance. How should I score a new person? | Open `?fit_mfrm_testlet` for shared performance effects, conditional intervals and prediction of a held-out block of ratings. |

For an example of reviewing a rater's scores alongside the original ratings,
see the [assessment guide](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-assessment.html).

**Upgrading from 0.3.2?** RSM and PCM fits by marginal maximum likelihood now
estimate the mean and SD of examinee ability. To reproduce the earlier
population assumption, set `population_sd = 1` and omit `population_formula`.
Refit saved analyses from the original ratings to use the new calibration.
[Migration notes](https://ryuya-dot-com.github.io/mfrmr/news/index.html)

**Upgrading from 0.4.0?** For an ordinary JML fit, inspect the status of each
requested rater or panel contrast. Some sparsely linked panels have no finite
severity difference. `mfrm_contrasts()` reports the reason and the overlap for
each comparison. To score a second cohort on an existing calibration, see
`?mfrm_calibration_bundle`. To compare the precision and workload of two
rating plans, see `?mfrm_plan_comparison`.

For a citation, run `citation("mfrmr")`. The package benefited from
methodological input from Atsushi Mizumoto and Taichi Yamashita.
