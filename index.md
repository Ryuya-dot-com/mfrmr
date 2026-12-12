# mfrmr

Two examiners can give the same essay different scores. With `mfrmr`,
you can estimate how strict each examiner was, compare students on a
common scale, and explore how much precision another examiner or rubric
criterion would add.

## Install mfrmr

For the [0.4.2
release](https://github.com/Ryuya-dot-com/mfrmr/releases/tag/v0.4.2),
download `mfrmr_0.4.2.tar.gz` and `SHA256SUMS`. In the download
directory, start a fresh R session and run

``` r

install.packages("remotes")  # Run once
remotes::install_local("mfrmr_0.4.2.tar.gz", upgrade = "never")
```

To follow the latest build from the author’s R-universe, use the
commands below. Building from source requires Xcode Command Line Tools
on macOS, [Rtools](https://cran.r-project.org/bin/windows/Rtools/) on
Windows, or `r-base-dev` on Debian/Ubuntu.

``` r

install.packages("remotes")  # Run once
source_pkg <- download.packages("mfrmr", destdir = tempdir(), type = "source",
                                repos = "https://ryuya-dot-com.r-universe.dev")
remotes::install_local(source_pkg[1, 2], upgrade = "never")
```

## Compare raters on a four-point rubric

``` r

library(mfrmr)
ratings <- load_mfrmr_data("example_core")
assessment <- mfrm_analysis(ratings, person = "Person",
                            facets = c("Rater", "Criterion"), score = "Score")
glance(assessment)[c("connected", "inference_status")]
tidy(assessment, "raters")[c("term", "estimate")]
```

R04 (+0.31 logits) was stricter than R02 (−0.31) after accounting for
the students and criteria each rater scored. If the status is
`review_required`, read `summary(assessment)$readiness` before
interpreting intervals.

For your own data, use one row per rating, character or factor IDs, and
numeric whole-number scores. Omit missing ratings or enter `NA`. If an
endpoint of the rubric was never used, supply `rating_min` and
`rating_max`.

## Analyze a test with no raters

For one response per person and item, use the item column as the only
facet. For example, fit a binary Rasch model by conditional maximum
likelihood.

``` r

library(mfrmr)
set.seed(42)
items <- paste0("I", 1:8)
responses <- expand.grid(Person = 1:400, Item = items, stringsAsFactors = FALSE)
theta <- rnorm(400)
difficulty <- seq(-1.4, 1.4, length.out = 8)
eta <- theta[responses$Person] - difficulty[match(responses$Item, items)]
responses$Score <- rbinom(nrow(responses), 1, plogis(eta))
rasch <- fit_mfrm(responses, "Person", "Item", "Score",
                  model = "RSM", method = "CML", rating_min = 0, rating_max = 1)
rasch$facets[, c("Level", "Estimate", "ModelSE")]
info <- compute_information(rasch, c(-3, 3), 61, by = "Item")
subset(info$level_information, Theta == 0)
plot(info, type = "level_information")
plot(info, type = "ccc")
```

For ordered scores, use `model = "RSM"` for common steps or
`model = "PCM", step_facet = "Item"` for item-specific steps. See
[`vignette("mfrmr-workflow", package = "mfrmr")`](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-workflow.md)
for working examples of the two-parameter logistic model (2PL) and
generalized partial credit model (GPCM) on a standard normal ability
scale. If multiple examiners score a response, keep the examiner IDs
when analyzing their ratings.

## Was a rater stricter on one criterion? (0.4.2)

Use ordinary JML to compare local bias estimates with a FACETS report.
Here the target is the rater and each criterion is a context.

``` r

library(mfrmr)
ratings <- load_mfrmr_data("example_bias")
fit <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score", method = "JML")
bias <- estimate_bias(fit, "Rater", "Criterion")
subset(bias$table, LevelA == "R04" & LevelB == "Accuracy",
       select = c(ActiveRows, ObsExpAvg, BiasSize, Lower95, Upper95, df, pValue, NTested, pAdj))
if (requireNamespace("openxlsx", quietly = TRUE)) {
  workbook <- export_facets_tables(fit, interaction_facets = c("Rater", "Criterion"))
  print(workbook)
}
```

R04 scored Accuracy 0.47 rubric points below expectation. With positive
values indicating greater severity, the local shift was +1.10 logits
(individual 95% t interval 0.41 to 1.79). Compare FACETS Table 13 Prob.
with the unadjusted p-value of 0.0031. Holm adjustment over 16 cells
gives 0.0489. Table 14 compares two criteria for the same rater and
adjusts those tests separately.

Match the target direction, anchors and category rules before comparing
reports. For an all-minimum or all-maximum cell, inspect the signed
adjustment and the attainable score range. The default correction is 0.3
weighted points. For the [FACETS
correction](https://www.winsteps.com/facetman64/xtremescore.htm), set
`endpoint_adjustment = "facets"` in
[`estimate_bias()`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md)
or
[`export_facets_tables()`](https://ryuya-dot-com.github.io/mfrmr/reference/export_facets_tables.md).
This uses half the smallest active weight in each cell. Check
`CrossedExpected` before interpreting the direction. Use
`mfrmr_output_guide(13)` for the column names and units.

## Can rounding change a Table 7 fit decision? (0.4.2)

With the same fit, inspect each Infit and Outfit mean square and ZSTD
separately. These example limits include their endpoints.

``` r

diag <- diagnose_mfrm(fit, mnsq_range = c(0.50, 1.50), zstd_limit = 2)
s <- summary(diag, include_person = TRUE, digits = 2)
subset(s$fit_screen, Facet == "Rater")
subset(s$fit_checks, RoundingChanged,
       select = c(Facet, Level, Statistic, Value, Rounded, Flagged, RoundedFlagged))
```

P048 has an Infit mean square of 0.4982. It falls below 0.50 but
displays as 0.50. Use the original value for screening. To compare a
printed report, match the rating rows, scoring and stopping rules first.
Supply its values to `summary(diag, reference = ref, digits = 2)` as
shown in `example(diagnose_mfrm)`. See `fit_summary` for counts by facet
and statistic. To save the comparison, use
`export_facets_tables(diag, reference = ref, digits = 2)`. Agreement
after rounding alone cannot explain why two calibrations differ.

## Does a decision depend on one shared script? (0.4.2)

Using the fit above, compare the severity of two raters. Choose the
tolerance in advance. The band here is illustrative.

``` r

w <- list(R04_minus_R02 = c(R04 = 1, R02 = -1))
x <- mfrm_contrasts(fit, w, "Rater", tolerance = .30, leave_one_out = "shared")
print(x)
checks <- summary(x, type = "influence")
subset(checks, !Comparable | DecisionChanged | LostDirectOverlap,
       select = c(OmittedPerson, Change, BaselineDecision, Decision, Status, LinkBasis))
```

Each refit removes **all ratings of one shared person**. For multiple
performances per person, use `leave_one_out = "response"` and supply
`response_id` to remove one performance at a time. A changed decision
identifies ratings to inspect. If a comparison fails, check whether the
remaining raters are linked before interpreting the change. Keep the
original analysis and document any follow-up.

## Would a person’s classification change without one rater? (0.4.2)

Freeze the calibration so both estimates use the same scale. Here the
example data serve as both pilot and scoring data. To score future
responses, pass a new cohort to
[`score_mfrm_bundle()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md).

``` r

ratings <- load_mfrmr_data("example_core")
pilot <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score", method = "MML")
bundle <- mfrm_calibration_bundle(pilot, "pilot-v1")
batch <- score_mfrm_bundle(bundle, ratings, leave_one_out = "Rater", cut_scores = 0)
batch$influence_summary
subset(batch$influence, !Comparable | DecisionChanged,
       select = c(Level, Person, BaselineEstimate, Estimate, Change, Status))
```

The illustrative pass point is zero logits. Both scores are WLEs. A
score at the cut enters the higher category. Check the unrounded values
before interpreting borderline decisions. With a test of individual
items, use `leave_one_out = "Item"`. A change identifies responses to
review.

## Did a rater become stricter? (0.4.2)

Run `example(mfrm_change_design)` to compare two teachers who each
scored four recordings before and after. A positive change means
stricter ratings at follow-up under the default facet direction.

Choose the tolerance before examining the results. The example uses
±0.30 logit. A 95% interval entirely within the band supports practical
equivalence. An interval entirely above or below prompts review in that
direction. Other cases stay on hold, with the reason shown. Each
interval covers one comparison without adjustment for multiple
comparisons. With your own data, keep absent raters on the planned
roster and supply your rater, recording and occasion column names.

To screen the planned list of individual changes, set
`p_adjust = "holm"` in
[`mfrm_change_estimates()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_change_design.md).
The adjusted p-values test zero change. The tolerance decision still
uses each pointwise interval.

## Did the grades agree with an independent reference? (0.4.2)

``` r

grades <- data.frame(tape = 1:4, judge = c("x","x","y","y"),
                     grade = c("B","C","A",NA))
key <- data.frame(tape = 1:4, expert = c("B","A","B","C"))
interrater_agreement(grades, unit = "tape", score = "grade", by = "judge",
                     categories = c("C","B","A"), reference = key,
                     reference_score = "expert")
```

Judge x matched once in two comparisons and scored the other performance
two steps below the reference. Judge y completed one of two planned
ratings. Check `Compared` before comparing rates. Positive
`MeanHarshness` means the ratings averaged lower than the reference, in
rubric steps.

## How precise are the discrimination estimates? (0.4.2)

For an unpenalized GMFRM JML fit, inspect `summary(fit)` and
`tidy(fit, "slopes")`. Model SEs now include uncertainty from estimating
abilities. Short panels can still yield intervals that miss the true
value more often than the nominal level suggests. Weak scale
identification alone leaves the limits visible with a warning. When
joint information is singular or the optimizer fails to converge, the
numerical values remain available for diagnosis and the table explains
why interval limits are missing.

## Guides

| Question | Guide |
|----|----|
| How do I score students or investigate an unexpected rating? | [Assessment walkthrough](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-assessment.html) or [`vignette("mfrmr-workflow")`](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-workflow.md) |
| Would adding raters or criteria improve reliability? | [`vignette("mfrmr-gtheory")`](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-gtheory.md) |
| Which model fits my rubric? | [`?fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md) |
| How do I score new students when several ratings share a performance? | [`?fit_mfrm_testlet`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md) |

**Reproducing an older analysis?** Check the [migration
notes](https://ryuya-dot-com.github.io/mfrmr/news/index.html) for
changes to population assumptions and panel comparisons. For the tagged
0.4.1 build, download the [December 8 source
archive](https://github.com/Ryuya-dot-com/mfrmr/releases/tag/v0.4.1) and
run `remotes::install_local("mfrmr_0.4.1.tar.gz", upgrade = "never")`.

For a citation, run `citation("mfrmr")`. The package benefited from
methodological input from Atsushi Mizumoto and Taichi Yamashita.
