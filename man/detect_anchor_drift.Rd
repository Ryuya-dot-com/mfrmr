\name{detect_anchor_drift}
\alias{detect_anchor_drift}
\title{Screen for changes in common raters or criteria across waves}
\description{
Which raters became stricter relative to the shared panel?
Supply a list of separate calibrations and choose a reference wave.
In \code{table}, check \code{CommonN} and \code{Status}, then read
\code{Drift} as the aligned wave estimate minus the reference estimate
in reference units. The default alignment removes the average change
among shared levels, so a uniform shift is invisible.
}
\usage{
detect_anchor_drift(
  fits, facets = NULL, drift_threshold = 0.5, flag_se_ratio = 2,
  reference = 1L, include_person = FALSE, alignment = c("mean", "median", "none"),
  independent_waves = NULL, unit_factors = NULL, ...,
  common_ability_origin = FALSE)
}
\arguments{
  \item{fits}{Named or unnamed list of two or more fitted \code{\link{fit_mfrm}} objects representing administration waves.}
  \item{facets}{Optional character vector of distinct names to screen.
  Each selected facet must exist in all waves. If the names are valid
  but no levels are shared, the table has zero rows.}
  \item{drift_threshold}{Absolute logit displacement threshold for flagging (default \code{0.5}).}
  \item{flag_se_ratio}{Normal-reference cutoff (default 2). A tail
  probability below \code{2 * pnorm(-flag_se_ratio)} triggers a flag.
  Median alignment uses a simulated tail probability.}
  \item{reference}{Name or integer index of the reference wave in \code{fits} (default \code{1L}).}
  \item{independent_waves}{By default, overlapping person IDs withhold inference. Set TRUE only when samples were independently drawn (for example when IDs restart in each cohort). FALSE requests point comparisons only.}
  \item{unit_factors}{Optional positive multipliers for GMFRM waves. Each
  multiplier expresses one wave unit in reference units. Supply one per fit
  in fit order, or name them by wave. The reference multiplier is 1.
  For example, use \code{c(first = 1, second = 0.5)} when the second wave's
  fixed location spacings were doubled. Use externally established values.}
  \item{...}{Reserved. Supply \code{common_ability_origin} by its full name.}
  \item{common_ability_origin}{For \code{ability_only} GMFRM only. Set
  to \code{TRUE} only when independent calibration evidence establishes
  the same ability zero in every wave. The default withholds intercept
  differences and unaligned person differences for these models.}
  \item{alignment}{Per-facet alignment on the common levels. Use \code{"mean"} for analytic centered contrasts, \code{"median"} for a robust reference, or \code{"none"} for calibrations on a known common origin.}
  \item{include_person}{Include common persons (default \code{FALSE}).
  Their label is \code{"Person"} unless a facet has that name, in which
  case the reference wave's person ID column name must be distinct from
  all facets and is used as their label. When \code{facets} is supplied,
  include this label in the selection to screen persons.}
}
\value{
An \code{mfrm_anchor_drift} object containing the selected \code{reference}
and a \code{table} of common levels. The \code{ability_origin} field
records \code{unverified}, \code{declared} or \code{not_applicable}. Compare \code{EstRef} with
\code{EstWaveAligned}. Each row includes \code{EstWave}, \code{Drift},
\code{SE}, \code{z}, \code{pValue}, \code{Flagged} and \code{Status}.
Read \code{CommonShift} separately. It is \code{not_identified} under
mean or median alignment. With \code{alignment = "none"}, it is
\code{external_origin_required}. Turning off alignment cannot supply
the independent evidence needed for a common origin.
}
\details{
Interpret a flag as a reason to inspect a change in assignments or scoring.
A change can exceed \code{drift_threshold}, the statistical cutoff or both.
If inference is unavailable, the flag is missing even when the point displacement exceeds the
threshold. A missing flag means that testing was unavailable.
A false flag means that neither screening threshold was crossed.
Neither outcome establishes stability or practical equivalence. Report
the reference, common levels, alignment and sample overlap. The flags
are unadjusted screens across elements and waves.

When either wave has unverified EAP quadrature for a matched person or
the calibration failed to converge, the affected person displacements
are diagnostic only. A warning and \code{Status} explain why the SE,
test and flag are unavailable. Refit with automatic integration and
review convergence before interpreting person drift.

\subsection{Check the rubric and the ability origin}{
Use the same scoring direction in every wave. When supplied, the construct
and both endpoint labels must match across all waves. With no labels,
check the original scoring instructions. A pass rule does not change
the meaning of a score.

With \code{ability_only}, a shift \eqn{d} in ability can move each
rater intercept by \eqn{a_r d} when raters have different slopes.
Subtracting a single mean or median cannot remove all these shifts.
Without evidence of a shared ability zero, the screen retains the two
original estimates and reports \code{common_ability_origin_required}.
The offset, aligned estimate, drift, SE, test and flag are missing.
Incompatible fixed elements or group means on any shared facet give
\code{ability_origin_anchor_conflict} even when the analyst
declares a common origin. For example, individual anchors of -0.1
and 0.1 in one wave imply a mean of zero for that pair in the other
wave. Refit using compatible anchors.

A shared label, unit factor, equal identification constraints or independent
samples alone cannot verify the origin. For example, consider an external
calibration in which the same benchmark fixes the ability zero in both
waves. Check that the benchmark and model are stable before declaring the
common origin. Check centering constraints, thresholds and the choice
of anchor sets in each fit. The check for explicit anchor conflicts
cannot establish their equivalence. The declaration does not link or
transform the fits.
For centered person changes a common additive shift cancels, but the
joint person covariance is still unavailable.
}

\subsection{Aligning scales with different discriminations}{
For full-predictor GMFRM, distinct common fixed element anchors determine the
multiplier from their spacings within each facet. All such spacings must agree
after rescaling. With the same slope families normalized to geometric mean one
over the same levels, the default multiplier is one, assuming their average
discrimination is stable across waves. Other GMFRM calibrations require
\code{unit_factors} when the unit cannot be established this way. For
ability-only slopes, the multiplier applies to persons. Facet intercepts
already use logit units and require comparable ability origins.
\code{EstWave} is the original estimate. The function multiplies it by
\code{UnitFactor} before adding \code{Offset} to produce \code{EstWaveAligned}.
Wave covariance is multiplied by the square of the same factor. Intervals
and tests condition on the unit conversion.
}
\subsection{Which changes can be identified?}{
The default subtracts the mean wave difference over common levels of
each facet. It measures relative drift. Identifying a common shift of
every reference element requires an external origin. With independent
calibrations and common-element covariance matrices \eqn{V_1} and
\eqn{V_2}, the drift covariance is \eqn{P(V_1 + V_2)P'} where \eqn{P}
subtracts the common mean. Median alignment recenters 4,096 Gaussian
null draws from \eqn{V_1 + V_2} to estimate the null standard deviation
and two-sided tail probability. Its flags use that tail probability at
the normal-equivalent cutoff. The simulated SD for the median is a
null reference. Do not use it to construct a normal 95 percent interval
for an arbitrary underlying change.

Use comparable scales and independent samples for inference.
Overlapping samples require cross-wave covariance, which this calculation
does not estimate. For aligned person scores the joint covariance is
unavailable. Fewer than two common elements cannot support an aligned
test. Inspect \code{Alignment}, \code{CommonN}, \code{Offset} and
\code{Status} alongside the raw and aligned estimates.
}
}
\seealso{
\code{\link{anchor_to_baseline}}, \code{\link{fit_mfrm_drift}}
}
\examples{
ratings <- load_mfrmr_data("example_core")
# Two groups stand in for independent waves. Their labels imply no time trend.
facets <- c("Rater", "Criterion")
f1 <- fit_mfrm(subset(ratings, Group == "A"), "Person", facets, "Score")
f2 <- fit_mfrm(subset(ratings, Group == "B"), "Person", facets, "Score")

waves <- list(Wave1 = f1, Wave2 = f2)
drift_chk <- detect_anchor_drift(waves, facets = "Rater", reference = "Wave1")
# Positive aligned drift means relatively greater severity for these raters.
tab <- drift_chk$table
print(drift_chk)
tab[, c("Level", "CommonN", "Drift", "SE", "Flagged", "Status", "CommonShift")]
# All four flags are FALSE. Could all raters still have become stricter?
# Add one logit to every difference and center again. The result is identical.
shifted <- tab$Drift + 1
data.frame(Relative = tab$Drift, Hypothetical = shifted,
           Realigned = shifted - mean(shifted))
# No time trend can be inferred from the two groups in this example.
stopifnot(all(!tab$Flagged), all(tab$CommonShift == "not_identified"),
          all(shifted > 0), max(abs(shifted - mean(shifted) - tab$Drift)) < 1e-10,
          abs(mean(tab$Drift)) < 1e-10,
          max(abs(tab$Drift - (tab$EstWaveAligned - tab$EstRef))) < 1e-10)

# If independence is uncertain, retain the changes without testing them.
points <- detect_anchor_drift(waves, facets = "Rater", independent_waves = FALSE)
points$table[, c("Level", "Drift", "SE", "Status", "CommonShift")]
stopifnot(all(is.na(points$table$Flagged)), all(is.na(points$table$SE)))

# Independent groups alone cannot establish a common ability zero.
by_group <- function(g) {
  fit_mfrm(ratings[ratings$Group == g, ], "Person", facets, "Score",
           model = "GMFRM", slope_facet = "Rater", step_facet = "Common",
           rating_min = 1, rating_max = 4, spec = list(slope_type = "ability_only"))
}
unlinked <- detect_anchor_drift(list(by_group("A"), by_group("B")), "Rater")
unlinked$table[, c("Level", "EstRef", "EstWave", "Drift", "Status")]
stopifnot(all(is.na(unlinked$table$Drift)),
          all(unlinked$table$Status == "common_ability_origin_required"))
}
