\name{fit_mfrm_drift}
\alias{fit_mfrm_drift}
\alias{logLik.mfrm_drift}
\alias{AIC.mfrm_drift}
\alias{BIC.mfrm_drift}
\alias{nobs.mfrm_drift}
\title{Track changes in rater severity across scoring occasions}
\description{
Has a judge become stricter since the first scoring session?
Supply ratings with person, rater and ordered occasion IDs. First read
\code{checks} for links and numerical stability. Then check
\code{ChangeIdentified} and \code{ChangeReason} in \code{severity_table}
before interpreting changes. A positive
\code{ChangeFromBaseline} indicates increased severity in logits at
the default scale.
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
  \item{beta1_sd}{Prior SD for free Wave-1 rater severities (default \code{1}). In \code{"independent"} mode this SD applies to every free wave. Later severities are centered on a supplied Wave-1 anchor for that rater, otherwise on zero.}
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
\subsection{Ordering and linking the sessions}{
Leading and trailing whitespace is removed from person, rater, wave
and facet labels, including factor levels and anchor labels. Labels that
then coincide identify the same level. Blank IDs follow \code{missing}.
Use a factor with levels in chronological order for named occasions.
Numeric and date values are sorted. A Markov step corresponds to one
transition in that order regardless of elapsed calendar time.
The model uses the supplied labels. Verify their chronology in the
scoring records. Artificial groups can demonstrate the calculation but
cannot show actual changes in scoring behavior.
For fair scores, \code{predict(fit, ref_time = 1)} selects the first wave.
Use integer positions for numeric \code{ref_time} and character labels
to select waves by name. Supply \code{ref_raters} as rater labels.
These reference arguments apply only to fair scores without \code{newdata}.
Supply \code{newdata} to predict at a specified \code{ability}.
Check \code{BridgePersons} and \code{WaveComponents} in \code{checks}.
If \code{StationaryCohortRequired} is true, population shifts can mimic
severity shifts. The data do not link all waves through shared persons.
The model treats each person's ability as constant across waves.

If the same people improve between sessions, this assumption may
attribute part of that improvement to the raters. For a study of
training, consider rescoring unchanged performances at each occasion.
See \code{\link{mfrm_change_design}} for planned two-occasion contrasts.
}

\subsection{Can the assignments separate task difficulty from severity?}{
Even when every person links the waves, one judge may score only
task A at baseline and only task B later, while another judge does the
reverse. The same response probabilities can arise from opposite changes
in severity or from unequal task difficulties. A prior can favor one
explanation. Numerical convergence cannot settle the choice.

Compare \code{checks$LocationRank} with \code{checks$LocationColumns}.
Before applying the drift priors the fit checks the observed assignment
of raters, waves and fixed facets, with the actual anchors, centering
constraints and population mean specification. A rank deficiency need
not affect every change. A judge scoring the same task in both waves
may have an estimable change even if the two severities are confounded
with task difficulty. Inspect \code{SeverityIdentified} separately from
\code{ChangeIdentified}. These checks address location aliases under the
specified population model. They do not establish cohort stability,
adequate precision or nominal coverage.

\code{checks$AliasedChanges} counts confounded comparisons with supported
endpoints. For these changes, \code{ChangeReason} is
\code{"location_confounded"}. The point prediction remains visible,
but \code{ChangeSE}, conditional SE, intervals and flags are missing.
For affected severity and fixed facet estimates the fit also withholds
intervals. An older fit with free fixed facets but no assignment check
reports \code{"location_design_unknown"}. Refit the original ratings.
In \code{tidy(fit)} read \code{change_identified} and \code{change_reason}
alongside the separate inference status for severity.

Cross tasks within raters and waves, or use independently justified
anchors. Prediction for an observed combination can still be possible
when the separate effects cancel. The fit withholds a fair score if its
reference locations depend on a confounded effect. Check the intended
combination of rater, task and occasion before predicting new scores.
}

\subsection{Which changes warrant review?}{
\code{ChangeSE} includes the covariance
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

}

\subsection{Estimation and reporting}{
The model integrates a common person ability over a normal distribution.
Markov modes use empirical Bayes estimation of random-walk standard
deviations with a Laplace approximation, without MCMC sampling
(generalized from Uto, 2023). The calculation uses Louis (1982) observed
information for inner parameters and Kass-Steffey (1989) propagation of
hyperparameter uncertainty for total standard errors.

Report the ordering, links, rubric, drift mode, prior scales,
population constraints, quadrature checks and screening thresholds.
Distinguish uncertainty conditional on the estimated drift parameters
from total uncertainty that also accounts for their estimation.
These empirical Bayes intervals describe uncertainty under the fitted
random walk. Shrinkage toward zero can give less than nominal coverage for
a large fixed change even with a fully identified design. For example,
in 200 simulated two-wave panels with 96 people, two raters, counterbalanced
tasks of equal difficulty, four categories and fixed changes of +1.5 and
-1.5 logits, the nominal 95 percent intervals covered 180 and 178 changes,
respectively. Validate coverage at changes relevant to the intended use.
Confirm flags with independent ratings before acting on them.

\code{confint(fit, "contrasts")} compares each fitted wave with baseline.
A negative estimate means lower fitted severity and a higher expected
rating for the same performance, holding everything else fixed. Check
\code{IncludesZero} before describing its direction. This column reports
whether the requested interval contains zero. It is missing for
unavailable intervals and static changes fixed at zero. This check is
separate from the screening thresholds. An interval containing zero
does not establish stability.

\code{IntervalBasis} (also \code{ChangeBasis} in the severity table)
identifies the model behind each row, including
withheld rows. It is \code{empirical_bayes} for either Markov model,
\code{independent_normal} for separate waves with normal severity priors,
or \code{fixed_zero} when a static model imposes no change.
\code{SEType = "conditional"} treats the fitted hyperparameters as fixed.
It does not condition on person totals. Total SEs propagate uncertainty
in the hyperparameters approximately but retain shrinkage of the estimate.
Neither interval forecasts a future increment. The limits for
\code{drift_sd} concern the increment standard deviation.

For a prespecified fixed two-wave severity difference with stable
references, see the joint RSM example in \code{\link{mfrm_change_design}}.
Choose the target before screening raters.
}
}
\value{
An S3 object of class \code{"mfrm_drift"} supporting \code{summary()}, \code{plot()}, \code{confint()}, \code{coef()}, \code{vcov()}, \code{predict()}, \code{logLik()}, \code{AIC()}, \code{BIC()}, \code{nobs()}, \code{tidy()}, \code{glance()}, and \code{as.data.frame(x, component = ...)} (including \code{"severity"}, \code{"rater_drift"}, \code{"steps"}, \code{"facets"}, \code{"population"}, \code{"persons"}, and \code{"summary"}). \code{population_table} reports the cohort \code{Mean} and \code{SD} with \code{ConditionalSE}, \code{TotalSE}, \code{LogEstimate}, \code{LogConditionalSE}, \code{LogTotalSE}, and \code{Constraint} (\code{"estimated"} or \code{"fixed"}).
\code{model_summary} includes \code{PersonMean} and \code{PersonSD}, and \code{checks} records \code{Wave1Centered} and \code{PopSDAtBoundary}. \code{confint(..., parm = "population")} returns Wald intervals for \code{Mean} and log-normal intervals for \code{SD}. \code{logLik()} returns the marginal log-likelihood with effective degrees of freedom (\code{df_type = "effective"}) and \code{nobs = NPersons}.
Default \code{AIC()} equals \code{EffectiveAIC}. \code{BIC()} instead
penalizes each effective degree of freedom by \code{log(NPersons)}.
Multi-model comparisons require numerically ready fits with stable
quadrature and matching data signatures.

For \code{tidy(fit, "rater_drift")}, \code{net_drift_se} uses the
selected \code{se_type} for the last wave relative to baseline.
The drift-SD limits refer to the hyperparameter.
For Markov fits, \code{checks$EMConverged} refers to the EM iterations.
With \code{eb_method = "full_laplace"}, \code{LaplaceConverged} records
the final BFGS result and determines \code{OuterConverged}.
Unused stages are recorded as \code{NA}.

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
\code{\link{mfrm_change_design}} for a planned two-occasion contrast,
\code{\link{detect_anchor_drift}} to review anchors,
\code{\link{plot.mfrm_fit}} for trajectories,
\code{\link{mfrmr_migration}} to reproduce older population constraints.
}
\examples{
ratings <- load_mfrmr_data("example_core")
# Artificially rotate criteria across three waves so every person links them.
# This demonstrates the calculation, without evidence of real temporal change.
index <- 1L + (as.integer(factor(ratings$Person)) +
               as.integer(factor(ratings$Criterion))) \%\% 3L
ratings$Wave <- factor(index, levels = 1:3, labels = paste("Artificial", 1:3))

drift_fit <- fit_mfrm_drift(
  ratings,
  person = "Person",
  rater = "Rater",
  time = "Wave",
  score = "Score",
  facets = "Criterion",
  model = "RSM", score_levels = 1:4
)
# All 48 people link the waves in this example.
drift_fit$checks[c("BridgePersons", "WaveComponents", "StationaryCohortRequired",
                   "LocationRank", "LocationColumns", "AliasedChanges",
                   "NumericalReady", "QuadratureStable", "HyperCurvaturePositive")]
s <- as.data.frame(drift_fit, component = "severity")
s[c("Rater", "Time", "Observed", "Estimate", "ChangeFromBaseline",
    "ChangeIdentified", "ChangeReason", "ChangeSE", "FlaggedDrift")]
drift_fit$model_summary[c("FlaggedRaters", "EvaluatedRaters", "NRaters")]
# Check assignment support as well as ratings at both endpoints.
ci <- confint(drift_fit, parm = "contrasts")
ci[ci$Rater == "R01", c("Time", "Observed", "BaselineObserved",
                         "ChangeIdentified", "ChangeReason", "IntervalBasis",
                         "Estimate", "Lower", "Upper", "IncludesZero")]
# The negative estimate for Artificial 3 would raise expected scores for
# the same performance. The interval includes zero and both directions.
# Artificial waves tell us nothing about R01's actual behavior over time.
# These empirical Bayes limits describe fitted waves only.
stopifnot(ci$IncludesZero[ci$Rater == "R01" & ci$Time == "Artificial 3"],
          all(ci$IntervalBasis == "empirical_bayes"),
          all(ci$ChangeIdentified), drift_fit$checks$AliasedChanges == 0L)

# Verify the sign and the SE used for screening.
one <- s[s$Rater == "R01", ]
stopifnot(abs(one$ChangeFromBaseline[3] - (one$Estimate[3] - one$Estimate[1])) < 1e-8,
          abs(one$AbsZ[3] - abs(one$ChangeFromBaseline[3]) / one$ChangeSE[3]) < 1e-8)
plot(drift_fit, type = "contrasts", palette = "viridis")

# Fix a time-invariant criterion anchor on the logit scale
anc <- data.frame(Facet = "Criterion", Level = "Content", Anchor = 0.0)
drift_anc <- fit_mfrm_drift(
  ratings, person = "Person", rater = "Rater", time = "Wave",
  score = "Score", facets = "Criterion", model = "RSM", score_levels = 1:4, anchors = anc
)
# Content is fixed by design, so its missing SE does not indicate a failed fit.
drift_anc$facet_table
}
