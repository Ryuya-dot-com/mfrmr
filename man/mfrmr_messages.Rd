\name{mfrmr_messages}
\alias{mfrmr_messages}
\concept{pass rate}
\concept{pass count}
\concept{borderline}
\concept{numeric ID}
\title{Understand a rating error, warning or withheld result}
\description{
An error stops the requested operation. A warning can accompany an estimate.
Check the affected rows and assumptions before interpreting it. A model may
converge while an interval or a particular contrast remains unavailable.
}
\section{Why a ready calibration can still give misleading intervals}{
A numerical readiness check does not establish interval coverage.
When each person has few ratings, inspect \code{summary(fit)$panel_size}
and the shared persons behind the comparison. More people add more
ability parameters in joint calibration. Ordinary JML can exaggerate
differences. Jeffreys JML intervals can still be too narrow. Compare
supported methods on the same retained ratings and check the anchor
and population assumptions before deciding which result to use.
See the paired example in \code{\link{fit_mfrm}}.
}
\section{Why a calibration can withhold a comparison}{
Read \code{summary(fit)$inference_guide} for a plain-language explanation,
a suggested check and the corresponding viewer section for each reason.
Calibration and individual intervals have separate entries. A table with
no entries does not establish that a particular contrast has an interval.

Use \code{r <- summary(fit)$readiness} and read all of
\code{r$reason_codes}. A numerical stop (\code{optimizer_not_converged})
and a verified likelihood boundary can occur together. A flat direction
means different parameter values fit equally well. A separating direction
can improve the likelihood indefinitely. Check the specific contrast with
\code{\link{mfrm_contrasts}} before interpreting either finding.

For CML, a verified boundary may have \code{r$category_bounds}. Each row
gives the step group, original score category, observed count and the
minimum and maximum counts attainable with the same assignments and
person totals. Only counts at a nonconstant limit are shown. For example,
if two ratings of a criterion are part of a four-rating total of one on a
zero-based scale, at least one of those two ratings must be zero. One zero
in that criterion across the sample may already be its minimum even when
every category occurs. The table describes the observed design. It cannot
identify every separating direction or adjust for score-based selection.

For an unresolved MML population variance, inspect
\code{r$variance_check$status}. \code{no_gain_over_zero} means the fitted
likelihood fails to improve on variance zero at the fitted values of the
other parameters, within numerical tolerance. With unavailable joint
information, \code{near_zero_negative_score} flags an estimated variance
below the square root of machine precision and a negative right derivative
of the log likelihood at zero. This derivative is local, with other
coefficients held fixed. Neither check proves a global maximum at zero.
For an unpenalized RSM or PCM with a freely estimated normal population,
unit weights and no fixed abilities, \code{fit$population$score_at_zero}
records the derivative when available. \code{weak_log_sd} means the
standard error of log SD exceeds 3. This can occur at positive variance
even when the likelihood improves over zero. Keep the interval pending.
}
\section{When a group comparison is missing}{
For \code{g} from \code{\link{mfrm_group_contrasts}}, read \code{g$Status}
row by row. A missing estimate gives no evidence of equality.
\describe{
  \item{extrapolation}{Check \code{attr(g, "support")} and
  \code{attr(g, "points")}. Every point with positive standardization
  weight must lie in both observed ranges. Changing a weight changes
  the question. Keep the planned result and label any new target.}
  \item{no_shared_rater or single_person_link}{Inspect
  \code{attr(g, "raters")} and the unique people linked through
  invariant raters. More ratings of one person cannot create a second
  independent link. Review the assignment and the invariance assumption.}
  \item{single_person_regression}{The sandwich comparison relies on
  one person for identification. Review \code{attr(g, "single_person")}
  and the joint assignment of raters and pre-scores. Changing to a
  model interval leaves that dependence in place.}
}
}
\section{What to do when a decision is pending}{
\enumerate{
  \item Identify the affected result. For a workflow \code{wf}, run
  \code{print(wf)} and \code{summary(wf)$readiness$reason_codes}.
  If you supplied cut scores, inspect \code{summary(wf)$decisions}.
  For a direct fit use \code{summary(fit)$readiness}. A successful
  optimizer stop alone cannot confirm a score or interval.
  \item Check the denominator. \code{DecisionEligible} (aliased as
  \code{PassAvailable}) counts persons eligible for pass/fail classification,
  including verified unanchored extreme totals at strictly interior cutoffs
  via monotone dominance (subject to \code{min_obs_for_decision}, default
  \code{2L}), whereas \code{FiniteMeasureCount} counts only finite logit
  measures. If \code{DecisionEligible} is zero, leave the count and rate
  unreported. If only some scores are available, give the denominator and
  keep other decisions in \code{PendingCount}. Never count missing scores as
  failures.
  \code{Available_ModelSE} and \code{Available_RealSE} count people who
  can contribute to the corresponding borderline count. If zero, the
  number near the cut is unknown. A descriptive pass count may still exist.
  \item Check the records using the first applicable entry below. Review
  all remaining reasons. A withheld rater screen cannot establish good
  or poor scoring. Use observed counts and the rubric to investigate.
  \item After correcting a verified error or obtaining additional ratings,
  refit the original model, repeat the diagnostics at the original cutoffs
  and recheck the affected IDs and denominators. Regenerate the report.
  If the design still cannot support the decision, document the gap
  and leave the decision pending. Changing the model, anchors or population
  assumptions requires a separate justification.
}
}
\section{When Fair averages or predictions are withheld}{
For a workflow use \code{fit <- wf$fit}. Find people with missing scores
using \code{p <- as.data.frame(fit, component = "person")} and
\code{p$Person[is.na(p$FairM)]}. For new ratings match missing predictions
to rows of \code{newdata} in their original order.
\describe{
  \item{Different calibrations fit the ratings equally well}{
  With \code{unidentified_prediction}, the same probabilities for observed
  ratings allow different predictions. For a fitted interaction, examine
  \code{summary(fit)$interactions} where \code{ObsCount == 0}.
  Compare these pairs with the assignment roster, the original marks and
  \code{fit$encoding$row_events}. A zero count can be intentional.
  Recover only verified records. If a planned pair was never scored,
  arrange a linked rating of the same performance where feasible.
  Do not insert a zero or an average. If the missing cell was genuinely
  unassigned and cannot be restored, \code{spec = list(interaction_policy = "observed_cells")}
  restricts the interaction basis to observed cells (returning \code{NA} only
  on unassigned cells during prediction), or \code{"regularized"} applies an
  interaction-only L2 prior for \code{MML} or \code{JML}. If every pair occurs,
  check whether raters share performances and criteria.}
  \item{No finite calibration}{
  With \code{no_finite_calibration} or \code{structural_likelihood_boundary},
  inspect \code{fit$boundary_audit}. Tabulate scores jointly by the interacting
  facets, for example \code{with(d, table(Rater, Criterion, Score))}.
  Look for combinations using only one endpoint even if each rater uses
  several categories overall. Verify score direction and missing codes.
  More iterations cannot resolve separation. Inspect \code{fit$local_readiness}
  and \code{fit$facets$ElementStatus} to see which elements are isolated; when
  \code{overall_status == "partial"}, pass \code{readiness_scope = "partial"} to
  \code{diagnose_mfrm()} or \code{step_mfrm_diagnose()} to screen healthy
  elements within each \code{ComponentId}.}
  \item{Unverified scores or rating steps}{
  \code{fair_score_not_verified} flags excluded scores.
  For \code{step_locations_not_verified} or \code{unobserved_step_category},
  inspect \code{mfrm_step_thresholds(fit)} and category counts by step group.
  Keep the rubric's permitted range. For \code{calibration_not_verified},
  check the boundary audit and the reported calibration reasons. A check
  that could not be completed does not prove separation.}
  \item{Cutoff or interval unavailable}{
  For \code{cut_outside_open_fair_score_range}, compare the cutoff to
  each person's attainable minimum and maximum. Neither endpoint has a
  finite inverse on the logit scale. Keep the intended decision rule.
  For \code{some_person_intervals_unavailable}, check \code{p$ExtremeFlag},
  the two SE columns and any fixed abilities before reporting borderline counts.
  For \code{extreme_person_score}, verify the recorded ratings and the
  category limits. An unanchored all-minimum or all-maximum total has
  no finite unadjusted JML measure (\code{FiniteMeasureCount}), though verified
  extremes enter \code{DecisionEligible} at interior cutoffs via monotone
  dominance (when they meet \code{min_obs_for_decision}, default \code{2L},
  and calibration support is verified) and are evaluated with the discrete
  one-sided boundary tail probability. Use
  \code{control = list(facets_compat = TRUE)} only when matching \code{FACETS}
  \code{Xtreme = 0.3} tables. Under \code{MML}, \code{person_score = "WLE"}
  scores without the fitted ability prior. For \code{fixed_by_design}, a supplied
  ability can give a Fair average but has no estimated interval. Check
  \code{Available_ModelSE} and \code{Available_RealSE} separately.}
  \item{Shrinkage, ties and too few ratings}{
  \code{extreme_shrinkage_reversal} indicates that \code{MML} \code{EAP}
  prior shrinkage reversed an extreme-score decision relative to the
  attainable endpoint. Compare \code{person_score = "WLE"} at the same
  cutoff. The status \code{multiple_maxima} indicates that distinct maxima
  tie and the WLE score is withheld. \code{insufficient_exposure} holds a person
  with fewer than \code{min_obs_for_decision} positive-weight ratings pending.
  \code{boundary_separated} in \code{fit$facets$ElementStatus} marks an
  isolated facet element stuck at a score boundary; use
  \code{readiness_scope = "partial"} to screen healthy elements separately.
  \code{cross_subset_link_unverified} withholds a contrast comparing elements
  in disconnected \code{ComponentId} subsets.}
}
}
\section{When a call stops}{
\describe{
  \item{The source calibration is not ready}{
  For \code{classification_table()}, \code{boundary_not_scoring_ready:has_exclusions}
  indicates that some people had extreme totals without fixed abilities.
  Check \code{ExtremeFlag} in the person table and verify the allowed
  category ranges and recorded totals. \code{readiness_policy = "review"}
  permits inspection only. The indices describe a rating plan and cannot
  establish the pass status of an individual.}
  \item{The saved refit design is missing or has changed}{
  \code{mfrm_refit_unavailable} means that \code{update()} cannot verify
  the design. Use an unedited current direct fit or run \code{fit_mfrm()}
  with the original ratings, weights, constraints and covariate tables.
  Changes to these inputs also require a new direct fit.}
  \item{The saved interaction policy and fitted controls disagree}{
  An earlier refit could retain the interaction design while dropping
  the penalty. The estimates may correspond to another model. Refit the
  original data with the intended \code{interaction_policy} and
  \code{interaction_prior_sd} before reporting results.}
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
  The JML adjustment reaches or exceeds the person's weighted score range.
  Find the first indicated row among retained ratings. Check its person's
  weights and allowed score ranges. With sixteen ratings from 1 to 4,
  each weighted 0.005, the total spans only 0.24. An adjustment of
  0.3 is too large. Use a smaller justified value or \code{xtreme = 0}
  to keep the extreme score unadjusted. In a batch inspect
  \code{attr(result, "errors")} for the affected replicate IDs.}
  \item{The xtreme adjustment can tie or reverse the score order}{
  For each affected person check the weighted score range and the smallest
  positive weight of a rating allowing a category change. The adjustment
  must be below both half that range and this weight. For one binary
  rating with unit weight, 0.5 would assign both endpoints the same target.
  With sixteen ratings of weight 0.01, even 0.01 reaches the adjacent
  attainable total. Use \code{xtreme = 0} to leave extreme totals unadjusted.
  Check \code{ExtremeResolved} and \code{PendingCount} separately.
  A verified endpoint may still settle a decision at an interior cutoff
  even without a finite logit.}
  \item{Positive xtreme with an unanchored extreme total and free discrimination}{
  The estimated discriminations could change when the scale origin moves.
  Refit the original ratings with \code{xtreme = 0}. Check which people
  have no finite measure and report \code{PassAvailable} with \code{PassCount}.
  Changing the origin or increasing the iteration limit cannot fix this.}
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
  \item{Unsafe numeric ID or duplicate column name}{
  Check the reported row in the source file. Import identifiers as text
  in the ratings, roster and matching tables. Changing a rounded number
  to text cannot restore the missing digits. Use
  \code{names(d)[duplicated(names(d))]} to find repeated column names.
  Resolve conflicting columns against the original records. Verify the
  counts of people and facet levels before refitting.}
  \item{RSM uses shared thresholds}{
  Check whether the rubric requires the same steps for all criteria.
  For a shared scale omit \code{step_facet}. For separate steps by
  criterion use \code{model = "PCM", step_facet = "Criterion"} with the
  actual criterion column name. Specify any score limits separately.}
  \item{Invalid anchor values}{
  Inspect \code{class(anchors$Anchor)} or \code{class(group_anchors$GroupValue)}.
  Retrieve the calibrated values in logits. A duration or a date converted
  to a number can shift the origin of the entire scale.}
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
  \item{Missing or new person IDs in predictions}{
  Check \code{which(is.na(newdata$Person))} using your person column name.
  Correct the roster and predict again. A missing ID gives a warning
  (\code{mfrm_missing_person_id}) and missing predictions for that row.
  For a response curve, supply the intended \code{theta} values.
  For a mix of fitted and new IDs, \code{mfrm_new_person_reference}
  lists rows predicted using the model mean or zero. Check the spelling
  of those IDs before interpreting the predictions. They do not measure
  a new person's ability.}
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
  \item{A partner or a scheduled rating is missing}{
  With \code{pair_plan}, inspect \code{as.data.frame(x, component = "records")}.
  Match \code{RatingID} and the row numbers to the original forms.
  A planned gap was excluded by design. For a missing record or blank
  score, check attendance and the scoring sheet before correcting the
  data. Check both partners actually completed the conversation together.
  Use \code{summary(x)} to see which comparisons are still supported.}
  \item{Separation in switched pairs}{
  With \code{pair_plan}, first use \code{as.data.frame(x, component = "pairs")}
  to find observed pairs with \code{Switched = TRUE}. Match their group
  IDs to the conversation rows in \code{as.data.frame(x, component = "records")}.
  Check both scores on the original forms, who rated each partner and the
  permitted score limits. Correct confirmed errors and rerun the check.
  If the records are correct, withhold the severity comparison. Consider
  independent cross-ratings. Keep the original scores and record why pairs
  were selected. A connected assignment alone cannot resolve separation.}
  \item{Some effects cannot be separated}{
  For \code{conditional_location_rank_deficient} or
  \code{structural_nonidentification}, check interaction counts and shared
  performances as above. A connected graph can still leave a rater effect
  confounded with a criterion effect. For a planned difference inspect
  \code{Status} and \code{NextCheck} in \code{summary()} of the
  \code{\link{mfrm_contrasts}} result. An available contrast does not
  validate a person's score.}
  \item{MML estimates, predictions or covariance changed across quadrature orders}{
  Inspect \code{fit$quadrature_check}. Repeat with more starting nodes
  under the same model and compare estimates, standard errors and covariance.
  A fixed grid alone provides no stability check.}
  \item{Weak GPCM scale identification (\code{scale_weakly_identified})}{
  A log-slope or log-SD standard error exceeds 3 even though the information
  matrix is positive definite. Check category usage per slope level, simplify
  \code{slope_facet}, or supply distinct anchors under full-predictor slopes.}
  \item{Non-positive hyperparameter curvature in \code{fit_mfrm_drift()}}{
  When \code{checks$HyperCurvaturePositive} is \code{FALSE}, total SEs,
  drift flags, and drift-SD intervals are withheld as \code{NA} instead of
  using a floored surrogate precision. Inspect conditional SEs with
  \code{se_type = "conditional"}, add ratings per rater-wave, or simplify to
  \code{drift_mode = "markov_homo"} or \code{"static"}.}
  \item{Multi-group DFF and anchor purification}{
  In multi-group \code{\link{analyze_dff}}, \code{single_group_only} excludes
  levels meeting \code{min_obs} in fewer than two groups, and
  \code{mh_group_strata_disconnected} indicates that a multi-group MH level
  lacks connected group pairs within shared score strata. For split-element
  LRTs, \code{designated_anchor} marks levels held fixed via
  \code{anchor_levels}, and \code{no_remaining_anchor_element} indicates that
  stepwise purification (\code{purify = TRUE}) could not test a remaining
  element without leaving zero invariant anchors.}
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
# The first call deliberately misspells newdata. Correct the name
# and check that each input row gets a prediction.
rows <- d[1:3, ]
tryCatch(predict(f, new_data = rows),
         mfrm_unused_argument = function(e) conditionMessage(e))
p <- predict(f, newdata = rows)
stopifnot(length(p) == nrow(rows))

# Compare the same scoring rule before and after recovering verified marks.
assess <- function(x) {
  fs <- c("Rater", "Criterion")
  fit <- fit_mfrm(x, "Person", fs, "Score", method = "CML",
                  rating_min = 1, rating_max = 4, facet_interactions = fs)
  step_mfrm_diagnose(mfrm_workflow(x, "Person", fs, "Score", fit = fit),
                     cut_scores = list(fair = 2.5))
}
omitted <- d$Rater == "R01" & d$Criterion == "Content"
wf <- assess(d[!omitted, ])
print(wf)
cells <- summary(wf$fit)$interactions
cells[cells$ObsCount == 0, c("FacetA", "LevelA", "FacetB", "LevelB")]
# The network is connected but this interaction is unidentified.
# All 48 decisions are pending. A missing pass count is not zero passes.
cols <- c("TotalPersons", "DecisionEligible", "PendingCount", "PassCount",
          "Available_ModelSE", "InferenceStatus")
summary(wf)$decisions[cols]
# Only in this example do we have the complete source data in d.
# Restore verified ratings only. Keep the same model and cutoff.
restored <- assess(d)
summary(restored)$decisions[cols]
}
\seealso{\code{\link{mfrmr_migration}}, \code{\link{fit_mfrm}},
\code{\link{check_mfrm_connectivity}}, \code{\link{step_mfrm_diagnose}},
\code{\link{mfrm_batch_fit}}}
