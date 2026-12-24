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
  \item{design_grid}{Optional \code{data.frame} (or named list) specifying positive integer sample sizes, with one column per random facet. Both singular facet names (e.g., \code{expand.grid(Rater = 1:4, Criterion = 2:5)}), plural forms (\code{Raters}, \code{Tasks}, \code{Criteria}), and \code{n_<facet>} are accepted across all estimators. For nested facets, counts are per parent level. For Henderson, \code{NULL} returns the default grid around observed harmonic facet counts. For balanced complete ANOVA/MINQUE designs it projects the observed counts; incomplete or unequal designs require an explicit future grid.}
  \item{...}{Additional arguments forwarded to methods, such as composite \code{weights} (supported for \code{"anova"}, \code{"minque0"}, \code{"urgenova"}, and \code{"reml"} multivariate G-Study objects) or \code{plan} (a \code{data.frame} or named list of \code{data.frame}s specifying arbitrary unbalanced, incomplete-block, or partial double-scoring allocation plans with person and facet columns plus optional positive \code{Weight}).}
}
\value{
A \code{data.frame} (for \code{method = "urgenova"}, \code{method = "reml"}, or
arbitrary \code{plan} projections) or \code{"mfrm_multivariate_d_study"}
object reporting candidate facet counts, \code{TotalRatingsPerPerson},
\code{UniverseVar}, \code{RelErrorVar}, \code{AbsErrorVar}, \code{RelSEM},
\code{AbsSEM}, \code{G}, and \code{Phi}. When \code{plan} is supplied, each
row summarizes one plan (\code{Persons}, \code{TotalRatings},
\code{MeanRatingsPerPerson}, min/max SEMs, and design-level \code{G}/\code{Phi}),
with per-person rows in \code{attr(out, "person_sem")}.
}
\details{
For a G-study with fixed facets, each candidate uses the same fixed
levels and weights. The grid contains random facets only.
\code{TotalRatingsPerPerson} counts the original rating rows required
per person, including every fixed level, even levels given zero weight.
Multiple score columns in one source row count as one rating row.
A higher coefficient after fixing a facet refers to a different universe
of generalization. Use the original data in \code{\link{mfrm_g_study}}
to change that universe.

For \code{plan} projections, \code{mfrm_d_study()} evaluates exact per-person
error variances across arbitrary unbalanced or incomplete-block allocations,
reporting design-level average \code{G}, \code{Phi}, \code{RelSEM},
\code{AbsSEM}, and min/max person SEMs (with per-person rows in
\code{attr(out, "person_sem")}). On fixed-facet \code{"reml"} G-studies, every
person in a \code{plan} must cover all positive-weight fixed-facet levels
(zero-weight-only persons and missing positive-weight combinations are rejected).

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

# Compare 1-to-3 raters crossed with 2 or 4 criteria
mfrm_d_study(gt, design_grid = expand.grid(Rater = 1:3, Criterion = c(2, 4)))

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
mfrm_d_study(gt_reml, plan = plan)
}
