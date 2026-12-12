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

## Check missing ratings and score spread

The operational example has 282 scores and no missing score fields. The
assignment roster identifies six more ratings that were due. Use the
actual roster for incomplete designs. A rater who was never assigned a
performance contributes no missing cell for that performance.

``` r

field <- load_mfrmr_data("example_operational")
roster <- load_mfrmr_data("example_operational_design")
review <- describe_mfrm_data(field, "Person", c("Rater", "Criterion"), "Score",
                             expected_design = roster)
subset(review$missing_by_level, Facet == "Rater",
       select = c(Level, InputRows, MissingScores, ExpectedCells, AbsentCells,
                  ExcludedCells, MissingExpectedRate))
#>   Level InputRows MissingScores ExpectedCells AbsentCells ExcludedCells
#> 1   R01        47             0            48           1             0
#> 2   R02        56             0            57           1             0
#> 3   R03        50             0            51           1             0
#> 4   R04        47             0            48           1             0
#> 5   R05        44             0            45           1             0
#> 6   R06        38             0            39           1             0
#>   MissingExpectedRate
#> 1          0.02083333
#> 2          0.01754386
#> 3          0.01960784
#> 4          0.02083333
#> 5          0.02222222
#> 6          0.02564103
```

Each rater is short one rating. This represents a larger fraction of the
workload for a rater assigned 39 ratings than for one assigned 57.
`AbsentCells` counts planned cells without matching rows.
`ExcludedCells` counts planned cells with entries but no usable rating.
A repeat can supply the score for a cell even if one entry is missing.
The criterion breakdown counts the same assignments, so do not add its
totals to the rater totals.

Inspect score spread within a criterion so that differences across
criteria are easier to spot. Here we use the saved calibration of these
same ratings.

``` r

field_fit <- readRDS(system.file("examples", "operational-mml.rds",
                                 package = "mfrmr"))$fit
patterns <- summary(diagnose_mfrm(field_fit), rater_facet = "Rater",
                    criterion_facet = "Criterion")$rating_patterns
subset(patterns$by_criterion, Criterion == "Content")
#>    Level Criterion Persons RatingRows AtMinimum AtMaximum RowsWith3Plus
#> 1    R01   Content      15         15         0         5            15
#> 4    R02   Content      19         19         1         5            19
#> 7    R03   Content      17         17         4         1            17
#> 10   R04   Content      15         15         3         1            15
#> 13   R05   Content      15         15         1         3            15
#> 16   R06   Content      13         13         2         1            13
#>    BottomTwo TopTwo BottomTwoPercent TopTwoPercent   SDScore
#> 1          4     11         26.66667      73.33333 0.7988086
#> 4          8     11         42.10526      57.89474 0.9176629
#> 7          9      8         52.94118      47.05882 0.9195587
#> 10         8      7         53.33333      46.66667 0.8997354
#> 13         7      8         46.66667      53.33333 0.8997354
#> 16         8      5         61.53846      38.46154 0.8548504
#>    ResidualExpectedCorrelation CorrelationPersons CorrelationRows      Status
#> 1                   0.10981647                 15              15 descriptive
#> 4                  -0.03259852                 19              19 descriptive
#> 7                   0.23976542                 17              17 descriptive
#> 10                 -0.14130563                 15              15 descriptive
#> 13                  0.34928536                 15              15 descriptive
#> 16                 -0.03196859                 13              13 descriptive
```

Compare the SD and endpoint counts with the number of people rated. A
negative correlation between residuals and fitted scores can occur when
a rater compresses the scale. The distribution of performances,
estimation of person scores and model fit can also affect this
correlation. Review shared performances and the rubric before drawing
conclusions.

## Compare residual patterns under the observed assignment

Could the fitted single-ability model produce a contrast this large with
the same people assigned to the same raters? Keep the observed rating
rows, draw new abilities and scores from the fitted model, then refit
before computing the first residual eigenvalue. This is available for
additive MML rating scale and partial credit models. The default runs no
simulations.

