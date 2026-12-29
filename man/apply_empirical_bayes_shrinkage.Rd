\name{apply_empirical_bayes_shrinkage}
\alias{apply_empirical_bayes_shrinkage}
\title{Reproduce Legacy Empirical Bayes Shrinkage (Deprecated)}
\description{
For a new calibration, request \code{facet_shrinkage = "empirical_bayes"}
in \code{\link{fit_mfrm}}. Compare \code{Estimate} with
\code{ShrunkEstimate} in the returned facet table. The deprecated function
takes an existing fit and issues a warning. Keep the original person
columns if you used \code{shrink_person = TRUE}. The new option covers
facets only.
}
\usage{
apply_empirical_bayes_shrinkage(
  fit, facet_prior_sd = NULL, shrink_person = FALSE)
}
\arguments{
  \item{fit}{A fitted model object returned by \code{\link{fit_mfrm}}.}
  \item{facet_prior_sd}{Optional positive numeric prior standard deviation (in logits) overriding empirical \eqn{\hat{\tau}}.}
  \item{shrink_person}{Logical; if \code{TRUE}, also computes shrunk person estimates in \code{fit$person} (default \code{FALSE}).}
}
\value{
An updated fit object retaining original \code{Estimate} and adding \code{ShrunkEstimate} and \code{ShrunkSE} columns in \code{fit$facets} (and \code{fit$person} when \code{shrink_person = TRUE}).
}
\details{
Each facet has its own mean and estimated between-element variance
\eqn{\hat{\tau}^2 = \max(0, s_{\hat{\beta}}^2 - \overline{\mathrm{SE}^2})}.
Alternatively, supply \code{facet_prior_sd}.

Use the extra columns to see how much each estimate relies on pooling.
Pooling requires finite estimates and finite positive SEs. Fixed levels
and facets represented by explanatory formulas are excluded.
A calibration requiring review supplies no pooling precision. A person
whose EAP precision is unverified is excluded from pooling. Such rows
keep their input point for diagnostics and have missing \code{ShrunkSE}.
For eligible elements, the weight on the original deviation from the
facet mean is \eqn{w = \tau^2 / (\tau^2 + \mathrm{SE}^2)}. Larger model
standard errors give less weight to the original deviation. Centered facets
are recentered to preserve the mean of the eligible elements.
With fewer than two eligible elements the values are copied unchanged.

\code{ShrunkSE} is the input standard error times \eqn{\sqrt{w}} for
elements undergoing shrinkage. It omits uncertainty in the estimated mean
and prior variance. A zero estimated prior variance can therefore produce
zero \code{ShrunkSE} even with noisy ratings. Report whether the prior SD
was estimated or supplied. The \code{facet_shrinkage} option in
\code{fit_mfrm()} applies to facets only.
}
\seealso{
\code{\link{fit_mfrm}}
}
\examples{
ratings <- load_mfrmr_data("example_operational")
# Request the extra columns during fitting to avoid the deprecated wrapper.
fit <- fit_mfrm(
  ratings, person = "Person", facets = c("Rater", "Criterion"), score = "Score",
  facet_shrinkage = "empirical_bayes"
)
cols <- c("Facet", "Level", "ObsCount", "Estimate", "ModelSE",
          "ShrunkEstimate", "ShrunkSE")
fit$facets[, cols]
# The centered rater estimates retain their mean after pooling.
r <- subset(fit$facets, Facet == "Rater")
stopifnot(abs(mean(r$ShrunkEstimate) - mean(r$Estimate)) < 1e-10)

# Reproduce an old facet-only call. Catch only the deprecation notice.
original <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score")
legacy <- withCallingHandlers(
  apply_empirical_bayes_shrinkage(original),
  deprecatedWarning = function(w) invokeRestart("muffleWarning")
)
stopifnot(isTRUE(all.equal(legacy$facets$ShrunkEstimate, fit$facets$ShrunkEstimate)))
}
