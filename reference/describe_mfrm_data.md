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

  As in
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
  `TRUE` applies the default codes to scores only. An explicit vector
  applies to scores and identifiers. If a code is also a valid
  identifier, replace it with `NA` in the score column only before
  analysis.

- include_person_facet:

  Logical; whether to include individual person exposure rows in element
  tables.

- include_agreement:

  Logical; whether to compute pairwise rater overlap and exact agreement
  summaries (default `TRUE`).

- rater_facet:

  Optional character string identifying the rater facet for overlap and
  missingness summaries.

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

In `missing_rate_summary`, `Missing`, `NonMissing` and `MissingRate`
describe the original input, before recoding. `CodedMissing` counts
additional fields recoded as missing. `TotalMissing` and
`TotalMissingRate` include both sources per column, with all supplied
rows in the denominator. The `missing` table from
[`summary()`](https://rdrr.io/r/base/summary.html) ranks columns by
total missing count. A row with several missing fields contributes once
per affected column. To assess planned ratings absent from the input,
supply `expected_design` and inspect `structural_missingness`. Counts
cannot identify why a rating is missing.

The full `missing_by_level` table counts `MissingScores` among
`InputRows` for each facet level, including repeated rows and missing
score codes. A missing level ID forms an `NA` group. The optional person
breakdown uses the label `Person`. With `expected_design`,
`MissingExpectedCells` counts distinct planned cells with no usable
rating. `AbsentCells` have no matching row. `ExcludedCells` have
matching rows but none retained, for example because of missing scores
or zero weights. Their sum divided by `ExpectedCells` gives
`MissingExpectedRate`. Observed cells outside the roster are counted
separately. Rates with a zero denominator are `NA`. Each facet counts
the same design, so sum levels within a single facet only.

[`summary()`](https://rdrr.io/r/base/summary.html) shows up to `top_n`
affected levels per facet, ordered by decreasing planned gap rate when a
roster is supplied and otherwise by missing score rate. The ranking is
descriptive. Check the denominators and rating records before
interpreting a difference.

With a supplied or recognized rater facet, `missing_by_other_score`
groups cells by the number of other raters with scores (`OtherRaters`)
and their mean (`OtherMean`). Matches require the same person and all
remaining facets. The focal rater is excluded from the mean. Include
task and occasion among the facets if needed to distinguish work
samples. Each other rater contributes one mean of their retained scores,
ignoring the magnitude of positive weights. With no other scores the
mean is missing.

The denominator `Cells` counts distinct roster cells if
`expected_design` is given, excluding off-roster cells from the
comparison. Otherwise it counts distinct supplied cells with complete
IDs. A retained score takes precedence over an unusable repeat. Among
cells without a retained score, `MissingScoreCells` have at least one
missing score, `OtherExcludedCells` have other exclusions such as zero
weights, and `AbsentCells` have no row. Their total divided by `Cells`
is `UnavailableRate`. Differences by other raters' scores do not
identify the missing scores or the missingness mechanism.

Supply the full rubric limits when an endpoint might be unused. For
example, use `rating_min = 1, rating_max = 5` on a five-point rubric
even when most scores are 4 or 5. With the default preservation policy,
`score_distribution` includes zero counts. A warning for a single rating
next to an internal gap identifies its original input row, including
when earlier rows were excluded.

The `score_concentration` table reports the minimum and maximum and, for
at least three categories, the bottom and top two categories. `From` and
`To` are inclusive scores on the common scale after any recoding. The
two bands overlap on a three-category scale. `RawN` and `RawPercent` use
retained rows, while `WeightedN` and `Percent` use the sum of their
weights. For rating-specific limits after calibration, see
[`diagnose_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md).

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
  score = "Score",
  expected_design = load_mfrmr_data("example_operational_design")
)
summary(desc)$overview
#>   Observations TotalWeight Persons Facets Categories RatingMin RatingMax
#> 1          282         282      48      2          4         1         4
#>   RatingRangeSource RatingMinSource RatingMaxSource OriginalRatingMin
#> 1          observed        observed        observed                 1
#>   OriginalRatingMax CategoryPolicy ScoreRecoded
#> 1                 4       preserve        FALSE
summary(desc)$missing
#>      Column Missing CodedMissing TotalMissing TotalMissingRate
#> 1 Criterion       0            0            0                0
#> 2    Person       0            0            0                0
#> 3     Rater       0            0            0                0
#> 4     Score       0            0            0                0
desc$score_concentration
#>        Band From To RawN RawPercent WeightedN  Percent
#> 1   Minimum    1  1   62   21.98582        62 21.98582
#> 2   Maximum    4  4   46   16.31206        46 16.31206
#> 3 BottomTwo    1  2  158   56.02837       158 56.02837
#> 4    TopTwo    3  4  124   43.97163       124 43.97163
head(desc$missing_by_other_score)
#>   OtherRaters OtherMean Cells ObservedCells MissingScoreCells
#> 1           0        NA     6             6                 0
#> 2           1         1    62            61                 0
#> 3           1         2    96            96                 0
#> 4           1         3    78            75                 0
#> 5           1         4    46            44                 0
#>   OtherExcludedCells AbsentCells UnavailableRate
#> 1                  0           0      0.00000000
#> 2                  0           1      0.01612903
#> 3                  0           0      0.00000000
#> 4                  0           3      0.03846154
#> 5                  0           2      0.04347826
subset(desc$missing_by_level, Facet == "Rater")
#>   Facet Level InputRows MissingScores MissingScoreRate ExpectedCells
#> 1 Rater   R01        47             0                0            48
#> 2 Rater   R02        56             0                0            57
#> 3 Rater   R03        50             0                0            51
#> 4 Rater   R04        47             0                0            48
#> 5 Rater   R05        44             0                0            45
#> 6 Rater   R06        38             0                0            39
#>   MissingExpectedCells ExcludedCells AbsentCells MissingExpectedRate
#> 1                    1             0           1          0.02083333
#> 2                    1             0           1          0.01754386
#> 3                    1             0           1          0.01960784
#> 4                    1             0           1          0.02083333
#> 5                    1             0           1          0.02222222
#> 6                    1             0           1          0.02564103
#>   UnexpectedObservedCells
#> 1                       0
#> 2                       0
#> 3                       0
#> 4                       0
#> 5                       0
#> 6                       0
```
