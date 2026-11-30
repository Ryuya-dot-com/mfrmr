# Load Bundled Synthetic Many-Facet Example Datasets

Returns one of the synthetic many-facet rating datasets bundled with
mfrmr as a ready-to-use `data.frame` for learning, testing, and
reproducible examples.

## Usage

``` r
load_mfrmr_data(name = "example_core", details = FALSE)
```

## Arguments

- name:

  Dataset key, or `"list"` for the available keys. The default is
  `"example_core"`.

- details:

  With `name = "list"`, return an annotated catalogue containing counts,
  intended uses and design notes.

## Value

A data frame for the selected dataset, a character vector of keys, or a
catalogue data frame. The rating datasets contain person/facet
identifiers and observed scores. The `example_gtheory_crossed` and
`example_gtheory_nested` tables contain separate `Content` and
`Organization` outcomes. The `example_agreement` table identifies units
by Person and Task. The `example_operational_design` table is a planned
roster without scores. Inspect column roles before fitting; these
different table types are not interchangeable inputs to
[`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).

## See also

[`mfrmr_example_data`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr_example_data.md),
[`ej2021_data`](https://ryuya-dot-com.github.io/mfrmr/reference/ej2021_data.md),
[`describe_mfrm_data`](https://ryuya-dot-com.github.io/mfrmr/reference/describe_mfrm_data.md)

## Examples

``` r
load_mfrmr_data("list", details = TRUE)
#>                           Key Rows Persons Raters Criteria
#> 1                example_core  768      48      4        4
#> 2                example_bias  384      48      4        4
#> 3         example_operational  282      48      6        3
#> 4                      study1 1842     307     18        3
#> 5                      study2 3287     206     12        9
#> 6                    combined 5129     307     18       12
#> 7              study1_itercal 1842     307     18        3
#> 8              study2_itercal 3341     206     12        9
#> 9            combined_itercal 5183     307     18       12
#> 10          example_agreement   35       6      3       NA
#> 11    example_gtheory_crossed 1920      40      8       NA
#> 12     example_gtheory_nested  540      30      3       NA
#> 13 example_operational_design  288      48      6        3
#>                                                   CountBasis
#> 1                                              unique labels
#> 2                                              unique labels
#> 3                                              unique labels
#> 4                                              unique labels
#> 5                                              unique labels
#> 6  raw labels; 513 persons and 30 raters when Study-prefixed
#> 7                                              unique labels
#> 8                                              unique labels
#> 9  raw labels; 513 persons and 30 raters when Study-prefixed
#> 10              unique labels; absent columns reported as NA
#> 11              unique labels; absent columns reported as NA
#> 12              unique labels; absent columns reported as NA
#> 13              unique labels; absent columns reported as NA
#>                                             PrimaryUse
#> 1                              Idealized fast examples
#> 2     DFF and bias demonstrations with planted effects
#> 3                            Beginner applied workflow
#> 4                Unequal-workload sparse-design review
#> 5                          Larger sparse-design review
#> 6       Identity/linking design review; not direct fit
#> 7                      Legacy synthetic variant review
#> 8                      Legacy synthetic variant review
#> 9  Identity/linking sensitivity review; not direct fit
#> 10              Rater agreement with repeated contexts
#> 11                        Crossed multivariate G-Study
#> 12                         Nested multivariate G-Study
#> 13      Planned rating assignments; contains no scores
#>                                                                   Design
#> 1                                Complete crossing; no planned omissions
#> 2                Balanced two-rater assignment; planted non-null effects
#> 3                  Connected two-rater assignment; six planned omissions
#> 4                  Two raters per person; highly unequal rater workloads
#> 5                   Two raters per person; incomplete criterion coverage
#> 6  Overlapping IDs; requires explicit anchors/linking for a common scale
#> 7                     Legacy Study 1 variant; rows and scores can differ
#> 8                     Legacy Study 2 variant; rows and scores can differ
#> 9  Overlapping IDs; requires explicit anchors/linking for a common scale
#> 10                   Long ratings; Person x Task defines the rating unit
#> 11      Wide Content and Organization outcomes; crossed raters and tasks
#> 12    Wide Content and Organization outcomes; raters nested within tasks
#> 13                       Complete planned roster for example_operational
#>    Empirical
#> 1      FALSE
#> 2      FALSE
#> 3      FALSE
#> 4      FALSE
#> 5      FALSE
#> 6      FALSE
#> 7      FALSE
#> 8      FALSE
#> 9      FALSE
#> 10     FALSE
#> 11     FALSE
#> 12     FALSE
#> 13     FALSE
ratings <- load_mfrmr_data("example_operational")
head(ratings)
#>                Study Person Rater    Criterion Score Group
#> 1 OperationalExample   P001   R01     Language     4     A
#> 2 OperationalExample   P001   R01 Organization     2     A
#> 3 OperationalExample   P001   R02      Content     4     A
#> 4 OperationalExample   P001   R02     Language     3     A
#> 5 OperationalExample   P001   R02 Organization     2     A
#> 6 OperationalExample   P002   R01      Content     3     A
table(ratings$Rater, ratings$Score)
#>      
#>        1  2  3  4
#>   R01  4 14 18 11
#>   R02  6 22 15 13
#>   R03 14 16 11  9
#>   R04 12 14 16  5
#>   R05 14 13 13  4
#>   R06 12 17  5  4
```
