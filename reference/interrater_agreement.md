# Compute Exact, Weighted Kappa, Gwet AC2, Krippendorff Alpha, and ICC Agreement

Consolidates exact and adjacent agreement, pairwise weighted kappa,
Gwet's ordinal \\AC_2\\, Krippendorff's \\\alpha\\, and two-way random
intraclass correlation (`ICC(2,1)` and `ICC(2,k)`) from raw rating
tables or fitted `mfrm_fit` objects.

## Usage

``` r
interrater_agreement(
  data, person = "Person", rater = "Rater", score = "Score",
  context_facets = NULL, unit = NULL, categories = NULL,
  metric = c("all", "exact", "kappa", "gwet_ac2", "krippendorff_alpha", "icc"),
  weights = c("quadratic", "linear", "unweighted"), model_expected = FALSE
)
```

## Arguments

- data:

  A `data.frame` or fitted `mfrm_fit` object of observed ratings.

- person:

  Character string naming the person identifier column.

- rater:

  Character string naming the rater identifier column.

- score:

  Character string naming the plain numeric rating column (factors or
  character labels are not coerced).

- context_facets:

  Optional character vector of additional facets identifying rating
  units.

- unit:

  Optional character vector specifying the full unit identifier columns
  (e.g., `c("Person", "Task")`), overriding `person` and
  `context_facets`.

- categories:

  Optional plain numeric vector of declared rubric score categories
  (e.g., `0:3`). For a fitted calibration the default is its full
  declared rubric, including unobserved categories. Observed scores
  outside declared `categories` raise an error, and
  `model_expected = TRUE` requires `categories` to match the fitted
  integer rubric.

- metric:

  Agreement family: `"all"`, `"exact"`, `"kappa"`, `"gwet_ac2"`,
  `"krippendorff_alpha"`, or `"icc"`.

- model_expected:

  Logical. For a unified-engine fit, also compute observed and expected
  rates and model-based exact kappa on the same usable pairs.

- weights:

  Weighting scheme: `"quadratic"`, `"linear"`, or `"unweighted"`.

## Value

A structured mfrmr S3 object or `data.frame` containing parameter
estimates, standard errors, and diagnostic summaries.

## Details

Model expectation is the product of the two fitted category probability
vectors, conditional on each fitted person's primary score and
independent ratings. Complete unit-rater pairs with valid probabilities
contribute equally. The model table records pair counts and
availability. The ordinary weighted kappa uses marginal category
frequencies.

Gwet's observed agreement averages within-unit agreement over units with
two or more ratings. Expected agreement averages the category
proportions over all rated units. Singletons therefore contribute to
expected agreement. Linear and quadratic agreement weights normalize
category differences by the declared category span
`max(categories) - min(categories)` whenever two or more categories are
present. Exact and adjacent agreement summaries average over co-rating
pairs, while the rater-pair table reports pairs sharing at least two
rated units.

Each unit-rater combination must have at most one observed rating.
Duplicate combinations are rejected to prevent row-order-dependent
overwriting. For repeated occasions, include the occasion column in
`unit` or `context_facets` so that the comparison refers to the intended
rating occasion.

## Examples

``` r
ratings <- load_mfrmr_data("example_core")
interrater_agreement(ratings, person = "Person", rater = "Rater",
                     score = "Score", context_facets = "Criterion")
#> Inter-Rater Agreement Summary:
#>             Metric Estimate       Weights Units Raters
#>     ExactAgreement   0.3620    unweighted   192      4
#>  AdjacentAgreement   0.8299 +/-1 category   192      4
#>  MeanWeightedKappa   0.3668     quadratic   192      4
#>            GwetAC2   0.5383     quadratic   192      4
#>  KrippendorffAlpha   0.3616     quadratic   192      4
#>            ICC_2_1   0.3668      variance   192      4
#>            ICC_2_k   0.6986      variance   192      4
```
