\name{fit_mfrm_testlet}
\alias{fit_mfrm_testlet}
\alias{mfrm_testlet_batch_fit}
\alias{print.mfrm_testlet}
\alias{summary.mfrm_testlet}
\alias{print.summary.mfrm_testlet}
\alias{coef.mfrm_testlet}
\alias{vcov.mfrm_testlet}
\alias{confint.mfrm_testlet}
\alias{logLik.mfrm_testlet}
\alias{AIC.mfrm_testlet}
\alias{anova.mfrm_testlet}
\alias{BIC.mfrm_testlet}
\alias{nobs.mfrm_testlet}
\alias{fitted.mfrm_testlet}
\alias{residuals.mfrm_testlet}
\alias{as.data.frame.mfrm_testlet}
\alias{predict.mfrm_testlet}
\title{Model dependence among ratings of the same performance}
\description{
Do scores on different criteria tend to move together when one judge
rates the same performance? Supply one row per rating and define the
shared block with \code{testlet}. Use \code{summary(fit)$overview} to
check convergence and readiness. A successful optimizer exit can still fail
the projected gradient check. Inspect \code{checks$MaxProjectedGradient} and
\code{checks$OptimizerReady} in the summary before using \code{variance_intervals} to see
how much variation the block shares, in squared logits.

Use \code{mfrm_testlet_batch_fit()} to fit several score columns on the
same assignment. With \code{return_fits = FALSE} and no callback,
check \code{InferenceReady} and \code{Reason} for each replicate.
}
\usage{
fit_mfrm_testlet(
  data, person = "Person", testlet = NULL, facets = NULL,
  score = "Score", model = c("RSM", "PCM", "GPCM"), step_facet = NULL,
  rating_min = NULL, rating_max = NULL, anchors = NULL, weight = NULL,
  fixed_population_mean = NULL, fixed_person_variance = NULL,
  fixed_testlet_variance = NULL, quad_points = 31L,
  inner_quad_points = 15L, leaf_quad_points = inner_quad_points,
  verify_quadrature = TRUE, maxit = 300L, reltol = 1e-08,
  missing = c("omit", "error"),
  on_unmatched_anchor = c("error", "warn"),
  repeated_ratings = c("review", "independent"), include_fair = TRUE,
  slope_facet = NULL, slope_type = c("full_predictor", "ability_only"),
  group_anchors = NULL, facet_interactions = NULL,
  interaction_policy = c("strict", "observed_cells"),
  positive_facets = NULL, rating_levels = NULL)

mfrm_testlet_batch_fit(
  data, score_matrix, person = "Person", testlet = NULL,
  facets = NULL, score = "Score", model = c("RSM", "PCM", "GPCM"),
  step_facet = NULL, rating_min = NULL, rating_max = NULL,
  anchors = NULL, fixed_population_mean = NULL,
  fixed_person_variance = NULL, fixed_testlet_variance = NULL,
  quad_points = 31L, inner_quad_points = 15L,
  leaf_quad_points = inner_quad_points, verify_quadrature = TRUE,
  maxit = 300L, reltol = 1e-08,
  on_unmatched_anchor = c("error", "warn"),
  repeated_ratings = c("review", "independent"), include_fair = TRUE,
  FUN = NULL, return_fits = TRUE, replicate_id = NULL,
  on_error = c("stop", "record"),
  slope_facet = NULL, slope_type = c("full_predictor", "ability_only"),
  group_anchors = NULL, facet_interactions = NULL,
  interaction_policy = c("strict", "observed_cells"),
  positive_facets = NULL, rating_levels = NULL)

\method{summary}{mfrm_testlet}(
  object, level = 0.95, se_type = c("model", "sandwich"), ...,
  facet_contrasts = NULL, contrast_facet = "Rater", response_id = NULL,
  conf.level = NULL, tolerance = NULL)

\method{anova}{mfrm_testlet}(object, ..., nested = TRUE)

\method{predict}{mfrm_testlet}(
  object, newdata = NULL,
  type = c("fair_score", "person", "log_predictive", "decision"),
  reference_plan = NULL, level = 0.95, ..., ci_level = NULL,
  cut_scores = NULL)

\method{fitted}{mfrm_testlet}(object, type = c("response", "probs"), ...)

\method{residuals}{mfrm_testlet}(
  object, type = c("response", "pearson", "standardized"), ...)

\method{confint}{mfrm_testlet}(
  object, parm = c("facets", "variance", "steps", "slopes", "interactions"),
  level = 0.95, se_type = c("model", "sandwich"), ...,
  interval = c("wald", "profile"))

\method{vcov}{mfrm_testlet}(
  object, facet = NULL, se_type = c("model", "sandwich"), ...)

\method{coef}{mfrm_testlet}(
  object,
  type = c("all", "facets", "steps", "variance", "person", "slopes",
           "interactions"), ...)

\method{as.data.frame}{mfrm_testlet}(
  x, row.names = NULL, optional = FALSE,
  component = c("facets", "variance", "person", "steps", "slopes", "interactions"), ...)
}
\arguments{
  \item{tolerance}{Optional practical tolerance in logits. Supply a nonnegative half-width or a lower and upper limit containing zero.}
\item{facet_contrasts}{Named signed comparisons to include in the summary and its printed output.}
  \item{contrast_facet}{Fixed facet to compare.}
  \item{response_id}{Optional retained performance identifier for shared-response counts.}
  \item{conf.level}{Deprecated alias for \code{level}.}
  \item{data}{A \code{data.frame} of ordinal ratings.}
  \item{score_matrix}{Integer or numeric matrix with \code{nrow(data)} rows and one column per replicate dataset for \code{mfrm_testlet_batch_fit()}.}
  \item{person}{Character string naming the examinee identifier column (default \code{"Person"}).}
  \item{testlet}{Character vector of length 1 (single random block within person, e.g. \code{"Rater"} or \code{"Task"}) or length 2 (two-stage nested random hierarchy within person, e.g. \code{c("Task", "Rater")} representing \code{Person -> Task -> Task:Rater}). Columns named in \code{testlet} may simultaneously appear in \code{facets} as fixed main effects.}
  \item{facets}{Optional character vector of fixed-effect facet column names.
    With no fixed facets, summaries and facet interval tables have zero facet rows.}
  \item{score}{Name of the rubric score column (default \code{"Score"}).
    Use plain scores as in \code{\link{fit_mfrm}} for calibration and prediction.
    Classed score matrices are also rejected in batch fits.}
  \item{model}{Category threshold structure: \code{"RSM"} (common step thresholds), \code{"PCM"} (step thresholds varying across \code{step_facet}), or \code{"GPCM"} (alias \code{"GMFRM"}; adds geometric-mean-one discrimination slopes across \code{slope_facet}).}
  \item{step_facet}{Facet column owning step thresholds when \code{model = "PCM"} (required when \code{facets} has multiple entries) or optionally when \code{model = "GPCM"}.}
  \item{slope_facet}{Character vector of one or more columns in \code{facets} whose levels receive geometric-mean-one discrimination slopes when \code{model = "GPCM"} (required when \code{facets} has multiple entries).}
  \item{slope_type}{\code{"full_predictor"} (default; scales the entire linear predictor and step thresholds) or \code{"ability_only"} (scales latent examinee and testlet abilities only).}
  \item{rating_min, rating_max}{Optional integer lower and upper rubric bounds.}
  \item{rating_levels}{All allowable numeric rubric grades in increasing
    order, including unused grades. For example, supply \code{seq(1, 4, by = 0.5)}
    when raters choose one grade in half-point steps. Omit \code{rating_min}
    and \code{rating_max} in this case. Use \code{NA} for missing scores.
    The likelihood uses category indices from zero. Supply the same original
    grades in \code{newdata}. Step labels, fitted responses, response residuals
    and fair scores use the declared grades. Decision cuts remain in logits.}
  \item{anchors}{Optional \code{data.frame} with columns \code{Facet}, \code{Level}, and \code{Anchor} fixing selected facet locations.}
  \item{positive_facets}{Optional character vector of fixed facets oriented positively (higher estimate means easier or more lenient).}
  \item{group_anchors}{Optional \code{data.frame} with columns \code{Facet}, \code{Level} (or \code{Element}), \code{Group}, and \code{GroupValue} (or \code{Value}/\code{Anchor}) imposing group-mean anchor constraints on fixed facets.}
  \item{facet_interactions}{Optional length-2 character vector or list of length-2 character vectors naming fixed facet pairs for zero-margin interaction terms.}
  \item{interaction_policy}{\code{"strict"} (default; requires every interaction cell to be observed) or \code{"observed_cells"} (builds an orthogonal residual interaction basis on observed cells only).}
  \item{weight}{Optional column name of nonnegative observation weights.
  Zero weights exclude a row. Inference and prediction require unit weights
  on retained rows. Raising a category probability to an observation weight
  generally changes the sum across possible scores.}
  \item{fixed_population_mean}{Optional fixed examinee ability mean.}
  \item{fixed_person_variance}{Optional fixed examinee ability variance (\code{>= 0}).}
  \item{fixed_testlet_variance}{Optional nonnegative variance in squared logits.
    A scalar fixes the same variance at every stage. For two stages you can
    instead supply one value per stage, with \code{NA} for a free component.
    Fixing every stage variance at zero removes all random block
    effects. The fixed facets and any specified interactions remain.}
  \item{quad_points}{Integer Gauss-Hermite quadrature order for examinee ability integration.}
  \item{inner_quad_points}{Integer Gauss-Hermite quadrature order for Level-1 testlet integration (default \code{15L}).}
  \item{leaf_quad_points}{Integer Gauss-Hermite quadrature order for Level-2 nested sub-testlet integration when \code{length(testlet) == 2L}.}
  \item{verify_quadrature}{When \code{TRUE}, checks log-likelihood, score and posterior
  moment stability by varying active axes separately and together.
  At the maximum of 243 nodes the check uses the interlaced 242-node
  rule. Other active axes use higher orders. If a free
  person or testlet variance is zero and the likelihood gradient there is
  positive beyond the convergence tolerance, the solver can re-estimate it
  and check the updated fit. Specified fixed values are retained.
  The solver also tries free variances at zero and a start with larger
  variances. A competing solution must improve the log likelihood by more
  than \eqn{10^{-4}} on a common higher-order grid. This search can take
  longer and does not guarantee a global maximum. Verified batch fits use
  independent starts across columns. A free person variance at zero or a
  parameter at its search limit can cause inference to be withheld.
  Both entry points default to \code{TRUE}. With \code{FALSE}, estimates
  and log likelihood are diagnostic only. Stability is unknown, inference
  and person scores are withheld and column order may affect batch estimates.}
  \item{maxit}{Maximum \code{L-BFGS-B} iterations per start.}
  \item{reltol}{Projected gradient convergence tolerance.}
  \item{missing}{\code{"omit"} (default) drops incomplete rows; \code{"error"} raises an error (\code{"fail"} is accepted as a deprecated alias).}
  \item{on_unmatched_anchor}{\code{"error"} (default) rejects individual
  anchors and entire anchor groups absent from retained ratings.
  \code{"warn"} warns and withholds inference in these cases.
  A partially observed group always causes an error because anchoring
  the mean of the remaining members would change the constraint.}
  \item{repeated_ratings}{\code{"review"} (default) flags duplicate rating cells across \code{(person, testlet, facets)} for review and withholds inference; \code{"independent"} declares them independent repeat occasions.
  This policy also applies within each incoming batch. Repeated retained
  cells withhold the affected person's EAP, uncertainty, decision, fair
  score and log-predictive score unless independence was declared.
  The testlet ID is part of the cell. A different grade does not
  establish a different occasion. For \code{"log_predictive"}, cells
  shared across calibration and prediction are flagged separately.}
  \item{include_fair}{Keep \code{FairM}, \code{FairLower} and \code{FairUpper}
  in the person table by default. Set to \code{FALSE} to defer this calculation
  to \code{predict()}.}
  \item{FUN}{Optional function of a single fit, called in column order even
  for failed replicates. Only its result and optional status are stored.}
  \item{return_fits}{Keep full fits by default. Use \code{FALSE} without
  \code{FUN} for a standard summary per replicate.}
  \item{replicate_id}{Unique nonempty replicate IDs in column order.
  Defaults to complete unique column names when available.}
  \item{on_error}{By default a callback error or a matrix with no valid
  columns stops the batch. Use \code{"record"} to preserve these failures
  with their IDs. Shared design and control errors can still stop the call.}
  \item{object, x}{A fitted \code{"mfrm_testlet"} object.}
  \item{newdata}{Optional \code{data.frame} of new or held-out ratings scored against frozen fixed calibration parameters.}
  \item{type}{For \code{predict()}: \code{"fair_score"} returns testlet-marginalized expected rubric scores and conditional posterior intervals on a common reference plan (for fitted examinees or \code{newdata}), \code{"person"} returns examinee EAP scores and posterior standard deviations, \code{"log_predictive"} uses numerical integration to evaluate conditional marginal log-predictive scores \eqn{\log p(y_{\mathrm{new}} \mid y_{\mathrm{obs}}, \hat{\psi})} on \code{newdata}, and \code{"decision"} classifies examinees against logit \code{cut_scores} with Gaussian posterior exceedance probabilities and a \code{summary} attribute. For \code{fitted()}: \code{"response"} or \code{"probs"}. For \code{residuals()}: \code{"response"}, \code{"pearson"}, or \code{"standardized"} (for \code{mfrm_testlet}, both \code{"pearson"} and \code{"standardized"} scale raw residuals by the marginal testlet-integrated standard deviation \eqn{\sqrt{\mathrm{Var}(Y \mid \hat{\theta})}}). For \code{coef()}: selects \code{"all"}, \code{"facets"}, \code{"steps"}, \code{"variance"}, \code{"person"}, \code{"slopes"}, or \code{"interactions"}.}
  \item{cut_scores}{Use \code{list(logit = 0)} to specify ability units explicitly. A fair-score list is rejected. Optional strictly increasing numeric vector of logit cut scores used when \code{type = "decision"}.
    If supplied, names must be nonempty and distinct after removal of
    leading and trailing whitespace. Each cut in a multiple-cut decision
    has its own \code{ProbAbove_} or \code{ProbBelow_} column. Equality enters
    the higher category by default and the lower one for lower-passes cuts.
    A numerically unresolved nonzero difference leaves the category missing
    and the decision pending at the affected cut. The probability is separate.}
  \item{interval}{For \code{confint(..., parm = "variance")}, use
    \code{"wald"} (default local normal approximation) or \code{"profile"}
    (numerical profile likelihood with a chi-square reference cutoff).
    The latter does not accept sandwich SEs.}
  \item{reference_plan}{A nonempty data frame with one row per distinct
    combination of fixed-facet levels. Supply exactly the fixed-facet columns
    and an optional finite positive numeric \code{Weight} column. The weights
    are normalized to sum to one. Omit \code{Weight} for equal weights.
    The column names \code{Weight} and \code{NormalizedWeight} are reserved.
    Use this plan for \code{type = "fair_score"} or for \code{type = "person"}
    when the fitted person table includes fair scores and \code{newdata} is
    omitted. Other predictions reject a supplied plan.
    With \code{NULL}, each fixed facet and interaction uses the mean of its
    finite estimates, step groups receive equal weights and slopes are one.}
  \item{ci_level}{Deprecated alias for \code{level}.}
  \item{level}{Two-sided interval level in \eqn{(0, 1)}. For
    \code{predict(..., type = "decision")}, this sets the certainty screen.
    The logit cut, pass/fail decision and posterior probability stay fixed.
    The two probability thresholds must be numerically distinct from
    0, 0.5 and 1.}
  \item{parm}{Parameter table for \code{confint()}: \code{"facets"}, \code{"variance"}, \code{"steps"}, \code{"slopes"}, or \code{"interactions"}. Note: \code{confint()} uses \code{parm}, whereas \code{tidy()} and \code{as.data.frame()} use \code{component}.}
  \item{se_type}{\code{"model"} uses observed information; \code{"sandwich"} uses person-clustered Huber-White covariance.}
  \item{facet}{Optional fixed-facet name for \code{vcov()}; \code{NULL} returns the covariance matrix of interior free coordinates.}
  \item{row.names, optional}{Passed to \code{as.data.frame()} conventions.}
  \item{component}{Table extracted by \code{as.data.frame()}: \code{"facets"}, \code{"variance"}, \code{"person"}, \code{"steps"}, \code{"slopes"}, or \code{"interactions"}.}
  \item{nested}{Request a likelihood-ratio test when the nesting and regularity of the two fits can be established.}
  \item{...}{Additional method arguments.}
}
\value{
\code{fit_mfrm_testlet()} returns a \code{mfrm_testlet} object.
\itemize{
\item \code{block_design} describes replication. The connectivity,
step-support and numerical checks determine whether estimation and
inference are supported. Inspect \code{readiness$ready} and
\code{readiness$reason_codes}.
\item \code{facets}, \code{steps}, optional \code{interactions} and
GPCM \code{slopes} describe the calibration. \code{variance_components}
summarizes the population and shared effects. Observed-information and
person-clustered sandwich covariances are available for eligible parameters.
\item \code{person} contains expected a posteriori (EAP) ability scores
and posterior standard deviations. Use \code{predict()} for a new
person or a different reference plan.
}

\code{mfrm_testlet_batch_fit()} returns a list of fits or one
\code{FUN} result per column, including \code{NULL} results. With
\code{return_fits = FALSE} and no callback, it returns a data frame
of fit status and diagnostics, one row per replicate.
}
\details{
\subsection{Choosing the model}{
A testlet is a set of ratings that share a random effect within one
person. For example, \code{testlet = "Rater"} estimates shared variation
across one person's marks from a judge. Include \code{"Rater"} in
\code{facets} to estimate that judge's average severity across people.
A positive shared variance alone cannot establish a halo effect.

The estimator uses marginal maximum likelihood with recursive
Gauss-Hermite quadrature in C++ for one or two nested stages.
Choose common steps (\code{"RSM"}), partial credit (\code{"PCM"}) or
generalized partial credit (\code{"GPCM"}, alias \code{"GMFRM"}).
The model supports individual \code{anchors}, \code{group_anchors} and
zero-margin \code{facet_interactions}. See Cai (2010) and Cai, Yang and
Hansen (2011) for related dimension reduction methods.

If one person's ratings are essential to identify a facet location,
the person-clustered sandwich interval is withheld with reason
\code{single_person_facet}. This check keeps the fitted mean and
facet constraints. Use \code{\link{mfrm_contrasts}} to check specific
differences, which may still have independent support.

For GPCM, the geometric mean of the slopes in each family is fixed
at one to set the scale. This constraint alone cannot establish separate
identification of the variances. Log-scale standard errors exceeding 3
flag \code{"scale_weakly_identified"}.
}
\subsection{Pre-fit design checks and nesting}{
Use \code{\link{check_mfrm_testlet_design}} before calibration to inspect
the retained groups. Both the fit and its summary provide \code{block_design}
with counts of blocks, replicated blocks and pairs of ratings at each stage.
A stage with \code{AtMinimum} passes both replication checks with at least
one count exactly two. This flag alone never withholds inference.

Shared criteria can connect the full graph even if no person was scored
by both panels. If some free facet differences can be absorbed by changes
in person locations, \code{population_assumption_linked} withholds
inference and prediction for the testlet fit. Check shared persons and
the location constraints in each panel. An anchor in just one panel
cannot link two otherwise separate rater scales. A contrast between
fixed anchors is fixed by design. Older fits are checked again when
summarized. If the retained assignments are unavailable, refit with the
original ratings. Directly reading saved fields bypasses this review.

For multiple tasks, \code{testlet = "Rater"} groups across tasks within
each person. Use \code{c("Task", "Rater")} when a rater's block is
specific to one person's task and the task also has a shared effect.
A person-by-rater variance measures shared variation within those
blocks. It does not classify raters by their use of common criteria.
}

\subsection{Convergence, quadrature verification, and variance intervals}{
The summary reports the optimizer flag \code{Converged} separately from
\code{InferenceReady}. For example, the optimizer can stop successfully at
a search limit. With exit code zero, a maximum projected gradient
of 0.0005 or more still triggers \code{optimizer_not_converged}.
For a nonzero exit code the gradient must be below 0.0001.
The information matrix is not computed when this check fails.
See \code{checks$OptimizerReady} for the combined gradient, exit
and search boundary check. \code{quadrature_not_verified} means the check was
skipped. \code{quadrature_limit_unresolved} means the final check
failed with an active axis at the order limit. Verification compares the
maximum absolute differences across the checks to numerical tolerances
of \eqn{10^{-4}} for log likelihood and \eqn{10^{-3}} for free scores and
posterior moments. These are implementation choices. A passed check
does not establish finite-sample coverage or global optimality. See \code{readiness$reason_codes} for fit-level reasons.

\code{summary(fit)$variance_intervals} reports the variance rows from
\code{confint(fit, "variance")} at the requested level and SE type.
The latter table also includes the population mean in logits. Variances
are in squared logits. \code{Fixed} marks a constraint, \code{AtBoundary}
an estimated variance of zero, and \code{AtUpperBound} an estimated
variance at the numerical upper limit (16, within \eqn{10^{-5}}).
\code{Interval} indicates a finite interval. \code{Status} explains
unavailable limits. A positive estimate with a Wald lower limit truncated
to zero can still have an interval. Use the full table or summary to check
whether other components remain available. Wald limits use a local
normal approximation. Near zero, truncation does not restore nominal
coverage.

With \code{confint(fit, "variance", interval = "profile")}, the software
fixes one component at a time and numerically reoptimizes the others.
The search rechecks quadrature at constrained estimates, including
variances that move away from zero. This can increase computation time.
If the constrained solution or its integration accuracy cannot be verified,
the interval is withheld with \code{Status = "Profile optimization failed"}
or \code{Status = "Profile quadrature unresolved"}, respectively.
The cutoff for twice the drop in log likelihood is
\code{qchisq(level, df = 1)}, including at zero. For an estimate at zero,
a successful search gives \eqn{[0, U]} with \code{Status = "Profile boundary"}.
The lower endpoint follows from the parameter constraint. The usual
chi-square approximation can fail at a boundary, and this calculation
does not adjust the cutoff for a one-sided confidence bound.
Nominal coverage is uncertain, especially in small samples.
Inspect \code{Interval} and \code{Status} for a failed search or an upper
search limit. Profile rows have no Wald SE.

Report the person and block definitions, replication counts, fixed and
estimated variances, quadrature orders and verification results. Give the
interval method and confidence level, including boundary and withheld rows.
The nominal parameter count in \code{logLik}, AIC and BIC
includes a freely estimated variance even when its estimate is zero.
A variance fixed by design contributes no parameter. The covariance
matrix uses interior coordinates only. Interpret information criteria
cautiously at nonregular boundaries.
}

\subsection{Predictions and saved fits}{
Use \code{predict(fit, type = "fair_score")} for testlet-marginalized
scores and intervals. Its \code{Estimate}, \code{Lower} and \code{Upper}
correspond to the optional person table columns at the default reference
and confidence level. The calculation approximates the conditional
ability distribution by a normal distribution with the posterior mean
and SD. It integrates over new normal block effects and transforms
normal limits on ability. Calibration uncertainty is excluded. Predictions are withheld when inference is unavailable.
For fitted examinees, \code{predict(fit, type = "person", level = .8)}
uses 80\% limits for both ability and any retained fair scores. The saved
person table retains its original default limits.

For \code{out <- predict(fit, type = "decision", cut_scores = list(logit = 0))},
read the two results separately.
\itemize{
  \item \code{Decision} is \code{Pass} when the unrounded EAP
  \code{Estimate} is at or above \code{CutLogit} for a standalone fit.
  A companion fit inherits the workflow rubric. With
  \code{decision = "lower"}, estimates at or below the cut pass.
  With \code{decision = "none"}, classification is unavailable.
  Use a logit cut for this EAP estimate, separate from a workflow
  Fair(M) cut in rating units. Inspect \code{DecisionRule} and
  the pending cases before reporting the pass rate.
  \item \code{Certainty} screens the uncertainty of the latent ability.
  \code{PassProb} approximates the posterior probability of ability on
  the passing side using a normal distribution with the fitted posterior mean
  and SD. This conditions on the fitted calibration. It does not predict
  the chance of passing a future test. At \code{CertaintyLevel = 0.95},
  \code{ClearPass} requires \code{PassProb >= ClearPassMin} (0.975) and
  \code{ClearFail} requires \code{PassProb <= ClearFailMax} (0.025).
  The thresholds are \code{(1 + level) / 2} and \code{(1 - level) / 2}.
  A person between them is \code{Borderline} and can still pass or fail.
  The 90\% screen in \code{summary()} of an ordinary MML EAP workflow
  uses the fitted posterior directly. Equal levels alone do not make
  the two calculations identical.
}
With several cuts the columns are \code{CutLogit_*}, \code{Decision_*},
\code{ProbAbove_*} (\code{ProbBelow_*} for lower-passes decisions) and
\code{Certainty_*}, with the cut label after the
underscore. Read \code{attr(out, "summary")} for each cut.
\code{DecisionEligible} counts the people with a point decision.
\code{CertaintyAvailable} counts those with a probability. When none
are available, all three certainty counts are missing.

For new data, all four prediction types keep identifiable people in order
of first appearance, even when no one has a usable rating.
A person with no complete, positive-weight rating has
\code{Status = "no_usable_ratings"}, zero observations where \code{ObsCount}
is reported, and missing values for scores, intervals, decisions and
log-predictive values. A known calibration ID alone supplies no new rating.
Each such person contributes to \code{PendingCount} at every cut and is
excluded from the pass-rate denominator. Rows without a person ID cannot
add a person to this roster. Interaction cells use the two facet levels as
coordinates. The printable \code{Cell} column may include a suffix to
distinguish otherwise identical labels.

For \code{type = "log_predictive"}, \code{InCalibration} identifies
known people. Their prediction conditions on their retained calibration
ratings. For each finite prediction, \code{CalibrationOverlap} indicates
whether any incoming rating has the same person, testlet and facet levels
as a retained calibration rating. The default \code{"review"} policy
reports \code{Status = "calibration_overlap_requires_review"} for these
people. The conditional log probability remains available for a
hypothetical new rating in that cell. With \code{"independent"}, the
overlap flag remains visible and the calculation assumes a new occasion.
Neither the cell labels nor this declaration establish that a rating was
held out. To evaluate predictive performance, separate the observations
before calibration and check the occasion records. Reusing a calibration
rating as the outcome would count it again in the joint likelihood.

With \code{newdata}, predictions check the marginal log likelihood, EAP and
posterior SD for each examinee across integration rules. The ability check
uses a standard normal midpoint grid with successively finer spacing and
wider tails. Active block rules use higher Hermite orders, or 242 at the
243-node limit. Checks vary each active axis separately and then jointly.
For known examinees both marginal likelihoods in the log predictive ratio
are checked. If any absolute change remains at least \eqn{10^{-6}} at the
refinement limit, prediction stops. This tolerance is a numerical diagnostic.

For saved fits, check \code{summary(fit)$readiness} before extracting
results. Refit objects with missing or skipped verification and older
objects that could compare a capped rule with itself. Current methods
withhold their inference and predictions. Reading the raw fields of a
serialized object bypasses these checks.
}

\subsection{Comparing models and facet locations}{
\code{\link{mfrm_contrasts}} estimates signed facet differences,
including contrasts fixed by individual or group anchors.
\code{\link{compare_mfrm}} pairs an additive fit and a testlet fit
to compare EAP scores, classifications and facet contrasts.

\code{anova()} compares fits on the same retained persons, ratings,
assignments, category ranges and weights. The comparison can include
an additive \code{"MML"} fit. A chi-square \eqn{p}-value requires
nested hierarchical fits with verified restrictions and interior free
variances. Testing a variance fixed at zero places the null on the
boundary (Self & Liang, 1987). Read \code{LRTBasis} for the reason
when a \eqn{p}-value is withheld.

Single-model information criteria are diagnostic values. Multiple-model
\code{AIC()} and \code{BIC()} require comparable retained observations,
unpenalized estimation and ready fits. The \code{InferenceReady} column
in \code{anova()} identifies fits requiring review even if a test was
not requested.
}

\subsection{Batch estimation for simulation studies}{
The batch reuses encoded assignments across columns of
\code{score_matrix}. Verified fits start independently. With quadrature
verification disabled, the previous fit may supply starting values and
inference is withheld.
The first valid column establishes the design. Omitted rubric bounds
use all valid columns. Each column first passes the same category range
check as a single fit, using only the bounds supplied by the caller.
A failed column cannot expand the range for other replicates.
Specify either \code{rating_levels} or both \code{rating_min} and
\code{rating_max} across blocks to keep unobserved categories.
Any column containing a missing, nonfinite or undeclared score returns
a failed replicate with reason \code{invalid_replicate_score}.
Without \code{rating_levels}, scores must be integers with a
rounding tolerance of \eqn{10^{-8}}. A failed replicate's summary retains
its error and readiness without reporting estimates. Extracting its
coefficients, likelihood, IC, count or table raises \code{mfrm_failed_replicate}.
With IDs or recording mode, \code{attr(result, "status")} accompanies
the list. In recording mode callback errors retain a \code{NULL} slot
and a separate \code{CallbackError}. See \code{\link{mfrm_batch_fit}}.
}
}
\references{
Wang, W.-C. and Wilson, M. (2005). The Rasch testlet model.
\doi{10.1177/0146621604271053}

Cai, L. (2010). A two-tier full-information item factor analysis model with applications.
\doi{10.1007/s11336-010-9178-0}

Cai, L., Yang, J. S. and Hansen, M. (2011). Generalized full-information item bifactor analysis.
\doi{10.1037/a0023350}

Self, S. G. and Liang, K.-Y. (1987). Asymptotic properties of maximum likelihood estimators
and likelihood ratio tests under nonstandard conditions. \doi{10.1080/01621459.1987.10478472}
}
\seealso{
\code{\link{check_mfrm_testlet_design}}, \code{\link{fit_mfrm}},
\code{\link{fit_mfrm_drift}}, \code{\link{mfrm_batch_fit}}
}
\examples{
ratings <- load_mfrmr_data("example_core")

# Check replication in a pilot with 12 people and four judges.
pilot <- ratings[ratings$Person \%in\% head(unique(ratings$Person), 12L), ]
design <- check_mfrm_testlet_design(
  pilot,
  person = "Person",
  testlet = "Rater",
  facets = c("Rater", "Criterion"),
  score = "Score"
)
design$stages
stopifnot(design$replication_ok)

# A fixed rater effect captures severity across people. The random
# block captures extra dependence among one person's ratings by that rater.
fit_t <- fit_mfrm_testlet(
  pilot,
  person = "Person",
  testlet = "Rater",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "RSM",
  rating_min = 1, rating_max = 4,
  quad_points = 11L, inner_quad_points = 7L,
  include_fair = FALSE
)
# Start with these fit checks, then inspect each variance separately.
s <- summary(fit_t)
s$overview[c("Persons", "Converged", "QuadratureStable", "InferenceReady")]
if (!fit_t$readiness$ready) print(fit_t$readiness$reason_codes)
stopifnot(nrow(design$rows) == fit_t$n_obs)

# The estimated block variance reaches zero. A missing Wald interval
# leaves uncertainty about positive values, even with adequate replication.
vi <- summary(fit_t, level = 0.90, se_type = "sandwich")$variance_intervals
vi[c("Component", "Estimate", "Fixed", "AtBoundary", "Lower", "Upper", "Status")]
\donttest{
# Check how far positive block variances remain inside the approximate
# profile interval. Keep the level at 90 percent for both methods.
pr <- confint(fit_t, "variance", interval = "profile", level = 0.90)
pr[c("Component", "Lower", "Upper", "Interval", "Status")]
}
if (fit_t$readiness$ready) {
  plan <- data.frame(Rater = c("R02", "R04"),
                     Criterion = c("Content", "Language"), Weight = c(1, 3))
  incoming <- pilot[1:2, ]
  incoming$Person <- c("new_1", "new_2")
  incoming$Score[2] <- NA
  fair <- predict(fit_t, incoming, type = "fair_score", reference_plan = plan)
  stopifnot(nrow(fair) == 2L, fair$Status[2] == "no_usable_ratings")
  # The second person remains on the roster with no score.
  print(fair[c("Person", "ObsCount", "Estimate", "Status")])
  # P001 passes because the EAP estimate reaches the 0-logit cut.
  # Change only the two-sided screen for further review.
  at_cut <- function(level) {
    predict(fit_t, type = "decision", cut_scores = list(logit = 0), level = level)
  }
  d95 <- at_cut(0.95)
  d90 <- at_cut(0.90)
  both <- rbind(d95, d90)
  print(both[both$Person == "P001",
    c("Person", "Estimate", "CutLogit", "Decision", "PassProb",
      "CertaintyLevel", "ClearPassMin", "Certainty")])
  # About 0.973 clears 0.950 but falls short of 0.975. Both rows say Pass.
  print(attr(d95, "summary"))
}
mfrm_contrasts(fit_t, list(R04_vs_R02 = c(R04 = 1, R02 = -1)), facet = "Rater")$estimates

# Compare two scoring scenarios on the same 12 people.
# In the second column, raise R04's ratings by one point up to the rubric limit.
rescored <- with(pilot, pmin(4L, Score + (Rater == "R04")))
scenarios <- mfrm_testlet_batch_fit(
  pilot, score_matrix = cbind(pilot$Score, rescored),
  testlet = "Rater", facets = c("Rater", "Criterion"),
  rating_min = 1, rating_max = 4,
  quad_points = 11L, inner_quad_points = 7L,
  include_fair = FALSE,
  FUN = function(f) list(
    ready = f$readiness$ready,
    reasons = f$readiness$reason_codes,
    R04 = with(f$facets, Estimate[Facet == "Rater" & Level == "R04"]),
    variance = f$testlet_variance
  )
)
# The two columns use the same assignments. Inspect readiness first.
vapply(scenarios, function(x) x$ready, logical(1))
vapply(scenarios, function(x) x$R04, numeric(1))
# Higher ratings should lower R04's estimated severity on this centered scale.
# This compares fitted scenarios. It does not measure temporal drift.
if (all(vapply(scenarios, function(x) x$ready, logical(1)))) {
  stopifnot(scenarios[[2]]$R04 < scenarios[[1]]$R04)
} else {
  print(lapply(scenarios, function(x) x$reasons))
}
}
