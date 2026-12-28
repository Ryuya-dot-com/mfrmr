\name{compute_information}
\alias{compute_information}
\title{Compute Category Probability and Fisher Test Information Curves}
\description{
Evaluates Fisher test information \eqn{I(\theta)}, conditional standard error \eqn{\mathrm{SE}(\theta) = 1 / \sqrt{I(\theta)}}, expected total score, and reference category probability curves across a grid of latent ability values for \code{"RSM"}, \code{"PCM"}, and \code{"GPCM"} calibrations.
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
An S3 object of class \code{"mfrm_information"} containing \code{test_information} (\code{Theta}, \code{Information}, \code{SE}, \code{ExpectedScore}) and \code{category_curves} (\code{ScaleLevel}, \code{Theta}, \code{Category}, \code{Probability}). Supports \code{\link{plot.mfrm_fit}}.

With \code{by}, \code{level_information} gives each level's exposure
(\code{Count}), additive \code{Information}, share of total information
(\code{InformationShare}), mean \code{ExpectedRating} per rating, and
conditional SE of the remaining plan (\code{SEWithout}). A share is missing
when total information is zero. The remaining SE is missing when no
information remains. \code{level_curves} gives category probabilities
averaged over the level's contexts in proportion to their counts.
}
\details{
To ask how precisely one script can be measured near a cut, supply its
planned counts and read \code{SE} in logits at the cut's \code{Theta}.
The default counts each observed facet combination once. In an incomplete
design this can describe more ratings than any one person received.
Compare \code{rating_count} (the total in this calculation) with
\code{observed_mean_count} (the sum of positive calibration weights
per retained person, averaged across persons). For an individual's precision,
supply that person's actual or planned combinations and counts.
The pooled total describes a hypothetical person receiving all ratings.
Record \code{exposure_basis}, the \code{exposures} table and the ability
grid. With observed exposure, non-unit calibration weights are treated as
frequencies for this precision calculation.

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

Information is additive for conditionally independent ratings with fixed
calibration. Contributions depend on both exposure and precision per
rating. Removing a level drops all its counts without reallocating them.
Conditional SE does not propagate calibration uncertainty. For average
exposure, SE is based on mean information across people, which can differ
from the mean of their individual SEs.
Fitted calibrations report the exposure basis and counts and flag new
combinations of calibrated levels in
\code{exposures$ObservedContext}. An unsupported or numerically unready
calibration cannot be used for a precision curve.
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

plan <- transform(unique(ratings[c("Rater", "Criterion")])[1:2, ], Count = 1L)
person <- compute_information(fit, rating_plan = plan)
stopifnot(person$rating_count == 2)
plot(person)

raters <- compute_information(fit, c(-3, 3), 61L, by = "Rater")
# SEWithout drops the rater's ratings, with no replacement or refitting.
at_zero <- subset(raters$level_information, Theta == 0)
at_zero
total <- subset(raters$test_information, Theta == 0)
stopifnot(abs(sum(at_zero$Information) - total$Information) < 1e-10,
          all(at_zero$SEWithout >= total$SE))
plot(raters, type = "level_information")
}
