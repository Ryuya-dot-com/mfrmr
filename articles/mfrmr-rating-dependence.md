# When Ratings on the Same Essay Move Together

Suppose a judge’s impression of an essay affects all four criterion
scores. Would allowing for that shared impression change the estimated
difference between two rater panels? Would it change which writers reach
a cut score? In this example the panel decision stays the same and five
writers cross the cut. We can trace both outcomes to the same 360
ratings.

## A partially double-scored assessment

Each of 60 writers submitted one essay on the same prompt. Four raters
used criteria A to D, each scored from 0 to 3. Thirty essays received
two ratings per criterion and thirty received one. The data are
synthetic. For each writer and rater combination we added a shared
normal effect with SD 0.65 logit to a rating scale model with step
parameters −1, 0 and 1. That effect is known here only because we
generated the data.

Generate the rating sheet in R

``` r

library(mfrmr)
set.seed(910001, kind = "Mersenne-Twister", normal.kind = "Inversion")
theta <- rnorm(60)
block <- matrix(rnorm(60 * 4), nrow = 60, byrow = TRUE)
# Reserve the draws for a second ability in the original paired simulation.
invisible(rnorm(60))
grid <- expand.grid(k = 1:4, j = 1:4, i = 1:60)
u <- runif(nrow(grid))
pair <- combn(4, 2)[, rep(1:6, 10)]
slot <- rep(1:2, each = 6, length.out = 30)
solo <- pair[cbind(c(rep(1L, 30), slot), 1:60)]
keep <- with(grid, ifelse(i <= 30, j == pair[1, i] | j == pair[2, i], j == solo[i]))
eta <- with(grid, theta[i] - c(-.6, -.2, .2, .6)[j] - c(-.3, -.1, .1, .3)[k] +
            .65 * block[cbind(i, j)])
w <- exp(outer(eta, 0:3) + matrix(c(0, 1, 1, 0), nrow(grid), 4, byrow = TRUE))
cum <- t(apply(w / rowSums(w), 1, cumsum))
sheet <- with(grid, data.frame(Person = paste0("p", i), Essay = paste0("E", i),
                              Rater = paste0("r", j), Criterion = LETTERS[k],
                              Score = rowSums(u >= cum[, 1:3])))
sheet <- sheet[keep, ]
```

Before fitting either model, we choose the mean severity of raters 3 and
4 minus the mean of raters 1 and 2. A positive value indicates stricter
scoring by the second pair. We use an illustrative tolerance of ±0.30
logit for that contrast and a separate cut of 0 logits for a writer’s
ability. A score at the cut enters the upper category. In an operational
study, justify both choices from the intended decisions.

``` r

contrast <- list(panel = c(r1 = -.5, r2 = -.5, r3 = .5, r4 = .5))
tolerance <- .30
cut <- c(pass = 0)
work <- unique(sheet[c("Person", "Essay", "Rater")])
judges <- rowSums(table(work$Essay, work$Rater) > 0)
table(judges)
#> judges
#>  1  2 
#> 30 30
```

## Which ratings can be paired?

Fit the additive model once. For each pair of criteria, compare Pearson
residuals for the same rater with residuals for different raters on the
same essay. Both raters must have scored both criteria. Specify the
performance ID with `unit` when a person submits more than one response.
Other basic facets, such as a task included in the model, also enter the
matching keys.

``` r

facets <- c("Rater", "Criterion")
base <- fit_mfrm(sheet, "Person", facets, "Score", method = "MML",
                 rating_min = 0, rating_max = 3)
diag_fit <- diagnose_mfrm(base, rater_facet = "Rater",
                          criterion_facet = "Criterion", unit = "Essay",
                          residual_pca = "facet")
patterns <- summary(diag_fit)$rating_patterns
pairs <- patterns$residual_pairs
knitr::kable(pairs[c("CriterionA", "CriterionB", "MatchedUnits", "SameRater",
                     "OtherRater", "Gap")], digits = 3)
```

| CriterionA | CriterionB | MatchedUnits | SameRater | OtherRater |    Gap |
|:-----------|:-----------|-------------:|----------:|-----------:|-------:|
| A          | B          |           30 |    -0.193 |     -0.305 |  0.112 |
| A          | C          |           30 |    -0.053 |     -0.015 | -0.038 |
| A          | D          |           30 |     0.093 |     -0.120 |  0.213 |
| B          | C          |           30 |     0.074 |     -0.328 |  0.403 |
| B          | D          |           30 |     0.065 |     -0.181 |  0.246 |
| C          | D          |           30 |    -0.175 |     -0.289 |  0.114 |

