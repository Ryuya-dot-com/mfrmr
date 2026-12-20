# Adjacent-category crossings for two-facet step models

Find the ability at which two adjacent categories are equally probable
for a specific combination of facet levels, such as a rater and a
criterion.

## Usage

``` r
mfrm_step_thresholds(fit, newdata = NULL, level = 0.95,
  se_type = c("model", "sandwich"), covariance = FALSE)

# S3 method for class 'mfrm_step_thresholds'
print(x, ...)
```

## Arguments

- fit:

  A
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  MML fit using `step_formula`.

- newdata:

  Data frame with the two fitted facet columns, one row per requested
  pair. The default uses all observed pairs in calibration order.

- level:

  Confidence level strictly between zero and one.

- se_type:

  Use the model covariance or a person-clustered sandwich covariance.

- covariance:

  Return the joint covariance of the requested crossings in table order.
  The default avoids allocating a square matrix for all crossings.

- x:

  A result from `mfrm_step_thresholds()`.

- ...:

  Reserved for other arguments to
  [`print()`](https://rdrr.io/r/base/print.html).

## Details

Write the adjacent log odds as \\a\_{rc}(\theta - b\_{rc} -
\tau\_{rck})\\. The positive discrimination \\a\_{rc}\\ equals one in
PCM. The crossing is \\b\_{rc}+\tau\_{rck}\\, where the location
includes any fitted location interaction. The variance includes twice
the covariance between the location and the centered step. A contrast of
two crossings also needs their covariance. The intervals are pointwise
normal Wald intervals.

With small discrimination, adjacent-category odds change slowly with
ability. A crossing can then be imprecise even when the model converges.
Compare the width of the interval with differences that matter on the
ability scale. The table applies no discrimination cutoff.

Read the printed result in three steps. First check whether the
optimizer converged. Then check fit readiness and the interval status of
each requested crossing. A likelihood boundary can prevent finite
estimates even after convergence. Finally inspect precision. The print
method shows the widest available pointwise interval, using the first
table row in a tie. For this row it gives the number of persons and
ratings in each adjacent category when the pair was observed and counts
are available. Its width describes one crossing. Use the joint
covariance for a difference between crossings. Counts include repeated
requests and additive projections.

With additive steps, the common pattern is counted once. Facet
deviations sum to zero over levels. For an unobserved combination of two
known levels, `additive_projection` assumes that the same additive
pattern holds in that pair. The interval cannot account for a departure
from additivity specific to that unobserved pair. Pair-specific steps
give `uncalibrated_pair` there. Unknown and missing levels have separate
status codes.

An unused category can occur in an identifiable model. Counts alone do
not determine whether a crossing is estimable. A failed calibration
audit withholds the crossings for the whole calibration. If the fit
requires review, inspect `readiness` before using point estimates.

## Value

A list of class `mfrm_step_thresholds` with the following components.
The print method returns the result invisibly.

- converged:

  Whether the optimizer reported convergence. Check `readiness`
  separately before interpreting the estimates.

- table:

  One row per requested pair and transition. `Row` follows the input.
  `Group` indexes observed pairs. `FacetA`, `LevelA`, `FacetB` and
  `LevelB` identify both levels in fitted facet order. `From` and `To`
  are the original categories. `Persons` counts distinct persons and
  `Ratings` counts positive-weight rows. `FromCount` and `ToCount` give
  category frequencies. `StepUnidentified` concerns the centered step.
  `Location` plus `Step` gives `Estimate`. Additive fits also give
  `Common`, `DeviationA` and `DeviationB`. `Status` describes the
  estimate and `IntervalStatus` the availability of `SE`, `Lower` and
  `Upper`. `Discrimination` is the product of the two fitted
  discriminations for the pair in GMFRM, or one in PCM, when the
  crossing is estimable. `IntervalWidth` is `Upper - Lower` on the
  ability scale. It is missing when the interval is withheld.

- covariance:

  Requested covariance matrix, or `NULL`. Rows and columns without
  available uncertainty are missing.

- level, se_type, structure:

  Interval settings and the step structure.

- by_facet:

  Category counts by level of each facet.

- unused_categories:

  One row per unused declared category within a facet level
  (`Scope = "facet"`) or observed pair (`Scope = "pair"`). `Category`
  uses the original score scale. `Interior` excludes both endpoints.
  `Ratings` counts all positive-weight ratings at that level or pair.
  The table uses the original calibration regardless of `newdata`. It
  has zero rows when all categories were observed and is `NULL` for
  saved fits without category counts.

- interval_note:

  For sandwich intervals, a reminder to check how many independent
  persons support the estimates.

- precision_note:

  For an identified GMFRM step calibration, guidance on reading the
  discrimination and interval width together.

- audit_reason, readiness:

  Step audit result and the fit's inference checks.

- restrictions:

  Step design ranks and their difference. With binary ratings or a
  connected assignment without cycles the difference is zero. A positive
  rank difference alone does not establish test validity.

## Examples

``` r
d <- load_mfrmr_data("example_core")
fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = "PCM",
                rating_min = 1, rating_max = 4,
                step_formula = ~ Rater + Criterion)
pairs <- unique(d[c("Rater", "Criterion")])[1:2, ]
result <- mfrm_step_thresholds(fit, pairs, covariance = TRUE)
print(result)
#> Adjacent-category crossings (additive steps)
#>   Optimizer converged = TRUE | Fit inference = ready 
#>   Crossings = 6 observed 
#>   95% intervals (model) available for 6/6 crossings
#>   Widest interval at table row 4 (observed)
#>     Rater = R02 | Criterion = Content | 1 -> 2
#>     Persons = 48 | Ratings at 1 = 2 | Ratings at 2 = 12
#>     Estimate = -2.266 [-2.98, -1.552] | Width = 1.427 | Discrimination = 1
#>   Compare the width with meaningful differences on the ability scale.
#>   See $table for all requested crossings and $readiness for fit checks.
head(result$unused_categories)
#> [1] Scope    FacetA   LevelA   FacetB   LevelB   Category Interior Ratings 
#> <0 rows> (or 0-length row.names)
result$table[, c("LevelA", "LevelB", "From", "To", "Estimate",
                 "Discrimination", "IntervalWidth", "Status", "IntervalStatus")]
#>   LevelA  LevelB From To   Estimate Discrimination IntervalWidth   Status
#> 1    R01 Content    1  2 -1.7051140              1      1.339557 observed
#> 2    R01 Content    2  3 -0.6927122              1      1.024688 observed
#> 3    R01 Content    3  4  0.7604485              1      1.066812 observed
#> 4    R02 Content    1  2 -2.2660176              1      1.427277 observed
#> 5    R02 Content    2  3 -0.7323182              1      1.008204 observed
#> 6    R02 Content    3  4  0.8460488              1      1.062731 observed
#>   IntervalStatus
#> 1      available
#> 2      available
#> 3      available
#> 4      available
#> 5      available
#> 6      available
# Difference between two 2-to-3 crossings, on the same ability scale.
i <- which(result$table$From == 2)
if (result$readiness$ready && all(result$table$IntervalStatus[i] == "available")) {
  V <- result$covariance[i, i]
  c(difference = diff(result$table$Estimate[i]),
    se = sqrt(sum(diag(V)) - 2 * V[1, 2]))
}
#>  difference          se 
#> -0.03960594  0.26946393 
```
