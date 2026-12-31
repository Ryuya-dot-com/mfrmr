\name{analyze_dff}
\alias{analyze_dff}
\title{Screen raters, tasks or criteria for differential facet functioning}
\description{
Does a rater score one group more strictly after accounting for
proficiency? Supply a fit, a facet and the grouping column on the same
ratings. Check \code{eligibility} and \code{summary(x)$support} for shared
levels and person counts. In \code{table}, read \code{InferenceStatus} and
\code{InferenceReason} before interpreting a contrast or adjusted p-value.
With declared halo effects, replicated impressions cannot support these
tests. Inspect the reason for a withheld result before interpreting any
retained point differences.
}
\usage{
analyze_dff(
  fit, facet, group, data = NULL, focal = NULL,
  method = c("mml_lrt", "cml_lrt", "raju_welch", "mh", "logistic"),
  df_method = c("facets", "classical"), min_obs = 10, p_adjust = "holm",
  threads = 1L, repeated = c("screen", "withhold"), reference = NULL,
  purify = FALSE, anchor_levels = NULL)
}
\arguments{
  \item{fit}{A fitted model object returned by \code{\link{fit_mfrm}}.}
  \item{facet}{Character string naming the model facet to screen for differential functioning (e.g., \code{"Rater"} or \code{"Criterion"}).}
  \item{group}{Character string naming the grouping variable in \code{data} (e.g., examinee cohort or demographic group).}
  \item{data}{Optional \code{data.frame} containing \code{group} alongside the rating columns.
  Supply original grades when using \code{rating_levels}. Defaults to the retained calibration data.}
  \item{focal}{Optional character string specifying the focal group level in \code{group}. With default facet orientation, positive \code{Contrast} indicates higher severity/difficulty against the focal group.}
  \item{reference}{Optional reference label. Use one label per argument.
  With two groups, omitting \code{reference} selects the first sorted group
  other than \code{focal}. With three or more groups and \code{focal = NULL},
  \code{analyze_dff()} runs a multi-group omnibus test across all groups and
  stores multiplicity-adjusted pairwise follow-ups in \code{$pairwise}
  (\code{reference} sets the baseline group order). Supplying both
  \code{reference} and \code{focal} restricts analysis to that pair; supplying
  only \code{focal} warns about excluded groups.}
  \item{method}{Choose the adjustment for proficiency and the test.
  \code{"mml_lrt"} (default) and \code{"cml_lrt"} compare likelihoods
  before and after splitting the element by group. MML models group
  differences in ability. CML conditions on each person's total.
  \code{"raju_welch"} holds the calibration fixed for a two-group
  contrast or a multi-group Welch omnibus F test.
  \code{"mh"} compares stratified mean scores using Mantel-Haenszel
  matching. \code{"logistic"} uses cumulative-logit likelihood-ratio
  tests for uniform and non-uniform differences.}
  \item{df_method}{Degrees-of-freedom convention when \code{method = "raju_welch"} (\code{"facets"} or \code{"classical"}).}
  \item{repeated}{\code{"screen"} retains the screening statistics.
  With \code{"withhold"}, if a person has multiple ratings at any one level
  of the target facet across the selected groups, all inferential results
  for that comparison are withheld (both omnibus and pairwise inference in
  multi-group designs, including group standard errors). Descriptive
  contrasts are retained. If the hold applies, automatic purification
  is skipped even when requested. A recorded loss process that blocks
  calibration inference also blocks group tests and automatic purification
  for either setting, including split-model refits.}
  \item{min_obs}{Minimum required ratings per group for an element to be tested (default \code{10}, matching \code{dff_min_obs = 10L} in \code{\link[=mfrm_analysis]{mfrm_analysis()}} and \code{\link[=step_mfrm_diagnose]{step_mfrm_diagnose()}}). CML also requires this many ratings that inform the split.}
  \item{p_adjust}{Multiple-testing adjustment method passed to \ifelse{latex}{\code{stats::p.adjust}}{\code{\link[stats]{p.adjust}}} (default \code{"holm"}).}
  \item{threads}{Integer number of C++ worker threads for parallel split-element refits (default \code{1L}).}
  \item{purify}{Logical; if \code{TRUE} (supported for \code{method = "mml_lrt"} and \code{"cml_lrt"}), runs stepwise sequential scale purification so flagged elements are split across groups instead of contaminating the invariant anchor baseline. Returns details in \code{$purification}. Cannot be combined with \code{anchor_levels}.}
  \item{anchor_levels}{Optional character vector of facet levels designated as invariant anchors for \code{method = "mml_lrt"} or \code{"cml_lrt"}. Uses a free-baseline likelihood-ratio test holding only those levels invariant across groups (excluded from the test table with reason \code{"designated_anchor"}). Cannot be combined with \code{purify = TRUE}.}
}
\value{
An \code{mfrm_dff} object with \code{eligibility} for all levels,
\code{row_usage} for retained ratings, and \code{table} for two-group
contrasts or multi-group omnibus tests. Check \code{method},
\code{design} (\code{"pairwise"} or \code{"multigroup"}), \code{groups},
\code{reference} and \code{focal} for the comparison made.
Multi-group results include \code{omnibus}, \code{pairwise} and, for
parametric or logistic methods, \code{group_estimates}.

Both two-group and multi-group \code{"mml_lrt"} report person-clustered sandwich Wald statistics with approximate count-based \emph{F} / \emph{t} reference distributions (\code{SandwichStat}, \code{SandwichP}, \code{SandwichPAdj}, \code{SandwichFlagged}), alongside \code{SandwichP} in multi-group \code{pairwise}. Supports \code{print(..., type = c("contrast", "support", "pairwise"))}, \code{summary()}, and \code{plot()}.
}
\details{
\subsection{Method choice, contrast direction, and input alignment}{
Report the group order, facet
direction, matching or refitting method, anchors, repeated-rating policy
and adjustment family. An unexplained difference warrants review of the
assignment and rubric. A missing test gives no evidence of invariance.

When \env{_R_CHECK_LIMIT_CORES_} requests a core limit, native worker counts are capped at two. The default remains one worker.

Split-likelihood tests support unified, unpenalized RSM/PCM calibrations without
anchors, custom facet/step constraints, non-Person \code{noncenter_facet},
interactions or restricted category support. Unsupported specifications are
rejected rather than dropped; use \code{method = "raju_welch"} to test DFF on
the fixed calibration (preserving \code{noncenter_facet}, anchors, or GMFRM
scales), or \code{method = "mh"} / \code{"logistic"} for observed-score screening.
For the default \code{Sign = -1}, a positive contrast indicates greater
severity or difficulty for the focal group. Model contrasts are oriented as
focal minus reference in logits. MH reports a weighted within-stratum
difference in score points (reference minus focal for this sign).
With positive orientation the direction of the score difference reverses.

Supplied \code{data} must contain exactly the retained calibration
ratings and weights after applying the calibration missing-code, ID and weight rules. Supply either the original table or the retained ratings. Reordered ratings are matched by calibration columns. For identical ratings with distinct group labels, supply the original order if the labels cannot be matched to saved groups.
The \code{row_usage} table lists each retained calibration input row, its group label, and its selection as \code{"included"} (multi-group), \code{"reference"}, \code{"focal"}, missing group or other group before element-specific eligibility checks. Original row numbers are \code{NA} for older fits that did not store them.
Missing group values, including numeric \code{NaN}, and blank labels are
excluded as \code{"missing_group"}. The character label \code{"NaN"} is a
distinct group.
}

\subsection{Eligibility, support counts, and repeated ratings}{
Both likelihood refits must pass numerical readiness and likelihood checks.
Otherwise \code{SE}, \code{Statistic}, \code{pValue}, \code{pAdj} and
\code{Flagged} are \code{NA}, with \code{InferenceStatus}/\code{InferenceReason}.
\code{ElementsTested} in summaries counts available tests;
\code{ElementsUnavailable} counts unavailable rows. The separate
\code{eligibility} table covers all elements in the retained calibration data.
It shows rating counts (\code{ObsRef}, \code{ObsFocal}), distinct person
counts (\code{PersonsRef}, \code{PersonsFocal}), \code{MinObs},
\code{Eligible} and \code{Reason}. Several criteria on one person's
performance can satisfy the rating threshold. Check person counts too.
A level absent from both selected groups has reason \code{no_selected_ratings}.
Zero ratings in one group give \code{no_reference_ratings} or
\code{no_focal_ratings}. Other shortfalls give \code{below_min_obs}.
These levels count toward \code{ElementsExcluded} in the summary and stay
outside the test table and multiplicity adjustment. Earlier results lack
this information. If no level qualifies, the \code{mfrm_dff_no_eligible}
error condition carries the same \code{eligibility} table. An all-unavailable
\code{Flagged} count is \code{NA}. These checks do not establish finite-sample
test size or power.

Use \code{print(x, type = "support")} or \code{plot(x, type = "support")}
to inspect the counts behind a two-group or multi-group comparison. The table
\code{summary(x)$support} includes excluded elements. For each group,
\code{GroupPersons} counts distinct persons across all elements.
\code{Persons} counts those observed at this element and \code{SharedPersons}
counts how many of them also appear at another element of the same facet
within this group. Each person contributes at most once per element and group.
\code{Ratings} and the \code{Score_} columns count unweighted retained
ratings, including repeated ratings of the same person. A zero frequency
records an unobserved score on the fitted scale. \code{CountStatus} records
only whether the group has no ratings, falls below \code{min_obs} or meets it.
Use \code{eligibility} and \code{screening} for the actual test decisions.

For \code{"cml_lrt"}, \code{InformativePersons} and \code{InformativeRatings}
in \code{support} count people and ratings that can inform a split location.
The calculation uses only the selected groups and rows. A person needs a
total strictly between their lowest and highest possible totals and ratings
in at least two distinct combinations of element and group. Otherwise
conditioning on the total fixes the score sum for their only split cell.
For example, four criteria scored solely by one rater in one group cannot
inform that rater's location. A person with ratings in several groups has
one total across the selected groups.

\code{Eligible} records the initial screen on all selected ratings.
For eligible levels, inspect \code{CMLCountStatus} in \code{support}.
Each observed group needs two or more informative people and at least
\code{min_obs} informative ratings. The reasons for withholding a test
include \code{no_informative_person_group}, \code{single_person_group}
and \code{below_informative_min_obs}. A shortfall in any observed group
withholds the omnibus test and its follow-ups for that level, including
their standard errors. Such levels cannot be selected by automatic
purification.

Counts alone cannot establish a common scale. For example, splitting the
only rater shared by two groups can disconnect them. If the split has a
group with no informative people or the conditional location design loses
rank (\code{conditional_location_rank_deficient}), all group locations
and contrasts for that split are withheld. To compare a subset of groups
with shared assignments, rerun with explicit \code{reference} and
\code{focal} labels.

Two-group tables show \code{InformativePersonsRef}, \code{InformativePersonsFocal},
\code{InformativeObsRef} and \code{InformativeObsFocal}. Omnibus tables
show the smallest counts across groups observed at each level in
\code{InformativePersonsMin} and \code{InformativeObsMin}. The small-group
summary uses informative people for CML. MML retains people at either
endpoint because their ratings can inform the marginal likelihood.

For workflows, use \code{summary(wf)$dff_support} or
\code{plot(wf, type = "dff_support")}. Even when all elements are excluded,
the workflow and the \code{mfrm_dff_no_eligible} condition retain the counts.
For older results that lack counts, rerun the DFF analysis to use this display.

The screening column \code{RepeatedWithinPerson} and the overview count
\code{RepeatedLevels} identify opportunities for local dependence. Several
criterion ratings by one judge on one essay may share an impression (halo).
Repeated observations alone cannot establish halo. Conversely, absence of
a repeated pair cannot rule out other dependence. The default tests do not
estimate a person-by-rater halo term. Multiple-testing adjustment cannot
repair misspecified individual tests. For related joint modelling see
Farida et al. (2026), \doi{10.1177/01466216261516341}. The conservative
\code{repeated = "withhold"} option suppresses the entire family because
calibration is shared. It supplies no corrected test. An excluded level
can trigger this check if it occurs in the selected ratings.
A requested purification then has \code{enabled = FALSE}, zero iterations
and reason \code{repeated_person_level}. Its descriptive estimates use
the same baseline as \code{purify = FALSE}. Explicit \code{anchor_levels}
remain part of the specified model. In the absence of repeats the policy
leaves the screen and purification unchanged.

In \code{group_estimates}, read each \code{SE} with the corresponding
\code{Level} in \code{table}. A failed split fit withholds precision
for its element. A shared hold also removes group standard errors,
including the zero placeholder for the logistic reference group.
Counts and descriptive estimates remain available. A failed local
Welch cell alone does not invalidate the other converged local fits.

Inspect \code{summary(x)$screening} for each level's status, reason and
\code{InAdjustment}. The overview records the adjustment
method and \code{AdjustmentN}, the number of finite primary p-values
included in the adjustment (zero for \code{"none"}). Logistic
\code{NonUniformP} is separate. Earlier objects may lack eligibility
and adjustment metadata, in which case unknown counts are \code{NA}.
For workflows see \code{summary(wf)$dff_overview} and
\code{summary(wf)$dff_screening}.

When comparing a saved workflow with a new screen, check
\code{MinObs}, \code{PersonsFocal} and \code{InAdjustment} before
interpreting changes in \code{pAdj}. For example, two people rated on
four criteria each contribute eight ratings. This group meets a minimum
of two ratings and falls below ten. Excluding its rater can change Holm
adjustments for other raters even if their unadjusted p-values are
unchanged. Repeated ratings still come from only two people.

The workflow default before 0.4.8 was \code{dff_min_obs = 2L}. Use that
setting only if it matches the original analysis. A saved table alone
cannot establish the original threshold, the adjustment rule or the
number of distinct people. To recover missing counts, rerun
\code{\link{step_mfrm_diagnose}} with the original ratings, group column
and documented screening options. See \code{\link{mfrmr_migration}}.
}

\subsection{Mantel-Haenszel exact plan matching and mirror pairs}{
MH matches persons on the exact unweighted sum of selected category indices
(including the target) and the same rating plan. A plan records every
combination of fitted facet levels and how often it occurs, regardless
of row order. The first grade has index zero, the second index one, and so on.
The mean-score statistic uses the original rubric grades. Contrasts and their
standard errors are in rubric points. Multiplying the spacing by a common
positive factor rescales both by that factor. Unequal spacing can change
the test statistic even when the matching strata are unchanged.
Matching uses the same rule at all numbers of distinct totals. This
replaces pooled totals and the switch to ability quintiles above 25 totals.
The test pools contributions only from shared strata with variation.
Check the overlap before interpreting the comparison. Exact matching
can leave few ratings even when the initial group counts are large.
Matching does not correct dependence between repeated ratings.
MH distinguishes \code{no_common_rating_plan},
\code{no_common_strata} and \code{no_within_stratum_variation}.

In \code{summary(x)$screening}, \code{SharedPlans} counts plans represented
in both groups at a level. \code{SharedStrata} also requires a common
total, and \code{UsableStrata} requires positive within-stratum score
variance. \code{UsableRef} and \code{UsableFocal} count ratings
in those usable strata.

For distinct person counts, read \code{summary(x)$mh_persons} or
\code{summary(wf)$dff_mh_persons} by level and group. \code{Persons}
counts IDs with selected ratings, \code{MatchedPersons} counts IDs in
shared strata, and \code{UsablePersons} counts IDs in strata with
within-stratum score variation at this level. Each ID counts once per
level and group even if the number of ratings varies. An ID recorded in
both groups can count in both. The last two counts are zero when no
strata qualify and \code{NA} for levels excluded before matching.
These counts describe the observed scores even when inference is
withheld. Check \code{screening} for test availability.

The matching total includes the level being tested. A change at one level
can produce flags at other levels whose scoring has stayed the same.
For example, if two raters supply scores summing to 5, a score of 2 from
one implies a score of 3 from the other. At that fixed total, the two
group differences have opposite signs and the same test statistic.
\code{MirrorLevel} in the screening table identifies the other level
when both have exactly one shared plan, it is the same plan, each person
on it has one rating at each level in a single group, and both have
usable strata. This guarantee requires equal grade spacing. For uneven
grades the index total need not determine the sum of the grades, so
\code{MirrorLevel} is withheld. \code{MirrorPairs} counts these pairs. A missing label
does not establish independence.
The pair alone cannot identify which level changed. Keep both levels in
the specified adjustment family. Use other evidence to assess the source
of a difference.
}

\subsection{Split-likelihood, cumulative logit, and RajuSA-Welch checks}{
Facet signs and integration/optimizer controls are retained; observation weights
are retained for \code{method = "mml_lrt"}, whereas \code{method = "cml_lrt"}
requires unit observation weights on retained ratings.
The selected test method determines the refitting estimator. With
\code{method = "mml_lrt"}, both models are refitted by MML even if the
supplied calibration was estimated by JML.
MML refits retain source population covariates and add person-level group
impact when linearly independent. For a fixed-normal source, the refits
estimate group means when each person belongs to one group. Both models
use the same population design. A group varying within person cannot be
a person-level impact covariate. When a pair of groups is selected from
a larger regression, both refits use a basis of the retained population
design. For example, an indicator for an omitted group is zero throughout
and adds no parameter. The common-shift requirement below still applies.

Splitting an element changes the centering of its facet. The population
mean design must allow a common shift to preserve the baseline model
after the split. For a latent regression this is checked on the selected
persons, before adding group indicators. For example, an intercept or
a full set of factor indicators (\code{~ 0 + Form} for a factor
\code{Form}) permits this shift. A zero mean (\code{~ 0}) or a single
varying numeric predictor (\code{~ 0 + x}) does not. In that case
\code{population_location_constrained} withholds the split estimates,
tests and automatic purification. Review whether a free intercept is
substantively appropriate before fitting a different population model.
Changing the reference group cannot resolve the constraint.

CML tests condition on person totals and do not use a
population distribution. If the calibration records identify score-based
or quota selection that can affect these totals, ordinary CML tests and
automatic CML purification are withheld, including when the original fit
used another estimator. An effectively constant selection rule that can be
verified from the records does not trigger this hold.

The MML likelihood-ratio statistic is checked across two quadrature orders
(the source calibration's validated order pair when automatic refinement
stabilized, or the source order and twice that order plus one otherwise),
using the same order and integration mode for both models in each comparison.
The two statistics must be finite and agree within 0.001 times the greater of
one and the absolute refined statistic, with both models converged at both
orders. Inspect \code{quadrature_orders} and \code{InferenceReason} if a test
is withheld.

For cumulative logit screening, a linear program checks whether a
direction can widen any observed category interval on the latent scale
without narrowing any other observed interval. Complete or quasi-complete
separation (\code{logistic_separation}), rank deficiency, an inconclusive
boundary check or an unstable fit withholds the primary contrast and test.
If only the interaction model fails, the uniform test remains available
and \code{NonUniformReason} records the reason for the missing interaction
test.

RajuSA-Welch analysis holds the source calibration fixed, including GPCM
slopes, and appends a zero-valued group context without recalibration.
\code{ReferenceCellStatus} and \code{FocalCellStatus} identify each local
solution. If either is unavailable its reason accompanies the missing contrast.
\code{ReferenceCrossedExpected} and \code{FocalCrossedExpected} mark
source cells whose fixed endpoint correction crossed the expected total.
Check those cells before interpreting a group contrast.
Other fixed-calibration screens also withhold inferential output if the source is
not ready.
}

\subsection{Multi-group omnibus tests, pairwise follow-ups, and anchor purification}{
When \code{group} has three or more levels and \code{focal = NULL},
\code{analyze_dff()} fits a multi-group omnibus test in \code{$table} (also
stored in \code{$omnibus}) and protected pairwise follow-ups in \code{$pairwise}
(accessible via \code{print(x, type = "pairwise")},
\code{format_mfrm_table(x, component = "pairwise")},
\code{summary(wf)$dff_pairwise}, and \code{tidy(wf, "dff_pairwise")}).
For the MML, CML and cumulative logit likelihood-ratio methods, the
omnibus test compares models. Each follow-up uses a two-sided Wald
\emph{z} test of the contrast divided by its model SE. The pairwise
\code{Method} column identifies that test. The optional sandwich test
uses a separate reference distribution.
Within-element adjusted p-values are recorded in \code{pAdj}, global adjusted
p-values across all follow-ups in \code{pAdjGlobal}. A protected
\code{Flagged} requires both \code{OmnibusFlagged} and the within-element
\code{pAdj} below 0.05. The global column gives a separate comparison.
For MML the pairwise \code{SandwichP} is unadjusted. It does not determine
the protected flag. Eligibility
reports \code{GroupsObserved} and \code{GroupsEligible}. A level observed in
only one group is excluded with reason \code{single_group_only}. Every
observed group must meet \code{min_obs}. Multi-group \code{method = "mh"} checks strata
connectivity across groups and withholds disconnected levels with
\code{mh_group_strata_disconnected}. Multi-group \code{method = "mml_lrt"}
adds person-clustered sandwich omnibus Wald tests (\code{SandwichStat},
\code{SandwichF}, \code{SandwichDf1}, \code{SandwichDf2}, \code{SandwichP},
\code{SandwichPAdj}, \code{SandwichFlagged}) alongside pairwise
\code{SandwichDf} and \code{SandwichP} for robustness under within-person
dependence. Two-group \code{method = "mml_lrt"} likewise reports
\code{SandwichStat}, \code{SandwichF}, \code{SandwichDf1}, \code{SandwichDf2},
\code{SandwichP}, \code{SandwichPAdj}, and \code{SandwichFlagged}.
For a comparison of \eqn{G} observed groups, let \eqn{q = G - 1} and
let \eqn{m} be the smallest number of distinct people contributing to any
of those groups for that element. The sandwich calculation first projects
the coefficient covariance onto the space of group contrasts, then multiplies
it by \eqn{m/(m-1)}. This removes any common random location from the test.
For the resulting Wald statistic \eqn{W}, the working reference compares
\eqn{W(m-q)/(q(m-1))} with an \emph{F} distribution with \eqn{q} and
\eqn{m-q} degrees of freedom. The two-group case uses the same adjusted
\code{SandwichSE} and a two-sided \emph{t} test with \eqn{m-1} degrees of
freedom. Each follow-up uses the two groups in that comparison.
When \eqn{m} is at most \eqn{q}, or contrast covariance is rank deficient,
the sandwich test is unavailable. The count approximation does not estimate
cluster leverages or guarantee nominal size. It can have low power, especially
with few people in one group. Because between-person variance cannot
be estimated from a single examinee, elements with a one-person group are
withheld from both split-element LRT and sandwich tests (reason
\code{single_person_group}) and are excluded from \code{purify = TRUE} splits.
Groups with 2 to 4 persons emit a small-group caution in printed summaries.

Even large groups can depend on one person to separate a rater from
a criterion. For MML, if deleting one person's ratings would make a
split-element difference unidentified, \code{SandwichReason} is
\code{single_person_facet}. The sandwich SE and test are withheld for
that difference and for any omnibus test that includes it. Other
supported pairs and model-based tests remain available. A withheld
sandwich test cannot select an element in sandwich purification.
Inspect the shared assignments before interpreting a model-based result.
Rerun older analyses marked \code{saved_sandwich_needs_refit} to check
support. If an unchecked sandwich test selected a split, rerun the
entire comparison to verify its baseline.

For \code{method = "mml_lrt"} and \code{"cml_lrt"} (both two-group and
multi-group), \code{purify = TRUE} runs stepwise sequential purification so
flagged elements are split across groups instead of contaminating the invariant
baseline; iteration details are saved in \code{$purification} (including
\code{criterion}, which automatically switches to \code{"sandwich"} for
\code{"mml_lrt"} in both two-group and multi-group analyses when repeated
within-person ratings are present and screening is allowed).
An unavailable test cannot authorize a new split or reverse an existing
split. If all tests for the chosen criterion are unavailable, purification
reports \code{no_available_purification_test} and no split decision. If testing an
unsplit element would leave zero invariant anchors, it is skipped with reason
\code{no_remaining_anchor_element}. Alternatively, \code{anchor_levels} runs
a free-baseline LRT holding only the specified levels invariant across groups
(excluding them from the test table with reason \code{designated_anchor}).
Other levels observed in multiple groups retain group-specific locations,
including levels below \code{min_obs}. The threshold controls which tests
are reported. The resulting multiplicity adjustment may change.

Under strong group ability impact, fixed-calibration
\code{method = "raju_welch"} can be affected by \code{EAP} posterior
shrinkage; prefer \code{person_score = "WLE"} in \code{\link{fit_mfrm}} or
use \code{method = "mml_lrt"} to model group impact or
\code{method = "cml_lrt"} to condition on person totals.
}

\subsection{Saved objects from earlier versions}{
Earlier CML split results without informative counts cannot verify
support for their tests or automatic splits. Summaries and refreshed
workflows withhold these results with \code{saved_split_refits_need_review}.
If a saved split records a rank deficiency or a group with no informative
people, its locations, pairwise contrasts and largest absolute contrast
are also withheld. Other descriptive contrasts can remain available.
Rerun the analysis on the original ratings.

Earlier results may contain group standard errors or automatic splits
even when the corresponding tests were withheld. Summaries and refreshed
workflows suppress the affected precision and unsupported decisions.
Rerun an earlier purified analysis on the original data to recover
descriptive estimates without the unsupported splits.

An MH result saved before plan matching cannot establish that its groups were
comparable; rerun it on the original ratings to replace
\code{saved_mh_needs_refit} and to populate \code{mh_persons} and
\code{MirrorLevel}. Saved split-model results, summaries and workflows without
evidence of quadrature verification retain descriptive contrasts and withhold
inference (\code{saved_split_refits_need_review}). Older standalone summaries
may lack this evidence even when the original result has it; recreate the
summary from the result if available, or rerun \code{analyze_dff()} or
\code{\link{step_mfrm_diagnose}} with the original group and method.
Logistic screens and workflows record the version of the separation check;
without that record, methods withhold saved contrasts and inference
(\code{saved_logistic_needs_refit}) while keeping support counts available
(including earlier builds with the same package version; direct access to raw
fields of an old object still shows the original values).
}
}
\seealso{
\code{\link{mfrm_group_contrasts}} for ability differences,
\code{\link{estimate_bias}} for interactions between fitted facets,
\code{\link{plot.mfrm_fit}} for plots.
}
\examples{
# 1. Fit an RSM by MML and screen the criteria on that fixed scale.
ratings <- load_mfrmr_data("example_bias")
fit <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                model = "RSM")
dff <- analyze_dff(fit, facet = "Criterion", group = "Group", data = ratings,
                   reference = "A", focal = "B", method = "raju_welch")