``` r

pc <- diagnose_mfrm(field_fit, pca_reps = 99L, pca_seed = 11L,
                    rater_facet = "Rater", criterion_facet = "Criterion")
#> Warning: Some residual PCAs were unavailable. See pca_reference for usable
#> counts and reasons.
ref <- summary(pc)$pca_reference
ref[, c("Facet", "Eigenvalue", "Attempted", "Ready", "Usable",
        "Median", "Upper95", "UpperTail")]
#>       Facet Eigenvalue Attempted Ready Usable   Median  Upper95 UpperTail
#> 1     Rater         NA        99    99      0       NA       NA        NA
#> 2 Criterion   1.517579        99    99     99 1.487022 1.696032      0.36
ref$Reason[ref$Facet == "Rater"]
#> [1] "Residual correlations are unavailable for one or more columns or pairs. Check shared-person counts and residual variation; missing correlations are not replaced with zero."
criteria <- pc$residual_pca_by_facet$Criterion
criteria$pca$contribution[, 1]
#>      Content     Language Organization 
#>    37.914671     5.142542    56.942787
plot(pc, type = "residual_pca", facet = "Criterion")
```

![](mfrmr-workflow_files/figure-html/unnamed-chunk-5-1.png)

The warning here concerns rater pairs with insufficient shared
information. The criterion contrast is still available. Its loadings
show which criteria move together. The percentages show how much each
criterion contributes to that contrast. Inspect actual ratings and the
rubric before proposing a separate ability.

Use more draws for a precise comparison. With 999 usable draws a tail
frequency near 5% has a Monte Carlo standard error of about 0.7
percentage points. Compare `Usable` with `Attempted` for each grouping.
A low success rate can distort the reference distribution. The
simulations condition on the retained rows and cannot determine why
scores are missing.

For an external PCA check, use `criteria$residual_matrix` with
unit-scaled variables when every cell is finite and each column varies.
Automatic column-mean imputation can turn unassigned rater cells into
artificial observations and change the comparison.

## Compare ratings on the same performance

A rater’s impression of one essay can carry over from one criterion to
another. Averaging over raters can hide this pattern. For two criteria,
compare the residuals from the same rater with residuals from different
raters on the very same essays. Each eligible essay has equal weight,
even when some have more raters. For repeated essays, include the essay
identifier in `unit`. Matching already uses any other base facets.

``` r

paired <- summary(pc)$rating_patterns
paired$residual_pairs[, c("CriterionA", "CriterionB", "MatchedPersons",
                         "SameRater", "OtherRater", "Gap")]
#>   CriterionA   CriterionB MatchedPersons    SameRater  OtherRater         Gap
#> 1    Content     Language             44  0.004812176 -0.25089969  0.25571186
#> 2    Content Organization             44 -0.233142400 -0.27412771  0.04098531
#> 3   Language Organization             44 -0.231407067 -0.02868821 -0.20271886
paired$residual_gap
#>   Pairs UsablePairs        Gap Requested Attempted Converged Ready Usable
#> 1     3           3 0.03132611        99        99        99    99     99
#>        Median   Upper95 AtLeastObserved UpperTail Reason
#> 1 -0.03178115 0.1475243              28      0.29
```

Check both the individual pairs and their mean. Here the content and
language pair has a positive gap, while the language and organization
pair has a negative gap. Their contributions partly cancel. The mean
comparison uses the same simulated refits as the PCA. A gap near zero
cannot rule out local dependence. A large positive gap calls for review
of the shared performances and scoring process. It cannot establish the
cause or identify an individual rater.

If only one rater scores each essay, there is no matched comparison. The
table retains the counts and explains unavailable values. When the panel
has few double ratings, a small number of essays can dominate the
result. Check which essays received a second rating before generalizing
to the full cohort.

## Fit IRT models without raters

For a vocabulary test with one response per person and item, supply
`facets = "Item"`. The person column is separate. A rater column is
unnecessary. If several raters scored the same response, keep their
identifiers when modeling those ratings. Removing the column would leave
repeated observations of the same person and item.

### Binary items

Here 400 people answer eight questions. An omitted response would be
missing, whereas zero means an incorrect answer. With two categories the
single centered step is zero, so `"RSM"` gives a Rasch model.

``` r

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
#>   Level     Estimate   ModelSE
#> 1    I1 -1.504868166 0.1211615
#> 2    I2 -0.908276532 0.1083694
#> 3    I3 -0.365557145 0.1028928
#> 4    I4 -0.084839656 0.1021239
#> 5    I5  0.008355469 0.1021647
#> 6    I6  0.645964467 0.1063636
#> 7    I7  0.827896709 0.1088404
#> 8    I8  1.381324854 0.1201001
```

The estimates are item difficulties in logits. A larger difficulty means
a lower probability of success at a given ability. With the default
origin, the eight item locations average zero. Conditional maximum
likelihood (CML) conditions on the person’s total score. Use marginal
maximum likelihood (MML) if the question concerns the normal ability
distribution.

