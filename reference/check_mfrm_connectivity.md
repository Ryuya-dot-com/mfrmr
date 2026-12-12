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
  rater_facet = NULL, network = FALSE, rater_panels = NULL,
  peer_ids = NULL, peer_groups = NULL, peer_benchmarks = NULL)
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

- peer_ids:

  Optional. Use `TRUE` only when rater and person labels refer to the
  same identifiers. Otherwise supply a one-to-one vector of person IDs
  named by rater ID, covering all observed raters. The default skips the
  peer audit.

- peer_groups:

  Optional vector of group labels named by person ID. Requires
  `peer_ids` and a group for every participant in either role. External
  scripts in `peer_benchmarks` require no group.

- peer_benchmarks:

  Optional vector of external script IDs with fixed person abilities in
  `anchors`. Requires `peer_ids`. An external script cannot also
  identify a judge. Leave a student with a known ability out of this
  vector to retain their peer assignments.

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
resistance. These statistics describe assignment structure.

With `peer_ids`, `rater_linkage$peers$assignments` identifies
self-ratings and reciprocal directions on the retained rows. Its
companion `summary` counts distinct directed assignments. Excluding
self-ratings, each `MutualPairs` pair contributes two directions and
each `OneWay` assignment contributes one. With group labels, the
`WithinGroup` and `AcrossGroups` counts also exclude self-ratings. The
`by_person` table includes participants observed in either role. `Given`
and `Received` count distinct other people, with `Self` recorded
separately. `MutualPartners` counts reciprocal partners. With group
labels, `GivenAcrossGroups` and `ReceivedAcrossGroups` count cross-group
assignments in each direction. Subset the data first for task- or
occasion-specific reciprocity. The audit preserves the graph and scores.
A reciprocal assignment alone cannot establish dependence or leniency.

When `peer_benchmarks` is supplied, the peer counts exclude the declared
external scripts. The `benchmarks` table gives their distinct
script–judge assignments and fixed logit values. `BenchmarkScripts` and
`BenchmarkAssignments` count scripts and assignments respectively.
`BenchmarksGiven` counts each participant's distinct external scripts.
With group labels, `BenchmarksAcrossGroups` counts scripts judged by
members of at least two groups. All observed ratings remain in the
connectivity checks. Group labels describe membership only.
`group_anchors` constrain facet means independently of this audit.

Supplying known person or script abilities preserves the observed subset
and overlap counts. Use
[`mfrm_contrasts`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
after ordinary RSM/PCM JML to assess whether the benchmarks identify a
particular between-panel contrast. Use
[`mfrm_anchor_sensitivity`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_anchor_sensitivity.md)
to release each fixed ability in turn.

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

peer <- data.frame(Student = c("A", "B", "C", "A"),
                   Judge = c("j2", "j1", "j2", "j1"), Score = c(3, 1, 2, 2))
audit <- check_mfrm_connectivity(peer, "Student", "Judge", "Score",
  rater_facet = "Judge", peer_ids = c(j1 = "A", j2 = "B"),
  peer_groups = c(A = 1, B = 1, C = 2))
audit$rater_linkage$peers$summary
#>   Assignments Self PeerAssignments MutualPairs OneWay WithinGroup AcrossGroups
#> 1           4    1               3           1      1           2            1
audit$rater_linkage$peers$by_person
#>   Person Self Given Received MutualPartners Group GivenAcrossGroups
#> 1      B    0     2        1              1     1                 1
#> 2      A    1     1        1              1     1                 0
#> 3      C    0     0        1              0     2                 0
#>   ReceivedAcrossGroups
#> 1                    0
#> 2                    0
#> 3                    1

with_reference <- rbind(peer, data.frame(Student = "Ref", Judge = c("j1", "j2"),
                                         Score = c(2, 3)))
fixed <- data.frame(Facet = "Person", Level = "Ref", Anchor = 0)
checked <- check_mfrm_connectivity(with_reference, "Student", "Judge", "Score",
  rater_facet = "Judge", peer_ids = c(j1 = "A", j2 = "B"),
  peer_groups = c(A = 1, B = 2, C = 2), anchors = fixed, peer_benchmarks = "Ref")
checked$rater_linkage$peers$summary
#>   Assignments Self PeerAssignments MutualPairs OneWay WithinGroup AcrossGroups
#> 1           4    1               3           1      1           1            2
#>   BenchmarkScripts BenchmarkAssignments BenchmarksAcrossGroups
#> 1                1                    2                      1
checked$rater_linkage$peers$benchmarks
#>   Person Rater RaterPerson Anchor RaterGroup
#> 1    Ref    j1           A      0          1
#> 2    Ref    j2           B      0          2
```
