\name{diagnose_mfrm}
\alias{diagnose_mfrm}
\alias{summary.mfrm_diagnostics}
\title{Review Unexpected Ratings, Fit and Measurement Precision}
\description{
Where do the ratings depart from the fitted model? Pass the result of
\code{\link{fit_mfrm}}. Start with \code{summary(x)$fit_screen} and the
counts of evaluated and unavailable observations. Use \code{x$unexpected}
to find the underlying rows. A flag warrants inspection of the work,
rubric and scoring context before any action about a rater or a person.
}
\usage{
diagnose_mfrm(
  fit,
  residual_pca = c("none", "overall", "facet", "both"),
  pca_max_factors = 10L,
  mnsq_range = c(0.7, 1.3),
  fit_method = c("auto", "posterior", "plugin"),
  zstd_limit = 2, pca_reps = 0L, pca_seed = NULL,
  rater_facet = NULL, criterion_facet = NULL, unit = NULL,
  readiness_scope = c("strict", "partial"),
  include_person_fit = TRUE)

\method{summary}{mfrm_diagnostics}(
  object, digits = 3L, top_n = 10L, include_person = !is.null(reference),
  mnsq_range = NULL, fit_method = NULL, ...,
  rater_facet = NULL, criterion_facet = NULL, unit = NULL,
  zstd_limit = NULL, reference = NULL,
  readiness_scope = NULL)
}
\arguments{
  \item{fit}{A fitted model object returned by \code{\link{fit_mfrm}}.}
  \item{object}{A result of \code{diagnose_mfrm()}.}
  \item{digits}{Decimal places for the rounding comparison and ordinary
  printed values. The screen always uses full precision.}
  \item{top_n}{Nonnegative integer limiting the unexpected rating rows returned by the summary. Zero omits the rows and retains their total.}
  \item{include_person}{Include person rows in the screen and counts.
  Defaults to true when comparing a reference and false otherwise.}
  \item{zstd_limit}{Positive absolute limit for each standardized fit statistic.
  The default is 2. In \code{summary()}, a null limit, mean-square range
  or fit method uses the setting stored in the diagnostic object.}
  \item{reference}{Optional data frame of reported statistics. See Details
  for the required columns.}
  \item{rater_facet, criterion_facet}{Supply \code{rater_facet} (and optionally
  \code{criterion_facet}) to include rating patterns and endpoint concentration.
  Omitting \code{criterion_facet} computes rater-level category and concentration
  summaries only (criterion-level and paired-residual tables require both facets).
  Specify these in \code{diagnose_mfrm()} to include the paired residual gap in any
  requested PCA simulations. Specifying them only in \code{summary()}
  computes descriptive patterns without running simulations.}
  \item{unit}{Optional retained column names that distinguish performances
  within a person. For paired residuals, matching also uses all remaining
  base facets. Supply the same performance identifiers for both raters.}
  \item{...}{Reserved for additional summary arguments.}
  \item{residual_pca}{Optional residual principal-components mode (\code{"none"}, \code{"overall"}, \code{"facet"}, or \code{"both"}).}
  \item{pca_max_factors}{Maximum number of residual PCA factors extracted when \code{residual_pca != "none"}.}
  \item{pca_reps}{Number of population simulations and refits for the first
  residual eigenvalue. The default of zero skips the simulation. Positive
  values select \code{residual_pca = "facet"} if the mode is omitted.
  An explicit \code{"none"} is incompatible with positive values.}
  \item{pca_seed}{Optional nonnegative integer seed for the simulations.
  A supplied seed preserves the caller's random-number state. With
  \code{NULL}, simulations advance the current random-number stream.}
  \item{mnsq_range}{Inclusive \code{MnSq} screening interval for \code{summary()$flagged_elements} (default \code{c(0.70, 1.30)}, matching \code{\link{step_mfrm_diagnose}} and \code{\link{plot.mfrm_fit}}; use \code{c(0.50, 1.50)} to examine sensitivity to a wider interval).}
  \item{fit_method}{Choose how to account for person ability in Infit and
  Outfit. The default \code{"auto"} uses \code{"posterior"} for MML, averaging
  over the ability distribution given the ratings. The \code{"plugin"}
  method uses one ability estimate per person and is the default for JML
  and CML. The choice applies to both MnSq and ZSTD.}
  \item{readiness_scope}{Screening scope when calibration readiness is
  \code{"partial"}: \code{"strict"} (default) withholds all element flags
  whenever any global check triggers review; \code{"partial"} isolates only
  affected elements (such as boundary-separated raters) while screening
  locally identified elements and disconnected components separately.}
  \item{include_person_fit}{Logical; if \code{TRUE} (default), attaches
  \code{$person_fit} via \code{\link{compute_person_fit_indices}}:
  ability-corrected \code{lz*} for eligible unpenalized \code{JML} estimates
  with unit weights, otherwise uncorrected \code{lz} when available.
  With default \code{MML} and \code{EAP}, fitting ability from the same
  ratings can make the normal-reference screen conservative. Check
  \code{ReportIndex} and \code{ReportCaveat} for each person.}
}
\value{
An S3 diagnostic bundle of class \code{"mfrm_diagnostics"} containing \code{reliability} (per-facet \code{ModelReliability}, \code{RealReliability}, \code{ModelSeparation}, \code{RealSeparation}, \code{Strata}, and \code{HomogeneityChiSq}), \code{measures} (element-level \code{Estimate}, \code{ModelSE}, \code{RealSE}, \code{FairM}, \code{FitBasis}, \code{InfitMnSq}, \code{InfitZSTD}, \code{OutfitMnSq} and \code{OutfitZSTD} on that basis), \code{unexpected} (flagged rating rows sorted by \code{|StdResidual|}), and \code{person_fit} (an \code{mfrm_person_fit_indices} table when \code{include_person_fit = TRUE}, summarized in \code{summary(diag)$person_fit}).
}
\seealso{
\code{\link{fit_mfrm}}, \code{\link{compute_person_fit_indices}}, \code{\link{fair_average_table}}, \code{\link{plot.mfrm_fit}}, \code{\link{export_facets_tables}}
}
\section{Individual score uncertainty}{
Inspect \code{person_intervals$identification}, \code{person_intervals$checks}
and \code{person_intervals$by_person} alongside calibration readiness.
Supply \code{rating_records} to \code{\link{fit_mfrm}} to document how
the ratings were assigned, retained and shared.
}
\details{
\subsection{Plug-in vs posterior fit statistics and screening}{
Use \code{fit_screen} in the summary to find elements for review.
Mean squares near one indicate variation of the expected magnitude.
Large values suggest more variation and small values less. Outfit
can be especially sensitive to a single surprising rating. Inspect
\code{unexpected} for the specific ratings and their expected scores
before acting on a flag. The sign of \code{StdResidual} follows the
observed score minus the expected score.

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
For example, \code{measures$InfitZSTD} is the selected value.
For posterior diagnostics \code{PostInfitZSTD} gives that same value and
\code{PluginInfitZSTD} gives the point-based alternative. A missing value
does not trigger a switch of methods. Real SE always uses plug-in Infit.

Saved diagnostic objects can recover the selected basis from
\code{measures$FitBasis}. When the recorded settings are incomplete
or inconsistent, specify \code{fit_method} for a new screen or run
\code{diagnose_mfrm()} again with the original settings.

In the same row, \code{InfitZSTDStatus}
and \code{OutfitZSTDStatus} compare each ZSTD with the negative and positive
limits. Exact endpoints are within range. These checks leave \code{Flagged}
and \code{flagged_elements} based on the two mean squares alone.
The joint rater rule in \code{\link{step_mfrm_diagnose}} uses an
out-of-range Infit mean square and an absolute Infit ZSTD at least as large
as its threshold (Outfit MnSq and ZSTD are shown separately for outlier
inspection, and the location rule applies only when six or more finite raters
are present). In contrast, \code{diagnose_mfrm()} flags elements whenever
Infit \emph{or} Outfit mean square lies outside limits without ZSTD gating. The unexpected-rating threshold applies to individual
residuals and remains fixed at 2. The summary records how many retained
ratings have finite standardized residuals (\code{n_evaluated}) or
lack them (\code{n_unavailable}). When none can be evaluated,
\code{n_unexpected} is missing. Selecting fewer rows with \code{top_n}
leaves these counts unchanged.

\code{summary()} also returns \code{fit_settings} with the basis, limits,
rounding and calibration settings, \code{fit_summary} with counts by facet
and statistic, and \code{fit_checks} with one row per element and statistic.
In the latter table, \code{Flagged} refers only to that statistic.
\code{RoundedFlagged} applies the same limits after \code{round()}.
\code{RoundingChanged} compares the two decisions.
The printed screen marks values outside the limits with an asterisk and
withheld decisions with a question mark. It shows extra digits near a
limit to make the original decision visible.
}

\subsection{Comparing the two fit rules}{
Both \code{summary(diag)$fit_rules} and \code{summary(wf)$fit_rules}
report the number flagged, evaluated and withheld for each rule. Compare
the same facet, calibration, fit basis, limits and readiness scope.
The workflow reports only the selected rater facet. For each element,
read \code{summary(diag)$fit_screen} or the workflow's
\code{summary(wf)$rater_diagnostics}.
\describe{
  \item{\code{MnSqFlagged}}{The \code{infit_or_outfit} rule flags either
  mean square outside the inclusive range. This is the rule for
  \code{flagged_elements} in a diagnostic summary.}
  \item{\code{JointFitFlagged}}{The \code{infit_and_zstd} rule requires
  Infit outside the range and an absolute Infit ZSTD at least as large
  as the limit. It ignores Outfit. An unavailable Infit, or a missing
  ZSTD when Infit is outside the range, withholds the decision.
  The workflow's combined \code{ScreenFlagged} also considers location.}
}
\code{MnSqReason} and \code{JointFitReason} explain unavailable decisions.
If no element is evaluable for a rule, its flag count is \code{NA}.

\code{person_fit_status} distinguishes \code{"computed"} from
\code{"not_requested"} and \code{"failed"}. Check \code{person_fit_reason}
when the calculation failed. Older results without a table or recorded
status have \code{"unknown"} status in the summary. A computed table
may still have unavailable indices for individual persons.
Known halo dependence or a calibration hold for the observation process
withholds both standardized person-fit indices and their flags. Read
\code{person_fit$ReviewReason}. An unavailable flag count is not zero.
}

\subsection{Choosing and reporting a screen}{
Eckes (2005, p. 210, Table 4) compared two mean-square ranges,
0.70 to 1.30 and 0.50 to 1.50. Myford and Wolfe (2003, pp. 407--409)
distinguish individual residuals from rater mean squares and discuss
limits in relation to the intended use. These sources do not establish
a universal cutoff for the joint Infit and ZSTD rule in
\code{\link{step_mfrm_diagnose}}. Report the rating design, number of
raters, rating counts, fit basis, limits, decision rule and unavailable
cases. Use unrounded values. Low Infit alone cannot diagnose centrality
(Jin and Eckes, 2022, pp. 241--243).

For an external comparison with \code{TAM::msq.itemfit}, match the
response categories, fitted probabilities, posterior distribution and
groups of rating cells. For \code{TAM::msq.itemfitWLE}, check WLE scores
and compare mean squares only. Standardized posterior fit values in
\code{mfrmr} are limited to the interval from -9 to 9. Parameter estimation
and fit aggregation are separate comparisons.
}

\subsection{Comparing against external FACETS reports}{
Supply unique \code{Facet} and \code{Level}
pairs and numeric \code{InfitMnSq}, \code{OutfitMnSq}, \code{InfitZSTD}
and \code{OutfitZSTD} columns. For FACETS score files these correspond to
InfitMS, OutfitMS, InfitZ and OutfitZ. Keep leading zeros in IDs.
For persons, use the fitted person column name or \code{"Person"}.
The checks and counts use the fitted column name. A subset is allowed.
Use \code{NA} for missing statistics. If supplied, \code{ObsCount} must
match the diagnostic weight total. Inspect \code{ReferenceCount},
\code{Reason} and \code{ComparisonReason} for unavailable comparisons.

\code{Agree} and \code{AgreeRounded} compare the full and rounded
decisions with the same reference decision at its supplied precision.
\code{ReferenceAtLimit} marks exact endpoints. \code{Available} counts
evaluable statistics and \code{Compared} counts matched decisions.
A zero denominator gives a missing count of flags or disagreements.
If a reference contains \code{FitBasis}, it must match the selected method.
For unlabelled tables, check this before comparison. In \code{fit_settings},
\code{Whexact} indicates whether the selected ZSTD includes the Wilson-Hilferty
\eqn{q/3} term. \code{PluginWhexact} records the plug-in setting separately.
For a FACETS comparison, check rating rows, aggregation, category support,
estimation, person scoring, stopping rules and the Wilson-Hilferty correction
(\code{whexact}). Select \code{fit_method = "plugin"} for point-based
comparisons. Agreement after rounding cannot establish the cause of a
discrepancy.
}

\subsection{Rating patterns, compression, and paired residual correlations}{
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

\code{rating_patterns$by_rater} and \code{rating_patterns$by_criterion}
report counts at the endpoints and in the two lowest and highest
categories using each rating's allowed range. Only rows with at least
three allowed categories contribute to \code{BottomTwo} and \code{TopTwo}.
Their percentages use \code{RowsWith3Plus} as the denominator and are
missing if it is zero. A middle score on a three-category scale counts in
both bands. Each retained positive-weight row counts once. Different
assignments and performance levels can affect these descriptive shares.

\code{rating_patterns$by_criterion} gives the unweighted sample score SD,
counts at each rating's allowed minimum and maximum, and numbers of persons
and positive-weight rating rows for each observed rater and criterion.
\code{ResidualExpectedCorrelation} correlates observed minus expected scores
with expected scores at the fitted person estimates, even when the MnSq
screen uses posterior integration. \code{CorrelationRows} and
\code{CorrelationPersons} count finite pairs and distinct persons in them.
The correlation requires a ready fit, at least three persons with usable
pairs and variation in observed scores, residuals and expectations.
Otherwise it is \code{NA} with a status. Raw counts and SD remain available
where defined. Negative correlations can suggest compression and positive
correlations can suggest more spread, but estimated abilities, assignment,
rubric limits and model fit also affect them. Even under the fitted
model the correlation can have either sign. A small score SD can result
from a narrow range of assigned performances. Compare shared performances
within each criterion before investigating central tendency. There is
no automatic cutoff.

For each pair of criteria,
\code{rating_patterns$residual_pairs} compares Pearson residuals at the
primary person estimates. Within a performance, keep only raters who
scored both criteria. At least two such raters are needed. An extra
rating from a rater on either criterion excludes that performance for
the pair. \code{RepeatedUnits} counts these exclusions.
\code{matching_columns} lists the performance identifiers. Match on a
person, any supplied \code{unit} columns and all remaining base facets.
For a given pair, \code{MatchedPersons} counts distinct persons and
\code{MatchedUnits} counts eligible performances.

With \eqn{m} qualifying raters on a performance, \code{SameRater} is the
weighted correlation across performances using the \eqn{m} within-rater
pairs, each with weight \eqn{1/m}. \code{OtherRater} crosses raters,
using all \eqn{m(m-1)} ordered pairs with weights \eqn{1/(m(m-1))}.
Thus each performance has total weight one in each correlation.
\code{SamePairs} and \code{OtherPairs} count the pairs before weighting.
These comparisons require a ready fit, at least three matched persons,
finite residuals and variation in both scores and both sets of residuals.

\code{Gap} subtracts the different-rater correlation from the same-rater
correlation. \code{rating_patterns$residual_gap} reports the unweighted
mean over criterion pairs when all are usable. Review \code{UsablePairs}
and each pair's status when the mean is unavailable. A positive gap may
reflect a shared impression, differences in rubric use or other model
misfit. The statistic describes the panel. It cannot identify a particular
rater or establish a halo effect. No fixed cutoff applies.

With both facet names and positive \code{pca_reps} in \code{diagnose_mfrm()},
the same refits used for PCA provide a separate reference for the mean
gap, using the same counting and upper-tail rules described below.
\code{rating_patterns$gap_replicates} preserves the individual gaps.
The gap can be available even if the rater PCA fails. The summary
reuses saved results for the original grouping. Changing the grouping
in the summary returns descriptive results for the new grouping.
}

\subsection{Residual PCA and simulated reference eigenvalues}{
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
type = "residual_pca")} to see the first contrast. When a fit needs review,
a message gives the reason. The reason is also stored in
\code{attr(p, "mfrm_notes")} on the returned plot \code{p}.

The selected entries in \code{residual_pca_by_facet} and
\code{residual_pca_overall} contain the person-by-level
\code{residual_matrix}, the pairwise \code{cor_matrix}, and \code{pca}
or a reason in \code{error}. Empty cells stay missing.
For each retained component with a positive, numerically resolved eigenvalue,
\code{pca$contribution} gives 100 times the squared unit eigenvector entries.
Each column sums to 100. Inspect \code{pca$loadings} for direction.
The sign of a component is arbitrary.

For a ready additive MML RSM or PCM without empirical Bayes adjustment,
each replication draws new person abilities from the fitted population,
simulates ratings on the retained rows with \ifelse{latex}{\code{stats::simulate}}{\code{\link[stats]{simulate}}},
refits the model with the same rubric and scoring method, and repeats the
residual PCA. The observed assignment and omissions stay fixed. Ability-based
assignment, the missingness mechanism and alternative latent structures are
not simulated. Even when the fit screen uses posterior integration, the
PCA uses Pearson residuals at the primary person estimates.

With positive \code{pca_reps}, \code{summary(diag)$pca_reference}
reports the observed \code{Eigenvalue}, counts \code{Requested},
\code{Attempted}, \code{Converged}, \code{Ready} and \code{Usable},
and the median and upper reference limit among usable refits. Usable
requires readiness and a finite eigenvalue for that particular grouping.
With \eqn{n} usable values, \code{Upper95} is the ordered value at
\eqn{\lceil 0.95(n+1) \rceil}. It requires a finite observed statistic and at least
2000 refits, all usable for that target (100 expected in the upper tail).
The median and the descriptive exceedance count can still be inspected
with fewer draws.
\code{AtLeastObserved} counts values at least as large as the observed one.
\code{UpperTail} adds one to both that count and its denominator.
Both comparisons require a finite observed value and a usable refit.
With 999 usable draws the Monte Carlo standard error for a tail frequency
near 0.05 is about 0.007. Few usable draws give coarse comparisons.
Check \code{diag$pca_reference$replicates} for individual results, warnings
and reasons. Unavailable comparisons generate a warning and leave the other
diagnostics available. Unsupported models have zero attempts.
These exploratory comparisons are conditional on successful refits and
have no multiplicity adjustment. A large value can reflect local dependence,
rubric differences or other model misfit. It cannot establish dimensionality.
}