### Ordered scores

Suppose each item instead awards one point per correct part out of
three. The simulated parts share a success probability within each
person and item. Compare a shared set of steps (RSM) with steps
estimated separately for each item (PCM).

``` r

points <- responses
points$Score <- rbinom(nrow(points), 3, plogis(eta))
rsm <- fit_mfrm(points, "Person", "Item", "Score", model = "RSM",
                method = "MML", rating_min = 0, rating_max = 3)
pcm <- fit_mfrm(points, "Person", "Item", "Score", model = "PCM",
                step_facet = "Item", method = "MML", rating_min = 0, rating_max = 3)
rsm$steps[, c("Step", "Estimate")]
#>     Step   Estimate
#> 1 Step_1 -1.1110219
#> 2 Step_2  0.0293147
#> 3 Step_3  1.0817072
subset(pcm$steps, ScaleLevel == "I1", select = c(Step, Estimate))
#>     Step   Estimate
#> 1 Step_1 -1.5121075
#> 2 Step_2  0.3246792
#> 3 Step_3  1.1874283
```

The PCM step estimates are centered within each item. Add the item’s
location to each of its steps to obtain the ability at which two
adjacent categories are equally likely. The RSM uses the same centered
steps for every item. Specify the intended category limits even if an
endpoint is absent from a sample.

### Estimating item discrimination

To fit a two-parameter logistic model (2PL) or a generalized partial
credit model (GPCM) on a standard normal ability scale, fix the mean and
SD and allow all item difficulties and slopes to vary. In this example
the generating slopes equal one. Sampling variation makes the estimated
slopes differ even when the generating slopes are equal.

``` r

scale_spec <- list(noncenter_facet = "Item",
                   gpcm_mml_identification = "unconstrained_slopes")
two_pl <- fit_mfrm(responses, "Person", "Item", "Score", model = "GPCM",
                   method = "MML", step_facet = "Item", slope_facet = "Item",
                   population_sd = 1, spec = scale_spec, rating_min = 0, rating_max = 1)
gpcm <- fit_mfrm(points, "Person", "Item", "Score", model = "GPCM",
                 method = "MML", step_facet = "Item", slope_facet = "Item",
                 population_sd = 1, spec = scale_spec, rating_min = 0, rating_max = 3)
two_pl$slopes[, c("Level", "Estimate", "ModelSE")]
#>   Level  Estimate   ModelSE
#> 1    I1 0.9974912 0.2435031
#> 2    I2 0.6905228 0.1847641
#> 3    I3 0.6934955 0.1755316
#> 4    I4 0.7739881 0.1862126
#> 5    I5 1.0679580 0.2316363
#> 6    I6 0.9106547 0.2090032
#> 7    I7 0.9277064 0.2119767
#> 8    I8 1.0923522 0.2546684
predict(gpcm, data.frame(theta = 0, Item = "I1"), type = "probs")
#>                0         1         2         3
#> [1,] 0.006982057 0.1183699 0.3578828 0.5167652
```

The final row gives the probability of each score from 0 to 3 at ability
zero. For a binary item with discrimination `a` and difficulty `b`, the
success probability is `plogis(a * (theta - b))`. The polytomous version
uses adjacent-category logits. It does not fit the cumulative graded
response model.

When checking another calibration, match item order, category limits,
the estimation method, the origin and unit of the ability scale, and the
scoring rule. For instance, if the other software sets the ability mean
to zero, subtract the estimated population mean from both item locations
and EAP scores of a centered Rasch MML fit. Compare easiness parameters
after reversing their signs. CML and MML can differ on the same sample.

With few responses and low discrimination, item difficulty can be poorly
determined. Check `summary(two_pl)$readiness` and the slope uncertainty
before using an item difficulty interval. A finite Wald interval can
miss the intended coverage. For a selected difficulty, compare
`confint(two_pl, parm = "Item:I1", se_type = "profile")`. A missing
limit means that the fit did not establish that endpoint. Keep the
original estimate and inspect the response counts and the other limit.

## Which items contribute information at the cut?

Suppose a program uses a cut of zero logits. A test can be precise near
that cut yet less precise for stronger or weaker candidates. Inspect
each item at the same ability, including the SE for the remaining seven
items.

