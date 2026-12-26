\name{tidymfrm-s3-methods}
\alias{tidymfrm-s3-methods}
\alias{AIC.tidymfrm}
\alias{BIC.tidymfrm}
\alias{logLik.tidymfrm}
\alias{nobs.tidymfrm}
\alias{anova.tidymfrm}
\alias{as.data.frame.tidymfrm}
\alias{coef.tidymfrm}
\alias{confint.tidymfrm}
\alias{fitted.tidymfrm}
\alias{mfrm_d_study.tidymfrm}
\alias{predict.tidymfrm}
\alias{print.tidymfrm}
\alias{print.summary.tidymfrm}
\alias{print.tidymfrm_dashboard}
\alias{residuals.tidymfrm}
\alias{simulate.tidymfrm}
\alias{summary.tidymfrm}
\alias{update.tidymfrm}
\alias{vcov.tidymfrm}
\title{Standard S3 Methods for tidymfrm Workflow Objects}
\description{
Standard S3 methods (\code{anova}, \code{predict}, \code{coef}, \code{vcov}, \code{confint},
\code{summary}, and \code{print}) for \code{tidymfrm} workflow objects.
}
\usage{
\method{print}{summary.tidymfrm}(x, digits = 3L, max_rows = 12L, ...)
\method{logLik}{tidymfrm}(object, ...)
\method{nobs}{tidymfrm}(object, ...)
\method{AIC}{tidymfrm}(object, ..., k = 2)
\method{BIC}{tidymfrm}(object, ...)
\method{anova}{tidymfrm}(object, ..., nested = TRUE)
\method{fitted}{tidymfrm}(object, type = c("response", "probs", "prob"), ...)
\method{residuals}{tidymfrm}(object, type = c("response", "pearson", "standardized"), ...)
\method{simulate}{tidymfrm}(object, nsim = 1L, seed = NULL, ...)
\method{update}{tidymfrm}(object, ..., control = list(), evaluate = TRUE)
\method{as.data.frame}{tidymfrm}(x, row.names = NULL, optional = FALSE,
  component = c("raters", "facets", "persons", "steps", "slopes",
    "population", "explanatory", "interactions", "g_study", "d_study",
    "dff", "dff_pairwise", "drift", "testlet"), ...)
\method{mfrm_d_study}{tidymfrm}(x, design_grid = NULL, ..., plan = NULL)
}
\arguments{
  \item{object}{A calibrated \code{tidymfrm} workflow.}
  \item{x}{A \code{tidymfrm} workflow.}
  \item{nested}{Request a likelihood-ratio test when the models qualify.}
  \item{k}{Penalty per free parameter for \code{AIC()}.}
  \item{type}{Output type forwarded to \code{fitted.mfrm_fit()} or \code{residuals.mfrm_fit()}.}
  \item{nsim,seed}{Number of simulated rating replicates and optional random seed forwarded to \code{\link{simulate.mfrm_fit}}.}
  \item{control,evaluate}{Control overrides and evaluation flag forwarded to \code{update.mfrm_fit()}. Refitting clears stale workflow diagnostics, drift, and companion testlet results.}
  \item{row.names,optional}{Standard \code{as.data.frame()} arguments.}
  \item{digits}{Number of decimal places for printed summary tables (default \code{3L}).}
  \item{max_rows}{Maximum rows printed per facet in \code{Facet Estimates} and per table for other summary sections (default \code{12L}; pass \code{Inf} to print every row).}
  \item{component}{Workflow table component forwarded to \code{\link{tidy}}.}
  \item{design_grid,plan}{Candidate D-Study grid or arbitrary allocation plan forwarded to \code{\link{mfrm_d_study}}.}
  \item{...}{For \code{anova()}, \code{AIC()} or \code{BIC()}, additional
  calibrated workflows. Leave empty for \code{logLik()} and \code{nobs()}; otherwise forwarded to the underlying method.}
}
\details{
\code{summary(wf, group_contrasts = request)} adds latent mean comparisons
and their support tables to \code{report_tables}. Supply a named list of
arguments to \code{\link{mfrm_group_contrasts}}. The workflow supplies the
default rater facet. Set \code{level} and \code{se_type} on the summary.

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
ratings <- load_mfrmr_data("example_core")
wf <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score") |>
  step_mfrm_measure()
coef(wf)
confint(wf)
nobs(wf)
attr(logLik(wf), "nobs")
AIC(wf)
BIC(wf)
head(predict(wf, type = "response"))
head(fitted(wf))
head(residuals(wf, type = "pearson"))
}
