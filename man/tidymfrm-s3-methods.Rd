\name{tidymfrm-s3-methods}
\alias{tidymfrm-s3-methods}
\alias{AIC.tidymfrm}
\alias{BIC.tidymfrm}
\alias{logLik.tidymfrm}
\alias{nobs.tidymfrm}
\alias{anova.tidymfrm}
\alias{coef.tidymfrm}
\alias{confint.tidymfrm}
\alias{predict.tidymfrm}
\alias{print.tidymfrm}
\alias{print.tidymfrm_dashboard}
\alias{summary.tidymfrm}
\alias{vcov.tidymfrm}
\title{Standard S3 Methods for tidymfrm Workflow Objects}
\description{
Standard S3 methods (\code{anova}, \code{predict}, \code{coef}, \code{vcov}, \code{confint},
\code{summary}, and \code{print}) for \code{tidymfrm} workflow objects.
}
\usage{
\method{logLik}{tidymfrm}(object, ...)
\method{nobs}{tidymfrm}(object, ...)
\method{AIC}{tidymfrm}(object, ..., k = 2)
\method{BIC}{tidymfrm}(object, ...)
\method{anova}{tidymfrm}(object, ..., nested = TRUE)
}
\arguments{
  \item{object}{A calibrated \code{tidymfrm} workflow.}
  \item{nested}{Request a likelihood-ratio test when the models qualify.}
  \item{k}{Penalty per free parameter for \code{AIC()}.}
  \item{...}{For \code{anova()}, \code{AIC()} or \code{BIC()}, additional
  calibrated workflows. Leave empty for \code{logLik()} and \code{nobs()}.}
}
\details{
\code{summary(wf, facet_contrasts = w)} adds signed contrast estimates,
covariance and observed overlap to \code{report_tables}. The default contrast facet is
the workflow rater facet. When the weighted levels occur in multiple facets,
specify \code{contrast_facet} explicitly. Optional \code{contrast_facet}, \code{response_id},
\code{tolerance}, \code{level} and \code{se_type} specify the comparison as in \code{\link{mfrm_contrasts}} (\code{conf.level} is accepted as a deprecated alias).

\code{nobs(wf)} counts retained ratings. For MML the BIC penalty uses the
number of people, available as \code{attr(logLik(wf), "nobs")}. Inspect
\code{N}, \code{BICUnit} and \code{BIC_N} in \code{anova(wf, other)$table}.

\code{anova()} compares separately fitted models using the underlying
\code{mfrmr} likelihood and nesting checks. Compare fits with the same retained
ratings, weights, likelihood method, population and integration settings.
Inspect \code{comparison_basis} when \code{lrt} is unavailable. Information
criteria are interpretable as differences only for comparable likelihoods.
Multi-model \code{AIC()} and \code{BIC()} check comparability. Supply all
models as workflows or all as fitted models.
\code{compare_methods} in \code{step_mfrm_measure()} addresses sensitivity to
the estimator within a specified model.
}
\value{
Standard S3 return values delegated from the underlying fitted \code{mfrmr}
model or workflow summary.
}
\examples{
utils::data("mfrmr_example_core", package = "mfrmr")
wf <- mfrm_workflow(mfrmr_example_core, "Person", c("Rater", "Criterion"), "Score") |>
  step_mfrm_measure()
coef(wf)
confint(wf)
nobs(wf)
attr(logLik(wf), "nobs")
AIC(wf)
BIC(wf)
head(predict(wf, type = "response"))
}
