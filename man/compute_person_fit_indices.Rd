\name{compute_person_fit_indices}
\alias{compute_person_fit_indices}
\alias{$.mfrm_person_fit_indices}
\title{Screen Individual Rating Patterns for Unexpected Responses}
\description{
Pass a fitted model or an existing diagnostic bundle to find people
whose pattern of ratings is unusual under the model. Read
\code{ReportIndex}, \code{ReportValue}, \code{ReportFlag} and
\code{ReportCaveat} together. A flag is a reason to inspect the recorded
responses and the model assumptions. It cannot identify a cause.
}
\usage{
compute_person_fit_indices(
  diagnostics, fit = NULL)
}
\arguments{
  \item{diagnostics}{Either a fitted model object from \code{\link{fit_mfrm}} or a diagnostic bundle from \code{\link{diagnose_mfrm}}.}
  \item{fit}{Optional matching \code{\link{fit_mfrm}} object when \code{diagnostics} is a legacy diagnostic bundle.}
}
\value{
A data frame of class \code{mfrm_person_fit_indices} for either engine.
\code{TotalN}, \code{N} and \code{UnavailableN} count retained, usable and
unavailable response terms. \code{LogLik}, \code{lz}, \code{lz_star} and
\code{lz_star_status} describe the statistics and correction eligibility.
\code{ReportIndex}, \code{ReportValue} and \code{ReportFlag} use the corrected
index when available, otherwise uncorrected \eqn{l_z}. \code{ReportCaveat}
records the interpretation limits. Infit and Outfit are separate descriptive
indices. Compatibility aliases \code{ObsCount}, \code{L0} and \code{Flagged}
refer to \code{N}, \code{LogLik} and \code{ReportFlag}; \code{x$table} returns
the same table as a plain data frame. Use \code{summary(x)} for an overview.
}
\details{
The standardized log likelihood \eqn{l_z} measures how unexpected
the response pattern is for the estimated ability. Infit and Outfit
summarize the size of residuals. If you have already run
\code{\link{diagnose_mfrm}} with person fit enabled, its \code{person_fit}
table is reused after checking the recorded rating process.

Both standardized indices add the variances of individual contributions.
Repeating a shared impression across criteria adds covariance terms that
this calculation omits. With declared halo dependence or a calibration
hold for the observation process (such as score-dependent loss),
both indices and their flags are unavailable. Read \code{ReviewReason}.
Response counts and descriptive Infit and Outfit remain available.

For each retained response, category probabilities give the log-probability
mean and variance. If any response term for a person is unavailable, the
person statistic is withheld rather than computed on a selected subset.

For converged, unpenalized JML person estimates with unit weights, the
conditional ability correction projects centered log likelihood off the
person likelihood score. With total log-likelihood variance \eqn{V},
score information \eqn{I}, log-likelihood/score covariance \eqn{C},
centered log likelihood \eqn{L-E(L)} and observed score derivative \eqn{U},
the reported correction is
\deqn{l_z^* = \frac{L-E(L)-(C/I)U}{\sqrt{V-C^2/I}}.}
These moments sum over the person's observed rating design and condition
on the fitted non-person calibration. They do not include calibration
uncertainty. People with a fixed ability have no person estimation
error to correct. Within a mixed JML calibration their rows use
\code{lz} when available and record \code{not_applicable_fixed_anchor}
in \code{lz_star_status}. The correction is not supplied for EAP, WLE, penalized or
adjusted person scores, non-unit weights, nonconvergence, or insufficient
information. Their status remains explicit.

Read \code{ReportIndex} before comparing values. For uncorrected
\eqn{l_z}, a negative value means the observed pattern has lower log
likelihood than expected under the fitted probabilities. A positive value
indicates a more predictable pattern. Both tails can trigger review.
\code{ReportIndex = "none"} and a missing \code{ReportFlag} indicate that
no index could be reported. Check \code{lz_status} and \code{lz_star_status}.

The two-sided screen uses the 0.975 and 0.995 standard normal quantiles
(about 1.96 and 2.58). These are unadjusted reference cutoffs.
Under MML, plugging an EAP estimate into plain lz also changes its null distribution. Interpret the reported percentages as labels for normal-reference thresholds. Short, sparse or dependent rating patterns need design-specific validation.
The plot uses the same reported index and flags; Outfit above 1.50 is
shown separately. Neither flag alone establishes aberrant behavior.
}
\references{
Snijders, T. A. B. (2001). Asymptotic null distribution of person fit
statistics with estimated person parameter. Psychometrika, 66, 331--342.
\doi{10.1007/BF02294437}.

Sinharay, S. (2016). Asymptotically correct standardization of person-fit
statistics beyond dichotomous items. Psychometrika, 81, 992--1013.
\doi{10.1007/s11336-015-9465-x}.
}
\seealso{
\code{\link{diagnose_mfrm}}, \code{\link{plot.mfrm_fit}}
}
\examples{
ratings <- load_mfrmr_data("example_core")
fit <- fit_mfrm(ratings, person = "Person", facets = c("Rater", "Criterion"),
                score = "Score")

pfit <- compute_person_fit_indices(fit)
summary(pfit)
# Keep the ID and the number of usable responses with each flag.
head(pfit$table[c("Person", "N", "UnavailableN", "ReportIndex",
                  "ReportValue", "ReportFlag")])
# Identify the statistic behind the flags, including unavailable cases.
with(pfit, table(ReportIndex, ReportFlag, useNA = "ifany"))
stopifnot(all(pfit$TotalN == pfit$N + pfit$UnavailableN))
# This fit uses EAP scores. Check why the JML correction is unavailable.
unique(pfit$table[, c("ReportIndex", "lz_star_status")])
plot(fit, type = "person_fit")
}
