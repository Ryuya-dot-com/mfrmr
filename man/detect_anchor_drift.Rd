\name{detect_anchor_drift}
\alias{detect_anchor_drift}
\title{Screen Element Parameter Displacement and Anchor Drift Across Waves}
\description{
Compare element locations from separate calibrations with a reference
wave. For eligible comparisons, flag large absolute changes or small
two-sided tail probabilities under the chosen alignment.
}
\usage{
detect_anchor_drift(
  fits, facets = NULL, drift_threshold = 0.5, flag_se_ratio = 2,
  reference = 1L, include_person = FALSE, alignment = c("mean", "median", "none"),
  independent_waves = NULL, unit_factors = NULL)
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
  \item{alignment}{Per-facet alignment on the common levels. Use \code{"mean"} for analytic centered contrasts, \code{"median"} for a robust reference, or \code{"none"} for calibrations on a known common origin.}
  \item{include_person}{Include common persons (default \code{FALSE}).
  Their label is \code{"Person"} unless a facet has that name, in which
  case the reference wave's person ID column name must be distinct from
  all facets and is used as their label. When \code{facets} is supplied,
  include this label in the selection to screen persons.}
}
\value{
An S3 object of class \code{"mfrm_anchor_drift"} containing \code{table} (per-element \code{EstRef}, \code{EstWave}, \code{Drift}, \code{SE}, \code{z}, \code{pValue}, \code{Flagged}, and \code{Status}) and \code{reference}.
}
\details{
Read \code{Status} before \code{Flagged}. If inference is unavailable,
the flag is missing even when the point displacement exceeds the
threshold. A missing flag supplies no evidence of stability. Report
the reference, common levels, alignment and sample overlap. The flags
are unadjusted screens across elements and waves.

When either wave has unverified EAP quadrature for a matched person or
the calibration failed to converge, the affected person displacements
are diagnostic only. A warning and \code{Status} explain why the SE,
test and flag are unavailable. Refit with automatic integration and
review convergence before interpreting person drift.

For full-predictor GMFRM, distinct common fixed element anchors determine the
multiplier from their spacings within each facet. All such spacings must agree
after rescaling. With the same slope families normalized to geometric mean one
over the same levels, the default multiplier is one, assuming their average
discrimination is stable across waves. Other GMFRM calibrations require
\code{unit_factors} when the unit cannot be established this way. For
ability-only slopes, the multiplier applies to persons; facet intercepts
already use logit units and require comparable ability origins.
\code{EstWave} is the original estimate. The function multiplies it by
\code{UnitFactor} before adding \code{Offset} to produce \code{EstWaveAligned}.
Wave covariance is multiplied by the square of the same factor; intervals
and tests condition on the unit conversion.
The default subtracts the mean wave difference over common levels of each facet. It measures relative drift. A common shift of every reference element is unidentifiable without an external origin. With independent calibrations and common-element covariance matrices V1 and V2, the drift covariance is P(V1 + V2)P' where P subtracts the common mean. The median option recenters 4,096 Gaussian null draws from V1 + V2 to estimate the null SD and two-sided tail probability. Its flags use that tail probability at the normal-equivalent cutoff. Use comparable scales and independent samples for inference. Overlapping wave samples require cross-wave covariance, which this calculation does not estimate. For aligned person scores the joint covariance is unavailable. Fewer than two common elements cannot support an aligned test. Inspect Alignment, CommonN, Offset and Status along with the raw and aligned estimates.
}
\seealso{
\code{\link{anchor_to_baseline}}, \code{\link{fit_mfrm_drift}}
}
\examples{
ratings <- load_mfrmr_data("example_core")
# Two groups stand in for independent waves. Their labels imply no time trend.
f1 <- fit_mfrm(subset(ratings, Group == "A"), "Person", c("Rater", "Criterion"), "Score")
f2 <- fit_mfrm(subset(ratings, Group == "B"), "Person", c("Rater", "Criterion"), "Score")

drift_chk <- detect_anchor_drift(list(Wave1 = f1, Wave2 = f2), facets = "Rater")
# Positive aligned drift means relatively greater severity for these raters.
tab <- drift_chk$table
tab[, c("Level", "CommonN", "Drift", "SE", "Flagged", "Status")]
# Mean alignment removes the average shift among these four common raters.
stopifnot(abs(mean(tab$Drift)) < 1e-10,
          max(abs(tab$Drift - (tab$EstWaveAligned - tab$EstRef))) < 1e-10)
}
