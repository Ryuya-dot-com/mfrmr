\name{check_mfrm_connectivity}
\alias{check_mfrm_connectivity}
\title{Audit Multi-Facet Rating Graph Connectivity and Category Support in C++}
\description{
Performs a fast pre-estimation C++ union-find connectivity and category-support audit on a rating table before fitting a Many-Facet Rasch model. Identifies disconnected rating subsets (islands lacking shared persons, raters, tasks, anchors, or explanatory covariates) and checks whether interior rubric categories are observed.
}
\usage{
check_mfrm_connectivity(
  data, person, facets, score, model = c("RSM", "PCM", "GPCM"),
  step_facet = NULL, rating_min = NULL, rating_max = NULL, anchors = NULL,
  group_anchors = NULL, dummy_facets = NULL, category_support = NULL,
  category_policy = NULL, facet_formulas = NULL, facet_data = NULL,
  rater_facet = NULL, network = FALSE, rater_panels = NULL,
  peer_ids = NULL, peer_groups = NULL, peer_benchmarks = NULL)
}
\arguments{
  \item{data}{A \code{data.frame} of observed ratings (one row per rating).}
  \item{person}{Character string naming the person identifier column.}
  \item{facets}{Character vector naming non-person facet columns (e.g., \code{c("Rater", "Criterion")}).}
  \item{score}{Character string naming the numeric rubric score column.}
  \item{model}{Measurement model family (\code{"RSM"}, \code{"PCM"}, or \code{"GPCM"}).}
  \item{step_facet}{Facet owning category thresholds when \code{model} is \code{"PCM"} or \code{"GPCM"}.}
  \item{rating_min}{Optional integer minimum rubric score.}
  \item{rating_max}{Optional integer maximum rubric score.}
  \item{anchors}{Optional individual element anchor \code{data.frame} (\code{Facet}, \code{Level}, \code{Anchor}) linking subsets to a common logit origin.}
  \item{group_anchors}{Optional group-mean anchor \code{data.frame} (\code{Facet}, \code{Level}, \code{Group}, \code{GroupValue}).}
  \item{dummy_facets}{Optional character vector of facets fixed at 0 logits.}
  \item{category_support}{Optional \code{data.frame} with \code{Level}, \code{Min}, and \code{Max} declaring inclusive per-level bounds on the original rubric scale.}
  \item{category_policy}{Optional character string (\code{"preserve"}, default when \code{NULL}) matching \code{\link{fit_mfrm}} and \code{\link{describe_mfrm_data}}.}
  \item{facet_formulas}{Optional named list of explanatory facet covariate formulas.}
  \item{facet_data}{Optional named list of element covariate \code{data.frame}s.}
  \item{network}{Logical. Compute the Fiedler value of the unnormalized observed Person-by-rater Laplacian. Large graphs use the optional RSpectra package.}
  \item{rater_panels}{Optional named character vector assigning observed rater IDs to two or more panels. Compute resistance between equal-weight panel mean contrasts.}
  \item{peer_ids}{Optional. Use \code{TRUE} only when rater and person
  labels refer to the same identifiers. Otherwise supply a one-to-one
  vector of person IDs named by rater ID, covering all observed raters.
  The default skips the peer audit.}
  \item{peer_groups}{Optional vector of group labels named by person
  ID. Requires \code{peer_ids} and a group for every participant in
  either role. External scripts in \code{peer_benchmarks} require no group.}
  \item{peer_benchmarks}{Optional vector of external script IDs with
  fixed person abilities in \code{anchors}. Requires \code{peer_ids}.
  An external script cannot also identify a judge. Leave a student with a
  known ability out of this vector to retain their peer assignments.}
  \item{rater_facet}{Facet for the observed Person-by-rater comparison graph. If \code{NULL}, infer a rater-like name when possible.}
}
\value{
A list containing the multi-facet graph status and counts, per-person score
and subset summaries, facet subsets, and the interior category support flag.
When a rater facet is available, \code{rater_linkage} gives the observed
Person-by-rater component table and the persons whose individual removal
separates the remaining observed panels. This graph uses shared persons,
independently of anchors and shared levels of other facets. Each observed
Person-by-rater pair contributes one edge regardless of the number of criteria
or repeated scores. The Fiedler value is zero for a disconnected graph.
A panel contrast that requires current to cross disconnected components has
infinite effective resistance. These statistics describe assignment structure.

With \code{peer_ids}, \code{rater_linkage$peers$assignments} identifies
self-ratings and reciprocal directions on the retained rows. Its companion
\code{summary} counts distinct directed assignments. Excluding self-ratings,
each \code{MutualPairs} pair contributes two directions and each
\code{OneWay} assignment contributes one. With group labels, the
\code{WithinGroup} and \code{AcrossGroups} counts also exclude self-ratings.
The \code{by_person} table includes participants observed in either role.
\code{Given} and \code{Received} count distinct other people, with
\code{Self} recorded separately. \code{MutualPartners} counts reciprocal
partners. With group labels, \code{GivenAcrossGroups} and
\code{ReceivedAcrossGroups} count cross-group assignments in each direction.
Subset the data first for task- or occasion-specific reciprocity.
The audit preserves the graph and scores. A reciprocal assignment alone
cannot establish dependence or leniency.

When \code{peer_benchmarks} is supplied, the peer counts exclude the
declared external scripts. The \code{benchmarks} table gives their distinct
script--judge assignments and fixed logit values. \code{BenchmarkScripts}
and \code{BenchmarkAssignments} count scripts and assignments respectively.
\code{BenchmarksGiven} counts each participant's distinct external scripts.
With group labels, \code{BenchmarksAcrossGroups} counts scripts judged by
members of at least two groups. All observed ratings remain in the
connectivity checks. Group labels describe membership only.
\code{group_anchors} constrain facet means independently of this audit.

Supplying known person or script abilities preserves the observed subset and
overlap counts. Use \code{\link{mfrm_contrasts}} after ordinary RSM/PCM JML
to assess whether the benchmarks identify a particular between-panel contrast.
Use \code{\link{mfrm_anchor_sensitivity}} to release each fixed ability in turn.
}
\seealso{
\code{\link{fit_mfrm}}, \code{\link{describe_mfrm_data}}
}
\examples{
# Check incomplete two-rater operational assignment (48 persons, 6 raters, 3 criteria)
ratings <- load_mfrmr_data("example_operational")
conn <- check_mfrm_connectivity(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score"
)
conn$connected
conn$n_subsets
conn$rater_linkage

peer <- data.frame(Student = c("A", "B", "C", "A"),
                   Judge = c("j2", "j1", "j2", "j1"), Score = c(3, 1, 2, 2))
audit <- check_mfrm_connectivity(peer, "Student", "Judge", "Score",
  rater_facet = "Judge", peer_ids = c(j1 = "A", j2 = "B"),
  peer_groups = c(A = 1, B = 1, C = 2))
audit$rater_linkage$peers$summary
audit$rater_linkage$peers$by_person

with_reference <- rbind(peer, data.frame(Student = "Ref", Judge = c("j1", "j2"),
                                         Score = c(2, 3)))
fixed <- data.frame(Facet = "Person", Level = "Ref", Anchor = 0)
checked <- check_mfrm_connectivity(with_reference, "Student", "Judge", "Score",
  rater_facet = "Judge", peer_ids = c(j1 = "A", j2 = "B"),
  peer_groups = c(A = 1, B = 2, C = 2), anchors = fixed, peer_benchmarks = "Ref")
checked$rater_linkage$peers$summary
checked$rater_linkage$peers$benchmarks
}
