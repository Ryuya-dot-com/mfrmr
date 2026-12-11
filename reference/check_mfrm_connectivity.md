# Audit Multi-Facet Rating Graph Connectivity and Category Support in C++

Performs a fast pre-estimation C++ union-find connectivity and
category-support audit on a rating table before fitting a Many-Facet
Rasch model. Identifies disconnected rating subsets (islands lacking
shared persons, raters, tasks, anchors, or explanatory covariates) and
checks whether interior rubric categories are observed.

## Usage

``` r
check_mfrm_connectivity(
  data, person, facets, score, model = c("RSM", "PCM", "GPCM"),
  step_facet = NULL, rating_min = NULL, rating_max = NULL, anchors = NULL,
  group_anchors = NULL, dummy_facets = NULL, category_support = NULL,
  category_policy = NULL, facet_formulas = NULL, facet_data = NULL,
  rater_facet = NULL, network = FALSE, rater_panels = NULL)
```

## Arguments

- data:

  A `data.frame` of observed ratings (one row per rating).

- person:

  Character string naming the person identifier column.

- facets:

  Character vector naming non-person facet columns (e.g.,
  `c("Rater", "Criterion")`).

- score:

  Character string naming the numeric rubric score column.

- model:

  Measurement model family (`"RSM"`, `"PCM"`, or `"GPCM"`).

- step_facet:

  Facet owning category thresholds when `model` is `"PCM"` or `"GPCM"`.

- rating_min:

  Optional integer minimum rubric score.

- rating_max:

  Optional integer maximum rubric score.

- anchors:

  Optional individual element anchor `data.frame` (`Facet`, `Level`,
  `Anchor`) linking subsets to a common logit origin.

- group_anchors:

  Optional group-mean anchor `data.frame` (`Facet`, `Level`, `Group`,
  `GroupValue`).

- dummy_facets:

  Optional character vector of facets fixed at 0 logits.

- category_support:

  Optional `data.frame` with `Level`, `Min`, and `Max` declaring
  inclusive per-level bounds on the original rubric scale.

- category_policy:

  Optional character string (`"preserve"`, default when `NULL`) matching
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  and
  [`describe_mfrm_data`](https://ryuya-dot-com.github.io/mfrmr/reference/describe_mfrm_data.md).

- facet_formulas:

  Optional named list of explanatory facet covariate formulas.

- facet_data:

  Optional named list of element covariate `data.frame`s.

- network:

  Logical. Compute the Fiedler value of the unnormalized observed
  Person-by-rater Laplacian. Large graphs use the optional RSpectra
  package.

- rater_panels:

  Optional named character vector assigning observed rater IDs to two or
  more panels. Compute resistance between equal-weight panel mean
  contrasts.

- rater_facet:

  Facet for the observed Person-by-rater comparison graph. If `NULL`,
  infer a rater-like name when possible.

## Value

A list containing the multi-facet graph status and counts, per-person
score and subset summaries, facet subsets, and the interior category
support flag. When a rater facet is available, `rater_linkage` gives the
observed Person-by-rater component table and the persons whose
individual removal separates the remaining observed panels. This graph
uses shared persons, independently of anchors and shared levels of other
facets. Each observed Person-by-rater pair contributes one edge
regardless of the number of criteria or repeated scores. The Fiedler
value is zero for a disconnected graph. A panel contrast that requires
current to cross disconnected components has infinite effective
resistance. These statistics describe assignment structure. Supplying
known person or script abilities preserves the observed subset and
overlap counts. Use
[`mfrm_contrasts`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
after ordinary RSM/PCM JML to assess whether the benchmarks identify a
particular between-panel contrast.

## See also

[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
[`describe_mfrm_data`](https://ryuya-dot-com.github.io/mfrmr/reference/describe_mfrm_data.md)

## Examples

``` r
# Check incomplete two-rater operational assignment (48 persons, 6 raters, 3 criteria)
ratings <- load_mfrmr_data("example_operational")
conn <- check_mfrm_connectivity(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score"
)
conn$connected
#> [1] TRUE
conn$n_subsets
#> [1] 1
conn$rater_linkage
#> $facet
#> [1] "Rater"
#> 
#> $n_components
#> [1] 1
#> 
#> $components
#>      Basis Facet Component Persons FacetLevels Edges
#> 1 observed Rater         1      48           6    96
#>                    LevelLabels PersonLabels
#> 1 R01, R02, R03, R04, R05, R06             
#> 
#> $bridge_persons
#> character(0)
#> 
#> $robustness
#> NULL
#> 
```