``` r

patterns$residual_gap
#>   Pairs UsablePairs       Gap Reason
#> 1     6           6 0.1749017
```

All six criterion pairs are usable. Each draws on the same 30 essays.
For each pair, those essays contribute 60 same-rater combinations and 60
ordered cross-rater combinations. The mean gap is 0.175. The largest
gap, for B and C, is driven in part by a negative cross-rater
correlation. A and C even have a negative gap. Inspect the two component
correlations before interpreting the average.

``` r

single <- sheet[sheet$Essay %in% names(judges)[judges == 1], ]
single_panel <- table(single$Essay, single$Rater)
sum(rowSums(single_panel > 0) >= 2)
#> [1] 0
```

The 30 singly scored essays provide no cross-rater pairs. Their gap is
undefined. They still inform the calibration and the comparison of
individual scores below.

### What does residual PCA add?

``` r

pc <- diag_fit$residual_pca_by_facet$Criterion$pca
pc$values[1]
#> [1] 1.372994
round(pc$contribution[, 1], 1)
#>    A    B    C    D 
#>  8.7 34.4  4.8 52.1
```

The first eigenvalue is 1.373. Criterion PCA summarizes associations
after aggregating residuals by person and criterion. It uses the singly
scored essays too. It does not retain the within-essay distinction
between same and different raters. Neither diagnostic identifies a
cause. Review the task, scoring records and rubric before attributing a
pattern to halo, score copying or another ability. To obtain a reference
distribution, request `pca_reps` and `pca_seed` in the same diagnostic
call and inspect the attempted, ready and usable counts.

## How much does the rater contrast change?

A testlet here is the set of four scores assigned by one rater to one
writer’s essay. The second model adds a random effect within each writer
for that set. Rater severity remains a common parameter across writers.
This is separate from choosing random facets for an observed-score
G-study. With several essays per writer, define the blocks from the
actual assignment. Matching by essay for the residual check does not set
the testlet structure.

``` r

block_fit <- fit_mfrm_testlet(sheet, "Person", "Rater", facets, "Score",
                              rating_min = 0, rating_max = 3)
comparison <- compare_mfrm(base, block_fit, cut_scores = cut,
                           facet_contrasts = contrast, tolerance = tolerance,
                           se_type = "model", conf.level = .95)
comparison$table[c("Model", "N", "Converged", "Ready")]
#>      Model   N Converged Ready
#> 1 Additive 360      TRUE  TRUE
#> 2  Testlet 360      TRUE  TRUE
comparison$block_design
#>   Stage Block Parents SplitParents Blocks RepeatedBlocks WithinPairs
#> 1     1 Rater      60           30     90             90         540
#>   DeepestPairs Replicated AtMinimum
#> 1          540       TRUE     FALSE
comparison$variance_intervals[c("Component", "Estimate", "Lower", "Upper", "Status")]
#>               Component  Estimate     Lower    Upper    Status
#> 2        PersonVariance 1.4404511 0.4035087 2.477394 Estimated
#> 3 TestletVariance:Rater 0.4803733 0.0000000 1.096556 Estimated
ct <- comparison$contrasts
panel <- data.frame(
  Model = c("Additive", "Testlet"),
  Estimate = c(ct$FirstEstimate, ct$SecondEstimate),
  SE = c(ct$FirstSE, ct$SecondSE),
  Lower = c(ct$FirstLower, ct$SecondLower),
  Upper = c(ct$FirstUpper, ct$SecondUpper),
  Decision = c(ct$FirstDecision, ct$SecondDecision)
)
knitr::kable(panel, digits = 3)
```

| Model    | Estimate |    SE | Lower | Upper | Decision |
|:---------|---------:|------:|------:|------:|:---------|
| Additive |    0.934 | 0.213 | 0.516 | 1.352 | review   |
| Testlet  |    0.923 | 0.283 | 0.368 | 1.479 | review   |