``` r

precision <- compute_information(two_pl, c(-3, 3), 61L, by = "Item")
subset(precision$test_information, Theta == 0)
#>    Theta Information        SE ExpectedScore
#> 31     0    1.339984 0.8638736      3.905823
subset(precision$level_information, Theta == 0,
       select = c(Level, Information, InformationShare, SEWithout))
#>     Level Information InformationShare SEWithout
#> 241    I1   0.1459697       0.10893393 0.9151562
#> 242    I2   0.1007256       0.07516928 0.8982952
#> 243    I3   0.1173469       0.08757335 0.9043806
#> 244    I4   0.1496874       0.11170834 0.9165843
#> 245    I5   0.2849601       0.21265937 0.9735738
#> 246    I6   0.1845653       0.13773696 0.9303156
#> 247    I7   0.1787320       0.13338367 0.9279761
#> 248    I8   0.1779969       0.13283510 0.9276825
plot(precision, type = "level_information")
```

![](mfrmr-workflow_files/figure-html/item-precision-1.png)

The contributions sum to the test information at each ability. For one
binary response, the contribution is the squared discrimination times
the variance of the response. Conditional SE is the reciprocal square
root of the remaining information and assumes fixed item parameters and
independent responses given ability. It can be large where little
information remains. Removing the final item leaves SE undefined.

``` r

plot(precision, type = "ccc")
```

![](mfrmr-workflow_files/figure-html/item-probabilities-1.png)

The higher category gives the probability of a correct answer. With
`by = "Item"` the curves use calibrated item difficulties. Without `by`,
the category plot shows reference curves at zero facet locations. With
`by = "Rater"`, each curve averages the probabilities over the rater’s
assigned contexts, weighted by their counts. Use `rating_plan` to
evaluate one examinee’s assignment when plans differ.

## Would removing one rater change the decision?

The previous curves describe a plan before observing responses. To check
actual decisions, freeze a calibration and omit all ratings by each
examiner in turn. Here we reuse the example ratings to illustrate a
sensitivity check. The same function accepts a new cohort.

``` r

pilot <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score", method = "MML")
bundle <- mfrm_calibration_bundle(pilot, "pilot-v1")
check <- score_mfrm_bundle(bundle, ratings, leave_one_out = "Rater", cut_scores = 0)
check$influence_summary
#>   Facet Level Affected Comparable Unavailable MeanAbsChange MaxAbsChange Higher
#> 1 Rater   R01       48         48           0     0.1504618    0.6071492      0
#> 2 Rater   R02       48         48           0     0.1294843    0.4431945      0
#> 3 Rater   R03       48         48           0     0.1696819    0.4606095      2
#> 4 Rater   R04       48         48           0     0.1784584    0.4940039      1
#>   Lower Changed
#> 1     1       1
#> 2     2       2
#> 3     1       3
#> 4     3       4
subset(check$influence, !Comparable | DecisionChanged,
       select = c(Level, Person, BaselineEstimate, Estimate, Change, Status))
#>     Level Person BaselineEstimate      Estimate      Change    Status
#> 17    R01   P017       0.16616258 -0.1921400299 -0.35830261 converged
#> 60    R02   P012       0.07561912 -0.2702325993 -0.34585172 converged
#> 83    R02   P035       0.07561912 -0.0309671379 -0.10658626 converged
#> 112   R03   P016      -0.10444797  0.0447540436  0.14920201 converged
#> 125   R03   P029       0.07561912 -0.0749925972 -0.15061172 converged
#> 135   R03   P039      -0.01449231  0.0447540436  0.05924636 converged
#> 155   R04   P011       0.25741964 -0.1191798645 -0.37659950 converged
#> 179   R04   P035       0.07561912 -0.0001383195 -0.07575744 converged
#> 181   R04   P037       0.07561912 -0.1191798645 -0.19479899 converged
#> 183   R04   P039      -0.01449231  0.1198413653  0.13433368 converged
```

The comparison uses weighted likelihood estimates (WLE) on both sides,
even if the pilot reported posterior means. A positive change means that
the estimate increased after deletion. For P035, omitting R04 places the
estimate just below zero. The unrounded value governs classification.
Equality goes into the higher category. With several ordered cut points,
`Higher` and `Lower` count people, including each person only once per
omission even if they crossed multiple cuts.

