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
\alias{as.data.frame.mfrm_testlet}
\alias{predict.mfrm_testlet}
\title{Estimate 1-Stage and 2-Stage Hierarchical Random-Testlet MFRM Calibrations}
\description{
Estimates many-facet Rating Scale (\code{"RSM"}) and Partial Credit (\code{"PCM"}) models by marginal maximum likelihood with one nested person-block random effect (for example \code{testlet = "Rater"} for within-performance rater halo or \code{testlet = "Task"} for prompt/essay dependence) or a two-stage hierarchical tree of nested random effects (for example \code{testlet = c("Task", "Rater")}), using recursive Cai-Yang-du Toit (2011) dimension-reduced Gauss-Hermite quadrature in C++. \code{mfrm_testlet_batch_fit()} reuses pre-encoded hierarchical assignment structures and, when verification is off, warm-starts across columns of \code{score_matrix} for simulation studies.
}
\usage{
fit_mfrm_testlet(
  data, person = "Person", testlet = NULL, facets = NULL,
  score = "Score", model = c("RSM", "PCM"), step_facet = NULL,
  rating_min = NULL, rating_max = NULL, anchors = NULL, weight = NULL,
  fixed_population_mean = NULL, fixed_person_variance = NULL,
  fixed_testlet_variance = NULL, quad_points = 31L,
  inner_quad_points = 15L, leaf_quad_points = inner_quad_points,
  verify_quadrature = TRUE, maxit = 300L, reltol = 1e-08,
  missing = c("omit", "fail"),
  on_unmatched_anchor = c("error", "warn"),
  repeated_ratings = c("review", "independent"), include_fair = FALSE)

mfrm_testlet_batch_fit(
  data, score_matrix, person = "Person", testlet = NULL,
  facets = NULL, score = "Score", model = c("RSM", "PCM"),
  step_facet = NULL, rating_min = NULL, rating_max = NULL,
  anchors = NULL, fixed_population_mean = NULL,
  fixed_person_variance = NULL, fixed_testlet_variance = NULL,
  quad_points = 21L, inner_quad_points = 15L,
  leaf_quad_points = inner_quad_points, verify_quadrature = FALSE,
  maxit = 250L, reltol = 1e-07,
  on_unmatched_anchor = c("error", "warn"),
  repeated_ratings = c("review", "independent"), include_fair = FALSE,
  FUN = NULL)

\method{summary}{mfrm_testlet}(object, level = 0.95, se_type = c("model", "sandwich"), ...,
  facet_contrasts = NULL, contrast_facet = "Rater", response_id = NULL,
  conf.level = level, tolerance = NULL)

\method{anova}{mfrm_testlet}(object, ..., nested = TRUE)

\method{predict}{mfrm_testlet}(
  object, newdata = NULL,
  type = c("fair_score", "person", "log_predictive"),
  reference_plan = NULL, ci_level = 0.95, ...)

\method{confint}{mfrm_testlet}(
  object, parm = c("facets", "variance", "steps"),
  level = 0.95, se_type = c("model", "sandwich"), ...)

\method{vcov}{mfrm_testlet}(
  object, facet = NULL, se_type = c("model", "sandwich"), ...)

\method{coef}{mfrm_testlet}(
  object, type = c("all", "facets", "steps", "variance", "person"), ...)

\method{as.data.frame}{mfrm_testlet}(
  x, row.names = NULL, optional = FALSE,
  component = c("facets", "variance", "person", "steps"), ...)
}
\arguments{
  \item{tolerance}{Optional practical tolerance in logits. Supply a nonnegative half-width or a lower and upper limit containing zero.}
\item{facet_contrasts}{Named signed comparisons to include in the summary and its printed output.}
  \item{contrast_facet}{Fixed facet to compare.}
  \item{response_id}{Optional retained performance identifier for shared-response counts.}
  \item{conf.level}{Confidence level for the summary intervals, including contrasts. Defaults to \code{level}.}
  \item{data}{A \code{data.frame} of ordinal ratings.}
  \item{score_matrix}{Integer or numeric matrix with \code{nrow(data)} rows and one column per replicate dataset for \code{mfrm_testlet_batch_fit()}.}
  \item{person}{Character string naming the examinee identifier column (default \code{"Person"}).}
  \item{testlet}{Character vector of length 1 (single random block within person, e.g. \code{"Rater"} or \code{"Task"}) or length 2 (two-stage nested random hierarchy within person, e.g. \code{c("Task", "Rater")} representing \code{Person -> Task -> Task:Rater}). Columns named in \code{testlet} may simultaneously appear in \code{facets} as fixed main effects.}
  \item{facets}{Optional character vector of fixed-effect facet column names.}
  \item{score}{Character string naming the integer rubric score column (default \code{"Score"}).}
  \item{model}{Category threshold structure: \code{"RSM"} (common step thresholds) or \code{"PCM"} (step thresholds varying across \code{step_facet}).}
  \item{step_facet}{Facet column owning step thresholds when \code{model = "PCM"}.}
  \item{rating_min, rating_max}{Optional integer lower and upper rubric bounds.}
  \item{anchors}{Optional \code{data.frame} with columns \code{Facet}, \code{Level}, and \code{Anchor} fixing selected facet locations.}
  \item{weight}{Optional column name of nonnegative observation weights.}
  \item{fixed_population_mean}{Optional fixed examinee ability mean.}
  \item{fixed_person_variance}{Optional fixed examinee ability variance (\code{>= 0}).}
  \item{fixed_testlet_variance}{Optional fixed testlet variance (nonnegative scalar, or length-2 vector for two-stage models where \code{NA} leaves one stage free; \code{0} recovers ordinary additive MML).}
  \item{quad_points}{Integer Gauss-Hermite quadrature order for examinee ability integration.}
  \item{inner_quad_points}{Integer Gauss-Hermite quadrature order for Level-1 testlet integration (default \code{15L}).}
  \item{leaf_quad_points}{Integer Gauss-Hermite quadrature order for Level-2 nested sub-testlet integration when \code{length(testlet) == 2L}.}
  \item{verify_quadrature}{When \code{TRUE}, checks log-likelihood, score and posterior
  moment stability at higher quadrature orders on active axes. If a free
  person or testlet variance is zero and the likelihood gradient there is
  positive beyond the convergence tolerance, the solver can re-estimate it
  and check the updated fit. Specified fixed values are retained.
  The solver also tries free variances at zero and a start with larger
  variances. A competing solution must improve the log likelihood by more
  than \eqn{10^{-4}} on a common higher-order grid. This search can take
  longer and does not guarantee a global maximum. Verified batch fits use
  independent starts across columns. A free person variance at zero or a
  parameter at its search limit can cause inference to be withheld.
  Verification defaults to \code{TRUE} for \code{fit_mfrm_testlet()} and
  \code{FALSE} for \code{mfrm_testlet_batch_fit()}.}
  \item{maxit}{Maximum \code{L-BFGS-B} iterations per start.}
  \item{reltol}{Projected gradient convergence tolerance.}
  \item{missing}{\code{"omit"} (default) drops incomplete rows; \code{"fail"} raises an error.}
  \item{on_unmatched_anchor}{\code{"error"} (default) rejects anchor rows whose levels are absent from retained ratings; \code{"warn"} warns and withholds inference.}
  \item{repeated_ratings}{\code{"review"} (default) flags duplicate rating cells across \code{(person, testlet, facets)} for review and withholds inference; \code{"independent"} declares them independent repeat occasions.}
  \item{include_fair}{Set to \code{TRUE} to include \code{FairM},
  \code{FairLower} and \code{FairUpper} in the person table as in earlier
  fits. The default defers this calculation to \code{predict()}.}
  \item{FUN}{Optional function of a single fit, called in column order even
  for failed replicates. Only its result is stored. A function error stops
  the batch. Use \code{NULL} to keep all fits.}
  \item{object, x}{A fitted \code{"mfrm_testlet"} object.}
  \item{newdata}{Optional \code{data.frame} of new or held-out ratings scored against frozen fixed calibration parameters.}
  \item{type}{For \code{predict()}: \code{"fair_score"} returns testlet-marginalized expected rubric scores and conditional posterior intervals on a common reference plan (for fitted examinees or \code{newdata}), \code{"person"} returns examinee EAP scores and posterior standard deviations, and \code{"log_predictive"} evaluates exact conditional marginal log-predictive scores \eqn{\log p(y_{\mathrm{new}} \mid y_{\mathrm{obs}}, \hat{\psi})} on \code{newdata}. For \code{coef()}: selects \code{"all"}, \code{"facets"}, \code{"steps"}, \code{"variance"}, or \code{"person"}.}
  \item{reference_plan}{Optional \code{data.frame} specifying fixed-facet combinations (and optional \code{Weight}) for \code{type = "fair_score"}; \code{NULL} evaluates at the centered reference origin.}
  \item{ci_level, level}{Two-sided interval confidence level in \eqn{(0, 1)}.}
  \item{parm}{Parameter table for \code{confint()}: \code{"facets"}, \code{"variance"}, or \code{"steps"}.}
  \item{se_type}{\code{"model"} uses observed information; \code{"sandwich"} uses person-clustered Huber-White covariance.}
  \item{facet}{Optional fixed-facet name for \code{vcov()}; \code{NULL} returns the covariance matrix of interior free coordinates.}
  \item{row.names, optional}{Passed to \code{as.data.frame()} conventions.}
  \item{component}{Table extracted by \code{as.data.frame()}: \code{"facets"}, \code{"variance"}, \code{"person"}, or \code{"steps"}.}
  \item{nested}{Request a likelihood-ratio test when the nesting and regularity of the two fits can be established.}
  \item{...}{Additional method arguments.}
}
\value{
\code{fit_mfrm_testlet()} returns an S3 object of class \code{"mfrm_testlet"} containing calibrated \code{facets}, \code{steps}, \code{variance_components}, \code{person} EAP scores and posterior standard deviations, observed-information and person-clustered sandwich covariances, design connectivity and step-support audits, and numerical readiness checks (\code{readiness$ready}). \code{mfrm_contrasts()} accepts \code{"mfrm_testlet"} objects directly for signed facet comparisons under the fitted testlet model. \code{\link{compare_mfrm}} pairs an additive fit and a testlet fit to examine changes in EAP scores, classifications and facet contrasts. \code{anova()} compares fits on the same retained persons, ratings, assignments, category ranges and weights. The comparison can include an additive \code{"MML"} fit. A chi-square \eqn{p}-value requires nested hierarchical fits with verified restrictions and interior free variances. Testing a variance fixed at zero places the null on the boundary (Self & Liang, 1987). The \code{LRTBasis} column records the reason when a \eqn{p}-value is withheld. \code{mfrm_testlet_batch_fit()} returns a list of \code{"mfrm_testlet"} objects or, if \code{FUN} is supplied, one function result per column, including any \code{NULL} results.
}
\details{
Use \code{\link{check_mfrm_testlet_design}} before calibration to inspect
the retained groups. Both the fit and its summary provide \code{block_design}
with counts of blocks, replicated blocks and pairs of ratings at each stage.

The summary reports the optimizer flag \code{Converged} separately from
\code{InferenceReady}. For example, the optimizer can stop successfully at
a search limit. See \code{readiness$reason_codes} for fit-level reasons.
A stage with \code{AtMinimum} passes both replication checks with at least
one count exactly two. This flag alone never withholds inference.

\code{summary(fit)$variance_intervals} reports the variance rows from
\code{confint(fit, "variance")} at the requested level and SE type.
The latter table also includes the population mean in logits. Variances
are in squared logits. \code{Fixed} marks a constraint, \code{AtBoundary}
an estimated variance of zero, and \code{AtUpperBound} an estimated
variance at the numerical upper limit (16, within \eqn{10^{-5}}).
\code{Interval} indicates a finite interval. \code{Status} explains
unavailable limits. A positive estimate with a Wald lower limit truncated
to zero can still have an interval. Use the full table or summary to check
whether other components remain available.

Use \code{predict(fit, type = "fair_score")} for testlet-marginalized
scores and intervals. Its \code{Estimate}, \code{Lower} and \code{Upper}
correspond to the optional person table columns at the default reference
and confidence level. Predictions are withheld when inference is unavailable.

For batch estimation the first column must be valid to establish the
shared design and rating range. A later column containing a missing,
nonfinite, noninteger or out-of-range score returns a failed replicate
with reason \code{invalid_replicate_score}. Integer scores allow a
rounding tolerance of \eqn{10^{-8}}. A failed replicate's summary retains
its error and readiness without reporting estimates.

For multiple tasks, \code{testlet = "Rater"} groups across tasks within
each person. Use \code{c("Task", "Rater")} when a rater's block is
specific to one person's task and the task also has a shared effect.
}
\seealso{
\code{\link{fit_mfrm}}, \code{\link{fit_mfrm_drift}}, \code{\link{mfrm_contrasts}}
}
\examples{
ratings <- load_mfrmr_data("example_core")
fit_t <- fit_mfrm_testlet(
  ratings,
  person = "Person",
  testlet = "Rater",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "RSM"
)
summary(fit_t)
if (fit_t$readiness$ready) head(predict(fit_t, type = "fair_score"))
sim <- mfrm_testlet_batch_fit(
  ratings, cbind(ratings$Score, ratings$Score), testlet = "Rater",
  facets = c("Rater", "Criterion"), verify_quadrature = TRUE,
  FUN = function(f) list(ready = f$readiness$ready,
                         reasons = f$readiness$reason_codes,
                         variance = f$testlet_variance)
)
sim[[1]]
summary(fit_t, level = 0.90, se_type = "sandwich")$variance_intervals
mfrm_contrasts(fit_t, list(r1_vs_r2 = c(R01 = 1, R02 = -1)), facet = "Rater")$estimates
}
