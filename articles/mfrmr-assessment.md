# From FACETS output to a first rating assessment in R

## Did one rater score Accuracy unusually low?

Imagine you are helping a speaking-test team review its scores. Each
student gets four marks, including one for Accuracy, from each of two
raters. One rater, R04, gave an average of **1.75 out of 4** for
Accuracy. Perhaps R04 heard weaker performances. Perhaps R04 was strict
on *every* criterion. Before the team discusses how R04 used the
Accuracy rubric, it needs to know what average to expect **for those
same students, with that rater’s usual strictness**.

The package includes a synthetic example with this arrangement. There
are 48 students and four raters. R04 scored 24 students on Accuracy,
giving 42 points in total. A model fitted to all 384 marks accounts for
the student, the rater and the criterion. Here are two ways to use the
four-point rubric with those same marks.

| Steps such as moving from 2 to 3 | Expected average | Given minus expected | Flag at 5%? |
|----|---:|---:|----|
| The criteria share the same step pattern (rating scale model, RSM) | 2.22 | −0.47 points | Yes |
| Each criterion has its own step pattern (partial credit model, PCM) | 2.20 | −0.45 points | No |

Both readings tell the team that R04 gave about **half a rubric point
less per student** on Accuracy than expected. The team uses a review
rule that accounts for checking all 16 rater–criterion combinations. The
result is close to its cutoff, so the flag changes even though the
estimated gap barely moves. A useful follow-up is to review some of
those performances alongside the second rater’s scores and the rubric
descriptions for 2 and 3. The flag supplies no reason to change every
student’s score by half a point.

Three headings in a FACETS report help keep the questions straight. In
**Table 7**, severity tells you how strict a rater is overall. A
student’s *Fair Average* translates their estimated performance back to
the rubric under specified reference conditions. *Separation* compares
the spread of measures in a facet with their measurement errors. *Infit*
summarizes how closely scores follow the model, giving more weight to
ratings that carry more information. A rater can be consistently strict
and still have Infit near 1, the value expected under the model. In
**Table 13**, the question narrows to one combination, such as R04
scoring Accuracy. **Table 14** lets you ask whether two local measures
differ, for example R04 on Accuracy versus R04 on Content.

Reproduce the two fits and check the comparison with FACETS

The following R code fits ordinary joint maximum likelihood (JML), the
estimator used for this comparison with FACETS 4.5.3. The rubric is 1–4.
The main calibration has additive effects, unit weights, centered rater
and criterion locations, and no anchors. Each local test asks how far
that cell’s severity departs from the value implied by the main
calibration, conditional on the calibration. A positive `BiasSize` means
harsher scoring in logits. A negative `ObsExpAvg` means fewer points
awarded than expected on the rubric.

``` r

library(mfrmr)
marks <- load_mfrmr_data("example_bias")
accuracy <- lapply(c("RSM", "PCM"), function(model) {
  fit <- fit_mfrm(marks, person = "Person", facets = c("Rater", "Criterion"),
                  score = "Score", method = "JML", model = model,
                  rating_min = 1L, rating_max = 4L,
                  step_facet = if (model == "PCM") "Criterion")
  cells <- estimate_bias(fit, facet_a = "Rater", facet_b = "Criterion",
                         method = "local", p_adjust = "holm")$table
  row <- subset(cells, LevelA == "R04" & LevelB == "Accuracy")
  data.frame(Model = model, N = row$ObsCount, Given = row$ObsScore / row$ObsCount,
             Expected = row$ExpScore / row$ObsCount, Gap = row$ObsExpAvg,
             Logits = row$BiasSize, SE = row$BiasSE, df = row$df, Holm_p = row$pAdj)
})
knitr::kable(do.call(rbind, accuracy), digits = 4, row.names = FALSE)
```

| Model |   N | Given | Expected |     Gap | Logits |    SE |  df | Holm_p |
|:------|----:|------:|---------:|--------:|-------:|------:|----:|-------:|
| RSM   |  24 |  1.75 |   2.2189 | -0.4689 | 1.1021 | 0.333 |  23 | 0.0489 |
| PCM   |  24 |  1.75 |   2.2029 | -0.4529 | 1.0337 | 0.327 |  23 | 0.0698 |

