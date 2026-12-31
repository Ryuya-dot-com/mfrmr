\name{mfrm_step_thresholds}
\alias{mfrm_step_thresholds}
\alias{print.mfrm_step_thresholds}
\title{Find where adjacent rubric categories are equally probable}
\description{
Use a two-facet \code{step_formula} fit to locate a transition such
as 2 to 3 for each rater and criterion. In \code{table}, check
\code{Status} and \code{IntervalStatus} before reading \code{Estimate},
the crossing in ability logits. The labels in \code{From} and
\code{To} are the original rubric grades.
}
\usage{
mfrm_step_thresholds(fit, newdata = NULL, level = 0.95,
  se_type = c("model", "sandwich"), covariance = FALSE)

\method{print}{mfrm_step_thresholds}(x, ...)
}
\arguments{
\item{fit}{A \code{\link{fit_mfrm}} MML fit using \code{step_formula}.}
\item{newdata}{Data frame with the two fitted facet columns, one row per
requested pair. The default uses all observed pairs in calibration order.}
\item{level}{Confidence level strictly between zero and one.}
\item{se_type}{Use the model covariance or a person-clustered sandwich covariance.}
\item{covariance}{Return the joint covariance of the requested crossings in
table order. The default avoids allocating a square matrix for all crossings.}
\item{x}{A result from \code{mfrm_step_thresholds()}.}
\item{...}{Reserved for other arguments to \code{print()}.}
}
\details{
\subsection{What the crossing measures}{
Write the adjacent log odds as
\eqn{a_{rc}(\theta - b_{rc} - \tau_{rck})}. The positive discrimination
\eqn{a_{rc}} equals one in PCM. The crossing is
\eqn{b_{rc}+\tau_{rck}}, where the location includes any fitted location
interaction. The variance includes twice the covariance between the
location and the centered step. A contrast of two crossings also needs
their covariance. The intervals are pointwise normal Wald intervals.

At a 2-to-3 crossing, categories 2 and 3 have the same probability.
Other categories can still occur, so neither probability need be 0.5.
A higher crossing means that greater ability is required for the same
adjacent odds. It need not indicate a greater overall rater severity.
Report both facet levels, the transition, the step formula, and the
covariance basis used for uncertainty.

With small discrimination, adjacent-category odds change slowly with
ability. A crossing can then be imprecise even when the model converges.
Compare the width of the interval with differences that matter on the
ability scale. The table applies no discrimination cutoff.
}

\subsection{Which results can be interpreted?}{
Read the printed result in three steps. First check whether the optimizer
converged. Then check fit readiness and the interval status of each requested
crossing. A likelihood boundary can prevent finite estimates even after
convergence. Finally inspect precision. The print method shows the widest
available pointwise interval, using the first table row in a tie. For this
row it gives the number of persons and ratings in each adjacent category
when the pair was observed and counts are available. Its width
describes one crossing. Use the joint covariance for a difference between
crossings. Counts include repeated requests and additive projections.

With additive steps, the common pattern is counted once. Facet
deviations sum to zero over levels. For an unobserved combination of
two known levels, \code{additive_projection} assumes that the same
additive pattern holds in that pair. The interval cannot account for
a departure from additivity specific to that unobserved pair.
Pair-specific steps give \code{uncalibrated_pair} there.
Unknown and missing levels have separate status codes.

An unused category can occur in an identifiable model. Counts alone
do not determine whether a crossing is estimable. A failed calibration
audit withholds the crossings for the whole calibration. If the fit
requires review, inspect \code{readiness} before using point estimates.
}
}
\value{
A list of class \code{mfrm_step_thresholds} with the following components.
The print method returns the result invisibly.
\item{converged}{Whether the optimizer reported convergence. Check
\code{readiness} separately before interpreting the estimates.}
\item{table}{One row per requested pair and transition. \code{Row} follows
the input. \code{Group} indexes observed pairs. \code{FacetA}, \code{LevelA},
\code{FacetB} and \code{LevelB} identify both levels in fitted facet order.
\code{From} and \code{To} are the original categories.
\code{Persons} counts distinct persons and \code{Ratings} counts
positive-weight rows. \code{FromCount} and \code{ToCount} give category
frequencies. \code{StepUnidentified} concerns the centered step.
\code{Location} plus \code{Step} gives \code{Estimate}. Additive fits
also give \code{Common}, \code{DeviationA} and \code{DeviationB}.
\code{Status} describes the estimate and \code{IntervalStatus} the
availability of \code{SE}, \code{Lower} and \code{Upper}.
\code{Discrimination} is the product of the two fitted discriminations
for the pair in GMFRM, or one in PCM, when the crossing is estimable.
\code{IntervalWidth} is \code{Upper - Lower} on the ability scale.
It is missing when the interval is withheld.}
\item{covariance}{Requested covariance matrix, or \code{NULL}.
Rows and columns without available uncertainty are missing.}
\item{level, se_type, structure}{Interval settings and the step structure.}
\item{by_facet}{Category counts by level of each facet.}
\item{unused_categories}{One row per unused declared category within a
facet level (\code{Scope = "facet"}) or observed pair (\code{Scope = "pair"}).
\code{Category} uses the original score scale. \code{Interior} excludes
both endpoints. \code{Ratings} counts all positive-weight ratings at that
level or pair. The table uses the original calibration regardless of
\code{newdata}. It has zero rows when all categories were observed and is
\code{NULL} for saved fits without category counts.}
\item{interval_note}{For sandwich intervals, a reminder to check how
many independent persons support the estimates.}
\item{precision_note}{For an identified GMFRM step calibration, guidance
on reading the discrimination and interval width together.}
\item{audit_reason, readiness}{Step audit result and the fit's inference checks.}
\item{restrictions}{Step design ranks and their difference. With binary
ratings or a connected assignment without cycles the difference is zero.
A positive rank difference alone does not establish test validity.}
}
\seealso{
\code{\link{fit_mfrm}} for additive and pair-specific steps,
\code{\link{compute_information}} for probability curves and conditional precision.
}
\examples{
d <- load_mfrmr_data("example_core")
fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = "PCM",
                rating_min = 1, rating_max = 4,
                step_formula = ~ Rater + Criterion)
# Compare the same criterion for two raters, in this order.
pairs <- data.frame(Rater = c("R01", "R02"), Criterion = "Content")
result <- mfrm_step_thresholds(fit, pairs, covariance = TRUE)
print(result)
# A higher crossing means more ability is required for the same adjacent odds.
subset(result$table, From == 2,
       select = c(LevelA, LevelB, From, To, Estimate, Lower, Upper,
                  Discrimination, IntervalWidth, Status, IntervalStatus))
# These counts use all calibration pairs, even though we requested just two.
head(result$unused_categories)
# With fractional marks, Category uses the original grades.
half <- subset(d, Person \%in\% sprintf("P\%03d", 1:12))
grades <- seq(1, 2.5, by = .5)
half$Score <- grades[half$Score]
half_fit <- fit_mfrm(half, "Person", c("Rater", "Criterion"), "Score",
                     model = "PCM", step_formula = ~ Rater + Criterion,
                     rating_levels = grades)
unused <- mfrm_step_thresholds(half_fit)$unused_categories
subset(unused, LevelA == "R02" & LevelB == "Accuracy")
# Difference between two 2-to-3 crossings, on the same ability scale.
i <- which(result$table$From == 2)
if (result$readiness$ready && all(result$table$IntervalStatus[i] == "available")) {
  # At the crossing, categories 2 and 3 tie. Other grades are possible.
  pairs$theta <- result$table$Estimate[i]
  p <- predict(fit, newdata = pairs, type = "probs")
  print(p)
  stopifnot(all(abs(p[, "2"] - p[, "3"]) < 1e-8))

  # R02 minus R01. The small negative gap is smaller than its own SE.
  V <- result$covariance[i, i]
  c(difference = diff(pairs$theta),
    se = sqrt(sum(diag(V)) - 2 * V[1, 2]))
}
}
