\name{compare_mfrm}
\alias{compare_mfrm}
\title{Compare Model Fit, Changes in Scores or Alternative Rating Plans}
\description{
Use fits on the same ratings to ask whether a more flexible model
helps. Read \code{comparison_basis} before ranking models by AIC or BIC.
For an additive and a testlet fit, start with \code{score_summary}
to see how many people can be compared. For alternative staffing
plans, pass one D-study and read \code{comparisons}.
}
\details{
For ordinary fits, differences in AIC and BIC require the same
unpenalized MML or CML likelihood, observations, weights and compatible
integration settings. Both calibrations must be numerically eligible.
Individual criterion values may still be present when differences are
unavailable. Setting \code{nested = TRUE} requests a likelihood-ratio
test after checking that the simpler model's parameter space lies
within the larger one, including locations, steps and GPCM log slopes.

For ordinary fits, first check \code{comparison_basis$ic_comparable}.
Each delta is the criterion minus its smallest value in this set. Zero
marks the preferred fit under that criterion. AIC and BIC can favor
different models. Report the likelihood, retained rows, \code{BICUnit},
\code{BIC_N}, and the restrictions tested. Check \code{comparison_basis}
for the reason behind a missing delta or test.

For CML, \code{BIC_N} counts all retained ratings. A person with a
minimum or maximum possible total, or a single rating, has only one
possible rating pattern conditional on that total. Such rows can change
the BIC penalty without changing the conditional likelihood. For a
comparison of CML fits, \code{InformativePersons} and
\code{InformativeRatings} count people and ratings with more than one
possible pattern. \code{ExcludedPersons} and \code{ExcludedRatings}
count the remainder. These are counts of possible variation, not a
guarantee that every parameter is identified.

\code{BICInformativeRatings} and \code{BICInformativePersons} use those
alternative counts as \eqn{n} in \eqn{-2\log L + k\log n}, with the same
conditional likelihood and \eqn{k} free parameters. Check
\code{DeltaBICInformativeRatings} and \code{DeltaBICInformativePersons}
alongside \code{DeltaBIC}. Differences require comparable fits.
If the ordering changes, \code{comparison_basis$cml_bic_note} describes
the sensitivity. Report the dependence on the penalty before choosing
a model, especially when the values are close. The sensitivity check
does not determine which sample unit is appropriate for a given design.

For ordinary models, restrictions are matched by facet and level labels,
including the owner of each step and both labels of a facet pair.
Changing the factor order does not change the restrictions. The entire
sequence must be compatible. For example, a common-step model followed by
two PCM fits with different step facets does not establish a nested chain.

For RSM and PCM MML, the nesting test includes containment of person-level
mean designs and any restriction on the log SD. With centered facets, a
specified zero mean and positive SD impose two restrictions relative to a
free common mean and SD. An estimated mean with the same fixed SD imposes
one. Automatic quadrature with the same starting order can converge at
different final orders. Both fits must meet the numerical readiness checks.

For an additive and a testlet fit in either order, use the same unpenalized
RSM, PCM, or GPCM (with geometric-mean-one slopes), step structure, facet
directions (\code{positive_facets}), centering, anchors, \code{group_anchors},
and population constraints (common mean and variance, no covariates or
interactions). The retained rating rows, block identifiers, weights and
category bounds must match. Row order
can differ. Check quadrature stability for each model. Use \code{anova()}
for a wider range of likelihood comparisons. An ordinary chi-square test
for adding a variance at the zero boundary is unavailable.

Changes are the second estimate minus the first on the logit scale.
Both models use person EAPs even when the additive fit reports WLE as its
primary estimate. The SDs are posterior standard deviations conditional on
each calibration. A pair requires finite EAPs, positive finite posterior
SDs and verified integration for both EAPs. A valid WLE and its standard
error cannot establish the accuracy of the EAP. For older fits without
the required checks, refit using automatic integration.
Apply each cut to the unrounded EAP. Equality belongs to
the higher category. Crossing several cuts counts once per person in the
overall summary and once at each crossed cut. If a fit requires review or
a score is missing, the person is unavailable for this comparison.

The two models use the same ratings. Each interval describes a contrast
within one model and includes the covariance of its facet levels. No SE
or test is computed for the difference between fits. Crossing a cut
shows sensitivity to model choice and cannot establish which classification
is correct.

For a separate comparison of projected scoring plans, supply one
multivariate \code{\link{mfrm_d_study}} object with two common crossed
random facets and at least two plans. Specify \code{assumption = "normal"}
and select a \code{score} or \code{composite}. The paired delta method
uses the same raw variance component estimates in both plans. Normality
is assumed. Report the reference plan, target and confidence level.
The intervals are pointwise across plans and metrics.
}
\usage{
compare_mfrm(
  ..., labels = NULL, warn_constraints = TRUE, nested = FALSE,
  cut_scores = NULL, facet_contrasts = NULL, contrast_facet = "Rater",
  tolerance = NULL, se_type = c("model", "sandwich"), level = 0.95,
  conf.level = NULL)
}
\arguments{
  \item{...}{Two or more fitted models from \code{\link{fit_mfrm}}, or a pair
  consisting of one additive MML fit and one \code{\link{fit_mfrm_testlet}} fit.
  For scoring plans, supply a single multivariate D-study and the named
  options described in Details. \code{reference} is the baseline row of
  the design grid (default 1).}
  \item{labels}{Optional character vector of model labels.}
  \item{warn_constraints}{Logical. Warn when likelihoods differ in method, retained observations, weights, integration settings or numerical readiness, when the CML BIC ordering changes with the penalty count, or when \code{nested = TRUE} finds non-nested parameter subspaces.}
  \item{cut_scores}{Testlet comparisons require an additive fit without individual person anchors. Use \code{list(logit = 0)} to specify ability units explicitly. A fair-score list is rejected. For an additive and testlet pair only, optional strictly
  increasing finite cut scores in logits. Names can identify the cuts.}
  \item{facet_contrasts}{For the same pair, a named list of zero-sum
  weight vectors as in \code{\link{mfrm_contrasts}}. The remaining
  contrast options apply only when this list is supplied.}
  \item{contrast_facet}{Base facet for the requested contrasts.}
  \item{tolerance}{Optional symmetric half-width or two limits for reviewing
  each contrast interval. An interval inside the band gives \code{equivalent},
  one entirely outside gives \code{review}, and overlap gives \code{hold}.
  Check availability separately via the status columns.}
  \item{se_type}{Model or person-clustered sandwich SEs for contrasts.}
  \item{level}{Confidence level for pointwise facet contrast or D-study
  plan difference intervals (default \code{0.95}).}
  \item{conf.level}{Deprecated alias for \code{level} for testlet contrasts only.}
  \item{nested}{For ordinary fits only. Logical; if \code{TRUE}, verifies affine subspace containment via SVD and computes sequential chi-square likelihood-ratio tests for nested \code{MML} or \code{CML} models.}
}
\value{
An S3 object of class \code{"mfrm_comparison"} containing \code{table} (\code{Model}, \code{Family}, \code{Method}, \code{N}, \code{FreeParams}, \code{LogLik}, \code{AIC}, \code{BIC}, \code{DeltaAIC}, \code{DeltaBIC}), \code{lrt} (sequential LRT table when \code{nested = TRUE} and models are verified nested), and \code{comparison_basis}. The table also names the BIC sample size (\code{BIC_N}) and unit (\code{BICUnit}). The summary and formatted comparison omit the IC columns when methods differ.

For a testlet comparison, \code{persons} matches EAPs and posterior SDs by
person ID, \code{facets} matches estimates by facet and level, and
\code{score_summary} counts comparable and unavailable persons. A
descriptive EAP can remain visible when \code{Comparable} is false.
In that case \code{InferenceReason} gives the reason and \code{Change}
is missing. Person-specific omissions leave eligible persons, facet
comparisons and information criteria available. With cuts,
\code{classification} counts upward and downward crossings per cut, and
\code{persons} includes categories numbered from 1. When no EAP pairs are
comparable, the crossing counts and \code{Changed} are \code{NA}. With contrasts,
\code{contrasts} pairs the point estimates, SEs, intervals, and statuses.
With a tolerance, \code{DecisionChanged} is missing unless both intervals
were provided. The printed summary omits individual records.
Older standalone comparisons omit EAP changes and crossings from their
summaries when the precision checks cannot be verified. Run
\code{compare_mfrm()} again with both fits to update these results.

\code{block_design} and \code{variance_intervals} describe the testlet
fit in either argument order. These are the same tables as in its summary.
When contrasts are requested, \code{se_type} and \code{level} also
apply to these variance intervals. A missing block variance interval
does not by itself rule out a facet contrast. Check each status.

For scoring plans, the \code{mfrm_multivariate_d_comparison} object has
\code{comparisons} with \code{Difference} (scenario minus reference),
pointwise limits and \code{Status}, plus the \code{covariance} of the
estimated differences for G, Phi and relative and absolute SEM.
}
\seealso{
\code{\link{fit_mfrm}}, \code{\link{mfrmr-s3-methods}}
}
\examples{
ratings <- load_mfrmr_data("example_core")
fit_rsm <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score", model = "RSM")
fit_pcm <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                    model = "PCM", step_facet = "Criterion")

