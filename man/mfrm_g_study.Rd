\name{mfrm_g_study}
\alias{mfrm_g_study}
\title{Estimate Univariate and Multivariate Generalizability Study Variance Components}
\description{
Estimates variance and covariance components for balanced or unbalanced crossed and nested rating designs using sparse-matrix REML (\code{method = "reml"}), Henderson Method 1 (\code{method = "urgenova"}), ANOVA, or \code{MINQUE(0)}.
}
\usage{
mfrm_g_study(
  data, scores = NULL, person = "Person", rater = "Rater", task = "Task",
  method = c("anova", "minque0", "urgenova", "reml"), missing = c("error", "omit"),
  facets = NULL, nesting = NULL, score = NULL, weights = NULL,
  d_study_grid = NULL, truncate_negative = TRUE,
  facet_roles = NULL, fixed_weights = NULL)
}
\arguments{
  \item{data}{A \code{data.frame} of observed ratings.}
  \item{scores}{Character vector naming one or more score columns.}
  \item{person}{Character string naming the person identifier column.}
  \item{rater}{Character string naming the rater column when \code{facets = NULL}.}
  \item{task}{Character string naming the task column when \code{facets = NULL}.}
  \item{method}{Variance-component estimator (\code{"anova"}, \code{"minque0"}, \code{"urgenova"}, or \code{"reml"}). Use \code{"reml"} for MAR-consistent estimation under missingness/unbalance, boundary-zero profile-likelihood confidence intervals, positive-semidefinite multivariate covariance components, and fixed facets with incomplete, unbalanced, nested, or replicated designs.}
  \item{missing}{Missing-value policy (\code{"error"} or \code{"omit"}).}
  \item{facets}{Character vector of non-person facet column names. Always pass \code{facets = ...} by name: \code{scores} is the second positional argument while \code{facets} is the eighth.}
  \item{facet_roles}{Optional character vector naming each non-person facet
  column exactly once with \code{"random"} or \code{"fixed"}. Use the column
  names in the data, including when \code{facets} has display labels.
  By default all declared facets are random. The person is the object of
  measurement. A fixed facet retains the observed levels in every plan.}
  \item{fixed_weights}{Optional list named by fixed facet column. Each entry
  is a nonnegative numeric vector summing to one, named by all observed
  levels. Omitted facets receive equal weights. Weights multiply across
  fixed facets. Use \code{weights} separately for score columns.}
  \item{nesting}{Optional named character vector \code{c(Child = "Parent")} declaring nested facets.}
  \item{score}{Alias for \code{scores} in univariate designs.}
  \item{weights}{Optional composite weights matching \code{scores} (accepted across \code{"anova"}, \code{"minque0"}, \code{"urgenova"}, and \code{"reml"}, and never overriding the selected \code{method}). Weights are used as supplied: \code{c(1, 1)} forms a sum, while \code{c(.5, .5)} forms an average. For multi-score \code{"anova"} or \code{"minque0"}, name every score in the vector or matrix rows (e.g., \code{c(Content = 0.6, Organization = 0.4)}); for \code{"urgenova"} and \code{"reml"}, weights must be nonnegative with positive sum. Composite weights can also be supplied or overridden in \code{\link{mfrm_d_study}}.}
  \item{d_study_grid}{Optional candidate D-Study design grid \code{data.frame} (or named list), accepting either singular facet names (\code{Rater}, \code{Criterion}), plural names (\code{Raters}, \code{Tasks}, \code{Criteria}), or \code{n_<facet>} with positive integer counts. Supply counts for random facets only. Nested-facet counts are per parent level.}
  \item{truncate_negative}{Logical; whether to clamp negative variance estimates at zero.}
}
\value{
An \code{mfrm_gtheory} object for every estimator, with \code{method_code},
\code{design}, raw score covariance matrices in \code{components}, composite
\code{variance_components}, \code{g_study_summary}, and a \code{d_study} table.
Method-specific numerical ingredients and unavailable summaries are recorded
explicitly. Incomplete ANOVA/MINQUE designs require a future \code{design_grid};
observed pool sizes are not silently interpreted as planned replication.
Use \code{summary(g)$component_diagnostics} to inspect covariance definiteness.
For Henderson, \code{vc_vcov} describes the supplied composite. For \code{"reml"},
\code{logLik()}, \code{AIC()}, \code{BIC()}, \code{nobs()}, \code{coef()},
\code{glance()}, and \code{as.data.frame()} extract model diagnostics and
fixed/random estimates, and \code{confint()} computes exact profile-likelihood
intervals (including \code{"reml_profile_boundary"} at zero). For ANOVA/MINQUE,
\code{vcov(g, score = ..., assumption = "normal")} selects score or composite
sampling uncertainty. Balanced ANOVA supports \code{confint(g, method = "mls",
assumption = "normal")}; this interval construction is not applied to unbalanced
Henderson estimates. \code{tidy(g)} reports covariance entries for ANOVA/MINQUE;
Henderson's composite table additionally includes interval status.

}
\details{
\subsection{Fixed and random facets}{
For moment-based estimators (\code{"anova"}, \code{"minque0"}, and
\code{"urgenova"}), supply a complete crossed table with one row per person
and combination of all observed facet levels (missing identifiers, missing
scores, repeated cells, and nesting are unsupported even with
\code{missing = "omit"}). When ratings are missing, unbalanced, duplicated, or
nested, use \code{method = "reml"} (see the next two subsections). In all
estimators, at least one random facet must remain; with all facets fixed and
no replicate observations, independent repeat error cannot be identified.

Each score is averaged over the specified fixed levels within each
person-by-random-facet cell before fitting the selected estimator.
This preserves covariance contributions to the weighted score. For
example, with common fixed tasks, a person's stable pattern across those
tasks contributes to universe score variance. Rater-by-task variation
still contributes to error when drawing new raters. The analysis does
not estimate separate fixed-level effects or their covariance matrices.
For separate covariance matrices, supply the levels as score columns
and use \code{weights}. ANOVA and MINQUE(0) allow one or two remaining
random facets. Henderson allows up to four.

For mixed roles, \code{design$facet_roles}, \code{design$fixed_weights}
and \code{design$source_rows} retain the specification and original row
count. \code{data} and \code{n_obs} refer to weighted cells. The D-study
varies only the random counts and reports the number of original rows
per person, including all fixed levels. Refit from the original rows to
change the roles or level weights. These choices concern observed scores
and do not change the Rasch calibration or set anchors.
}

\subsection{Fixed-facet design requirements and alternatives}{
Declaring any facet as \code{"fixed"} with \code{method = "anova"},
\code{"minque0"}, or \code{"urgenova"} requires a complete crossed design with
no missing values, no nesting, and exactly one row per cell (even when
\code{missing = "omit"}). When ratings are missing, unbalanced, duplicated, or
nested, use \code{method = "reml"} (which models fixed-facet main effects and
fixed-by-random variance components directly inside a sparse linear mixed model
and applies \code{fixed_weights} post hoc). Alternatively, filter or aggregate
to a complete crossed subset, drop \code{facet_roles} to run all-random
Henderson Method 1, or use \code{\link{fit_mfrm}} and
\code{\link{fair_average_table}} for fixed-facet adjustment on incomplete
ratings.
}

\subsection{Sparse REML estimation}{
\code{method = "reml"} fits a sparse-Cholesky profiled REML linear mixed model
(using \code{Matrix}), supporting crossed and acyclic nested designs (up to
four non-person facets), within-cell replicates, missing/unbalanced cells (MAR
consistent), and mixed fixed/random \code{facet_roles} with post hoc
\code{fixed_weights}. Variance estimates are guaranteed nonnegative;
multivariate component matrices are estimated via polarization and projected to
the nearest positive-semidefinite covariance matrix when needed
(\code{PSDProjected} in \code{summary(g)$component_diagnostics}).
\code{confint()} computes exact REML profile-likelihood intervals for each
variance component (including valid one-sided \code{[0, U]} intervals at
boundary-zero estimates, status \code{"reml_profile_boundary"}) and logit-delta
intervals for observed \code{G} and \code{Phi}.
}

\subsection{Henderson Method 1 (urGENOVA) estimation}{
Henderson Method 1 solves the expected mean-product equations for the declared
crossed or nested random-effects design. A rank-deficient coefficient matrix is
rejected: the data cannot distinguish the requested variance components.
For \code{urgenova}, unidentified components and too few complete observations
signal an error of class \code{"mfrm_gstudy_unavailable"}.
Negative raw estimates are retained in \code{RawEstimate}; \code{truncate_negative}
controls their use in projected point estimates.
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
\examples{
ratings <- load_mfrmr_data("example_core")
gt <- mfrm_g_study(ratings, scores = "Score", person = "Person",
                   facets = c("Rater", "Criterion"), method = "urgenova")
mfrm_d_study(gt)

# Keep these four criteria in every assessment and sample new raters.
rubric <- mfrm_g_study(ratings, score = "Score", facets = c("Rater", "Criterion"),
  facet_roles = c(Rater = "random", Criterion = "fixed"),
  fixed_weights = list(Criterion = c(Content = .4, Organization = .3,
                                    Language = .2, Accuracy = .1)))
summary(mfrm_d_study(rubric, data.frame(Rater = 1:3)))
}
