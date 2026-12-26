\name{mfrm_change_design}
\alias{mfrm_change_design}
\alias{mfrm_change_estimates}
\title{Define and estimate changes between two occasions}
\description{Prepare named contrasts on a common scale. Use the same definition for planning and analysis, including when a planned target is absent.}
\usage{
mfrm_change_design(data, target, reference, occasion, occasions,
                   group = NULL, difference = NULL, reference_by_occasion = FALSE)
mfrm_change_estimates(fit, design, level = 0.95, tolerance = NULL,
                      p_adjust = NULL)
}
\arguments{
\item{data}{Roster or rating data frame. Use one criterion at a time when criteria are calibrated separately.}
\item{target, reference, occasion}{Names of the target identifier, linking identifier and occasion columns. For rater change use rater, recording and period. For recording change use recording, rater and period. Import long numeric IDs as character strings to preserve distinct labels.}
\item{occasions}{Two ordered labels, baseline then follow-up. The data must be restricted to these occasions.}
\item{group}{Optional column assigning each target to one stable group.}
\item{difference}{Optional pair of group labels. The contrast is the change in the first group minus the change in the second.}
\item{reference_by_occasion}{If true, give each reference a separate location per occasion. Otherwise a reference retains its location at both occasions.}
\item{fit}{A fitted \code{fit_mfrm} calibration using the prepared columns.}
\item{design}{The planned definition from \code{mfrm_change_design}.}
\item{tolerance}{Optional practical tolerance in logits. Supply a nonnegative half-width or a lower and upper limit containing zero.}
\item{level}{Marginal Wald interval confidence level.}
\item{p_adjust}{Optional method from \ifelse{latex}{\code{stats::p.adjust}}{\code{\link[stats]{p.adjust}}}, for example
\code{"holm"}, for two-sided Wald tests of zero change. The default omits tests.}
}
\value{The design contains the original data with \code{ChangeReference} and \code{ChangeTarget} columns, a target/occasion/level key, the named contrast weight vectors, and the column and direction settings. The estimates table gives the contrast, estimate, SE, limits, confidence level and status. It retains a row with \code{unobserved_contrast_level} for any comparison missing a required fitted level.}
\details{
Fit \code{ChangeReference} as the person column and \code{ChangeTarget}
as a facet. For example, rescore the same recordings twice to estimate
changes in teacher severity. A shared recording ID holds that performance
constant. Giving the reference a different ID at each occasion removes
this link. Without other constraints, changes can then depend on population
assumptions or be unidentified. Report the occasion order, linking assumption,
target weights and estimation method alongside the changes in logits.
When recordings are targets, the default negative facet sign means that
a positive change predicts lower ratings at a fixed reference value.
To orient higher locations toward higher ratings, fit with
\code{spec = list(positive_facets = "ChangeTarget")}.

Read \code{Status}, \code{Note} and \code{NextCheck} before the estimates.
\code{SharedReferences} counts distinct reference IDs with positive-weight
ratings at both occasions among the targets in the contrast. The two
ratings can come from different targets. For example, a recording can
link the occasions without being rescored by the same teacher. Verify
that each ID denotes a stable reference. \code{SharedPersons} counts
reference IDs on both signs of the contrast. For a difference of changes,
one recording scored by both groups at baseline alone can contribute to
\code{SharedPersons} but cannot contribute to \code{SharedReferences}.
Counts are descriptive and are missing for absent contrasts.

\code{LinkBasis} describes how the fitted model links the contrast.
For MML, \code{ComparedPersons} counts distinct references in the contrast,
\code{WithinPersonSupport} checks identification with free reference
locations and \code{SinglePerson} flags dependence on a single reference
in the fitted design. A model interval can be available even when removing
one recording would destroy identification. Check sensitivity before
interpreting such a change. A before-after difference alone cannot
establish a causal effect of training.

Only comparisons marked \code{provided} support tolerance decisions or
tests of zero change. With a tolerance, an eligible interval wholly inside
the closed band supports equivalence, an interval strictly above or below
prompts directional review, and all other rows remain on hold.
Intervals are pointwise. Account for multiplicity when selecting contrasts.
With \code{p_adjust}, the table adds \code{pValue}, \code{pAdj},
\code{Adjustment} and \code{FamilySize}. The family includes every planned
individual change or, for a grouped design, every planned group change.
Missing comparisons count toward family size and have missing p-values.
The overall mean and the between-group difference are outside this family.
The adjustment leaves pointwise intervals and tolerance decisions unchanged.
A large adjusted p-value alone does not establish equivalence.

All changes are follow-up minus baseline on the fitted facet scale. With the usual negative facet sign, positive rater change means more severe. Without groups the targets are each individual's change and their equally weighted mean. With groups the targets are each group mean, their equally weighted mean (even for groups of different sizes), and the optional difference. Each target ID receives equal weight within its group regardless of rating counts. The numerical labels use escaped IDs so that punctuation cannot merge distinct target-occasion combinations.
The helper delegates uncertainty and finite-solution checks to \code{\link{mfrm_contrasts}}; the two occasions are estimated jointly. The linking assumption, score support, and interval coverage each require separate consideration. For the full covariance of available contrasts pass their named weights to \code{mfrm_contrasts}.}
\examples{
d <- expand.grid(tape = letters[1:4], teacher = c("J1", "J2"),
                 visit = c("before", "after"))
plan <- mfrm_change_design(d, "teacher", "tape", "visit", c("before", "after"))
plan$contrasts
# J1 gives tape b one point less on the second visit. J2 changes no ratings.
plan$data$rating <- rep(c(0, 1, 2, 1, 2, 0, 1, 1), 2)
lower <- with(plan$data, teacher == "J1" & tape == "b" & visit == "after")
plan$data$rating[lower] <- 0
fit <- fit_mfrm(plan$data, "ChangeReference", "ChangeTarget", "rating",
                model = "RSM", rating_min = 0, rating_max = 2)
change <- mfrm_change_estimates(fit, plan, tolerance = .30, p_adjust = "holm")
change[c("Contrast", "SharedReferences", "Status", "Estimate",
         "Lower", "Upper", "Decision", "pAdj")]
# J1's positive change means stricter ratings. Both intervals extend beyond
# the tolerance band, so even J2's unchanged ratings do not prove equivalence.
stopifnot(all(change$SharedReferences == 4L),
          change$Estimate[change$Contrast == "individual:J1"] > 0,
          all(change$Decision == "hold"), is.na(change$pAdj[change$Contrast == "mean"]))
}
