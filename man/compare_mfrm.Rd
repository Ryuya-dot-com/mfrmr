\name{compare_mfrm}
\alias{compare_mfrm}
\title{Compare Many-Facet Models via Information Criteria and Affine-Subspace LRT}
\description{
Compares two or more fitted Many-Facet models by log-likelihood, \code{AIC}, \code{BIC}, and (when \code{nested = TRUE} or called via \code{anova()}) formal likelihood-ratio tests after algebraically verifying affine parameter-subspace nesting across facet locations, step constraints, and GPCM log-slopes. Individual \code{AIC} and \code{BIC} values are always retained, whereas \code{DeltaAIC} and \code{DeltaBIC} are reported only when all compared models share the same unpenalized \code{MML} or \code{CML} likelihood, identical retained observations and weights, compatible integration settings, and numerically eligible converged calibrations.
}
\details{
For RSM and PCM MML, the nesting test includes containment of person-level
mean designs and any restriction on the log SD. With centered facets, a
specified zero mean and positive SD impose two restrictions relative to a
free common mean and SD. An estimated mean with the same fixed SD imposes
one. Automatic quadrature with the same starting order can converge at
different final orders. Both fits must meet the numerical readiness checks.
}
\usage{
compare_mfrm(
  ..., labels = NULL, warn_constraints = TRUE, nested = FALSE)
}
\arguments{
  \item{...}{Two or more fitted model objects from \code{\link{fit_mfrm}}.}
  \item{labels}{Optional character vector of model labels.}
  \item{warn_constraints}{Logical; whether to warn when compared models lack comparable likelihoods (for example differing in estimation method, retained observations, weights, integration settings, or numerical readiness) or when \code{nested = TRUE} finds non-nested parameter subspaces.}
  \item{nested}{Logical; if \code{TRUE}, verifies affine subspace containment via SVD and computes sequential chi-square likelihood-ratio tests for nested \code{MML} or \code{CML} models.}
}
\value{
An S3 object of class \code{"mfrm_comparison"} containing \code{table} (\code{Model}, \code{Family}, \code{Method}, \code{N}, \code{FreeParams}, \code{LogLik}, \code{AIC}, \code{BIC}, \code{DeltaAIC}, \code{DeltaBIC}), \code{lrt} (sequential LRT table when \code{nested = TRUE} and models are verified nested), and \code{comparison_basis}. The table also names the BIC sample size (\code{BIC_N}) and unit (\code{BICUnit}). The summary and formatted comparison omit the IC columns when methods differ.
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
}
