\name{mfrm_step_thresholds}
\alias{mfrm_step_thresholds}
\title{Adjacent-category crossings for two-facet step models}
\description{
Find the ability at which two adjacent categories are equally probable for
a specific combination of facet levels, such as a rater and a criterion.
}
\usage{
mfrm_step_thresholds(fit, newdata = NULL, level = 0.95,
  se_type = c("model", "sandwich"), covariance = FALSE)
}
\arguments{
\item{fit}{A \code{\link{fit_mfrm}} MML fit using \code{step_formula}.}
\item{newdata}{Data frame with the two fitted facet columns, one row per
requested pair. The default uses all observed pairs in calibration order.}
\item{level}{Confidence level strictly between zero and one.}
\item{se_type}{Use the model covariance or a person-clustered sandwich covariance.}
\item{covariance}{Return the joint covariance of the requested crossings in
table order. The default avoids allocating a square matrix for all crossings.}
}
\details{
Write the adjacent log odds as
\eqn{a_{rc}(\theta - b_{rc} - \tau_{rck})}. The positive discrimination
\eqn{a_{rc}} equals one in PCM. The crossing is
\eqn{b_{rc}+\tau_{rck}}, where the location includes any fitted location
interaction. The variance includes twice the covariance between the
location and the centered step. A contrast of two crossings also needs
their covariance. The intervals are pointwise normal Wald intervals.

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
\value{
A list with the following components.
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
availability of \code{SE}, \code{Lower} and \code{Upper}.}
\item{covariance}{Requested covariance matrix, or \code{NULL}.
Rows and columns without available uncertainty are missing.}
\item{level, se_type, structure}{Interval settings and the step structure.}
\item{by_facet}{Category counts by level of each facet.}
\item{audit_reason, readiness}{Step audit result and the fit's inference checks.}
\item{restrictions}{Step design ranks and their difference. With binary
ratings or a connected assignment without cycles the difference is zero.
A positive rank difference alone does not establish test validity.}
}
\examples{
d <- load_mfrmr_data("example_core")
fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = "PCM",
                rating_min = 1, rating_max = 4,
                step_formula = ~ Rater + Criterion)
pairs <- unique(d[c("Rater", "Criterion")])[1:2, ]
result <- mfrm_step_thresholds(fit, pairs, covariance = TRUE)
result$table[, c("LevelA", "LevelB", "From", "To", "Estimate", "SE", "Status")]
# Difference between two 2-to-3 crossings, on the same ability scale.
i <- which(result$table$From == 2)
V <- result$covariance[i, i]
c(difference = diff(result$table$Estimate[i]),
  se = sqrt(sum(diag(V)) - 2 * V[1, 2]))
}