# Does allowing criterion-specific steps improve fit over common steps?
cmp <- compare_mfrm(fit_rsm, fit_pcm, labels = c("RSM", "PCM"), nested = TRUE)
stopifnot(cmp$comparison_basis$ic_comparable)
cmp$table
# The LRT compares log likelihoods. Here AIC favors PCM and BIC favors RSM.
cmp$lrt
stopifnot(abs(cmp$lrt$ChiSq - 2 * diff(cmp$table$LogLik)) < 1e-8)

# The zero-logit rule below differs from 2.50 rubric points in Get Started.
# Check the actual conversion on the same calibration before switching rules.
w <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score", fit = fit_rsm)
rule <- summary(step_mfrm_diagnose(w, cut_scores = list(fair = 2.50)))$decisions
person <- tidy(fit_rsm, "persons")
rule[c("CutFairM", "CutLogit", "PassCount", "DecisionEligible")]
person[person$term == "P039", c("term", "estimate", "fair_m")]
c(rubric = rule$PassCount, zero_logits = sum(person$estimate >= 0))
# Only use a common finite CutLogit on a matching scale. Do not round it.
# Here we deliberately choose zero logits for a different policy.
# Use the saved testlet fit for all 48 people in this data set.
# The 12-person pilot in the fit_mfrm_testlet() example uses fewer ratings.
block <- readRDS(system.file("examples", "core-testlet.rds",
                             package = "mfrmr", mustWork = TRUE))
sensitivity <- compare_mfrm(fit_rsm, block, cut_scores = list(logit = c(pass = 0)),
    facet_contrasts = list(pair = c(R01 = 1, R02 = -1)), tolerance = .30)
# EAPs can change without moving anyone across the cut.
sensitivity$score_summary
# Read the denominator first. Zero changes differs from no comparable pair.
stopifnot(sensitivity$score_summary$Comparable == 48L,
          sensitivity$score_summary$Changed == 0L,
          sensitivity$score_summary$MeanAbsChange > 0)
sensitivity$classification
sensitivity$variance_intervals
sensitivity$contrasts

# Compare four raters with two at three tasks, using the same G-study.
data("mfrmr_example_gtheory_crossed", package = "mfrmr")
g <- mfrm_g_study(mfrmr_example_gtheory_crossed,
                  scores = c("Content", "Organization"), method = "anova")
d <- mfrm_d_study(g, data.frame(Raters = c(2, 4), Tasks = 3))
plans <- compare_mfrm(d, score = "Content", reference = 1,
                      assumption = "normal", level = .90)
# A positive G difference and a negative SEM difference both favor plan 2.
plans$comparisons
}