Only people scored by the omitted examiner enter that row’s counts. If a
person loses every rating, `Status` is `"no_usable_ratings"` and the
comparison is unavailable. Inspect both the remaining evidence and the
scoring record before taking action. A change can arise from ordinary
response variation. This check keeps all calibrated parameters fixed.
For the effect of a shared person’s ratings on an estimated rater
contrast, use `mfrm_contrasts(..., leave_one_out = "shared")` instead.

## Which scores could benefit from an additional rating?

Suppose a second judge can read only some of the essays. Keep the first
judge’s marks and predict the effect of four more marks on the same
essay. Use a fixed calibration and a population distribution appropriate
to the people being scored. Here the ability grid approximates a
standard normal population and zero logits is an illustrative cut.

``` r

first <- unique(ratings[ratings$Rater == "R01", c("Rater", "Criterion")])
second <- transform(first, Rater = "R04")
grid <- seq(-5.475, 5.475, by = 0.05)
paired <- classification_table(pilot, first, additional_plan = second,
    cut_scores = 0, theta = grid, theta_weights = dnorm(grid))$additional
paired$marginal
#>   ErrorBefore ErrorAfter  Corrected   Worsened         Up       Down   Changed
#> 1   0.1712524   0.128443 0.07904453 0.03623516 0.06208135 0.05319834 0.1152797
#>   ErrorReduction    Status SourceStatus OverBefore UnderBefore  OverAfter
#> 1     0.04280938 available        ready 0.08866628  0.08258611 0.07170309
#>   UnderAfter
#> 1 0.05673993
paired$by_score[, c("RawSum", "WLE", "Changed", "Corrected", "Worsened",
                    "ErrorReduction")]
#>    RawSum        WLE      Changed    Corrected     Worsened ErrorReduction
#> 1       4 -3.5512095 3.302602e-08 1.795612e-08 1.506990e-08   2.886220e-09
#> 2       5 -2.3530453 4.285705e-06 2.364751e-06 1.920954e-06   4.437970e-07
#> 3       6 -1.7329741 1.742019e-04 9.805240e-05 7.614952e-05   2.190288e-05
#> 4       7 -1.2759411 3.062407e-03 1.771328e-03 1.291079e-03   4.802494e-04
#> 5       8 -0.8905260 2.694396e-02 1.618448e-02 1.075948e-02   5.425004e-03
#> 6       9 -0.5391648 1.300640e-01 8.235126e-02 4.771272e-02   3.463854e-02
#> 7      10 -0.2005660 3.715041e-01 2.529323e-01 1.185718e-01   1.343605e-01
#> 8      11  0.1411486 3.175145e-01 2.287068e-01 8.880774e-02   1.398991e-01
#> 9      12  0.5016955 9.849892e-02 6.682537e-02 3.167356e-02   3.515181e-02
#> 10     13  0.9018753 1.658129e-02 1.076276e-02 5.818527e-03   4.944238e-03
#> 11     14  1.3784421 1.290706e-03 8.110002e-04 4.797054e-04   3.312947e-04
#> 12     15  2.0217609 3.355220e-05 2.057773e-05 1.297446e-05   7.603268e-06
#> 13     16  3.2457506 0.000000e+00 0.000000e+00 0.000000e+00   0.000000e+00
```

Find the first judge’s raw total in the table. The paired calculation
uses WLE decisions at each possible total. A second rating can correct a
mistake or introduce one. Subtracting the second probability from the
first gives the expected reduction in error for that score. A change of
category alone does not establish an improvement. A negative value
indicates an expected increase in errors under the stated rule.

For a different assignment or a missing mark, specify the cells actually
observed as the first plan. These forecasts assume that ratings are
independent conditional on ability. A shared impression across criteria
or a tendency to omit low scores can invalidate the prediction. Check
the rubric and actual assignment before using it to allocate reviews.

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
#>   Converged: TRUE (12 iter, max|grad| = 2.58e-14, 0.0470 s) | LogLik = -900.0289 | AIC = 1816.06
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

![](mfrmr-workflow_files/figure-html/unnamed-chunk-11-1.png)

``` r

plot(fit_gpcm, type = "slopes", palette = "monochrome")
```

![](mfrmr-workflow_files/figure-html/unnamed-chunk-11-2.png)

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
#>               Component     Estimate        SD    ModelSE SandwichSE AtBoundary
#> 1        PopulationMean -0.003198402        NA 0.15119014 0.15081979      FALSE
#> 2        PersonVariance  0.964916127 0.9823014 0.24971225 0.19583152      FALSE
#> 3 TestletVariance:Rater  0.040015447 0.2000386 0.06227811 0.05707378      FALSE
fit$readiness
#> $ready
#> [1] TRUE
#> 
#> $status
#> [1] "ready"
#> 
#> $reason_codes
#> NULL
# Example input for a new person assessed on two criteria by a known judge.
new_ratings <- data.frame(Person = "new-01", Rater = "R01",
                          Criterion = c("Content", "Organization"), Score = c(2, 1))
