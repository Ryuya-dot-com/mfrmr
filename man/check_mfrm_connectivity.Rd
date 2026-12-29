\name{check_mfrm_connectivity}
\alias{check_mfrm_connectivity}
\alias{plot.mfrm_connectivity}
\alias{print.mfrm_connectivity}
\alias{summary.mfrm_connectivity}
\alias{print.summary.mfrm_connectivity}
\alias{print.mfrm_pair_design}
\alias{summary.mfrm_pair_design}
\alias{print.summary.mfrm_pair_design}
\alias{as.data.frame.mfrm_pair_design}
\alias{plot.mfrm_pair_design}
\concept{paired speaking}
\concept{fixed pairs}
\concept{rater rotation}
\concept{separation}
\title{Can This Rating Design Separate Raters, People and Tasks?}
\description{
Supply one row per rating, or a schedule in \code{pair_plan} for fixed
pairs. For ordinary ratings inspect \code{connected}, then request
\code{design_rank = TRUE} and check \code{design_rank$deficit}.
A single connected group may still confound raters with tasks.
When a score triggers another reading, also inspect \code{selection$methods}
using the original assignment records.
}
\usage{
check_mfrm_connectivity(
  data, person, facets, score, model = c("RSM", "PCM", "GPCM"),
  step_facet = NULL, rating_min = NULL, rating_max = NULL, anchors = NULL,
  group_anchors = NULL, dummy_facets = NULL, category_support = NULL,
  category_policy = NULL, facet_formulas = NULL, facet_data = NULL,
  rater_facet = NULL, network = FALSE, rater_panels = NULL,
  peer_ids = NULL, peer_groups = NULL, peer_benchmarks = NULL,
  response_id = NULL, keep_graph = !is.null(response_id),
  design_rank = keep_graph, pair_plan = NULL,
  scoring_occasion = NULL,
  double_scoring = is.null(score) || !is.null(scoring_occasion),
  selection = NULL, rating_levels = NULL)

\method{print}{mfrm_pair_design}(x, ...)

\method{summary}{mfrm_pair_design}(object, ...)

\method{print}{summary.mfrm_pair_design}(x, ...)

\method{as.data.frame}{mfrm_pair_design}(x, row.names = NULL, optional = FALSE,
  component = c("comparisons", "records", "persons", "pairs", "raters", "rotation"), ...)

\method{plot}{mfrm_pair_design}(x, ..., base_size = 11)

\method{print}{mfrm_connectivity}(x, ...)

\method{summary}{mfrm_connectivity}(object, unit = c("person", "response"), ...)

\method{print}{summary.mfrm_connectivity}(x, ...)

\method{plot}{mfrm_connectivity}(x,
  type = c("assignment", "raters", "components", "facets", "heatmap", "overlap"),
  unit = c("person", "response"), facets = NULL,
  palette = c("viridis", "okabe_ito", "monochrome"),
  labels = NULL, base_size = 11, ..., interactive = FALSE,
  raters = NULL, collapse = FALSE)
}
\arguments{
  \item{data}{A \code{data.frame} of observed ratings (one row per rating).
  Omit this argument to check a \code{pair_plan} before scoring.}
  \item{pair_plan}{Optional data frame with one row per scheduled rating
  for two people per pair. See \emph{Fixed pairs} for the required columns.
  The default \code{NULL} keeps the general connectivity check.}
  \item{component}{Select comparison counts, the schedule matched to rating
  records, comparison blocks for persons, pairs or raters, or rater
  switches between tasks (\code{"rotation"}).}
  \item{row.names, optional}{Standard data frame arguments. If supplied,
  give one row name per output row. Column names are fixed.}
  \item{person}{Character string naming the person identifier column.}
  \item{facets}{In the check, names of non-person facet columns.
  For \code{plot(type = "facets")}, two distinct columns from the person
  and model facet columns, in left-to-right order.}
  \item{score}{Name of the numeric score column. Set to \code{NULL}
  explicitly to check a roster or scoring log using IDs alone.}
  \item{model}{Measurement model family (\code{"RSM"}, \code{"PCM"}, or \code{"GPCM"}).}
  \item{step_facet}{Facet owning category thresholds for PCM or GMFRM.
    Omit for RSM. See \code{\link{fit_mfrm}} for shared steps.}
  \item{rating_levels}{All numeric rubric grades in strictly increasing
    order, including unused grades. For ordered half points use
    \code{seq(1, 4, by = 0.5)}. Omit \code{rating_min} and \code{rating_max}
    when declaring grades. Each adjacent transition is one model step.}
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
  \item{response_id}{Optional column identifying a script, recording or
  other response within a person. A response ID can recur across persons.
  Supply the person column itself when each person ID identifies one script.}
  \item{scoring_occasion}{Optional separate column identifying a scoring
  round within a response, criterion and rater. Use a new response ID for
  another performance. Keep it out of \code{facets}.}
  \item{double_scoring}{Request a same-criterion audit of retained rows.
  Enabled automatically for \code{score = NULL} or when supplying
  \code{scoring_occasion}. Requires \code{response_id} and a rater facet.}
  \item{selection}{Optional named list describing assignment, sharing and
  original first marks. See the section on second readings.}
  \item{keep_graph}{Retain the distinct assignment IDs for plotting.
  Defaults to false unless \code{response_id} is supplied. Independent of
  \code{network}, which controls the spectral calculation.}
  \item{design_rank}{Logical. Check the additive design with a separate
  effect for each free person and the free facet locations after centering
  and applying individual and group anchors. Defaults to
  \code{keep_graph}. Set \code{FALSE} to skip it when plotting, or
  \code{TRUE} to request it without keeping the graph.}
  \item{x, object}{A connectivity audit, a fixed-pair check or its summary.
  General connectivity plots require a retained graph.}
  \item{unit}{Count each person once per rater (default) or each distinct
  person and response ID combination once per rater.}
  \item{type}{Show observed assignments, pairs of raters linked by common
  units, connected groups of raters, or connections between two columns.}
  \item{palette}{Colour palette for nodes.}
  \item{labels}{Show all node IDs (\code{TRUE}) or hide them (\code{FALSE}).
  By default show IDs on sides with up to 24 nodes and label bridges.}
  \item{base_size}{Positive base font size in points.}
  \item{interactive}{Return a plotly widget with hover details. Requires
  the optional \pkg{plotly} package.}
  \item{raters}{Optional vector of observed rater IDs to display with
  \code{type = "raters"}, \code{"heatmap"}, or \code{"overlap"}.}
  \item{collapse}{Logical; for \code{type = "heatmap"}, combine units sharing
  the exact same displayed rater set.}
  \item{...}{Reserved for S3 methods. The plot method rejects unused arguments.}
}
\details{
With \code{rating_levels}, use original grades in both the data and the
first-mark ledger. The selection check for multiple criteria requires
equally spaced grades so that ordinal totals determine grade totals.
The probability vector follows the possible first totals in ascending
order. The path calculation conditions on category indices.

Specify the unit that must be shared for the intended comparison. Use
\code{response_id} for repeated scripts, and record the rubric bounds,
active facets, fixed values and any exclusions. The general check has
no weight or missing-code argument. Recode missing scores and remove
zero-weight rows as in the intended calibration before calling it.

Only retained ratings contribute links. Multiple criteria and repeated
ratings contribute one link per distinct pair of nodes. For example, two
raters who score different essays by the same writer share a person and
may share no responses. If a retained rating has a missing or blank response
ID, response views require completing the IDs. Person views remain available.

The assignment and component plots place units on the left and raters on
the right. A diamond identifies a unit whose removal would split the
remaining observed raters in a connected graph. In the rater plot, line
width represents the number of shared units. Isolated raters remain
visible. Two raters without a direct link may be connected through others.
The facet plot uses the observed pairs of the selected columns. For
\code{unit = "response"} one of these must be the person column.

Groups in these plots describe the displayed assignments. A task shared by
all raters can connect the full model while the person-rater graph has
separate groups. Changing the displayed unit leaves the model audit,
person-based linkage, panel resistance and Fiedler value unchanged.
The plots alone cannot establish estimability of a particular contrast.

\strong{Can the effects be separated?} A connected graph can still have
a rank deficit. For example, if each essay belongs to a single writer,
free effects for both writers and essays can be confounded. Use
\code{response_id} alone to distinguish essays within each writer. A column
contributes facet effects only if it is also included in \code{facets}
and is not fixed by \code{dummy_facets}.

The optional rank check uses the retained rows, including extreme scores.
With no anchors the columns comprise an intercept and all but one level
of the person column and each active facet. With fixed person abilities
the known values are offsets. Each free person has a column and the
first active facet can carry the common origin. If there are no active
facets, only free person effects remain. A repeated assignment adds no
rank. Switching the display unit leaves the design unchanged.

With individual facet anchors or group means the check uses the same
location constraints as ordinary JML with automatic centering. Fixing
a mean constrains one linear combination. Members of the group can still
differ. The check absorbs one column per free person by differencing
their ratings against their first row, then adds those columns back to
the reported rank and column count. Rows for fixed persons retain their
facet effects. Changing an anchor value without changing the constraints
can change estimates while leaving the rank unchanged.

Without facet anchors, the check treats fixed persons as a common reference
for the rank calculation only. With one active facet each extra component
then costs one rank. With several facets it absorbs the largest block of
indicators. Both reductions use QR decomposition on distinct remaining
rows (tolerance \code{1e-10}). If the reduced matrix
would exceed eight million entries the check reports an unavailable rank
before allocating that dense matrix.

The calculation covers RSM and PCM locations. It holds thresholds
fixed and does not evaluate score separation, finite estimates, individual
contrasts or identification through population assumptions. Full column
rank alone cannot guarantee valid inference. The deficit counts dependent
columns and has no general interpretation as a count of disconnected groups.
}
\section{Did two raters score the same work?}{
With \code{score = NULL}, specify \code{person}, \code{facets},
\code{rater_facet} and \code{response_id}. Every input row counts, even
if a score column happens to be present. Supply just the scheduled rows
for a plan or the completed rows for a log. This mode checks assignments
only. To use the rows retained for analysis, supply the score column
and \code{double_scoring = TRUE}. Inspect any repeated rows before
deciding how to analyse them.

A response is a person and response ID together. Use the person ID twice
only when there is one response per person. Include every rubric column
that needs to match in \code{facets}. All facets except the rater and
response ID must match to form one cell. Two raters who score different
criteria on the same essay share the essay in the response graph but have
no direct double-scoring link. Blank and missing IDs are rejected in the
audit. Surrounding whitespace is trimmed. Supply IDs as character strings
to preserve leading zeros.

Read \code{double_scoring$overview} first. \code{Assignments} counts distinct
response-rater combinations. \code{Rows} also counts criteria and repeat
entries. \code{SharedCells} counts cells scored by at least two raters.
\code{SharedResponses} counts each response with at least one such cell
once. \code{DirectPairs} counts linked pairs among \code{PossiblePairs}
of active raters. \code{Components} includes isolated active raters.
\code{MaxPairShare} is the largest pair count divided by the sum of
pairwise shared-response counts, or \code{NA} without links. One response
scored on a common criterion by three raters contributes three pair counts.
Inspect the workload and links before comparing raters. A connected graph
alone cannot establish agreement, precision or estimability.

Inspect \code{double_scoring$responses} for fragile assignments.
For each response, \code{LinksLost} counts rater pairs that would lose
all paths to one another if all ratings of that response were removed.
This includes indirect paths and raters losing their last assignment.
\code{RatersLost} counts those left without work. Each path uses shared
cells. Two judges reading different criteria on one essay have no direct
link from that essay. If one missing response can split the panel,
consider arranging additional common work before comparing raters.

With scored rows, inspect \code{score_profile} by rater and rubric context.
\code{SingleCells} and \code{SharedCells} count cells read by one rater
or several. \code{SingleMean} and \code{SharedMean} give this rater's
mean score in those cells. Both summaries exclude cells this rater scored
more than once (\code{Repeated}). The order of records cannot identify
the original rating. A missing mean means there were no eligible cells.
For example, one judge might give higher scores on shared work than on
work scored alone, while another judge shows the opposite pattern.
Check how responses were assigned. If a stricter judge tends to receive
stronger performances, a model assuming the same ability distribution
across assignments can underestimate the severity difference, even when
the judges share many responses. These means cannot establish why a
response was selected or rule out selection bias. A mean based on one
cell reveals its score, so check before sharing the output.

\code{RepeatRows} counts extra rows for the same cell and rater.
With occasion IDs, \code{Rescores} counts additional distinct occasions
and \code{DuplicateRows} counts extra records within an occasion. Without
those IDs both counts are unknown. An extra record may be an import error.
Use \code{records} to identify the affected rater and cell, then check the
original scoring log.
}
\section{Fixed pairs}{
Use \code{check_mfrm_connectivity(pair_plan = plan)} before scoring.
Keep everyone in the schedule, including people with no rating records.
Supply the following columns in the plan and in any observed data.
\itemize{
  \item \code{RatingID} uniquely identifies a planned rating in both tables.
  \code{Person} belongs to one \code{Group} with exactly two members.
  \item \code{Task} is either \code{"individual"} or \code{"shared"}.
  \code{Activity} identifies one individual activity per person and one
  conversation per pair. Use distinct \code{Criterion} IDs across tasks.
  \item \code{Rater} identifies the scheduled or actual rater. Use one
  record per person, criterion and rater. Changes of rater are flagged.
  Other identifiers must agree for each rating ID.
}
In the plan, optional logical \code{Expected} defaults to \code{TRUE}.
Use \code{FALSE} for an intentional gap. Omit the corresponding observed
row or leave its score missing. A retained gap still has to match the
scheduled rating ID and task. It has no actual assignment, so its
\code{ActualRater} is missing even when the form names a rater.
For example, a substitute can score a scheduled rating even if the same
person, criterion and substitute appear in a blank planned gap.
In observed data supply one grade per rating or \code{NA}. Specify the
complete ordered rubric in \code{rating_levels}, or use integer grades
and set both \code{rating_min} and \code{rating_max} to the declared
bounds. All criteria use the same rubric. There is no implicit zero default.

The defaults for \code{person}, \code{score} and \code{rater_facet} in this
check are \code{"Person"}, \code{"Score"} and \code{"Rater"}. Use these
arguments to select alternative column names. Omit \code{facets} or supply
the rater and \code{"Criterion"} columns. Run the general check separately
for other options such as anchors and graph views.

The check treats person ability, rater severity, criterion difficulty
and a contribution shared by each pair as unknown locations. Only the
conversation includes the shared contribution. The conversation target
is the sum of person ability and this contribution. For each target, a
comparison is identifiable if the difference is unchanged across all
locations giving the same predictors. Read block labels within one stage
and one target only. Two equal labels allow that comparison. The labels
carry no ranking. A missing label means the rank check was unavailable.

Assignment counts alone cannot establish finite estimates, precision,
identification of population variances or the effect of changing partners.
If a partner appears to be missing, verify participation before treating
the activity as a shared conversation. The conversation comparison applies
to these partners in this activity. A single conversation cannot separate
a persistent pair contribution from a one-time contribution. A later
conversation with the same partner and an exchange with a different
partner both require additional evidence.

When observed rows are supplied, \code{summary(x)$stability} tracks
comparisons by ID across stages. Among the originally scheduled people,
pairs or raters, \code{Planned} counts identifiable comparisons,
\code{Retained} counts those still identifiable and \code{Lost} those
that ceased to be identifiable. \code{Gained} counts newly identifiable
comparisons on that same roster. \code{AddedRoster} counts identifiable
comparisons involving a substitute outside the original roster.
Losing one comparison and gaining a different one can leave the total
unchanged. Missing values indicate that a required rank check was
unavailable. Inspect separation separately even when all comparisons
were retained.
}
\section{Rater switches and separation}{
Use \code{as.data.frame(x, component = "rotation")} to compare the plan
with the scored rows. A switch means the two partners exchange raters
between tasks. It may be planned. \code{Reassigned} in the records table
instead compares the actual rater with the schedule for one rating ID.

\code{Pairs} retains the full roster. \code{ClassifiablePairs} counts
pairs with exactly one rating per person per task at that stage.
\code{SwitchedPairs} counts reciprocal switches among those pairs.
In the pairs table, \code{Switched} is \code{NA} for an unclassifiable
pair. \code{SharedPersons} counts people with both tasks and at least two
distinct raters across their ratings. This includes partial switches and
multiple ratings. It does not count double-scored performances.

The \code{Separation} column screens for one pattern in the observed
scores. It requires two raters, one criterion per task, and exactly one
score per person per task, with each rater scoring one partner on each
task in every pair.
\describe{
  \item{\code{Detected}}{In every switched pair, the same rater gave the
  minimum permitted conversation score and the other gave the maximum.
  With free person locations and rater severities, shifting each person's
  location with their individual rater's severity leaves all other
  predictors unchanged. The likelihood keeps increasing as the
  severity gap grows, so there is no finite maximizer. Withhold the
  severity comparison even if the assignment count is complete. Check
  both forms, rater IDs and declared limits. See \link{mfrmr_messages}.}
  \item{\code{Pattern absent}}{These endpoints did not align. Other
  forms of separation or imprecise comparisons remain possible.}
  \item{\code{No swaps}}{No pair exchanged raters in this design.
  The same rater follows each person through both tasks.}
  \item{\code{Schedule only}, \code{Not checked}}{Scores are pending or
  the scored rows do not meet the conditions above, respectively.}
}
Check why assignments changed and which performance information guided
selection. The scores alone cannot establish whether assignment was
independent of ability. The screen does not fit a population model.
}
\section{Who received a second reading?}{
Use \code{selection} for a two-rater severity comparison with one response
per person and the same set of criteria on every reading. Specify a common
rubric with both rating limits. Use an unanchored RSM or a PCM with
criterion-specific steps. The general graph and double-scoring checks
remain available for larger panels. Repeated readings of the same cell
must be resolved before this check.

\describe{
\item{\code{assignment}}{How the single or first rater was chosen.
Use \code{"random"} for allocation independent of proficiency (including
one common first rater), \code{"background"} for selection by prior
information, or the default \code{"unknown"}.}
\item{\code{sharing}}{How work was chosen for both raters. The same
three choices apply. Use \code{"score"} for independent draws based
on first totals or \code{"quota"} for a fixed number of highest first
totals. A quota couples decisions. The check allows ties at the cutoff.
Check the planned number and tie rule against the original protocol.}
\item{\code{ledger}}{The original first readings for every candidate.
Use the same column names for person, response (if used), rater, criterion
(if used) and score as in the ratings. Add a logical column \code{Selected}
indicating the decision to add a second reading. Repeat this decision on
each criterion. Include unselected people and use \code{NA} for lost marks.
Keep the full roster, timestamps, rule version, reasons for omissions and
tie decisions separately. A match cannot detect a person omitted from
both tables or a reason absent from the records.}
\item{\code{probability}}{Optional numeric vector for \code{"score"}
giving the probability of adding a reading at each possible first total,
in increasing order from the declared minimum total through the maximum.
For two 0 to 5 ratings supply 11 values. Include zeros. If named, use the
totals as names. The rule is assumed common and known. Do not estimate it
from observed selection frequencies and treat it as known.}
}
\code{history} compares every first mark and decision with the retained
rows. Check \code{records} for absent, replaced or inconsistent data
before interpreting \code{methods}. \code{by_total} counts candidates,
recorded decisions and selections by available initial total.
\code{Selected} in the ledger records the decision to assign another
reading. \code{Shared} in the audit requires both complete sets of retained
marks. This check uses the supplied ratings and ledger alone. It cannot
distinguish a lost additional mark from an incorrect selection decision
when a planned reading is absent. To reconcile random loss after selection,
supply the complete assignment plan and \code{missing = "random"} in
\code{rating_records} to \code{\link{fit_mfrm}}, then use the ledger with
\code{\link{mfrm_contrasts}}. Keep the original first marks in the fitted data.

\code{screen} compares mean rubric totals. With one documented first
rater it subtracts the unselected mean from the selected mean. Without a
ledger, it takes the difference between singly rated groups in the order
of \code{raters} and subtracts the mean within-person difference on shared
work. Under random assignment of independent persons, the standard error
uses the sum of group variances divided by their respective sample sizes.
The two-sided Welch approximation flags \code{P < 0.05} for review only.
Insufficient groups, mixed first raters or inconsistent records can yield
\code{NA}. Differences do not identify the rule. Nonlinear selection can
escape detection. The flag never chooses a model.

\code{path} checks the conditional severity contrast at the observed person
totals under the declared rule. \code{Mobile} counts shared persons whose
first total can vary. \code{fixed_given_total} means that no such variation
remains. A feasible swap of unequal subtotals between raters on the same
criteria certifies \code{identified} because it preserves all step and
criterion counts. An inconclusive swap check returns \code{unresolved}.
\code{Boundary} detects a common endpoint for the first listed rater.
Other separating directions can exist. \code{joint_quota} and
\code{unknown_path} leave the path unassessed. Assume no reading-order
effect. This diagnostic neither fits a selection model nor verifies the
information matrix or existence of finite estimates.

\code{methods} concerns ordinary severity inference. A \code{candidate}
still requires the model assumptions and post-fit checks. For \code{review}
check the stated dependency. For \code{withhold} defer the comparison.
Background selection can invalidate a common ability distribution in MML.
CML removes ability by conditioning on the person total, but a score-dependent
selection probability can vary within that total. Even when \code{path}
identifies the contrast, ordinary CML omits this factor. With complete
first marks, MML requires a correctly specified population and rating model,
selection based only on recorded history and distinct selection parameters.
Use \code{\link{mfrm_contrasts}} to check fitted contrasts and their covariance.
}
\value{
With \code{selection}, the returned \code{mfrm_connectivity} list also
contains \code{selection} with assignment rules, history, counts, records,
score screen, path and method advice. The summary omits individual records.
With the default \code{NULL}, the existing return format is unchanged.

With \code{pair_plan}, an \code{mfrm_pair_design} list. \code{planned}
and, when ratings were supplied, \code{observed} give task counts, member
and pair coverage, rater links, location blocks and comparison counts.
The observed comparison totals keep the full scheduled roster and add
replacement raters named on scheduled rows, including rows with blank
scores. A substitute with no scores adds no links. For example, two
scheduled raters and one such substitute give three possible rater
comparisons. At most one is identifiable. The task counts include
only people and raters with scores in that task at the observed stage.
\code{records} retains the original rating IDs and row numbers.
\code{summary()} compares stages and gives
review guidance, including a \code{rotation} table. \code{as.data.frame()}
returns structural comparison counts by default.
\code{plot()} returns a ggplot with percentages and counts. An asterisk
on the observed rater count flags separation in switched pairs. Zero
possible comparisons and unavailable results have separate labels.

For \code{score = NULL} the result contains just \code{double_scoring}.
Its \code{overview} is also returned by \code{summary()}. Inspect
\code{responses}, \code{raters}, \code{pairs} (direct pairs only),
\code{cells} and \code{records} for details. Context columns have a
\code{Context.} prefix. A common response has at least one cell scored
by every active rater (at least two). \code{without_common} removes all
rows of all such responses and reports remaining components and membership
(\code{NA} for a rater left without work). It is \code{NULL} if none are
common. Plots require scored data and use the original assignment graph.

With scores and without \code{pair_plan}, a list containing the multi-facet graph status and counts, per-person score
and subset summaries, facet subsets, and the interior category support flag.
When a rater facet is available, \code{rater_linkage} gives the observed
Person-by-rater component table and the persons whose individual removal
separates the remaining observed panels. This graph uses shared persons,
independently of anchors and shared levels of other facets. Each observed
Person-by-rater pair contributes one edge regardless of the number of criteria
or repeated scores. The Fiedler value is zero for a disconnected graph.
A panel contrast that requires current to cross disconnected components has
infinite effective resistance. These statistics describe assignment structure.

The \code{without_common} entry in \code{rater_linkage} removes all
persons scored by every observed rater together. Several such persons
can carry every link between two panels even when no single person is
a bridge. Check that these performances were scored under comparable
conditions. This sensitivity check uses observed assignments only.
It does not remove rows from the fit or decide whether a contrast is estimable.

The entry gives \code{n_common}, \code{n_remaining} (numbers of units),
\code{n_components} among the remaining raters and \code{membership}
indexed by the original observed rater IDs. An \code{NA} means that the
rater would lose all ratings. If every unit is common there are zero
remaining groups and all memberships are \code{NA}. The entry is
\code{NULL} if fewer than two raters were observed or no units are common.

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
\code{group_anchors} constrain facet means independently of peer counts.

The model fields \code{connected} and \code{n_subsets} can reflect links
through individual facet anchors or group means. For example, two raters
with no shared persons may be in one model subset when their mean is fixed.
Their difference can remain unidentified. The retained graph, rater links
and shared counts use observed assignments only.

Supplying known person or script abilities preserves the observed subset and
overlap counts. Use \code{\link{mfrm_contrasts}} after ordinary RSM/PCM JML
to assess whether the benchmarks identify a particular between-panel contrast.
Use \code{\link{mfrm_anchor_sensitivity}} to release each fixed ability in turn.

With \code{design_rank = TRUE}, \code{design_rank} contains \code{rank},
\code{columns}, \code{deficit} (columns minus rank), \code{full_rank},
\code{reason}, \code{person} and the active \code{facets}. A positive
deficit means some effects cannot be separated. \code{fixed_persons}
counts observed persons with fixed abilities. When the check uses fixed
facet levels or group means, \code{anchored_facets} names those facets.
For explanatory facet formulas, GPCM or an oversized reduced matrix, the rank,
deficit and full-rank flag are \code{NA} and \code{reason} explains why.
The number of columns is reported only for supported designs.
The \code{diagnosis} field explains the result. When a response identifier
is also an active facet and each ID belongs to a single person, a rank
deficit prompts a reminder to check how that column is used.
With \code{design_rank = TRUE}, \code{informative_connectivity} repeats the
connectivity and rank checks after iteratively removing unanchored all-minimum
or all-maximum persons and active facet levels. Its fields include
\code{n_persons_total}, \code{n_persons_informative},
\code{n_persons_extreme_excluded}, \code{extreme_facet_levels},
\code{connected}, \code{n_subsets}, \code{full_rank}, \code{rank},
\code{columns}, and \code{extreme_only_bridge}. The last flag is
\code{TRUE} when the original design was connected and full rank but
the reduced check cannot confirm both properties. This can happen even
with one remaining component or with no informative rows. Inspect the
remaining counts, rank and columns to distinguish these cases.
\code{design_rank} itself always retains the full observed assignments.

When a rank check is requested and the rater facet is active,
\code{rater_links} describes the observed links through the person column
and each other active facet separately. \code{Through} names the column,
\code{Levels} counts its observed levels, \code{SharedLevels} counts levels
used by at least two raters and \code{CommonToAll} counts levels used by
every rater. \code{Groups} counts rater components through that column,
including indirect paths. With graph retention, \code{rater_groups} gives
each rater's group within each column. Compare group numbers only within
the same column. The tables use the original assignments even when
abilities are fixed or the displayed unit is a response.

Shared criteria can link raters who score separate sets of persons.
Conversely, even if two raters score the same persons with known abilities,
their severities can be confounded with the difficulties of the criteria
when each rater scores a different set. Check the intended comparison
with \code{\link{mfrm_contrasts}} after fitting.

Requesting a rank check or retaining the graph gives the list class
\code{mfrm_connectivity}. Otherwise the original plain list is returned.
With graph retention \code{graph$data} contains distinct ID combinations.
The graph omits scores and unrelated columns.

\code{print()} displays key counts and returns the object invisibly.
With a rater facet and \code{response_id}, it also shows how many rater
groups are connected through shared responses within persons. One group
through person IDs can split into several groups through recordings.
If any retained response ID is missing, complete the IDs before counting
these groups. The model rank and person links still refer to the original
design.
\code{summary()} gives the model counts, the requested design rank and,
for a retained graph with a rater facet, the
component table, bridge IDs and a \code{shared} table of rater pairs with
positive overlap. Absent pairs of observed raters share zero units.
The \code{pair_counts} table counts directly linked pairs (\code{Direct})
among all pairs of observed raters (\code{Possible}). The summary computes
\code{without_common} for the selected unit. With \code{unit = "response"},
two recordings of one script count separately. The components plot
notes splits or loss of raters when other units remain.
Bridge IDs are \code{NA} when the graph is already disconnected.
With a rank check the summary has class \code{summary.mfrm_connectivity}.
\code{plot()} returns a ggplot or an interactive plotly widget.
The first line below the title counts groups in the displayed graph.
With a rank check the next lines describe the full design, including any
facets absent from the displayed graph. A response view can therefore
show two groups even when the full design has one.
}
\seealso{
\code{\link{describe_mfrm_data}}, \code{\link{fit_mfrm}}, \code{\link{mfrm_contrasts}}
}
\examples{
# Start with the submitted sheet. Can we separate raters and criteria?
sheet <- load_mfrmr_data("example_operational")
network <- check_mfrm_connectivity(
  sheet, person = "Person", facets = c("Rater", "Criterion"),
  score = "Score", rating_min = 1, rating_max = 4, design_rank = TRUE
)
network$connected
network$design_rank$deficit
network$rater_links
# One component and no rank deficit for this additive design.
# Neither result establishes that missing marks were lost at random.
stopifnot(network$connected, network$design_rank$deficit == 0)

# Selection by the first score

# Only first marks of 1 trigger another reading.
first <- data.frame(Person = 1:5, Rater = "A", Score = c(0,1,1,2,2))
first$Selected <- first$Score == 1
extra <- data.frame(Person = 2:3, Rater = "B", Score = c(0,2))
ratings <- rbind(first[1:3], extra)
audit <- check_mfrm_connectivity(ratings, "Person", "Rater", "Score",
  rating_min = 0, rating_max = 2,
  selection = list(assignment = "random", sharing = "score",
                   ledger = first, probability = c(0,1,0)))
audit$selection$methods
# Both raters are linked but the conditional severity gap is unidentified.
stopifnot(audit$selection$path$Status == "fixed_given_total")


# A second criterion and a later round are different events.
logbook <- data.frame(Writer = 1, Essay = c("a","a","a","a","b"),
  Judge = c("A","A","A","B","B"), Trait = c("x","y","x","x","x"),
  Round = c(1,1,2,1,1))
audit <- check_mfrm_connectivity(logbook, "Writer", c("Judge","Trait"),
  score = NULL, rater_facet = "Judge", response_id = "Essay",
  scoring_occasion = "Round")
summary(audit)
audit$double_scoring$records
# Which response would disconnect judges if lost?
subset(audit$double_scoring$responses, LinksLost > 0)
# Two essays, one shared on trait x. Judge A rescored that trait once.
stopifnot(summary(audit)$SharedResponses == 1, summary(audit)$Rescores == 1)

# The same two essays link A and B. Each judge's overall mean is 2.5.
marks <- data.frame(Writer = c(1:4, 3:6), Judge = rep(c("A", "B"), each = 4),
                    Score = rep(1:4, 2))
links <- check_mfrm_connectivity(marks, "Writer", "Judge", "Score",
  response_id = "Writer", rater_facet = "Judge", double_scoring = TRUE)
links$score_profile
# On the shared essays A averages 3.5 and B averages 1.5.
# Check which essays each judge received before interpreting the gap.

# Two fixed pairs. The first pair is missing both individual ratings.
plan <- data.frame(RatingID = 1:8, Person = rep(1:4, each = 2),
  Group = rep(1:2, each = 4), Activity = rep(c("solo", "talk"), 4),
  Task = c("individual", "shared"), Criterion = c("S", "G"),
  Rater = c("a", "b", "b", "b", "b", "a", "a", "a"))
check_mfrm_connectivity(pair_plan = plan)
actual <- transform(plan, Score = c(1, 2, 0, 1, 2, 1, 1, 2))[-c(1, 3), ]
x <- check_mfrm_connectivity(actual, pair_plan = plan, rating_min = 0, rating_max = 2)
summary(x)
# Compare the same people and raters despite missing individual work.
summary(x)$stability
as.data.frame(x, component = "persons")
subset(as.data.frame(x, component = "records"), Status == "missing_record")
plot(x)

# A planned switch can separate severity even when the assignment is connected.
plan$Rater <- c("a", "b", "b", "a", "a", "a", "b", "b")
actual <- transform(plan, Score = c(1, 0, 1, 2, 2, 1, 0, 1))
x <- check_mfrm_connectivity(actual, pair_plan = plan, rating_min = 0, rating_max = 2)
rotation <- as.data.frame(x, component = "rotation")
rotation
# All pairs can be classified, yet the observed severity gap has no finite MLE.
observed <- subset(rotation, Stage == "Observed")
stopifnot(observed$Pairs == observed$ClassifiablePairs,
          observed$Separation == "Detected")
subset(as.data.frame(x, component = "pairs"), Stage == "Observed" & Switched)

# Check incomplete two-rater operational assignment (48 persons, 6 raters, 3 criteria)
ratings <- load_mfrmr_data("example_operational")
conn <- check_mfrm_connectivity(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score", rating_min = 1, rating_max = 4, design_rank = TRUE
)
conn$connected
conn$n_subsets
conn$rater_linkage
# Check for information lost after removing extreme totals.
conn$informative_connectivity

# Both raters score every person, each on a separate pair of criteria.
z <- expand.grid(Person = 1:8, Criterion = 1:4)
z$Rater <- ifelse(z$Criterion <= 2, "A", "B")
z$Score <- (z$Person + z$Criterion) \%\% 3
known <- data.frame(Facet = "Person", Level = as.character(1:8),
                    Anchor = seq(-0.7, 0.7, length.out = 8))
check <- check_mfrm_connectivity(z, "Person", c("Rater", "Criterion"),
                                 "Score", anchors = known, keep_graph = TRUE)
check$rater_links
check$design_rank$deficit # 1
plot(check, "facets", facets = c("Criterion", "Rater"))

# Compare fixing two criteria scored by A with fixing one per rater.
criterion_rank <- function(ids) {
  a <- data.frame(Facet = "Criterion", Level = as.character(ids), Anchor = 0)
  check_mfrm_connectivity(z, "Person", c("Rater", "Criterion"), "Score",
                          anchors = a, design_rank = TRUE)$design_rank
}
criterion_rank(c(1, 2))$deficit # 1
criterion_rank(c(1, 3))$deficit # 0, conditional on the external values

# B and C scored the same writer but different scripts.
d <- data.frame(Writer = c("p1", "p1", "p2", "p2", "p3"),
                Rater = c("A", "B", "B", "C", "C"),
                Essay = c("1", "1", "1", "2", "1"), Score = c(0, 1, 2, 1, 0))
g <- check_mfrm_connectivity(d, "Writer", "Rater", "Score", response_id = "Essay")
writers <- summary(g)$shared
scripts <- summary(g, unit = "response")$shared
writers
scripts
# B and C disappear from the shared table when the script must also match.
stopifnot(nrow(writers) == 2L, nrow(scripts) == 1L,
          scripts$RaterA == "A", scripts$RaterB == "B")
plot(g)
plot(g, type = "raters", unit = "response")
plot(g, type = "components", unit = "response")
plot(g, type = "facets", facets = c("Rater", "Writer"))

# Two common recordings keep two panels together. Removing either
# recording alone misses the split. Check the remaining memberships.
audio <- data.frame(Clip = rep(c("a", "b", "c", "d"), c(4, 4, 2, 2)),
                    Judge = rep(LETTERS[1:4], 3), Score = (1:12) \%\% 3)
links <- check_mfrm_connectivity(audio, "Clip", "Judge", "Score",
                                 rater_facet = "Judge", keep_graph = TRUE)
s <- summary(links)
s$pair_counts
s$without_common$membership
stopifnot(length(s$bridges) == 0L, s$without_common$n_components == 2L)

# The assignment graph can be connected while effects are confounded.
id <- check_mfrm_connectivity(d, "Writer", "Rater", "Score",
  response_id = "Essay", design_rank = TRUE)
extra <- check_mfrm_connectivity(d, "Writer", c("Rater", "Essay"), "Score",
  response_id = "Essay")
summary(extra)
plot(extra, unit = "response")
id$design_rank$deficit    # 0
extra$connected           # TRUE
extra$design_rank$deficit # 1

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
