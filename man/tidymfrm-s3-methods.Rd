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
Use a calibrated workflow to inspect estimated facet locations,
expected scores and residuals, or to compare models. For an MML
comparison, report both retained ratings and people. The likelihood
combines each person's ratings before integrating over ability.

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
  component = c("facets", "raters", "persons", "steps", "slopes",
    "population", "explanatory", "interactions", "g_study", "d_study",
    "dff", "dff_pairwise", "drift", "testlet", "category_use"), ...)
\method{mfrm_d_study}{tidymfrm}(x, design_grid = NULL, ..., plan = NULL)
}
\arguments{
  \item{object}{A calibrated \code{tidymfrm} workflow.}
  \item{x}{A \code{tidymfrm} workflow.}
  \item{nested}{Request a likelihood-ratio test when the models qualify.}
  \item{k}{Penalty per free parameter for \code{AIC()}.}
  \item{type}{Output type forwarded to \code{fitted.mfrm_fit()} or \code{residuals.mfrm_fit()}.}
  \item{nsim,seed}{Number of simulated rating replicates and optional random seed forwarded to \code{\link{simulate.mfrm_fit}}.}
  \item{control,evaluate}{Numerical changes as in \code{\link{update.mfrm_fit}}.
    With \code{evaluate = FALSE}, the call records the control values and
    the workflow expression. Keep that expression bound to the original
    workflow until you evaluate the call.}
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
For diagnosed workflows, \code{response_id} also enters the agreement unit,
even without a contrast. Inspect \code{AgreementUnit} and \code{ResponseIdentifier}
in the observed and model-based agreement tables. If no unit has two
raters, see \code{report_tables[["Agreement availability"]]}.

\code{nobs(wf)} counts retained ratings. For MML the BIC penalty uses the
number of people, available as \code{attr(logLik(wf), "nobs")}. Inspect
\code{N}, \code{BICUnit} and \code{BIC_N} in \code{anova(wf, other)$table}.
For CML, the penalty uses all retained ratings. Compare the ordering
using informative ratings and informative people in the same table.
See \code{\link{compare_mfrm}} for the counts and sensitivity checks.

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
\code{summary(wf)} returns named tables including \code{report_tables}.
\code{coef(wf)} gives fitted parameters and \code{confint(wf)} gives interval
limits. By default \code{fitted(wf)} and \code{residuals(wf)} give expected
scores and observed minus expected scores in rubric units.
\code{update(wf)} returns a refitted workflow by default. It retains the
G-Study and any fixed anchors. It clears diagnostics, bootstrap results,
drift and benchmark comparisons, companion testlets and method comparisons.
Rerun diagnosis before extracting rater flags. For model comparisons inspect
\code{anova(wf, other)$table} and the availability of a likelihood-ratio test.
}
\seealso{
\code{\link{mfrm_analysis}}, \code{\link{mfrmr-s3-methods}},
\code{\link{glance}}, \code{\link{tidy}}, \code{\link{augment}},
\code{\link{mfrmr_messages}}
}
\examples{
ratings <- load_mfrmr_data("example_core")
wf <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score",
                    rating_min = 1, rating_max = 4) |>
  step_mfrm_measure()
# Default coefficients and intervals describe facet locations in logits.
head(coef(wf))
head(confint(wf))
# Check the MML penalty using 48 people, although there are 768 ratings.
ll <- logLik(wf)
c(ratings = nobs(wf), people = attr(ll, "nobs"), AIC = AIC(wf), BIC = BIC(wf))
bic <- -2 * as.numeric(ll) + log(attr(ll, "nobs")) * attr(ll, "df")
stopifnot(isTRUE(all.equal(bic, BIC(wf))))
# With no new data, predictions refer to the retained rows.
stopifnot(isTRUE(all.equal(predict(wf, type = "response"), fitted(wf))))
head(cbind(expected = fitted(wf), pearson = residuals(wf, type = "pearson")))
# A deferred update returns a workflow when evaluated.
refit <- update(wf, control = list(quad_points = 41L), evaluate = FALSE)
again <- eval(refit)
stopifnot(inherits(again, "tidymfrm"), nobs(again) == nobs(wf))
}
