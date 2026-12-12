# Measure Agreement Between Raters or with Independent Reference Grades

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
  weights = c("quadratic", "linear", "unweighted"), model_expected = FALSE,
  reference = NULL, reference_score = score, by = NULL
)
```

## Arguments

- data:

  A `data.frame` or fitted `mfrm_fit` object of observed ratings.

- person:

  Character string naming the person identifier column.

- rater:

  Rater identifier column. When comparing with a reference, explicitly
  supplying this argument groups results by rater.

- score:

  Name of the rating column. Peer agreement requires plain numeric
  scores. Reference comparisons also accept ordered grade labels
  declared in `categories`.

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
  integer rubric. For reference comparisons on raw data, give all grade
  labels or values from low to high, including unused categories.

- reference:

  Optional data frame with one independent grade per unit. Specify
  matching keys via `unit` or `person` and `context_facets`.

- reference_score:

  Name of the grade column in `reference`. Defaults to `score`.

- by:

  Optional grouping column names in the rating table when a reference is
  supplied. Omit both `rater` and `by` for a pooled comparison.

- metric:

  Agreement family: `"all"`, `"exact"`, `"kappa"`, `"gwet_ac2"`,
  `"krippendorff_alpha"`, or `"icc"`.

- model_expected:

  Logical. For a unified-engine fit, also compute observed and expected
  rates and model-based exact kappa on the same usable pairs.

- weights:

  Weighting scheme: `"quadratic"`, `"linear"`, or `"unweighted"`.

## Value

An `mfrm_agreement` object with `summary`, `settings`, `pairwise`,
`table` and `model_expected`. For external comparisons, `summary` and
`table` hold one row per group. Pairwise and model-based results are
`NULL`.

## Details

**Independent reference grades.** Supply `reference` and leave the
peer-specific metric, weighting and model expectation arguments at their
defaults. Each supplied row counts once. Include planned rows with
missing grades to count absences. A fitted object includes only the
retained rows. `Planned`, `Scored`, `Referenced` and `Compared` count
rows, observed grades, available reference grades and complete
comparisons respectively. `Matches`, `Harsher` and `MoreLenient` count
equal, lower and higher ratings relative to the external grade. `Exact`
and `WithinOne` give the proportions equal and at most one step apart
among complete comparisons. `MeanAbsoluteError` averages absolute
distances in category steps. `MeanHarshness` averages reference minus
observed rank, so positive values indicate stricter ratings. With no
comparisons the rates and means are missing. These are descriptive grade
differences. A change in the mix of performances can change the results
even with stable rater severity.

**Peer agreement.** Model expectation is the product of the two fitted
category probability vectors, conditional on each fitted person's
primary score and independent ratings. Complete unit-rater pairs with
valid probabilities contribute equally. The model table records pair
counts and availability. The ordinary weighted kappa uses marginal
category frequencies.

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

grades <- data.frame(tape = 1:4, judge = c("x","x","y","y"),
                     grade = c("B","C","A",NA))
key <- data.frame(tape = 1:4, expert = c("B","A","B","C"))
interrater_agreement(grades, unit = "tape", score = "grade", by = "judge",
                     categories = c("C","B","A"), reference = key,
                     reference_score = "expert")
#> Agreement with reference grades (positive MeanHarshness means stricter ratings)
#>  judge Planned Scored Referenced Compared Matches Exact WithinOne Harsher
#>      x       2      2          2        2       1   0.5       0.5       1
#>      y       2      1          2        1       0   0.0       1.0       0
#>  MoreLenient MeanAbsoluteError MeanHarshness
#>            0                 1             1
#>            1                 1            -1
```
