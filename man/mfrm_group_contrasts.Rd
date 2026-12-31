\name{mfrm_group_contrasts}
\alias{mfrm_group_contrasts}
\title{Compare group means on a common ability scale}
\description{
For a two-group latent regression fit, estimate mean ability in the
focal group minus mean ability in the reference group. Specify the
covariate values at which to compare groups. Check \code{Target} and
\code{Status} before reading \code{Estimate} and its limits in logits.
Use \code{\link{analyze_dff}} for a question about a rater's severity
across groups.
}
\usage{
mfrm_group_contrasts(
  fit, group, covariate, at, reference,
  standardize = NULL, rater_facet = "Rater",
  anchor_levels = NULL, anchor_reason = NULL,
  level = 0.95, se_type = c("model", "sandwich"),
  support_radius = NULL, primary = NULL,
  adjust = c("none", "bonferroni")
)
}
\arguments{
\item{fit}{An unpenalized, unit-weight, additive RSM fit from
\code{\link{fit_mfrm}} using MML, free person abilities, and
\code{population_formula = ~ X + Group} or \code{~ X * Group}.
Eligible fits saved since 0.4.15 retain both original predictors.
For earlier fits, see \code{\link{mfrmr_migration}}.}
\item{group}{Name of the two-level predictor in the person table.}
\item{covariate}{Name of the numeric predictor on the same scale in both
groups. Use a plain column, centering it before fitting if needed.}
\item{at}{Distinct finite covariate values. Each defines a same-value contrast.}
\item{reference}{Observed label of the group to subtract. The other group is focal.}
\item{standardize}{Optional nonnegative weights in the order of \code{at}.
They must have a finite positive sum and are normalized to sum to one.
Use the same distribution for both groups.}
\item{rater_facet}{Name of the fitted facet used to identify shared raters.
If omitted, the comparison uses the rater saved with the calibration or
workflow, falling back to \code{"Rater"} when no role was saved.
An explicit name takes precedence. Check \code{attr(g, "basis")$RaterFacet}
and \code{attr(g, "support")$LinkedPersons} in the result \code{g}.}
\item{anchor_levels}{Optional character vector of raters assumed to have
the same severity across groups. Each must rate both groups. By default
all shared raters are assumed invariant. Choosing a proper subset
requests a separate calibration with all other shared raters split by group.
This requires ordinary centered negative facets, unrestricted common steps,
distinct rating cells and no additional anchors or facet regressions.}
\item{anchor_reason}{Record the substantive basis for the invariance assumption.
Required with \code{anchor_levels}.}
\item{level}{Nominal confidence level strictly between zero and one.
Applies to each row by default or to the requested family under Bonferroni
adjustment.}
\item{se_type}{Model-based or person-clustered sandwich covariance.}
\item{support_radius}{Optional finite nonnegative distance in covariate
units. Count people within this distance of each point, including the
endpoints. Choose a meaningful distance on the original scale. This
diagnostic does not change the estimate or the extrapolation check.}
\item{primary}{Optional label for one planned comparison. Use a numeric
value in \code{at}, \code{"standardized"} with \code{standardize} weights,
or \code{"group_means"}. The default \code{NULL} marks no row. The label
does not change estimates, eligibility or interval widths.}
\item{adjust}{Use \code{"none"} for pointwise intervals (default), or
\code{"bonferroni"} for a family specified before inspecting results.
The family includes every point in \code{at}, the optional standardized
contrast and the group means contrast, including withheld rows.}
}
\details{
For example, a negative B minus A estimate means lower predicted mean
ability in B for the comparison shown. The same-value contrast holds
the pre-score fixed. Standardization applies a common set of weights
to these contrasts. In this linear model it gives the gap at their
weighted mean, subject to support at every positively weighted point.
Using each group's own pre-scores also reflects differences in composition.
These associations do not identify the effect of changing group membership.

For a group indicator coded zero for the reference and one for the focal group,
the gap at x is the group coefficient plus x times the interaction coefficient.
The function builds differences of fitted design rows to accommodate other
codings. The variance is \eqn{L V L^T}, using the regression block of the joint
covariance including the group-by-interaction covariance. A fixed residual
SD is treated as known. The intervals condition on observed covariates,
specified weights, the fitted rater panel and its invariance assumptions.
They do not account for new raters, covariate measurement error or
data-driven selection of anchors or comparisons.

For a Bonferroni family of size \eqn{m}, each two-sided Wald interval
uses tail probability \eqn{(1-\mathrm{level})/(2m)} on each side.
Pointwise intervals use \eqn{m=1}. A primary label does not restrict
the family. The adjustment relies on the validity of the individual
intervals and gives no finite-sample guarantee. An interval containing
zero does not establish equivalence.

Sandwich covariance cannot repair bias from a misspecified mean model.
Rater differential facet functioning (DFF) concerns group-specific
severity. This function estimates group differences in mean ability.
A non-significant DFF screen cannot establish invariance.
Compare defensible pre-specified anchor sets as a sensitivity analysis.
The original fit and personal scores are never modified by a split.
}
\section{Plotting a comparison}{
Use \code{plot(fit, type = "group_contrasts", group_contrasts = request)}
or the same call on a workflow. Supply the comparison arguments from
\code{group} through \code{adjust} as a named list, putting \code{level}
and \code{se_type} directly on the plot call. Summaries and plots use the
same rater facet as the fit or workflow unless the request specifies one.

\itemize{
\item \code{view = "forest"} shows the requested points in order,
followed by common weights (if supplied) and the group-specific means.
Positive means the focal group is higher. The default is \code{se_type = "model"}.
Use \code{"sandwich"} for person-clustered intervals or \code{"both"} to
compare intervals for the same pre-specified family. A row with no point
gives the withholding reason. Check \code{p$data$Status} and
\code{p$data$SinglePerson} for each series.
\item \code{view = "support"} compares each group's observed range with
the requested points. A cross marks extrapolation. Points inside both
ranges can still be poorly supported or unidentified. Check the counts
and weights in \code{p$data}.
\item \code{view = "sensitivity"} requires a completed split refit. It
compares estimates for all shared raters versus the specified invariant
subset. An absent estimate makes the change unavailable. No interval
is drawn for the change. Use one covariance method for this view.
}
Use \code{per_page}, \code{page} and \code{ask} to paginate the forest and
sensitivity views as in \code{\link{plot.mfrm_fit}}. All pages keep the
original family and the same horizontal scale.
}
\value{
A data frame. \code{Target} distinguishes \code{same_x} (both groups at
\code{X}), \code{standardized} (common weighted distribution, \code{X}
gives its mean), and \code{group_means} (each group's own empirical
covariate distribution with one vote per retained person). The last
contrast includes group composition. Estimates, SEs and Wald limits
are in logits. These are associations between group and mean ability.
\code{Primary} flags the planned row, including when withheld.
\code{Adjustment} and \code{Level} record the requested interval settings.
\code{Status} is \code{provided} or a reason for withholding the estimate
and interval. For an otherwise eligible fit, a point outside either
observed range has status
\code{extrapolation}. This also applies to a standardized contrast with
positive weight outside the overlap, even if its weighted mean is inside.
Range overlap alone cannot establish adequate local data. Counts and
range endpoints allow for numerical roundoff.

With no invariant rater in common (\code{no_shared_rater}) or only one
person in either group linking the groups via these raters
(\code{single_person_link}), the comparison is withheld. Count each person
once across all invariant raters in \code{LinkedPersons}. For sandwich
inference, \code{single_person_regression} withholds only contrasts
that lose identification when all ratings of a single examinee are
removed. The check uses the joint regression and facet design,
including any rater split, and holds the target weights and constraints
fixed. A unique covariate value alone does not trigger this rule.
The logical \code{single_person} attribute flags such dependence for
otherwise eligible rows under either covariance choice. Model-based
intervals may still be provided. Report their reliance on one person.
A coefficient for a group difference at zero can lose sandwich support
while a difference at another value remains identified. For example,
if only one person in the focal group has \code{X = 0} and all others
have \code{X = 1}, a group-by-X model can still support a difference at
one. Request that comparison directly. Combining the separate reported
standard errors would omit their covariance.
Passing this check cannot guarantee precision with sparse support.

Examine the \code{support}, \code{points}, \code{raters} and \code{basis}
attributes for group ranges, exact counts and weights at the specified
points, unique
person counts by rater, assumed invariance and the refit indicator.
\code{basis} also records the panel and the \code{FamilySize} used in
the critical value (one for pointwise intervals).
With \code{support_radius}, \code{points} also includes the radius and
nearby person counts for each group. The \code{local_raters} attribute
breaks these counts down by rater. A person may have several raters.
A confounded population and facet design can stop at calibration.

Only a split refit adds a \code{refit_manifest} and a \code{sensitivity}
table. For the same ratings, \code{AllShared} uses all shared raters as
invariant and \code{Specified} uses the designated subset.
\code{Difference} is \code{Specified - AllShared}, or missing if either
estimate is withheld. \code{AllSharedStatus} and \code{SpecifiedStatus}
give the respective provision or withholding reasons.
\code{AllSharedSinglePerson} and \code{SpecifiedSinglePerson} flag
dependence on a single examinee under each design. The change is
descriptive. It has no interval or test.
}
\examples{
d <- load_mfrmr_data("example_core")
p <- unique(d[c("Person", "Group")])
# Synthetic pre-scores with the same range but different group means.
p$X <- rep(c(-1.5, -.5, .5, 1.5, -1.5, -.5), length.out = nrow(p))
p$X[p$Group == "B"] <- -p$X[p$Group == "B"]
with(p, table(Group, X))
f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
  method = "MML", rating_min = 1, rating_max = 4,
  population_formula = ~ X * Group, person_data = p)
