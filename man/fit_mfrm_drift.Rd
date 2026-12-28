\name{fit_mfrm_drift}
\alias{fit_mfrm_drift}
\alias{logLik.mfrm_drift}
\alias{AIC.mfrm_drift}
\alias{BIC.mfrm_drift}
\alias{nobs.mfrm_drift}
\title{Estimate Dynamic Multi-Wave and Markov Rater Severity Drift Models}
\description{
Estimate how each rater's severity changes from the first scoring wave.
The model integrates a common person ability over a normal distribution.
Markov modes use empirical Bayes estimation of random-walk standard
deviations with a Laplace approximation, without MCMC sampling
(generalized from Uto, 2023). The calculation uses Louis (1982) observed
information for inner parameters and Kass-Steffey (1989) propagation of
hyperparameter uncertainty for total standard errors.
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
  anchors = NULL, rating_levels = NULL)
}
\arguments{
  \item{data}{A \code{data.frame} of observed ratings across ordered waves or occasions.}
  \item{person}{Character string naming the person identifier column.}
  \item{rater}{Character string naming the rater identifier column whose severity may drift over \code{time}.}
  \item{time}{Character string naming the ordered scoring wave, session, or day column.}
  \item{score}{Name of the rubric score column. By default supply plain
    numeric integers within R's integer range. Dates and timestamps can identify occasions in
    \code{time} and are rejected as scores.}
  \item{facets}{Optional character vector of additional time-invariant non-person facets (e.g., \code{"Criterion"}).}
  \item{score_levels}{Consecutive integer rubric categories. If neither scale argument is supplied,
    the range runs from the lowest to the highest observed score.}
  \item{rating_levels}{All allowable numeric rubric grades in increasing
    order, including unused grades. For example, use \code{seq(1, 4, by = 0.5)}
    when raters choose one grade in half-point steps. Omit \code{score_levels}
    in this case. The likelihood uses ordered category indices. Means,
    step labels, expected and fair scores use the declared grades, even
    for unevenly spaced grades. Use \code{NA} for missing scores.}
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
  \item{quad_points}{Number of normal quadrature grid points for person
    integration, from 21 to 201 (default \code{81L}).}
  \item{maxit}{Maximum outer optimization iterations, from 5 to 300 (default \code{60L}).}
  \item{tol}{Relative convergence tolerance (default \code{1e-06}).}
  \item{missing}{Missing-value handling: \code{"error"} or \code{"omit"} (\code{"fail"} is accepted as a deprecated alias).}
  \item{drift_threshold}{Minimum absolute change in severity from wave 1
    (default \code{0.3}, in logits at the default logistic scale).}
  \item{flag_se_ratio}{Minimum ratio of absolute change from wave 1 to
    \code{ChangeSE} (default \code{2}). Zero disables the ratio check.}
  \item{anchors}{Optional \code{data.frame} with columns \code{Facet}, \code{Level}, and \code{Anchor} fixing time-invariant facet elements (releasing sum-to-zero on that facet) or Wave-1 rater baseline severities (fixing \code{WaveIndex == 1} in dynamic modes, or all waves in \code{"static"} mode). Anchored elements retain their supplied logit values with \code{Anchored = TRUE} (or \code{Constraint = "fixed_anchor"}), missing individual SEs/CIs, and \code{inference_status = "fixed_by_design"} in \code{tidy()}. Individual person ability anchors and direct \code{time}-facet anchors are rejected.}
}
\details{
Leading and trailing whitespace is removed from person, rater, wave
and facet labels, including factor levels and anchor labels. Labels that
then coincide identify the same level. Blank IDs follow \code{missing}.
Use a factor with levels in chronological order for named occasions.
Numeric and date values are sorted. A Markov step corresponds to one
transition in that order regardless of elapsed calendar time.
For fair scores, \code{predict(fit, ref_time = 1)} selects the first wave.
Use integer positions for numeric \code{ref_time} and character labels
to select waves by name. Supply \code{ref_raters} as rater labels.
Check \code{BridgePersons} and \code{WaveComponents} in \code{checks}.
If \code{StationaryCohortRequired} is true, population shifts can mimic
severity shifts. The data do not link all waves through shared persons.
The model treats each person's ability as constant across waves.

In the severity table, a positive \code{ChangeFromBaseline} means stricter
ratings than at wave 1. Its \code{ChangeSE} includes the covariance
between the two severities. \code{TotalSE} describes one severity.
When flags are available, a nonzero change must meet both thresholds
to trigger review. These screens provide no multiplicity adjustment or
proof of a change in practice.

For dynamic models, check \code{Observed}, \code{BaselineObserved}
and \code{BaselineAnchored} in \code{confint(fit, parm = "contrasts")}.
A model prediction and interval may exist even if the rater gave no
ratings at one endpoint. A missing follow-up or an unobserved baseline
without a fixed anchor gives \code{FlaggedDrift = NA} for the comparison.
With a fixed baseline, the comparison conditions on its supplied value.
For example, a rater who joined after training has no observed baseline.
An independent-wave prior can predict an initial severity of zero.
The resulting change does not show how that rater responded to training.

\code{Flagged} summarizes available follow-up screens per rater. It is
missing if none were available. In \code{model_summary}, compare
\code{FlaggedRaters} with \code{EvaluatedRaters}. The count of flags is
missing when no rater could be evaluated. The trajectory and its maximum
absolute change include model predictions at unobserved waves.

Report the ordering, links, rubric, drift mode, prior scales,
population constraints, quadrature checks and screening thresholds.
Distinguish uncertainty conditional on the estimated drift parameters
from total uncertainty that also accounts for their estimation.
}
\value{
An S3 object of class \code{"mfrm_drift"} supporting \code{summary()}, \code{plot()}, \code{confint()}, \code{coef()}, \code{vcov()}, \code{predict()}, \code{logLik()}, \code{AIC()}, \code{BIC()}, \code{nobs()}, \code{tidy()}, \code{glance()}, and \code{as.data.frame(x, component = ...)} (including \code{"severity"}, \code{"rater_drift"}, \code{"steps"}, \code{"facets"}, \code{"population"}, \code{"persons"}, and \code{"summary"}). \code{population_table} reports the cohort \code{Mean} and \code{SD} with \code{ConditionalSE}, \code{TotalSE}, \code{LogEstimate}, \code{LogConditionalSE}, \code{LogTotalSE}, and \code{Constraint} (\code{"estimated"} or \code{"fixed"}).
\code{model_summary} includes \code{PersonMean} and \code{PersonSD}, and \code{checks} records \code{Wave1Centered} and \code{PopSDAtBoundary}. \code{confint(..., parm = "population")} returns Wald intervals for \code{Mean} and log-normal intervals for \code{SD}. \code{logLik()} returns the marginal log-likelihood with effective degrees of freedom (\code{df_type = "effective"}) and \code{nobs = NPersons}.
Default \code{AIC()} equals \code{EffectiveAIC}. \code{BIC()} instead
penalizes each effective degree of freedom by \code{log(NPersons)}.
Multi-model comparisons require numerically ready fits with stable
quadrature and matching data signatures.

If \code{checks$NumericalReady} is false, including at a population SD
boundary, inferential SEs, \code{vcov()}, \code{FlaggedDrift},
\code{Flagged} and \code{FlaggedRaters} are unavailable.
If only \code{checks$HyperCurvaturePositive} fails, total SEs, drift
flags and drift-SD intervals are withheld. Inspect \code{ConditionalSE}
with \code{se_type = "conditional"}. A ready static model has false
drift flags by construction. Reloading earlier saved \code{"markov_homo"}
fits refreshes hyperparameter curvature and total SEs from stored
conditional components. If those components are missing, total and
hyperparameter SEs and intervals are withheld.
}
\seealso{
\code{\link{fit_mfrm}}, \code{\link{detect_anchor_drift}}, \code{\link{plot.mfrm_fit}}
}
\examples{
ratings <- load_mfrmr_data("example_core")
# Artificially rotate criteria across three waves so every person links them.
# This demonstrates the calculation, without evidence of real temporal change.
ratings$Wave <- 1L + (as.integer(factor(ratings$Person)) +
                     as.integer(factor(ratings$Criterion))) \%\% 3L

drift_fit <- fit_mfrm_drift(
  ratings,
  person = "Person",
  rater = "Rater",
  time = "Wave",
  score = "Score",
  facets = "Criterion",
  model = "RSM", score_levels = 1:4
)
drift_fit$checks[c("BridgePersons", "WaveComponents", "NumericalReady",
                   "HyperCurvaturePositive")]
s <- as.data.frame(drift_fit, component = "severity")
s[c("Rater", "Time", "Observed", "Estimate", "ChangeFromBaseline",
    "ChangeSE", "FlaggedDrift")]
drift_fit$model_summary[c("FlaggedRaters", "EvaluatedRaters", "NRaters")]
# Wave 3 is compared with wave 1. Verify the sign and the SE used for screening.
one <- s[s$Rater == "R01", ]
stopifnot(abs(one$ChangeFromBaseline[3] - (one$Estimate[3] - one$Estimate[1])) < 1e-8,
          abs(one$AbsZ[3] - abs(one$ChangeFromBaseline[3]) / one$ChangeSE[3]) < 1e-8)
plot(drift_fit, type = "trajectory")

# Fix a time-invariant criterion anchor on the logit scale
anc <- data.frame(Facet = "Criterion", Level = "Content", Anchor = 0.0)
drift_anc <- fit_mfrm_drift(
  ratings, person = "Person", rater = "Rater", time = "Wave",
  score = "Score", facets = "Criterion", model = "RSM", score_levels = 1:4, anchors = anc
)
# Content is fixed by design, so its missing SE does not indicate a failed fit.
drift_anc$facet_table
}
