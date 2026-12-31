\name{mfrmr_migration}
\alias{mfrmr_migration}
\title{Updating from mfrmr 0.3.2 and checking saved results}
\description{
If you used mfrmr 0.3.2 from CRAN, you can move directly to 0.4.27.
You do not need to install the intervening versions. Start with the
result you want to use again. Keep your original output for comparison.
}
\section{Rechecking earlier calibrations and decisions}{
Import identifiers with leading zeros as text. Plain numeric IDs now use
stable labels across integer and double storage and display options.
Refit from the original files if an earlier analysis stored scientific
notation or misidentified new people. Saved numeric keys that disagree
with the retained ratings now stop prediction and reuse. Verify agreement denominators
and every person or score column used for WLE scoring.

Use \code{missing_codes = list(score = 99)} for a score-only sentinel.
A plain vector still recodes IDs. Check the warnings and the missing-code
audit, especially when a whole rater disappears. Codes inside the declared
rating scale are rejected, including grades within rounding tolerance
and those declared through \code{category_support}. Rerun cut-score decisions from the original
records if they include unresolved repeated cells.

Refit CML group screens and repeat purification when groups had few
informative people or missing group labels. Recreate reports specifying
the response ID and verify the agreement unit. Re-export viewer analyses
with the intended rater role and interpret differences in expected grades
at common abilities when slopes or thresholds differ.
}
\section{Checking how many ratings support each person}{
Recompute \code{summary(fit)$panel_size} from the saved calibration,
or refit from the original data if assignments are missing. Recreate
older contrasts for the new panel counts and notes. JML and Jeffreys
JML summaries can include a caution in \code{Note} even when the
interval is available. Use \code{Status} to check availability.
The estimates and tolerance rules are unchanged.
}
\section{Comparing waves with different slopes}{
Recreate earlier \code{detect_anchor_drift()} results from the two
calibrations. Verify that the construct and both endpoint labels agree
and that cohort links retain the full rubric. For \code{ability_only},
the screen now withholds facet changes unless a common ability origin
has been established externally. A scale multiplier alone is insufficient.
See \code{\link{detect_anchor_drift}} for the declaration and
conflicting-anchor checks. Previously saved screens lack this check.
}
\section{Comparing slope intervals}{
Existing analyses retain their interval defaults. A sparse MML panel
can also be examined with \code{confint(fit, component = "slopes",
se_type = "sandwich", adjustment = "CR1S")}. This uses a square-root
transformation. For a log-scale comparison with a normal reference,
use \code{adjustment = "CR1p"}. Prespecify the method and report
the sensitivity interval separately from the ordinary limits
in tables and reports. See \code{\link{confint.mfrm_fit}}.
}
\section{Check the rating direction and rerun affected comparisons}{
Earlier objects have no endpoint labels. For a named scale, refit with
the full rubric and \code{direction}. Without labels, explicit Fair(M)
cuts continue to use the higher-passes rule. The direction of a rater
coefficient is separate from the order of grades. See
\code{\link{mfrm_analysis}} and \code{\link{describe_mfrm_data}}.

For links created before rubric inheritance, check the baseline and
linked directions. If they differ or the linked direction is missing,
repeat \code{\link{anchor_to_baseline}} from the labeled baseline and
the original new ratings. Recreate any scoring bundle from that link.
Recompute cutoff uncertainty for long panels, person fit for partially
anchored calibrations, and profile intervals for testlet variances.
Regenerate reports with factor IDs from the saved ratings and check the
printed labels against the original sheet.

Rerun MML likelihood-ratio DFF screens with restricted mean designs
and single-person-dependent sandwich intervals from the original data.
A saved standalone DFF table need not contain the design information
needed for the new checks. Also recompute plans with numeric or padded
identifiers, restored ratings or fixed facets, and agreement on decimal
scales. Recover original identifiers from the source if they were merged.
}
\section{Start with the object you have}{
When comparing a saved result with a new analysis, record the package
version, estimator, scoring rule, assignments and rubric. Refit from the
original ratings and rebuild the workflow to update cached tests, drift
comparisons, planning recommendations and unused grades. Supply known
dependence and missingness in \code{rating_records}. For classification,
check the status and basis of the EAP rule even if an older result has
a finite accuracy. The component name \code{eap_normal} is retained for
compatibility. See \code{\link{classification_table}}.

\itemize{
  \item For a saved fit, use \code{summary(fit)$migration} and
  \code{\link{glance}(fit)}. Compare the recorded calibration version,
  current reader version and any request to refit or diagnose again.
  \item For a workflow, check the original rows, group labels and
  occasions. Recompute a changed analysis with its original settings.
  See \code{\link{tidymfrm-s3-methods}}.
  \item A printed table cannot reconstruct the selection rule or
  covariance. Recover the original ratings, roster and code before
  recalculating a contrast. See \code{\link{mfrmr_messages}}.
}
}
\section{Reusing a saved workflow}{
Check the original roster and selection rule before reusing individual
scores, group comparisons or rater contrasts. A saved table or detached
submodel can lack the records needed to reconstruct a hold. If initial
scores determined extra readings, or the allocation used a fixed quota,
refit affected CML calibrations and recreate contrasts from the original
records. If a group comparison was withheld, discard any automatic
splits based on it. Recreate affected testlet and drift analyses and
scoring bundles from the reviewed workflow. Inspect
\code{glance(x)$person_interval_status} separately from calibration
readiness for a measurement fit or workflow.

If scores were lost selectively or first marks used for selection
are missing, recover the original observations before reusing anchors,
contrasts or companion models. A conditional reference mean labelled
\code{descriptive_only} describes the fitted ratings. It cannot support
a new classification. Refit older calibrations that lack this check.
Keep planned extra readings in the roster even when their scores are
missing. Check assignments and decisions separately.

After editing a workflow, rerun the G study if its ratings changed,
the group analysis if group membership changed, and the drift analysis
if occasion labels changed. Use the current row mapping for residuals.
Recreate older comparisons to check posterior precision on both sides.

When the number of readings varies and the sharing rule is unknown,
\code{summary(x)$migration$action} can be \code{"check_selection"}.
Counts alone cannot establish the rule. Check original assignments and first
scores. Updating optimizer settings cannot recover missing records.
A selection reminder may accompany CML contrasts, anchor exports and
bundle scoring. Check the \code{selection_review} attribute of contrast
intervals. Do not interpret an absent reminder as proof of random assignment.

Keep the original ratings with their fitted workflow. Changing identifiers,
grades or weights can invalidate stored residuals. For revised assignments or
a different selection rule, start a new workflow from the original data.
Review \code{summary(x)$person_intervals} on saved measurement fits.
If just some EAP intervals fail integration checks, other verified intervals
remain available. Reliability for the group requires all free posterior SDs.
Recreate saved reference tables from the fit and the same reference plan
if their settings cannot be recovered. For \code{JML_jeffreys}, common-plan
intervals now use the conditional ability SE. Refit manually integrated
MML models to verify individual EAP precision. Read predictions by column
name and check \code{Status}. Testlet scoring of new ratings retains people
with no usable ratings. Only \code{Weight} is accepted as the optional plan
weight column.
Check the interaction policy and penalty before updating an older fit.
Refit the original ratings if they conflict. Reapply group anchors when
starting a new calibration. If the saved screening method or limits cannot
be recovered, rerun \code{step_mfrm_diagnose()} with the original settings.
A failed optimizer leaves all cutoff decisions pending. Compare the roster
with the observed persons before interpreting pass rates.
Recompute older bootstrap summaries with \code{\link{step_mfrm_measure}}.
Exploratory percentiles require at least 4000 complete refits and distinct
endpoints. This minimum controls simulation noise in the tail frequencies.
}
\section{Which analysis and decision rule did I use?}{
Use \code{\link{fit_mfrm}} for a calibration and \code{\link{mfrm_analysis}}
for the full study. In a workflow, set \code{model} and \code{method}
directly. Pass row weights and anchors in \code{measure = list(weight = "w",
anchors = a)} and select person scoring with \code{measure = list(person_score = "WLE")}.
Earlier workflow defaults could override settings in \code{spec} and
\code{control}. Now use one source per setting. For example,
\code{measure = list(spec = list(method = "CML"))} requests CML.
Unknown anchor facets and partially observed group constraints stop the
analysis. Check the actual \code{wf$fit$method},
\code{wf$fit$model}, \code{wf$fit$score_method}, retained rows and fixed
elements before using saved results. Refit if they differ from your intent.

The element list in \code{summary(diagnose_mfrm(fit))$flagged_elements}
includes an Infit or Outfit mean square outside the chosen range.
The workflow rater screen requires both an outlying Infit mean square
and an absolute Infit ZSTD at least as large as the chosen limit.
Check \code{summary(wf)$fit_rules} for both counts and their denominators.
The overall rater flag can also include a location check.
Workflow extraction now defaults to all facets. To reproduce a rater-only
table, use \code{component = "raters"} in \code{tidy()}, \code{as.data.frame()}
or \code{format_mfrm_table()}, including after reading an earlier workflow.

In \code{mfrm_analysis()}, \code{cut_scores} uses Fair(M) in rubric units.
In \code{\link{score_mfrm_bundle}} and \code{\link{classification_table}},
\code{cut_scores} uses ability in logits. For Lee classification,
\code{score_cuts} uses sums of zero-based category indices.
Use \code{cut_scores = list(fair = 2.5)} for a workflow and
\code{cut_scores = list(logit = 0)} for an ability cut. These values
are examples, not a conversion. Across four 1 to 4 ratings,
\code{score_cuts = list(rubric_sum = 10)} is equivalent to
\code{score_cuts = list(category_sum = 6)}. An unequal rubric can
map the same category sum to different original totals.
}
\section{How should I recheck imported grades and composite scores?}{
Numeric missing codes now match equivalent text in score columns. For
example, 0 matches both \code{"0"} and \code{"0.0"}. Character identifiers
keep their spelling. Pass the original grades and the full ordered
\code{rating_levels} to \code{\link{fit_mfrm}} or \code{\link{mfrm_analysis}}.
Omit the integer endpoints. If you previously converted grades yourself,
start from the original column and declare missing codes only once.
For future scoring, bundles with explicit grades require format 3. Agreement allows floating-point roundoff and includes
the person when grouping ratings by context. Recheck omitted counts,
the rubric endpoints and decisions close to a cut.

For saved G-studies, refit from the original ratings if a positive-weight
fixed criterion had no usable grades, or a single-column weight matrix
had rows in a different order from the score columns. Saved weights alone
cannot recover the intended rubric. Recompute plans that resupplied the
fitted composite weights. These now use the fitted composite variance
components directly.
}
\section{Can I reuse individual intervals?}{
Older fits lack the recording audit. Refit with the original assignment
plan and \code{rating_records} as described in \code{\link{fit_mfrm}}.
With no records the numerical defaults remain available subject to existing
calibration checks. Read \code{review} as an unresolved assumption.
Regenerate reports and frozen calibrations after adding records. Refit from
the original data to correct a declaration. The stored decision follows
\code{update()} and frozen scoring. It covers the source calibration only.
}
\section{Were first marks used to assign extra readings?}{
Existing calls retain their estimators. To review a two-rater design,
recover original first marks and selection decisions for all candidates,
then pass \code{selection} to \code{\link{check_mfrm_connectivity}}.
A saved fit alone cannot recover the rule. Inspect the conditional count
limits and population variance diagnostics described in
\code{\link{mfrmr_messages}} when reviewing withheld comparisons.
}
\section{Do I need to run my analysis again?}{
\describe{
  \item{I want to read a saved result.}{
  Keep the original file. Open a copy in R and run
  \code{summary(x)$migration}, replacing \code{x} with your fitted model
  or workflow. Read \code{action} and \code{notes}. Opening the file
  does not fit the model again. For an exact copy of an old table,
  use the original output or run the original script in its old environment.}
  \item{I want to update a table or a pass rate.}{
  If the model and ratings are unchanged, first check how the intervals
  were calculated and who counted toward the pass rate. Rebuild the
  table or rerun diagnostics if the reporting rule changed. Recover
  missing settings from the original script before making a comparison.}
  \item{I want to repeat or change the fit.}{
  Use the original rating rows and rubric limits. Check the estimation
  method below. First repeat the old settings explicitly, then change
  one assumption at a time. Compare scores, uncertainty and decisions.
  If the saved fit cannot be read, recover the original data and settings
  and fit the model again.}
  \item{I want to reuse a scoring plan.}{
  Check the original targets for ranking and for decisions against a
  standard. See the worked example below before choosing a rater count.}
}
}
\section{Migrating from CRAN 0.3.2}{
Check \code{method} in your script or saved result. Marginal maximum
likelihood (MML) uses a distribution of abilities. Joint maximum
likelihood (JML) estimates a separate ability for each person. Follow
the entry for the method you used. An old default matters only if your
script did not override it.
\subsection{Reproducible default changes}{
\describe{
  \item{MML population prior}{Use \code{population_formula = NULL,
  population_sd = 1} to match the fixed standard-normal convention. By
  default, current MML estimates the mean and standard deviation of
  ability for an ordinary centered RSM or PCM. The same ratings can
  therefore give different individual scores.}
  \item{MML quadrature}{Use \code{control = list(mml_integration = "fixed",
  quad_points = 31L)} to match a fixed 31-node Gauss-Hermite grid
  in \code{fit_mfrm()}. Current automatic integration can use more
  points. To repeat both earlier choices, specify the population and
  the grid in the same call.}
  \item{JML extreme-score adjustment}{Check the entry point. In 0.3.2
  and 0.4.5, direct ordinary JML in \code{fit_mfrm()} used zero and
  \code{step_mfrm_measure()} used 0.3. Keep zero for a direct fit that
  used zero. Check the original script for overrides.
  For \code{mfrm_analysis()} use \code{method = "JML"} and
  \code{measure = list(xtreme = 0.3)} to match the earlier adjustment when
  discrimination is fixed and order checks pass. Current JML defaults to
  \code{xtreme = 0}.}
  \item{Wright map fill}{Use \code{person_fill = "constant"} in
  \code{plot(..., type = "wright")} to reproduce solid person bars. Current
  Wright maps default to \code{person_fill = "fair_average"} with dark neutral
  facet and step markers.}
  \item{\code{tidy()} standard errors and intervals}{Use
  \code{use_real_se = TRUE} (or \code{se_type = "real"}) for \code{RealSE}
  in both \code{std.error} and intervals. Current \code{tidy()} defaults
  to \code{ModelSE} (\code{use_real_se = FALSE}).}
  \item{MML fit statistics}{Use \code{fit_method = "plugin"} in
  \code{step_mfrm_diagnose()} (or read \code{plugin_infit_*} /
  \code{plugin_outfit_*} columns) for point-based fit statistics. Current
  MML diagnostics default to posterior integration.}
  \item{Workflow DFF threshold}{Use \code{diagnose = list(dff_min_obs = 2L)}
  in \code{mfrm_analysis()} or \code{dff_min_obs = 2L} in \code{step_mfrm_diagnose()} to match the older
  workflow default. Current workflows match \code{analyze_dff(min_obs = 10)}.}
  \item{\code{check_mfrm_connectivity()} argument order}{Name arguments
  after \code{category_support}; \code{category_policy} now occupies the
  position where \code{0.3.2} took \code{facet_formulas}. Passing a formula
  positionally raises an explicit migration error.}
}
}
\subsection{Results that need an additional check}{
\itemize{
  \item \code{model = "RSM"} always shares one set of step thresholds. For
  facet-specific thresholds, specify \code{model = "PCM"} and
  \code{step_facet}.
  \item Unverified extreme or separated scores, unobserved interaction cells,
  and unvalidated fixed-anchor bootstrap intervals are withheld rather than
  silently returned as finite estimates or zero-width intervals.
  \item \code{tidy()} no longer mixes \code{ModelSE} in \code{std.error}
  with \code{RealSE} in \code{conf.low}/\code{conf.high}.
  \item \code{augment(wf)$UnexpectedFlag} is \code{NA} (not \code{FALSE})
  when a standardized residual is unavailable.
}
}
}
\section{Read a saved fit without changing its history}{
For an additive fit or a fitted workflow, inspect
\code{summary(x)$migration}. Compare \code{calibration_version} with
\code{reader_version}. An unknown version cannot be recovered from the
class name. Keep the original source, script, input rows and unrounded
outputs. The reader can recompute a display without changing the saved fit.
For example, if a fit calibrated with 0.4.18 records its version,
reading it with 0.4.27 should show 0.4.18 as the calibration version
and 0.4.27 as the reader. To reproduce the original table, retain the
output from the original session. Check \code{action} and all the
\code{notes} together.

The variance components used to plan a future assessment may have
been estimated separately. For a G-study or workflow, inspect
\code{summary(x)$g_study_provenance}. The fields \code{g_study_mfrmr}
and \code{g_study_method} identify that calculation. The version is
\code{unknown} when missing. Rebuilding a D-study table or report does
not re-estimate the variance components. Retain the original table to
reproduce the displayed projections.
\describe{
  \item{\code{read}}{The recorded settings allow inspection. Check the
  separate readiness result and the status of each comparison.}
  \item{\code{check_intervals}}{Match the interval basis before comparing
  two tables. The same location can have a 95\% interval covering zero
  with Real SE and excluding zero with Model SE. Choose the basis before
  inspecting the result. Neither interval tests a difference between raters.}
  \item{\code{rediagnose}}{Recover the original settings and rerun
  \code{\link{step_mfrm_diagnose}}. Without the minimum rating count,
  the workflow keeps the cutoffs in \code{migration$cut_scores} and
  withholds classifications. Check the group counts and adjustment
  family before interpreting earlier group screens.}
  \item{\code{refit}}{Some EAPs lack verified integration precision.
  Refit the original ratings with automatic integration or check a
  higher order. Inspect \code{person_quadrature_check} for manual
  integration. A valid facet interval does not verify a person's EAP.
  Overall EAP reliability needs all contributing posterior SDs.}
  \item{\code{recover_specification}}{Recover missing calibration settings
  from the original script. To change the population, integration rule or
  model, refit the original ratings. Incompatible calibrations can stop
  before a summary is available. Keep the original file for reproduction
  in its original version.}
}
Older objects may have no record of how repeated rating cells were
handled. If the same person and original facet levels occur more than
once in the retained rows, review the occasions and refit with
\code{repeated_ratings = "review"}. Choose \code{"independent"} only
when conditional independence is justified. An absent repeat policy
alone does not invalidate a design with unique cells.

In \code{predict(fit, type = "wle")}, \code{convergence_not_recorded}
identifies a saved WLE without a recorded solver status. It gives no
assurance of convergence. \code{not_computed} denotes an absent score.
A calibration with nonunit weights can retain point estimates but
cannot supply validated standard errors. If the fit basis or screening
limits are unavailable, recover those settings before rerunning
\code{step_mfrm_diagnose()}. A retained cutoff records the rule, not
its classification results.

For each cutoff compare \code{FiniteMeasureCount}, \code{ModelIntervalCount}
(finite 95\% model intervals), \code{DecisionEligible} and \code{PendingCount}.
At an interior cutoff a highest or lowest possible score can resolve a
decision even when ordinary JML has no finite estimate. A 90\% borderline
screen answers a separate question about uncertainty near that cutoff.
}
\section{Recheck what raters shared}{
If raters heard different recordings of the same script, recover the
recording identifiers from the original assignments. Run
\code{\link{check_mfrm_connectivity}} with \code{response_id} identifying
each recording. For a result \code{x} with the graph retained, compare
\code{summary(x)$pair_counts} with
\code{summary(x, unit = "response")$pair_counts}. The latter counts
direct overlap on the same recording. If the recording identifiers
are missing, shared scripts alone cannot establish that overlap.

Inspect \code{without_common} in the response summary to see which
raters remain connected after removing all recordings rated by everyone.
This checks the assignment. To see how much those recordings affect a
severity contrast, refit with and without them and check whether the
same contrast can still be estimated.
}
\section{Check the targets in a saved D-study}{
Use G for relative standing and Phi for decisions against a fixed
standard. To reproduce the separate targets introduced in 0.4.16, check
\code{TargetG} and \code{TargetPhi} in the results from
\code{\link{mfrm_d_study}}. For an ANOVA or MINQUE(0) grid,
look in the \code{coefficients} table. The saved settings and projection tables
must agree. This includes the original G-study in a multivariate
D-study. A complete pair recorded together can supply the targets
if another record is incomplete. When the records conflict or no
complete pair can be recovered from the fragments, recreate the
G-study with the original ratings, design and both intended targets.
Earlier versions could select a different recommendation when records
disagreed. If no record remains, the reader uses 0.80 as a reference
only. Inspect \code{summary(g)$target_note} before using a plan.
\code{MeetsTargetG} and \code{MeetsTargetPhi} use the saved targets.
\code{MeetsG80} and \code{MeetsPhi80} always use 0.80. An unavailable
coefficient gives \code{NA} for both checks on that coefficient.

For an older REML object, read \code{summary(g)} before using stored
recommendations. If convergence cannot be verified, the current reader
withholds the coefficients and plans. Refit from the original ratings.
To examine uncertainty for a balanced study, try
\code{mfrm_d_study(g, d_interval = "mls")} and inspect \code{PhiDecision}.

In the example below, two raters scoring four criteria give G about
0.8042792. It rounds to 0.8043 but falls short of a target of 0.8043.
Phi is about 0.7684 and exceeds 0.75. Of the three plans, the smallest
qualifying counts are three raters for G and two for Phi. Replacing
both targets with 0.80 would reverse these counts. Use the original
targets and the unrounded comparisons. These projections depend on the
study design and do not establish a universal minimum.

If the figure shows a different target, check the original \code{plot()}
call. A target supplied to the plot changes only the display. To compare
plans against new targets in the table, supply \code{target_g} and
\code{target_phi} to \code{\link{mfrm_g_study}} or
\code{\link{step_mfrm_gtheory}} and regenerate the projections.
}
\section{Recheck allocation and panel comparisons}{
Recompute explicit D-study plans from their assignments. Older ANOVA
and MINQUE(0) results could treat the residual as common to all cells.
Check numeric row weights and compare \code{G} with \code{PairG} for
different rater panels. Refit a saved REML analysis if its design matrices
are missing. For a balanced crossing with one or two random facets,
recomputing a REML Phi interval from retained ratings can now give a wider
interval. With few tasks the earlier approximation can overstate the
lower limit. Inspect \code{attr(ci, "status")} after
\code{ci <- confint(g, component = "coefficients")}. Compare with
\code{confint(g, component = "coefficients", phi_method = "logit_delta")}
for the previous interval method. Keep the original output to reproduce
published limits exactly. The method choice does not refit the model.
Inspect \code{SinglePerson} and \code{Status} in newly computed
MML facet contrasts before reusing an earlier interval.
}
\section{Recheck decision plots and plan comparisons}{
For earlier workflow plots made with a custom minimum rating count,
recreate \code{type = "cut_sensitivity"} from the diagnosed workflow.
Earlier plots could revert to two ratings per person and disagree with
the decision table. Check \code{attr(p, "cut_table")$DecisionEligible}
against the summary at the same cutoff. If an unadjusted JML extreme
can be classified at an interior cutoff only, the eligible count can
change across cutoffs. Check the table even if an old figure showed
just one count. A plot of the fit alone needs
an explicit \code{min_obs_for_decision} to match a custom rule.
Regenerate reports with embedded figures.

For paired multivariate D-study comparisons, a request such as
\code{compare_mfrm(plans, score = "Content", assumption = "normal",
level = 0.90)} now uses the requested level. Earlier versions could
reject that argument as a testlet option. The default remains 0.95.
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
\section{Settings to specify for replication}{
\describe{
  \item{Assignment checks}{
  In calls to \code{\link{check_mfrm_connectivity}} from 0.3.2, name
  arguments after \code{category_support}. The next position now takes
  \code{category_policy}, where 0.3.2 took \code{facet_formulas}.
  The new \code{pair_plan} argument comes last and is optional.
  For a fixed-pair schedule, supply the original plan alongside the
  ratings and score limits. A roster built from observed ratings alone
  can leave out people who were never scored.}
  \item{Population and identification}{
  For the earlier fixed standard-normal RSM or PCM convention used in
  0.3.2, specify \code{population_formula = NULL, population_sd = 1}.
  This reproduces that population assumption only. With ordinarily
  centered facets, current MML estimates the mean and SD by default.
  For partially anchored facets, select
  \code{spec = list(centering_scope = "remainder")} only if free
  elements were originally constrained to sum to zero.
  Similarly, \code{fit_mfrm_drift()} now defaults to
  \code{person_mean = NULL, person_sd = NULL} to freely estimate the cohort
  ability mean and SD (with Wave-1 rater sum-to-zero centering when no rater
  anchor is supplied). Pass \code{person_mean = 0, person_sd = 1} to reproduce
  the pre-0.4.9 fixed \eqn{N(0, 1)} population assumption.}
  \item{JML and screening}{
  Direct fits, batches and workflows now agree on \code{xtreme = 0}.
  Where the adjustment preserves score order and discrimination is fixed,
  repeat the 0.4.5 workflow setting with
  \code{step_mfrm_measure(wf, method = "JML", xtreme = 0.3)} or supply
  \code{measure = list(xtreme = 0.3)} to \code{mfrm_analysis()}. Check the original
  \code{fit$control$xtreme} before refitting. A change in this setting
  can change the number of usable Fair averages and pass rates.
  It can also change Laplace-penalized JML calibration.
  When an unanchored extreme total needs adjustment and discrimination
  is freely estimated, use zero. The earlier positive setting could
  make estimates depend on the scale origin. Saved fits with adjusted
  totals that predate the order checks require refitting.
  Refit from the original ratings and weights, then repeat diagnostics.
  Earlier versions could give a spurious endpoint for an unreachable
  adjustment or underadjust GPCM and Laplace-penalized JML when a person's
  weights summed to less than one. Repeating the setting does not reproduce
  those errors. Compare person tables, predictions and cutoff denominators.
  For DFF, \code{analyze_dff(min_obs = 10)} and the workflow
  (\code{dff_min_obs = 10L}) now share the same default of 10 ratings per
  group. Pass \code{dff_min_obs = 2L} to reproduce the pre-0.4.8 workflow
  threshold. Compare tested levels and the size of the adjustment family.}
  \item{Confidence level and missing-value arguments}{
  Non-\code{tidy()} public functions and S3 methods now use \code{level} as
  the primary confidence-level argument (\code{conf.level} on
  \code{summary.mfrm_fit()}, \code{summary.tidymfrm()},
  \code{summary.mfrm_testlet()}, \code{compare_mfrm()},
  \code{format_mfrm_table()}, and \code{render_mfrm_report()}, and
  \code{ci_level} on \code{fair_average_table()} and
  \code{predict.mfrm_testlet()}, are deprecated aliases that emit a warning of
  class \code{"mfrm_deprecated_arg"}). \code{tidy()} methods continue to use
  \code{conf.level} following \pkg{generics}/\pkg{broom} conventions.
  \code{fit_mfrm_drift()}, \code{fit_mfrm_testlet()}, and
  \code{check_mfrm_testlet_design()} now use \code{"error"} instead of
  \code{"fail"} (\code{"fail"} remains accepted with a deprecation warning);
  \code{fit_mfrm_drift()} and \code{mfrm_g_study()} default to
  \code{missing = "error"}, while \code{fit_mfrm_testlet()} and
  \code{check_mfrm_testlet_design()} keep \code{missing = "omit"}.}
  \item{Parameters and intervals}{
  Match \code{coef(f, type = "free")} to \code{vcov(f)} and
  \code{confint(f, component = "free")}. Reported levels and free
  coordinates differ. Use \code{coef(f, type = "interactions")} for
  interaction cells. For facet, rater and person tables, \code{tidy()} now
  defaults to \code{ModelSE} for both \code{std.error} and intervals
  (\code{use_real_se = FALSE}), matching \code{confint()} and
  \code{summary()}. Pass \code{se_type = "real"} or
  \code{use_real_se = TRUE} to reproduce \code{RealSE} intervals and
  matching \code{std.error}. Keep \code{interval.se} and
  \code{interval_basis} to audit earlier tables.
  Specify \code{se_type = "model"} in both \code{tidy()} and
  \code{confint()} for model-based comparisons.}
}
}
\section{Rechecking diagnostic reports}{
Check \code{tidy(wf, "raters")$fit_basis}. With MML, the primary Infit
and Outfit columns now default to posterior integration. To recover the
earlier point-based columns without changing the screen, use
\code{plugin_infit_mnsq}, \code{plugin_infit_zstd} and the corresponding
\code{plugin_outfit_} columns. To use point estimates for screening too,
set \code{fit_method = "plugin"} in \code{step_mfrm_diagnose()}.
For a saved fit, \code{diagnose_mfrm(fit)} rebuilds the diagnostic table.
The calibration tables \code{fit$facets} and \code{fit$person} retain
plug-in values in unprefixed columns. Real SE still uses plug-in Infit.

The plug-in correction remains off by default. To add the Wilson-Hilferty
\eqn{q/3} term, refit with \code{whexact = TRUE} in \code{mfrm_analysis()}
or \code{step_mfrm_measure()}, or \code{control = list(whexact = TRUE)}
in \code{fit_mfrm()}. Posterior ZSTD already includes the term.


Re-run \code{\link{step_mfrm_diagnose}} with the original fit basis,
limits, group settings and cut scores before using stored rater flags.
The location screen uses the unweighted mean of finite rater locations,
including fixed raters. Older screens measured distance from zero.
The distance must exceed both 1 logit and twice the sample SD, which is
impossible for five or fewer finite raters. In such small panels, raters
without an Infit flag are now labelled \code{"No fit flag (location N/A)"}
rather than \code{"No flag"}, and \code{LocationScreenStatus} /
\code{location_screen} records \code{"not_applicable_small_panel"}. A missing ZSTD outside the
Infit range now contributes to the unavailable count. The element screen
in \code{\link{diagnose_mfrm}} applies a different rule (Infit or Outfit
MnSq without ZSTD gating).

The label \code{Acceptable} becomes \code{No flag}.
The label \code{Misfit (Unpredictable)} becomes \code{Above Upper Fit Bound}.
Replace comparisons of label strings with \code{tidy(wf, "raters")$screen_flagged}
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
For Word, Markdown, or HTML reports, \code{include_rater_cards = FALSE} omits
individual feedback while retaining identifiers in other tables. To share an
anonymized report, replace identifier columns in the input data before fitting.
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
  Recheck comparisons across separate rater panels. If an older summary
  cannot establish which locations share a scale, rerun the original
  \code{compare_methods} call and inspect \code{RatersExcluded}.
  Regenerate reports that showed zero-width bootstrap intervals for fixed
  anchors. A fixed value carries no estimate of its external uncertainty.
  If the calibration was correct, repeat ambiguous contrasts with an
  explicit target. Rebuild weighted workflows from the intended fit and
  original planned cells and panels. For a legacy workflow missing these
  definitions, observed linkage can be recomputed but planned coverage
  and panel resistance cannot be verified. Check the number and order of
  rows in older multi-model testlet AIC and BIC results.}
  \item{Predictions and generated data}{
  Check missing IDs in the supplied person column. Earlier predictions
  could substitute zero or a population mean. Correct the ID or specify
  the intended ability with \code{theta} and predict again.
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
\section{Reproducing a plot}{
Wright maps now default to \code{person_fill = "fair_average"} for
\code{"histogram"} and \code{"dots"}, reserving colour strictly for person
expected ratings and drawing facet and step markers in dark neutral shapes
without colour encoding. Pass \code{person_fill = "constant"} to reproduce
solid histogram bars with the right-hand Fair average ruler. To keep a
numeric ruler beside shaded Wright maps, supply \code{fair_average = TRUE}.
Wright maps now spread crowded facet columns horizontally. Use the
interactive plot or the coefficient table to identify individual elements.
Rater and pathway plots use the full normal quantile for 95\% Real-SE
intervals. Compare their endpoints with \code{tidy(f, se_type = "real")}.
The \code{"persons"} plot now uses the normal quantile from \code{confint()}.
To reproduce the previous 1.96 multiplier for positive Real SEs, pass
\code{level = 2 * pnorm(1.96) - 1}. Fixed locations have no estimated interval.
For a GPCM workflow, category curves now follow the fitted model plot
when no context is given. To reproduce the earlier conditional curve,
supply the first retained rating's facet values as a one-row
\code{newdata} data frame. To show stored and additional cutoff lines
together, pass their combined numeric vector in \code{cut_scores}.
}
\section{Group comparisons since 0.4.15}{
Eligible two-group latent regressions fitted in 0.4.15 retain both
predictors for checking overlap. You can use these saved fits with
\code{\link{mfrm_group_contrasts}} in 0.4.27. For fits saved before
0.4.15, refit with \code{\link{fit_mfrm}} using the original ratings,
\code{person_data} and \code{population_formula} before requesting
group comparisons. Updating the package cannot recover missing predictor
columns. A coefficient interval alone does not establish support for a
comparison at a particular covariate value.

Recompute comparisons from the saved fit. A saved result table still
contains the checks used when it was created. The defaults
\code{primary = NULL} and \code{adjust = "none"} retain pointwise
intervals without designating a primary row. Select columns by name
to accommodate \code{Primary} and \code{Adjustment}.

Recheck sandwich results even when many examinees share raters and
the regression alone remains full rank. Since 0.4.16, if removing all
ratings of one examinee makes a particular contrast unidentified in
the joint regression and facet design, that row is withheld with
\code{single_person_regression}. Inspect the \code{single_person}
attribute for the same dependence with model-based intervals. The
check also applies after splitting raters by group.

Using the stored coefficients leaves the original calibration intact.
Specifying a proper subset of shared raters as invariant requests a
separate fit with the remaining shared raters split by group. Keep
the \code{anchor_reason} and inspect both statuses in the
\code{sensitivity} attribute when a refit occurs.

In the assessment report manifest, cite \code{calibration_mfrmr}
for the original fit, \code{group_refit_mfrmr} for a split refit
when present, and \code{report_mfrmr} for the software that produced
the report. An unrecoverable calibration version is \code{unknown}.
Consult your original session record in that case.
}
\section{Reviewing scores and group comparisons from before 0.4.14}{
\itemize{
  \item Recompute Warm scores when a short rating design spans widely
  separated difficulties. The largest weighted likelihood determines
  the score. Distinct tied maxima yield \code{multiple_maxima} and no
  score, standard error or decision.
  \item For testlet scoring, check interactions whose level names contain
  colons. Compare both facet levels separately. People with an ID and no
  usable ratings count toward \code{PendingCount} and remain outside the
  pass-rate denominator.
  \item For \code{\link{analyze_dff}} with designated anchors, compare
  unadjusted contrasts before comparing adjusted p-values. Reporting
  thresholds can change the set of tests included in the adjustment.
  The small-sample sandwich approximation uses the smallest contributing
  group size and can be conservative.
}
}
\section{Changes in 0.4.13}{
\itemize{
  \item \code{analyze_dff()} and \code{step_mfrm_diagnose()} now run a
  multi-group omnibus test (with protected pairwise follow-ups in
  \code{$pairwise} / \code{summary(wf)$dff_pairwise} /
  \code{tidy(wf, "dff_pairwise")}) when \code{group} has three or more levels
  and \code{focal} is \code{NULL}. Pass both \code{reference} and
  \code{focal} (or \code{dff_reference} and \code{dff_focal}) to restrict
  screening to a single pair.
  \item \code{purify = TRUE} and \code{anchor_levels} (workflow:
  \code{dff_purify} and \code{dff_anchor_levels}) are available for
  two-group and multi-group \code{"mml_lrt"} and \code{"cml_lrt"} DFF tests.
}
}
\section{Changes in 0.4.12}{
\itemize{
  \item Multi-facet \code{model = "GPCM"} calls in \code{fit_mfrm()},
  \code{mfrm_analysis()}, and \code{fit_mfrm_testlet()} now require an
  explicit \code{slope_facet} (and \code{step_facet}, \code{"Common"}, or
  \code{step_formula} when multiple \code{slope_facet} families are named).
  Legacy multi-facet \code{GPCM} calls that passed only \code{step_facet}
  must add \code{slope_facet} explicitly (for example,
  \code{slope_facet = "Criterion"}).
  \code{check_mfrm_connectivity(model = "GPCM")} continues to work without
  \code{slope_facet}.
  \item \code{summary(fit)$facets} now displays posterior-integrated
  \code{InfitMnSq}/\code{OutfitMnSq}/\code{InfitZSTD}/\code{OutfitZSTD} for
  \code{MML} fits, matching \code{print(summary(fit))}, \code{summary(wf)},
  \code{tidy()}, and \code{diagnose_mfrm()}. The raw \code{fit$facets} table
  retains plug-in values, and Excel Table 7 documents its plug-in basis.
  \item Printed summaries and \code{tidy()} withhold estimates and SEs for
  boundary-separated, rank-unidentified, or unobserved elements and for
  siblings whose sum-to-zero origin is shifted in the same unanchored facet.
  Use \code{mfrm_contrasts()} for identified pairwise differences or anchor
  a non-extreme element.
  \item \code{classification_table()} supports \code{GPCM} and
  \code{mfrm_testlet} (adding \code{$eap_normal} for shrunk EAP decisions).
  \code{mfrm_calibration_bundle()} and \code{score_mfrm_bundle()} support
  frozen \code{mfrm_testlet} EAP scoring.
}
}
\section{Changes in 0.4.11}{
\itemize{
  \item Multi-facet \code{model = "PCM"} calls now require an explicit
  \code{step_facet} (or \code{step_formula}) in \code{fit_mfrm()},
  \code{mfrm_analysis()}, \code{check_mfrm_connectivity()}, and
  \code{fit_mfrm_testlet()}.
  \item \code{summary(wf)} now prints a compact \code{"summary.tidymfrm"}
  table summary, and \code{summary(fit)} displays \code{LogLik}, \code{AIC},
  and compact facet, step, and slope tables.
  \item \code{mfrmr_output_guide()} is no longer exported. Use the FACETS Table
  7/13/14 column map in the \emph{Fair Average} guide
  (\code{articles/fair-average-guide.html}), or call
  \code{export_facets_tables(fit, format = "list")}.
  \item \code{convert_mfrm_metric()} is no longer exported. Use the normal-metric
  (\eqn{D = 1.7}) rescaling recipe in the \emph{GMFRM in Practice} guide
  (\code{articles/gmfrm-practice.html}).
  \item \code{mfrm_analysis()} keeps positions 1--7 identical to \code{0.3.2}
  (\code{data}, \code{person}, \code{facets}, \code{score}, \code{model},
  \code{method}, \code{step_facet}) and requires names for all arguments after
  \code{step_facet} (or stage lists \code{measure}, \code{gtheory}, and
  \code{diagnose}).
  \item \code{tidymfrm()} and \code{apply_empirical_bayes_shrinkage()} are
  deprecated with warnings. Use \code{mfrm_analysis()} for a workflow and
  \code{fit_mfrm(..., facet_shrinkage = "empirical_bayes")} for facet
  shrinkage. This option does not add the person columns previously
  requested with \code{shrink_person = TRUE}. Keep the original results
  if your analysis depends on those columns.
  \item \code{render_mfrm_report(anonymize = ...)} has been removed. Replace
  identifier columns in the input data before fitting when sharing an
  anonymized report.
}
}
\section{Changes from GitHub 0.4.5}{
\itemize{
  \item Inspect the stored \code{fit$encoding$step_facet} and step table.
  Earlier calls with \code{model = "RSM"}, a facet name in
  \code{step_facet} and \code{category_support} could fit separate
  thresholds while reporting RSM. To reproduce those thresholds, refit
  with \code{model = "PCM"} and keep the same facet and bounds.
  If the earlier call ignored the facet and used shared steps, omit
  \code{step_facet}. Verify the step count and the predicted probabilities.
  \item If a numeric ID lost digits or two labels were combined, import
  the original IDs as text. Verify the person and facet counts, repeated
  cells and assignment roster. Recover any anchor values in logits from
  the calibration records. Refit from the corrected inputs.
  \code{update()} reuses the saved design and cannot repair it.
  \item For score matrices with recorded input failures, rerun the batch
  using the intended \code{rating_min} and \code{rating_max}. To reproduce
  a previous scale for comparison, set both bounds to the values recorded
  in the earlier fit. Check them against the rubric before reporting.
  \item Recheck RSM, PCM and GPCM results before
  using saved Fair averages or pass rates, especially when interactions
  include unobserved combinations. Regenerate person tables with
  \code{as.data.frame(fit, component = "person")}, predictions with
  \code{predict()}, and decisions with \code{summary(workflow)$decisions}.
  Recreate any report used for a decision. Reading stored fields directly
  returns the old values. If the design or estimation information needed
  to verify the scores is missing, refit from the original ratings.
  \item If a facet is named \code{Person}, select the person table in
  \code{fair_average_table()} by the original person column name.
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
\examples{
d <- load_mfrmr_data("example_core")
f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
              model = "RSM", method = "MML", rating_min = 1, rating_max = 4,
              control = list(quad_points = 31L, mml_integration = "auto"))
# Record the calibration version and selected integration order.
summary(f)$migration[c("calibration_version", "reader_version", "action",
                        "population", "population_sd", "quad_points")]
f$provenance$manifest[["calibration_mfrmr"]]
f$quadrature_check[c("orders", "selected_order", "stable")]
# Compare the SAME coordinates across saved outputs. A free parameter
# can represent a combination of levels under centering constraints.
b <- coef(f, type = "free")
V <- vcov(f)
ci <- confint(f, component = "free")
stopifnot(identical(names(b), colnames(V)), identical(names(b), rownames(ci)))
tab <- tidy(f, "facets", se_type = "model")
limits <- confint(f, component = "facets", se_type = "model")
stopifnot(identical(paste(tab$facet, tab$term, sep = ":"), rownames(limits)))
stopifnot(isTRUE(all.equal(tab$conf.low, unname(limits[, 1]))),
          isTRUE(all.equal(tab$conf.high, unname(limits[, 2]))))
# Inspect reportable locations and their interval basis. Agreement here
# checks two views of one fit. Repeat with the archived source to compare versions.
head(tab[c("facet", "term", "estimate", "interval_basis", "conf.low",
           "conf.high", "inference_status")])

# Check a scoring plan before reusing it.
g <- mfrm_g_study(d, scores = "Score", facets = c("Rater", "Criterion"),
                  method = "urgenova", target_g = 0.8043, target_phi = 0.75,
                  d_study_grid = data.frame(Rater = 1:3, Criterion = 4))
summary(g)$g_study_provenance
summary(g)$targets
g$d_study[c("Rater", "G", "Phi", "MeetsTargetG", "MeetsTargetPhi")]
# The printed coefficient can look equal to the target.
two <- g$d_study[g$d_study$Rater == 2, ]
stopifnot(round(two$G, 4) == 0.8043, two$G < 0.8043,
          !two$MeetsTargetG, two$MeetsTargetPhi)
}
\seealso{\code{\link{mfrmr_messages}}, \code{\link{fit_mfrm}},
\code{\link{mfrm_analysis}}, \code{\link{mfrm_contrasts}}}
