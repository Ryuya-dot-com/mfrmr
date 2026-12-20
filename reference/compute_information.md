# Compute Category Probability and Fisher Test Information Curves

Evaluates Fisher test information \\I(\theta)\\, conditional standard
error \\\mathrm{SE}(\theta) = 1 / \sqrt{I(\theta)}\\, expected total
score, and reference category probability curves across a grid of latent
ability values for `"RSM"`, `"PCM"`, and `"GPCM"` calibrations.

## Usage

``` r
compute_information(
  fit, theta_range = c(-6, 6), theta_points = 201L, rating_plan = NULL,
  exposure_basis = c("unique_contexts", "observed_total", "per_person_average"),
  by = NULL)
```

## Arguments

- fit :

  A fitted model object returned by
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).

- theta_range :

  Numeric vector of length 2 giving the lower and upper logit bounds of
  the `theta` grid (default `c(-6, 6)`).

- theta_points :

  Integer number of evaluation points along `theta_range` (default
  `201L`).

- rating_plan :

  Optional `data.frame` with every non-Person facet and positive integer
  `Count` for one person's planned ratings. Supply calibrated levels
  only and combine repeated combinations in `Count`.

- by :

  Optional name of one calibrated facet, for example `"Item"` or
  `"Rater"`. Return curves for each level represented in the plan.

- exposure_basis :

  With observed ratings, use `"observed_total"` for all retained
  exposure or `"per_person_average"` to divide by the number of retained
  persons. With the argument omitted, the reference curve counts each
  observed context once.

## Value

An S3 object of class `"mfrm_information"` containing `test_information`
(`Theta`, `Information`, `SE`, `ExpectedScore`) and `category_curves`
(`ScaleLevel`, `Theta`, `Category`, `Probability`). Supports
[`plot.mfrm_fit`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md).

With `by`, `level_information` gives each level's exposure (`Count`),
additive `Information`, share of total information (`InformationShare`),
mean `ExpectedRating` per rating, and conditional SE of the remaining
plan (`SEWithout`). A share is missing when total information is zero.
The remaining SE is missing when no information remains. `level_curves`
gives category probabilities averaged over the level's contexts in
proportion to their counts.

## Details

For a fit using `step_formula`, `category_curves` give the probabilities
for each observed pair at its calibrated location and discrimination.
The two facet names and levels identify each pair. A rating plan for
these fits must use observed pairs. Other reference `category_curves`
set facet locations to zero. For item response probabilities at the
calibrated difficulties use `by = "Item"` and inspect `level_curves`.
For a binary item, the probability of the higher score gives the item
response curve. `plot(x, type = "ccc")` uses the level curves when
supplied and the reference curves otherwise. Use
`type = "level_information"` to compare contributions on a shared scale.

Information is additive for conditionally independent ratings with fixed
calibration. Contributions depend on both exposure and precision per
rating. Removing a level drops all its counts without reallocating them.
Conditional SE does not propagate calibration uncertainty. For average
exposure, SE is based on mean information across people, which can
differ from the mean of their individual SEs. Fitted calibrations report
the exposure basis and counts and flag new combinations of calibrated
levels in `exposures$ObservedContext`. An unsupported or numerically
unready calibration cannot be used for a precision curve.

## See also

[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
[`classification_table`](https://ryuya-dot-com.github.io/mfrmr/reference/classification_table.md),
[`score_mfrm_bundle`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md),
[`plot.mfrm_fit`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md)

## Examples

``` r
# Saved JML calibration of example_core; see fit_mfrm() for estimation.
saved <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))
fit <- saved$fit

info <- compute_information(fit, theta_range = c(-4, 4), theta_points = 81L)
head(info$test_information)
#>   Theta Information        SE ExpectedScore
#> 1  -4.0    1.099810 0.9535450      17.13979
#> 2  -3.9    1.206650 0.9103521      17.25504
#> 3  -3.8    1.322924 0.8694259      17.38144
#> 4  -3.7    1.449275 0.8306624      17.51996
#> 5  -3.6    1.586351 0.7939631      17.67165
#> 6  -3.5    1.734795 0.7592346      17.83761
plot(info, type = "information")


raters <- compute_information(fit, c(-3, 3), 61L, by = "Rater")
subset(raters$level_information, Theta == 0)
#>     Facet Level Theta Count Information InformationShare SEWithout
#> 121 Rater   R01     0     4    2.583609        0.2501079 0.3592948
#> 122 Rater   R02     0     4    2.545746        0.2464425 0.3584199
#> 123 Rater   R03     0     4    2.611524        0.2528103 0.3599439
#> 124 Rater   R04     0     4    2.589098        0.2506393 0.3594222
#>     ExpectedRating
#> 121       2.638011
#> 122       2.723346
#> 123       2.385779
#> 124       2.293188
plot(raters, type = "level_information")
```
