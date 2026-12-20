# Choosing Rater and Criterion Steps

A rater awards the middle categories more often than colleagues do. Does
that pattern recur across the rubric, or is it specific to a criterion?
Compare the **spacing** of adjacent categories while keeping the model
for severity, difficulty and discrimination the same.

| Question | How to specify the steps |
|----|----|
| Does each rater have a characteristic pattern across criteria, and each criterion a pattern across raters? | `step_formula = ~ Rater + Criterion` |
| Does a particular rater use the categories differently on a particular criterion, beyond those patterns? | `step_formula = ~ Rater:Criterion` |
| Should only one facet determine the pattern? | `step_facet = "Rater"` or `"Criterion"` |

Use one step specification per fit. The two formulas require mfrmr 0.4.5
or later, MML, two facets and a shared category range. They work with
PCM and with GMFRM using both slope families and `"full_predictor"`. The
*location* model is separate. For example, replace `facets` with
`formula = ~ Criterion + Rater + Criterion:Rater` to allow a pair to
shift all its crossings together. This requires observations for every
pair and changes the hypothesis if used in just one of the fits.

## Check who rated whom

The [sirt data
manual](https://alexanderrobitzsch.r-universe.dev/sirt/sirt.pdf#page=74)
describes `data.ratings1`, a set of German writing assessments collected
in Austria in 2009. Install `sirt` separately to run the example. The
example uses sirt 4.2.133 and ggplot2 4.0.3. The table contains one row
per student and rater, with five scores in columns `k1` through `k5`.
The analysis uses all rows. Converting the rater factor to character
drops unused labels.

``` r

library(mfrmr)
data("data.ratings1", package = "sirt")
long <- tidyr::pivot_longer(
  data.ratings1, k1:k5, names_to = "Criterion", values_to = "Score"
)
ratings <- data.frame(
  Person = long$idstud, Rater = as.character(long$rater),
  Criterion = long$Criterion, Score = long$Score
)
stopifnot(!anyNA(ratings), all(ratings$Score %in% 0:3),
          !anyDuplicated(ratings[c("Person", "Rater", "Criterion")]))

assigned <- xtabs(~ Person + Rater, ratings) > 0
shared <- crossprod(assigned)
table(rowSums(assigned))
#> 
#>  1  2  6  7 
#> 89 27  2 17
range(shared[upper.tri(shared)])
#> [1] 17 21
counts <- with(ratings, table(Rater, Criterion, Score = factor(Score, 0:3)))
subset(as.data.frame(counts), Freq == 0)
#>     Rater Criterion Score Freq
#> 20   db31        k3     0    0
#> 21   db54        k3     0    0
#> 127  db01        k4     3    0
#> 128  db02        k4     3    0
#> 134  db01        k5     3    0
```

The 274 student–rater records give 1,370 ratings of 135 students. Only
46 students have more than one rater. Each pair of raters shares 17 to
21 students. All 35 rater–criterion pairs occur, but five pairs lack a
score at one end of the scale. For example, db01 never gave a 3 on k4.
Keep the 0–3 scale for that pair. In your own study, take the limits
from the rubric and check which categories the rubric permits.

## Change one assumption at a time

Here the location is the sum of criterion difficulty and rater severity.
Both models estimate criterion and rater discriminations on the same
reference scale. Multiplying the full predictor by a positive slope
changes how quickly the probabilities diverge around a crossing. The
crossing itself is the location plus the centered step.

``` r

fit_steps <- function(dat, steps) {
  fit_mfrm(
    dat, person = "Person", facets = c("Criterion", "Rater"), score = "Score",
    model = "GMFRM", method = "MML", rating_min = 0, rating_max = 3,
    step_formula = steps, slope_facet = c("Criterion", "Rater"),
    spec = list(slope_reference = "Criterion", slope_type = "full_predictor")
  )
}
add <- fit_steps(ratings, ~ Rater + Criterion)
pair <- fit_steps(ratings, ~ Rater:Criterion)
fits <- list(Additive = add, Pair = pair)
available <- function(fit) {
  isTRUE(fit$readiness$ready) &&
    isTRUE(fit$quadrature_check$stable) &&
    all(mfrm_step_thresholds(fit)$table$Status == "observed")
}
stopifnot(all(vapply(fits, available, logical(1))))
crossings <- mfrm_step_thresholds(add)
print(crossings)
#> Adjacent-category crossings (additive steps)
#>   Optimizer converged = TRUE | Fit inference = ready 
#>   Crossings = 105 observed 
#>   95% intervals (model) available for 105/105 crossings
#>   Widest interval at table row 90 (observed)
#>     Criterion = k5 | Rater = db02 | 2 -> 3
#>     Persons = 37 | Ratings at 2 = 15 | Ratings at 3 = 4
#>     Estimate = 3.131 [2.28, 3.981] | Width = 1.701 | Discrimination = 0.8091
#>   Compare the width with meaningful differences on the ability scale.
#>   See $table for all requested crossings and $readiness for fit checks.
ranks <- crossings$restrictions
ranks
#> $additive
#> [1] 22
#> 
#> $pair
#> [1] 70
#> 
#> $difference
#> [1] 48
#> 
#> $status
#> [1] "positive_rank_difference"
```

Check convergence and fit readiness separately. A likelihood boundary
can leave crossings unidentified even after convergence. When the fit
passes review, look at the interval widths on the ability scale. The
printed result identifies the widest available interval. A small
discrimination product makes the adjacent-category odds change slowly
with ability, so the crossing can be hard to locate. Use the counts and
widths for the particular transitions you plan to interpret.

``` r

z <- crossings$table
wide <- head(order(z$IntervalWidth, decreasing = TRUE, na.last = NA), 3)
z[wide, c("LevelA", "LevelB", "From", "To", "Persons", "FromCount", "ToCount",
          "Discrimination", "IntervalWidth")]
#>    LevelA LevelB From To Persons FromCount ToCount Discrimination IntervalWidth
#> 90     k5   db02    2  3      37        15       4      0.8091426      1.701385
#> 87     k5   db01    2  3      41        13       0      0.7821452      1.684132
#> 93     k5   db03    2  3      37        16       1      0.7780548      1.557878
```

Four categories give three transitions and two free step offsets per
centered pattern. The additive model uses 7 + 5 − 1 = 11 patterns,
counting the common pattern once. The pair model uses 35. That gives 22
versus 70 free step parameters. For incomplete designs, read
`restrictions$difference` from the actual fit. Binary scores or a
connected assignment without cycles give a difference of zero. There is
then no extra step contrast to test.

For the likelihood-ratio test, fit both models to the same students,
scores, assignments and weights. Keep the location terms, slope terms,
population scale and integration settings the same. Check that the
models are nested and both calibrations support inference.

``` r

stopifnot(ranks$difference > 0)
comparison <- anova(add, pair)
comparison
#> Model comparison
#> 
#> Fits
#>  Model Family Method    N FreeParams    LogLik      AIC      BIC Converged
#>    add   GPCM    MML 1370         44 -1148.288 2384.576 2512.408      TRUE
#>   pair   GPCM    MML 1370         92 -1106.748 2397.496 2664.781      TRUE
#>  BICUnit BIC_N DeltaAIC DeltaBIC
#>  persons   135     0.00    0.000
#>  persons   135    12.92  152.373
#> 
#> Likelihood-ratio tests
#>  Simpler Complex FreeParamsSimpler FreeParamsComplex df ChiSq pValue
#>      add    pair                44                92 48 83.08  0.001
```

The likelihood-ratio statistic is 83.08 on 48 degrees of freedom
(approximate p = .0013). The pair model captures deviations from
additivity in these ratings. Its AIC is **12.92 higher**. Its BIC is
**152.37 higher** using 135 students as independent units. Both criteria
penalize the 48 extra parameters more than the improvement in fit. These
results address different questions. The test assesses a restriction,
while the information criteria trade fit against complexity. Neither
establishes how well a model predicts new students. Sparse categories
also warrant caution with the chi-squared approximation.

## Read a crossing and compare two raters

For criterion k1, find the ability at which scores 1 and 2 have equal
probability. Other scores remain possible, so the tied probabilities can
each be below one half. In the additive fit, the crossing for db01 is
about 0.66 logits. The separate step offset alone would omit the rater
and criterion locations.

``` r

by_rater <- function(fit, label) {
  z <- mfrm_step_thresholds(fit)$table
  z <- z[z$LevelA == "k1" & z$From == 1, ]
  stopifnot(all(z$IntervalStatus == "available"))
  data.frame(Model = label, Rater = z$LevelB, Crossing = z$Estimate,
             Lower = z$Lower, Upper = z$Upper)
}
points_k1 <- rbind(by_rater(add, "Additive"), by_rater(pair, "Pair"))
library(ggplot2)
pos <- position_dodge(width = 0.5, orientation = "y")
ggplot(points_k1, aes(Crossing, Rater, colour = Model, shape = Model)) +
  geom_errorbar(aes(xmin = Lower, xmax = Upper), orientation = "y",
                position = pos, width = 0.14, linewidth = 0.65) +
  geom_point(position = pos, size = 2.6) +
  scale_colour_viridis_d(begin = 0.12, end = 0.58) +
  labs(x = "Ability at the 1–2 crossing on k1 (logits)") +
  theme_classic(base_size = 12) +
  theme(legend.position = "bottom", legend.title = element_blank())
```

![Point estimates and horizontal 95 percent intervals for the 1 to 2
crossing on k1. The pair model gives a wider interval for db01 than the
additive
model.](two-facet-steps_files/figure-html/crossing-figure-1.png)

Each bar is a pointwise 95% model-based Wald interval. To compare db02
with db01, request their joint covariance and subtract in that order.
The table follows the requested rows. `LevelA` is the criterion because
`Criterion` came first in `facets`.

``` r

contrast <- function(fit) {
  cells <- data.frame(Rater = c("db01", "db02"), Criterion = "k1")
  x <- mfrm_step_thresholds(fit, cells, covariance = TRUE)
  j <- which(x$table$From == 1)
  stopifnot(x$readiness$ready, identical(x$table$LevelB[j], cells$Rater),
            all(x$table$IntervalStatus[j] == "available"))
  V <- x$covariance[j, j]
  d <- diff(x$table$Estimate[j])
  se <- sqrt(V[1, 1] + V[2, 2] - 2 * V[1, 2])
  c(Difference = d, SE = se, Lower = d - qnorm(.975) * se,
    Upper = d + qnorm(.975) * se)
}
round(t(vapply(fits, contrast, numeric(4))), 3)
#>          Difference    SE  Lower Upper
#> Additive     -0.247 0.152 -0.544 0.050
#> Pair         -0.447 0.312 -1.059 0.165
```

Both estimates place db02’s crossing below db01’s. Both intervals
include zero. This illustrative contrast combines location and spacing,
so it cannot by itself establish a difference in severity or justify a
decision about either rater. A global test of 48 restrictions can detect
a pattern even when this one contrast is imprecise.

## Would the model predict a new student’s ratings?

Keep each student’s complete response pattern in a single fold. This
split balances the number of ratings per student across five folds.
Every test pair must also occur in training. Predicting for **new
pairs** would be a different experiment.

``` r

set.seed(20261219)
size <- table(ratings$Person)
order_id <- order(as.integer(size), runif(length(size)))
fold <- integer(length(size))
fold[order_id] <- rep_len(1:5, length(size))
group <- fold[match(ratings$Person, names(size))]
xtabs(~ Rater + Score, ratings[group != 5, ])
#>       Score
#> Rater   0  1  2  3
#>   db01 39 92 24  0
#>   db02 28 84 43  5
#>   db03 21 73 55  6
#>   db07 15 44 73 23
#>   db08 47 42 33 23
#>   db31 18 63 45 39
#>   db54 16 49 62 23
```

For each student, multiply the model probabilities of their observed
scores at a common ability, integrate over the fitted model’s standard
normal population, then take the natural log. Higher values indicate
better prediction. This gives a joint probability for the student’s
whole pattern under conditional independence. Estimating ability from
the held-out scores and plugging it back in would reuse the answers.

The code below evaluates each distinct pair once per grid point. Columns
of `curves` run through the pairs for score 0, then for score 1 and so
on. The calculation is specific to this 0–3 rubric, unit weights and
fixed standard normal population.

``` r

# Score a whole student's response pattern on a shared ability grid.
log_scores <- function(fit, test, h) {
  stopifnot(fit$readiness$ready, fit$quadrature_check$stable,
            fit$population$mode == "fixed", fit$population$sigma == 1)
  theta <- seq(-10, 10, by = h)
  key <- interaction(test$Rater, test$Criterion, drop = TRUE)
  pairs <- test[match(levels(key), key), c("Rater", "Criterion")]
  nd <- pairs[rep(seq_len(nrow(pairs)), each = length(theta)), ]
  p <- predict(fit, nd, type = "probs", theta = rep(theta, nrow(pairs)))
  stopifnot(identical(colnames(p), as.character(0:3)), all(p > 0))
  curves <- matrix(log(p), nrow = length(theta))
  j <- as.integer(key) + nrow(pairs) * test$Score
  by_person <- rowsum(t(curves[, j]), test$Person)
  integrand <- sweep(by_person, 2, dnorm(theta, log = TRUE), "+")
  peak <- apply(integrand, 1, max)
  peak + log(h * rowSums(exp(integrand - peak)))
}
```

Refit both models in each training set. Check the calibration before
predicting and retain any withheld fold. Halving the integration step
must change each student’s log probability by less than 0.000001.

``` r

validate_fold <- function(i) {
  train <- ratings[group != i, ]
  test <- ratings[group == i, ]
  stopifnot(!any(test$Person %in% train$Person),
            all(xtabs(~ Rater + Criterion, train) > 0))
  models <- list(Additive = fit_steps(train, ~ Rater + Criterion),
                 Pair = fit_steps(train, ~ Rater:Criterion))
  score <- vapply(models, function(fit) {
    if (!available(fit)) return(NA_real_)
    fine <- log_scores(fit, test, 0.025)
    coarse <- log_scores(fit, test, 0.05)
    stopifnot(max(abs(fine - coarse)) < 1e-6)
    sum(fine)
  }, numeric(1))
  data.frame(Fold = i, Students = length(unique(test$Person)),
             Ratings = nrow(test), Additive = unname(score[1]),
             Pair = unname(score[2]), Gain = unname(score[2] - score[1]))
}
cv <- do.call(rbind, lapply(1:5, validate_fold))
round(cv, 3)
#>   Fold Students Ratings Additive     Pair   Gain
#> 1    1       27     255 -247.335 -245.749  1.586
#> 2    2       27     275 -243.801 -247.628 -3.827
#> 3    3       27     275 -226.740 -230.034 -3.294
#> 4    4       27     280 -230.330 -227.955  2.375
#> 5    5       27     285       NA       NA     NA
```

**Four of five folds yielded both predictions.** A positive `Gain`
favours the pair model. Each model led on two folds. Across the 108
students with both scores, the pair model’s total log score was about
3.16 lower. This is a descriptive comparison on one split with
incomplete coverage. It cannot establish a predictive winner for all 135
students.

The fifth fold holds out 27 students and 285 ratings, including every 3
awarded by db01. All 35 pairs still occur in training. Neither fit
passes the inference checks. The additive fit illustrates why optimizer
convergence alone is insufficient. Inspect `fit$readiness$reason_codes`,
`fit$quadrature_check$status` and
`mfrm_step_thresholds(fit)$audit_reason` when a calibration is withheld.
Keep the intended scale and record who could not be scored.

## Choose a model for the intended use

- **For differences within this panel**, the pair fit can help locate
  departures from additivity. Pooling across pairs can narrow intervals
  while obscuring a real difference in how two raters use a category on
  one criterion. Check counts, interval widths and rater overlap before
  interpreting a particular crossing. Account for multiplicity if
  screening many contrasts.
- **For scoring new students**, the additive specification is a
  reasonable starting point here. It uses 48 fewer parameters, and the
  comparison gives little evidence of a predictive gain from the larger
  model. Neither fit demonstrated reliable availability across these
  splits. Seek more coverage of the upper category before relying on
  either.
- **For a new pairing of known levels**, check `Status` and
  `IntervalStatus` with `mfrm_step_thresholds(fit, newdata)`. An
  `additive_projection` assumes that the pattern transfers to the
  missing pair. Its interval omits any pair-specific departure. The pair
  model returns `uncalibrated_pair`. Fixed WLE scoring from a saved
  bundle requires observed pairs under both models.

### Check incoming labels before scoring

A new rater has no estimated location or step pattern. The additive
model cannot project to that rater. Use the row numbers below to
distinguish an unfamiliar label (`unknown_level`) from a blank field
stored as `NA` (`missing_level`). Correct coding errors in the input. A
genuinely new rater needs calibration on linked performances.

``` r

plan <- data.frame(Rater = c("db01", "new", NA), Criterion = "k1")
status <- mfrm_step_thresholds(add, plan)$table
unique(status[c("Row", "Status", "IntervalStatus")])
#>   Row        Status IntervalStatus
#> 1   1      observed      available
#> 4   2 unknown_level  unknown_level
#> 7   3 missing_level  missing_level
```