# Count people as well as ratings. Each person contributes twice per criterion.
dff$eligibility
# Positive means harder for B than A. Accuracy and Language have opposite
# signs here. Check both criteria against the rubric and assignments.
dff$table[, c("Level", "Contrast", "pAdj", "InferenceStatus", "InferenceReason")]
summary(dff)$screening
summary(dff)$overview[c("MinObs", "ElementsExcluded", "Adjustment", "AdjustmentN")]
plot(dff)

# 2. Inspect group person counts, score frequencies, and paginated support plots
print(dff, type = "support")
plot(dff, type = "support", palette = "viridis")
plot(dff, type = "support", per_page = 2, page = 1)

# 3. Stratified Mantel-Haenszel screen and matched person counts
mh <- analyze_dff(fit, facet = "Rater", group = "Group",
                  data = ratings, method = "mh")
summary(mh)$screening
summary(mh)$mh_persons

# 4. Default split-element MML LRT and conservative repeated-rating guard
dff_mml <- analyze_dff(
  fit,
  facet = "Rater",
  group = "Group",
  data = ratings,
  reference = "A",
  focal = "B",
  method = "mml_lrt"
)
summary(dff_mml)$screening
# Positive severity here means stricter scoring for B than A.
# Compare the adjusted LRT and person-clustered Wald results separately.
dff_mml$table[, c("Level", "Contrast", "pAdj", "SandwichPAdj", "InferenceStatus")]

