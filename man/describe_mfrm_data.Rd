\name{describe_mfrm_data}
\alias{describe_mfrm_data}
\title{Find Missing Scores and Gaps in a Rating Plan}
\description{
Which of the assigned ratings reached the analysis? Supply a score
table and, when available, the planned roster in \code{expected_design}.
Read \code{summary(x)$missing} for missing fields on submitted rows and
\code{x$structural_missingness$summary} for absent assignments. A complete
score column can coexist with missing assignments.
}
\usage{
describe_mfrm_data(
  data, person = NULL, facets = NULL, score = NULL, weight = NULL,
  rating_min = NULL, rating_max = NULL, keep_original = TRUE,
  missing_codes = NULL, include_person_facet = FALSE,
  include_agreement = TRUE, rater_facet = NULL, context_facets = NULL,
  agreement_top_n = NULL, expected_design = NULL, min_linking_persons = 2L,
  category_policy = NULL, repeated_ratings = c("review", "independent"),
  comparisons = NULL, spec = NULL, rating_levels = NULL, rating_records = NULL,
  direction = NULL)
}
\arguments{
  \item{data}{A \code{data.frame} of observed ratings.}
  \item{person}{Character string naming the person identifier column.}
  \item{facets}{Character vector naming non-person facet columns.}
  \item{score}{Name of the rating column. Use plain scores as described in
    \code{\link{fit_mfrm}}. Check the original scale before converting imported data.}
  \item{weight}{Optional character string naming an observation weight column.}
  \item{rating_records}{Assignment records and assumptions as in \code{\link{fit_mfrm}}.
    The roster may also be supplied via \code{expected_design}. Supply one roster.
    Inspect \code{person_intervals} on the returned description before fitting.}
  \item{direction}{Optional named list with \code{construct}, \code{low_label},
    \code{high_label} and optional \code{decision}. Declare both endpoints
    or supply all \code{rating_levels}. Labels describe the input as recorded.
    The default with labels is \code{"none"} for no pass/fail decision.
    Choose \code{"higher"} or \code{"lower"} to allow inclusive Fair(M)
    cuts in the workflow. See \code{\link{mfrm_analysis}} for speech ratings.}
  \item{rating_levels}{All numeric rubric grades in strictly increasing
    order, including unused grades. For ordered half points use
    \code{seq(1, 4, by = 0.5)}. Omit \code{rating_min} and \code{rating_max}
    when declaring grades. Each adjacent transition is one model step.}
  \item{rating_min}{Optional integer minimum rubric score.}
  \item{rating_max}{Optional integer maximum rubric score.}
  \item{keep_original}{Logical; preserve the original rubric codes (default). Explicitly choose FALSE or category_policy = "collapse" to close gaps.}
  \item{missing_codes}{As in \code{\link{fit_mfrm}}, \code{TRUE} applies the default codes to scores only.
An explicit vector applies to scores and identifiers. If a code is also a valid
identifier, replace it with \code{NA} in the score column only before analysis.}
  \item{include_person_facet}{Logical; whether to include individual person exposure rows in element tables.}
  \item{include_agreement}{Logical; whether to compute pairwise rater overlap and exact agreement summaries (default \code{TRUE}).}
  \item{rater_facet}{Optional character string identifying the rater facet for overlap and missingness summaries.}
  \item{context_facets}{Optional non-rater context facets defining rating
    units within a person. The person is always part of the unit.}
  \item{agreement_top_n}{Optional positive integer limiting the number of
    rows returned in table order, including pairs with no shared work.
    The summary still covers all pairs.}
  \item{expected_design}{Optional score-free roster with one row per planned
    rating cell. Include the person and facet columns exactly once each.
    Match IDs to the ratings, including any leading zeros.}
  \item{min_linking_persons}{Minimum distinct persons per facet level
    (default \code{2L}). Levels below this count contribute to
    \code{linkage_summary$SparseLevels}.}
  \item{category_policy}{Optional category-gap handling policy (\code{"preserve"} or \code{"collapse"}).}
  \item{repeated_ratings}{Policy for duplicate person-by-facet cells (\code{"review"} or \code{"independent"}).}
  \item{comparisons}{Optional subgroup comparison specification.}
  \item{spec}{Optional named specification list shared with \code{\link{fit_mfrm}}.
The description uses the column names, weights, rubric, missing codes,
category policy and repeated-rating policy. Supply each of these here
or directly, only once. Estimation options do not fit a model here.}
}
\value{
For the selected or recognized rater column, \code{category_use}
lists the number of retained rating rows, the source of the grade
range, the permitted and observed ranges and unused grades. The input
check uses the common rubric. \code{Steps} is \code{"Not fitted"} at
this stage. After fitting, the workflow uses the union of the permitted
grades on each rater's assigned ladders. See \code{\link{mfrm_analysis}}.

Start with \code{structural_missingness$summary} when a roster is
available. \code{CoverageRate} divides the number of distinct planned
cells with a retained rating by all distinct planned cells. A repeat or
an extra off-roster rating cannot replace an uncovered cell. Use
\code{structural_missingness$missing_expected_cells} to locate the gaps.
Report the roster keys, score limits and exclusion rules with coverage.

In \code{missing_rate_summary}, \code{Missing}, \code{NonMissing} and
\code{MissingRate} describe the original input, before recoding.
\code{CodedMissing} counts additional fields recoded as missing.
\code{TotalMissing} and \code{TotalMissingRate} include both sources per
column, with all supplied rows in the denominator. The \code{missing} table
from \code{summary()} ranks columns by total missing count. A row with
several missing fields contributes once per affected column. To assess
planned ratings absent from the input, supply \code{expected_design} and
inspect \code{structural_missingness}. Counts cannot identify why a rating
is missing.

The full \code{missing_by_level} table counts \code{MissingScores} among
\code{InputRows} for each facet level, including repeated rows and missing
score codes. A missing level ID forms an \code{NA} group. The optional person
breakdown uses the label \code{Person}. With \code{expected_design},
\code{MissingExpectedCells} counts distinct planned cells with no usable
rating. \code{AbsentCells} have no matching row. \code{ExcludedCells} have
matching rows but none retained, for example because of missing scores or
zero weights. Their sum divided by \code{ExpectedCells} gives
\code{MissingExpectedRate}. Observed cells outside the roster are counted
separately. Rates with a zero denominator are \code{NA}. Each facet counts
the same design, so sum levels within a single facet only.

\code{summary()} shows up to \code{top_n} affected levels per facet, ordered by
decreasing planned gap rate when a roster is supplied and otherwise by
missing score rate. The ranking is descriptive. Check the denominators and
rating records before interpreting a difference.

In \code{linkage_summary}, \code{LinkingPersons} counts people observed
at two or more levels of a facet. Even with \code{SparseLevels = 0}, two
raters can have no people in common. Inspect \code{agreement$pairs$N} for
the number of shared rating units and use \code{\link{check_mfrm_connectivity}}
to investigate disconnected designs.

In \code{agreement$pairs}, \code{Exact} and \code{Adjacent} divide the
respective counts by \code{N}. Each shared unit counts once per rater
pair. Adjacent includes exact matches and differences of at most one
category position on the full rubric. For example, on a scale with half
points, 1 and 2 are two steps apart. \code{MeanDiff} (first rater minus
second), \code{MAD} (mean absolute difference) and \code{Corr} use the
numeric scores after any recoding. The overall agreement rates pool the
counts across pairs, with \code{TotalPairs} as the denominator.

For repeated ratings within a unit, this descriptive table compares
each rater's weighted mean position without rounding. A mean halfway
between two positions matches neither one exactly. Score differences and
correlations use weighted mean scores. For agreement by occasion, include
the occasion among the facets. \code{\link{interrater_agreement}} requires
a single rating per rater and unit.

With a supplied or recognized rater facet, \code{missing_by_other_score}
groups cells by the number of other raters with scores (\code{OtherRaters})
and their mean (\code{OtherMean}). Matches require the same person and
all remaining facets. The focal rater is excluded from the mean. Include
task and occasion among the facets if needed to distinguish work samples.
Each other rater contributes one mean of their retained scores, ignoring
the magnitude of positive weights. With no other scores the mean is missing.

The denominator \code{Cells} counts distinct roster cells if
\code{expected_design} is given, excluding off-roster cells from the
comparison. Otherwise it counts distinct supplied cells with complete IDs.
A retained score takes precedence over an unusable repeat. Among cells
without a retained score, \code{MissingScoreCells} have at least one
missing score, \code{OtherExcludedCells} have other exclusions such as
zero weights, and \code{AbsentCells} have no row. Their total divided by
\code{Cells} is \code{UnavailableRate}. Differences by other raters'
scores do not identify the missing scores or the missingness mechanism.

Supply the full rubric limits when an endpoint might be unused. For
example, use \code{rating_min = 1, rating_max = 5} on a five-point
rubric even when most scores are 4 or 5. With the default preservation
policy, \code{score_distribution} includes zero counts. A warning for
a single rating next to an internal gap identifies its original input
row, including when earlier rows were excluded.

The \code{score_concentration} table reports the minimum and maximum
and, for at least three categories, the bottom and top two categories.
\code{From} and \code{To} are inclusive scores on the common scale after
any recoding. The two bands overlap on a three-category scale.
\code{RawN} and \code{RawPercent} use retained rows, while \code{WeightedN}
and \code{Percent} use the sum of their weights. For rating-specific
limits after calibration, see \code{\link{diagnose_mfrm}}.

The \code{row_events} table records one-based input row, original column name, reason and retention flag for affected ratings. An additional repeated observation has a cell-level reason and an unspecified column.

An S3 object of class \code{"mfrm_data_description"} supporting \code{print()} and \code{summary()}, containing design counts, category distributions, element exposure summaries, rater overlap tables, and structural missingness checks.
}
\seealso{
\code{\link{check_mfrm_connectivity}}, \code{\link{interrater_agreement}}, \code{\link{fit_mfrm}}
}
\examples{
ratings <- load_mfrmr_data("example_operational")
desc <- describe_mfrm_data(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  rating_min = 1, rating_max = 4,
  expected_design = load_mfrmr_data("example_operational_design")
)
# The roster has 288 assignments. The file contains only 282 rows.
summary(desc)$overview
summary(desc)$missing
desc$score_concentration
# Compare actual use with the declared scale before fitting.
desc$category_use
head(desc$missing_by_other_score)
# No score is missing in the submitted rows, yet six planned cells are absent.
coverage <- desc$structural_missingness$summary
coverage
# Find which records to request before fitting. Do not fill them with zero.
head(desc$structural_missingness$missing_expected_cells)
stopifnot(coverage$MatchedCells == 282, coverage$ExpectedCells == 288,
          abs(coverage$CoverageRate - 282 / 288) < 1e-10)
r <- subset(desc$missing_by_level, Facet == "Rater")
r
stopifnot(sum(r$MissingScores) == 0, sum(r$AbsentCells) == 6,
          sum(r$MissingExpectedCells) == coverage$MissingExpectedCells)

# On a half-point scale, a one-point difference exceeds one rubric step.
half <- data.frame(Person = rep(1:3, 2), Rater = rep(c("A", "B"), each = 3),
                   Score = c(1, 1, 1, 1, 1.5, 2))
pair <- describe_mfrm_data(half, "Person", "Rater", "Score",
                           rating_levels = c(1, 1.5, 2))$agreement$pairs
pair[c("N", "ExactCount", "AdjacentCount", "MAD")]
stopifnot(pair$N == 3, pair$ExactCount == 1, pair$AdjacentCount == 2)
}