predict(fit, newdata = new_ratings, type = "person")
#>   Person ObsCount  Estimate        SD     Lower     Upper    LogLik
#> 1 new-01        2 -1.057762 0.6833567 -2.397116 0.2815928 -2.844653
predict(fit, newdata = new_ratings, type = "fair_score")
#>   Person ObsCount Estimate   PlugIn    Lower    Upper
#> 1 new-01        2 1.872965 1.828151 1.285125 2.700944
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

### Would the same people cross a cut?

After examining residuals, compare the two calibrations on the same
ratings. Here `pilot` is the additive MML calibration above. We
illustrate a cut of zero logits and a tolerance of 0.30 logits for the
rater contrast. Use the assessment’s own thresholds for operational
decisions.

``` r

sensitivity <- compare_mfrm(pilot, fit, cut_scores = c(pass = 0),
    facet_contrasts = list(pair = c(R01 = 1, R02 = -1)), tolerance = .30)
sensitivity$score_summary
#>   Total Comparable Unavailable MeanAbsChange MaxAbsChange FirstMeanSD
#> 1    48         48           0   0.008047438   0.01906906   0.3126137
#>   SecondMeanSD Changed
#> 1     0.328249       0
sensitivity$classification
#>   Label CutScore Total Comparable Unavailable Up Down Changed StableBelow
#> 1  pass        0    48         48           0  0    0       0          23
#>   StableAbove
#> 1          25
subset(sensitivity$persons, !Comparable | DecisionChanged)
#>  [1] Person          ObsCount        FirstEAP        SecondEAP      
#>  [5] Change          FirstSD         SecondSD        Comparable     
#>  [9] SecondCategory  FirstCategory   DecisionChanged
#> <0 rows> (or 0-length row.names)
sensitivity$contrasts[, c("Contrast", "FirstLower", "FirstUpper",
                          "SecondLower", "SecondUpper", "DecisionChanged")]
#>   Contrast FirstLower FirstUpper SecondLower SecondUpper DecisionChanged
#> 1     pair -0.1371917   0.386061  -0.1490288   0.4036051           FALSE
```

A positive change means the second model gives a higher estimate.
Inspect both posterior SDs even if few people change categories.
Equality at a cut counts in the higher category. The counts describe how
the model affects the decision. The ratings alone cannot tell us whether
a changed decision is more accurate. Check both contrast statuses before
interpreting a change in the interval decision. A missing flag means
that comparison was unavailable.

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
    [`format_mfrm_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/format_mfrm_table.md).
  - Figures omit titles, subtitles and captions by default. With
    `p <- plot(fit, type = "wright")`, use
    `p + ggplot2::labs(title = "Writing assessment", caption = "First session")`
    to add your own text. For a workflow, set `draw = FALSE` before
    editing.
  - In `plot(fit, type = "category_curves")`, colour, shape and line
    type identify the same category. Add
    `ggplot2::labs(colour = "Score", shape = "Score", linetype = "Score")`
    to rename the shared legend without changing the plotted values. Use
    `NULL` for all three titles to keep the keys alone.
  - A person with a finite ability and Fair(M) can have unavailable
    Infit. The `"persons"` plot marks this separately. The `"qc"` person
    panel uses ability and Outfit, so it can still display that person.
  - In a diagnosed workflow, `plot(wf, type = "raters")` shows Infit and
    the workflow’s diagnostic flags. With
    `plot(wf, type = "raters", fit_statistic = "both", draw = FALSE)`,
    inspect Infit and Outfit separately. If a rater has Outfit but no
    Infit, that rater can still appear in the Outfit panel. The rater
    table keeps its original Infit-based assessment. Use
    `fit_method = "both"` on MML fits to compare methods instead of
    displaying screening bands.
  - Read the diagnostic notes with `attr(p, "mfrm_notes")`. To include
    them in the figure, use `show_notes = TRUE` in
    [`plot()`](https://rdrr.io/r/graphics/plot.default.html). They
    appear as a caption on a static plot or below an interactive widget.
