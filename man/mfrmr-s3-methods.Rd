\name{mfrmr-s3-methods}
\alias{print.mfrm_fair_average}
\alias{mfrmr-s3-methods}
\alias{AIC.mfrm_fit}
\alias{anova.mfrm_fit}
\alias{as.data.frame.mfrm_drift}
\alias{as.data.frame.mfrm_fit}
\alias{BIC.mfrm_fit}
\alias{coef.mfrm_drift}
\alias{coef.mfrm_fit}
\alias{confint.mfrm_drift}
\alias{confint.mfrm_fair_average}
\alias{confint.mfrm_fit}
\alias{confint.mfrm_gtheory}
\alias{confint.mfrm_multivariate_d_study}
\alias{fitted.mfrm_fit}
\alias{logLik.mfrm_fit}
\alias{mfrm_d_study.default}
\alias{mfrm_d_study.mfrm_fit}
\alias{mfrm_d_study.mfrm_gtheory}
\alias{nobs.mfrm_fit}
\alias{predict.mfrm_drift}
\alias{predict.mfrm_fit}
\alias{print.mfrm_agreement}
\alias{print.mfrm_anchor_drift}
\alias{print.mfrm_anchor_review}
\alias{print.mfrm_anchored_fit}
\alias{print.mfrm_bias}
\alias{print.mfrm_bundle}
\alias{print.mfrm_comparison}
\alias{print.mfrm_data_description}
\alias{print.mfrm_dff}
\alias{print.mfrm_diagnostics}
\alias{print.mfrm_drift}
\alias{print.mfrm_fit}
\alias{print.mfrm_gtheory}
\alias{print.mfrm_multivariate_d_comparison}
\alias{print.mfrm_multivariate_d_study}
\alias{print.mfrm_person_fit_indices}
\alias{print.summary.mfrm_fit}
\alias{print.summary.mfrm_bias}
\alias{print.summary.mfrm_data_description}
\alias{print.summary.mfrm_dff}
\alias{print.summary.mfrm_diagnostics}
\alias{print.summary.mfrm_drift}
\alias{print.summary.mfrm_multivariate_d_study}
\alias{print.summary.mfrm_person_fit_indices}
\alias{residuals.mfrm_fit}
\alias{summary.mfrm_anchor_drift}
\alias{summary.mfrm_anchor_review}
\alias{summary.mfrm_anchored_fit}
\alias{summary.mfrm_bias}
\alias{summary.mfrm_bundle}
\alias{summary.mfrm_comparison}
\alias{summary.mfrm_data_description}
\alias{summary.mfrm_dff}
\alias{summary.mfrm_drift}
\alias{summary.mfrm_fit}
\alias{summary.mfrm_gtheory}
\alias{summary.mfrm_multivariate_d_comparison}
\alias{summary.mfrm_multivariate_d_study}
\alias{summary.mfrm_person_fit_indices}
\alias{vcov.mfrm_drift}
\alias{vcov.mfrm_fit}
\alias{vcov.mfrm_gtheory}
\alias{print.summary.mfrm_comparison}
\alias{print.summary.mfrm_anchored_fit}
\alias{print.summary.mfrm_anchor_drift}
\alias{print.summary.mfrm_anchor_review}
\title{Standard S3 Extractor, Prediction, Inference, and Comparison Methods for mfrmr Objects}
\description{
Standard R S3 methods (\code{predict}, \code{coef}, \code{vcov}, \code{confint}, \code{anova}, \code{fitted}, \code{residuals}, \code{logLik}, \code{AIC}, \code{BIC}, \code{nobs}, \code{summary}, \code{print}, and \code{as.data.frame}) for objects returned by \pkg{mfrmr}. In particular, \code{predict()} evaluates expected scores, category probability matrices, linear predictors, \code{Fair(M)}, or new-examinee \code{WLE} scores under arbitrary user-supplied \code{newdata} conditions.
}
\usage{
\method{print}{mfrm_dff}(x, ..., type = c("contrast", "support"))
\method{print}{summary.mfrm_dff}(x, ..., type = c("contrast", "support"))
\method{predict}{mfrm_fit}(object, newdata = NULL,
  type = c("response", "probs", "prob", "link", "fair", "wle", "eap"),
  person_data = NULL, facet_data = NULL, se.fit = FALSE, ...)
\method{residuals}{mfrm_fit}(object,
  type = c("response", "pearson", "standardized"), ...)
\method{coef}{mfrm_fit}(object,
  type = c("all", "facets", "locations", "steps", "slopes", "person", "persons",
    "explanatory", "interactions", "population", "free"), ...)
\method{vcov}{mfrm_fit}(object,
  component = c("design", "facets", "steps", "slopes", "explanatory", "population"),
  se_type = c("model", "sandwich"), facet = NULL, ...)
\method{confint}{mfrm_fit}(object, parm = NULL, level = 0.95,
  component = c("facets", "steps", "slopes", "person", "explanatory",
    "interactions", "population", "free"),
  se_type = c("model", "real", "sandwich", "profile"), ...)
\method{anova}{mfrm_fit}(object, ..., nested = TRUE)
\method{confint}{mfrm_gtheory}(object, parm = NULL, level = 0.95, ...)
}
\arguments{
\item{nested}{Logical; request nested-model likelihood-ratio inference after eligibility checks.}
  \item{x}{A DFF result or its summary.}
  \item{object}{A fitted measurement model or G-Study object.}
  \item{newdata}{Rating conditions containing the fitted base facet columns.
    An explicit numeric \code{theta} column sets ability (\code{Theta} is an alias when it is not a model facet; conflicting columns are rejected); otherwise known person
    IDs use the primary fitted score. Unknown persons use the fitted population
    mean if available, or zero. If a covariate table is supplied with some new
    IDs absent, predictions for those IDs are \code{NA}. \code{NULL} uses
    retained rating rows.}
  \item{type}{For DFF printing, \code{"contrast"} shows the usual test results.
    Use \code{"support"} for group counts and score frequencies
    (see \code{\link{analyze_dff}}). For prediction: \code{"response"} returns expected rubric scores,
    \code{"probs"} (alias \code{"prob"}) category probabilities,
    \code{"link"} the unscaled ability-plus-facet predictor,
    \code{"fair"} stored person FairM, and \code{"eap"}/\code{"wle"}
    person score tables. EAP scores are retrieved from the fit with
    \code{newdata = NULL}. New-data WLE requires a Person ID and a finite
    integer score within the fitted category support on each row.
    WLE tables include \code{Status}: \code{"converged"} after a bracketed
    root with a small Warm score-equation residual, otherwise
    \code{"no_information"}, \code{"no_root"} or \code{"not_converged"}
    with \code{NA} estimate and SE. A calibration that cannot support
    scoring also yields missing estimates and SEs with a reason in \code{Status}.
    For \code{residuals()}, \code{"response"} returns observed minus expected
    scores. Both \code{"pearson"} and \code{"standardized"} divide this
    difference by the model standard deviation of each rating.
    For \code{coef()}, selects a parameter table; \code{"free"} returns
    the identified free coordinates.}
  \item{person_data,facet_data}{Optional covariate tables for unseen persons or
    explanatory facet levels, using the fitted model's column definitions.}
  \item{se.fit}{For \code{"response"} or \code{"link"}, return a list with
    \code{fit} and conditional structural delta-method \code{se.fit}.}
  \item{component}{Parameter block. \code{vcov(..., component = "design")}
    returns the full free-coordinate covariance, including estimated population
    coordinates. For G-Study intervals, \code{"coefficients"} selects G/Phi.}
  \item{se_type}{\code{"model"} uses inverse information; \code{"sandwich"}
    uses person-clustered covariance for MML. Sandwich intervals require an MML structural or population parameter.
    \code{"real"} intervals use fit-inflated SEs for facets and persons.
    \code{"profile"} profiles selected free structural coordinates.}
  \item{facet}{Optional facet name for covariance extraction.}
  \item{parm}{Optional parameter names or indices selecting interval rows.
    Use row indices when a name matches multiple rows, as can happen when
    facet levels contain colons.}
  \item{level}{A finite scalar confidence level strictly in \eqn{(0,1)}. Conflicting component selectors and unused interval arguments are rejected.}
  \item{...}{Additional fitted models for \code{anova()}; otherwise method-specific arguments.}
}
\details{
For two-facet steps, supply both facet columns in \code{newdata}.
For an unobserved pair of known levels, additive response, probability
and link predictions give a warning. Pair-specific predictions and
fixed WLE scoring require observed pairs. Use
\code{\link{mfrm_step_thresholds}} to identify projections, unknown
levels and uncalibrated pairs row by row.

If two-facet step calibration fails, \code{fitted()} and all three
\code{residuals()} types stop with the same reason as response predictions.
Inspect \code{mfrm_step_thresholds(fit)} for the affected transitions.
\code{coef(fit, type = "person")} and its \code{"persons"} alias warn
when returning diagnostic estimates from such a fit. To check whether
WLE scores can be used, inspect \code{predict(fit, type = "wle")$Status}.

For MML, \code{coef()} and \code{vcov()} warn when extracting facet
coordinates or covariance from a calibration flagged for population links.
These values remain available for diagnostics. Use \code{\link{mfrm_contrasts}}
to check a particular difference. With \code{facet_contrasts}, the fit
and workflow summaries accept a second RSM or PCM MML fit as
\code{population_alternative} for a sensitivity comparison.

For ordinary RSM/PCM JML, \code{summary(fit, facet_contrasts = w, contrast_facet = "Rater")}
includes \code{\link{mfrm_contrasts}} output in \code{contrasts}. Pass \code{response_id},
\code{conf.level} or \code{se_type} to qualify the comparison.
With \code{tolerance}, the contrast table also gives the three-zone decision and its explanation.
Full \code{vcov()} is unavailable when the JML calibration has unidentified parameters,
a likelihood boundary, or an incomplete boundary audit. The raw fitted coordinates are numerical endpoints.

Printing a measurement summary reports the model, estimator, persons, ratings, convergence and inference status. The named tables, including \code{$steps} and \code{$facets}, remain accessible from the summary. Use \code{\link{format_mfrm_table}} for a publication table.

For a fixed rater contrast, obtain the full rater covariance with
\code{vcov(fit, facet = "Rater", se_type = "sandwich")} and use
\eqn{\sqrt{c^T V c}} for contrast weights \eqn{c}. This covariance
clusters ratings of each person. If several criteria share a person-by-rater
impression, the additive fit can also shift the estimated contrast.
Changing the SE retains that point estimate. Interpret interval coverage
in light of the number of persons and the rating assignments.

When the automatic MML quadrature check fails, \code{logLik(fit)},
\code{AIC(fit)} and \code{BIC(fit)} warn and return the stored numerical
results for diagnostic use. Optimizer convergence can coexist with
an inaccurate likelihood at steep category transitions. Inspect
\code{fit$quadrature_check} and resolve the instability before comparing
models. A manually selected fixed or adaptive order has no automatic
stability check.

Interaction tables retain estimates for inspection when inference is
withheld. Wald statistics and p-values are then missing. Standard errors
are also missing except for the weak-scale review described below.
After a failed automatic quadrature check, the inline local bias table
also withholds tests and limits. For previously saved fits, use
\code{summary(fit)} to recheck the interaction table.

The likelihood observation count for MML is the number of persons. \code{nobs(fit)} gives the number of retained rating rows. \code{BIC(fit)} and \code{BIC(logLik(fit))} use the same likelihood count. Multi-fit \code{AIC()} and \code{BIC()} apply the IC eligibility rules of \code{compare_mfrm()}. Comparable fits produce one row per input. An ineligible comparison raises an error with the reason. Nonfinite ordinary JML person scores at a rubric endpoint have no interval and are identified by the row-specific reason \code{extreme_person_score}.

For an inference-ready RSM or PCM MML fit with a fixed person distribution,
\code{confint(fit, component = "population")} returns a zero-row interval
matrix with \code{attr(result, "reason_code")} equal to
\code{"population_variance_fixed"}. With an estimated mean and supplied SD, mean intervals are available and the \code{Pop:SD} row contains missing bounds with that named reason code. Specifying \code{population_formula = ~ 0}
estimates the SD and allows its interval to be extracted.

\strong{GMFRM joint maximum likelihood.}
For unpenalized GMFRM JML fits using joint observed information,
\code{confint(fit, component = "slopes")} warns that short panels can yield
below-nominal Wald coverage. The nominal level does not estimate coverage
for this particular fit. If weak scale identification is the only issue,
structural Wald intervals remain available for review with a warning and
\code{attr(result, "reason_code")}. With failed convergence or unusable
joint information, the corresponding Wald matrix retains parameter names
and missing limits. Other readiness checks still apply. For example,
a profile request still needs a fit that passes every readiness check.
Use \code{tidy(fit, "slopes")} for values, limits and status in one table.
Check \code{summary(fit)} before interpreting a flagged estimate.

\strong{Profile limits.} For a selected item difficulty, for example
\code{confint(fit, parm = "Item:I1", se_type = "profile")}, each endpoint
requires a successful constrained likelihood search. If a limit cannot
be established the method warns and retains any available endpoint.
An unavailable limit is recorded as \code{NA}. It is not evidence that
the confidence set extends to infinity.

If two distinct interaction cells have the same colon-separated label,
named coefficient and covariance extraction can be ambiguous. Inspect
\code{summary(fit)$interactions} for the separate level columns and use
numeric row indices for interaction intervals. Rename levels and refit
before extracting coefficients or covariance by label.

\strong{Prediction uncertainty.} Response/link SEs use the full covariance of
free structural coordinates, including cross-facet covariances, estimated steps,
interactions, explanatory coefficients, and GPCM log-slopes as applicable.
Ability is held fixed at the supplied or fitted score. For a new person
predicted from a fitted population regression, the SE includes uncertainty
in its estimated mean. Person-score uncertainty and future rating variance
are excluded. The transformation of covariates uses the fitting-time values
in new fits that store the transformation, such as centering and scaling constants.
These are SEs of conditional model predictions, not prediction intervals for
individual ratings. An unusable calibration gives \code{NA} SEs.
\code{"link"} is the unscaled predictor; its gradient excludes steps and slopes.
For an active empirical Bayes fit, \code{coef(type = "free")}, \code{vcov()},
and \code{confint(component = "free")} describe the original unshrunk free
coordinates. Facet intervals (\code{confint(component = "facets")}) and
prediction SEs for the shrunk calibration are unavailable (\code{NA}). Its
\code{ShrunkSE} is conditional on the fitted shrinkage model, and the original
facet SEs remain available in \code{MLEModelSE}, \code{MLERealSE}, and
\code{MLESandwichSE}.

\strong{Measurement-model intervals.} Model and sandwich intervals are local
normal approximations; slope intervals are formed on log-slopes then exponentiated.
For primary EAP scores the person SE is posterior SD conditional on calibration,
so the normal interval is an approximate conditional posterior summary, not a
calibration-inclusive frequentist confidence interval. Fit-inflated \code{"real"}
intervals are descriptive. Numerically ineligible calibrations are rejected.
For WLE, person intervals use conditional score uncertainty with calibration
parameters treated as estimated constants. They do not propagate calibration
uncertainty. MML sandwich SEs cluster scores by person; they still require
independent persons and enough informative clusters for the target parameter.
A large total number of ratings does not compensate for a facet level observed
on very few persons. Sandwich SEs do not repair biased point estimates or
guarantee small-sample coverage. Inspect interval availability separately from
the coverage properties established for the intended model and assignment.

\strong{Nested likelihood comparisons.} \code{anova()} requires the same retained
responses, person/facet assignments, weights, category support and numerical
integration settings, unpenalized MML or CML, converged eligible fits, and nested
identified parameter spaces. It rejects materially decreasing optimized
likelihoods instead of reporting a zero statistic. A failed check leaves
\code{lrt = NULL} and an unavailable \code{comparison_basis$lrt_status}.
The chi-square reference remains an asymptotic regular-interior approximation;
passing computational checks does not guarantee small-sample calibration.
G-Study covariance and interval assumptions are described in
\code{\link{mfrm_g_study}}.
}
\value{
Standard S3 return values: numeric vectors or matrices for \code{predict}, \code{coef}, \code{vcov}, \code{confint}, \code{fitted}, and \code{residuals}; \code{logLik} / scalar criteria for \code{logLik}, \code{AIC}, \code{BIC}, and \code{nobs}; \code{mfrm_comparison} tables for \code{anova}; and structured summaries for \code{summary} and \code{print}.
}
\examples{
ratings <- load_mfrmr_data("example_core")
fit_rsm <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score", model = "RSM")
fit_pcm <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                    model = "PCM", step_facet = "Criterion")

coef(fit_rsm, type = "facets")
confint(fit_rsm, component = "facets", se_type = "real")
vcov(fit_rsm, facet = "Rater")
predict(fit_rsm, newdata = data.frame(theta = 0, Rater = "R01", Criterion = "Content"))
anova(fit_rsm, fit_pcm)
}
