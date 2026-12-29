\name{mfrm_g_study}
\alias{mfrm_g_study}
\title{Estimate which sources of variation affect rating precision}
\description{
How much do scores vary across people, raters and tasks? Supply a table
with one row per rating occasion and name the score columns and facets.
Inspect \code{variance_components} for sources of variation. Then check
\code{g_study_summary} for relative standing (\code{G}) or absolute
decisions (\code{Phi}) under the observed design.
}
\usage{
mfrm_g_study(
  data, scores = NULL, person = "Person", rater = "Rater", task = "Task",
  method = c("anova", "minque0", "urgenova", "reml"), missing = c("error", "omit"),
  facets = NULL, nesting = NULL, score = NULL, weights = NULL,
  d_study_grid = NULL, truncate_negative = TRUE,
  facet_roles = NULL, fixed_weights = NULL,
  target_g = 0.80, target_phi = 0.80, d_interval = "none", d_level = 0.95)
}
\arguments{
  \item{data}{A \code{data.frame} of observed ratings. Leading and trailing
  whitespace in person and facet IDs is removed with a warning before
  counting levels or averaging fixed facets. Import long numeric IDs as
  character strings. Numeric IDs that can lose precision are rejected.}
  \item{scores}{Character vector naming one or more score columns.}
  \item{person}{Character string naming the person identifier column.}
  \item{rater}{Character string naming the rater column when \code{facets = NULL}.}
  \item{task}{Character string naming the task column when \code{facets = NULL}.}
  \item{method}{Variance-component estimator (\code{"anova"}, \code{"minque0"}, \code{"urgenova"}, or \code{"reml"}). The direct call defaults to \code{"anova"}. Choose the estimator to match the assignment and the population of levels to which the scores should generalize.}
  \item{missing}{Missing-value policy (\code{"error"} or \code{"omit"}).}
  \item{facets}{Character vector of non-person facet column names. Always pass \code{facets = ...} by name: \code{scores} is the second positional argument while \code{facets} is the eighth.}
  \item{facet_roles}{Optional character vector naming each non-person facet
  column exactly once with \code{"random"} or \code{"fixed"}. Use the column
  names in the data, including when \code{facets} has display labels.
  By default all declared facets are random. The person is the object of
  measurement. A fixed facet retains the observed levels in every plan.}
  \item{fixed_weights}{Optional list named by fixed facet column. Each entry
  is a nonnegative numeric vector summing to one, named by all levels
  present in the input rows before omissions. Omitted facets receive equal weights. Weights multiply across
  fixed facets. Use \code{weights} separately for score columns.}
  \item{nesting}{Optional named character vector \code{c(Child = "Parent")} declaring nested facets.}
  \item{score}{Alias for \code{scores} in univariate designs.}
  \item{weights}{Optional composite weights matching \code{scores} (accepted across \code{"anova"}, \code{"minque0"}, \code{"urgenova"}, and \code{"reml"}, and never overriding the selected \code{method}). Weights are used as supplied: \code{c(1, 1)} forms a sum, while \code{c(.5, .5)} forms an average. For multi-score \code{"anova"} or \code{"minque0"}, name every score in the vector or matrix rows (e.g., \code{c(Content = 0.6, Organization = 0.4)}); for \code{"urgenova"} and \code{"reml"}, weights must be nonnegative with positive sum. Composite weights can also be supplied or overridden in \code{\link{mfrm_d_study}}.}
\item{d_interval}{For REML count grids, choose \code{"none"} (point projections),
\code{"mls"} (approximate individual intervals), or \code{"mean_square_region"}
(conservative simultaneous intervals). See \code{\link{mfrm_d_study}} for assumptions.}
\item{d_level}{Confidence level for the D-study intervals, strictly between zero and one.}
  \item{d_study_grid}{Optional candidate D-Study design grid \code{data.frame} (or named list), accepting either singular facet names (\code{Rater}, \code{Criterion}), plural names (\code{Raters}, \code{Tasks}, \code{Criteria}), or \code{n_<facet>} with positive integer counts. Supply counts for random facets only. Nested-facet counts are per parent level.}
  \item{truncate_negative}{For \code{method = "urgenova"}, supply one logical value. The default \code{TRUE} replaces negative estimates by zero for projections. Use \code{FALSE} to retain them. ANOVA and MINQUE(0) always use raw estimates and reject explicit \code{TRUE}. Omit this argument for REML, which constrains variances during estimation. Check the raw estimates before reporting.}
  \item{target_g}{Planning target for relative standing under common
    scoring conditions (\eqn{G}). Supply one number from 0 to 1, inclusive.}
  \item{target_phi}{Planning target for absolute decisions against a
    fixed standard (\eqn{\Phi}{Phi}). Supply one number from 0 to 1,
    inclusive. Both targets default to \code{0.80}.}
}
\value{
An \code{mfrm_gtheory} object for every estimator, with \code{method_code},
\code{design}, score covariance matrices in \code{components}, composite
\code{variance_components}, \code{g_study_summary}, and a \code{d_study} table.
The \code{package_version} records the version that estimated the variance
components. Inspect \code{summary(x)$g_study_provenance} for the version and
estimator. Earlier objects can have an unknown version.
The named vector \code{targets} stores the \code{G} and \code{Phi}
targets. The \code{recommended_for_g} and \code{recommended_for_phi}
tables select a plan separately for each target. Among eligible rows,
each selects the fewest ratings per person, breaking ties in favour of
the higher coefficient. An empty selection means no available projection
reached the target. With ANOVA or MINQUE(0) and multiple composites,
the recommendations use the first composite. Inspect other scores
separately in \code{d_study}. See \code{\link{mfrm_d_study}} for the
target columns and the fixed \code{0.80} comparisons.
For ANOVA and MINQUE(0), \code{g_study_summary} describes the first
composite at the observed replication counts. \code{univariate} has one
row per score at those counts. Changing the first candidate in
\code{d_study_grid} leaves both summaries unchanged. ANOVA requires a
complete, balanced design. For incomplete or unequal MINQUE(0) designs,
observed G and Phi are unavailable. Inspect \code{GStatus} and
\code{PhiStatus}. Supply a grid to project a future balanced design.
The number of different raters in the pool need not equal the number
assigned to each person.
Use \code{summary(g)$component_diagnostics} to inspect covariance definiteness.
For Henderson, \code{vc_vcov} describes the supplied composite. For \code{"reml"},
\code{logLik()}, \code{AIC()}, \code{BIC()}, \code{nobs()}, \code{coef()},
\code{glance()}, and \code{as.data.frame()} extract model diagnostics and
estimates. Inspect the \code{status} attribute of \code{confint(g)}
for the interval method and availability. For ANOVA/MINQUE,
\code{vcov(g, score = ..., assumption = "normal")} selects score or composite
sampling uncertainty. Balanced ANOVA supports \code{confint(g, method = "mls",
assumption = "normal")}; this interval construction is not applied to unbalanced
Henderson estimates. \code{tidy(g)} reports covariance entries for ANOVA/MINQUE;
Henderson's composite table additionally includes interval status.

}
\details{
Use a univariate study for one observed score and a multivariate study for
related scores recorded together. Decide which facets would be resampled
in another assessment before choosing an estimator. The available methods
include ANOVA, MINQUE(0), Henderson Method 1 (\code{"urgenova"}) and
sparse-matrix restricted maximum likelihood (\code{"reml"}).

\subsection{Choosing a planning target}{
For ranking, a score shift shared equally by all people cancels in a
difference. For an absolute decision, the same shift can move scores
across a cutoff. Choose and justify each target for the intended use.
The default of \code{0.80} is illustrative. Meeting a target in a point
projection gives no guarantee of future precision or correct classification.
The \code{SelectionRule} in each recommendation minimizes rating rows
per person among qualifying point projections. It cannot check your
staffing budget or which criteria your assessment requires. Restrict
the grid to feasible designs before choosing a plan. Confirm the chosen
plan on an independent pilot.
\code{FacetSampling} lists the random facets and the number of levels of
each fixed facet. See \code{design$fixed_weights} for their weights.
Sampling four criteria and requiring the same four criteria define
different scores, even when both require four rows per rater.
If REML convergence cannot be established, the component estimates remain
available for diagnosis but G, Phi and recommendations are withheld.
For interval evidence inspect \code{GDecision} and \code{PhiDecision}
after requesting \code{d_interval}. A qualifying point can still have
an interval spanning the target.
Changing a target leaves variance components and projected coefficients
unchanged. To compare against another reference in one figure, pass
\code{target_g} or \code{target_phi} to \code{plot()}.
See \code{\link{plot.mfrm_fit}} for display options and
\code{\link{step_mfrm_gtheory}} for workflow recommendations.
}
\subsection{Which ratings should a score generalize to?}{
A G-study decomposes variation in observed scores. For a single rubric,
components are in squared score units. A person component reflects
stable differences under the chosen design. A person-by-rater component
reflects how much the ordering can vary with the sampled raters. With
one observation per cell the highest interaction and residual error
are combined. A large component alone cannot identify a faulty rater.

Declare raters random if future panels will sample raters from the same
population. A fixed criterion set defines a score for that rubric and
those weights. Stable person differences across its weighted average
contribute to universe variance. Changing roles changes the universe
of generalization.
Refit from the original rows to change roles or fixed weights. These
choices leave Rasch calibration and anchors unchanged.

For all-random designs, ANOVA and MINQUE(0) allow one or two non-person
facets. Henderson and REML allow up to four, including nested designs.
Check that the assignment separates the requested components. Record
the roles, nesting, weights, omissions, estimator and any truncation.
Use \code{\link{mfrm_d_study}} to compare future assignments.
}
\subsection{Combining fixed and random facets}{
When a facet is fixed, the moment estimators (\code{"anova"},
\code{"minque0"} and \code{"urgenova"}) require one complete row per
person and combination of levels, without nesting or replication.
\code{missing = "omit"} does not relax this requirement. Keep at least
one random facet. Each score is averaged over the fixed levels within
each person-by-random-facet cell before fitting. The resulting
\code{data} and \code{n_obs} refer to weighted cells. The design stores
\code{facet_roles}, \code{fixed_weights} and \code{source_rows}.
For separate covariance matrices across criteria on a common design,
supply criteria as score columns and specify composite \code{weights}.

For incomplete, nested or replicated designs with fixed facets,
\code{"reml"} models fixed main effects and fixed-by-random variance
components on the original rows and applies the level weights afterwards.
If any person lacks a positive-weight combination of fixed levels, observed
G and Phi are unavailable. Inspect \code{GStatus} and \code{PhiStatus}.
The variance components and projections for a complete future plan may
still be available. Reweighting the remaining levels changes the score.
Changing the fixed facets to random would change the research question.

With \code{missing = "omit"}, REML defines the fixed levels from the
input rows before excluding incomplete ratings. Unused factor labels do
not count. If no complete rating remains at a positive-weight fixed level,
the study raises \code{"mfrm_gstudy_unavailable"}. Restore the ratings
or explicitly select a different set of levels and refit. An entirely
omitted level with a preassigned zero weight remains in the count-grid
workload when the retained design still identifies the model. Each
fixed facet needs at least two retained levels. Check the planned rubric
separately for levels absent from every input row.
}

\subsection{Sparse REML estimation}{
\code{method = "reml"} fits a sparse-Cholesky profiled REML linear mixed model
(using \code{Matrix}), supporting crossed and acyclic nested designs (up to
four non-person facets), within-cell replicates and unequal counts.
Inference depends on the linear mixed model and an ignorable observation
process. Examine why marks are missing. Omitting ratings selectively
because of their unobserved values can bias estimates.

Before fitting, REML checks whether the covariance patterns of all
components, including residual error, are linearly independent after
removing fixed effects on the retained rows. This check applies to single
scores and composites. With one rating per person, for example, person
variance and residual variance enter the covariance only through their
sum. The data cannot show how much error a second rater would remove.
An unidentified design raises \code{"mfrm_gstudy_unavailable"} before
estimating components or projecting G and Phi. In \code{\link{mfrm_analysis}},
the measurement fit remains available and \code{gtheory_reason} explains
the omission. For older saved results, D-study projections recheck the
stored design. Refit from the ratings if the design is missing.

Unequal counts or a fitted variance of zero alone do not imply a loss
of identification. Passing the design check does not ensure precise
estimates, especially when few people receive multiple ratings.
Variance estimates are nonnegative. Multivariate component matrices
estimated via polarization are projected to positive semidefinite form
when needed. The check uses correlations among scores with positive
variance. A score with zero variance has zero covariance with every
other score. Check \code{PSDProjected} for each component in
\code{summary(g)$component_diagnostics}.

For REML and Henderson, supply one composite at a time as a vector
or a one-column matrix with one row name per score. Names determine
the score order. An unnamed vector follows \code{scores}. The fitted
variance components describe that composite, while \code{components}
stores matrices in the original score units. For another REML composite,
see the projection limits in \code{\link{mfrm_d_study}}.

With data, design and likelihood available, \code{confint()} profiles
the REML likelihood for the selected composite's variance components
using a one-degree-of-freedom chi-square reference. A lower bound at
zero can occur even with a positive estimate. Check
\code{"reml_profile_boundary"} and \code{"unavailable_profile_lower"} or \code{"unavailable_profile_upper"}
when an endpoint cannot be located.
The reference is approximate, especially near zero. It provides no
guarantee of one-sided or finite-sample coverage. When profiling inputs
are missing, finite estimates and SEs can yield
\code{"approximate_truncated_wald"} intervals. The G interval uses a logit delta
approximation. A fit that did not converge supplies no intervals.
}

\subsection{Uncertainty about absolute scores with REML}{
Use \code{ci <- confint(g, component = "coefficients")} and read the
\code{"Phi"} row. Its interval concerns the dependability of the mean
over the observed number of ratings. It is not an interval for one
person's score. A high estimate with a wide interval gives little
assurance that the same plan will meet an absolute target with new tasks.

The default \code{phi_method = "auto"} uses modified large-sample (MLS)
test inversion for complete crossings with one or two random facets
besides persons and equal replication in every cell. The calculation
averages replicates and applies the specified fixed-facet and score
weights. It needs the retained ratings. Under independent normal random
effects, the resulting mean squares have separate chi-square sampling
distributions. The procedure uses the degrees of freedom of each source,
including sources whose REML variance estimate is zero. For a proposed
value h, it tests whether universe variance minus h times total variance
is zero, using signed mean-square limits (Ting et al., 1990,
\doi{10.1080/00949659008811240}). The reported limits span the accepted
values in [0,1]. These approximate limits need not be centred on the
constrained REML estimate. That estimate is unchanged.

Inspect \code{attr(ci, "status")} and \code{attr(ci, "caution")}.
\code{"phi_mls"} denotes MLS and \code{"phi_mls_enclosure"} includes
regions with undefined MLS widths conservatively. Nonpositive mean
squares, an empty set or unresolved limits give \code{"unavailable_phi_mls"}
and missing limits. No narrower approximation replaces a failed inversion.

For unbalanced or nested designs, more than two random facets, unavailable
source data or very low confidence levels where a chi-square limit crosses
its degrees of freedom, automatic selection retains the logit delta
approximation (\code{"reml_logit_delta"}). Request \code{phi_method = "mls"}
to require an eligible design and confidence level. Use
\code{phi_method = "logit_delta"} to reproduce the previous approximation.
The delta method treats fitted zero components as fixed and needs
the covariance of the remaining contributing components. With few
sampled levels it can give a misleadingly high lower bound. Two random
tasks provide only one contrast for estimating task variation. More
ratings on these same tasks do not supply additional task contrasts.
Neither method guarantees nominal coverage.
}

\subsection{Henderson Method 1 (urGENOVA) estimation}{
Henderson Method 1 solves the expected mean-product equations for the declared
crossed or nested random-effects design. A rank-deficient coefficient matrix is
rejected: the data cannot distinguish the requested variance components.
For \code{urgenova}, unidentified components and too few complete observations
signal an error of class \code{"mfrm_gstudy_unavailable"}.
Negative raw estimates are retained in \code{RawEstimate}; \code{truncate_negative}
controls their use in projected point estimates with \code{urgenova}.
Check \code{summary(g)$variance_policy} or the same field in a workflow summary
for \code{raw}, \code{negative_to_zero}, \code{nonnegative_reml}, or \code{unknown}
when earlier records lack this information.
For \code{urgenova}, zero total variance or negative universe/projected error
variance gives an unavailable G/Phi (\code{NA}), with the reason in
\code{GStatus}/\code{PhiStatus}; see \code{\link{mfrm_d_study}}.
When within-cell replicates or unequal allocations are present,
\code{g_study_summary} and \code{univariate} weight each non-person variance
component by the mean across persons of \eqn{\sum_c (n_{p,j,c}/N_p)^2}, where
\eqn{n_{p,j,c}} is the number of person \eqn{p}'s \eqn{N_p} observed ratings
sharing level \eqn{c} of component \eqn{j} (and \eqn{1/N_p} for the independent
within-cell replicate residual), corresponding to each person's equal-weight
average of all observed ratings; \code{d_study} evaluates future balanced
candidate designs with one rating per planned cell
(\code{TotalRatingsPerPerson = prod(facets)}). Reloading saved Henderson
results refreshes these observed multipliers from stored \code{data}, or
marks observed \code{G}/\code{Phi} and their intervals unavailable if \code{data}
was removed.
}

\subsection{Sampling covariance and confidence intervals}{
The \code{urgenova} sampling covariance uses the Gaussian quadratic-form identity
\eqn{\operatorname{Cov}(y'Ay,y'By)=2\operatorname{tr}(AVBV)} with the actual
assignment pattern, including imbalance and replication. The working covariance
\eqn{V} substitutes nonnegative component estimates (negative raw estimates are
zeroed for this calculation). This is a plug-in covariance, not an exact
finite-sample distribution or a model-free uncertainty estimate.
\code{confint()} uses Satterthwaite chi-square approximations for positive
components and logit delta intervals for G/Phi (matching \code{truncate_negative}:
clamped components have zero derivative when \code{TRUE}, while all finite
components contribute when \code{FALSE}); boundary coefficients may have
unavailable intervals (\code{NA}). The approximation is particularly limited
near zero components and in sparse designs. As a conservative reporting guard,
positive components with Satterthwaite degrees of freedom below 1 have both
endpoints set to \code{NA}. This cutoff is not a coverage guarantee for other
components. The named \code{status} attribute of the interval matrix records
\code{unstable_satterthwaite_df}, the approximation used, or numerical
unavailability. \code{tidy(gt)} and workflow reports carry these statuses and
95\% component intervals. MLS intervals for the balanced ANOVA representation
use different mean-product information and are not substituted for this
unbalanced Henderson approximation.
}
}
\seealso{
\code{\link{mfrm_d_study}} for projections under new assignments,
\code{\link{mfrm_plan_comparison}} for precision with named raters,
\code{\link{step_mfrm_gtheory}} for a workflow.
}
\examples{
ratings <- load_mfrmr_data("example_core")
gt <- mfrm_g_study(ratings, scores = "Score", person = "Person",
                   facets = c("Rater", "Criterion"), method = "urgenova",
                   target_g = .80, target_phi = .75)
# The G-study can have a different origin from a saved Rasch calibration.
summary(gt)$g_study_provenance
# Separate sampling noise from evidence for a zero component.
# Rater by Criterion has a negative raw estimate here.
gt$variance_components[c("Component", "RawEstimate", "Estimate", "Truncated")]
# Both facets are random here. Check the status of each coefficient.
gt$g_study_summary[c("G", "GStatus", "Phi", "PhiStatus")]
# These point screens allow the number of sampled criteria to change.
cols <- c("FacetSampling", "Rater", "Criterion", "TotalRatingsPerPerson")
gt$recommended_for_g[c(cols, "TargetG", "G", "SelectionRule")]
gt$recommended_for_phi[c(cols, "TargetPhi", "Phi", "SelectionRule")]
# The four-rater Phi candidate samples only two criteria per rater.
# Reject that design if all four named criteria are mandatory.
candidate <- mfrm_d_study(gt)
head(candidate[c(cols, "G", "Phi")])
# Preview a stricter absolute target without changing the saved one.
p <- plot(gt, type = "dstudy", view = "Phi", target_phi = .80, palette = "viridis")
p
stopifnot(all(p$data$Target == .80), gt$targets[["Phi"]] == .75)

# Keep these four criteria in every assessment and sample new raters.
rubric <- mfrm_g_study(ratings, score = "Score", method = "anova",
  facets = c("Rater", "Criterion"),
  d_study_grid = data.frame(Rater = 1:3), target_phi = .75,
  facet_roles = c(Rater = "random", Criterion = "fixed"),
  fixed_weights = list(Criterion = c(Content = .4, Organization = .3,
                                    Language = .2, Accuracy = .1)))
# Four raters contributed to the observed score. The plans use fewer.
stopifnot(rubric$univariate$Rater == 4, max(rubric$d_study$Rater) == 3)
rubric$g_study_summary[c("G", "Phi")]
# Additional raters average out rater-related error for this fixed rubric.
# The universe of generalization and estimator both differ from gt.
future <- mfrm_d_study(rubric, data.frame(Rater = 1:3))
rubric$design$fixed_weights
rows <- future$coefficients
rows$WithinEightRows <- rows$TotalRatingsPerPerson <= 8
rows[c("FacetSampling", "Rater", "TotalRatingsPerPerson", "WithinEightRows",
       "TargetPhi", "Phi", "MeetsTargetPhi", "AbsoluteSEM")]
# Two raters fit the budget and reach .75 by point estimate only.
# Check uncertainty and validate this plan in a separate pilot.
stopifnot(identical(as.numeric(rows$Rater[rows$WithinEightRows & rows$MeetsTargetPhi]), 2))
# Each scenario is a row of the supplied grid, with the same fixed rubric.
plot(future, view = "split", palette = "viridis")

# How uncertain is dependability when only two tasks were sampled?
panel <- load_mfrmr_data("example_gtheory_crossed")
panel <- panel[panel$Task \%in\% unique(panel$Task)[1:2], ]
two <- mfrm_g_study(panel, scores = c("Content", "Organization"),
                    facets = c("Rater", "Task"), method = "reml")
limits <- confint(two, component = "coefficients")
limits["Phi", ]
attr(limits, "status")["Phi"]
attr(limits, "caution")
}
