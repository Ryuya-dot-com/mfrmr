\name{mfrmr-s3-methods}
\alias{print.mfrm_fair_average}
\alias{mfrmr-s3-methods}
\alias{AIC.mfrm_fit}
\alias{AIC.mfrm_gtheory}
\alias{anova.mfrm_fit}
\alias{as.data.frame.mfrm_drift}
\alias{as.data.frame.mfrm_fit}
\alias{as.data.frame.mfrm_gtheory}
\alias{BIC.mfrm_fit}
\alias{BIC.mfrm_gtheory}
\alias{coef.mfrm_drift}
\alias{coef.mfrm_fit}
\alias{coef.mfrm_gtheory}
\alias{confint.mfrm_drift}
\alias{confint.mfrm_fair_average}
\alias{confint.mfrm_fit}
\alias{confint.mfrm_gtheory}
\alias{confint.mfrm_multivariate_d_study}
\alias{deviance.mfrm_fit}
\alias{fitted.mfrm_fit}
\alias{formula.mfrm_fit}
\alias{logLik.mfrm_fit}
\alias{logLik.mfrm_gtheory}
\alias{mfrm_d_study.default}
\alias{mfrm_d_study.mfrm_fit}
\alias{mfrm_d_study.mfrm_gtheory}
\alias{nobs.mfrm_fit}
\alias{nobs.mfrm_gtheory}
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
\alias{update.mfrm_fit}
\alias{vcov.mfrm_drift}
\alias{vcov.mfrm_fit}
\alias{vcov.mfrm_gtheory}
\alias{weights.mfrm_fit}
\alias{print.summary.mfrm_comparison}
\alias{print.summary.mfrm_anchored_fit}
\alias{print.summary.mfrm_anchor_drift}
\alias{print.summary.mfrm_anchor_review}
\title{Standard S3 Extractor, Prediction, Inference, and Comparison Methods for mfrmr Objects}
\description{
Use \code{summary()} to check the calibration before reporting results,
\code{coef()}, \code{vcov()} and \code{confint()} for parameter inference,
and \code{predict()} for expected rubric scores or category probabilities.
For \code{mfrm_fit}, supplying new ratings with \code{type = "wle"} instead
estimates an examinee's ability on the fixed calibration. Other methods
include \code{anova}, \code{fitted}, \code{residuals}, \code{logLik},
\code{AIC}, \code{BIC}, \code{nobs}, \code{print} and \code{as.data.frame}.
}
\usage{
\method{summary}{mfrm_fit}(object, ..., facet_contrasts = NULL,
  contrast_facet = "Rater", response_id = NULL, level = 0.95,
  se_type = "model", tolerance = NULL, population_alternative = NULL,
  conf.level = NULL, group_contrasts = NULL)
\method{as.data.frame}{mfrm_fit}(x, row.names = NULL, optional = FALSE,
  component = c("facets", "person", "steps", "slopes"), ...)
\method{print}{summary.mfrm_fit}(x, digits = 3L, max_rows = 12L, ...)
\method{update}{mfrm_fit}(object, ..., control = list(), evaluate = TRUE)
\method{print}{mfrm_dff}(x, ..., type = c("contrast", "support", "pairwise"))
\method{print}{summary.mfrm_dff}(x, ..., type = c("contrast", "support", "pairwise"))
\method{predict}{mfrm_fit}(object, newdata = NULL,
  type = c("response", "probs", "prob", "link", "fair", "wle", "eap"),
  person_data = NULL, facet_data = NULL, se.fit = FALSE, ..., theta = NULL,
  population_reference = NULL)
\method{residuals}{mfrm_fit}(object,
  type = c("response", "pearson", "standardized"), ...)
\method{coef}{mfrm_fit}(object,
  type = c("all", "facets", "locations", "steps", "slopes", "person", "persons",
    "explanatory", "interactions", "population", "free"), ...)
\method{vcov}{mfrm_fit}(object,
  component = c("design", "facets", "steps", "slopes", "explanatory", "population",
    "reported_population"),
  se_type = c("model", "sandwich"), facet = NULL, ...)
\method{confint}{mfrm_fit}(object, parm = NULL, level = 0.95,
  component = c("facets", "steps", "slopes", "person", "explanatory",
    "interactions", "population", "free"),
  se_type = c("model", "real", "sandwich", "profile"), ..., adjustment = "none")
\method{anova}{mfrm_fit}(object, ..., nested = TRUE)
\method{formula}{mfrm_fit}(x, ...)
\method{weights}{mfrm_fit}(object, ...)
\method{deviance}{mfrm_fit}(object, ...)
\method{confint}{mfrm_gtheory}(object, parm = NULL, level = 0.95, ...)
\method{logLik}{mfrm_gtheory}(object, ...)
\method{AIC}{mfrm_gtheory}(object, ..., k = 2)
\method{BIC}{mfrm_gtheory}(object, ...)
\method{nobs}{mfrm_gtheory}(object, ...)
\method{coef}{mfrm_gtheory}(object, component = c("fixed", "variance_components"), ...)
\method{as.data.frame}{mfrm_gtheory}(x, row.names = NULL, optional = FALSE,
  component = c("variance_components", "d_study", "fixed_effects"), ...)
}
\arguments{
\item{facet_contrasts, contrast_facet}{A named list of signed level weights
and the fitted facet to compare. See \code{\link{mfrm_contrasts}}.}
\item{response_id}{Optional performance identifier within person for
overlap counts in facet comparisons.}
\item{tolerance}{Optional practical band in logits for facet contrasts.
Use a nonnegative half-width or two ordered limits containing zero.}
\item{population_alternative}{Optional second MML calibration of the same
ratings to check sensitivity of facet comparisons to population assumptions.}
\item{group_contrasts}{Named arguments to \code{\link{mfrm_group_contrasts}}
for latent ability differences between two groups.}
\item{conf.level}{Deprecated alias for \code{level} in fit summaries.}
\item{nested}{Logical; request nested-model likelihood-ratio inference after eligibility checks.}
  \item{x}{A DFF result, fitted model, G-Study object, or summary.}
  \item{object}{A fitted measurement model or G-Study object.}
  \item{k}{Numeric penalty per free parameter for \code{AIC.mfrm_gtheory()}.}
  \item{row.names,optional}{Standard \code{as.data.frame()} arguments.}
  \item{digits}{Number of decimal places for printed summary tables (default \code{3L}).}
  \item{max_rows}{Maximum rows per facet or displayed step, slope or
    latent group table (default \code{12L}, \code{Inf} for all rows).
    The summary retains all rows.}
  \item{control}{Named list of numerical changes for \code{update()}.
    Use \code{maxit} or \code{reltol} for any estimator. MML also accepts
    \code{quad_points} and \code{mml_integration} (one of \code{"auto"},
    \code{"fixed"} or \code{"adaptive"}).}
  \item{evaluate}{If \code{FALSE}, return a call with the numerical
    changes recorded. The original fit must be available when evaluating it.}
  \item{newdata}{Rating conditions containing the fitted base facet columns.
    An explicit numeric \code{theta} column sets ability (\code{Theta} is an alias when it is not a model facet; conflicting columns are rejected); otherwise known person
    IDs use the primary fitted score. With no person column the default
    ability is zero. A missing ID in a supplied column gives \code{NA} for
    that row's prediction and SE unless ability is supplied explicitly.
    The warning \code{mfrm_missing_person_id} gives the affected \code{rows}.
    New, nonmissing IDs use the fitted mean under an intercept-only
    model or zero under a zero-mean model. Under a latent regression, missing
    covariates, unsupported levels and nonfinite values withhold predictions
    and SEs for the affected IDs. The warning \code{mfrm_missing_covariates}
    carries \code{ids}, \code{rows} and \code{reasons}. Supply the predictors
    in \code{person_data}. For a mix of known and new IDs the message
    \code{mfrm_new_person_reference} records the \code{rows} and \code{basis}
    of successful new-ID predictions. \code{NULL} for \code{newdata} uses
    retained rating rows. For WLE scoring, use the fitted person and
    score column names. If a name is absent, a single unassigned alias
    (\code{Person} or \code{person}, \code{Score} or \code{score}) is
    announced before use. Ambiguous aliases stop scoring. Scoring bundles
    require the original column names.}
  \item{type}{For DFF printing, \code{"contrast"} shows the usual test results.
    Use \code{"support"} for group counts and score frequencies, or
    \code{"pairwise"} for multiplicity-adjusted pairwise follow-up contrasts
    in multi-group DFF (see \code{\link{analyze_dff}}). For prediction: \code{"response"} returns expected rubric scores,
    \code{"probs"} (alias \code{"prob"}) category probabilities,
    \code{"link"} the unscaled ability-plus-facet predictor,
    \code{"fair"} stored person FairM, and \code{"eap"}/\code{"wle"}
    person score tables with \code{Person}, \code{Estimate}, \code{SE} and
    \code{Status}. Inspect status before using a score. Failed calibration
    withholds fitted scores. A \code{point_only} status retains a descriptive
    estimate with no SE, for example when weights or repeated ratings need
    review or an EAP integration check fails. Fixed abilities have no sampling
    interval. EAP scores are retrieved from the fit with
    \code{newdata = NULL}. New-data WLE requires a Person ID and a finite
    score within the fitted category support on each retained row.
    By default, repeated incoming person-facet cells with positive weight
    withhold that person's WLE and SE with status
    \code{repeated_rating_cells_require_review}. Unresolved calibration
    repeats affect all incoming scores. See \code{\link{score_mfrm_bundle}}
    for the independent-occasion setting.
    For a calibration with \code{rating_levels}, supply original grades.
    WLE scoring uses the labels of factor scores when grades are supplied
    in this form.
    Probability columns use these grades and the predicted response is their
    probability-weighted mean. Otherwise supply integer categories.
    If the calibration specifies \code{missing_codes} or \code{rating_levels}, direct WLE prediction
    uses the same recoding and roster as \code{\link{score_mfrm_bundle}}.
    Identified people with no usable ratings then have status
    \code{"no_usable_ratings"}. Without either setting, supply complete
    ratings for direct WLE prediction. A missing weight column implies unit
    weights in direct WLE prediction. Bundle scoring requires the designated
    weight column.
    Warm scoring maximizes \eqn{\log L(\theta) + \log I(\theta)/2},
    where \eqn{I} is the conditional test information. \code{Status}
    is \code{"converged"} for a resolved unique maximum. Distinct maxima
    within \eqn{10^{-10}} in log objective give \code{"multiple_maxima"}.
    This status, \code{"no_information"}, \code{"no_root"} and
    \code{"not_converged"} are returned
    with \code{NA} estimate and SE. A calibration that cannot support
    scoring also yields missing estimates and SEs with a reason in \code{Status}.
    For \code{residuals()}, \code{"response"} returns observed minus expected
    scores in the original grade units. Both \code{"pearson"} and
    \code{"standardized"} use the difference and model standard deviation
    of each rating on the category index scale used for model diagnostics.
    For \code{coef()}, selects a parameter vector. \code{"free"} returns
    numerical optimization coordinates. Check identification separately.}
  \item{person_data,facet_data}{Optional covariate tables for unseen persons or
    explanatory facet levels, using the fitted model's column definitions.}
  \item{population_reference}{Optional one-row data frame giving the complete
    predictor profile for new IDs absent from \code{person_data}. For example,
    \code{data.frame(Group = "A")} uses group A's estimated mean and includes
    uncertainty in that mean for \code{se.fit}. An invalid row already supplied
    for an ID remains withheld. Use with a population regression and person
    IDs, without explicit abilities.}
  \item{theta}{Named ability input for new \code{"response"}, \code{"link"} or
    \code{"probs"} predictions. Supply one numeric value or one per row.
    This overrides any ability column in \code{newdata}. Names, if present,
    must match the person IDs in row order. Use \code{unname(theta)} for
    intentional positional input.}
  \item{se.fit}{For \code{"response"} or \code{"link"}, return a list with
    \code{fit} and conditional structural delta-method \code{se.fit}.}
  \item{component}{Parameter block. \code{vcov(..., component = "design")}
    returns the full free-coordinate covariance, including estimated population
    coordinates. For MML, \code{"population"} in \code{vcov()} keeps the
    free coordinates including log SD, when estimated. Use
    \code{"reported_population"} for covariance on the same scale as
    \code{coef(fit, "population")}. For G-Study intervals,
    \code{"coefficients"} selects G/Phi.}
  \item{se_type}{\code{"model"} uses inverse information; \code{"sandwich"}
    uses person-clustered covariance for MML. Sandwich covariance and intervals require an MML structural or population parameter.
    \code{"real"} intervals use fit-inflated SEs for facets and persons.
    \code{"profile"} profiles selected free structural coordinates.}
  \item{adjustment}{For \code{confint()} on an MML fit, use the default
    \code{"none"} or request a sensitivity interval on the square-root
    scale (\code{"CR1S"}) or log scale (\code{"CR1p"}) with \code{component = "slopes"} and
    \code{se_type = "sandwich"}. Supply the full argument name.}
  \item{facet}{Optional facet name for covariance extraction.}
  \item{parm}{Optional parameter names or positive integer row numbers
    within the selected component. The output follows the requested order.
    Use row indices when a name matches multiple rows, as can happen when
    facet levels contain colons.}
  \item{level}{A finite scalar confidence level strictly in \eqn{(0,1)}. Conflicting component selectors and unused interval arguments are rejected.}
  \item{...}{Additional fitted models for \code{anova()}; otherwise method-specific arguments.
    See \code{\link{mfrmr_messages}} for unused arguments and \code{\link{mfrmr_migration}} for earlier behavior.}
}
\details{
\strong{Refitting the same design.}
\code{update(fit)} restarts estimation on the saved design from a current
\code{\link{fit_mfrm}} call. It reuses retained rows, weights, anchors,
step constraints, interaction policy and penalties, and transformed covariates.
Original calls and formulas
are never evaluated to reconstruct the data. Input-screening warnings
are not replayed. Automatic integration starts at the requested initial
order. The result is a new fit with refreshed diagnostics and provenance.
Use \code{update(wf$fit)} for the fit alone or
\code{\link[=update.tidymfrm]{update(wf)}} to refit the workflow.
Rerun workflow diagnostics before reporting. To change ratings, formulas,
identification, scoring or estimation method, use \code{fit_mfrm()}.
Older or batch fits without the saved design signature cannot be updated.
An earlier \code{update()} could drop the interaction penalty or reset
\code{interaction_policy} to \code{"strict"}. If the fitted controls
disagree with the saved interaction design, refit the original ratings
with \code{fit_mfrm()} before using the estimates.
Use \code{\link{mfrm_calibration_bundle}} for fixed calibration scoring.

For ordinary JML and CML rating scale models with a common step ladder,
an incomplete assignment can leave the location of a person or a missing
facet combination undetermined. An observed rating can still have a
unique fitted probability. For new data, affected response, link and
probability predictions are missing. Supplying \code{theta} fixes ability
and can change which rows are estimable. A detected lack of a finite
calibration withholds new predictions and person Fair averages.
Use \code{as.data.frame(fit, component = "person")} to check person
measures before reporting them. See \code{\link{mfrmr_messages}}.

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

If a facet location can shift without changing fitted probabilities,
the reported location and its SE are \code{NA}. Use \code{coef(fit, "facets")}
or \code{as.data.frame(fit, component = "facets")} for reporting.
The free parameter vector is for numerical work. A difference between two
levels may still be estimable. Check it with \code{\link{mfrm_contrasts}}.

For MML, \code{coef()} and \code{vcov()} warn when extracting facet
coordinates or covariance from a calibration flagged for population links.
These values remain available for diagnostics. Use \code{\link{mfrm_contrasts}}
to check a particular difference. With \code{facet_contrasts}, the fit
and workflow summaries accept a second RSM or PCM MML fit as
\code{population_alternative} for a sensitivity comparison.

For a two-group RSM latent regression,
\code{summary(fit, group_contrasts = request)} adds a \code{group_contrasts}
table. Use a named list of arguments to \code{\link{mfrm_group_contrasts}}
including \code{group}, \code{covariate}, \code{at} and \code{reference}.
Pass \code{level} and \code{se_type} (\code{"model"} or
\code{"sandwich"}) on the summary. In the request, use \code{primary} to
mark the planned comparison. The default intervals are pointwise.
With \code{adjust = "bonferroni"}, all requested rows, including withheld
ones, count toward the family size. Inspect \code{Target} and \code{Status}.
A difference at the same covariate value can differ from the difference
between group means if their covariate distributions differ.
These contrasts concern ability. For differential rater severity see
\code{\link{analyze_dff}}.

For ordinary RSM/PCM JML, \code{summary(fit, facet_contrasts = w, contrast_facet = "Rater")}
includes \code{\link{mfrm_contrasts}} output in \code{contrasts}. Pass \code{response_id},
\code{level} or \code{se_type} to qualify the comparison (\code{conf.level} is accepted as a deprecated alias).
With \code{tolerance}, the contrast table also gives the three-zone decision and its explanation.
Full \code{vcov()} is unavailable when the JML calibration has unidentified parameters,
a likelihood boundary, or an incomplete boundary audit. The raw fitted coordinates are numerical endpoints.

Printing a measurement summary reports the model, estimator, persons, ratings, convergence and inference status. The named tables, including \code{$steps} and \code{$facets}, remain accessible from the summary. Use \code{\link{format_mfrm_table}} for a publication table.

For a prespecified rater contrast in an eligible MML fit, obtain the
full rater covariance with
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

For RSM, PCM and GPCM, missing interaction cells can leave some predictions
undetermined even when all observed ratings have unique fitted probabilities.
Use \code{predict(fit, newdata)} to check the requested rows. When a
calibration shift changes a Fair average, that score is withheld from the
pass-rate denominator. See \code{\link{mfrmr_messages}}.

Interaction tables retain calibration coordinates for inspection when inference is
withheld. Wald statistics and p-values are then missing. Standard errors
are also missing except for the weak-scale review described below.
After a failed automatic quadrature check, the inline local bias table
also withholds tests and limits. For previously saved fits, use
\code{summary(fit)} to recheck the interaction table.

The likelihood observation count for MML is the number of persons. For CML
it is the number of retained rating rows. \code{nobs(fit)} gives the number
of retained rating rows. \code{BIC(fit)} and \code{BIC(logLik(fit))} use
the same likelihood count. For CML, \code{summary(fit)$overview} also
reports the numbers of informative people and ratings and BIC using each
count. Multi-fit \code{AIC()} and \code{BIC()} apply the IC eligibility
rules of \code{\link{compare_mfrm}}. Comparable fits produce one row per
input. An ineligible comparison raises an error with the reason.
Multi-fit \code{BIC()} warns when the CML ordering changes with the
sample unit. Use \code{compare_mfrm()} for the sensitivity table.
Nonfinite ordinary JML person scores at a rubric endpoint have no interval and are identified by the row-specific reason \code{extreme_person_score}.

\strong{Population parameters.}
Population extraction requires MML. On the reported scale, the SD is
in logits. Its covariance with a regression coefficient is the corresponding
log SD covariance multiplied by the estimated SD. Its variance uses the
squared multiplier. Fixed quantities have missing covariance rows and
columns. With a fully fixed distribution, \code{coef(fit, "population")}
reports the zero mean and supplied SD. In a profile interval for
\code{component = "free"}, unsupported population coordinates retain
their positions with missing bounds and the named reason
\code{population_profile_unavailable}.

For an inference-ready RSM or PCM MML fit with a fixed person distribution,
\code{confint(fit, component = "population")} returns a zero-row interval
matrix with \code{attr(result, "reason_code")} equal to
\code{"population_variance_fixed"}. With an estimated mean and supplied
SD, the \code{Pop:SD} row contains missing bounds with that named reason.
If a separate check withholds the mean interval, \code{reason_code}
retains both reasons. Specifying \code{population_formula = ~ 0}
estimates the SD and allows its interval to be extracted.

\strong{Reading GMFRM slope intervals.}
The limits in \code{confint(fit, component = "slopes")} apply to the
fitted positive slopes. In \code{tidy(fit, "slopes")}, compare the
limits with \code{estimate}. The within-family ratio
\code{relative_slope} is a point estimate. Dividing the endpoints
by an estimated \code{family_gm} would ignore its uncertainty and
covariance with the slope. Check the inference status for missing limits.

Even an inference-ready MML fit may yield intervals with below-nominal
coverage. In one four-category design with rater-specific steps and
both task and rater slopes, each of 100 people had two raters and two
tasks out of three of each. For one task slope, both model-based and
person-clustered sandwich intervals covered less often than the nominal
95 percent. Check overlap and the performance of intervals under your
own allocation before using a slope for a decision.

\strong{Sensitivity intervals for sparse GMFRM panels.}
For independent people, \code{adjustment = "CR1S"} combines a
person-clustered sandwich covariance adjustment with a square-root
delta method and a t reference distribution. This is an approximate
pointwise interval for a positive discrimination. Use it as a
preplanned comparison to ordinary limits. Check both tails and width
under your design. Coverage can be too low or too high.

Let \eqn{G} count people, \eqn{N} retained ratings, and \eqn{p} all
free parameters, including estimated population parameters. The
CR1S multiplier on the covariance is
\eqn{c = G(N-1)/((G-1)(N-p))}. For a fitted slope \eqn{a} and its
unadjusted sandwich SE \eqn{s}, form limits for \eqn{\sqrt{a}} with
SE \eqn{\sqrt{c} s/(2\sqrt{a})} and \eqn{G-1} degrees of freedom.
Square both limits only when the lower limit is positive. Otherwise
both endpoints are missing with reason \code{sqrt_lower_nonpositive}.

For \code{adjustment = "CR1p"}, multiply the person-clustered sandwich
covariance by \eqn{G/(G-p)}. Use normal quantiles on the log scale,
with SE \eqn{\sqrt{G/(G-p)} s/a}. Exponentiate both limits. Their
geometric midpoint is the fitted slope. This keeps the center on the log
scale while allowing for uncertainty in a short panel. The multiplier
can be large when the number of people is close to \eqn{p}.
These finite-sample adjustments are approximations for nonlinear MML.
Neither method is selected by the number of categories. Check both
tails, interval width and availability under the planned assignment.
If adjusted limits are nonfinite, nonpositive or indistinguishable,
both endpoints are withheld.

Inspect \code{attr(ci, "reason_code")} and \code{attr(ci, "adjustment")}.
The latter records the counts, SE multiplier, degrees of freedom and
critical value. For CR1p, \code{df = Inf} denotes a normal reference.

Use unpenalized MML with unit weights, no fixed person abilities,
no repeated person-facet cells and more people than free parameters.
Check that the design has independent replication. Both methods reject
flagged single-person dependencies and preserve inference holds.
They leave stored SEs, point estimates, ordinary tables and reports
unchanged. Report the adjusted limits separately. See the example below.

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
are excluded. Person and facet covariates reuse the calibration constants
stored by transformations such as \code{~ scale(z, scale = FALSE)}.
Refit saved models that recompute a mean on new rows or used an unsupported
\code{offset()}. See \code{\link{fit_mfrm}} for alternatives.
These are SEs of conditional model predictions, not prediction intervals for
individual ratings. An unusable calibration gives \code{NA} SEs.
\code{"link"} is the unscaled predictor; its gradient excludes steps and slopes.
For current empirical Bayes fits, shrinkage adds \code{ShrunkEstimate}
and \code{ShrunkSE} to the facet table. The latter is a plug-in posterior
SD. Coefficients, covariance, facet intervals, predictions and prediction
SEs continue to use the original calibration. Do not pair an interval
for \code{Estimate} with \code{ShrunkEstimate}. Earlier saved fits with
an \code{MLEEstimate} column may instead have overwritten the reported
locations. Their facet intervals are unavailable. Refit the original
ratings before using current extraction rules.

For person limits, first inspect \code{fit$person_intervals} and the
\code{rating_records} argument of \code{\link{fit_mfrm}}. Withheld rows
carry a named \code{reason_code} attribute on the interval matrix.
The same recording checks apply to person predictions and frozen scoring.

\strong{Measurement-model intervals.} Model and sandwich intervals are local
normal approximations. Ordinary Wald slope intervals use log-slopes and are exponentiated. The optional CR1S and CR1p procedures are described above.
For primary EAP scores the person SE is posterior SD conditional on calibration,
so the normal interval is an approximate conditional posterior summary, not a
calibration-inclusive frequentist confidence interval. Fit-inflated \code{"real"}
intervals are descriptive. Numerically ineligible calibrations are rejected.
Manual integration can leave EAP precision unverified for individual people.
Their EAP intervals, primary EAP fair scores and associated decisions are
withheld. If such an EAP supplies the predictor for a response or link,
its prediction SE is withheld too. Refit older manually integrated models
for which no person check is recorded.
For WLE, person intervals use conditional score uncertainty with calibration
parameters treated as estimated constants. They do not propagate calibration
uncertainty. MML sandwich SEs cluster scores by person; they still require
independent persons and enough informative clusters for the target parameter.
A large total number of ratings does not compensate for a facet level observed
on very few persons. Sandwich SEs do not repair biased point estimates or
guarantee small-sample coverage. Inspect interval availability separately from
the coverage properties established for the intended model and assignment.

For MML and testlet fits, if removing one person's ratings would
make a facet location unidentified under the fitted constraints,
its sandwich SE, limits and facet covariance row and column are
withheld. The \code{reason_code} attribute on the interval result
identifies the affected locations as \code{single_person_facet}.
The fitted location remains available. A difference can remain
identified even if both locations depend on the same person.
Request that difference with \code{\link{mfrm_contrasts}} to check
it directly.

MML population mean coefficients receive the same check. If one
person is indispensable, \code{single_person_regression} marks the
withheld sandwich interval. Its sandwich SE and covariance row and
column are unavailable on both the free and reported scales. The
coefficient estimate and model-based interval remain available. Check
group differences directly with \code{\link{mfrm_group_contrasts}}.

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
\code{update()} returns a new \code{mfrm_fit} or an unevaluated call.
\code{as.data.frame(fit, component = "slopes")} returns a zero-row
table with slope columns when the model has no slope block.
For \code{mfrm_fit}, \code{predict()} returns a vector, a probability
matrix, a score data frame for \code{"wle"} or \code{"eap"}, or a list
of \code{fit} and \code{se.fit} when prediction SEs are requested.
\code{coef()}, \code{vcov()}, \code{confint()}, \code{fitted()} and
\code{residuals()} return vectors or matrices. Likelihood methods give a
\code{logLik} object, scalar criteria or comparison tables. \code{nobs()}
counts retained ratings. \code{anova()} gives an \code{mfrm_comparison}.
A fit summary includes \code{overview}, \code{readiness}, fitted tables
and \code{methods_specification}. Keep these with any requested
\code{contrasts} and \code{group_contrasts}, including withheld rows.
}
\seealso{
\code{\link{fit_mfrm}}, \code{\link{tidymfrm-s3-methods}},
\code{\link{glance}}, \code{\link{tidy}}, \code{\link{augment}},
\code{\link{mfrmr_messages}}
}
\examples{
ratings <- load_mfrmr_data("example_core")
fit_rsm <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score", model = "RSM")
fit_pcm <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                    model = "PCM", step_facet = "Criterion")

# Keep the evidence for readiness. BIC uses 48 people, not 768 ratings.
s <- summary(fit_rsm)
s$overview[c("N", "Persons", "BIC_N", "BICUnit", "Converged", "InferenceReady")]
stopifnot(nobs(fit_rsm) == nrow(ratings),
          attr(logLik(fit_rsm), "nobs") == length(unique(ratings$Person)))
coef(fit_rsm, type = "facets")
# Refit the saved design. Changing scores or the model requires a new fit.
again <- update(fit_rsm)
stopifnot(identical(coef(again), coef(fit_rsm)))
update(fit_rsm, control = list(maxit = 600L), evaluate = FALSE)
# Sensitivity check for discrimination, using independent people.
gm <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
               model = "GMFRM", slope_facet = "Rater", step_facet = "Common",
               rating_min = 1, rating_max = 4, method = "MML")