# Plan a B minus A comparison with common weights 1:2:3.
# Give the out-of-range point at 2 zero weight in the primary estimate.
g <- mfrm_group_contrasts(f, "Group", "X", c(-1, 0, 1, 2), reference = "A",
    standardize = c(1, 2, 3, 0), support_radius = .5,
    primary = "standardized", adjust = "bonferroni")
# Read the planned gap and its interval first. Positive would favor B.
subset(g, Primary,
       select = c(Target, Reference, Focal, Estimate, Lower, Upper, Status))
# At X = 2 the data cannot support the requested comparison.
g[, c("Target", "X", "Estimate", "Status")]
stopifnot(g$Status[g$Target == "same_x" & !is.na(g$X) & g$X == 2] == "extrapolation")
# Check the standardized estimate against the three supported gaps.
# It differs from the gap at zero and the gap with each group's own mix.
gap <- with(subset(g, Target == "same_x" & Status == "provided"),
            weighted.mean(Estimate, c(1, 2, 3)))
stopifnot(abs(gap - g$Estimate[g$Primary]) < 1e-8)
# All six rows count for Bonferroni. Nearby people at X = 2 cannot
# justify extrapolating beyond the largest observed value of 1.5.
attr(g, "basis", exact = TRUE)
attr(g, "single_person", exact = TRUE)
attr(g, "points", exact = TRUE)
attr(g, "raters", exact = TRUE)
# A separate pointwise request with person-clustered standard errors.
request <- list(group = "Group", covariate = "X", at = c(0, 2),
                reference = "A", primary = 0)
summary(f, group_contrasts = request, se_type = "sandwich")$group_contrasts
# Return to the family of six. Compare intervals for identical targets.
request$at <- c(-1, 0, 1, 2)
request$primary <- "standardized"
request$standardize <- c(1, 2, 3, 0)
request$adjust <- "bonferroni"
plot(f, "group_contrasts", group_contrasts = request, se_type = "both")
plot(f, "group_contrasts", group_contrasts = request, view = "support")
}
\seealso{\code{\link{mfrm_contrasts}}, \code{\link{analyze_dff}},
\code{\link{render_mfrm_report}}}
