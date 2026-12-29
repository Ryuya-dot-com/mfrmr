\name{mfrm_plan_comparison}
\alias{mfrm_plan_comparison}
\alias{print.mfrm_plan_comparison}
\alias{summary.mfrm_plan_comparison}
\title{Compare named rating panels at an ability cutoff}
\usage{
mfrm_plan_comparison(
  fit,
  plans = NULL,
  cut = 0,
  theta_range = c(-6, 6),
  theta_points = 201L,
  g_data = NULL,
  nesting = NULL
)

\method{print}{mfrm_plan_comparison}(x, digits = 3L, ...)

\method{summary}{mfrm_plan_comparison}(object, ...)
}
\arguments{
\item{fit}{A fitted calibration from \code{\link{fit_mfrm}}. Must pass readiness checks.}

\item{plans}{Optional single rating-plan \code{data.frame} or a uniquely named
list of rating-plan \code{data.frame}s. Each plan names calibrated levels for
every non-Person facet and an optional positive integer \code{Count} column
(defaulting to \code{1L} per unique row). When \code{NULL}, uses each observed
calibration context once (\code{"observed_unique"}). Leading and trailing
whitespace is removed from IDs with a warning before matching calibrated
levels. Read long numeric IDs as character strings to preserve precision.}

\item{cut}{Use \code{list(logit = 0)} to specify the unit explicitly. Finite numeric vector of distinct latent ability cutoffs in logits
(default \code{0}).}

\item{theta_range}{Numeric vector of length 2 giving the lower and upper
logit bounds for plan information curves (default \code{c(-6, 6)}).}

\item{theta_points}{Integer number of grid points along \code{theta_range}
(default \code{201L}).}

\item{g_data}{Optional long-format ratings \code{data.frame} used to estimate
observed-score variance components via \code{\link{mfrm_g_study}}. Defaults to
the retained calibration ratings in \code{fit}.}

\item{nesting}{Optional named character vector declaring nested facets for
the observed-score G/D-Study (e.g., \code{c(Rater = "Task")}), forwarded to
\code{\link{mfrm_g_study}}.}

\item{x, object}{An \code{"mfrm_plan_comparison"} object.}

\item{digits}{Number of decimal places for printed numeric columns.}

\item{...}{Further arguments passed to or from other methods.}
}
\value{
An object of class \code{"mfrm_plan_comparison"}. Use \code{summary()}
to retrieve \code{comparison}, \code{metadata} and \code{notes} together.
\code{print()} rounds the displayed values only. The full object contains
the following components.
\itemize{
  \item \code{comparison}: \code{data.frame} with one row per plan and \code{cut}
    combining latent-scale precision (\code{Information}, \code{LatentSE}),
    expected rubric scores and delta-method standard errors (\code{ExpectedSum},
    \code{ExpectedSumSE}, \code{ExpectedAverage}, \code{ExpectedAverageSE}),
    and observed-score D-Study projections (\code{UniverseVar},
    \code{RelErrorVar}, \code{AbsErrorVar}, \code{RelSEM}, \code{AbsSEM},
    \code{G}, \code{Phi}, \code{DStudyStatus}).
  \item \code{curves}: \code{data.frame} of \code{Plan}, \code{Theta},
    \code{Information}, \code{SE}, and \code{ExpectedScore} across
    \code{theta_range}.
  \item \code{exposures}: \code{data.frame} of planned contexts, \code{Count},
    and \code{ObservedContext}.
  \item \code{g_study}: fitted \code{"mfrm_gtheory"} object when evaluable, or
    \code{NULL}.
  \item \code{metadata}: list of scale units, row sources, and modeling
    assumptions.
  \item \code{notes}: character vector summarizing assumptions and warnings.
}
}
\description{
Which panel measures most precisely near a pass mark? Supply a fitted
model, a table of ratings per person for each panel and a cutoff in
logits. In \code{comparison}, compare \code{LatentSE} at the same cut. Check
\code{DStudyStatus} before reading \code{G} and \code{Phi} for new samples of raters
and tasks of the same sizes.
}
\details{
Each named panel uses the fitted locations to calculate Fisher information
and expected rubric scores at each cut. For a separate projection on the
observed score scale, Henderson's Method 1 (\code{urgenova}) estimates the
variance components used in a D-study.

If \code{rating_levels} was declared, the expected scores, their standard
errors and the default G-Study use the original grade units. For grade
\eqn{h(k)} at category index \eqn{k}, the expected score is
\eqn{\sum_k h(k) p_k}. Its derivative with respect to ability is the
discrimination times \eqn{\mathrm{Cov}(h(k), k)}. Fisher information still
uses the variance of \eqn{k} and squared discrimination. Supply any separate
\code{g_data} on the desired observed-score scale with missing grades marked
as \code{NA}. Use distinct person IDs for an independent pilot.
A separate table cannot clear a calibration hold.

Latent-scale quantities (\code{Information}, \code{LatentSE}, \code{ExpectedSum},
\code{ExpectedSumSE}, \code{ExpectedAverage}, \code{ExpectedAverageSE})
condition on the fixed calibrated locations, steps, interactions, and any
slopes of the specific facet levels named in each plan. \code{ExpectedSumSE}
and \code{ExpectedAverageSE} propagate \code{LatentSE = 1 / sqrt(Information)}
through the local derivative of the expected-score curve via the delta method;
they approximate the uncertainty in the fitted expectation due to
local ability estimation error. They exclude calibration uncertainty and
the additional dispersion of future ratings. A short panel may give a
poor local approximation. Check exposure and precision near the intended
cut. A latent cutoff of zero denotes the scale origin. An operational
cut needs separate justification.

Check \code{TotalRatingsPerPerson} against the budget before choosing a panel.
\code{NamedLevels} counts distinct labels in the panel. For nested facets the
same label may occur in different groups. Check \code{exposures} for actual
combinations, missing pairs and repeated ratings. \code{DStudySampling} lists
the random facets used for G and Phi. A score requiring the same named
criteria needs a separate G-study with those criteria fixed.
\code{ProjectionBasis} describes latent precision only. \code{SourceRecordStatus}
and \code{SourceRecordHold} concern the original observations. They do not
certify a new panel or override the separate \code{DStudyStatus}.
A hypothetical independent plan can retain conditional latent precision
when the observed ratings cannot support a G or D projection. Check
DStudyStatus for the reason. A retained value does not validate the
independence assumption for those observations.
Observed-score D-Study columns (\code{UniverseVar}, \code{RelErrorVar},
\code{AbsErrorVar}, \code{RelSEM}, \code{AbsSEM}, \code{G}, \code{Phi})
describe person mean observed scores on the original rubric scale when
non-person facets are treated as random draws of the stated facet counts. They
are populated only when a plan allocates a balanced crossed (or balanced
nested) product of unit-count facet cells so that the D-Study sample sizes
correspond to the exact rating count of the plan; incomplete or repeated-cell
plans retain latent-scale precision and record why the D-Study projection is
omitted in \code{DStudyStatus}. At a given ability, smaller \code{LatentSE} means greater local
precision for that named panel. G (relative comparisons) and Phi
(absolute decisions) apply to repeated samples of the specified sizes
and stay constant across ability cutoffs. Use \code{ExpectedAverage}
to compare expected ratings when plan lengths differ.
For an incomplete allocation across people, give a G-study and a
person-by-facet assignment to \code{\link{mfrm_d_study}} via \code{plan}.
}
\seealso{
\code{\link{compute_information}}, \code{\link{mfrm_g_study}},
\code{\link{mfrm_d_study}}, \code{\link{classification_table}}
}
\examples{
ratings <- load_mfrmr_data("example_core")
fit <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score")
raters <- sort(unique(as.character(ratings$Rater)))
criteria <- sort(unique(as.character(ratings$Criterion)))
plans <- list(
  two_raters = expand.grid(Rater = raters[1:2], Criterion = criteria,
                           stringsAsFactors = FALSE),
  four_raters = expand.grid(Rater = raters, Criterion = criteria,
                            stringsAsFactors = FALSE)
)
# With equal counts, changing both raters can change LatentSE but
# leaves the projection for newly sampled raters (G and Phi) unchanged.
plans$other_pair <- expand.grid(Rater = raters[3:4], Criterion = criteria,
                                stringsAsFactors = FALSE)
# Removing one context leaves seven ratings with unequal coverage.
plans$partial <- plans$two_raters[-1, ]
cmp <- mfrm_plan_comparison(fit, plans = plans, cut = list(logit = c(0, 1)))
# Check which pilot supplied the variance estimates and how many rows it used.
summary(cmp)$metadata[c("g_study_source", "g_study_used_rows")]
tab <- cmp$comparison
tab$WithinEightRows <- tab$TotalRatingsPerPerson <= 8
tab[tab$CutLogit == 0, c("Plan", "NamedLevels", "TotalRatingsPerPerson",
                         "WithinEightRows", "DStudyStatus")]
# Four raters need sixteen rows. Only the two complete pairs fit
# an eight-row budget with every rater scoring all four criteria.
tab[c("Plan", "CutLogit", "LatentSE", "ExpectedAverage", "ProjectionBasis",
      "SourceRecordStatus", "SourceRecordHold")]
# G and Phi refer to sampled criteria. For the same mandatory criteria
# on every assessment, see the fixed rubric in mfrm_g_study().
tab[tab$CutLogit == 0, c("Plan", "DStudySampling", "G", "Phi", "DStudyStatus")]
# At the same cut, compare the SE cost of losing a rating. For the
# partial plan, missing coefficients signal an unsupported allocation.
cmp$exposures[cmp$exposures$Plan == "partial", ]
}