ci <- confint(gm, component = "slopes", se_type = "sandwich", adjustment = "CR1S")
attr(ci, "adjustment")
attr(ci, "reason_code")
cbind(gm$slopes["Estimate"], ci)
stopifnot(attr(ci, "adjustment")$df == gm$n_person - 1L)
# Log-scale sensitivity check. The geometric midpoint is the slope.
lp <- confint(gm, component = "slopes", se_type = "sandwich", adjustment = "CR1p")
attr(lp, "adjustment")
stopifnot(all(abs(sqrt(lp[, 1] * lp[, 2]) - gm$slopes$Estimate) < 1e-8))
# Read the population SD and its SE in logits, on the same scale.
cbind(Estimate = coef(fit_rsm, "population"),
      SE = sqrt(diag(vcov(fit_rsm, component = "reported_population"))))
# Real intervals describe fit inflation. Paired differences need covariance.
confint(fit_rsm, component = "facets", se_type = "real")
vcov(fit_rsm, facet = "Rater")
# At fixed ability, the mean on the rubric equals the probability-weighted score.
condition <- data.frame(theta = 0, Rater = "R01", Criterion = "Content")
pred <- predict(fit_rsm, condition, se.fit = TRUE)
p <- predict(fit_rsm, condition, type = "probs")
pred
stopifnot(abs(pred$fit - sum(p * as.numeric(colnames(p)))) < 1e-8)
# The prediction SE measures uncertainty in this mean, not individual ratings.

# Compare common and criterion-specific steps on the same ratings.
models <- anova(fit_rsm, fit_pcm)
models
# The PCM improves likelihood here, but BIC favors the simpler RSM.
# Report the criterion used and the test's degrees of freedom.
models$lrt
}
