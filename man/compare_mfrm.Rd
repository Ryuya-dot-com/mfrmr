\name{compare_mfrm}
\alias{compare_mfrm}
\title{Compare Many-Facet Models, Person Scores and Facet Contrasts}
\description{
For an additive and a testlet MML model, also reports the sensitivity of
person scores, classifications and facet contrasts to shared block effects.
For ordinary fits, compares two or more fitted Many-Facet models by log-likelihood, \code{AIC}, \code{BIC}, and (when \code{nested = TRUE} or called via \code{anova()}) formal likelihood-ratio tests after algebraically verifying affine parameter-subspace nesting across facet locations, step constraints, and GPCM log-slopes. Individual \code{AIC} and \code{BIC} values are always retained, whereas \code{DeltaAIC} and \code{DeltaBIC} are reported only when all compared models share the same unpenalized \code{MML} or \code{CML} likelihood, identical retained observations and weights, compatible integration settings, and numerically eligible converged calibrations.
}
\details{
For RSM and PCM MML, the nesting test includes containment of person-level
mean designs and any restriction on the log SD. With centered facets, a
specified zero mean and positive SD impose two restrictions relative to a
free common mean and SD. An estimated mean with the same fixed SD imposes
one. Automatic quadrature with the same starting order can converge at
different final orders. Both fits must meet the numerical readiness checks.

For an additive and a testlet fit in either order, use the same unpenalized
RSM, PCM, or GPCM (with geometric-mean-one slopes), step structure, facet
directions (\code{positive_facets}), centering, anchors, \code{group_anchors},
and population constraints (common mean and variance, no covariates or
interactions). The retained rating rows, block identifiers, weights and
category bounds must match. Row order
can differ. Check quadrature stability for each model. Use \code{anova()}
for a wider range of likelihood comparisons. An ordinary chi-square test
for adding a variance at the zero boundary is unavailable.

Changes are the second estimate minus the first on the logit scale.
Both models use person EAPs even when the additive fit reports WLE as its
primary estimate. The SDs are posterior standard deviations conditional on
each calibration. Apply each cut to the unrounded EAP. Equality belongs to
the higher category. Crossing several cuts counts once per person in the
overall summary and once at each crossed cut. If a fit requires review or
a score is missing, the person is unavailable for this comparison.

The two models use the same ratings. Each interval describes a contrast
within one model and includes the covariance of its facet levels. No SE
or test is computed for the difference between fits. Crossing a cut
shows sensitivity to model choice and cannot establish which classification
is correct.
}
\usage{
compare_mfrm(
  ..., labels = NULL, warn_constraints = TRUE, nested = FALSE,
  cut_scores = NULL, facet_contrasts = NULL, contrast_facet = "Rater",
  tolerance = NULL, se_type = c("model", "sandwich"), level = 0.95,
  conf.level = NULL)
}
\arguments{
  \item{...}{Two or more fitted models from \code{\link{fit_mfrm}}, or a pair
  consisting of one additive MML fit and one \code{\link{fit_mfrm_testlet}} fit.}
  \item{labels}{Optional character vector of model labels.}
  \item{warn_constraints}{Logical; whether to warn when compared models lack comparable likelihoods (for example differing in estimation method, retained observations, weights, integration settings, or numerical readiness) or when \code{nested = TRUE} finds non-nested parameter subspaces.}
  \item{cut_scores}{For an additive and testlet pair only, optional strictly
  increasing finite cut scores in logits. Names can identify the cuts.}
  \item{facet_contrasts}{For the same pair, a named list of zero-sum
  weight vectors as in \code{\link{mfrm_contrasts}}. The remaining
  contrast options apply only when this list is supplied.}
  \item{contrast_facet}{Base facet for the requested contrasts.}
  \item{tolerance}{Optional symmetric half-width or two limits for reviewing
  each contrast interval. An interval inside the band gives \code{equivalent},
  one entirely outside gives \code{review}, and overlap gives \code{hold}.
  Check availability separately via the status columns.}
  \item{se_type}{Model or person-clustered sandwich SEs for contrasts.}
  \item{level}{Confidence level for pointwise contrast intervals (default \code{0.95}).}
  \item{conf.level}{Deprecated alias for \code{level}.}
  \item{nested}{For ordinary fits only. Logical; if \code{TRUE}, verifies affine subspace containment via SVD and computes sequential chi-square likelihood-ratio tests for nested \code{MML} or \code{CML} models.}
}
\value{
An S3 object of class \code{"mfrm_comparison"} containing \code{table} (\code{Model}, \code{Family}, \code{Method}, \code{N}, \code{FreeParams}, \code{LogLik}, \code{AIC}, \code{BIC}, \code{DeltaAIC}, \code{DeltaBIC}), \code{lrt} (sequential LRT table when \code{nested = TRUE} and models are verified nested), and \code{comparison_basis}. The table also names the BIC sample size (\code{BIC_N}) and unit (\code{BICUnit}). The summary and formatted comparison omit the IC columns when methods differ.

For a testlet comparison, \code{persons} matches EAPs and posterior SDs by
person ID, \code{facets} matches estimates by facet and level, and
\code{score_summary} counts comparable and unavailable persons. With cuts,
\code{classification} counts upward and downward crossings per cut, and
\code{persons} includes categories numbered from 1. With contrasts,
\code{contrasts} pairs the point estimates, SEs, intervals, and statuses.
With a tolerance, \code{DecisionChanged} is missing unless both intervals
were provided. The printed summary omits individual records.

\code{block_design} and \code{variance_intervals} describe the testlet
fit in either argument order. These are the same tables as in its summary.
When contrasts are requested, \code{se_type} and \code{level} also
apply to these variance intervals. A missing block variance interval
does not by itself rule out a facet contrast. Check each status.
}
\seealso{
\code{\link{fit_mfrm}}, \code{\link{mfrmr-s3-methods}}
}
\examples{
ratings <- load_mfrmr_data("example_core")
fit_rsm <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score", model = "RSM")
fit_pcm <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                    model = "PCM", step_facet = "Criterion")

cmp <- compare_mfrm(fit_rsm, fit_pcm, labels = c("RSM", "PCM"), nested = TRUE)
cmp$table
cmp$lrt

# Illustrative cut and tolerance. Specify these from local scoring policy.
# Use the fit from the fit_mfrm_testlet() example on these same ratings.
block <- readRDS(system.file("examples", "core-testlet.rds",
                             package = "mfrmr", mustWork = TRUE))
sensitivity <- compare_mfrm(fit_rsm, block, cut_scores = c(pass = 0),
    facet_contrasts = list(pair = c(R01 = 1, R02 = -1)), tolerance = .30)
sensitivity$classification
sensitivity$variance_intervals
sensitivity$contrasts
}
