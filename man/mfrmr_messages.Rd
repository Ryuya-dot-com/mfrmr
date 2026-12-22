\name{mfrmr_messages}
\alias{mfrmr_messages}
\title{Understand a rating error, warning or withheld result}
\description{
An error stops the requested operation. A warning can accompany an estimate.
Check the affected rows and assumptions before interpreting it. A model may
converge while an interval or a particular contrast remains unavailable.
}
\section{When a call stops}{
\describe{
  \item{The saved refit design is missing or has changed}{
  \code{mfrm_refit_unavailable} means that \code{update()} cannot verify
  the design. Use an unedited current direct fit or run \code{fit_mfrm()}
  with the original ratings, weights, constraints and covariate tables.
  Changes to these inputs also require a new direct fit.}
  \item{Population parameters apply only to MML}{
  \code{mfrm_no_population} indicates a JML or CML fit. For individual
  estimates use \code{coef(f, "person")}. To estimate a population
  distribution specify an MML model and check its assumptions.}
  \item{Unknown or ambiguous parameter in parm}{
  Select the component first. Inspect \code{rownames(confint(f,
  component = "facets"))}, then supply a unique name or a positive
  integer position in that table. Fractions and negative indices are
  rejected. For free coordinates check \code{names(coef(f, "free"))}.}
  \item{The xtreme adjustment puts the target at or beyond the attainable score range}{
  Ordinary JML cannot give that extreme total a finite adjusted ability.
  Find the first indicated row among retained ratings. Check its person's
  weights and allowed score ranges. With sixteen ratings from 1 to 4,
  each weighted 0.005, the total spans only 0.24. An adjustment of
  0.3 is too large. Use a smaller justified value or \code{xtreme = 0}
  to keep the extreme score unadjusted. In a batch inspect
  \code{attr(result, "errors")} for the affected replicate IDs.}
  \item{Unused argument(s)}{
  Read the argument named in the error. For \code{predict()} use
  \code{newdata} and \code{se.fit}. With no new data, the default prediction
  uses all retained ratings. Compare its length with the intended number of
  rows. For \code{as.data.frame()} use \code{component = "person"} to obtain
  one row per person. For \code{tidy()} use \code{se_type} to select the
  uncertainty basis. These methods signal \code{mfrm_unused_argument}.}
  \item{No facet name identifies a rater, or several names suggest raters}{
  Check which column contains the ID of the person assigning the mark.
  Supply its name as \code{rater_facet} in \code{mfrm_workflow()} or
  \code{mfrm_analysis()}, and as \code{facet} in
  \code{plot(fit, type = "raters", facet = "Staff")}. Check the IDs in the
  resulting table. If no one rates the responses, fit the measurement
  model with \code{fit_mfrm()} and omit the rater audit. The error class is
  \code{mfrm_ambiguous_rater}.}
  \item{Contrast levels occur in several facets}{
  The same IDs can refer to raters and criteria. Inspect the candidates in
  \code{mfrm_ambiguous_contrast}. Use \code{facet} in \code{mfrm_contrasts()},
  \code{contrast_facet} for summaries, reports or model comparisons, and
  \code{criterion_facet} in \code{export_facets_tables()}. Verify the
  resulting \code{Facet} column before interpreting the sign.}
  \item{No testlet estimates for this replicate}{
  Inspect \code{summary(fit)$error} and \code{summary(fit)$readiness}.
  A missing estimate cannot contribute an information criterion. Keep the
  failed replicate in the total number attempted.}
  \item{Sandwich SE requires MML}{
  The requested person-clustered covariance applies to MML structural
  or population parameters. It cannot supply a person's score uncertainty
  or a JML or CML covariance. Check the estimator and parameter first.
  Use \code{se_type = "model"} only when the model assumptions are appropriate.
  Keep the unsupported result in a study as unavailable
  (\code{mfrm_unsupported_se}).}
  \item{The score column must be a plain vector, or scores fall outside the bounds}{
  Inspect \code{class(d$Score)}, the reported original row and the scoring
  manual. Check spreadsheet date conversion, signedness, units and missing
  codes at import. Recover the original marks before converting them.
  Converting a date to a number can turn it into a day count. Declare the
  permitted range even if a category was never observed.}
  \item{Unmatched anchor or ambiguous parameter name}{
  Check the reported label against levels retained after omissions. Check
  facet, step, interaction and population labels for collisions. Correct
  spelling or rename the conflicting label consistently in data and anchor
  tables. Refit and verify the constraints on the intended levels.}
}
}
\section{When a fit is returned}{
\describe{
  \item{No population covariates usable for new persons}{
  Check IDs, required columns, factor levels, blanks and nonfinite values
  in \code{person_data}. The warning \code{mfrm_missing_covariates} gives
  the affected IDs, prediction rows and reasons. Fitted IDs keep their
  scores. For an intended reference profile use \code{population_reference}
  in \code{predict()}. Simulation requires valid covariates.}
  \item{Omitted rating rows or repeated person-facet cells}{
  Use \code{fit$encoding$row_events} to recover the original row, field and
  reason. Compare \code{nobs(fit)} to the number of intended ratings.
  Correct duplicate imports. For genuine repeat occasions, inspect the
  assignment and dependence before declaring independent ratings.
  For repeats awaiting review, \code{attr(vcov(fit), "inference_reasons")}
  marks the numerical covariance. Its availability does not establish
  eligibility for a confidence interval.}
  \item{Disconnected design or comparisons relying on population assumptions}{
  Inspect \code{check_mfrm_connectivity(..., design_rank = TRUE)} and
  \code{summary(fit)$rater_links}. Check shared persons and common tasks.
  Use \code{\link{mfrm_contrasts}} for the actual comparison. When
  assignments differ by group, compare defensible population assumptions on
  the same ratings before attributing a difference to severity.}
  \item{No finite structural JML estimate}{
  Inspect \code{fit$boundary_audit} and the assignments supporting the
  contrast. Increasing optimizer iterations cannot establish a finite
  estimate under separation. Check the requested contrast individually.}
  \item{MML estimates, predictions or covariance changed across quadrature orders}{
  Inspect \code{fit$quadrature_check}. Repeat with more starting nodes
  under the same model and compare estimates, standard errors and covariance.
  A fixed grid alone provides no stability check.}
}
For a batch, examine \code{ReplicateID}, \code{Error}, \code{Reason},
\code{InferenceReady} and \code{QuadratureStatus} in the compact result.
With \code{on_error = "record"}, inspect \code{FailedStage} and
\code{CallbackError} to distinguish estimation from summarization failures.
For a list in this mode read \code{attr(result, "status")}. Preserve
the condition, seed and replicate IDs when investigating failures.
}
\examples{
d <- load_mfrmr_data("example_core")
f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
              rating_min = 1, rating_max = 4)
summary(f)$readiness[c("status", "reason_codes")]
rows <- d[1:3, ]
tryCatch(predict(f, new_data = rows),
         mfrm_unused_argument = function(e) conditionMessage(e))
p <- predict(f, newdata = rows)
stopifnot(length(p) == nrow(rows))
}
\seealso{\code{\link{mfrmr_migration}}, \code{\link{fit_mfrm}},
\code{\link{check_mfrm_connectivity}}, \code{\link{mfrm_batch_fit}}}
