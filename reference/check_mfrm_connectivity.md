# Check Rating Assignments, Design Rank and Category Support

Checks observed connections and interior category support before fitting
a model. Keep the assignment graph to display who scored which persons
or responses. Optionally check whether person and facet effects can be
separated in an additive design with known abilities, fixed facet levels
or group means.

## Usage

``` r
check_mfrm_connectivity(
  data, person, facets, score, model = c("RSM", "PCM", "GPCM"),
  step_facet = NULL, rating_min = NULL, rating_max = NULL, anchors = NULL,
  group_anchors = NULL, dummy_facets = NULL, category_support = NULL,
  category_policy = NULL, facet_formulas = NULL, facet_data = NULL,
  rater_facet = NULL, network = FALSE, rater_panels = NULL,
  peer_ids = NULL, peer_groups = NULL, peer_benchmarks = NULL,
  response_id = NULL, keep_graph = !is.null(response_id),
  design_rank = keep_graph)

# S3 method for class 'mfrm_connectivity'
print(x, ...)

# S3 method for class 'mfrm_connectivity'
summary(object, unit = c("person", "response"), ...)

# S3 method for class 'summary.mfrm_connectivity'
print(x, ...)

# S3 method for class 'mfrm_connectivity'
plot(x,
  type = c("assignment", "raters", "components", "facets"),
  unit = c("person", "response"), facets = NULL,
  palette = c("viridis", "okabe_ito", "monochrome"),
  labels = NULL, base_size = 11, ..., interactive = FALSE)
```

## Arguments

- data :

  A `data.frame` of observed ratings (one row per rating).

- person :

  Character string naming the person identifier column.

- facets :

  In the check, names of non-person facet columns. For
  `plot(type = "facets")`, two distinct columns from the person and
  model facet columns, in left-to-right order.

- score :

  Character string naming the numeric rubric score column.

- model :

  Measurement model family (`"RSM"`, `"PCM"`, or `"GPCM"`).

- step_facet :

  Facet owning category thresholds when `model` is `"PCM"` or `"GPCM"`.

- rating_min :

  Optional integer minimum rubric score.

- rating_max :

  Optional integer maximum rubric score.

- anchors :

  Optional individual element anchor `data.frame` (`Facet`, `Level`,
  `Anchor`) linking subsets to a common logit origin.

- group_anchors :

  Optional group-mean anchor `data.frame` (`Facet`, `Level`, `Group`,
  `GroupValue`).

- dummy_facets :

  Optional character vector of facets fixed at 0 logits.

- category_support :

  Optional `data.frame` with `Level`, `Min`, and `Max` declaring
  inclusive per-level bounds on the original rubric scale.

