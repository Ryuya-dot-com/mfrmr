# Check Within-Person Replication Before Testlet Calibration

Uses the grouping and retained rating rows of
[`fit_mfrm_testlet`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
without estimating a model. This checks replication only. It does not
establish identification, connectivity, numerical stability or
suitability of the grouping.

## Usage

``` r
check_mfrm_testlet_design(
  data, person = "Person", testlet = NULL, facets = NULL, score = "Score",
  weight = NULL, missing = c("omit", "fail"),
  repeated_ratings = c("review", "independent")
)

# S3 method for class 'mfrm_testlet_design'
print(x, ...)
```

## Arguments

- data:

  A data frame of ratings.

- person:

  Examinee identifier column.

- testlet:

  One or two column names, from outer to inner within person.

- facets:

  Fixed-effect columns used for the calibration. Supply these to match
  its missing-row and repeated-cell checks.

- score:

  Column of integer rubric scores.

- weight:

  Optional nonnegative numeric weight column. Zero-weight rows are
  omitted.

- missing:

  Omit incomplete rows or fail.

- repeated_ratings:

  Warn about repeated cells or declare independent repeats.

- x:

  Result of `check_mfrm_testlet_design()`.

- ...:

  Reserved for print methods.

## Details

A stage requires at least two parent units with multiple blocks and at
least two blocks with multiple ratings. The first parents are persons.
At the second stage each outer block is a parent. The two counts at each
stage are separate. The estimator still checks category support, the
model specification and calibration readiness.

For `testlet = "Rater"`, all ratings by the same rater for a person
share a block, even across tasks. With `c("Task", "Rater")` each rater
block is local to one person's task. The parent block is shared by all
raters of that task. A crossed random effect shared by the same rater
across persons is outside both specifications.

## Value

A `mfrm_testlet_design` list. The `stages` table counts `Parents`,
parents with multiple blocks (`SplitParents`), `Blocks`, and blocks with
multiple rows (`RepeatedBlocks`). `WithinPairs` counts unordered pairs
of distinct retained rows sharing a block at that stage. `DeepestPairs`
counts only pairs whose deepest shared block is at that stage. Pairs are
unweighted and can overlap. `Replicated` is the stage check. `AtMinimum`
identifies a passing stage where either `SplitParents` or
`RepeatedBlocks` equals two. Inspect both counts and the precision of
the variance estimate. Larger counts alone cannot guarantee a usable
interval. `replication_ok` is true when every stage passes. `problems`
describes any failed checks.

`rows` maps original 1-based `InputRow` positions to `Person`, `Block`
and, for two stages, `SubBlock`. Block numbers are local to the call and
can change when rows are reordered. `omitted_rows` and `duplicate_rows`
index the original input. `nonunit_weights` indicates weights other than
one among retained rows.

## Examples

``` r
d <- load_mfrmr_data("example_agreement")
a <- check_mfrm_testlet_design(d, testlet = c("Task", "Rater"),
                               facets = c("Task", "Rater"))
a$stages
#>   Stage Block Parents SplitParents Blocks RepeatedBlocks WithinPairs
#> 1     1  Task       6            6     12             12          32
#> 2     2 Rater      12           12     34              0           0
#>   DeepestPairs Replicated AtMinimum
#> 1           32       TRUE     FALSE
#> 2            0      FALSE     FALSE
head(a$rows)
#>   InputRow Person Block SubBlock
#> 1        1    P01     1        1
#> 2        2    P01     2        4
#> 3        3    P02     3        7
#> 4        4    P02     4       10
#> 5        5    P03     5       12
#> 6        6    P03     6       15
```
