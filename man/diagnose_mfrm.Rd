\name{diagnose_mfrm}
\alias{diagnose_mfrm}
\title{Compute Element Fit Diagnostics, Reliability, Separation, and Unexpected Cells}
\description{
Summarizes facet- and person-level measurement quality from a fitted Many-Facet model, including \code{Infit} and \code{Outfit} mean-square (\code{MnSq}) and standardized (\code{ZSTD}) fit statistics, \code{ModelSE}- vs \code{RealSE}-based separation, reliability, Strata, homogeneity chi-square tests, and standardized unexpected response cells (\code{|StdResidual| >= 2}).
}
\usage{
diagnose_mfrm(
  fit,
  residual_pca = c("none", "overall", "facet", "both"),
  pca_max_factors = 10L,
  mnsq_range = c(0.7, 1.3),
  fit_method = c("auto", "posterior", "plugin"))
}
\arguments{
  \item{fit}{A fitted model object returned by \code{\link{fit_mfrm}}.}
  \item{residual_pca}{Optional residual principal-components mode (\code{"none"}, \code{"overall"}, \code{"facet"}, or \code{"both"}).}
  \item{pca_max_factors}{Maximum number of residual PCA factors extracted when \code{residual_pca != "none"}.}
  \item{mnsq_range}{Acceptable \code{MnSq} interval for \code{summary()$flagged_elements} (default \code{c(0.70, 1.30)}, matching \code{\link{step_mfrm_diagnose}} and \code{\link{plot.mfrm_fit}}; use \code{c(0.50, 1.50)} for wider general-purpose screening).}
  \item{fit_method}{Fit-statistic basis for element flagging: \code{"auto"} (posterior-integrated \code{PostInfitMnSq}/\code{PostOutfitMnSq} for \code{MML}, plug-in \code{InfitMnSq}/\code{OutfitMnSq} otherwise), \code{"posterior"}, or \code{"plugin"}. Both sets of columns are retained in \code{measures}. Under \code{MML}, report \code{PostInfitMnSq} (matching \code{TAM::msq.itemfit}) to account for ability uncertainty, or \code{InfitMnSq} when comparing directly against point-estimate JML/FACETS conventions.}
}
\value{
An S3 diagnostic bundle of class \code{"mfrm_diagnostics"} containing \code{reliability} (per-facet \code{ModelReliability}, \code{RealReliability}, \code{ModelSeparation}, \code{RealSeparation}, \code{Strata}, and \code{HomogeneityChiSq}), \code{measures} (element-level \code{Estimate}, \code{ModelSE}, \code{RealSE}, \code{FairM}, plug-in \code{InfitMnSq}/\code{InfitZSTD}/\code{OutfitMnSq}/\code{OutfitZSTD}, and MML posterior-integrated \code{PostInfitMnSq}/\code{PostInfitZSTD}/\code{PostOutfitMnSq}/\code{PostOutfitZSTD}), and \code{unexpected} (flagged rating rows sorted by \code{|StdResidual|}).
}
\seealso{
\code{\link{fit_mfrm}}, \code{\link{compute_person_fit_indices}}, \code{\link{fair_average_table}}, \code{\link{plot.mfrm_fit}}
}
\details{
Each rating contributes a squared residual to the rater's mean squares.
Plug-in fit evaluates the expected score and response variance at the primary
person estimate. For posterior Infit, the numerator sums posterior expected
squared residuals and the denominator sums posterior expected response
variances. Posterior Outfit averages the posterior expected squared
standardized residual for each rating. These sums and averages use the rating
weights. Each person's posterior uses all of their retained ratings.

When comparing software, check whether residuals are formed for individual
ratings or for a person's total across criteria scored by the same rater.
Opposite residuals can cancel in the total. Use the unrounded mean squares
when applying a screening interval. A flagged rater calls for inspection of
the contributing ratings. A contrast for a particular rater and criterion
can be examined with \code{\link{estimate_bias}}.

Access \code{summary(diag)$fit_screen} for each facet level, or use
\code{summary(diag, include_person = TRUE)} to include persons. \code{Persons}
counts distinct persons and \code{RatingRows} counts retained rows with
positive weight. \code{Infit} and \code{Outfit} are unrounded on the selected
\code{Basis}. Strict comparisons with \code{Lower} and \code{Upper} give
\code{below}, \code{within} (including equality), or \code{above}. A finite
value outside either limit establishes \code{Flagged = TRUE}. If neither
statistic establishes a flag and either is missing, the result is \code{NA}.
An unready calibration withholds both classifications and records the reason.
For older diagnostic objects without a recorded basis, the summary and range
plot use plug-in values. Specify \code{fit_method} to override this choice.

Supply \code{rater_facet} and \code{criterion_facet} by name to \code{summary()}
for the observed score frequencies and equal-score counts in
\code{$rating_patterns}. Both use the integer categories assigned during
calibration. Frequencies are counted by rater and category across all retained
positive-weight rows, regardless of input data grouping.
By default a unit is one person's work for one rater.
For multiple tasks or occasions per person, pass the corresponding retained
identifier columns, e.g. \code{unit = c("Task", "Occasion")}.
\code{AllEqualUnits} counts units with identical scores on at least two
distinct observed criteria. Its denominator is \code{MultiCriterionUnits}.
Units with repeated entries for one criterion are counted separately in
\code{RepeatedCriterionUnits} and are excluded from this denominator. These
counts describe the positive-weight rating rows even when fit is withheld.
A shared score can also reflect genuinely similar performance across criteria.

The CSV-ready table carries the actual classifications. Decimal CSV readers
can round values next to an endpoint. For numerical reanalysis, save the
object with \code{saveRDS()}, or add exact hexadecimal columns to the CSV
as shown below. Keep the decimal columns for reading.

Unified diagnostics include \code{readiness}, independently of optimizer
convergence. When unready, homogeneity tests are withheld (\code{NA}) and plots
omit interval bars; descriptive estimates and fit statistics remain available.
Summary/print output and plot notes retain the reasons, including after saving
and reloading the diagnostic object. Numerical readiness is not a guarantee
of interval coverage or fit-screening accuracy.

Residual PCA averages standardized residuals for each Person and selected facet
level or joint context. Results are exploratory. Missing or non-positive
semidefinite pairwise correlations are reported as unavailable. For example,
use \code{plot(diagnose_mfrm(fit, residual_pca = "facet"), facet = "Criterion",
type = "residual_pca")} to see the first contrast. When fit readiness requires review the plot subtitle gives the reason.

For primary EAP person scores, model reliability is
\eqn{v/(v+s)}, where \eqn{v} is the sample variance of finite EAP estimates
(denominator \eqn{n-1}) and \eqn{s} is the mean squared posterior SD for the same
persons. Model separation is \eqn{\sqrt{v/s}}. This describes posterior score
separation conditional on the fitted calibration; it is not repeated-sample
classification accuracy. \code{RealReliability} substitutes the fit-inflated
\code{RealSE} and is a descriptive extension of that formula.
For WLE/JML person scores and facet estimates, true-score variance is estimated
as \eqn{\max(0,v-s)} and reliability as \eqn{\max(0,v-s)/v}.
\code{ReliabilityBasis} identifies which construction is used. Undefined
quantities remain \code{NA}.
}
\examples{
ratings <- load_mfrmr_data("example_operational")
fit <- fit_mfrm(ratings, person = "Person", facets = c("Rater", "Criterion"), score = "Score")
diag <- diagnose_mfrm(fit)

# Inspect reliability/separation per facet and top unexpected rating rows
diag$reliability
head(diag$unexpected, 5)
s <- summary(diag, rater_facet = "Rater", criterion_facet = "Criterion")
subset(s$fit_screen, Facet == "Rater")
s$rating_patterns$units
# Preserve the stored double precision, including values next to an endpoint.
tab <- s$fit_screen
for (nm in c("Infit", "Outfit", "Lower", "Upper"))
  tab[[paste0(nm, "Exact")]] <- sprintf("\%a", tab[[nm]])
path <- tempfile(fileext = ".csv")
utils::write.csv(tab, path, row.names = FALSE)
restored <- utils::read.csv(path, colClasses = "character")
identical(as.numeric(restored$InfitExact), tab$Infit)
}
