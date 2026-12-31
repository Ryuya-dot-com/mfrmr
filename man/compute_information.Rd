\name{compute_information}
\alias{compute_information}
\title{Check measurement precision for a rating plan}
\description{
How precise is a proposed set of ratings near a decision threshold?
Supply a fitted model and, for an individual plan, the facet levels and
rating counts. Check \code{rating_count} first. Then read \code{SE} in
\code{test_information} at the ability of interest. The default counts
each observed combination once, which can exceed any one person's workload.
\code{ProjectionBasis} assumes conditionally independent ratings.
Check \code{SourceRecordStatus} and \code{SourceRecordHold} before using
a projection. Four copies of one judgment provide one observation.
Four fresh independent ratings in the same context quadruple information
and halve the conditional SE.
}
\usage{
compute_information(
  fit, theta_range = c(-6, 6), theta_points = 201L, rating_plan = NULL,
  exposure_basis = c("unique_contexts", "observed_total", "per_person_average"),
  by = NULL)
}
\arguments{
  \item{fit}{A fitted model object returned by \code{\link{fit_mfrm}}.}
  \item{theta_range}{Numeric vector of length 2 giving the lower and upper logit bounds of the \code{theta} grid (default \code{c(-6, 6)}).}
  \item{theta_points}{Integer number of evaluation points along \code{theta_range} (default \code{201L}).}
  \item{rating_plan}{Optional \code{data.frame} with every non-Person facet and positive integer \code{Count} for one person's planned ratings. Omit \code{exposure_basis} when supplying a plan. Supply calibrated levels only and combine repeated combinations in \code{Count}.}
  \item{by}{Optional name of one calibrated facet, for example \code{"Item"}
  or \code{"Rater"}. Return curves for each level represented in the plan.}
  \item{exposure_basis}{With observed ratings, use \code{"observed_total"} for all retained exposure or \code{"per_person_average"} to divide by the number of retained persons. With the argument omitted, the reference curve counts each observed context once.}
}
\value{
An \code{mfrm_information} object. In \code{test_information}, each
\code{Theta} has Fisher \code{Information}, a conditional standard error
\eqn{1 / \sqrt{I(\theta)}} in ability units when information is positive,
and an \code{ExpectedScore} summed over the rating counts in original rubric
points. The reference probabilities are in \code{category_curves}
(\code{ScaleLevel}, \code{Theta}, \code{Category}, \code{Probability}).
When the fit declares \code{direction}, the result retains that declaration
and its \code{direction_note}. The horizontal axis names the construct and
the caption gives its low and high rating labels.
See \code{\link{plot.mfrm_fit}} for plotting options.

With \code{by}, \code{level_information} gives each level's exposure
(\code{Count}), additive \code{Information}, share of total information
(\code{InformationShare}), mean \code{ExpectedRating} per rating, and
conditional SE of the remaining plan (\code{SEWithout}). A share is missing
when total information is zero. The remaining SE is missing when no
information remains. \code{level_curves} gives category probabilities
averaged over the level's contexts in proportion to their counts.
}
\details{
\subsection{Whose ratings are counted?}{
For an RSM, PCM or GPCM fit, supply \code{rating_plan} to evaluate a
specific script's design. Choose an ability grid that includes the cut
in logits. A cut on the original rubric requires a separate conversion.
The plan must use calibrated facet IDs. Leading and trailing whitespace
is removed with a warning before matching levels and checking duplicates.
Import long numeric IDs as character strings to avoid loss of precision.
Compare \code{rating_count} (the total in this calculation) with
\code{observed_mean_count} (the sum of positive calibration weights
per retained person, averaged across persons).
The pooled total describes a hypothetical person receiving all ratings.
Record \code{exposure_basis}, the \code{exposures} table and the ability
grid. With observed exposure, non-unit calibration weights are treated as
frequencies for this precision calculation.
}

\subsection{Which probabilities are plotted?}{
For a fit using \code{step_formula}, \code{category_curves} give the
probabilities for each observed pair at its calibrated location and
discrimination. The two facet names and levels identify each pair.
A rating plan for these fits must use observed pairs.
Other reference \code{category_curves} set facet locations to zero. For item
response probabilities at the calibrated difficulties use
\code{by = "Item"} and inspect \code{level_curves}. For a binary item,
the probability of the higher score gives the item response curve.
\code{plot(x, type = "ccc")} uses the level curves when supplied and
the reference curves otherwise. Use \code{type = "level_information"}
to compare contributions on a shared scale.
}

\subsection{When can information be added?}{
Information is additive for conditionally independent ratings with fixed
calibration. Contributions depend on both exposure and precision per
rating. Removing a level drops all its counts without reallocating them.
Conditional SE does not propagate calibration uncertainty. For average
exposure, SE is based on mean information across people, which can differ
from the mean of their individual SEs.
Fitted calibrations report the exposure basis and counts and flag new
combinations of calibrated levels in
\code{exposures$ObservedContext}. An unsupported or numerically unready
calibration cannot be used for a precision curve. If several criteria share
one impression of a performance, adding their information can overstate
precision. A curve does not verify independence or supply an individual
posterior standard deviation.
}
}
\seealso{
\code{\link{fit_mfrm}}, \code{\link{classification_table}}, \code{\link{score_mfrm_bundle}}, \code{\link{plot.mfrm_fit}}
}
\examples{
ratings <- load_mfrmr_data("example_core")
fit <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score")

info <- compute_information(fit, theta_range = c(-4, 4), theta_points = 81L)
# Compare the center and both ends for one rating per observed context.
subset(info$test_information, Theta \%in\% c(-4, 0, 4))
plot(info, type = "information")

# A specific script gets two independent ratings of Content.
plan <- data.frame(Rater = c("R01", "R02"), Criterion = "Content", Count = 1L)
person <- compute_information(fit, rating_plan = plan)
# At zero logits, compare the conditional SE for 16 versus two ratings.
c(default = info$rating_count, planned = person$rating_count)
subset(person$test_information, Theta == 0)
stopifnot(person$rating_count == 2,
          subset(person$test_information, Theta == 0)$SE >
            subset(info$test_information, Theta == 0)$SE)
plot(person)
# One impression used across criteria invalidates an independent-rating SE.
shared <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                   rating_records = list(dependence = "halo"))
scenario <- compute_information(shared, rating_plan = plan, theta_points = 3)
# Read this only as a forecast for a new, independently scored plan.
subset(scenario$test_information, Theta == 0)

raters <- compute_information(fit, c(-3, 3), 61L, by = "Rater")
# SEWithout drops the rater's ratings, with no replacement or refitting.
at_zero <- subset(raters$level_information, Theta == 0)
at_zero
total <- subset(raters$test_information, Theta == 0)
stopifnot(abs(sum(at_zero$Information) - total$Information) < 1e-10,
          all(at_zero$SEWithout >= total$SE))
plot(raters, type = "level_information")
}
