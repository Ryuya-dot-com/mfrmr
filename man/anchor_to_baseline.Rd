\name{anchor_to_baseline}
\alias{anchor_to_baseline}
\title{Link a new cohort to selected baseline estimates}
\description{
Use a baseline fit and new ratings to put two cohorts on a common scale.
Choose stable raters or criteria in \code{anchor_facets}. First compare
\code{n_requested}, \code{n_common} and \code{n_anchored} in \code{summary()}
to see which anchors actually set the scale. The linked model is in
\code{fit}. A fixed value alone cannot tell you whether it changed.
}
\usage{
anchor_to_baseline(
  new_data, baseline_fit, person, facets, score, anchor_facets = NULL,
  include_person = FALSE, weight = NULL, model = NULL, method = NULL,
  anchor_policy = "warn", mml_integration = NULL, centering_scope = NULL,
  ..., drift_reference = NULL)
}
\arguments{
  \item{new_data}{A \code{data.frame} of observed ratings from the new administration or wave.}
  \item{baseline_fit}{A fitted baseline model object from \code{\link{fit_mfrm}}.}
  \item{person}{Character string naming the person identifier column in \code{new_data}.}
  \item{facets}{Character vector naming non-person facet columns in \code{new_data}.}
  \item{score}{Character string naming the numeric score column in \code{new_data}.}
  \item{anchor_facets}{Baseline facets to anchor. The default requests all
  non-person facets from the baseline. Each name must occur once and be
  present in the baseline. An unknown name stops the analysis, regardless
  of \code{anchor_policy}. Only levels present in the retained new ratings
  can be fixed. Missing baseline levels in the new ratings follow
  \code{anchor_policy}.
  Common facets inherit their sign orientation (\code{positive_facets}).
  Conflicting sign overrides are rejected.}
  \item{include_person}{If \code{TRUE}, also fix matching person or script abilities to their finite baseline estimates using ordinary RSM/PCM JML or MML. Use \code{anchor_facets = character()} to use ability benchmarks alone. Intervals condition on the supplied baseline values.}
  \item{weight}{Optional observation weight column name in \code{new_data}.}
  \item{model}{Optional model family override; defaults to \code{baseline_fit}'s model.}
  \item{method}{Optional estimation method override; defaults to \code{baseline_fit}'s method.}
  \item{anchor_policy}{Policy for anchors absent from \code{new_data} (\code{"warn"}, \code{"error"}, or \code{"silent"}).}
  \item{mml_integration}{Optional MML quadrature mode override.}
  \item{centering_scope}{Optional centering scope. The default \code{"auto"} uses applied anchors to set the origin on each anchored facet. See \code{\link{fit_mfrm}} for the explicit \code{"remainder"} and \code{"facet"} constraints.}
  \item{drift_reference}{Optional data frame of stable baseline anchor IDs with columns \code{Facet} and \code{Level}, for the unified engine. Reference elements set the origin for non-reference elements in the same facet.}
  \item{...}{Additional arguments forwarded to \code{\link{fit_mfrm}}.
  Specify each setting once, directly or in \code{spec} or \code{control}.
  The baseline supplies the individual anchors. Use \code{fit_mfrm()}
  directly for a custom \code{anchors} table.}
}
\value{
An S3 object of class \code{"mfrm_anchored_fit"} containing \code{fit}
(the linked calibration), \code{diagnostics}, \code{baseline_anchors}
(all requested baseline values) and \code{drift} (one row per applied
anchor). Compare the two sets of facet and level identifiers to document
which benchmarks actually linked the cohorts.
In \code{summary()}, \code{n_requested} counts the baseline values
requested, \code{n_common} counts matches in the retained ratings and
\code{n_anchored} counts the values fixed in the linked fit.
In \code{drift_summary}, \code{N_Available} counts finite differences.
\code{Mean_Drift} and \code{Max_Drift} summarize their absolute values.
\code{N_Screened} counts available flags and sums to \code{n_available}.
If no flag is available, \code{N_Flagged} is missing.
}
\details{
A labeled baseline carries its construct, endpoints and decision rule to
the linked fit. Omitting \code{direction} or passing \code{NULL} keeps the
original rule. A conflicting direction or a change to the labeled
endpoints stops the analysis. A rubric with \code{decision = "none"}
still blocks pass/fail cuts. Check \code{linked$fit$direction} and
\code{summary(linked$fit)$category_use} before interpreting scores.
The same scorer facet keeps its recorded role. Supply the new cohort's
own assignment records in \code{rating_records}.

\subsection{Match the rubric and the retained ratings}{
Keep the original integer bounds even when a new cohort never uses
an endpoint. Changing a bound changes the calibration.
Both integer bounds and an explicit \code{rating_levels} rubric inherit
the baseline \code{missing_codes}. Supply the new cohort's codes to
replace them or use \code{missing_codes = FALSE} to disable recoding.
Check the coding of the new cohort's identifiers before linking because
explicit codes also apply to person and facet columns. Matching and
calibration both use retained rows after recoding and weight exclusions.
}
\subsection{Check which settings carry over}{
For Rasch MML, the linked fit inherits a fixed baseline SD and its mean
specification when neither population option is supplied. Supply person
covariates for the new cohort when the inherited formula requires them.
Under the same estimator, \code{person_score} (\code{"EAP"} or \code{"WLE"}),
baseline \code{facet_shrinkage} / \code{facet_prior_sd} when Laplace-shrunk,
and baseline \code{facet_interactions} (for facet pairs present in
\code{facets}, together with \code{interaction_policy} and
\code{interaction_prior_sd} when regularized) are inherited unless explicitly
overridden. Baseline interactions involving facets absent from \code{facets}
are skipped with a warning. With the same model and two-facet steps, the fit
also inherits the baseline step formula unless explicitly overridden.
It re-estimates steps for the new ratings. Use \code{\link{mfrm_calibration_bundle}}
to freeze the full calibration for scoring. Drift reference comparisons
are unavailable for two-facet steps.
For a GMFRM baseline, slope placement, slope facets, the reference facet, and
\code{slope_prior_sd} (when penalized) are inherited unless explicitly overridden. Repeating the same slope facets retains the
baseline placement and reference. When changing the families, a baseline
reference still present among multiple families remains the reference.
For the same response model and step owner, common levels retain their
baseline category bounds. New levels use the global bounds. Pass
\code{category_support} to supply the replacement rubric for the new wave.
}
\subsection{Assess changes against a separate reference}{
For unified fits without an independent reference, \code{Drift} and \code{Flag}
are unavailable. In supported additive RSM/PCM fits, the comparison is conditional
on the supplied baseline reference and uses the new-fit standard error.
It is distinct from the local conditional displacement reported for a fixed
element or group in a single fitted calibration.

Choose anchors whose meaning and scoring rules are stable across cohorts.
When an exported person EAP has unverified quadrature, the function warns
and still fixes the supplied point. Refit the baseline with automatic
integration before interpreting the link. A person comparison with
unverified EAP quadrature in either fit has no drift SE or flag.
Nonconvergence of the reference fit also withholds drift inference.
Fixing a value in the new fit prevents that fit from testing its stability.
Without a separate reference, \code{independent_reference_required} means
the drift question is unresolved.

With \code{drift_reference}, a second calibration holds the declared
references fixed and frees the other elements. For a comparable element in
the same facet, \code{Drift = NewFree - Baseline}. A positive value for a
conventionally signed rater means greater severity. For rows marked
\code{conditional_on_baseline}, \code{Flag} signals an absolute change over
0.5 logits or an absolute change over twice \code{SE_New}. This screen
treats the baseline values as known. Report the reference IDs and their
justification with any flagged changes.
}
}
\seealso{
\code{\link{make_anchor_table}} to inspect potential anchors,
\code{\link{detect_anchor_drift}} to compare separate calibrations,
\code{\link{mfrm_calibration_bundle}} to reuse the full calibration.
}
\examples{
ratings <- load_mfrmr_data("example_core")
# Use two disjoint groups to illustrate linking, without a time ordering.
wave1 <- subset(ratings, Group == "A")
wave2 <- subset(ratings, Group == "B")

base_fit <- fit_mfrm(wave1, person = "Person", facets = c("Rater", "Criterion"),
                     score = "Score", rating_min = 1, rating_max = 4,
                     direction = list(construct = "Writing",
                       low_label = "Lowest grade", high_label = "Highest grade",
                       decision = "none"))
linked <- anchor_to_baseline(
  wave2, baseline_fit = base_fit, person = "Person",
  facets = c("Rater", "Criterion"), score = "Score", anchor_facets = "Criterion"
)
# A new cohort uses the same rubric even if a rater skips some grades.
stopifnot(identical(linked$fit$direction, base_fit$direction))
summary(linked$fit)$category_use
# All four criteria match. Each has its baseline value in the linked fit.
summary(linked)[c("n_requested", "n_common", "n_anchored")]
# No separate drift reference was supplied. A missing flag is inconclusive.
linked$drift[, c("Level", "Baseline", "Drift", "Status")]
stopifnot(nrow(linked$drift) == 4L, all(is.na(linked$drift$Flag)))
# Check the actual fixed values by label, since row order can differ.
fixed <- subset(linked$fit$facets, Facet == "Criterion")
idx <- match(linked$drift$Level, fixed$Level)
stopifnot(max(abs(fixed$Estimate[idx] - linked$drift$Baseline)) < 1e-8)

# Suppose independent evidence supports the stability of two criteria.
# Only the other two can be checked against that reference.
stable <- data.frame(Facet = "Criterion", Level = c("Content", "Language"))
screen <- anchor_to_baseline(
  wave2, baseline_fit = base_fit, person = "Person",
  facets = c("Rater", "Criterion"), score = "Score",
  anchor_facets = "Criterion", drift_reference = stable
)
summary(screen)$drift_summary
screen$drift[, c("Level", "Drift", "SE_New", "Flag", "Status")]
# No screen tests the two fixed references. A shared change in all four
# criteria could be hidden by holding those references at baseline.
stopifnot(sum(screen$drift$Status == "conditional_on_baseline") == 2L,
          all(is.na(screen$drift$Flag[screen$drift$Level \%in\% stable$Level])))
}
