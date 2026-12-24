\name{fit_mfrm_drift}
\alias{fit_mfrm_drift}
\alias{logLik.mfrm_drift}
\alias{AIC.mfrm_drift}
\alias{BIC.mfrm_drift}
\alias{nobs.mfrm_drift}
\title{Estimate Dynamic Multi-Wave and Markov Rater Severity Drift Models}
\description{
Estimates non-Bayesian dynamic rater-severity drift across ordered scoring waves, sessions, or days without MCMC sampling (generalized from Uto, 2023). Integrates person abilities by normal quadrature, computes analytical Louis (1982) observed information for inner parameters, and estimates rater-specific random-walk drift standard deviations by Laplace-marginalized Empirical Bayes with Kass-Steffey (1989) hyperparameter variance propagation (\code{TotalSE} vs \code{ConditionalSE}).
}
\usage{
fit_mfrm_drift(
  data, person, rater, time, score, facets = character(),
  score_levels = NULL, model = c("PCM", "RSM"),
  drift_mode = c("markov_hetero", "markov_homo", "independent", "static"),
  eb_method = c("em_laplace", "full_laplace"), mu_sigma = -2,
  delta_sigma = 1, beta1_sd = 1, step_sd = 1,
  person_mean = NULL, person_sd = NULL,
  logistic_scale = 1, quad_points = 81L, maxit = 60L, tol = 1e-06,
  missing = c("error", "omit"), drift_threshold = 0.3, flag_se_ratio = 2,
  anchors = NULL)
}
\arguments{
  \item{data}{A \code{data.frame} of observed ratings across ordered waves or occasions.}
  \item{person}{Character string naming the person identifier column.}
  \item{rater}{Character string naming the rater identifier column whose severity may drift over \code{time}.}
  \item{time}{Character string naming the ordered scoring wave, session, or day column.}
  \item{score}{Name of a plain numeric column of integer rubric scores within
    R's integer range. Dates and timestamps can identify occasions in
    \code{time} and are rejected as scores.}
  \item{facets}{Optional character vector of additional time-invariant non-person facets (e.g., \code{"Criterion"}).}
  \item{score_levels}{Optional sorted numeric/integer vector declaring the full ordered rubric categories.}
  \item{model}{Category threshold structure: \code{"PCM"} (rater-specific step thresholds) or \code{"RSM"} (shared step thresholds).}
  \item{drift_mode}{Temporal severity specification: \code{"markov_hetero"} (rater-specific Markov drift SDs), \code{"markov_homo"} (common Markov drift SD), \code{"independent"} (unsmoothed per-wave severities), or \code{"static"} (time-invariant baseline).}
  \item{eb_method}{Hyperparameter optimization method: \code{"em_laplace"} (default) or \code{"full_laplace"}.}
  \item{mu_sigma}{Prior mean for log-drift standard deviations (default \code{-2}).}
  \item{delta_sigma}{Prior SD for log-drift standard deviations (default \code{1}).}
  \item{beta1_sd}{Prior SD for initial Wave-1 rater severities (default \code{1}).}
  \item{step_sd}{Weak regularizing prior SD on step parameters (default \code{1}).}
  \item{person_mean}{Mean of the normal person ability distribution. Default \code{NULL} freely estimates the cohort mean; supply a finite numeric scalar (e.g., \code{0}) to fix it. When \code{person_mean = NULL} and no rater anchor is supplied, Wave-1 rater severities are sum-to-zero centered so the cohort mean is identified on that origin (anchoring only a time-invariant facet does not remove the shift invariance). When Wave-1 rater anchor(s) are supplied, unanchored Wave-1 raters remain unconstrained.}
  \item{person_sd}{Standard deviation of the normal person ability distribution. Default \code{NULL} freely estimates \code{log(person_sd)} (reported on both log and SD scales with delta-method SEs and log-normal intervals); supply a finite positive scalar (e.g., \code{1}) to fix it. Pass \code{person_mean = 0, person_sd = 1} to reproduce the pre-0.4.9 fixed \eqn{N(0, 1)} specification.}
  \item{logistic_scale}{Multiplicative scale constant (default \code{1}; use \code{1.7} for normal-ogive scaling).}
  \item{quad_points}{Number of normal quadrature grid points for person integration (default \code{81L}).}
  \item{maxit}{Maximum outer optimization iterations (default \code{60L}).}
  \item{tol}{Relative convergence tolerance (default \code{1e-06}).}
  \item{missing}{Missing-value handling: \code{"error"} or \code{"omit"} (\code{"fail"} is accepted as a deprecated alias).}
  \item{drift_threshold}{Absolute logit change threshold used to flag substantive wave-to-wave drift (default \code{0.3}).}
  \item{flag_se_ratio}{Standardized \code{|Drift| / TotalSE} ratio threshold for flagging drift contrasts (default \code{2}).}
  \item{anchors}{Optional \code{data.frame} with columns \code{Facet}, \code{Level}, and \code{Anchor} fixing time-invariant facet elements (releasing sum-to-zero on that facet) or Wave-1 rater baseline severities (fixing \code{WaveIndex == 1} in dynamic modes, or all waves in \code{"static"} mode). Anchored elements retain their supplied logit values with \code{Anchored = TRUE} (or \code{Constraint = "fixed_anchor"}), missing individual SEs/CIs, and \code{inference_status = "fixed_by_design"} in \code{tidy()}. Individual person ability anchors and direct \code{time}-facet anchors are rejected.}
}
\value{
An S3 object of class \code{"mfrm_drift"} supporting \code{summary()}, \code{plot()}, \code{confint()}, \code{coef()}, \code{vcov()}, \code{predict()}, \code{logLik()}, \code{AIC()}, \code{BIC()}, \code{nobs()}, \code{tidy()}, \code{glance()}, and \code{as.data.frame(x, component = ...)} (including \code{"severity"}, \code{"rater_drift"}, \code{"steps"}, \code{"facets"}, \code{"population"}, \code{"persons"}, and \code{"summary"}). \code{population_table} reports the cohort \code{Mean} and \code{SD} with \code{ConditionalSE}, \code{TotalSE}, \code{LogEstimate}, \code{LogConditionalSE}, \code{LogTotalSE}, and \code{Constraint} (\code{"estimated"} or \code{"fixed"}); \code{model_summary} includes \code{PersonMean} and \code{PersonSD}, and \code{checks} records \code{Wave1Centered} and \code{PopSDAtBoundary}. \code{confint(..., parm = "population")} returns Wald intervals for \code{Mean} and log-normal intervals for \code{SD}. \code{logLik()} returns the marginal log-likelihood with effective degrees of freedom (\code{df_type = "effective"}) and \code{nobs = NPersons}; \code{AIC()} and \code{BIC()} match \code{EffectiveAIC} and reject unready, unstable, or mismatched-data multi-model comparisons. When \code{checks$NumericalReady} is \code{FALSE} (including when \code{checks$PopSDAtBoundary} is \code{TRUE}), inferential standard errors, \code{vcov()}, \code{FlaggedDrift}, \code{Flagged}, and \code{FlaggedRaters} are set to \code{NA} rather than finite values or \code{FALSE}/\code{0}; when hyperparameter curvature is non-positive (\code{!checks$HyperCurvaturePositive}), total SEs, drift flags, and drift-SD intervals are likewise withheld as \code{NA} while \code{ConditionalSE} (\code{se_type = "conditional"}) remains inspectable. Under \code{drift_mode = "static"}, wave drift flags are identically \code{FALSE}. Reloading earlier saved \code{"markov_homo"} fits refreshes hyperparameter curvature and total standard errors from stored conditional components (or withholds total/hyper SEs and intervals as \code{NA} if those components were removed).
}
\seealso{
\code{\link{fit_mfrm}}, \code{\link{detect_anchor_drift}}, \code{\link{plot.mfrm_fit}}
}
\examples{
ratings <- load_mfrmr_data("example_core")
ratings$Wave <- ifelse(as.integer(factor(ratings$Person)) <= 24L, "Day1", "Day2")

drift_fit <- fit_mfrm_drift(
  ratings,
  person = "Person",
  rater = "Rater",
  time = "Wave",
  score = "Score",
  facets = "Criterion",
  model = "RSM"
)
as.data.frame(drift_fit, component = "severity")
plot(drift_fit, type = "trajectory")

# Fix a time-invariant criterion anchor on the logit scale
anc <- data.frame(Facet = "Criterion", Level = "Content", Anchor = 0.0)
drift_anc <- fit_mfrm_drift(
  ratings, person = "Person", rater = "Rater", time = "Wave",
  score = "Score", facets = "Criterion", model = "RSM", anchors = anc
)
drift_anc$facet_table
}
