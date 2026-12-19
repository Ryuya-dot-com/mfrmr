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
  \item{rating_plan}{Optional \code{data.frame} with every non-Person facet and positive integer \code{Count} for one person's planned ratings. Supply calibrated levels only and combine repeated combinations in \code{Count}.}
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
# Saved JML calibration of example_core; see fit_mfrm() for estimation.
saved <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))
fit <- saved$fit

info <- compute_information(fit, theta_range = c(-4, 4), theta_points = 81L)
head(info$test_information)
plot(info, type = "information")

raters <- compute_information(fit, c(-3, 3), 61L, by = "Rater")
subset(raters$level_information, Theta == 0)
plot(raters, type = "level_information")
}
