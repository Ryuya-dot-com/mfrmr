\name{classification_table}
\alias{classification_table}
\title{Forecast correct and repeatable decisions for a rating plan}
\description{
How often will decisions match the true ability category? How often
would independent repetitions of the same plan agree?
This function evaluates higher-passes logit and sum rules.
For both ordinary and companion testlet fits it rejects a rubric labeled for no decisions or
lower-passes decisions. For lower Fair(M) cutoffs in rubric units see
\code{\link{mfrm_analysis}}.
Supply a calibration, planned ratings and
cut scores. Verify the rules in \code{cuts}, then compare \code{Accuracy}
and \code{Consistency} in \code{table} near each cut. Use \code{marginal}
when you have weights for the intended population.
\code{Status} reports numerical availability. \code{SourceStatus} concerns
calibration. On its own neither establishes accuracy in the field.
Read \code{ProjectionBasis}, \code{SourceRecordStatus} and
\code{SourceRecordHold} alongside the estimates. An independent plan
requires fresh independent ratings given ability. Testlet projections
integrate the specified block effects. Shared quantiles are a sensitivity
scenario for paired totals. None establishes the actual dependence.
Consistency compares repeated classifications at the same ability,
not agreement between criteria. For a rule based on
the posterior mean (EAP), check \code{eap_normal$status} and
\code{eap_normal$decisions} before reading its separate forecast.
}
\usage{
classification_table(
  fit, rating_plan = NULL, cut_scores = 0, score_cuts = NULL,
  theta = seq(-3, 3, by = 0.5), theta_weights = NULL,
  operational_cuts = cut_scores, facets = NULL,
  readiness_policy = c("error", "review"),
  additional_plan = NULL, combined_score_cuts = NULL,
  calibration_reps = 0L, calibration_seed = NULL, shared_fraction = 0,
  severity_shift = 0)
}
\arguments{
  \item{fit}{An additive RSM, PCM or GPCM fit from \code{\link{fit_mfrm}}
  using ordinary MML or JML without interactions, or a testlet calibration
  from \code{\link{fit_mfrm_testlet}}. The default requires a ready fit.}
  \item{rating_plan}{A \code{data.frame} listing the planned facet cells (one row per rating in one examinee's assessment plan). For \code{mfrm_testlet}, include the testlet block column(s) alongside any fixed facets. Defaults to the unique observed combinations.}
  \item{cut_scores}{For an explicit ability threshold use \code{list(logit = 0)}.
  Fair-score lists are rejected. Numeric input retains its original unit.
  Sorted numeric vector of true ability cutoffs in logits.
  The argument with the same name in \code{\link{mfrm_analysis}} uses
  Fair(M) on the rubric scale.}
  \item{score_cuts}{Use \code{list(category_sum = 6)} for a zero-based
  category sum. With four ratings from 1 to 4 the same cutoff can be
  specified as \code{list(rubric_sum = 10)}. This conversion requires
  equally spaced rubric points and an exact grid point. The same options
  apply to \code{combined_score_cuts} using the total number of ratings.
  Nondecreasing integer cutoffs for Lee's decision,
  one per true cut, from 0 through the maximum category sum plus one.
  Sum zero-based category indices. For integer scales without
  \code{rating_levels}, subtract the rating minimum from each score.
  The default
  divides the attainable span evenly, then rounds to integer cutoffs.
  Changing the logit values alone leaves these cutoffs unchanged.}
  \item{theta}{Numeric vector of latent ability evaluation points.}
  \item{theta_weights}{Optional nonnegative weights matching \code{theta}
  for population indices and the joint classification matrix. Use
  \code{"fitted"} for the MML or \code{mfrm_testlet} pilot population with
  positive SD. Omit \code{theta} for an automatic grid, or supply strictly
  increasing points with at least one per true category.}
  \item{operational_cuts}{Accepts \code{list(logit = ...)}. Sorted numeric vector of operational logit ability cutoffs used by the Rudner and EAP decision rules (defaults to \code{cut_scores}).}
  \item{facets}{Optional character vector mapping \code{rating_plan} column names to model facets.}
  \item{additional_plan}{Optional data frame in the same format as
  \code{rating_plan}, containing only the new rating cells. The original
  ratings are retained. Supply an explicit initial plan when reserving
  some fitted cells for later use.}
  \item{combined_score_cuts}{Optional summed-score thresholds for the full
  plan after additional ratings. For a paired sum comparison, give both
  \code{score_cuts} and \code{combined_score_cuts}. For paired weighted
  likelihood (WLE) decisions omit both.}
  \item{calibration_reps}{Number of parametric bootstrap refits for
  \code{additional_plan}. Zero (the default) skips resampling. Positive
  values require \code{theta_weights}. Use a ready additive MML pilot
  without empirical Bayes adjustment.}
  \item{calibration_seed}{Optional nonnegative integer seed for the
  calibration bootstrap. Using a seed restores the caller's RNG state.}
  \item{shared_fraction}{Assumed fraction between 0 and 1 sharing the
  same conditional quantile for the initial and additional totals.
  Positive values require \code{additional_plan}. The default is zero.}
  \item{severity_shift}{Assumed change in severity from the pilot in
  logits. A positive value represents stricter ratings. Supply one
  unnamed number for both blocks or a vector named \code{initial} and/or
  \code{additional}. Omitted blocks use zero. A nonzero value requires
  \code{additional_plan}.}
  \item{readiness_policy}{\code{"error"} (rejects calibrations with boundary exclusions or non-convergence) or \code{"review"} (retains conditional indices tagged \code{SourceStatus = "review_required"}).}
}
\details{
\subsection{Which rule will the assessment use?}{
Separate the ability standard from the operational decision rule. For a
sum of category indices, \code{"lee_sum"} (Lee, 2010) combines the rating
probabilities by exact convolution. For a cutoff on estimated ability,
\code{"rudner_normal"} (Rudner, 2005) uses a normal approximation.
Report the method that describes the actual rule. The two forecasts
can differ even with the same ability standard.
}

\subsection{Reading accuracy and consistency}{
At each ability, \code{Accuracy} is the probability of selecting the
category defined by the true cuts. \code{Consistency} is the probability
that two independent replications of the same plan at that ability agree,
including agreement on a wrong category. It is the sum of squared category
probabilities. Check \code{ForecastFor} before reporting a number.
The row for one ability (\code{at_theta}) answers a different question
from the average across abilities (\code{weighted_population}).
For added ratings, \code{given_initial_score} conditions on the first total.
\code{RatingsPerPerson} counts initial ratings and
\code{CombinedRatingsPerPerson} includes any added ratings.
Keep \code{Method} with these forecasts to identify the decision rule.
Eight ratings from two judges cannot describe four ratings from one judge.
If dependent marks duplicate information, assuming independence can
overstate precision and understate the standard error.

With population weights, \code{classification_matrix} gives joint
probabilities. With one cut, divide the false-pass cell by the probability
of being below the true cut for a false-pass rate conditional on being
below it. This rate is undefined when the denominator is zero.
Report the plan, both decision rules, grid and population weights.
These are model forecasts conditional on the calibration.
}

\subsection{Can the EAP score reach the cut?}{
For ordinary MML with \code{person_score = "EAP"} and for
\code{mfrm_testlet}, the EAP forecast requires a common finite population
mean and a positive finite person variance. With independent ratings and
a common discrimination in the plan, response patterns with the same
category sum give the same EAP. For each attainable sum the function
integrates the posterior mean under the fitted normal prior and compares
it with \code{operational_cuts}. It adds the probabilities of all sums
assigned to each decision category. A cut above the EAP at the maximum
sum gives zero probability of a pass. The supplied \code{theta} points
and weights specify where to evaluate and average the forecast. They
do not set the EAP integration grid or replace the scoring prior.

The name \code{eap_normal} and its \code{Method} label are retained
for compatibility. Starting in 0.4.26, \code{basis = "eap_by_category_sum"}
indicates integration over discrete score outcomes. Inspect \code{status}.
When it is \code{"available"}, read \code{decisions} for the category sum,
posterior mean in logits and decision category. For a numerically
unresolved integral (\code{"eap_integration_unresolved"}) or decision
near a cut (\code{"eap_cut_unresolved"}), the EAP forecast is withheld.
A cut exactly equal to the resolved estimate enters the higher category.

With varying slopes (\code{"eap_requires_slope_patterns"}) or positive
testlet variance (\code{"eap_requires_testlet_patterns"}), the total
alone may lose information about the response pattern. The EAP forecast
is withheld even when the calibration is ready. Evaluate the scoring
rule on complete patterns, for example using
\code{\link{score_mfrm_bundle}} with a testlet calibration. The Lee and
Rudner forecasts describe separate rules. For ordinary calibrations
the frozen bundle uses WLE.
}

\subsection{GPCM and random-testlet models}{
For \code{model = "GPCM"} fits (\code{"full_predictor"} or
\code{"ability_only"}), Rudner's SEM uses discrimination-weighted Fisher
information. When supplying \code{additional_plan} under \code{GPCM}, provide
both \code{score_cuts} and \code{combined_score_cuts}.

For \code{mfrm_testlet} fits (1-stage or 2-stage nested, \code{RSM},
\code{PCM}, or \code{GPCM}), Lee's exact summed-score PMF integrates over
block random effects via the saved Gauss-Hermite quadrature rule. Effective
information \eqn{E[I_b / (1 + \sigma_b^2 I_b)]} is a Laplace approximation
whose SEM can be sensitive to large testlet variances. Check the
variance estimates and numerical integration before using the forecast.
\code{rudner_normal} assumes an approximately unbiased ability estimator.
For testlets with \code{additional_plan}, use
disjoint Level-1 testlet blocks together with explicit \code{score_cuts} and
\code{combined_score_cuts}. Parametric bootstrap resampling
(\code{calibration_reps > 0}) is unavailable for \code{mfrm_testlet}.
}

\subsection{Rating plans and cut-score conventions}{
Check \code{settings} for the number of planned ratings per person,
the observed range, \code{plan_source} and \code{score_cut_source}.
The default plan includes every observed combination once. Supply an
explicit plan when people receive only a subset. Compare the actual
\code{ScoreCut} with \code{ExpectedSumAtTrueCut} in \code{cuts}.
The latter is a model expectation and may be fractional. Set the integer
boundary from the scoring policy before comparing decisions.

For a fitted \code{rating_levels} rubric, \code{calibration$score_map}
maps original grades to the zero-based indices used for \code{score_cuts},
\code{combined_score_cuts}, \code{SumScore} and all expected sums.
For example, the grades 1, 1.5 and 2 have indices 0, 1 and 2. The
grades 1.5 and 2 yield a category sum of 3 and a raw sum of 3.5.
For unevenly spaced grades, a category sum across multiple ratings does
not generally determine the raw total. Such plans return \code{NA} for
\code{RawSum} and label bootstrap columns by \code{SumScore}. These
forecasts cannot represent a policy based on the sum of uneven grades.
}

\subsection{Population weights and integration grid}{
With \code{theta_weights = "fitted"}, each retained person contributes
equally to the mixture of normal population distributions conditional on
the pilot covariates. Without covariates this is one normal distribution.
Use this option when the pilot represents the intended population.
For a different population, supply numeric weights. Raw rating frequencies
are not ability weights.

The automatic grid divides the range from seven SDs below the smallest
mean to seven SDs above the largest into about 280 cells, with boundaries
at true cuts and extra cells for more distant cuts. It evaluates the
midpoints and assigns tail mass to the outermost cells. On a supplied
grid, cell boundaries are halfway between adjacent points except at
true category changes, where the cut is the boundary. A point on a cut
belongs to the higher category. Inspect \code{population} and check
sensitivity to grid resolution, especially with widely separated means.
}

\subsection{Paired forecasts with additional_plan}{
With \code{additional_plan}, the original ratings are retained.
By default the two totals are independent given ability. For the
\code{shared_fraction} of cases, a single uniform draw selects a quantile
of both conditional total distributions. This sensitivity analysis
preserves both marginal distributions. The fraction is an assumption,
not an estimated correlation or a proportion of reciprocal assignments.
It affects only the paired predictions. Each block still assumes
independent ratings given ability, unit weights and the stated assignment.
Dependence within a block and informative missingness can affect the forecast.

The paired forecast subtracts each block's \code{severity_shift} from
the response logit of every rating in that block. For example,
\code{severity_shift = -0.8} models a common change to more lenient
ratings, while \code{c(additional = 0.4)} makes only the new ratings
stricter. The pilot parameters, scoring rules, true categories and
population weights remain fixed. The shift is a sensitivity assumption.
The function does not estimate drift or infer it from assignment patterns.
The scenario affects only \code{additional}. In particular,
\code{additional$by_score$Probability} uses the shifted initial distribution
while the top-level \code{scores} retains the pilot distribution.

For the paired calculation alone, omitting both sum thresholds uses the
WLE at each attainable total and the unrounded \code{operational_cuts}.
Equality enters the higher category. The ordinary Lee and Rudner outputs
are unchanged. In the summed-score option, subtract the common rating
minimum from each mark before summing. Valid thresholds run from 0
through the plan's maximum category sum plus one.
}

\subsection{Calibration uncertainty bootstrap}{
With \code{calibration_reps > 0}, each replicate simulates a new pilot
from the fitted population model on the retained rating assignment and
refits that model. The refit supplies probabilities for both rating
blocks. The original decision at every initial and combined total, the
operational population grid, its weights, \code{shared_fraction} and
\code{severity_shift} stay fixed. Pilot simulation assumes conditional
independence and no operational shift. A declared halo effect
(\code{local_dependence}) or changed review of the rating records
(\code{rating_record_review_changed}) withholds this bootstrap before
the first draw. The point forecast still describes the hypothetical
plan under its stated assumptions. Check
\code{additional$calibration$summary$Reason} and \code{Attempted}.

The bootstrap assesses
uncertainty in the expected change in the error rate for the rules in
use. It excludes sampling variation in a future cohort and uncertainty
in the target population weights.

The exploratory percentile limits can have less than nominal coverage,
particularly with small pilots. A warning accompanies the results.
Do not interpret the fraction of negative draws as a posterior
probability of harm. Inspect refit failures and the assignment of the
raters and criteria in the pilot before using the forecast.
}
}
\value{
A list containing \code{table} (conditional accuracy, consistency, over/underclassification, expected sum, information, and SEM at each \code{theta}), \code{marginal} (population-weighted summary when \code{theta_weights} is supplied), \code{classification_matrix} (joint true-by-observed category probabilities), \code{cuts}, \code{probabilities}, \code{scores}, and \code{notes}.

When the EAP prior is available, \code{eap_normal} includes its own
\code{table}, \code{probabilities}, \code{marginal} and
\code{classification_matrix}, along with \code{basis}, \code{status}
and \code{decisions}. The latter is \code{NULL} without a usable sum map.

When requested, \code{additional} contains the scoring \code{method},
new \code{rating_plan}, \code{initial_decisions}, \code{combined_decisions}
and paired probabilities \code{by_theta}. With \code{theta_weights},
\code{marginal} averages over the specified population and \code{by_score}
conditions on each initial total. \code{RawSum} uses the original rating
scale and \code{SumScore} the zero-based categories. \code{Probability}
is the population probability of that initial total. A zero-mass total
has unavailable conditional probabilities. Use a fine grid and check
sensitivity near cuts for a continuous population.

\code{additional$severity_shift} records both shifts. The paired tables
report overclassification (\code{OverBefore}, \code{OverAfter}) and
underclassification (\code{UnderBefore}, \code{UnderAfter}) relative to
the true category. With one cut these are the probabilities of a false
pass and a false fail in the population or stratum being reported. Each
pair sums to its total error probability. These events are distinct from
moving up or down relative to the first decision.

\code{ErrorBefore} and \code{ErrorAfter} are probabilities of a category
different from the true one. \code{Corrected} and \code{Worsened} are
joint probabilities of moving from wrong to correct and vice versa.
\code{ErrorReduction} is their difference and can be negative.
\code{Changed} counts every move, including between two incorrect
categories. \code{Up} and \code{Down} give the direction.
\code{Status} concerns numerical availability, and \code{SourceStatus}
applies the calibration review status.

When resampling is requested, \code{additional$calibration$summary}
reports the original \code{ErrorReduction}, requested, attempted,
converged, ready and usable counts, \code{BootstrapSE}, \code{Lower95},
\code{Upper95}, \code{FractionWorse} (the fraction of usable draws
below zero) and \code{Reason}. The SE needs two usable draws. The
central percentile limits use \code{quantile(type = 6)} and require
at least 4000 draws with all refits usable and distinct endpoints.
This targets 100 expected draws per tail. Inspect \code{BootstrapStatus}.
These exploratory percentiles do not guarantee 95 percent coverage.
For unsupported pilots the point forecast is retained with a warning
and unavailable bootstrap statistics.

\code{additional$calibration$replicates} gives one row per pilot refit,
including warnings and reasons. In \code{additional$calibration$by_score}
rows are the same replicates and columns are initial raw totals.
For a fixed selected group, weight the appropriate columns by its
observed score frequencies within each replicate before taking quantiles.
These conditional draws need not have the same mean as the marginal
draw, which uses the refitted distribution of initial scores.
}
\seealso{
\code{\link{fit_mfrm}} for calibration,
\code{\link{compute_information}} for local precision,
\code{\link{mfrm_plan_comparison}} for alternative panels,
\code{\link{mfrmr_migration}} for cutoff units in earlier scripts.
}
\examples{
ratings <- load_mfrmr_data("example_core")
fit <- fit_mfrm(ratings, person = "Person", facets = c("Rater", "Criterion"),
                score = "Score")

# Eight ratings on 1 to 4 give a maximum zero-based sum of 24.
# A cutoff of 12 corresponds to 20 raw points. The true cut is 0 logits.
# Specify both rules explicitly. Moving the ability cut alone does not
# move the passing mark for the total score.
plan <- expand.grid(
  Rater = c("R01", "R02"),
  Criterion = c("Content", "Organization", "Language", "Accuracy"),
  stringsAsFactors = FALSE
)
th_grid <- seq(-3, 3, by = 0.5)
cls <- classification_table(
  fit,
  rating_plan = plan,
  cut_scores = list(logit = 0),
  score_cuts = list(category_sum = 12),
  theta = th_grid,
  theta_weights = stats::dnorm(th_grid)
)
cls$settings[c("ratings_per_person", "plan_source", "score_cut_source")]
cls$cuts[c("TrueCut", "OperationalAbilityCut", "ScoreCut", "ExpectedSumAtTrueCut")]
# Two judges each score four criteria. Compare the same rule and plan.
# At ability zero, accuracy is about 80 percent. The weighted average
# over this grid is about 88 percent. Neither describes one judge.
# Agreement includes cases where both decisions are wrong.
cols <- c("Method", "ForecastFor", "RatingsPerPerson", "Accuracy", "Consistency",
          "ProjectionBasis", "SourceRecordStatus")
cls$table[cls$table$Theta == 0 & cls$table$Method == "lee_sum", c("Theta", cols)]
cls$marginal[cls$marginal$Method == "lee_sum", cols]
cls$marginal
# Suppose each judge based four marks on one impression.
shared <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                   rating_records = list(dependence = "halo"))
hypothesis <- classification_table(shared, plan, cut_scores = list(logit = 0),
   score_cuts = list(category_sum = 12), theta = -1)
# The result describes a hypothetical independent plan only.
# Actual accuracy under shared impressions cannot be read from this row.
subset(hypothesis$table, Method == "lee_sum",
       select = c(Method, Theta, Accuracy, ProjectionBasis, SourceRecordStatus, SourceRecordHold))
# EAP uses the fitted prior. Check the highest attainable posterior mean.
cls$eap_normal[c("status", "basis", "marginal")]
tail(cls$eap_normal$decisions, 2)
high <- classification_table(fit, plan, cut_scores = list(logit = 2.25),
    score_cuts = list(category_sum = 24), theta = 4)
# Even a perfect score cannot pass this EAP cut. The sum rule can pass.
stopifnot(high$eap_normal$status == "available",
          max(high$eap_normal$decisions$Estimate) < 2.25,
          high$eap_normal$table$Accuracy == 0,
          high$table$Accuracy[high$table$Method == "lee_sum"] > 0)

# The ability grid gives the cut itself positive weight in the upper category.
# Compare false passes among everyone with false passes among those below the cut.
below <- subset(cls$classification_matrix, Method == "lee_sum" & TrueCategory == 1)
fp <- below$Probability[below$ObservedCategory == 2]
c(joint = fp, given_below = fp / sum(below$Probability))

# Add the second judge and keep the first judge's four ratings.
# Omitting both sum cuts selects WLE for this paired comparison.
th <- seq(-4.5, 4.5, by = 0.25)
extra <- classification_table(fit, plan[plan$Rater == "R01", ],
    additional_plan = plan[plan$Rater == "R02", ], theta = th,
    theta_weights = stats::dnorm(th), cut_scores = list(logit = 0))$additional
# A change can correct a decision or introduce an error.
extra$marginal[c("Method", "RatingsPerPerson", "CombinedRatingsPerPerson",
                 "Corrected", "Worsened", "Changed", "ErrorReduction")]
stopifnot(extra$method == "wle",
          with(extra$marginal, abs(ErrorReduction - (Corrected - Worsened)) < 1e-10))
extra$by_score[, c("RawSum", "Changed", "ErrorReduction")]

# Assume the pilot represents the population. Vary dependence between totals.
sensitive <- classification_table(fit, plan[plan$Rater == "R01", ],
    additional_plan = plan[plan$Rater == "R02", ],
    theta_weights = "fitted", shared_fraction = 0.5)
sensitive$additional$marginal

# Only the added judge becomes more lenient. Keep the pilot scoring rule.
drift <- classification_table(fit, plan[plan$Rater == "R01", ],
    additional_plan = plan[plan$Rater == "R02", ],
    theta_weights = "fitted", severity_shift = c(additional = -0.4))
drift$additional$marginal[, c("OverBefore", "OverAfter", "ErrorReduction")]

\donttest{
# Check whether a total supports EAP decisions under these models.
gpcm_fit <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
    model = "GPCM", slope_facet = "Criterion")
cls_gpcm <- classification_table(gpcm_fit, plan,
    cut_scores = list(logit = 0), score_cuts = list(category_sum = 12),
    theta_weights = "fitted")
cls_gpcm$marginal
cls_gpcm$eap_normal$status

testlet_fit <- fit_mfrm_testlet(ratings, "Person", "Rater",
    c("Rater", "Criterion"), "Score", model = "RSM",
    quad_points = 11L, inner_quad_points = 7L)
cls_tst <- classification_table(testlet_fit, plan, cut_scores = list(logit = 1),
    score_cuts = list(category_sum = 16), theta_weights = "fitted")
cls_tst$marginal
cls_tst$eap_normal[c("status", "marginal")]

# Inspect pilot uncertainty for the same two judges.
# Expect a warning. Nineteen refits demonstrate why limits are withheld.
# For 95 percent limits request at least 4000 refits (100 expected per tail).
# All must be usable and the endpoints must differ. Check Monte Carlo error.
boot <- classification_table(fit, plan[plan$Rater == "R01", ],
    additional_plan = plan[plan$Rater == "R02", ], theta = th,
    theta_weights = stats::dnorm(th), calibration_reps = 19L,
    calibration_seed = 41L)$additional$calibration
boot$summary
# Four scripts at 10 and six at 11, all selected for another rating.
gain <- boot$by_score[, c("10", "11")] \%*\% c(.4, .6)
usable <- gain[is.finite(gain)]
c(usable = length(usable), bootstrap_se = stats::sd(usable))
# Apply the same minimum usable count as the package for percentile limits.
if (length(usable) >= 4000L && length(usable) == length(gain)) {
  limits <- stats::quantile(usable, c(.025, .975), type = 6)
  if (diff(limits) > 0) print(limits)
}
}
}