Both models use the same rows, unit weights, categories, step structure,
facet directions and centering, with a common specification for the
population mean and variance. The estimated block variance is 0.480
logit². The panel difference shifts by only -0.011 logit. Its pointwise,
unadjusted 95% Wald interval widens. Both lower limits exceed +0.30, so
both analyses call for review under the illustrative rule. Each SE
includes the covariances among rater estimates. The two fits use the
same ratings, so an independent-samples SE for their difference would be
inappropriate. This comparison concerns two panels of raters. It does
not test whether a given rater treats two groups of writers differently.

## Which writers cross the cut?

``` r

comparison$classification
#>   Label CutScore Total Comparable Unavailable Up Down Changed StableBelow
#> 1  pass        0    60         60           0  0    5       5          37
#>   StableAbove
#> 1          18
comparison$score_summary
#>   Total Comparable Unavailable MeanAbsChange MaxAbsChange FirstMeanSD
#> 1    60         60           0     0.1240368    0.5068485   0.5314192
#>   SecondMeanSD Changed
#> 1    0.6941176       5
people <- comparison$persons
moved <- subset(people, Comparable & DecisionChanged)
knitr::kable(moved[c("Person", "ObsCount", "FirstEAP", "SecondEAP",
                     "FirstSD", "SecondSD")], digits = 3)
```

|     | Person | ObsCount | FirstEAP | SecondEAP | FirstSD | SecondSD |
|:----|:-------|---------:|---------:|----------:|--------:|---------:|
| 4   | p12    |        8 |    0.048 |    -0.091 |   0.410 |    0.596 |
| 6   | p14    |        8 |    0.063 |    -0.003 |   0.400 |    0.577 |
| 17  | p24    |        8 |    0.048 |    -0.042 |   0.410 |    0.581 |
| 44  | p49    |        4 |    0.003 |    -0.082 |   0.534 |    0.732 |
| 46  | p50    |        4 |    0.103 |    -0.053 |   0.533 |    0.732 |

All 60 writers have comparable posterior mean scores (EAPs). Five move
from at or above zero to below zero. None move up. Three of the five had
two raters and two had one. The mean posterior SD increases from 0.531
to 0.694 logit. The SDs describe uncertainty about each writer’s
ability. They serve a different purpose from the SE of the panel
contrast.

![All five changed decisions move from a nonnegative additive score to a
negative testlet score. The cut is
zero.](mfrmr-rating-dependence_files/figure-html/crossings-1.png)

Only this simulation supplies the true abilities. We can check the five
changes against them.

``` r

truth <- setNames(theta, paste0("p", seq_along(theta)))
above <- truth[moved$Person] >= cut
c(Corrected = sum((moved$SecondEAP >= cut) == above),
  Worsened = sum((moved$FirstEAP >= cut) == above))
#> Corrected  Worsened 
#>         1         4
```

One change corrects a classification and four introduce errors. A single
draw cannot estimate either method’s error rate. For real essays with
unknown abilities, report the directions of change, the denominator and
any unavailable comparisons. Review the affected scripts before acting.

Use `plot(block_fit, type = "facet_precision", facet = "Rater")` to
inspect both latent variances and the rater locations. The G-study guide
shows both displays on the same fully crossed ratings. Here the mixed
assignment lacks complete crossing, so it cannot support the
fixed-rubric G-study calculation used there.

## What if the extra variance is zero?

``` r

other <- load_mfrmr_data("example_operational")
boundary <- fit_mfrm_testlet(other, "Person", "Rater", facets, "Score",
                            rating_min = 1, rating_max = 4)
review <- summary(boundary)
review$overview[c("Converged", "InferenceReady")]
#>   Converged InferenceReady
#> 1      TRUE           TRUE
review$readiness$reason_codes
#> NULL
review$variance_intervals[c("Component", "Estimate", "Interval", "Status")]
#>               Component  Estimate Interval            Status
#> 2        PersonVariance 0.7465877     TRUE         Estimated
#> 3 TestletVariance:Rater 0.0000000    FALSE Variance boundary
```

The optimizer can converge even if a parameter reaches its numerical
search limit. Check fit-level readiness first, then inspect each
interval. On this second sheet the estimated block variance is zero, so
the package withholds its Wald interval. Other components can retain
their intervals. A variance fixed at zero by design has a separate
status. A standard likelihood-ratio test with a regular chi-square
reference is inappropriate at that boundary. A design in which every
writer has only one rater presents another problem. With one essay per
writer, it cannot separate the writer variance from this block variance.
Report the limitation and retain unavailable comparisons in the
denominator.
