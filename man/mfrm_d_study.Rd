\name{mfrm_d_study}
\alias{mfrm_d_study}
\title{Project Decision-Study Generalizability (G), Dependability (Phi), and SEM}
\description{
Projects universe-score variance, relative error variance, absolute error variance, relative and absolute \code{SEM}, generalizability coefficient (\eqn{G}), and dependability index (\eqn{\Phi}) across candidate facet sample sizes (\code{design_grid}) or arbitrary allocation plans (\code{plan}) from an \code{\link{mfrm_g_study}}, \code{\link{tidymfrm}}, or \code{\link{fit_mfrm}} object.
}
\usage{
mfrm_d_study(
  x, design_grid = NULL, ...)
}
\arguments{
  \item{x}{An estimated G-Study object returned by \code{\link{mfrm_g_study}}, a \code{tidymfrm} workflow containing a G-Study, or a fitted \code{\link{fit_mfrm}} object.}
  \item{design_grid}{Optional \code{data.frame} (or named list) specifying positive integer sample sizes, with one column per random facet. Both singular facet names (e.g., \code{expand.grid(Rater = 1:4, Criterion = 2:5)}), plural forms (\code{Raters}, \code{Tasks}, \code{Criteria}), and \code{n_<facet>} are accepted across all estimators. For nested facets, counts are per parent level. For Henderson or REML, \code{NULL} reuses the G-study grid.
  For balanced complete ANOVA/MINQUE designs it projects the observed
  counts. Supply an explicit future grid for incomplete or unequal
  designs and to reproduce a custom ANOVA/MINQUE grid.}
  \item{...}{Additional arguments forwarded to methods, such as composite \code{weights} (supported for \code{"anova"}, \code{"minque0"}, \code{"urgenova"}, and \code{"reml"} multivariate G-Study objects) or \code{plan} (a \code{data.frame} or named list of \code{data.frame}s specifying arbitrary unbalanced, incomplete-block, or partial double-scoring allocation plans with person and facet columns plus optional finite, positive numeric \code{Weight}. Use the original column names, including for facets with display aliases. Factor and character weights are rejected).}
}
\value{
For ANOVA or MINQUE(0) a grid returns a
\code{"mfrm_multivariate_d_study"} object. Its \code{coefficients}
table includes \code{G}, \code{Phi}, \code{RelativeSEM} and
\code{AbsoluteSEM}. Its \code{targets} vector stores the inherited
\code{G} and \code{Phi} targets. Henderson and REML return a data frame. For Henderson and REML the columns include
candidate facet counts, \code{TotalRatingsPerPerson},
\code{UniverseVar}, \code{RelErrorVar}, \code{AbsErrorVar}, \code{RelSEM},
\code{AbsSEM}, \code{G}, and \code{Phi}. When \code{plan} is supplied, the result is a data frame.
Each row summarizes one plan (\code{Persons}, \code{TotalRatings},
\code{MeanRatingsPerPerson}, min/max SEMs, and design-level \code{G}/\code{Phi}),
with per-person rows in \code{attr(out, "person_sem")}.
}
\details{
Use \code{G} for relative standing under common scoring conditions.
When raters or tasks differ across people, use an explicit \code{plan}
and inspect \code{PairG} for differences between unadjusted scores.
Use \code{Phi} for absolute decisions such as applying a common standard.
A shift affecting everyone equally can matter for the latter. Each
coefficient divides universe variance by its sum with the corresponding
error variance. SEM is in score units. A smaller SEM means less projected
error under the stated sampling design. Neither coefficient gives an
individual's probability of passing.

Set the targets in \code{\link{mfrm_g_study}} or
\code{\link{step_mfrm_gtheory}}. \code{mfrm_d_study()} inherits them
and takes no target arguments. Direct \code{mfrm_fit} input uses
\code{0.80} for both. Each table compares the unrounded projections
with \code{TargetG} and \code{TargetPhi}. A value at or above the target gives
\code{TRUE} in \code{MeetsTargetG} or \code{MeetsTargetPhi}. A status
other than \code{"Available"} gives \code{NA} for that coefficient's
target checks. The separate \code{MeetsG80} and
\code{MeetsPhi80} columns always use \code{0.80}. These checks apply to
\code{G} and \code{Phi} only. Interpret \code{PairG} separately.
For a saved study, inspect both targets before relying on a recommendation.
If the recorded targets conflict, recreate the G-study using the original
plan. See \code{\link{mfrmr_migration}} for incomplete records.
Choose targets for the intended use before comparing plans. A point
projection near a target can be sensitive to uncertainty in the variance components.

For Henderson or REML, plot the G-study with \code{type = "dstudy"}
to see its saved grid. For ANOVA or MINQUE(0), plot the returned
\code{mfrm_multivariate_d_study} directly. Use \code{view = "G"} or
\code{view = "Phi"} to focus on one coefficient. Display targets in
\code{plot()} leave the table unchanged. See \code{\link{plot.mfrm_fit}}.

A direct \code{mfrm_fit} input uses Henderson on retained ratings for a
grid. For a person-specific \code{plan}, supply a G-study or a workflow
with a G-study. Use one row per planned rating and choose either
\code{plan} or \code{design_grid}.

For a G-study with fixed facets, each candidate uses the same fixed
levels and weights. The grid contains random facets only.
\code{TotalRatingsPerPerson} counts the original rating rows required
per person, including every fixed level, even levels given zero weight.
Multiple score columns in one source row count as one rating row.
A higher coefficient after fixing a facet refers to a different universe
of generalization. Use the original data in \code{\link{mfrm_g_study}}
to change that universe.

For ANOVA, MINQUE(0) and Henderson with fixed facets, supply every
fixed combination once per person and random cell, with a common row
weight within that cell. Alternatively, omit all fixed columns and
supply one row per composite. Both forms count the original ratings.
When there is no distinct replicate variance, repeating a cell does
not produce independent residual draws. With a separate replicate
variance, only row noise is independent within a cell.

For \code{plan} projections, row weights are normalized within person
after any fixed-level weighting. Shared levels contribute through squared
sums of normalized weights. The method first averages the projected
variance components across people, giving each person one vote. It then
computes SEMs and coefficients from these averages. Thus the design
\code{AbsSEM} is the square root of mean absolute error variance.
Inspect \code{attr(out, "person_sem")} for unequal precision. These
projections treat estimated components as given. On fixed-facet \code{"reml"} G-studies, every
person in a \code{plan} must cover all positive-weight fixed-facet levels
(zero-weight-only persons and missing positive-weight combinations are rejected).

For each plan, \code{PairErrorVar} is half the mean error variance of
the raw score difference over all distinct unordered pairs. It adds to
\code{RelErrorVar} the variance of each random component that excludes
persons multiplied by the sum, over its levels, of the sample variances
of normalized level weights across people. Unassigned levels have zero
weight. A common rater shift cancels only to the extent that its weights
match. For independent people from the same population, \code{PairG}
is universe variance divided by its sum with \code{PairErrorVar}.
This is a ratio of average variances. It does not estimate the chance
of correctly ordering any specific pair. The projection assumes assignment
independent of the random effects. It does not account for selective second
marking or uncertainty in estimated variance components. Examine signed
moment estimates before interpreting any coefficient as reliability.
With fewer than two people, both pair quantities are missing and
\code{PairGStatus} explains why.

For \code{urgenova} and \code{reml}, \code{GStatus}/\code{PhiStatus} identify availability.
Zero total variance makes the coefficient undefined (\code{NA}), not zero;
its \code{MeetsG80}/\code{MeetsPhi80} flag is also \code{NA}.
Negative universe or projected error variance likewise makes the associated
coefficient unavailable. A zero universe variance with positive error variance
is a defined coefficient of zero. Negative error variance yields \code{NA} SEM.
Default and explicit plans use the same calculations, including for saved fits.
}
\seealso{
\code{\link{mfrm_g_study}}, \code{\link{plot.mfrm_fit}}
}
\examples{
ratings <- load_mfrmr_data("example_core")
gt <- mfrm_g_study(
  ratings,
  scores = "Score",
  person = "Person",
  facets = c("Rater", "Criterion"),
  method = "urgenova"
)

# Hold the budget at four ratings per person. Here two raters
# on two criteria give a smaller AbsSEM than one rater on four.
grid <- mfrm_d_study(gt, expand.grid(Rater = 1:3, Criterion = c(2, 4)))
grid[grid$TotalRatingsPerPerson == 4, c("Rater", "Criterion", "G", "Phi",
                                       "RelSEM", "AbsSEM")]

# Evaluate an arbitrary incomplete-block plan on a sparse REML G-study
gt_reml <- mfrm_g_study(
  ratings,
  scores = "Score",
  person = "Person",
  facets = c("Rater", "Criterion"),
  method = "reml"
)
plan <- expand.grid(
  Person = unique(ratings$Person)[1:4],
  Rater = c("R01", "R02"),
  Criterion = c("Content", "Organization"),
  stringsAsFactors = FALSE
)
# Only the first person misses both ratings from R02.
plan <- plan[!(plan$Person == plan$Person[1] & plan$Rater == "R02"), ]
out <- mfrm_d_study(gt_reml, plan = plan)
out[c("TotalRatings", "MeanRatingsPerPerson", "AbsSEM", "MaxAbsSEM")]
by_person <- attr(out, "person_sem", exact = TRUE)
by_person[c("Person", "Ratings", "AbsSEM")]
sqrt(mean(by_person$AbsErrorVar))  # matches the design AbsSEM

# Each person gets one rater. Compare a shared rater with two different
# raters. Only the shared rater's shift cancels in the score difference.
single <- mfrm_g_study(subset(ratings, Criterion == "Content"),
                       scores = "Score", facets = "Rater")
panels <- list(shared = data.frame(Person = 1:2, Rater = "A"),
               separate = data.frame(Person = 1:2, Rater = c("A", "B")))
z <- mfrm_d_study(single, plan = panels)
z[c("Plan", "G", "PairG", "Phi", "PairErrorVar", "PairGStatus")]
}