dff_guarded <- analyze_dff(
  fit,
  facet = "Rater",
  group = "Group",
  data = ratings,
  reference = "A",
  focal = "B",
  repeated = "withhold"
)
summary(dff_guarded)$screening
# Repeated ratings trigger withholding. The descriptive contrasts remain.
dff_guarded$table[, c("Level", "Contrast", "InferenceReason", "pAdj")]
stopifnot(all(is.na(dff_guarded$table$pAdj)),
          all(is.na(dff_guarded$table$SandwichPAdj)),
          any(is.finite(dff_guarded$table$Contrast)))

# 5. Multi-group omnibus DFF, pairwise follow-ups, and purified/anchored CML LRT
persons <- sort(unique(ratings$Person))
g3 <- setNames(rep(c("G1", "G2", "G3"), length.out = length(persons)), persons)
ratings$Group3 <- g3[ratings$Person]
dff_mg <- analyze_dff(fit, facet = "Rater", group = "Group3", data = ratings,
                      method = "raju_welch")
print(dff_mg, type = "pairwise")
# Here every follow-up is available. Check the global family separately.
pw <- dff_mg$pairwise
stopifnot(all(is.finite(pw$pValue)),
          isTRUE(all.equal(pw$pAdjGlobal, p.adjust(pw$pValue, "holm"))))
plot(dff_mg, type = "review")

dff_pur <- analyze_dff(fit, facet = "Criterion", group = "Group3", data = ratings,
                       method = "cml_lrt", purify = TRUE)
dff_pur$support[c("Level", "Group", "Persons", "InformativePersons",
                  "Ratings", "InformativeRatings", "CMLCountStatus")]
dff_pur$purification
dff_anc <- analyze_dff(fit, facet = "Criterion", group = "Group3", data = ratings,
                       method = "cml_lrt",
                       anchor_levels = c("Content", "Organization"))
dff_anc$table[, c("Level", "Statistic", "pAdj", "Flagged")]
# These two criteria were assumed invariant, so they have no test result.
subset(dff_anc$eligibility, Reason == "designated_anchor", select = c(Level, Reason))
}
