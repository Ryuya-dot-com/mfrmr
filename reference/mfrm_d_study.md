# Project Decision-Study Generalizability (G), Dependability (Phi), and SEM

Projects universe-score variance, relative error variance, absolute
error variance, relative and absolute `SEM`, generalizability
coefficient (\\G\\), and dependability index (\\\Phi\\) across candidate
facet sample sizes (`design_grid`) from an estimated
[`mfrm_g_study`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md)
or
[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
object.

## Usage

``` r
mfrm_d_study(
  x, design_grid = NULL, ...)
```

## Arguments

- x:

  An estimated G-Study object returned by
  [`mfrm_g_study`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md)
  (or a fitted
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  object).

- design_grid:

  Optional `data.frame` (or named list) specifying positive integer
  sample sizes, with one column per random facet. Both singular facet
  names (e.g., `expand.grid(Rater = 1:4, Criterion = 2:5)`), plural
  forms (`Raters`, `Tasks`, `Criteria`), and `n_<facet>` are accepted
  across all estimators. For nested facets, counts are per parent level.
  For Henderson, `NULL` returns the default grid around observed
  harmonic facet counts. For balanced complete ANOVA/MINQUE designs it
  projects the observed counts; incomplete or unequal designs require an
  explicit future grid.

- ...:

  Additional arguments forwarded to methods, such as composite `weights`
  (supported for `"anova"`, `"minque0"`, and `"urgenova"` multivariate
  G-Study objects).

## Value

A `data.frame` (for `method = "urgenova"` G-Studies) or
`"mfrm_multivariate_d_study"` object reporting candidate facet counts,
`TotalRatingsPerPerson`, `UniverseVar`, `RelErrorVar`, `AbsErrorVar`,
`RelSEM`, `AbsSEM`, `G`, and `Phi`.

## Details

For a G-study with fixed facets, each candidate uses the same fixed
levels and weights. The grid contains random facets only.
`TotalRatingsPerPerson` counts the original rating rows required per
person, including every fixed level, even levels given zero weight.
Multiple score columns in one source row count as one rating row. A
higher coefficient after fixing a facet refers to a different universe
of generalization. Use the original data in
[`mfrm_g_study`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md)
to change that universe.

For `urgenova`, `GStatus`/`PhiStatus` identify availability. Zero total
variance makes the coefficient undefined (`NA`), not zero; its
`MeetsG80`/`MeetsPhi80` flag is also `NA`. Negative universe or
projected error variance likewise makes the associated coefficient
unavailable. A zero universe variance with positive error variance is a
defined coefficient of zero. Negative error variance yields `NA` SEM.
Default and explicit plans use the same calculations, including for
saved fits.

## See also

[`mfrm_g_study`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md),
[`plot.mfrm_fit`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md)

## Examples

``` r
ratings <- load_mfrmr_data("example_core")
gt <- mfrm_g_study(
  ratings,
  scores = "Score",
  person = "Person",
  facets = c("Rater", "Criterion"),
  method = "urgenova"
)

# Compare 1-to-3 raters crossed with 2 or 4 criteria
mfrm_d_study(gt, design_grid = expand.grid(Rater = 1:3, Criterion = c(2, 4)))
#>   Rater Criterion TotalRatingsPerPerson UniverseVar RelErrorVar AbsErrorVar
#> 1     1         2                     2   0.3411705  0.31006975  0.34967710
#> 2     2         2                     4   0.3411705  0.15612302  0.18178299
#> 3     3         2                     6   0.3411705  0.10480745  0.12581829
#> 4     1         4                     4   0.3411705  0.16495903  0.19871008
#> 5     2         4                     8   0.3411705  0.08302359  0.10282726
#> 6     3         4                    12   0.3411705  0.05571177  0.07086632
#>      RelSEM    AbsSEM         G       Phi   GStatus PhiStatus MeetsG80
#> 1 0.5568391 0.5913350 0.5238781 0.4938433 Available Available    FALSE
#> 2 0.3951241 0.4263602 0.6860546 0.6523916 Available Available    FALSE
#> 3 0.3237398 0.3547087 0.7649941 0.7305753 Available Available    FALSE
#> 4 0.4061515 0.4457691 0.6740774 0.6319370 Available Available    FALSE
#> 5 0.2881381 0.3206669 0.8042792 0.7684059 Available Available     TRUE
#> 6 0.2360334 0.2662073 0.8596264 0.8280097 Available Available     TRUE
#>   MeetsPhi80
#> 1      FALSE
#> 2      FALSE
#> 3      FALSE
#> 4      FALSE
#> 5      FALSE
#> 6       TRUE
```
