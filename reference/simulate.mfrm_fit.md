# Simulate Ordered Ratings from a Fitted Many-Facet Rasch Calibration

Generates simulated integer rubric responses on the calibration's
retained assignment or a supplied `newdata` assignment for `"RSM"` and
`"PCM"` fits, holding the fitted calibration parameters fixed.

## Usage

``` r
# S3 method for class 'mfrm_fit'
simulate(
  object,
  nsim = 1L,
  seed = NULL,
  newdata = NULL,
  ability = c("conditional", "population"),
  theta = NULL,
  person_data = NULL,
  facet_data = NULL,
  ...
)
```

## Arguments

- object:

  A fitted `"RSM"` or `"PCM"` calibration from
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).

- nsim:

  Positive integer number of simulated datasets (default `1L`).

- seed:

  Optional single integer random seed. When supplied, `.Random.seed` is
  restored on exit, matching
  [`simulate`](https://rdrr.io/r/stats/simulate.html).

- newdata:

  Optional assignment `data.frame` containing the fitted person and
  base-facet columns (and optional weight column). Defaults to the
  retained calibration data. Rows with missing/blank identifiers or zero
  observation weight are preserved at their row positions as
  `NA_integer_`.

- ability:

  `"conditional"` (default, conditioning on supplied `theta` or fitted
  person estimates) or `"population"` (drawing one latent ability per
  unique person in each replication from an `"MML"` person distribution
  and sharing that draw across all of that person's ratings).

- theta:

  Optional numeric vector of latent abilities for
  `ability = "conditional"`: either named by Person ID, of length 1, or
  of length `nrow(newdata)`.

- person_data:

  Optional person-covariate `data.frame` for new persons when
  `ability = "population"` and `object` uses `population_formula`.

- facet_data:

  Optional facet-covariate `data.frame` (or named list) for unseen
  explanatory facet levels when `object` uses `facet_formulas`.

- ...:

  Unused; must be empty.

## Value

A `data.frame` with `nrow(newdata)` rows (or `object$n_obs` rows when
`newdata = NULL`) and `nsim` integer columns named `sim_1`, ...,
`sim_<nsim>`, carrying `"seed"` and `"mfrm_simulation"` attributes.

## Details

`simulate.mfrm_fit()` uses the same C++ category-probability kernel as
[`predict.mfrm_fit`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr-s3-methods.md)
and respects declared `category_support` bounds on each step group.
Calibration parameters (facet locations, interactions, steps, and any
MML population parameters) are treated as fixed
(`calibration_uncertainty = "fixed"` in
`attr(result, "mfrm_simulation")`). The returned `nsim`-column data
frame preserves input `row.names` and can be converted with
[`as.matrix()`](https://rdrr.io/r/base/matrix.html) for `score_matrix`
in
[`mfrm_batch_fit`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_batch_fit.md)
when all rows are active.

## See also

[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
[`mfrm_batch_fit`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_batch_fit.md),
[`mfrm_plan_comparison`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_plan_comparison.md)

## Examples

``` r
ratings <- load_mfrmr_data("example_core")
fit <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score")
sim_cond <- simulate(fit, nsim = 3, seed = 42)
head(sim_cond)
#>   sim_1 sim_2 sim_3
#> 1     4     3     3
#> 2     4     4     3
#> 3     3     3     4
#> 4     4     2     4
#> 5     4     3     4
#> 6     2     1     3

# Draw new person abilities once per person per replication from the MML prior
sim_pop <- simulate(fit, nsim = 3, seed = 42, ability = "population")
head(sim_pop)
#>   sim_1 sim_2 sim_3
#> 1     3     2     4
#> 2     3     2     2
#> 3     4     1     4
#> 4     4     4     2
#> 5     3     1     3
#> 6     2     4     4
```