\subsection{Separation and reliability definitions}{
High rater separation means the estimated severities vary relative to
their errors. Consistent differences in severity can coexist with poor
agreement. \code{Strata} is a descriptive index computed as
\eqn{(4S+1)/3}, where \eqn{S} denotes \code{RealSeparation}.
When empirical Bayes pooling is applied to facets, these reliability
calculations use the original location estimates and SEs.

In the reliability table, \code{NTotal} counts all levels, including fixed levels
and persons with infinite estimates. \code{NModel} and \code{NReal} count
free levels with a finite estimate and a finite positive model or real SE,
respectively. A separation or reliability estimate requires at least two
eligible levels. The historical \code{N} counts finite
estimates for persons and all levels for other facets. The measures table
identifies fixed locations in \code{Fixed} and leaves their estimated SEs blank.

\code{HomogeneityChiSq} tests equality of the free locations of a facet,
conditional on any fixed levels. The Wald test uses the full model covariance
of the centered locations. Its degrees of freedom are the rank of the
free contrasts, usually \code{NModel - 1}. For two free raters the statistic
equals their squared difference divided by the variance of that difference,
including the covariance. The chi-squared reference is asymptotic. Small
panels and short JML rating series can give unreliable p-values. Use
\code{\link{mfrm_contrasts}} for a particular comparison and its interval.

In this table \code{InferenceStatus}, \code{InferenceReason} and
\code{HomogeneityBasis} refer to the test. It requires an unpenalized
calibration, verified joint covariance and estimable comparisons compatible
with the constraints. An unavailable test has missing statistic, degrees
of freedom and p-value. Person scores have no fixed-effect test here.
EAP estimates are posterior means, and joint sampling covariance is
unavailable for the other reported person scores. Descriptive reliability
can still be available.

For primary EAP person scores, model reliability is
\eqn{v/(v+s)}, where \eqn{v} is the sample variance of finite EAP estimates
(denominator \eqn{n-1}) and \eqn{s} is the mean squared posterior SD for the same
persons. Include all observed persons with free abilities and exclude fixed
anchors. If required posterior precision is unavailable, retain the counts
but withhold EAP reliability, separation, strata and the homogeneity test.
An available interval for another person is unaffected. Model separation is \eqn{\sqrt{v/s}}. This describes posterior score
separation conditional on the fitted calibration; it is not repeated-sample
classification accuracy. \code{RealReliability} substitutes the fit-inflated
\code{RealSE} and is a descriptive extension of that formula.
For WLE/JML person scores and facet estimates, true-score variance is estimated
as \eqn{\max(0,v-s)} and reliability as \eqn{\max(0,v-s)/v}.
\code{ReliabilityBasis} identifies which construction is used. Undefined
quantities remain \code{NA}.
}
}
\references{
Eckes, T. (2005). Examining rater effects in TestDaF writing and speaking
performance assessments: A many-facet Rasch analysis.
\emph{Language Assessment Quarterly, 2}(3), 197--221.
\doi{10.1207/s15434311laq0203_2}

Jin, K.-Y., & Eckes, T. (2022). Detecting rater centrality effects in
performance assessments: A model-based comparison of centrality indices.
\emph{Measurement: Interdisciplinary Research and Perspectives, 20}(4),
228--247. \doi{10.1080/15366367.2021.1972654}

Myford, C. M., & Wolfe, E. W. (2003). Detecting and measuring rater effects
using many-facet Rasch measurement: Part I.
\emph{Journal of Applied Measurement, 4}(4), 386--422.
}
\examples{
ratings <- load_mfrmr_data("example_operational")
fit <- fit_mfrm(ratings, person = "Person", facets = c("Rater", "Criterion"),
                score = "Score")
diag <- diagnose_mfrm(fit)

s <- summary(diag, rater_facet = "Rater", criterion_facet = "Criterion")
# Count all evaluated ratings even when only a few unexpected rows are shown.
s[c("n_evaluated", "n_unavailable", "n_unexpected")]
stopifnot(s$n_evaluated + s$n_unavailable == nobs(fit))
table(diag$person_fit$ReportIndex, useNA = "ifany")
subset(s$fit_screen, Facet == "Rater")
# Positive standardized residuals mean higher scores than predicted.
head(diag$unexpected, 5)
# Reliability describes separation across elements, not exact agreement.
# Check the rater test separately. The person row has no homogeneity test.
diag$reliability
stopifnot(is.na(diag$reliability$pValue[1L]))
subset(diag$reliability, Facet == "Rater",
       select = c(HomogeneityBasis, df, pValue, InferenceStatus, InferenceReason))

# Look for patterns shared by criteria scored on the same performance.
s$rating_patterns$units
s$rating_patterns$by_rater
head(s$rating_patterns$by_criterion)
s$rating_patterns$residual_pairs
s$rating_patterns$residual_gap
pc <- diagnose_mfrm(fit, residual_pca = "facet")
pc$residual_pca_by_facet$Criterion$pca$contribution
\donttest{
# Refitting a model for every draw can take time.
# Expect a warning about unavailable PCAs. Inspect Reason below.
# These 39 draws illustrate the counts. Upper95 is withheld.
pc <- diagnose_mfrm(fit, pca_reps = 39L, pca_seed = 123L,
                    rater_facet = "Rater", criterion_facet = "Criterion")
# Some rater pairs lack usable correlations. Inspect each facet separately.
reference <- summary(pc)$pca_reference
reference[, c("Facet", "Requested", "Ready", "Usable", "UpperTail", "Reason")]
summary(pc)$rating_patterns$residual_gap
plot(pc, facet = "Criterion", type = "residual_pca")
}
# Preserve the stored double precision, including values next to an endpoint.
tab <- s$fit_screen
for (nm in c("Infit", "Outfit", "Lower", "Upper"))
  tab[[paste0(nm, "Exact")]] <- sprintf("\%a", tab[[nm]])
path <- tempfile(fileext = ".csv")
utils::write.csv(tab, path, row.names = FALSE)
restored <- utils::read.csv(path, colClasses = "character")
stopifnot(identical(as.numeric(restored$InfitExact), tab$Infit))
unlink(path)

# Compare one illustrative report row at two decimal places.
fit <- readRDS(system.file("examples", "bias-jml.rds", package = "mfrmr"))$fit
diag <- diagnose_mfrm(fit, mnsq_range = c(0.50, 1.50), zstd_limit = 2)
ref <- data.frame(Facet = "Person", Level = "P048", ObsCount = 8,
                  InfitMnSq = 0.50, OutfitMnSq = NA, InfitZSTD = NA, OutfitZSTD = NA)
s <- summary(diag, reference = ref, digits = 2)
subset(s$fit_summary, Compared > 0)
# P048 rounds to the lower limit, masking a value just outside the range.
checked <- subset(s$fit_checks, !is.na(Agree))
checked
stopifnot(nrow(checked) == 1L, !checked$Agree, checked$AgreeRounded)
}
