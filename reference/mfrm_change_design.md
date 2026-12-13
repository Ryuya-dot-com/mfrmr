# Define and estimate changes between two occasions

Prepare named contrasts on a common scale. Use the same definition for
planning and analysis, including when a planned target is absent.

## Usage

``` r
mfrm_change_design(data, target, reference, occasion, occasions,
                   group = NULL, difference = NULL, reference_by_occasion = FALSE)
mfrm_change_estimates(fit, design, level = 0.95, tolerance = NULL,
                      p_adjust = NULL)
```

## Arguments

- data:

  Roster or rating data frame. Use one criterion at a time when criteria
  are calibrated separately.

- target, reference, occasion:

  Names of the target identifier, linking identifier and occasion
  columns. For rater change use rater, recording and period. For
  recording change use recording, rater and period.

- occasions:

  Two ordered labels, baseline then follow-up. The data must be
  restricted to these occasions.

- group:

  Optional column assigning each target to one stable group.

- difference:

  Optional pair of group labels. The contrast is the change in the first
  group minus the change in the second.

- reference_by_occasion:

  If true, give each reference a separate location per occasion.
  Otherwise a reference retains its location at both occasions.

- fit:

  A fitted `fit_mfrm` calibration using the prepared columns.

- design:

  The planned definition from `mfrm_change_design`.

- tolerance:

  Optional practical tolerance in logits. Supply a nonnegative
  half-width or a lower and upper limit containing zero.

- level:

  Marginal Wald interval confidence level.

- p_adjust:

  Optional method from
  [`p.adjust`](https://rdrr.io/r/stats/p.adjust.html), for example
  `"holm"`, for two-sided Wald tests of zero change. The default omits
  tests.

## Value

The design contains the original data with `ChangeReference` and
`ChangeTarget` columns, a target/occasion/level key, the named contrast
weight vectors, and the column and direction settings. The estimates
table gives the contrast, estimate, SE, limits, confidence level and
status. It retains a row with `unobserved_contrast_level` for any
comparison missing a required fitted level.

## Details

The Note column explains withheld intervals. Only comparisons marked
`provided` support tolerance decisions or tests of zero change. With a
tolerance, an eligible interval wholly inside the closed band supports
equivalence, an interval strictly above or below prompts directional
review, and all other rows remain on hold. Intervals are pointwise;
selecting among several contrasts requires accounting for multiple
comparisons. With `p_adjust`, the table adds `pValue`, `pAdj`,
`Adjustment` and `FamilySize`. The family includes every planned
individual change or, for a grouped design, every planned group change.
Missing comparisons count toward family size and have missing p-values.
The overall mean and the between-group difference are outside this
family. The adjustment leaves pointwise intervals and tolerance
decisions unchanged. A large adjusted p-value alone does not establish
equivalence.

All changes are follow-up minus baseline on the fitted facet scale. With
the usual negative facet sign, positive rater change means more severe.
Without groups the targets are each individual's change and their
equally weighted mean. With groups the targets are each group mean,
their equally weighted mean (even for groups of different sizes), and
the optional difference. Each target ID receives equal weight within its
group regardless of rating counts. The numerical labels use escaped IDs
so that punctuation cannot merge distinct target-occasion combinations.
The helper delegates uncertainty and finite-solution checks to
[`mfrm_contrasts`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md);
the two occasions are estimated jointly. The linking assumption, score
support, and interval coverage each require separate consideration. For
the full covariance of available contrasts pass their named weights to
`mfrm_contrasts`.

## Examples

``` r
d <- expand.grid(tape = letters[1:4], teacher = c("J1", "J2"),
                 visit = c("before", "after"))
plan <- mfrm_change_design(d, "teacher", "tape", "visit", c("before", "after"))
plan$contrasts
#> $`individual:J1`
#> J1@before  J1@after 
#>        -1         1 
#> 
#> $`individual:J2`
#> J2@before  J2@after 
#>        -1         1 
#> 
#> $mean
#> J1@before J2@before  J1@after  J2@after 
#>      -0.5      -0.5       0.5       0.5 
#> 
plan$data$rating <- rep(c(0, 1, 2, 1, 2, 0, 1, 1), 2)
fit <- fit_mfrm(plan$data, "ChangeReference", "ChangeTarget", "rating",
                method = "JML", model = "RSM", rating_min = 0, rating_max = 2)
mfrm_change_estimates(fit, plan, tolerance = .30, p_adjust = "holm")
#>        Contrast      Estimate        SE     Lower    Upper Level   Status
#> 1 individual:J1  2.955744e-16 1.1547005 -2.263171 2.263171  0.95 provided
#> 2 individual:J2 -1.249482e-21 1.1547005 -2.263171 2.263171  0.95 provided
#> 3          mean  1.477866e-16 0.8164966 -1.600304 1.600304  0.95 provided
#>            IntervalScope ToleranceLower ToleranceUpper Decision
#> 1 Pointwise (unadjusted)           -0.3            0.3     hold
#> 2 Pointwise (unadjusted)           -0.3            0.3     hold
#> 3 Pointwise (unadjusted)           -0.3            0.3     hold
#>                DecisionReason    Interpretation
#> 1 overlaps_tolerance_boundary Spans both limits
#> 2 overlaps_tolerance_boundary Spans both limits
#> 3 overlaps_tolerance_boundary Spans both limits
#>                                                  NextCheck
#> 1 Check interval width and the cost of additional ratings.
#> 2 Check interval width and the cost of additional ratings.
#> 3 Check interval width and the cost of additional ratings.
#>                                                                       Note pAdj
#> 1 The interval includes values both inside and outside the tolerance band.    1
#> 2 The interval includes values both inside and outside the tolerance band.    1
#> 3 The interval includes values both inside and outside the tolerance band.   NA
#>   pValue Adjustment FamilySize
#> 1      1       holm          2
#> 2      1       holm          2
#> 3     NA       <NA>         NA
```