- category_policy :

  Optional character string (`"preserve"`, default when `NULL`) matching
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  and
  [`describe_mfrm_data`](https://ryuya-dot-com.github.io/mfrmr/reference/describe_mfrm_data.md).

- facet_formulas :

  Optional named list of explanatory facet covariate formulas.

- facet_data :

  Optional named list of element covariate `data.frame`s.

- network :

  Logical. Compute the Fiedler value of the unnormalized observed
  Person-by-rater Laplacian. Large graphs use the optional RSpectra
  package.

- rater_panels :

  Optional named character vector assigning observed rater IDs to two or
  more panels. Compute resistance between equal-weight panel mean
  contrasts.

- peer_ids :

  Optional. Use `TRUE` only when rater and person labels refer to the
  same identifiers. Otherwise supply a one-to-one vector of person IDs
  named by rater ID, covering all observed raters. The default skips the
  peer audit.

- peer_groups :

  Optional vector of group labels named by person ID. Requires
  `peer_ids` and a group for every participant in either role. External
  scripts in `peer_benchmarks` require no group.

- peer_benchmarks :

  Optional vector of external script IDs with fixed person abilities in
  `anchors`. Requires `peer_ids`. An external script cannot also
  identify a judge. Leave a student with a known ability out of this
  vector to retain their peer assignments.

- rater_facet :

  Facet for the observed Person-by-rater comparison graph. If `NULL`,
  infer a rater-like name when possible.

- response_id :

  Optional column identifying a script, recording or other response
  within a person. A response ID can recur across persons. Supply the
  person column itself when each person ID identifies one script.

- keep_graph :

  Retain the distinct assignment IDs for plotting. Defaults to false
  unless `response_id` is supplied. Independent of `network`, which
  controls the spectral calculation.

- design_rank :

  Logical. Check the additive design with a separate effect for each
  free person and the free facet locations after centering and applying
  individual and group anchors. Defaults to `keep_graph`. Set `FALSE` to
  skip it when plotting, or `TRUE` to request it without keeping the
  graph.

- x, object :

  An audit with a retained graph or a rank check, or its summary for the
  corresponding print method. Plotting requires a retained graph.

- unit :

  Count each person once per rater (default) or each distinct person and
  response ID combination once per rater.

- type :

  Show observed assignments, pairs of raters linked by common units,
  connected groups of raters, or connections between two columns.

- palette :

  Colour palette for nodes.

- labels :

  Show all node IDs (`TRUE`) or hide them (`FALSE`). By default show IDs
  on sides with up to 24 nodes and label bridges.

- base_size :

  Positive base font size in points.

- interactive :

  Return a plotly widget with hover details. Requires the optional
  plotly package.

- ... :

  Reserved for S3 methods. The plot method rejects unused arguments.

## Details

Only retained ratings contribute links. Multiple criteria and repeated
ratings contribute one link per distinct pair of nodes. For example, two
raters who score different essays by the same writer share a person and
may share no responses. If a retained rating has a missing or blank
response ID, response views require completing the IDs. Person views
remain available.

The assignment and component plots place units on the left and raters on
the right. A diamond identifies a unit whose removal would split the
remaining observed raters in a connected graph. In the rater plot, line
width represents the number of shared units. Isolated raters remain
visible. Two raters without a direct link may be connected through
others. The facet plot uses the observed pairs of the selected columns.
For `unit = "response"` one of these must be the person column.

Groups in these plots describe the displayed assignments. A task shared
by all raters can connect the full model while the person-rater graph
has separate groups. Changing the displayed unit leaves the model audit,
person-based linkage, panel resistance and Fiedler value unchanged. The
plots alone cannot establish estimability of a particular contrast.

**Can the effects be separated?** A connected graph can still have a
rank deficit. For example, if each essay belongs to a single writer,
free effects for both writers and essays can be confounded. Use
`response_id` alone to distinguish essays within each writer. A column
contributes facet effects only if it is also included in `facets` and is
not fixed by `dummy_facets`.

The optional rank check uses the retained rows, including extreme
scores. With no anchors the columns comprise an intercept and all but
one level of the person column and each active facet. With fixed person
abilities the known values are offsets. Each free person has a column
and the first active facet can carry the common origin. If there are no
active facets, only free person effects remain. A repeated assignment
adds no rank. Switching the display unit leaves the design unchanged.

With individual facet anchors or group means the check uses the same
location constraints as ordinary JML with automatic centering. Fixing a
mean constrains one linear combination. Members of the group can still
differ. The check absorbs one column per free person by differencing
their ratings against their first row, then adds those columns back to
the reported rank and column count. Rows for fixed persons retain their
facet effects. Changing an anchor value without changing the constraints
can change estimates while leaving the rank unchanged.

Without facet anchors, the check treats fixed persons as a common
reference for the rank calculation only. With one active facet each
extra component then costs one rank. With several facets it absorbs the
largest block of indicators. Both reductions use QR decomposition on
distinct remaining rows (tolerance `1e-10`). If the reduced matrix would
exceed eight million entries the check reports an unavailable rank
before allocating that dense matrix.

The calculation covers RSM and PCM locations. It holds thresholds fixed
and does not evaluate score separation, finite estimates, individual
contrasts or identification through population assumptions. Full column
rank alone cannot guarantee valid inference. The deficit counts
dependent columns and has no general interpretation as a count of
disconnected groups.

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
`group_anchors` constrain facet means independently of peer counts.

The model fields `connected` and `n_subsets` can reflect links through
individual facet anchors or group means. For example, two raters with no
shared persons may be in one model subset when their mean is fixed.
Their difference can remain unidentified. The retained graph, rater
links and shared counts use observed assignments only.

Supplying known person or script abilities preserves the observed subset
and overlap counts. Use
[`mfrm_contrasts`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
after ordinary RSM/PCM JML to assess whether the benchmarks identify a
particular between-panel contrast. Use
[`mfrm_anchor_sensitivity`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_anchor_sensitivity.md)
to release each fixed ability in turn.

With `design_rank = TRUE`, `design_rank` contains `rank`, `columns`,
`deficit` (columns minus rank), `full_rank`, `reason`, `person` and the
active `facets`. A positive deficit means some effects cannot be
separated. `fixed_persons` counts observed persons with fixed abilities.
When the check uses fixed facet levels or group means, `anchored_facets`
names those facets. For explanatory facet formulas, GPCM or an oversized
reduced matrix, the rank, deficit and full-rank flag are `NA` and
`reason` explains why. The number of columns is reported only for
supported designs. The `diagnosis` field explains the result. When a
response identifier is also an active facet and each ID belongs to a
single person, a rank deficit prompts a reminder to check how that
column is used.

When a rank check is requested and the rater facet is active,
`rater_links` describes the observed links through the person column and
each other active facet separately. `Through` names the column, `Levels`
counts its observed levels, `SharedLevels` counts levels used by at
least two raters and `CommonToAll` counts levels used by every rater.
`Groups` counts rater components through that column, including indirect
paths. With graph retention, `rater_groups` gives each rater's group
within each column. Compare group numbers only within the same column.
The tables use the original assignments even when abilities are fixed or
the displayed unit is a response.

Shared criteria can link raters who score separate sets of persons.
Conversely, even if two raters score the same persons with known
abilities, their severities can be confounded with the difficulties of
the criteria when each rater scores a different set. Check the intended
comparison with
[`mfrm_contrasts`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
after fitting.

Requesting a rank check or retaining the graph gives the list class
`mfrm_connectivity`. Otherwise the original plain list is returned. With
graph retention `graph$data` contains distinct ID combinations. The
graph omits scores and unrelated columns.

[`print()`](https://rdrr.io/r/base/print.html) displays key counts and
returns the object invisibly.
[`summary()`](https://rdrr.io/r/base/summary.html) gives the model
counts, the requested design rank and, for a retained graph with a rater
facet, the component table, bridge IDs and a `shared` table of rater
pairs with positive overlap. Absent pairs of observed raters share zero
units. Bridge IDs are `NA` when the graph is already disconnected. With
a rank check the summary has class `summary.mfrm_connectivity`.
[`plot()`](https://rdrr.io/r/graphics/plot.default.html) returns a
ggplot or an interactive plotly widget. The first line below the title
counts groups in the displayed graph. With a rank check the next lines
describe the full design, including any facets absent from the displayed
graph. A response view can therefore show two groups even when the full
design has one.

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

# Both raters score every person, each on a separate pair of criteria.
z <- expand.grid(Person = 1:8, Criterion = 1:4)
z$Rater <- ifelse(z$Criterion <= 2, "A", "B")
z$Score <- (z$Person + z$Criterion) %% 3
known <- data.frame(Facet = "Person", Level = as.character(1:8),
                    Anchor = seq(-0.7, 0.7, length.out = 8))
check <- check_mfrm_connectivity(z, "Person", c("Rater", "Criterion"),
                                 "Score", anchors = known, keep_graph = TRUE)
check$rater_links
#>     Through Levels SharedLevels CommonToAll Groups
#> 1    Person      8            8           8      1
#> 2 Criterion      4            0           0      2
check$design_rank$deficit # 1
#> [1] 1
plot(check, "facets", facets = c("Criterion", "Rater"))


# Compare fixing two criteria scored by A with fixing one per rater.
criterion_rank <- function(ids) {
  a <- data.frame(Facet = "Criterion", Level = as.character(ids), Anchor = 0)
  check_mfrm_connectivity(z, "Person", c("Rater", "Criterion"), "Score",
                          anchors = a, design_rank = TRUE)$design_rank
}
criterion_rank(c(1, 2))$deficit # 1
#> [1] 1
criterion_rank(c(1, 3))$deficit # 0, conditional on the external values
#> [1] 0

# B and C scored the same writer but different scripts.
d <- data.frame(Writer = c("p1", "p1", "p2", "p2", "p3"),
                Rater = c("A", "B", "B", "C", "C"),
                Essay = c("1", "1", "1", "2", "1"), Score = c(0, 1, 2, 1, 0))
g <- check_mfrm_connectivity(d, "Writer", "Rater", "Score", response_id = "Essay")
summary(g)$shared
#>   RaterA RaterB Shared
#> 1      A      B      1
#> 2      B      C      1
summary(g, unit = "response")$shared
#>   RaterA RaterB Shared
#> 1      A      B      1
plot(g)

plot(g, type = "raters", unit = "response")

plot(g, type = "components", unit = "response")

plot(g, type = "facets", facets = c("Rater", "Writer"))


# The assignment graph can be connected while effects are confounded.
id <- check_mfrm_connectivity(d, "Writer", "Rater", "Score",
  response_id = "Essay", design_rank = TRUE)
extra <- check_mfrm_connectivity(d, "Writer", c("Rater", "Essay"), "Score",
  response_id = "Essay")
summary(extra)
#>  Ratings Persons AllFacetSubsets
#>        5       3               1
#> Person and facet design rank: 5 of 6 (deficit 1)
#> The full graph is connected. Some effects cannot be separated. Review nested
#> IDs and shared assignments.
#> 
#> Observed rater groups by shared levels
#>  Through Levels SharedLevels CommonToAll Groups
#>   Writer      3            2           0      1
#>    Essay      2            1           1      1
#> 
#> Rater groups in this view
#>    Unit Component Units Raters Assignments RaterIDs
#>  person         1     3      3           5  A, B, C
#> Bridge IDs: p2 
#> 
#> Rater pairs with shared units
#>  RaterA RaterB Shared
#>       A      B      1
#>       B      C      1
plot(extra, unit = "response")

id$design_rank$deficit    # 0
#> [1] 0
extra$connected           # TRUE
#> [1] TRUE
extra$design_rank$deficit # 1
#> [1] 1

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