Apply Holm’s correction to the two-sided tests for **all 16**
rater–criterion cells before selecting R04 × Accuracy. The adjusted *p*
is 0.0489 under RSM and 0.0698 under PCM. Both use 23 degrees of freedom
for this cell. With the same rows, scale direction (`Bias = Difficulty`)
and step constraints, FACETS reported local severity shifts of 1.1021
and 1.0337 logits. Applying Holm to its displayed raw probabilities
gives 0.0496 and 0.0704. The FACETS raw probabilities are rounded.
Recomputing from its printed shifts, SEs and degrees of freedom gives
the same two decisions. The 5% rule governs which cells are flagged. It
gives no probability that R04 misused the rubric. [FACETS Table
13](https://www.winsteps.com/facetman64/table13.htm)

Fair Average was checked on a separate, fully crossed five-category
example with 48 people, four raters and four criteria. In both models
the two programs ranked all four raters in the same order. Each person’s
Fair(M), evaluated at the other facets’ mean locations, agreed to within
0.005 rubric points with the two-decimal FACETS output. Matching the
reference conditions matters when comparing adjusted scores. For Table
14, the SE of a local pairwise contrast conditions on the main
calibration. An interval for a difference between two overall rater
severities needs their joint covariance. [FACETS Table
7](https://www.winsteps.com/facetman64/table7.htm) · [Table
14](https://www.winsteps.com/facetman64/table14.htm)

**How much reassurance does an empty list of flags give?** In a separate
short-panel simulation, analysts deliberately made one rater 1 logit
harsher on one criterion. Each cell had 24 marks. Across two assignments
and two models, the screen found the specified cell in only 4.4–9.6% of
all 500 trials per condition. A subset of simulated panels also went
through FACETS. Of 512 paired runs, 503 completed under the original
settings. Both programs agreed in all 503 on whether the target was
flagged when a shift was present, or any cell was flagged when it was
absent. The other nine had few students linking the rater groups.
Agreement checks whether programs reach the same decision. Planting a
known shift lets us count how often that decision misses something. The
companion planning example shows how to do this *before* collecting the
next round of scores. [Plan a rater-by-criterion bias screen in
mfrmplanr](https://ryuya-dot-com.github.io/mfrmplanr/#plan-a-rater-by-criterion-bias-screen)

## Can two panels compare their overall severity?

Consider one performance per student. Panel A usually scores one cohort,
and panel B the other. Three students also receive scores from the other
panel. This example selects that assignment from the bundled synthetic
ratings. Positive values of B minus A mean that panel B is more severe.

``` r

panel_data <- mfrmr::load_mfrmr_data("example_core")
panel_data <- subset(panel_data, Person %in% c("P012", "P024", "P036") |
  (Group == "A") == (Rater %in% c("R01", "R02")))
panels <- list(B_minus_A = c(R01 = -.5, R02 = -.5, R03 = .5, R04 = .5))
panel_jml <- mfrmr::fit_mfrm(panel_data, "Person", c("Rater", "Criterion"), "Score", method = "JML")
comparison <- mfrmr::mfrm_contrasts(panel_jml, panels, "Rater", response_id = "Person")
comparison$estimates[c("Contrast", "Estimate", "SE", "Lower", "Upper", "SharedResponses", "Status")]
#>    Contrast Estimate        SE     Lower    Upper SharedResponses   Status
#> 1 B_minus_A 1.327247 0.4794712 0.3875008 2.266993               3 provided
comparison$overlap[c("Person", "Side", "Ratings", "ScoreTotal", "MaximumTotal")]
#>   Person     Side Ratings ScoreTotal MaximumTotal
#> 1   P012 negative       8         24           32
#> 2   P024 negative       8         30           32
#> 3   P036 negative       8         30           32
#> 4   P012 positive       8         17           32
#> 5   P024 positive       8         28           32
#> 6   P036 positive       8         26           32
```

The three shared performances support an estimated difference of 1.33
logits (95% interval 0.39 to 2.27). The standard error includes
covariance between the rater estimates. With a single shared
performance, an entire panel giving it maximum scores can allow that
panel’s severity and its exclusive students’ abilities to move together
indefinitely. Read the fitted status for the specified weights. A finite
but wide interval expresses uncertainty. A `no_finite_contrast_mle`
status withholds both the point and interval. If students complete
several tasks, pass the task or performance identifier in `response_id`
so the overlap table distinguishes their performances.

A finite interval can still have lower coverage than its nominal level.
In 2,000 simulated samples of 60 students, two panels of three raters
scored six shared performances on four five-category criteria. Two
raters from the assigned panel scored each remaining performance. The
estimated panel difference averaged about 0.10 logit above the true
value of 0.70. The nominal 95% Wald interval covered 0.70 in 1,808
samples (90.40%) with common RSM steps and in 1,819 (90.95%) with
criterion-specific PCM steps.

The same assignment also permits a sensitivity analysis for MML. Here
`~ 1` estimates one cohort mean and `~ Group` permits different means.
Both fits estimate a common within-cohort SD.

``` r

cohorts <- unique(panel_data[c("Person", "Group")])
mml_comparison <- lapply(list(common = ~ 1, by_group = ~ Group), function(population) {
  f <- mfrmr::fit_mfrm(panel_data, "Person", c("Rater", "Criterion"), "Score", method = "MML",
    population_formula = population, person_data = cohorts, person_id = "Person")
  list(panel = mfrmr::mfrm_contrasts(f, panels, "Rater", response_id = "Person")$estimates[
    c("Estimate", "Lower", "Upper", "SharedResponses")], population = f$population$table)
})
mml_comparison
#> $common
#> $common$panel
#>   Estimate     Lower    Upper SharedResponses
#> 1 1.114878 0.5874915 1.642263               3
#> 
#> $common$population
#>          Term   Estimate   ModelSE SandwichSE
#> 1 (Intercept) -0.0520541 0.1579507  0.1569572
#> 2          SD  0.9780798 0.1445754  0.1236536
#> 
#> 
#> $by_group
#> $by_group$panel
#>   Estimate     Lower    Upper SharedResponses
#> 1 1.077854 0.2740641 1.881644               3
#> 
#> $by_group$population
#>          Term    Estimate   ModelSE SandwichSE
#> 1 (Intercept) -0.02347267 0.2868526  0.2993394
#> 2      GroupB -0.05842375 0.4895877  0.4826107
#> 3          SD  0.97755261 0.1446047  0.1235562
```

The common-mean interval is 0.59 to 1.64 logits. With a cohort effect
the interval is 0.27 to 1.88, and the estimated B-minus-A cohort ability
difference is about −0.06 logits. The wider interval allows uncertainty
about that difference. Recruitment and assignment determine which
assumption the team can defend. Each interval conditions on its chosen
population model.

## Screen all raters on the same scale

A rater’s Infit and Outfit summarize individual ratings across criteria.
The default screening interval includes both 0.70 and 1.30. Either
statistic outside these limits flags the rater for inspection. The count
depends on the scoring assignment and on how person ability enters the
calculation.

``` r

screen_data <- mfrmr::load_mfrmr_data("example_bias")
screen_fit <- mfrmr::fit_mfrm(screen_data, "Person", c("Rater", "Criterion"), "Score",
                              method = "MML")
screen_diag <- mfrmr::diagnose_mfrm(screen_fit, fit_method = "plugin")
screen <- summary(screen_diag)$fit_screen
subset(screen, Facet == "Rater", c(Level, RatingRows, Infit, Outfit, Flagged))
#>    Level RatingRows     Infit    Outfit Flagged
#> 49   R01         96 0.9042873 0.8762687   FALSE
#> 50   R02         96 1.0972248 1.0711055   FALSE
#> 51   R03         96 0.6905973 0.6824206    TRUE
#> 52   R04         96 0.7780246 0.7729135   FALSE
```

For these same four raters, the plug-in calculation flags one rater at
0.70 to 1.30 and none at 0.50 to 1.50. MML diagnostics ordinarily use
posterior-integrated mean squares. Specify the basis and the interval
when comparing reports. A saved diagnostic retains the range used to
create it. The summary applies the limits to unrounded values. The
individual feedback card also checks whether Infit falls outside the
selected MnSq interval and whether the absolute Infit ZSTD reaches its
threshold (default 2). These rules answer different screening questions.
An overall Infit inside the interval can coexist with opposing
departures on two criteria. For a local question, inspect observed and
expected scores in that cell and state which family of tests received
the multiplicity adjustment. If the calibration withholds screening, the
summary reports the reason.

To check whether a rater assigned the same score across criteria, count
the performances directly. In these data each person contributed one
performance.

``` r

patterns <- summary(screen_diag, rater_facet = "Rater", criterion_facet = "Criterion")
patterns$rating_patterns$units[c("Level", "AllEqualUnits", "MultiCriterionUnits")]
#>   Level AllEqualUnits MultiCriterionUnits
#> 1   R01             1                  24
#> 2   R02             0                  24
#> 3   R03             1                  24
#> 4   R04             0                  24
```

The last column counts performances with at least two observed criteria
and no duplicate criterion ratings. The middle column counts how many
received identical scores on all those criteria. Read the two counts
together. Genuinely similar performance across criteria can also produce
equal scores. If a person contributed several tasks or occasions,
identify them using the `unit` argument when requesting the summary.

## Load the ratings and check the calibration

For the rest of the walkthrough, start a new analysis with
`example_core`. These bundled synthetic data have one row per score for
a `Person` from a `Rater` on a `Criterion`. A score of 4 indicates
higher performance. Scores across criteria remain separate rows.

``` r

library(mfrmr)
ratings <- load_mfrmr_data("example_core")
head(ratings[c("Person", "Rater", "Criterion", "Score")], 3)
#>   Person Rater Criterion Score
#> 1   P001   R01   Content     3
#> 2   P002   R01   Content     3
#> 3   P003   R01   Content     4

wf <- mfrm_analysis(ratings, person = "Person", facets = c("Rater", "Criterion"),
               score = "Score")
glance(wf)[c("n_obs", "n_person", "connected", "converged", "inference_status")]
#> # A tibble: 1 × 5
#>   n_obs n_person connected converged inference_status
#>   <int>    <int> <lgl>     <lgl>     <chr>           
#> 1   768       48 TRUE      TRUE      ready
```

The default rating scale model (`RSM`) uses common category steps, and
the default estimator is marginal maximum likelihood (`MML`). Check
`connected` before comparing measures across rating subsets.
`inference_status = "ready"` means the calibration passed numerical
checks. Model fit and the rating design still matter when interpreting
intervals. If the status is `review_required`, read the reason in
`summary(wf)$readiness` or the report before using intervals. For
choices beyond the default, see [Choose a method for your
decision](#choose-a-method-for-your-decision).

| If you start with the FACETS output | Start here in `mfrmr` |
|----|----|
| Table 7, measures and fit | `tidy(wf, "raters")` gives severity (`estimate`), `fair_m`, `std.error` (Model SE), `real.se` (Real SE), and Infit/Outfit. Use `tidy(wf, "persons")` for person measures. |
| Wright or variable map | `plot(wf, type = "wright")` shows the measures on the logit scale. |
| Table 4, unexpected responses | `augment(wf)` returns observed and expected scores, standardized residuals, and `.row_id` in the input. The report calls the row number `InputRow`. |
| Table 14, pairwise bias | See **Top Pairwise Bias Contrasts** in the report for a screening comparison of a rater across criteria. |

To read frequencies in the style of FACETS Table 6, put two rows per
logit on the ruler and count three people per star. Read `** +2` as
eight people. To compare maps on a common vertical scale, supply the
same `yardstick = list(lines = 2, range = c(-3, 3))` to each call.

``` r

plot(wf, type = "wright", person_display = "stars", persons_per_star = 3, yardstick = 2)
```

Read across a person ability to **Fair average** for an expected rubric
score. On a PCM map, **pooled mix** uses the same step-group weights for
every person. If the reporting question concerns an agreed panel, supply
its cells and weights explicitly. The rubric value then matches the
reference-score target in
[`fair_average_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/fair_average_table.md).
Category crossings answer a separate question about when two adjacent
categories have equal probability.

``` r

panel <- data.frame(Rater = c("R01", "R04"), Criterion = "Content", Weight = c(1, 2))
p <- plot(wf, type = "wright", reference_plan = panel, draw = FALSE)
attr(p, "mfrm_fair_average")[c("Logit", "FairAverage")]
```

The [Table 7 manual](https://www.winsteps.com/facetman64/table7.htm),
[Table 4 manual](https://www.winsteps.com/facetman64/table4.htm), and
[Table 14 manual](https://www.winsteps.com/facetman64/table14.htm)
describe the corresponding FACETS outputs. The table above maps reading
tasks. For numerical comparisons, align the estimator, scale origin and
direction, retained ratings, and uncertainty conventions. In particular,
the MML example uses EAP person estimates by default, and the adjusted
pairwise `pAdj` uses multiplicity correction.

``` r

tidy(wf, "raters")[c("term", "estimate", "fair_m", "infit_mnsq", "outfit_mnsq", "flag")]
#> # A tibble: 4 × 6
#>   term  estimate fair_m infit_mnsq outfit_mnsq flag      
#>   <chr>    <dbl>  <dbl>      <dbl>       <dbl> <chr>     
#> 1 R01     -0.183   2.64      0.976       0.967 Acceptable
#> 2 R02     -0.307   2.72      0.848       0.907 Acceptable
#> 3 R03      0.179   2.38      0.903       0.900 Acceptable
#> 4 R04      0.312   2.29      0.967       0.949 Acceptable
```

In this example, R04 has a higher severity estimate than R02 and a lower
`Fair(M)`, the model-based average on the rubric scale under mean
reference conditions. Read severity and fit separately. Severity
describes a systematic level difference, while Infit and Outfit describe
agreement with the fitted model. An `Acceptable` flag means the
workflow’s screening rule did not flag that rater. Use the original
ratings and rubric to assess specific concerns.

## Compare rating plans at the same workload

For comparing people’s relative standing, use the D-Study coefficient
`G`. For decisions against a fixed standard on the rubric, use absolute
dependability `Phi`, which also reflects variability due to the sampled
rater or criterion levels themselves. Both project the reproducibility
of observed scores under a specified design. FACETS separation
reliability and `eap_reliability` in `glance(wf)` refer to measures on a
calibrated scale and address other questions.

``` r

plans <- tidy(wf, "d_study")
plans[plans$TotalRatingsPerPerson == 12L & plans$Rater %in% c(3L, 4L),
      c("Rater", "Criterion", "TotalRatingsPerPerson", "G", "Phi")]
#>    Rater Criterion TotalRatingsPerPerson         G       Phi
#> 16     4         3                    12 0.8624325 0.8313667
#> 21     3         4                    12 0.8596264 0.8280097
```

Four raters scoring three criteria and three raters scoring four
criteria both require 12 ratings per person. Here their projected `Phi`
values are about 0.831 and 0.828. The point projections are close, so
feasibility and the need to cover rubric criteria also matter. Targets
such as 0.80 are examples. Choose your own for the intended decision. A
plan may assume more exchangeable raters or criteria than are currently
available. Check those assumptions and staffing costs before adopting
it.

## Review original ratings and save the report

``` r

rows <- augment(wf)
unexpected <- rows[rows$UnexpectedFlag,
                   c(".row_id", "Person", "Rater", "Criterion", "Observed", "Expected", "StdResidual")]
unexpected <- unexpected[order(-abs(unexpected$StdResidual)), ]
head(unexpected, 3)
#> # A tibble: 3 × 7
#>   .row_id Person Rater Criterion    Observed Expected StdResidual
#>     <int> <chr>  <chr> <chr>           <dbl>    <dbl>       <dbl>
#> 1      71 P023   R02   Content             2     3.80       -4.27
#> 2     199 P007   R01   Organization        1     3.10       -2.75
#> 3     628 P004   R02   Accuracy            1     3.08       -2.69
ratings[head(unexpected$.row_id, 3), c("Person", "Rater", "Criterion", "Score")]
#>     Person Rater    Criterion Score
#> 71    P023   R02      Content     2
#> 199   P007   R01 Organization     1
#> 628   P004   R02     Accuracy     1

report_file <- tempfile(fileext = ".html")
render_mfrm_report(wf, format = "html", file = report_file)
rater_file <- tempfile(fileext = ".html")
invisible(render_mfrm_report(wf, rater = "R04", format = "html", file = rater_file))
```

Use the row index to look up the score and review the original response
and rubric. Large standardized residuals can prompt a data check or a
second rating. The screening flag alone gives no basis for excluding a
rater. After re-estimation, run
[`step_mfrm_diagnose()`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_diagnose.md)
again before producing rater feedback.
[`augment()`](https://ryuya-dot-com.github.io/mfrmr/reference/augment.md)
can reconstruct rating-level residuals from the current calibration when
a saved diagnostic table belongs to an earlier fit. Open the report with
`utils::browseURL(report_file)` in an interactive R session. Use
`utils::browseURL(rater_file)` for the R04 feedback sheet. Supply your
own file paths to keep the HTML.

The [rater feedback
guide](#tell-apart-location-bias-compression-and-halo) explains how to
read the two screens in the R04 feedback sheet.

## Use your own CSV and keep completed steps

Export one row per observed rating from your spreadsheet. Use numeric
integer scores. Leave missing ratings blank or omit their rows. The
G-Study uses rows complete for its selected identifiers and score
columns and reports how many it omits. Keep `0` for an actual score on a
rubric that includes it. Set `rating_min` and `rating_max` from the
rubric when some categories did not occur. Keep IDs with leading zeroes
as character columns when importing. This example makes a CSV with
different column names so you can run the same import and column mapping
before using your own file.

``` r

csv_file <- tempfile(fileext = ".csv")
csv_example <- data.frame(Examinee = ratings$Person, Judge = ratings$Rater,
                          Dimension = ratings$Criterion, Rating = ratings$Score)
csv_example$Rating[2L] <- NA
utils::write.csv(csv_example, csv_file, row.names = FALSE, na = "")
own <- utils::read.csv(csv_file,
  colClasses = c(Examinee = "character", Judge = "character", Dimension = "character"),
  na.strings = c("", "NA"))

spec <- mfrm_workflow(own, "Examinee", c("Judge", "Dimension"), "Rating",
                      rater_facet = "Judge", rating_min = 1, rating_max = 4)
#> Warning: Omitted 1 rating row(s). First row: 2. Missing IDs: 0, missing scores:
#> 1, missing weights: 0, zero weights: 0.
calibrated <- step_mfrm_measure(spec)
#> Warning: Omitted 1 rating row(s). First row: 2. Missing IDs: 0, missing scores:
#> 1, missing weights: 0, zero weights: 0.
reviewed <- step_mfrm_diagnose(calibrated)
planned <- step_mfrm_gtheory(reviewed)
glance(planned)[c("n_obs", "connected", "inference_status", "phi_coef")]
#> # A tibble: 1 × 4
#>   n_obs connected inference_status phi_coef
#>   <int> <lgl>     <chr>               <dbl>
#> 1   767 TRUE      ready               0.862
```

Save the result of each step in a named object. A connected design can
support calibration while supplying too little overlap to separate
G-Study variance components. For example, keep only one criterion per
examinee while the raters still connect the groups.

``` r

criterion_levels <- unique(own$Dimension)
assigned <- criterion_levels[(match(own$Examinee, unique(own$Examinee)) - 1L) %%
                               length(criterion_levels) + 1L]
limited <- own[own$Dimension == assigned, ]
limited_fit <- mfrm_analysis(limited, "Examinee", c("Judge", "Dimension"), "Rating",
                       rater_facet = "Judge", rating_min = 1, rating_max = 4)
#> Warning: G-Study unavailable: The G-Study variance components are not
#> identifiable from these assignments. Add shared ratings or revise the
#> facet/nesting design.
glance(limited_fit)[c("connected", "inference_status")]
#> # A tibble: 1 × 2
#>   connected inference_status
#>   <lgl>     <chr>           
#> 1 TRUE      review_required
summary(limited_fit)$gtheory_reason
#> [1] "The G-Study variance components are not identifiable from these assignments. Add shared ratings or revise the facet/nesting design."
limited_report <- tempfile(fileext = ".html")
render_mfrm_report(limited_fit, format = "html", file = limited_report)
```

The warning and report give the reason planning is unavailable. The
report retains calibration and rating review. To answer the planning
question, revisit the observed overlaps and the crossed or nested design
you intend to project. The G-Study uses all declared facets by default.
Use `g_facets` to specify a subset for a different planning question or
to select up to four facets in a workflow with more than four.

## Choose a method for your decision

Start by naming the decision and the quantity it depends on. A severity
comparison, a decision about one person’s score, and a recommendation to
add raters each require different evidence.

| Question | Starting analysis | What would change the analysis? |
|----|----|----|
| How severe are the raters overall? | RSM with MML if a common set of category steps is plausible. Read severity estimates and intervals, then review Infit/Outfit and the original ratings. | Try PCM if criteria use category transitions differently after accounting for criterion difficulty. Compare on the same ratings. |
| Do ratings from a rater or criterion distinguish performance more sharply along the ability scale? | Compare a fixed-slope model with a GPCM that frees slopes for the facet in question. Read slope intervals and predicted category curves in the relevant contexts. | Check whether the slopes are stable and change a substantive conclusion. Freeing a second slope family requires data that distinguish the two families and a reason to estimate both. |
| Does a rater systematically score one criterion higher or lower than expected? | Screen with **Top Pairwise Bias Contrasts** and inspect the original ratings. | To quantify the average location difference, use `estimate_bias(wf$fit, interaction_facets = c("Rater", "Criterion"), method = "joint")`. |
| Does a rater distinguish weaker and stronger performances within a particular domain? | Review the card’s **Central tendency screen** and inspect residuals across expected score levels within that domain. | Check whether the pattern persists across performances and differs from that of other raters scoring the same performances. |
| Do residuals on different criteria move together within a rater? | Review **Criterion halo screen** and its matched-person counts. | Compare residual associations across raters scoring the same performances before attributing the pattern to halo. |
| Is a rubric subscore precise enough to report separately? | Start with domains defined by the rubric. Read [domain discrimination and dependability](#read-domain-discrimination-and-subscore-dependability) together. | Compare the precision of each subscore under the intended rating plan and examine how much the subscores vary together. |
| How many ratings are needed for relative standing or a fixed standard? | Use G-Study/D-Study for the intended observed score and allocation. Read G for relative standing and Phi for a fixed standard. | Check whether the observed design identifies the required variance components and whether the proposed allocation matches the intended use. |

### Choose the estimator and the person score separately

- **MML** integrates over an ability population. Start with the default
  for the walkthrough and check whether the population assumptions and
  scale are suitable for your data. Specify the population consistently
  when comparing models. With MML, EAP person scores shrink toward the
  fitted or specified population. Use `person_score = "WLE"` when you
  want weighted-likelihood person scoring after calibration, and record
  the choice.
- **CML** conditions on person totals to calibrate supported RSM and PCM
  models without specifying an ability distribution. Use it as a
  sensitivity check for facet locations if that assumption matters.
  Person scoring is a separate step.
- **JML** estimates person and facet locations jointly. It is a useful
  reference for a FACETS comparison when the scale, constraints and
  extreme-score handling match. With few ratings per person, check the
  sensitivity of person scores and rater measures. **Jeffreys-penalized
  JML** is another sensitivity check for supported RSM and PCM fits,
  including extreme scores.

For example, compare MML and CML under the same RSM and use WLE in both.

``` r

sensitivity <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score") |>
  step_mfrm_measure(person_score = "WLE", compare_methods = "CML")
summary(sensitivity)$method_comparison[
  c("Method", "ScoreMethod", "InferenceStatus", "PersonMAD", "RaterMaxDiff")]
#> # A tibble: 2 × 5
#>   Method ScoreMethod InferenceStatus PersonMAD RaterMaxDiff
#>   <chr>  <chr>       <chr>               <dbl>        <dbl>
#> 1 MML    WLE         ready             0           0       
#> 2 CML    WLE         ready             0.00150     0.000723
```

`PersonMAD` is the median absolute difference in person measures from
the primary fit. `RaterMaxDiff` is the largest absolute difference in
rater measures. Check the specific people or raters whose interpretation
could change. For example, compare the scores and uncertainty for people
close to the rubric standard. If a defensible model answers the decision
and a plausible alternative gives the same conclusion, retain the
simpler model. If the decision changes, report which assumptions matter
and identify where more rating overlap or a review of the original
scores would help.

### What the recovery studies found

The simulations generated ratings from known parameters. Bias is the
mean estimate minus the truth, RMSE summarizes the size of estimation
errors, and 95% interval coverage counts how often available intervals
contain the truth. Coverage measures performance across repeated
samples. Also check whether intervals were available and how wide they
were.

One mfrmr 0.3.2 development study used 6 raters, 4 criteria, 5 score
categories (0 to 4), and 500 repetitions per condition (7,000 fits
across 14 conditions). The usual assignment was 3 raters by 4 criteria
per person (12 ratings). The sparse assignment was 2 raters by 2
criteria (4 ratings), with connected overlaps assigned independently of
ability. The comparisons below use 31-point MML and a fixed
standard-normal ability population. The GPCM rows use one discrimination
family on the criteria, with criterion-specific steps and slopes
multiplying the full predictor. Every fit in the study passed the
numerical readiness checks.

| Scenario | Recovery result | Implication |
|----|----|----|
| RSM with 30, 120 or 480 people and 4 or 12 ratings each | Model-SE coverage for the prespecified R6 minus R1 severity contrast (truth 1.30 logits) was 94.6% to 97.0% across the six conditions. At 120 people, reducing ratings from 12 to 4 raised person WLE RMSE from 0.341 to 0.590 logits and mean interval width from 1.31 to 2.35 logits. | Connected sparse ratings can support a calibrated rater contrast while person scores are substantially less precise. The person intervals hold the estimated calibration fixed. |
| RSM with 120 people and one rarely used rater | R6 rated just 4 people on 2 criteria each, linked through the other raters. R6 severity RMSE was 0.292 logits, with 94.2% model-SE coverage and mean width 1.13 logits. | Check exposure and interval width for that rater. The design and scale constraints contribute to the result, so 8 ratings is a description of this condition. |
| Correctly specified GPCM with 120 people | Reducing ratings from 12 to 4 raised RMSE for the C4 slope (truth 1.35) from 0.123 to 0.347 and bias from +0.017 to +0.043 on the slope scale. Log-scale model-SE intervals, transformed back to slopes, covered 96.4% and 91.6%, respectively. | Inspect slope uncertainty before using free slopes for scoring or rater feedback. |
| RSM with 120 people and 12 ratings each, with local dependence | Ratings for the same person and rater shared an omitted random effect (SD 0.6). Bias for R6 minus R1 was −0.203 logits. Coverage fell to 54.4% with model SE and was 73.0% with person-clustered sandwich SE. | Investigate dependence in the assignment and scoring process. Changing the SE leaves the point estimate and its bias in place. |

Each reported calibration interval was available in all 500 repetitions
of its condition. With that denominator the Monte Carlo standard error
near 95% coverage is about one percentage point. In the sparse GPCM
condition, the C4 slope covered in 458 of 500 repetitions (91.6%, with a
95% Monte Carlo interval of 88.8% to 93.7%). The table describes
specific contrasts and slopes under these assignments. Coverage for a
new design also depends on its overlaps, category use and model
assumptions.

Two earlier development studies address different choices:

- **Estimators in a sparse RSM.** The same 1,000 datasets had 60 people,
  6 raters, 4 criteria and 8 ratings per person (2 raters by 4
  criteria). Mean person RMSE in logits and Model-SE interval coverage
  were 0.535 and 92.0% for JML with extreme-score adjustment 0.3, 0.425
  and 96.1% for Jeffreys JML, 0.422 and 95.1% for MML/WLE with an
  estimated ability population, and 0.435 and 94.5% for CML/WLE.
  Coverage was averaged across datasets over people with usable
  intervals. These comparisons include the person scoring step, so they
  motivate sensitivity analysis for this design rather than a ranking of
  calibration estimators.
- **Two discrimination families.** A separate GPCM study had two levels
  each of task, rater and criterion, three score categories, and task
  and rater slopes multiplying the full predictor. With 60 people,
  increasing from 4 to 8 ratings per person reduced RMSE for a task
  slope with truth 0.80 from 0.191 to 0.097. Coverage was 183/200 and
  194/200, respectively, with all intervals available. This comparison
  uses a small, connected design with two slope families. The one-family
  results above concern criterion slopes.

### Check what kind of sparsity or bias you have

1.  Count retained ratings and distinct people by rater and criterion,
    and look at their overlaps. A few shared people can link a design
    while leaving a particular contrast poorly supported. If subsets are
    disconnected, establish a substantive link through shared ratings or
    justified anchors before comparing their unanchored measures.
2.  Check category counts by criterion and by the levels whose slopes
    you would estimate. Counts concentrated in one category or a missing
    category transition can leave steps and slopes weakly identified.
    For a design with little overlap or exposure, use common steps or
    fixed slopes when defensible, or collect targeted ratings. Read the
    readiness reasons and interval widths for the particular estimates
    you need.
3.  Check whether assignment and scoring make the model’s assumptions
    plausible. The sparse simulations used planned overlap and
    assignment independent of ability. If people are assigned to raters
    based on expected performance, or ratings from one person-rater pair
    share a source of dependence, assess that mechanism before using
    calibrated intervals for decisions.

## Tell apart location bias, compression, and halo

- **Location bias** changes the average observed-minus-expected score on
  a criterion after accounting for the calibration. Use **Top Pairwise
  Bias Contrasts** to screen for this pattern and a joint location
  contrast to estimate its size.
- **Compression** narrows the range of scores across performances. In
  the rater card, a negative **Central tendency screen** correlation
  suggests low expected scores may be scored up and high expected scores
  down. The card summarizes each criterion separately. To investigate
  one domain, use `augment(wf)` to inspect observed-minus-expected
  scores by expected score within that domain, then check how other
  raters scored the same performances.
- **Halo** can make scores on different criteria move together within
  the same performance. The card’s **Criterion halo screen** gives the
  correlation of standardized residuals for a criterion pair and the
  number of matched persons. Shared features of the performance and
  calibration error can also make residuals move together. A follow-up
  compares within-rater residual associations with associations between
  raters scoring the same person and task. This comparison needs
  co-ratings on the same performances. Retain the matched counts and use
  the result as a screen for review.

An average gap between two criteria can change with little change in
overall fit. In a separate illustration with two rounds of 80 people
each, all four raters scored all four criteria on a four-point scale.
R04 reduced the high-minus-low criterion difficulty gap from 1.80 to
0.45 logits, while every slope stayed at one. R04’s Infit MnSq was 1.05
and 0.99 in the two rounds, both rated `Acceptable` by the report. The
pairwise screen flagged the same criterion pair in both rounds (adjusted
p-values about 0.0021 and 0.00000009). The joint rater-by-criterion
contrast, R04’s gap minus the other raters’ mean gap, was estimated as
−1.09 and −1.77 logits (truth −1.35). Use the pairwise screen and
original ratings to examine the repeated pattern, then estimate the
specified interaction if the decision requires its size. The two rounds
illustrate the diagnostic sequence, with detection probability and
within-person halo sensitivity left unestimated.

Infit and Outfit summarize residual fit, separation reliability
summarizes separation of measures, and G/Phi summarize observed-score
dependability for a specified design. The recovery figures above
evaluate estimation error and intervals. Use each diagnostic for its own
question when deciding what the data support.

The card computes residual–expected-score correlations separately within
each criterion. A raw residual correlation is not calibrated against
zero: fitting person scores can induce a negative baseline, whose
magnitude depends on the model, estimator and rating design. A fixed
correction such as −1/(K−1) is not supplied. Establish a design-matched
reference before attributing an association to halo.

## Compare models on the same ratings

Suppose you want to test whether the rubric needs criterion-specific
steps, then whether raters differ in discrimination. Fit the shared-step
RSM, criterion-step PCM, and rater-slope GPCM with the same ratings, MML
estimator, integration starting at 31 points, and a fixed
standard-normal ability population. Request that population explicitly
in all three models. The slope comparison leaves criterion steps free in
both models.

``` r

common <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score")
rsm <- step_mfrm_measure(common, population_sd = 1)
#> Warning: Specification note (not an error): Person population fixed at mean 0
#> and SD 1. Calibration intervals are conditional on these values. A population
#> variance interval is unavailable.
pcm <- step_mfrm_measure(common, model = "PCM", step_facet = "Criterion", population_sd = 1)
#> Warning: Specification note (not an error): Person population fixed at mean 0
#> and SD 1. Calibration intervals are conditional on these values. A population
#> variance interval is unavailable.
gpcm <- step_mfrm_measure(common, model = "GPCM", step_facet = "Criterion",
                          slope_facet = "Rater", gpcm_mml_identification = "fixed_standard_normal")
#> Warning: Specification note (not an error): Person population fixed at mean 0
#> and SD 1. Calibration intervals are conditional on these values. A population
#> variance interval is unavailable. The facet origins are also constrained. The
#> fixed cohort mean restricts the calibration. To allow an overall location shift
#> under a fixed population, specify a free unanchored facet with noncenter_facet.
comparison <- anova(rsm, pcm, gpcm)
comparison$table[c("Model", "LogLik", "FreeParams", "AIC", "BIC")]
#>   Model    LogLik FreeParams      AIC      BIC
#> 1   RSM -900.0289          8 1816.058 1831.027
#> 2   PCM -893.2660         14 1814.532 1840.729
#> 3  GPCM -892.9150         17 1819.830 1851.640
comparison$lrt
#>   Simpler Complex FreeParamsSimpler FreeParamsComplex df      ChiSq    pValue
#> 1     RSM     PCM                 8                14  6 13.5258435 0.0354053
#> 2     PCM    GPCM                14                17  3  0.7020262 0.8727273
```

Read the first test as evidence about freeing the steps and the second
about freeing the slopes. A likelihood-ratio test requires compatible,
nested fits. If `lrt` is `NULL`, inspect `comparison$comparison_basis`
and the warning. Compare AIC and BIC only for compatible likelihoods. To
choose a model, also compare the result the decision depends on. For
subscore reporting, compare domain scores on the same rubric scale under
the same reference rating plan. For rater feedback, check whether the
models identify the same patterns in ratings. If you have independent
ratings, compare the predictions on those ratings as well. In a
simulation with two raters per task, local dependence, and one rater
compressing one domain, adding rater slopes to criterion slopes gave a
slightly worse mean prediction on independent ratings. Its Monte Carlo
interval included both improvement and worsening.

When the question is how estimates change across estimation methods for
the same model, see [the estimator sensitivity
example](#choose-the-estimator-and-the-person-score-separately).

### Compare scores and classifications under one reference plan

For a decision on the original rubric scale, use the same people and the
same reference rating cells and weights for each model. This example
compares PCM with a GMFRM that estimates rater and criterion slopes. The
reference plan equally weights each observed rater–criterion
combination.

``` r

dual <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                 model = "GPCM", step_facet = "Criterion",
                 slope_facet = c("Rater", "Criterion"),
                 spec = list(slope_reference = "Criterion",
                             gpcm_mml_identification = "fixed_standard_normal"))
anova(pcm$fit, dual)$comparison_basis$lrt_status
#> [1] "computed"
plan <- unique(ratings[c("Rater", "Criterion")])
plan_scores <- function(fit) {
  fair_average_table(fit, reference_plan = plan)$reference_scores[c("Person", "Estimate")]
}
paired <- merge(plan_scores(pcm$fit), plan_scores(dual), by = "Person",
                suffixes = c("_pcm", "_gmfrm"))
paired <- paired[complete.cases(paired), ]
paired$Change <- paired$Estimate_gmfrm - paired$Estimate_pcm
summary(paired$Change)
#>       Min.    1st Qu.     Median       Mean    3rd Qu.       Max. 
#> -4.018e-02 -1.412e-02 -7.721e-05 -2.699e-04  1.130e-02  6.012e-02
with(paired, table(PCM = Estimate_pcm >= 2.5, GMFRM = Estimate_gmfrm >= 2.5))
#>        GMFRM
#> PCM     FALSE TRUE
#>   FALSE    22    0
#>   TRUE      0   26
```

The cut of 2.5 is illustrative. The scores are model expectations
evaluated at each person’s primary ability estimate. Check how many
people have available scores in both models before interpreting the
table. It shows changes in the point decisions. It does not estimate
error rates or attribute the changes to slopes alone, since both models
recalibrate the other parameters.

### Score new people with a saved fit

In 0.3.2, keep the complete fit to score new people against the same
calibration. Supply the original facet columns, known rubric levels, and
observed category scores. The example gives a new ID to one rating
pattern from the bundled data to demonstrate the input format.

``` r

fit_file <- tempfile(fileext = ".rds")
saveRDS(dual, fit_file)
new_ratings <- ratings[ratings$Person == ratings$Person[1L], ]
new_ratings$Person <- "New-01"
predict(readRDS(fit_file), newdata = new_ratings, type = "wle")
#>   Person  Estimate        SE    Status
#> 1 New-01 0.6813057 0.3233523 converged
```

The WLE and its SE condition on the saved calibration. Before using them
for a new cohort, check comparability of the rubric and the known levels
and review anchor displacement where applicable. This use of a saved fit
retains its original data. The 0.3.1 compact calibration file and its
new-person EAP scoring API are described in the [archived calibration
guide](https://github.com/Ryuya-dot-com/mfrmr/blob/v0.3.2/website-archive/articles/mfrmr-portable-calibration.Rmd).

## Explore the probability of reaching a rubric category

[Compare GMFRM probability
surfaces](https://ryuya-dot-com.github.io/mfrmr/articles/probability-surfaces.md)
to choose a rater, a criterion and a score event independently in two
panels. For example, hold Content fixed to compare two raters, then hold
the rater fixed and compare the probability of exactly 3 with the
probability of at least 3.

For the shared-step RSM, how does the probability of a score of 3 or 4
on Content change with both person ability and rater severity? The
horizontal axes below are ability and severity in logits. The vertical
axis is a conditional probability. The lines show the calibrated raters.
Intermediate severity values describe hypothetical raters under this
RSM. Holding the criterion fixed, increasing severity by one logit has
the same effect as reducing ability by one logit. This construction
assumes unit discrimination and shared steps. To inspect the fitted
curves at calibrated conditions for other models, use
`plot(wf, type = "category_curves", newdata = ...)`.

``` r

# Requires the optional plotly package. Reuse the JML calibration of example_core.
fit <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))$fit
raters <- subset(fit$facets, Facet == "Rater")
ability <- seq(-3, 3, length.out = 61)
severity <- sort(unique(c(seq(min(raters$Estimate), max(raters$Estimate),
                              length.out = 31), raters$Estimate)))
grid <- expand.grid(ability = ability, severity = severity)
context <- data.frame(Rater = raters$Level[1], Criterion = "Content")
prob <- predict(fit, newdata = context[rep(1, nrow(grid)), ],
                theta = grid$ability - grid$severity + raters$Estimate[1], type = "probs")
z <- t(matrix(rowSums(prob[, c("3", "4")]), nrow = length(ability)))
hover <- paste0("Content · Score ≥ 3<br>Person ability: %{x:.2f} logits",
                "<br>Rater severity: %{y:.2f} logits<br>Probability: %{z:.1%}")
surface <- plotly::plot_ly(x = ability, y = severity, z = z, type = "surface",
  hovertemplate = paste0(hover, "<extra>RSM scenario</extra>"),
  showscale = FALSE, opacity = 0.8)
for (i in seq_len(nrow(raters))) {
  surface <- plotly::add_trace(surface, inherit = FALSE, type = "scatter3d",
    mode = "lines", x = ability, y = rep(raters$Estimate[i], length(ability)),
    z = z[match(raters$Estimate[i], severity), ], name = raters$Level[i],
    hovertemplate = paste0(hover, "<extra>%{fullData.name}</extra>"))
}
plotly::layout(surface, scene = list(xaxis = list(title = "Person ability (logits)"),
  yaxis = list(title = "Rater severity (logits)"),
  zaxis = list(title = "P(score >= 3)", range = c(0, 1))))
```

## Read GMFRM discrimination and predicted responses

If a slope is printed with a missing standard error, see [When can
ratings identify a discrimination
slope?](https://ryuya-dot-com.github.io/mfrmr/articles/gmfrm-slope-boundaries.md)
for three small examples and how to interpret each result.

The **Generalized Many-Facet Rasch Model (GMFRM)** extends the
constant-discrimination many-facet Rasch model by estimating slopes,
following the terminology of [Uto and Ueno
(2020)](https://doi.org/10.1007/s41237-020-00115-7). Use
`model = "GPCM"` and specify the discrimination facets in `slope_facet`.
Choose a facet for its own category steps (many-facet GPCM) or
`step_facet = "Common"` for a shared ladder on a common rubric
(many-facet RS-GPCM).

The slope plot shows each estimated slope relative to one, with
intervals when calibration supports them. With two discrimination
families, read the facets separately. The response model uses the
product of the applicable slopes. The discrimination column of FACETS
Table 7 is a diagnostic obtained after calibration. GPCM estimates
slopes jointly with the other parameters.

``` r

plot(gpcm, type = "slopes")
```

![](mfrmr-assessment_files/figure-html/fitted-contexts-1.png)

``` r

plot(gpcm, type = "category_curves",
     newdata = data.frame(Rater = c("R01", "R04"), Criterion = "Content"))
```

![](mfrmr-assessment_files/figure-html/fitted-contexts-2.png)

These category curves condition on the displayed rater and criterion.
They use their fitted locations, steps and all applicable slopes. A
change of context can change more than discrimination. For a GMFRM with
discrimination by two facets, specify both names in `slope_facet` and
use the same `newdata` interface. With rater and criterion slopes, the
product gives every rater the same ratio of slopes for any two criteria.
The rater slope estimates overall differences in discrimination. A rater
who persistently distinguishes performances less well in one domain can
require separate domain fits and a review of the original ratings. For a
cohort comparison, specify `dff_group` with a suitable method. The
default split likelihood test requires a supported RSM/PCM calibration.
The fixed calibration `"raju_welch"` group screen can be requested
explicitly for GPCM and answers a different question. See
[`?analyze_dff`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md).

## See what additional ratings buy

The conventional `plot(wf, type = "dstudy")` shows how a coefficient
changes as one facet count increases. The frontier view uses total
ratings per person on the horizontal axis so that allocations can be
compared at equal workload. Restrict the candidate grid to plans under
consideration. Here we consider one to five raters and two to four
criteria.

``` r

planning <- step_mfrm_gtheory(common, target_g = 0.80, target_phi = 0.85,
                             d_study_grid = expand.grid(Rater = 1:5, Criterion = 2:4))
plot(planning, type = "dstudy_frontier")
```

![](mfrmr-assessment_files/figure-html/frontier-1.png)

Points show allocations. The step line rises whenever a higher point
projection becomes achievable within the rating count. A label shows the
allocation with the highest projection at the smallest count meeting the
target in that panel. `tidy(planning, "d_study")` provides the full
comparison. Treat small gaps as point estimates, and check staffing and
rubric coverage before deciding. D-Study counts for nested facets are
per parent level.

## Read domain discrimination and subscore dependability

Suppose a rubric reports two subscores, the mean of Content and
Organization and the mean of Language and Accuracy. Define the domains
from the rubric before looking at the slopes. In the bundled
`example_core` data, each `Person`–`Rater` pair has one score on each of
the four criteria. Keep those scores in separate rows for the GMFRM.

``` r

domains <- list(ContentOrganization = c("Content", "Organization"),
                LanguageAccuracy = c("Language", "Accuracy"))

fit_criterion_slopes <- function(data, points = 31L) {
  fit_mfrm(data, "Person", c("Rater", "Criterion"), "Score",
           model = "GPCM", method = "MML", step_facet = "Common",
           slope_facet = "Criterion",
           spec = list(gpcm_mml_identification = "unconstrained_slopes",
                       slope_type = "ability_only",
                       noncenter_facet = c("Person", "Criterion")),
           control = list(mml_integration = "adaptive", quad_points = points))
}

pooled <- fit_criterion_slopes(ratings)
by_domain <- lapply(domains, function(criteria) {
  fit_criterion_slopes(ratings[ratings$Criterion %in% criteria, ])
})
fits <- c(list(Pooled = pooled), by_domain)
vapply(fits, function(fit) summary(fit)$readiness$status, character(1))
#>              Pooled ContentOrganization    LanguageAccuracy 
#>             "ready"             "ready"             "ready"
lapply(fits, function(fit) fit$slopes[c("Level", "Estimate", "ModelSE")])
#> $Pooled
#>          Level  Estimate   ModelSE
#> 1     Accuracy 0.8802090 0.1474991
#> 2      Content 0.9169468 0.1531756
#> 3     Language 1.2140590 0.1861104
#> 4 Organization 0.8999854 0.1494263
#> 
#> $ContentOrganization
#>          Level  Estimate   ModelSE
#> 1      Content 1.0373105 0.1799857
#> 2 Organization 0.9363035 0.1685322
#> 
#> $LanguageAccuracy
#>      Level  Estimate   ModelSE
#> 1 Accuracy 0.7503169 0.1443851
#> 2 Language 1.2004297 0.1986280
```

All three models use a fixed standard-normal ability distribution and
allow criterion slopes to vary on that scale. The pooled fit estimates
one ability for the full rubric. Each domain fit estimates ability using
only the criteria assigned to it. If a calibration needs review, read
the reasons in `summary(fit)$readiness` for that fit before interpreting
its slopes. Interpret slopes in relation to the ability used in that
fit. Separate fits have separate ability scales. Report a difference in
subscores on the original rubric scale under a common reference rating
plan when that difference is the quantity of interest.

When a slope would change the decision, check sensitivity to the
integration rule as well as the calibration status. For example, refit
with more adaptive quadrature points and inspect how much the estimates
change. One simulation dataset returned successful calibration status
under both rules, yet the mean domain slope was 1.32 with 65 fixed
points and 1.57 with 31 adaptive points. An independent integration
check supported the adaptive result for that dataset.

``` r

pooled_finer <- fit_criterion_slopes(ratings, points = 55L)
summary(pooled_finer)$readiness
#> $ready
#> [1] TRUE
#> 
#> $status
#> [1] "ready"
#> 
#> $reason_codes
#> character(0)
merge(pooled$slopes[c("Level", "Estimate")],
      pooled_finer$slopes[c("Level", "Estimate")],
      by = "Level", suffixes = c("_31_points", "_55_points"))
#>          Level Estimate_31_points Estimate_55_points
#> 1     Accuracy          0.8802090          0.8802090
#> 2      Content          0.9169468          0.9169468
#> 3     Language          1.2140590          1.2140590
#> 4 Organization          0.8999854          0.8999854
max(abs(fitted(pooled, type = "probs") - fitted(pooled_finer, type = "probs")))
#> [1] 7.064349e-12
```

For the multivariate G-Study, compute the two observed subscores for
each person–rater pair. The example uses a 60% and 40% composite. For
other data, use your rubric’s scoring rule for missing criteria. Here
[`rowMeans()`](https://rdrr.io/r/base/colSums.html) requires both scores
in a domain, and the G-Study reports any incomplete rows it omits.
Include the task in the pairing and G-Study design if the same person
and rater contribute multiple tasks.

``` r

wide <- stats::reshape(ratings[c("Person", "Rater", "Criterion", "Score")],
                       idvar = c("Person", "Rater"), timevar = "Criterion",
                       direction = "wide")
for (domain in names(domains)) {
  wide[[domain]] <- rowMeans(wide[paste0("Score.", domains[[domain]])])
}
multivariate <- step_mfrm_gtheory(wf, g_data = wide, g_facets = "Rater",
                                 g_scores = names(domains), g_weights = c(.6, .4))
tables <- summary(multivariate)$report_tables
tables[["Subscore generalizability"]][c("Score", "G", "Phi")]
#>                 Score         G       Phi
#> 1 ContentOrganization 0.8128267 0.8028766
#> 2    LanguageAccuracy 0.8251814 0.8112034
components <- tables[["Subscore variance-covariance components"]]
person_components <- components[components$Component == "Person", ]
person_components[c("ScoreA", "ScoreB", "Estimate", "CovarianceStatus")]
#>                ScoreA              ScoreB  Estimate   CovarianceStatus
#> 1 ContentOrganization ContentOrganization 0.3098035 invalid_covariance
#> 2    LanguageAccuracy ContentOrganization 0.3426603 invalid_covariance
#> 3    LanguageAccuracy    LanguageAccuracy 0.3739103 invalid_covariance
plot(multivariate, type = "gstudy")
```

![Generalizability and dependability of the two subscores and their
weighted composite at the observed rating
counts.](mfrmr-assessment_files/figure-html/multivariate-1.png)

Read `G` for relative standing and `Phi` for a fixed standard under the
declared design. The composite uses the covariance within each
component, so its coefficients need not equal the weighted mean of the
subscore coefficients. The person component describes how universe
scores vary together. If its covariance matrix is valid and the two
person variances are positive, use
`stats::cov2cor(multivariate$gtheory$vcov_components[["Person"]])` for
the person-component correlation. In these ratings the reported matrix
is invalid, so the correlation is unavailable. The subscore coefficients
are available and address the precision of each subscore. The full
report shows both results through `render_mfrm_report(multivariate)`.

In a simulation where a speaking rubric had a distinct pronunciation and
fluency domain, its mean slope was about two-thirds of the content
domain’s slope on the pooled scale. The mean slopes were similar when
estimated within their own domains, and the pronunciation and fluency
`G` was about 0.92 in the no-halo conditions. When the simulation
instead lowered the true slopes on a shared ability, both the
within-domain slopes and `G` were lower. A small pooled slope warrants
review of domain precision and the intended construct before removing or
downweighting a criterion. These patterns do not supply cutoffs for
diagnosing multidimensionality.

For planning the number of raters,
`plot(multivariate, type = "dstudy_frontier")` projects dependability
for the declared composite. For a particular subscore, run
[`step_mfrm_gtheory()`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_gtheory.md)
for that score on the same complete rating rows.

## References

- Brennan, R. L. (2001). *Generalizability Theory*. Springer.
  <doi:10.1007/978-1-4757-3456-0>
- Eckes, T. (2015). *Introduction to Many-Facet Rasch Measurement*.
  Peter Lang. <doi:10.1007/978-3-662-45601-5>
- Linacre, J. M. (1989). *Many-Facet Rasch Measurement*. MESA Press.
