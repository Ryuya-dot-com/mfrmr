\name{convert_mfrm_metric}
\alias{convert_mfrm_metric}
\alias{print.mfrm_metric_conversion}
\title{Report a Calibration on the Normal (Scaled-Logistic) Metric}
\description{
\code{\link{fit_mfrm}} estimates adjacent-category logits with scaling constant
\eqn{D = 1} (the logistic, or L, metric). Equation (9) in Uto and Ueno (2020)
uses this convention. The Stan program in their Appendix multiplies
the predictor by \eqn{D = 1.7} (the normal, or N, metric). \code{convert_mfrm_metric()} rewrites
the fitted parameters so that the same category probabilities arise from the
scaled logit. It is a reparameterization: the likelihood, fitted
probabilities, fit statistics, Fair(M) and readiness are unchanged.
}
\usage{
convert_mfrm_metric(fit, constant = 1.7, preserve = c("ability", "slopes"))

\method{print}{mfrm_metric_conversion}(x, ...)
}
\arguments{
  \item{fit}{A fitted object returned by \code{\link{fit_mfrm}}.}
  \item{constant}{The scaling constant \eqn{D}, for example \code{1.7} or
    \code{1.702}.}
  \item{preserve}{What to keep fixed. \code{"ability"} keeps abilities (and,
    with full-predictor slopes, locations and steps) on the fitted scale and
    divides one slope family by \eqn{D}: the non-reference family when two
    facets carry slopes, so the reference geometric mean of one is kept.
    \code{"slopes"} keeps the slope normalization and divides abilities,
    locations, steps, population mean coefficients and SD by \eqn{D}. RSM and
    PCM require \code{"slopes"} because their slopes are fixed at one.}
  \item{x}{A \code{mfrm_metric_conversion} object.}
  \item{...}{Unused.}
}
\details{
With full-predictor slopes the converted model is
\eqn{D \alpha^* (\theta^* - \beta^* - \tau^*_k)}; with ability-only slopes it is
\eqn{D (\alpha^* \theta^* - \beta^* - \tau^*_k)}. Under \code{"ability"} with
ability-only slopes, locations and steps are also divided by \eqn{D}.
Standard errors are rescaled with their estimates. Comparing published
normal-metric estimates also requires the same identification: match the
slope reference, the facet that carries the overall location
(\code{noncenter_facet}) and whether the person distribution was fixed before
comparing values.
}
\value{
A list of class \code{mfrm_metric_conversion} with \code{metric},
\code{constant}, \code{preserve}, \code{slope_type}, \code{slope_family} (the
family divided by \eqn{D}, if any), tibbles \code{person}, \code{facets},
\code{steps} and \code{slopes}, the rescaled \code{population} list,
\code{step_cumulative} and \code{notes}.
For fits using \code{step_formula}, the person table retains
\code{StepCalibrationStatus} and the individual \code{WLEStatus} values.
For a model with joint facet interactions, \code{interactions} gives each
cell's estimate and standard errors on the converted location scale.
Add \code{Sign * Estimate} to the signed facet effects for that cell.
The interaction test statistics and p-values keep their fitted values.
}
\references{
Uto, M., and Ueno, M. (2020). A generalized many-facet Rasch model and its
Bayesian estimation using Hamiltonian Monte Carlo. \emph{Behaviormetrika}, 47,
469--496. \doi{10.1007/s41237-020-00115-7}
}
\seealso{
\code{\link{fit_mfrm}}
}
\examples{
ratings <- load_mfrmr_data("example_core")
fit <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                model = "GPCM", slope_facet = "Rater", step_facet = "Common")
normal <- convert_mfrm_metric(fit, constant = 1.7)
normal
normal$slopes[c("Level", "Estimate", "ModelSE")]
}
