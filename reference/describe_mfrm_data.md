# Summarize Rating Design Structure, Sparsity, Overlap, and Missing Codes

Audits raw rating tables prior to calibration: summarizes category
frequencies, element exposure counts, rater-pair shared-unit overlap,
connectivity, duplicate cells, declared missing-value codes, and
optional structural omissions relative to a planned assignment roster
(`expected_design`).

## Usage

``` r
describe_mfrm_data(
  data, person = NULL, facets = NULL, score = NULL, weight = NULL,
  rating_min = NULL, rating_max = NULL, keep_original = TRUE,
  missing_codes = NULL, include_person_facet = FALSE,
  include_agreement = TRUE, rater_facet = NULL, context_facets = NULL,
  agreement_top_n = NULL, expected_design = NULL, min_linking_persons = 2L,
  category_policy = NULL, repeated_ratings = c("review", "independent"),
  comparisons = NULL, spec = NULL)
```

## Arguments

- data:

  A `data.frame` of observed ratings.

- person:

  Character string naming the person identifier column.

- facets:

  Character vector naming non-person facet columns.

- score:

  Character string naming the numeric rating column.

- weight:

  Optional character string naming an observation weight column.

- rating_min:

  Optional integer minimum rubric score.

- rating_max:

  Optional integer maximum rubric score.

- keep_original:

  Logical; preserve the original rubric codes (default). Explicitly
  choose FALSE or category_policy = "collapse" to close gaps.

- missing_codes:

  Optional vector of values in `score` to recode as missing (`NA`) prior
  to summarizing.

- include_person_facet:

  Logical; whether to include individual person exposure rows in element
  tables.

- include_agreement:

  Logical; whether to compute pairwise rater overlap and exact agreement
  summaries (default `TRUE`).

- rater_facet:

  Optional character string identifying the rater facet for overlap
  summaries.

- context_facets:

  Optional character vector of non-rater context facets defining rating
  units.

- agreement_top_n:

  Optional integer limiting displayed pairwise overlap rows.

- expected_design:

  Optional score-free roster `data.frame` of planned facet cells used to
  distinguish planned omissions from unassigned cells.

- min_linking_persons:

  Minimum shared persons treated as adequate pairwise rater linkage
  (default `2L`).

- category_policy:

  Optional category-gap handling policy (`"preserve"` or `"collapse"`).

- repeated_ratings:

  Policy for duplicate person-by-facet cells (`"review"` or
  `"independent"`).

- comparisons:

  Optional subgroup comparison specification.

- spec:

  Optional named specification list shared with
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).

## Value

The `row_events` table records one-based input row, original column
name, reason and retention flag for affected ratings. An additional
repeated observation has a cell-level reason and an unspecified column.

An S3 object of class `"mfrm_data_description"` supporting
[`print()`](https://rdrr.io/r/base/print.html) and
[`summary()`](https://rdrr.io/r/base/summary.html), containing design
counts, category distributions, element exposure summaries, rater
overlap tables, and structural missingness checks.

## See also

[`check_mfrm_connectivity`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.md),
[`interrater_agreement`](https://ryuya-dot-com.github.io/mfrmr/reference/interrater_agreement.md),
[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)

## Examples

``` r
ratings <- load_mfrmr_data("example_operational")
desc <- describe_mfrm_data(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score"
)
summary(desc)$overview
#>   Observations TotalWeight Persons Facets Categories RatingMin RatingMax
#> 1          282         282      48      2          4         1         4
#>   RatingRangeSource RatingMinSource RatingMaxSource OriginalRatingMin
#> 1          observed        observed        observed                 1
#>   OriginalRatingMax CategoryPolicy ScoreRecoded
#> 1                 4       preserve        FALSE
```
