# mfrmr <img src="man/figures/logo.png" align="right" height="104" alt="mfrmr package logo" />

**Would a different rater give the same performance a lower score?**
A rater's average can be low because they score strictly, because they saw
weaker performances, or both. `mfrmr` uses a many-facet Rasch model in R
to estimate rater severity, examinee ability and criterion difficulty together.

[Get started on the published site](https://ryuya-dot-com.github.io/mfrmr/articles/get-started.html) · [Visual gallery](https://ryuya-dot-com.github.io/mfrmr/articles/visual-gallery.html) · [Guides by task](https://ryuya-dot-com.github.io/mfrmr/articles/index.html)

Check `packageVersion("mfrmr")` and open `vignette("mfrmr-get-started", package = "mfrmr")`
for the guide bundled with your installation. The published site can describe
an earlier version. Match the estimator as well as the data when comparing
examples. The current introductory guide uses MML. The 0.4.5 web guide used JML.

Before interpreting a rater difference, check how work was assigned,
whether the first score triggered a second reading, and whether ratings
on different criteria share a common judgment. These affect the
population model, the conditional likelihood and the uncertainty of the
comparison, respectively.

Check `summary(fit)$panel_size` before interpreting a narrow interval.
It shows how many people received each number of ratings. If most have
only two ratings, adding people alone can leave substantial JML bias.
Compare estimates on the same ratings under supported methods and
review the assumptions. See the paired example in `?fit_mfrm`.

For a GMFRM analysis, use `tidy(fit, "slopes")` to see how the scale
was set. Compare `relative_slope` within a single facet. The ratio describes
how steeply ratings change with ability. It does not grade rater quality.
Check `inference_status` before using intervals for the fitted slopes.
For a sparse panel of independent people, compare ordinary MML limits
with `confint(fit, component = "slopes", se_type = "sandwich", adjustment = "CR1S")`.
Use `adjustment = "CR1p"` for a log-scale sensitivity check in place
of the square-root calculation. Prespecify the comparison and check
coverage and width for your design. See `?confint.mfrm_fit` for assumptions.

Before comparing waves with `detect_anchor_drift()`, verify the same
rubric and score direction. With `ability_only` slopes, a common ability
zero needs external evidence. Read `Status` before interpreting a change.
A narrow score range alone cannot diagnose a rater's central tendency.

## Install in R

```r
install.packages("mfrmr")
```

Run this once. The R example under **Compare two raters** works with
the CRAN release 0.3.2 and with the development version described here.

**Prefer a browser?** The 0.4.27 development version includes a local
viewer. Install Shiny 1.7.0 or later with `install.packages("shiny")`
if needed. In an interactive R console, run `mfrmr::mfrmr_viewer()`.
Choose **Compare raters**, click **Fit model** and open **First Read**.
Compare R04 with R01. Then try **Separate rater teams** to see when
the model can converge but a comparison has no interval.

**Anonymize every column before import.** The HTML report, R script and
Quarto source can reproduce the full ratings and any assignment plan,
including unused columns. The viewer opens on **Import CSV**. Use one rating per row and
**Data audit** to check missing scores and absent assignments against
your plan. In **Variables**, assign one **Unit ID**, one **Score** and
at least one **Facet**. Inspect the original rows in **Data**. If each
criterion has its own score column, prepare a long table first.
See `?mfrmr::mfrmr_viewer` for details. Interrupt R to stop.

The viewer keeps one fitted model. To compare models or assess sensitivity,
choose **Save R script** before changing settings and run it in R.
The [R companion](https://ryuya-dot-com.github.io/mfrmr/articles/r-companion.html)
shows how to compare models on the same ratings and check whether a rater
contrast changes across estimators.

## Compare two raters

The example contains 282 ratings of 48 people by six raters. Each row
records one score on one of three criteria. The rubric allows scores
from 1 to 4. Use the limits of your rubric even if nobody received
the lowest or highest score.

In the development version, for a half-point rubric from 1 to 4, keep the original marks and pass
`rating_levels = seq(1, 4, by = 0.5)` in place of the two integer limits.
Include unused grades. For a missing score of 99, use
`missing_codes = list(score = 99)` in R to preserve all IDs, as in the viewer.
A plain vector of missing codes also applies to IDs. Keep IDs with leading
zeros as text in every file.
Fair averages and workflow cuts use the same units. For a mean of several ratings,
use the separate ratings and their rater IDs when available.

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

## Read the scale before comparing people

A high grade can mean a strong perceived accent. In this case, a high person
measure points toward stronger perceived accent. With the default rater sign,
a higher rater estimate predicts a *lower* grade for the same performance.
Neither result establishes speaking quality.

In 0.4.27, run `example(mfrm_analysis)` for a nine-grade speech rubric.
Pass `direction = list(construct = "Perceived accentedness",
low_label = "No perceived accent", high_label = "Strong perceived accent",
decision = "none")` and declare `rating_min = 1, rating_max = 9`.
Compare `summary(wf)$category_use` with `plot(wf, "category_use")`.
A zero marks an allowed grade that was not used. Keep all nine grades
even if a rater only used 2 through 8. If the rater column has a name
like `Teacher`, set `rating_records = list(rater = "Teacher")`.

Linked cohorts, companion testlet fits and saved calibrations keep this rubric.
After `anchor_to_baseline()`, check `linked$fit$direction` against the
baseline and inspect `summary(linked$fit)$category_use` for the new ratings. With
`decision = "none"`, score new ratings without cuts. With a justified
lower-passes rule, a score exactly on the cut passes. Supply a separate
logit cut for EAP or WLE scores. Fair(M) cuts use the original rating units.

## Choose a starting point

Use `fit_mfrm()` to estimate a model. Use `mfrm_analysis()` for a study
that also examines the rating design, generalizability and diagnostics.
The model is available as `wf$fit`. Use `mfrm_workflow(..., fit = fit)`
to add selected steps to an existing calibration without fitting it again.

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

## In development for 0.4.27

For help in R, open `?mfrmr`. Run `example(describe_mfrm_data)` to find
planned ratings missing from a submitted sheet. Use `example(fit_mfrm)`
for the calibration alone or `example(mfrm_analysis)` for the workflow
with diagnostics. Read `?mfrmr_messages` when a result is withheld and
`?mfrmr_migration` before reusing a saved analysis.

For a saved fit or workflow, read `summary(x)$migration` before comparing
tables. Keep the original script and rating records. If a repeat policy
was not recorded and a rating cell occurs twice, review the occasions
and refit the original data. If screening settings are missing, recover
them and rerun `step_mfrm_diagnose()`. See `?mfrmr_migration`.

Check `fit$person_intervals` before interpreting a person's interval.
Use `rating_records` in `describe_mfrm_data()` and `fit_mfrm()`, or
`measure = list(rating_records = records)` in `mfrm_analysis()`.
Keep the original assignment roster, initial grades and extra-reading
decisions. Inspect `checks` for actions and `by_person` for exceptions.
Known halo effects and score-dependent loss can invalidate uncertainty
even when estimation converges. Missing declarations leave the assumptions
open for review. EAP intervals can miss more often at both ability tails.

Inspect `fit$readiness$reason_codes` before exporting anchors or reporting
rater differences. Score-dependent loss or missing first marks used for
selection can affect the entire calibration. Recover the original readings
and refit. A second reading assigned but lost at random is distinct from
a decision against a second reading. Keep both decisions and assignments.

Use `summary(fit)$person_intervals` for checks when reopening a saved fit.
An interval may be available for one person even if group reliability
is unavailable. EAP reliability requires verified posterior precision
for all participants with a freely estimated ability. Fixed benchmarks
are excluded. For unequal numbers of readings, recover the assignment
rule before reusing CML contrasts or scoring a new cohort.

For a common rating plan, use `fair_average_table()` with `reference_plan`
and `fair_se = TRUE`. Inspect `InferenceReason` alongside the bounds.
These intervals hold the calibration fixed. The table's `SE` is in measure
units. Check `Status` in EAP and WLE predictions before comparing people.

For a person's conditional precision, supply `rating_plan` to
`compute_information()` with one row per combination and its `Count`.
The default counts every observed combination once, which can exceed
any individual's workload. Use `exposure_basis = "per_person_average"`
for mean information per person. The graph displays the chosen design.
Absolute locations can be unavailable even after convergence. Check the
map captions and the corresponding tables before comparing raters.

Use `tidy(wf)` for all facets and `tidy(wf, "raters")` for rater screening.
Check `summary(wf)$fit_rules` for the number evaluated under each rule.
A fit that did not converge leaves all decisions pending. With a roster,
check `ExpectedOnlyPersons` and `UnexpectedPersons` separately.
Conditional bootstrap percentiles require at least 4000 complete refits.
Treat them as exploratory summaries of repeated ratings.
A workflow decision uses rubric points, for example
`cut_scores = list(fair = 2.5)`. For `classification_table()` use ability
in logits, for example `cut_scores = list(logit = 0)`. These two cutoffs
are examples on different scales and need not represent the same standard.

**Updating from CRAN 0.3.2?** Keep your original ratings, script and
saved results. After installing this version, run `?mfrmr_migration` in R
to see which scores, intervals and pass rates to check before rerunning
your analysis. For a summary of changes, run `news(package = "mfrmr")`.

Use the Rasch model to compare specific raters or estimate ability.
Use a [generalizability study](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-gtheory.html)
to ask how stable the average rubric score would be with other raters.
If you need scores to agree in absolute terms, check the interval for
Phi too. With only two tasks, a high estimate can still be very uncertain.
For a balanced study fitted with REML, try
`mfrm_d_study(study, d_interval = "mls")` with your G-study result.
If `PhiDecision` is `Uncertain`, the ratings are compatible with
values on both sides of your target.
A reliability coefficient alone cannot tell you how often a pass
decision would change.

**Did two raters score the same work?** In `check_mfrm_connectivity()`,
supply the response ID, the criteria and `double_scoring = TRUE`. Check
`double_scoring$overview` for shared responses. Use `score = NULL` to
check a schedule before scoring. Look at `LinksLost` in
`double_scoring$responses` to see how many rater pairs would lose
their connection if one response were missing. With a scoring round ID you can also
distinguish a second reading by the same rater from a duplicate entry.

**How was work selected?** With two raters, pass the assignment and
sharing rules to `check_mfrm_connectivity()` in `selection`. Keep the
original first marks for every candidate. Inspect `selection$methods`
before comparing severity. Prior attainment can differ between raters'
groups. Choosing second readings from first marks can also change which
score combinations are possible. See `?check_mfrm_connectivity` for a
worked example and `?mfrmr_messages` for reasons to defer inference.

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
