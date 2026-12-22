\name{mfrmr_migration}
\alias{mfrmr_migration}
\title{Reproduce an earlier calibration and migrate to mfrmr 0.4.6}
\description{
Start with the old package source and the exact rating rows. Keep the old
results separate. Run the same explicit specification in the new version,
then change one assumption at a time. A matching coefficient alone does
not establish matching predictions, covariance or inference eligibility.
}
\section{Before refitting}{
Archive the input and retained row IDs, assignment, score limits, missing
codes, weights, anchor values, sign and centering constraints, step
structure, interaction terms, estimator and scoring rule. Keep the
source archive or commit, session information, warnings and original
tables. Record both requested and selected quadrature orders. Use separate
R sessions for different releases. Printing an old object with new
methods can refresh checks and is not an independent refit.
}
\section{Changes from 0.4.5}{
\itemize{
  \item For a current direct fit, \code{update(f)} reuses the saved
  design. For an older fit or a batch result without refit information,
  rerun \code{\link{fit_mfrm}} with the original inputs. For an MML
  comparison with a fixed grid, use
  \code{update(f, control = list(mml_integration = "fixed", quad_points = 31L))}
  when that was the original grid. This runs the installed engine.
  \item JML and CML have no fitted population distribution. Discard
  any SD of 1 extracted from those objects as a population estimate.
  For fully fixed MML, replace a lookup of \code{["SD"]} in
  \code{coef(f, "population")} with \code{["Pop:SD"]}. The vector also
  includes \code{Pop:(Intercept)}. Neither quantity has a sampling SE.
  \item Existing \code{vcov(f, component = "population")} calculations
  retain the free scale. If you previously paired a log SD covariance
  with the SD estimate, recompute the affected SEs and derived summaries
  using \code{component = "reported_population"}. Apply the transformation
  only once. Check the order and names of selected interval rows.
  \item For models without slopes, test \code{nrow(as.data.frame(f,
  component = "slopes")) == 0L} in place of a check for \code{NULL}.
  \item Specify \code{rater_facet} when multiple columns could represent
  raters or none is recognized. Recover the earlier selection from
  \code{wf$spec$rater_facet}. Confirm the selected levels are the actual
  scorers before reusing it. A single facet remains the workflow target.
  \item Check \code{newdata}, \code{se.fit}, \code{component} and
  \code{se_type} for misspellings. Earlier calls could silently select
  the training rows or another table. Recompute affected predictions and
  summaries from the intended inputs.
  \item A JML or CML call to \code{vcov()} requesting sandwich covariance
  could previously return model covariance. Use \code{se_type = "model"}
  to audit the old numbers and correct the reported basis. A sandwich
  estimate cannot be recovered from that matrix.
  \item Use the complete estimator name. Earlier \code{method = "M"}
  could use a fixed grid. To audit that run, use \code{method = "MML"}
  with \code{control = list(mml_integration = "fixed", quad_points = 31L)}
  if 31 was the actual order. Compare with automatic refinement.
  \item Recheck imported score classes, duplicate names and interaction
  labels. Refit after correcting the source data. Preserve a withheld
  interval when the updated separation or population checks fail.
}
}
\section{Settings to specify for replication}{
\describe{
  \item{Population and identification}{
  For the earlier fixed standard-normal RSM or PCM convention used in
  0.3.2, specify \code{population_formula = NULL, population_sd = 1}.
  This reproduces that population assumption only. With ordinarily
  centered facets, current MML estimates the mean and SD by default.
  For partially anchored facets, select
  \code{spec = list(centering_scope = "remainder")} only if free
  elements were originally constrained to sum to zero.}
  \item{JML and screening}{
  The direct fit defaults to \code{control = list(xtreme = 0)} and the
  workflow to \code{xtreme = 0.3}. Use the same value to compare the two.
  An adjustment at or beyond the attainable weighted range can produce
  a spurious endpoint in earlier ordinary JML scores. Refit affected
  analyses and regenerate person tables and predictions.
  For DFF, match \code{min_obs} in \code{analyze_dff()} (10) with
  \code{dff_min_obs} in the workflow (2) to reproduce the same eligibility
  rule. Compare tested levels and the size of the adjustment family.}
  \item{Parameters and intervals}{
  Match \code{coef(f, type = "free")} to \code{vcov(f)} and
  \code{confint(f, component = "free")}. Reported levels and free
  coordinates differ. Use \code{coef(f, type = "interactions")} for
  interaction cells. For facet tables, the default \code{tidy()} reports
  model \code{std.error} and uses \code{real} for the interval. Keep
  \code{interval.se} and \code{interval_basis} to audit earlier tables.
  Specify \code{se_type = "model"} in both \code{tidy()} and
  \code{confint()} for model-based comparisons.}
}
}
\section{Rechecking diagnostic reports}{
Re-run \code{\link{step_mfrm_diagnose}} with the original fit basis,
limits, group settings and cut scores before using stored rater flags.
The location screen uses the unweighted mean of finite rater locations,
including fixed raters. Older screens measured distance from zero.
The distance must exceed both 1 logit and twice the sample SD, which is
impossible for five or fewer finite raters. A missing ZSTD outside the
Infit range now contributes to the unavailable count. The element screen
in \code{\link{diagnose_mfrm}} applies a different rule.

The label \code{Acceptable} becomes \code{No flag}.
The label \code{Misfit (Unpredictable)} becomes \code{Above Upper Fit Bound}.
Replace comparisons of label strings with \code{tidy(wf)$screen_flagged}
for the combined rater rule. TRUE selects flagged raters and NA marks
an unresolved decision. Missing historical limits trigger a warning and
the current defaults fill those gaps. Supply the original limits to
reproduce the intended screen. A missing historical fit basis uses plug-in
statistics. Reopening a workflow rechecks inference eligibility, including
cached local contrasts and homogeneity tests. Direct access to stored
fields bypasses these checks.

For individual ratings, \code{augment(wf)$UnexpectedFlag} is now NA where
a standardized residual is unavailable. Earlier versions recorded FALSE.
Use \code{which(rows$UnexpectedFlag)} to select flagged rows from
\code{rows <- augment(wf)}. To reproduce the old logical indicator only,
use \code{rows$UnexpectedFlag \%in\% TRUE}. For current rates use
\code{glance(wf)$evaluated_ratings} as the denominator and retain
\code{unavailable_ratings}. When all are unavailable, the count is NA.

In plot data that compare methods, the former \code{Posterior (TAM)}
label is now \code{Posterior-integrated}. The method argument remains
\code{fit_method = "posterior"}. A positively oriented rater card uses
\code{LeniencyLogit}. Report retained rows separately from summed weights.
For Word reports, \code{include_rater_cards = FALSE} omits individual
feedback but does not remove identifiers from other tables.
}
\section{Expert comparisons and repeated studies}{
Use named data, model and estimator arguments for a standard fit.
Use \code{spec} for identification and \code{control} for numerical
settings. Supply each setting once. For comparisons with TAM or ConQuest,
align the probability model, scales, constraints, distribution and quadrature.
Compare probabilities at fixed parameters before comparing refitted
estimates. Record any differences in uncertainty definitions separately.
The batch interface takes numerical settings directly and does not accept
\code{step_formula}. For a two-facet step formula, use individual fits.
}
\section{Which results need recalculation?}{
\describe{
  \item{Tables and reports}{
  If the calibration was correct, repeat ambiguous contrasts with an
  explicit target. Rebuild weighted workflows from the intended fit and
  original planned cells and panels. For a legacy workflow missing these
  definitions, observed linkage can be recomputed but planned coverage
  and panel resistance cannot be verified. Check the number and order of
  rows in older multi-model testlet AIC and BIC results.}
  \item{Predictions and generated data}{
  Recreate new-person predictions using complete person tables. Older
  predictions could use an intercept or pick up a same-named variable from
  the formula environment. To reproduce an intended reference group, pass
  its full profile in \code{population_reference}. A fixed \code{theta}
  excludes the estimated mean's uncertainty. Recreate affected simulated
  data from the saved seeds before refitting. For named abilities verify
  the original row order before using \code{unname(theta)}.}
  \item{Calibrations}{
  Previous batch calls matched person tables by position. Compare the
  original order of both lists. For a historical replay only, remove names
  from both lists after recording that order. Refit affected replicates
  with matching IDs. For earlier abbreviated comparison methods, verify the
  population formula, fixed SD, integration and extreme-score adjustment
  against a separate fit using the full method name. Do not substitute a
  new analysis for the archived result.}
  \item{Split batches}{
  Declare the same bounds for every block. Earlier testlet batches inferred
  the range from the first column. Supply its bounds explicitly only to
  reconstruct that historical analysis. For current work use the rubric
  and a unique \code{replicate_id} linked to the condition and seed.}
}
}
\examples{
d <- load_mfrmr_data("example_core")
f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
              model = "RSM", method = "MML", rating_min = 1, rating_max = 4,
              control = list(quad_points = 31L, mml_integration = "auto"))
b <- coef(f, type = "free")
V <- vcov(f)
ci <- confint(f, component = "free")
stopifnot(identical(names(b), colnames(V)), identical(names(b), rownames(ci)))
tab <- tidy(f, "facets", se_type = "model")
limits <- confint(f, component = "facets", se_type = "model")
stopifnot(identical(paste(tab$facet, tab$term, sep = ":"), rownames(limits)))
stopifnot(isTRUE(all.equal(tab$conf.low, unname(limits[, 1]))))
}
\seealso{\code{\link{mfrmr_messages}}, \code{\link{fit_mfrm}},
\code{\link{mfrm_analysis}}, \code{\link{mfrm_contrasts}}}
