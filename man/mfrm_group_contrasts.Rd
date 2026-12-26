\name{mfrm_group_contrasts}
\alias{mfrm_group_contrasts}
\title{Compare Two Latent Ability Means at a Common Covariate Value}
\description{
Estimate focal minus reference differences in latent ability means from a
two-group latent regression. Inspect common covariate support and the raters
linking the groups before interpreting the intervals.
}
\usage{
mfrm_group_contrasts(
  fit, group, covariate, at, reference,
  standardize = NULL, rater_facet = "Rater",
  anchor_levels = NULL, anchor_reason = NULL,
  level = 0.95, se_type = c("model", "sandwich"), support_radius = NULL
)
}
\arguments{
\item{fit}{An unpenalized, unit-weight, additive RSM fit from
\code{\link{fit_mfrm}} using MML, free person abilities, and
\code{population_formula = ~ X + Group} or \code{~ X * Group}.
Refit older saved calibrations to retain the two original predictors.}
\item{group}{Name of the two-level predictor in the person table.}
\item{covariate}{Name of the numeric predictor on the same scale in both
groups. Use a plain column, centering it before fitting if needed.}
\item{at}{Distinct finite covariate values. Each defines a same-value contrast.}
\item{reference}{Observed label of the group to subtract. The other group is focal.}
\item{standardize}{Optional nonnegative weights in the order of \code{at}.
They must have a finite positive sum and are normalized to sum to one.
Use the same distribution for both groups.}
\item{rater_facet}{Name of the fitted rater facet.}
\item{anchor_levels}{Optional character vector of raters assumed to have
the same severity across groups. Each must rate both groups. By default
all shared raters are assumed invariant. Choosing a subset explicitly
requests a separate calibration with all other shared raters split by group.
This requires ordinary centered negative facets, unrestricted common steps,
distinct rating cells and no additional anchors or facet regressions.}
\item{anchor_reason}{Record the substantive basis for the invariance assumption.
Required with \code{anchor_levels}.}
\item{level}{Pointwise confidence level strictly between zero and one.}
\item{se_type}{Model-based or person-clustered sandwich covariance.}
\item{support_radius}{Optional finite nonnegative distance in covariate
units. Count people within this distance of each point, including the
endpoints. Choose a meaningful distance on the original scale. This
diagnostic does not change the estimate or the extrapolation check.}
}
\details{
For a group indicator coded zero for the reference and one for the focal group,
the gap at x is the group coefficient plus x times the interaction coefficient.
The function builds differences of fitted design rows to accommodate other
codings. The variance is \eqn{L V L^T}, using the regression block of the joint
covariance including the group-by-interaction covariance. A fixed residual
SD is treated as known. Intervals condition on the observed covariates,
the specified weights, the fitted rater panel and its invariance assumptions.
They do not cover uncertainty about new raters, measurement error in the
covariate, data-driven anchor selection or simultaneous comparisons.
Sandwich covariance cannot repair bias from a misspecified mean model.
A non-significant differential functioning screen cannot establish invariance.
Compare defensible pre-specified anchor sets as a sensitivity analysis.
The original fit and personal scores are never modified by a split.
}
\value{
A data frame. \code{Target} distinguishes \code{same_x} (both groups at
\code{X}), \code{standardized} (common weighted distribution, \code{X}
gives its mean), and \code{group_means} (each group's own empirical
covariate distribution with one vote per retained person). The last
contrast includes group composition. Estimates, SEs and pointwise
Wald limits are in logits. These are associations.
\code{Status} is \code{provided} or a reason for withholding the estimate
and interval. A point outside either observed range has status
\code{extrapolation}. This also applies to a standardized contrast with
positive weight outside the overlap, even if its weighted mean is inside.
Range overlap alone cannot establish adequate local data. Counts and
range endpoints allow for numerical roundoff.

With no invariant rater in common (\code{no_shared_rater}) or only one
person in either group linking the groups via these raters
(\code{single_person_link}), the comparison is withheld. Count each person
once across all invariant raters in \code{LinkedPersons}. For sandwich
inference, \code{single_person_regression} means that removing one person
would make this particular regression contrast inestimable. A unique value
of a continuous covariate alone does not trigger this rule. These checks
cannot guarantee precise inference when support is sparse. Examine the
\code{support}, \code{points}, \code{raters} and \code{basis} attributes
for group ranges, exact counts and weights at the specified points, unique
person counts by rater, assumed invariance and the refit indicator.
With \code{support_radius}, \code{points} also includes the radius and
nearby person counts for each group. The \code{local_raters} attribute
breaks these counts down by rater. A person may have several raters.
A confounded population and facet design can stop at calibration.
}
\examples{
d <- mfrmr_example_core
p <- unique(d[c("Person", "Group")])
# Synthetic pre-score for illustration only
p$X <- rep(c(-1.5, -.5, .5, 1.5), length.out = nrow(p))
f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
  method = "MML", rating_min = 1, rating_max = 4,
  population_formula = ~ X * Group, person_data = p)
g <- mfrm_group_contrasts(f, "Group", "X", c(-1, 0, 1), reference = "A",
                          standardize = c(1, 2, 1), support_radius = .5)
g
attr(g, "points", exact = TRUE)
attr(g, "raters", exact = TRUE)
request <- list(group = "Group", covariate = "X", at = c(0, 2), reference = "A")
summary(f, group_contrasts = request, se_type = "sandwich")$group_contrasts
}
\seealso{\code{\link{mfrm_contrasts}}, \code{\link{analyze_dff}},
\code{\link{render_mfrm_report}}}
