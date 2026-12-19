# Compute Cut-Score Classification Accuracy and Consistency Indices

Computes conditional and population-weighted classification accuracy,
consistency, overclassification, and underclassification probabilities
under a specified multi-facet rating plan using both Lee's (2010) exact
summed-score convolution method (`"lee_sum"`) and Rudner's (2005)
asymptotic normal ability-estimate approximation (`"rudner_normal"`).

## Usage

``` r
classification_table(
  fit, rating_plan = NULL, cut_scores = 0, score_cuts = NULL,
  theta = seq(-3, 3, by = 0.5), theta_weights = NULL,
  operational_cuts = cut_scores, facets = NULL,
  readiness_policy = c("error", "review"),
  additional_plan = NULL, combined_score_cuts = NULL,
  calibration_reps = 0L, calibration_seed = NULL, shared_fraction = 0,
  severity_shift = 0)
```

## Arguments

- fit:

  A converged `"RSM"` or `"PCM"` calibration returned by
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).

- rating_plan:

  A `data.frame` listing the planned facet cells (one row per rating in
  one examinee's assessment plan). Defaults to the unique observed facet
  combinations on C++ fits.

- cut_scores:

  Sorted numeric vector of true ability cutoffs in logits. The argument
  with the same name in
  [`mfrm_analysis`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md)
  uses Fair(M) on the rubric scale.

- score_cuts:

  Nondecreasing integer cutoffs for Lee's decision, one per true cut,
  from 0 through the maximum category sum plus one. Subtract the rating
  minimum from each score before summing. The default divides the
  attainable span evenly, then rounds to integer cutoffs. Changing the
  logit values alone leaves these cutoffs unchanged.

- theta:

  Numeric vector of latent ability evaluation points.

- theta_weights:

  Optional nonnegative weights matching `theta` for population indices
  and the joint classification matrix. Use `"fitted"` for the MML pilot
  population with positive SD. Omit `theta` for an automatic grid, or
  supply strictly increasing points with at least one per true category.

- operational_cuts:

  Sorted numeric vector of operational logit ability cutoffs used by
  Rudner's decision rule (defaults to `cut_scores`).

- facets:

  Optional character vector mapping `rating_plan` column names to model
  facets.

- additional_plan:

  Optional data frame in the same format as `rating_plan`, containing
  only the new rating cells. The original ratings are retained. Supply
  an explicit initial plan when reserving some fitted cells for later
  use.

- combined_score_cuts:

  Optional summed-score thresholds for the full plan after additional
  ratings. For a paired sum comparison, give both `score_cuts` and
  `combined_score_cuts`. For paired weighted likelihood (WLE) decisions
  omit both.

- calibration_reps:

  Number of parametric bootstrap refits for `additional_plan`. Zero (the
  default) skips resampling. Positive values require `theta_weights`.
  Use a ready additive MML pilot without empirical Bayes adjustment.

- calibration_seed:

  Optional nonnegative integer seed for the calibration bootstrap. Using
  a seed restores the caller's RNG state.

- shared_fraction:

  Assumed fraction between 0 and 1 sharing the same conditional quantile
  for the initial and additional totals. Positive values require
  `additional_plan`. The default is zero.

- severity_shift:

  Assumed change in severity from the pilot in logits. A positive value
  represents stricter ratings. Supply one unnamed number for both blocks
  or a vector named `initial` and/or `additional`. Omitted blocks use
  zero. A nonzero value requires `additional_plan`.

- readiness_policy:

  `"error"` (rejects calibrations with boundary exclusions or
  non-convergence) or `"review"` (retains conditional indices tagged
  `SourceStatus = "review_required"`).

## Details

### Rating plans and cut-score conventions

Check `settings` for the number of planned ratings per person, the
observed range, `plan_source` and `score_cut_source`. The default plan
includes every observed combination once. Supply an explicit plan when
people receive only a subset. Compare the actual `ScoreCut` with
`ExpectedSumAtTrueCut` in `cuts`. The latter is a model expectation and
may be fractional. Set the integer boundary from the scoring policy
before comparing decisions.

### Population weights and integration grid

With `theta_weights = "fitted"`, each retained person contributes
equally to the mixture of normal population distributions conditional on
the pilot covariates. Without covariates this is one normal
distribution. Use this option when the pilot represents the intended
population. For a different population, supply numeric weights. Raw
rating frequencies are not ability weights.

The automatic grid divides the range from seven SDs below the smallest
mean to seven SDs above the largest into about 280 cells, with
boundaries at true cuts and extra cells for more distant cuts. It
evaluates the midpoints and assigns tail mass to the outermost cells. On
a supplied grid, cell boundaries are halfway between adjacent points
except at true category changes, where the cut is the boundary. A point
on a cut belongs to the higher category. Inspect `population` and check
sensitivity to grid resolution, especially with widely separated means.

### Paired forecasts with additional_plan

With `additional_plan`, the original ratings are retained. By default
the two totals are independent given ability. For the `shared_fraction`
of cases, a single uniform draw selects a quantile of both conditional
total distributions. This sensitivity analysis preserves both marginal
distributions. The fraction is an assumption, not an estimated
correlation or a proportion of reciprocal assignments. It affects only
the paired predictions. Each block still assumes independent ratings
given ability, unit weights and the stated assignment. Dependence within
a block and informative missingness can affect the forecast.

The paired forecast subtracts each block's `severity_shift` from the
response logit of every rating in that block. For example,
`severity_shift = -0.8` models a common change to more lenient ratings,
while `c(additional = 0.4)` makes only the new ratings stricter. The
pilot parameters, scoring rules, true categories and population weights
remain fixed. The shift is a sensitivity assumption. The function does
not estimate drift or infer it from assignment patterns. The scenario
affects only `additional`. In particular,
`additional$by_score$Probability` uses the shifted initial distribution
while the top-level `scores` retains the pilot distribution.

For the paired calculation alone, omitting both sum thresholds uses the
WLE at each attainable total and the unrounded `operational_cuts`.
Equality enters the higher category. The ordinary Lee and Rudner outputs
are unchanged. In the summed-score option, subtract the common rating
minimum from each mark before summing. Valid thresholds run from 0
through the plan's maximum category sum plus one.

### Calibration uncertainty bootstrap

With `calibration_reps > 0`, each replicate simulates a new pilot from
the fitted population model on the retained rating assignment and refits
that model. The refit supplies probabilities for both rating blocks. The
original decision at every initial and combined total, the operational
population grid, its weights, `shared_fraction` and `severity_shift`
stay fixed. Pilot simulation assumes conditional independence and no
operational shift. This assesses uncertainty in the expected change in
the error rate for the rules in use. It excludes sampling variation in a
future cohort and uncertainty in the target population weights.

The exploratory percentile limits can have less than nominal coverage,
particularly with small pilots. A warning accompanies the results. Do
not interpret the fraction of negative draws as a posterior probability
of harm. Inspect refit failures and the assignment of the raters and
criteria in the pilot before using the forecast.

## Value

A list containing `table` (conditional accuracy, consistency,
over/underclassification, expected sum, information, and SEM at each
`theta`), `marginal` (population-weighted summary when `theta_weights`
is supplied), `classification_matrix` (joint true-by-observed category
probabilities), `cuts`, `probabilities`, `scores`, and `notes`.

When requested, `additional` contains the scoring `method`, new
`rating_plan`, `initial_decisions`, `combined_decisions` and paired
probabilities `by_theta`. With `theta_weights`, `marginal` averages over
the specified population and `by_score` conditions on each initial
total. `RawSum` uses the original rating scale and `SumScore` the
zero-based categories. `Probability` is the population probability of
that initial total. A zero-mass total has unavailable conditional
probabilities. Use a fine grid and check sensitivity near cuts for a
continuous population.

`additional$severity_shift` records both shifts. The paired tables
report overclassification (`OverBefore`, `OverAfter`) and
underclassification (`UnderBefore`, `UnderAfter`) relative to the true
category. With one cut these are the probabilities of a false pass and a
false fail in the population or stratum being reported. Each pair sums
to its total error probability. These events are distinct from moving up
or down relative to the first decision.

`ErrorBefore` and `ErrorAfter` are probabilities of a category different
from the true one. `Corrected` and `Worsened` are joint probabilities of
moving from wrong to correct and vice versa. `ErrorReduction` is their
difference and can be negative. `Changed` counts every move, including
between two incorrect categories. `Up` and `Down` give the direction.
`Status` concerns numerical availability, and `SourceStatus` applies the
calibration review status.

When resampling is requested, `additional$calibration$summary` reports
the original `ErrorReduction`, requested, attempted, converged, ready
and usable counts, `BootstrapSE`, `Lower95`, `Upper95`, `FractionWorse`
(the fraction of usable draws below zero) and `Reason`. The SE needs two
usable draws. The central percentile limits use `quantile(type = 6)` and
require at least 39 usable draws. Tail estimates from few draws are
coarse. For unsupported pilots the point forecast is retained with a
warning and unavailable bootstrap statistics.

`additional$calibration$replicates` gives one row per pilot refit,
including warnings and reasons. In `additional$calibration$by_score`
rows are the same replicates and columns are initial raw totals. For a
fixed selected group, weight the appropriate columns by its observed
score frequencies within each replicate before taking quantiles. These
conditional draws need not have the same mean as the marginal draw,
which uses the refitted distribution of initial scores.

## See also

[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
[`compute_information`](https://ryuya-dot-com.github.io/mfrmr/reference/compute_information.md)

## Examples

``` r
ratings <- load_mfrmr_data("example_core")
fit <- fit_mfrm(ratings, person = "Person", facets = c("Rater", "Criterion"), score = "Score")

# Evaluate a 2-rater x 4-criterion (8-rating, max category sum = 24) pass/fail plan at 0 logits
plan <- expand.grid(
  Rater = c("R01", "R02"),
  Criterion = c("Content", "Organization", "Language", "Accuracy"),
  stringsAsFactors = FALSE
)
th_grid <- seq(-3, 3, by = 0.5)
cls <- classification_table(
  fit,
  rating_plan = plan,
  cut_scores = 0,
  score_cuts = 12,
  theta = th_grid,
  theta_weights = stats::dnorm(th_grid)
)
cls$settings[c("ratings_per_person", "plan_source", "score_cut_source")]
#> $ratings_per_person
#> [1] 8
#> 
#> $plan_source
#> [1] "supplied"
#> 
#> $score_cut_source
#> [1] "supplied"
#> 
cls$cuts[c("TrueCut", "OperationalAbilityCut", "ScoreCut", "ExpectedSumAtTrueCut")]
#>   TrueCut OperationalAbilityCut ScoreCut ExpectedSumAtTrueCut
#> 1       0                     0       12             13.42372
cls$marginal
#>          Method  Accuracy Consistency Overclassification Underclassification
#> 1       lee_sum 0.8839088   0.8312555         0.07134353          0.04474765
#> 2 rudner_normal 0.8506059   0.8127176         0.02286344          0.12653065
#>      Status SourceStatus
#> 1 available        ready
#> 2 available        ready

# Add the second judge while retaining the first judge's four ratings.
th <- seq(-4.975, 4.975, by = 0.05)
extra <- classification_table(fit, plan[plan$Rater == "R01", ],
    additional_plan = plan[plan$Rater == "R02", ], theta = th,
    theta_weights = stats::dnorm(th), cut_scores = 0)$additional
extra$marginal
#>   ErrorBefore ErrorAfter  Corrected   Worsened         Up       Down   Changed
#> 1   0.1712525  0.1284229 0.07895053 0.03612099 0.05206163 0.06300989 0.1150715
#>   ErrorReduction    Status SourceStatus OverBefore UnderBefore  OverAfter
#> 1     0.04282953 available        ready 0.08866632  0.08258616 0.06177742
#>   UnderAfter
#> 1 0.06664552
extra$by_score[, c("RawSum", "Changed", "ErrorReduction")]
#>    RawSum      Changed ErrorReduction
#> 1       4 0.000000e+00   0.000000e+00
#> 2       5 0.000000e+00   0.000000e+00
#> 3       6 3.632689e-05   6.982342e-06
#> 4       7 1.355579e-03   2.999052e-04
#> 5       8 1.715869e-02   4.507396e-03
#> 6       9 1.011116e-01   3.265552e-02
#> 7      10 3.238474e-01   1.330561e-01
#> 8      11 3.633043e-01   1.410465e-01
#> 9      12 1.244359e-01   3.713250e-02
#> 10     13 2.492469e-02   5.900624e-03
#> 11     14 2.695465e-03   5.226037e-04
#> 12     15 1.425508e-04   2.327786e-05
#> 13     16 3.149868e-06   4.435131e-07

# Assume the pilot represents the population. Vary dependence between totals.
sensitive <- classification_table(fit, plan[plan$Rater == "R01", ],
    additional_plan = plan[plan$Rater == "R02", ],
    theta_weights = "fitted", shared_fraction = 0.5)
sensitive$additional$marginal
#>   ErrorBefore ErrorAfter Corrected   Worsened        Up       Down    Changed
#> 1   0.1757617  0.1539487 0.0403847 0.01857171 0.0266487 0.03230772 0.05895642
#>   ErrorReduction    Status SourceStatus OverBefore UnderBefore  OverAfter
#> 1     0.02181299 available        ready 0.09110076  0.08466097 0.07736475
#>   UnderAfter
#> 1 0.07658399

# Only the added judge becomes more lenient. Keep the pilot scoring rule.
drift <- classification_table(fit, plan[plan$Rater == "R01", ],
    additional_plan = plan[plan$Rater == "R02", ],
    theta_weights = "fitted", severity_shift = c(additional = -0.4))
drift$additional$marginal[, c("OverBefore", "OverAfter", "ErrorReduction")]
#>   OverBefore OverAfter ErrorReduction
#> 1 0.09110076 0.1062029     0.03190367

if (FALSE) { # \dontrun{
# Inspect pilot uncertainty for the same two judges.
boot <- classification_table(fit, plan[plan$Rater == "R01", ],
    additional_plan = plan[plan$Rater == "R02", ], theta = th,
    theta_weights = stats::dnorm(th), calibration_reps = 999L,
    calibration_seed = 41L)$additional$calibration
boot$summary
# Four scripts at 10 and six at 11, all selected for another rating.
gain <- boot$by_score[, c("10", "11")] %*% c(.4, .6)
stats::quantile(gain, c(.025, .975), type = 6, na.rm = TRUE)
} # }
```
