\name{describe_mfrm_data}
\alias{describe_mfrm_data}
\title{Summarize Rating Design Structure, Sparsity, Overlap, and Missing Codes}
\description{
Check which planned ratings reached calibration. Summaries cover category
frequencies, exposure, overlap, connectivity, duplicate cells, missing
codes and gaps relative to a planned roster (\code{expected_design}).
}
\usage{
describe_mfrm_data(
  data, person = NULL, facets = NULL, score = NULL, weight = NULL,
  rating_min = NULL, rating_max = NULL, keep_original = TRUE,
  missing_codes = NULL, include_person_facet = FALSE,
  include_agreement = TRUE, rater_facet = NULL, context_facets = NULL,
  agreement_top_n = NULL, expected_design = NULL, min_linking_persons = 2L,
  category_policy = NULL, repeated_ratings = c("review", "independent"),
  comparisons = NULL, spec = NULL, rating_levels = NULL, rating_records = NULL)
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
  \item{agreement_top_n}{Optional integer limiting displayed pairwise overlap rows.}
  \item{expected_design}{Optional score-free roster with one row per planned
    rating cell. Include the person and facet columns exactly once each.
    Match IDs to the ratings, including any leading zeros.}
  \item{min_linking_persons}{Minimum shared persons treated as adequate pairwise rater linkage (default \code{2L}).}
  \item{category_policy}{Optional category-gap handling policy (\code{"preserve"} or \code{"collapse"}).}
  \item{repeated_ratings}{Policy for duplicate person-by-facet cells (\code{"review"} or \code{"independent"}).}
  \item{comparisons}{Optional subgroup comparison specification.}
  \item{spec}{Optional named specification list shared with \code{\link{fit_mfrm}}.
The description uses the column names, weights, rubric, missing codes,
category policy and repeated-rating policy. Supply each of these here
or directly, only once. Estimation options do not fit a model here.}
}
\value{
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
summary(desc)$overview
summary(desc)$missing
desc$score_concentration
head(desc$missing_by_other_score)
# No score is missing in the submitted rows, yet six planned cells are absent.
coverage <- desc$structural_missingness$summary
coverage
r <- subset(desc$missing_by_level, Facet == "Rater")
r
stopifnot(sum(r$MissingScores) == 0, sum(r$AbsentCells) == 6,
          sum(r$MissingExpectedCells) == coverage$MissingExpectedCells)
}
