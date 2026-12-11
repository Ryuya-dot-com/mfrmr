# Fast Many-Facet Measurement and Scoring with mfrmr

## Overview

`mfrmr` provides high-speed C++ estimation, person scoring, diagnostics,
`RajuSA-Welch` pairwise bias / DFF screening, color-vision-safe
`ggplot2` visualizations, generalizability analysis, and APA-style and
rater-feedback reports. Start with
[`mfrm_analysis()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md)
to run these analyses together, or use
[`mfrm_workflow()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_workflow.md)
and the `step_mfrm_*()` functions to review each stage.

The **Generalized Many-Facet Rasch Model (GMFRM)** estimates how sharply
ratings distinguish levels of ability. The name follows [Uto and Ueno
(2020, Section 6)](https://doi.org/10.1007/s41237-020-00115-7), who
generalized the many-facet Rasch model, which holds discrimination
constant. In `mfrmr`, GMFRM covers an adjacent-category many-facet GPCM
with facet-specific steps and a rating-scale form (many-facet RS-GPCM)
with common steps. Use `model = "GPCM"` for either form, with
`step_facet = "Common"` for shared steps on a common rubric. See
[`?fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
for supported specifications.

A study can adjust for rater, criterion, task, occasion, mode and form
by listing all six in `facets`. The person ID is supplied separately. To
allow discrimination to vary across raters and criteria, use
`slope_facet = c("Rater", "Criterion")`. MML also accepts all six names.
Then each rating’s discrimination is a product of six level-specific
factors. The assignments must allow their effects to be separated. For
example, if one form is always used online and the other always on
paper, their form and mode effects cannot be distinguished. Evidence on
recovery for six slope families is limited.

## From ratings to a report

Each row of the bundled data is one rater’s score for one person on one
rubric criterion. Check
[`glance()`](https://ryuya-dot-com.github.io/mfrmr/reference/glance.md)
for linkage and inference status before interpreting estimates. The
Wright map places examinee ability, rater severity, and criterion
difficulty on a common logit scale. The report also documents rater fit,
observed and expected agreement, separation, observed-score G-Study and
D-Study, and estimation notes. The report identifies results that cannot
be interpreted with the fitted model or design.

``` r

library(mfrmr)
ratings <- load_mfrmr_data("example_core")
wf <- mfrm_analysis(ratings, "Person", c("Rater", "Criterion"), "Score")
glance(wf)[c("n_obs", "connected", "converged", "inference_status")]
#> # A tibble: 1 × 4
#>   n_obs connected converged inference_status
#>   <int> <lgl>     <lgl>     <chr>           
#> 1   768 TRUE      TRUE      ready
plot(wf, type = "wright")
```

![](mfrmr-workflow_files/figure-html/unnamed-chunk-2-1.png)

``` r

plan <- data.frame(Rater = c("R01", "R02"),
                   Criterion = c("Content", "Organization"))
report_file <- render_mfrm_report(
  wf, file = tempfile(fileext = ".html"), format = "html", reference_plan = plan
)
feedback <- render_mfrm_report(wf, rater = "R01")
```

The Fair Average intervals above hold calibration and the common plan
fixed. To reuse the tables without formatting them, use
`summary(wf, reference_plan = plan)$report_tables`. To compare observed
rater panels, supply a named rater-to-panel vector as `rater_panels`.

Use
[`?mfrm_analysis`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md)
for input options and
[`?render_mfrm_report`](https://ryuya-dot-com.github.io/mfrmr/reference/render_mfrm_report.md)
for Markdown, HTML, and Word output. For a guide to the corresponding
FACETS output and when to use each model, see the [assessment
walkthrough](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-assessment.html).

For a specific panel difference in ordinary JML,
[`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
reports the observed overlap and a covariance-based interval or a reason
for withholding it. A finite interval can still have low coverage in a
short assessment. In 2,000 simulated samples with 60 students, two
panels of three raters, four five-category criteria and six shared
essays, the nominal 95% interval covered the true difference of 0.70
logits in 1,808 RSM samples and 1,819 samples with criterion-specific
PCM steps.

## 1. Connectivity Audit and Fast C++ Estimation (RSM, PCM, and GMFRM)

Each row of `example_core` represents one person’s rating by a rater on
an analytic rubric criterion (`Score` 1 to 4):

``` r

head(ratings, 4)
#>         Study Person Rater Criterion Score Group
#> 1 ExampleCore   P001   R01   Content     3     A
#> 2 ExampleCore   P002   R01   Content     3     A
#> 3 ExampleCore   P003   R01   Content     4     A
#> 4 ExampleCore   P004   R01   Content     3     A

conn <- check_mfrm_connectivity(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score"
)
conn$connected
#> [1] TRUE
conn$n_subsets
#> [1] 1
```

### An unused score on a five-category rubric

In this illustrative panel, R1 uses 1 through 4. Every rater gives a 4
for Organization across all five people. Cross-tabulations preserve the
zero counts.

``` r

panel <- expand.grid(Person = 1:5, Rater = c("R1", "R2"),
                     Criterion = c("Content", "Organization"))
panel$Score <- with(panel, ifelse(Criterion == "Organization", 4L,
                         ifelse(Rater == "R1", pmin(Person, 4L), Person)))
with(panel, table(Rater, factor(Score, levels = 1:5)))
#>      
#> Rater 1 2 3 4 5
#>    R1 1 1 1 7 0
#>    R2 1 1 1 6 1
with(panel, table(Criterion, factor(Score, levels = 1:5)))
#>               
#> Criterion       1  2  3  4  5
#>   Content       2  2  2  3  1
#>   Organization  0  0  0 10  0
```

Keep `rating_min = 1, rating_max = 5` when 5 was available to all
raters. A shared ladder (`step_facet = "Common"` in GMFRM) uses
observations from the whole panel. With a separate unrestricted ladder
for each rater, R1’s unused endpoint can prevent finite threshold
estimates. A separate ladder for Organization cannot be recovered from a
single observed score either. Check the estimates in `fit$steps` and the
reasons in `fit$readiness`. Even when a shared ladder can be estimated,
the Organization ratings in this example contain no observed differences
between people. Specify a narrower `category_support` only when the
scoring rules assign that narrower range.

### Comparing threshold and discrimination structures

An assessment team may ask whether the same category steps work for
every criterion, and whether allowing different discrimination changes
the fit. The RSM shares steps across criteria; the PCM gives each
criterion its own steps; the GMFRM additionally estimates criterion
discrimination. Fit all three by marginal maximum likelihood (`MML`) to
the same ratings, with the same fixed standard-normal ability
distribution and 31-point integration rule. These common settings make
their nested likelihood comparisons interpretable.
`person_score = "WLE"` chooses Warm’s score for reporting persons; it
does not change the MML calibration likelihood.

In
[`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
`formula = ~ Rater + Criterion` specifies the two facet main effects.
With a group column, `~ Rater + Criterion + Rater:Group` asks whether
individual raters are relatively more severe in one group than in
another. The group main effect is fixed at zero. The summary shows this
constraint. A rater who scored only one group provides no within-rater
comparison of groups. Check `fit$interactions$ObsCount` for the number
of ratings behind each cell. In this design, an empty rater-by-group
cell leaves the full interaction unidentified under CML. MML can
estimate the contrast by assuming that the groups share an ability
distribution. Allowing separate group means leaves the same contrast
unidentified.

``` r

fit_rsm <- fit_mfrm(
  ratings,
  person = "Person",
  formula = ~ Rater + Criterion,
  score = "Score",
  model = "RSM",
  method = "MML",
  population_sd = 1,
  person_score = "WLE"
)
#> Warning: Specification note (not an error): Person population fixed at mean 0
#> and SD 1. Calibration intervals are conditional on these values. A population
#> variance interval is unavailable.
print(fit_rsm)
#> Many-Facet Measurement Fit [MML / RSM | Score: WLE]
#>   Ratings: 768 | Persons: 48 | Free par: 8 | Connected: YES (1 subset)
#>   Converged: TRUE (12 iter, max|grad| = 2.58e-14, 0.0360 s) | LogLik = -900.0289 | AIC = 1816.06
#>   Inference: ready  
#>   Population SD = 1.0000 | EAP Reliability = 0.8980
#>   Quadrature: 31 -> 127 nodes (auto stability check; use control = list(mml_integration = 'fixed') to hold 31) 
#>   Notes:
#>     - Person population fixed at mean 0 and SD 1. Calibration intervals are conditional on these values. A population variance interval is unavailable.
#>     - Model SE assumes conditionally independent ratings. For dependence within persons, compare person-clustered sandwich SEs for calibration parameters.
fit_rsm$facets[, c("Facet", "Level", "Estimate", "ModelSE", "RealSE", "FairM", "InfitMnSq")]
#>       Facet        Level    Estimate    ModelSE     RealSE    FairM InfitMnSq
#> 1     Rater          R01 -0.18401479 0.08213203 0.08213203 2.638105 0.9987105
#> 2     Rater          R02 -0.30919030 0.08301939 0.08301939 2.723456 0.8752640
#> 3     Rater          R03  0.17970395 0.08206148 0.08206148 2.385873 0.9178650
#> 4     Rater          R04  0.31350114 0.08297529 0.08297529 2.293378 0.9865397
#> 5 Criterion     Accuracy  0.23389512 0.08240546 0.08240546 2.348308 0.9679490
#> 6 Criterion      Content -0.39041020 0.08386496 0.08386496 2.778033 0.9577465
#> 7 Criterion     Language  0.09156853 0.08176948 0.08303121 2.447137 1.0310988
#> 8 Criterion Organization  0.06494655 0.08171408 0.08171408 2.465660 0.8222691

fit_pcm <- fit_mfrm(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "PCM",
  step_facet = "Criterion",
  method = "MML",
  population_sd = 1
)
#> Warning: Specification note (not an error): Person population fixed at mean 0
#> and SD 1. Calibration intervals are conditional on these values. A population
#> variance interval is unavailable.

fit_gpcm <- fit_mfrm(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "GPCM",
  step_facet = "Criterion",
  slope_facet = "Criterion",
  spec = list(gpcm_mml_identification = "fixed_standard_normal"),
  control = list(quad_points = 31L)
)
#> Warning: Specification note (not an error): Person population fixed at mean 0
#> and SD 1. Calibration intervals are conditional on these values. A population
#> variance interval is unavailable. The facet origins are also constrained. The
#> fixed cohort mean restricts the calibration. To allow an overall location shift
#> under a fixed population, specify a free unanchored facet with noncenter_facet.
fit_gpcm$slopes[, c("Facet", "Level", "Estimate", "ModelSE")]
#>       Facet        Level  Estimate   ModelSE
#> 1 Criterion     Accuracy 0.9141945 0.1202276
#> 2 Criterion      Content 0.9231401 0.1275331
#> 3 Criterion     Language 1.0671846 0.1461953
#> 4 Criterion Organization 1.1103355 0.1446897
comparison <- anova(fit_rsm, fit_pcm, fit_gpcm)
comparison$lrt
#>   Simpler  Complex FreeParamsSimpler FreeParamsComplex df     ChiSq    pValue
#> 1 fit_rsm  fit_pcm                 8                14  6 13.525844 0.0354053
#> 2 fit_pcm fit_gpcm                14                17  3  1.251868 0.7405929
```

Read each likelihood-ratio test as evidence about the restrictions
removed between two models. A small p-value supports relaxing those
restrictions under the likelihood assumptions; it does not establish
practical importance or validate the more complex model. Inspect
parameter estimates, uncertainty and residual diagnostics before
choosing a model. Ineligible comparisons return no LRT table and explain
the reason in `comparison$comparison_basis`.

In this example, the RSM-to-PCM p-value is 0.0354, whereas the
PCM-to-GMFRM p-value is 0.741. At an illustrative 5% threshold, the data
support criterion-specific steps, with little evidence here for the
additional discrimination parameters. This is a model-comparison result
for these ratings, not a recommendation to use PCM for every rubric.

To report the results side by side, give the fitted models names. The
comparison table gives fit statistics and the eligibility of the
comparison. The step table puts shared and criterion-specific
transitions on separate rows.

``` r

models <- list(RSM = fit_rsm, PCM = fit_pcm)
cat(format_mfrm_table(models, nested = TRUE))
cat(format_mfrm_table(models, component = "steps"))
```

Check `summary(fit_rsm)$readiness` before interpreting intervals.
Optimizer convergence means that its stopping rule was met. Readiness
additionally checks the implemented connectivity, information-matrix and
boundary conditions; it does not establish model fit or nominal
finite-sample coverage. Sparse ratings, rare categories and dependence
among ratings can still affect uncertainty.

Use standard S3 methods for a supported prediction scenario and
calibration intervals:

``` r

predict(
  fit_rsm,
  newdata = data.frame(theta = c(-1, 0, 1), Rater = "R01", Criterion = "Content"),
  type = "response"
)
#> [1] 2.216913 2.898739 3.440691
confint(fit_rsm, component = "facets")
#>                               2.5%       97.5%
#> Rater:R01              -0.34499062 -0.02303896
#> Rater:R02              -0.47190531 -0.14647530
#> Rater:R03               0.01886641  0.34054149
#> Rater:R04               0.15087257  0.47612971
#> Criterion:Accuracy      0.07238338  0.39540686
#> Criterion:Content      -0.55478250 -0.22603789
#> Criterion:Language     -0.06869671  0.25183376
#> Criterion:Organization -0.09521010  0.22510321

plot(fit_rsm, type = "wright", palette = "okabe_ito")
```

![](mfrmr-workflow_files/figure-html/unnamed-chunk-7-1.png)

``` r

plot(fit_gpcm, type = "slopes", palette = "monochrome")
```

![](mfrmr-workflow_files/figure-html/unnamed-chunk-7-2.png)

Positive rater estimates indicate greater severity, and positive
criterion estimates indicate greater difficulty on the model’s logit
scale. The facet intervals describe calibration uncertainty. Predictions
above condition on the specified ability and calibrated facet levels;
they are not prediction intervals for a new person’s observed score. See
[`?fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
and
[`?confint.mfrm_fit`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr-s3-methods.md)
for identification, supported interval types and their limitations.

### Estimating the cohort mean and spread

How much do abilities vary in this cohort after accounting for rater
severity and criterion difficulty? With centred facets, RSM and PCM
fitted by MML estimate a normal population mean and SD by default. The
preceding PCM fixed the mean at zero and SD at one. Refit the same
ratings, first estimating just the mean, then estimating both the mean
and SD.

``` r

cohort_pcm <- function(...) {
  fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
           model = "PCM", step_facet = "Criterion", method = "MML", ...)
}
mean_only <- cohort_pcm(population_formula = ~1, population_sd = 1)
#> Warning: Specification note (not an error): Population mean coefficients are
#> estimated with SD fixed at 1. Their intervals condition on that SD.
free_cohort <- cohort_pcm()
compare_mfrm(fit_pcm, mean_only, free_cohort, nested = TRUE)$lrt
#>   Simpler Complex FreeParamsSimpler FreeParamsComplex df        ChiSq    pValue
#> 1 Model_1 Model_2                14                15  1 2.427715e-06 0.9987568
#> 2 Model_2 Model_3                15                16  1 4.412349e-02 0.8336240
c(mean = unname(free_cohort$population$coefficients["(Intercept)"]),
  SD = free_cohort$population$sigma, variance = free_cohort$population$variance)
#>         mean           SD     variance 
#> 0.0001228726 0.9735993494 0.9478956932
confint(free_cohort, component = "population")
#>                       2.5%     97.5%
#> Pop:(Intercept) -0.2929403 0.2931861
#> Pop:SD           0.7312384 1.2159603
```

The `Pop:SD` interval is in logits. The population variance is in
squared logits. The spread describes variation among people around the
fitted mean. With sparse categories or very little variation among
people, the ratings can carry little information about that spread.
Review the readiness reasons and interval width when interpreting a
small estimated SD.

### Several criterion scores come from the same performance

Suppose judges score each essay on four criteria. A fixed rater effect
measures how severely a judge scores across essays. A shared impression
of one essay can also move all four marks together. Counting four such
marks as four independent observations can make a person’s interval too
narrow.

Use the ID that distinguishes the repeated performances in the data. If
a judge scores one performance per person and assigns multiple criterion
marks, a one-stage model can use `testlet = "Rater"`. If people complete
multiple tasks and multiple judges score each task on several criteria,
use `testlet = c("Task", "Rater")` to distinguish the shared task effect
from a judge’s impression within that task. A single essay per examinee
provides no replication for separating a person’s stable ability from an
essay effect.

``` r

fit <- fit_mfrm_testlet(ratings, person = "Person", testlet = "Rater",
                        facets = c("Rater", "Criterion"), score = "Score",
                        model = "RSM")
fit$variance_components
fit$readiness
# Example input for a new person assessed on two criteria by a known judge.
new_ratings <- data.frame(Person = "new-01", Rater = "R01",
                          Criterion = c("Content", "Organization"), Score = c(2, 1))
predict(fit, newdata = new_ratings, type = "person")
predict(fit, newdata = new_ratings, type = "fair_score")
```

The first prediction gives the person’s ability in logits. The second
maps the person’s posterior uncertainty onto the rubric’s expected-score
scale. It conditions on the calibration and averages over the random
effect for a new block. Prediction of the marks a judge will actually
assign is a different question. To evaluate that question for new
people, reserve a whole judge or task. Use `type = "log_predictive"` on
all their ratings and again on their observed ratings alone. Match
people by ID and subtract the second log probability from the first to
score the held-out block conditional on what was observed. Before
reporting intervals, inspect `fit$readiness` and the status of each
requested contrast or variance.

For example, in 200 simulated four-judge RSM calibrations, the shared
judge-within-person variance was 0.31 logit². Three judges scored each
new person on four criteria. Both models returned an interval for all
24,000 new people. The additive 95% interval covered the generating
ability for 84.4% of them, with a mean width of 1.30 logits. The
one-stage interval covered 94.3%, with a mean width of 1.74 logits.
Ability point RMSE changed from 0.460 to 0.457 logit. In this design the
main consequence for a score report was the uncertainty attached to the
person’s score.

In a second design with three tasks and two judges per task, both a task
effect and a judge-within-task impression affected the criterion marks.
Using two observed tasks to score new people, ability coverage across
all 18,000 new people per rubric model was about 69% to 70% for additive
MML, 90% to 91% with a task-only effect, and 94% to 95% with both
effects. When both true local variances were zero, additive MML covered
about 95%. Estimating extra effects sometimes withheld the whole new
cohort’s scores. Count all planned people as well as those who received
intervals when evaluating a scoring procedure.

## 2. High-Speed Batch Replications

[`mfrm_batch_fit()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_batch_fit.md)
executes Monte Carlo or bootstrap replications inside C++ worker threads
without R interpreter overhead:

``` r

set.seed(42)
rep_scores <- replicate(5L, sample(1:4, nrow(ratings), replace = TRUE))
batch_summary <- mfrm_batch_fit(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  score_matrix = rep_scores,
  method = "CML",
  model = "RSM",
  rating_min = 1,
  rating_max = 4,
  threads = 1L,
  return_fits = FALSE
)
batch_summary
#>   Replicate RetainedRows OmittedRows RepeatedRows Converged Iterations
#> 1         1          768           0            0      TRUE          5
#> 2         2          768           0            0      TRUE          4
#> 3         3          768           0            0      TRUE          4
#> 4         4          768           0            0      TRUE          4
#> 5         5          768           0            0      TRUE          4
#>      LogLik   MaxAbsGrad InferenceReady QuadratureStatus Error
#> 1 -923.7045 8.704149e-14           TRUE      not_checked  <NA>
#> 2 -926.1138 1.021018e-10           TRUE      not_checked  <NA>
#> 3 -924.4776 5.914098e-10           TRUE      not_checked  <NA>
#> 4 -926.0465 3.320494e-10           TRUE      not_checked  <NA>
#> 5 -919.2218 7.477929e-10           TRUE      not_checked  <NA>
```

## 3. Quick Reference: Signs, Fit Indices, Standard Errors, and GMFRM

- **Sign conventions:**
  - *Severity / difficulty (`Estimate`)*: Non-person facets use
    `Sign = -1` by default, so positive logit values indicate **more
    severe raters** or **harder criteria/tasks** (lower expected
    scores).
  - *Local bias (`BiasSize` vs `ObsExpAvg`)*: `ObsExpAvg` is
    `Observed - Expected` raw score points (positive = higher scores
    than expected), whereas `BiasSize` is the local shift on the facet’s
    logit scale (when `Sign = -1`, positive `BiasSize` = stricter than
    baseline, opposite in sign to `ObsExpAvg`).
  - *DFF (`Contrast`)*: Oriented as `Focal - Reference` on the facet
    measure scale (positive = stricter/harder against the focal group).
- **Which Infit to report (`PostInfitMnSq` vs `InfitMnSq`):**
  - Under `MML`, `PostInfitMnSq` integrates residuals over each person’s
    posterior ability distribution (matching `TAM::msq.itemfit`) and is
    the default screening statistic. `InfitMnSq` plugs in point ability
    estimates and matches `JML` / `FACETS` conventions. Both use the
    `[0.70, 1.30]` default screening band across
    [`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md),
    [`step_mfrm_diagnose()`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_diagnose.md),
    and [`plot()`](https://rdrr.io/r/graphics/plot.default.html).
- **Choosing a standard error:**
  - `ModelSE`: Inverse-information SE assuming conditionally independent
    ratings (for `MML` `EAP` person scores in `fit$person$ModelSE`, this
    is the posterior SD).
  - `RealSE`: Descriptive misfit-inflated SE,
    `ModelSE * max(1, sqrt(InfitMnSq))`.
  - `SandwichSE`: Person-clustered Huber-White SE on `MML` structural
    parameters when ratings within the same examinee may be locally
    dependent.
  - `WLE_SE`: Conditional ability SE at Warm’s `WLE` in `fit$person`.
- **GMFRM identification in plain terms:**
  - Select `model = "GPCM"` (displayed as `GMFRM`) and name the facet(s)
    whose elements vary in discrimination via `slope_facet`. By default
    under `MML` (`gpcm_mml_identification = "free_population"`), slopes
    within a family are constrained to have **geometric mean 1** (their
    log-slopes sum to 0) so the ability mean and SD can be estimated
    freely on a well-defined logit unit.
- **Formatting tables and showing plot notes:**
  - Pass fitted models (`component = "facets"`, `"persons"`, `"steps"`,
    `"population"`, `"fit"`), `diagnose_mfrm(fit)`,
    `estimate_bias(fit)`, or `analyze_dff(...)` directly to
    [`format_mfrm_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/format_mfrm_table.md),
    and pass `show_notes = TRUE` to
    [`plot()`](https://rdrr.io/r/graphics/plot.default.html) to display
    `attr(p, "mfrm_notes")` as a figure caption.
