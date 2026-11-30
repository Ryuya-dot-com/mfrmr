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
  readiness_policy = c("error", "review"))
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

  Sorted numeric vector of true latent ability cutoffs in logits.

- score_cuts:

  Nondecreasing integer vector of summed-score cutoffs (on
  `0..max_sum`), one per `cut_scores` entry, for Lee's summed-score
  rule. Computed proportionally if `NULL` on C++ fits.

- theta:

  Numeric vector of latent ability evaluation points.

- theta_weights:

  Optional nonnegative numeric weights matching `theta` to compute
  marginal population accuracy/consistency and the joint classification
  matrix.

- operational_cuts:

  Sorted numeric vector of operational logit ability cutoffs used by
  Rudner's decision rule (defaults to `cut_scores`).

- facets:

  Optional character vector mapping `rating_plan` column names to model
  facets.

- readiness_policy:

  `"error"` (rejects calibrations with boundary exclusions or
  non-convergence) or `"review"` (retains conditional indices tagged
  `SourceStatus = "review_required"`).

## Value

A list containing `table` (conditional accuracy, consistency,
over/underclassification, expected sum, information, and SEM at each
`theta`), `marginal` (population-weighted summary when `theta_weights`
is supplied), `classification_matrix` (joint true-by-observed category
probabilities), `cuts`, `probabilities`, `scores`, and `notes`.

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
cls$marginal
#>          Method  Accuracy Consistency Overclassification Underclassification
#> 1       lee_sum 0.8839088   0.8312555         0.07134353          0.04474765
#> 2 rudner_normal 0.8506059   0.8127176         0.02286344          0.12653065
#>      Status SourceStatus
#> 1 available        ready
#> 2 available        ready
```
