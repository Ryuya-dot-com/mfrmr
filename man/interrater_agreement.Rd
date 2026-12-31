\name{interrater_agreement}
\alias{interrater_agreement}
\title{Compare Ratings of the Same Work or Check Against Reference Grades}
\description{
Use a rating table or fitted model to ask how often judges agree on
the same unit of work. For peers, inspect \code{pairwise$N} before
comparing agreement rates. With independent reference grades, read
\code{table$Compared} and \code{table$Matches}. Agreement describes
coincidence of grades. To estimate a severity difference while adjusting
for the work assigned, use \code{\link{mfrm_contrasts}} on a calibration.
}
\usage{
interrater_agreement(
  data, person = "Person", rater = "Rater", score = "Score",
  context_facets = NULL, unit = NULL, categories = NULL,
  metric = c("all", "exact", "kappa", "gwet_ac2", "krippendorff_alpha", "icc"),
  weights = c("quadratic", "linear", "unweighted"), model_expected = FALSE,
  reference = NULL, reference_score = score, by = NULL
)
}
\arguments{
  \item{data}{A \code{data.frame} or fitted \code{mfrm_fit} object of observed ratings.}
  \item{person}{Character string naming the person identifier column.}
  \item{rater}{Rater identifier column. A fitted calibration first uses
    \code{rating_records$rater} or the saved workflow role. An explicit
    choice must agree with any saved role. Otherwise the fallback is a
    unique rater-like name (including Judge) or the only facet.
    For an ambiguous fit specify \code{rater} explicitly. Check the displayed
    role, especially when reusing fits from earlier versions.
    When comparing with a reference,
    explicitly supplying this argument groups results by rater.}
  \item{score}{Name of the rating column. Peer agreement requires plain numeric scores.
    Reference comparisons also accept ordered grade labels declared in \code{categories}.
    Use \code{NA} for missing grades. Numeric \code{Inf}, \code{-Inf} and
    \code{NaN} trigger an error with the row number in either table.}
  \item{context_facets}{Optional character vector of additional facets identifying rating units.}
  \item{unit}{Optional character vector specifying the full unit identifier columns (e.g., \code{c("Person", "Task")}), overriding \code{person} and \code{context_facets}.}
  \item{categories}{Optional plain numeric vector of declared rubric score categories
    (e.g., \code{0:3}). For raw \code{data.frame} inputs, omitting \code{categories}
    uses the sorted observed distinct score values (preserving invariance to
    uniform rescaling such as 10-point steps) and warns if only two distinct
    scores with gap greater than 1 (e.g., \code{1} and \code{5}), unequal spacing,
    or a shifted constant integer gap greater than 1 (e.g., \code{1, 3, 5}) are
    observed where unobserved rubric categories may exist. For a fitted
    calibration the default is its full declared rubric, including unobserved
    categories. Observed scores outside declared \code{categories} raise an
    error, and \code{model_expected = TRUE} requires \code{categories} to match
    the fitted rubric. For reference comparisons on raw data, give all
    grade labels or values from low to high, including unused categories.
    Numeric matches allow floating-point roundoff as in
    \code{rating_levels} in \code{\link{fit_mfrm}}. With no declared categories, nearly
    identical numeric values within that tolerance share one category.
    Ordered text labels for references are matched literally.}
  \item{reference}{Optional data frame with one independent grade per unit.
    Specify matching keys via \code{unit} or \code{person} and \code{context_facets}.}
  \item{reference_score}{Name of the grade column in \code{reference}. Defaults to \code{score}.}
  \item{by}{Optional grouping column names in the rating table when a reference is supplied.
    Omit both \code{rater} and \code{by} for a pooled comparison.}
  \item{metric}{Agreement family: \code{"all"}, \code{"exact"}, \code{"kappa"}, \code{"gwet_ac2"}, \code{"krippendorff_alpha"}, or \code{"icc"}.}
  \item{model_expected}{Logical. For a unified-engine fit, also compute observed and expected rates and model-based exact kappa on the same usable pairs.}
  \item{weights}{Weighting scheme: \code{"quadratic"}, \code{"linear"}, or \code{"unweighted"}.}
}
\value{
An \code{mfrm_agreement} object with \code{summary}, \code{settings},
\code{pairwise}, \code{table} and \code{model_expected}. For external comparisons,
\code{summary} and \code{table} hold one row per group. Pairwise and model-based
results are \code{NULL}.
}
\details{
For peer ratings the available measures include exact and adjacent
agreement, weighted kappa, Gwet's ordinal \eqn{AC_2}, Krippendorff's
\eqn{\alpha} and two-way random intraclass correlations
(\code{ICC(2,1)} and \code{ICC(2,k)}).

\strong{Independent reference grades.} Supply \code{reference} and leave the
peer-specific metric, weighting and model expectation arguments at their defaults.
Each supplied row counts once. Include planned rows with missing grades to count
absences. A fitted object includes only the retained rows. \code{Planned},
\code{Scored}, \code{Referenced} and \code{Compared} count rows, observed grades,
available reference grades and complete comparisons respectively.
\code{Matches}, \code{Harsher} and \code{MoreLenient} count equal, lower and higher
ratings relative to the external grade. \code{Exact} and \code{WithinOne} give
the proportions equal and at most one step apart among complete comparisons.
\code{MeanAbsoluteError} averages absolute distances in category steps.
\code{MeanHarshness} averages reference minus observed rank, so positive values
indicate lower ratings. When the fit declares \code{direction}, the three
columns \code{Harsher}, \code{MoreLenient} and \code{MeanHarshness} are
named \code{BelowReference}, \code{AboveReference} and
\code{MeanReferenceMinusObserved} respectively. A lower score may
describe less of the construct without implying a stricter rater.
With no comparisons the rates and means are missing.
These are descriptive grade differences. A change in the mix of performances
can change the results even with stable rater severity.

\strong{Peer agreement.} Report the unit, full category order, weighting
scheme and overlap. Rows with a missing score or missing unit or rater ID
are omitted before matching. \code{Units} counts units with at least two
retained ratings. \code{Raters} counts all raters with at least one complete
rating, including those who rated only unshared units. \code{RatersWithPairs}
counts raters who shared at least one unit with another rater.
The \code{metric} argument selects summary rows.
The pairwise table still reports exact agreement, adjacent agreement
and kappa for pairs sharing at least two units.
\code{AdjacentAgreement} includes exact matches and uses positions in
the category order. \code{MeanWeightedKappa} gives each available
rater-pair kappa equal weight, even if their shared counts \code{N}
differ. Inspect \code{pairwise} before interpreting the mean.

The ICC calculations use numeric scores for multiply rated units and
Henderson variance components with negative estimates truncated to zero.
\code{ICC_2_1} concerns one rating. \code{ICC_2_k} reports the absolute
dependability coefficient for the panel mean. Distinguish the intended
panel size from the total number of raters in a sparse assignment.

Model-expected exact agreement uses the sum of products of corresponding
category probabilities for the two raters,
conditional on each fitted person's primary score and independent ratings.
Complete unit-rater pairs with valid probabilities contribute equally. The model
table records pair counts and availability. The ordinary weighted kappa uses
marginal category frequencies.

Gwet's observed agreement averages within-unit agreement over units with
two or more ratings. Expected agreement averages the category proportions
over all rated units. Singletons therefore contribute to expected agreement.
Linear and quadratic agreement weights normalize category differences by the
declared category span \code{max(categories) - min(categories)} whenever two or
more categories are present. Exact and adjacent agreement summaries average over
co-rating pairs, while the rater-pair table reports pairs sharing at least two
rated units.

Each unit-rater combination must have at most one observed rating. Duplicate
combinations are rejected to prevent row-order-dependent overwriting. For repeated
occasions, include the occasion column in \code{unit} or \code{context_facets}
so that the comparison refers to the intended rating occasion.
}
\seealso{
\code{\link{check_mfrm_connectivity}}, \code{\link{fit_mfrm}},
\code{\link{mfrm_contrasts}}
}
\examples{
ratings <- load_mfrmr_data("example_core")
# Compare raters on the same person and criterion, across all four categories.
peers <- interrater_agreement(ratings, person = "Person", rater = "Rater",
                               score = "Score", context_facets = "Criterion",
                               categories = 1:4)
peers$summary
peers$pairwise
# Each pair shares 48 people x 4 criteria. N counts those 192 units.
stopifnot(nrow(peers$pairwise) == 6L, all(peers$pairwise$N == 192L))

grades <- data.frame(tape = 1:4, judge = c("x","x","y","y"),
                     grade = c("B","C","A",NA))
key <- data.frame(tape = 1:4, expert = c("B","A","B","C"))
# Order grades from low to high. Judge y has only one comparable tape.
ref <- interrater_agreement(grades, unit = "tape", score = "grade", by = "judge",
                            categories = c("C","B","A"), reference = key,
                            reference_score = "expert")
ref$table
stopifnot(with(ref$table, all(Matches + Harsher + MoreLenient == Compared)),
          ref$table$Compared[ref$table$judge == "y"] == 1L)

# A lower rating can mean less of a trait. These reference grades are illustrative.
fit <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                rating_min = 1, rating_max = 4,
                direction = list(construct = "Accentedness",
                                 low_label = "No accent", high_label = "Strong accent"))
benchmark <- unique(ratings[c("Person", "Criterion")])
benchmark$Score <- 3
check <- interrater_agreement(fit, unit = c("Person", "Criterion"),
                              rater = "Rater", reference = benchmark)
check$table
stopifnot(with(check$table, all(Matches + BelowReference + AboveReference == Compared)))
}
