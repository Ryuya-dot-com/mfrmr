\name{simulate.mfrm_fit}
\alias{simulate.mfrm_fit}
\title{Simulate Ordered Ratings from a Fitted Many-Facet Rasch Calibration}
\usage{
\method{simulate}{mfrm_fit}(
  object,
  nsim = 1L,
  seed = NULL,
  newdata = NULL,
  ability = c("conditional", "population"),
  theta = NULL,
  person_data = NULL,
  facet_data = NULL,
  ...
)
}
\arguments{
\item{object}{A fitted \code{"RSM"} or \code{"PCM"} calibration from \code{\link{fit_mfrm}}.}

\item{nsim}{Positive integer number of simulated datasets (default \code{1L}).}

\item{seed}{Optional single integer random seed. When supplied,
\code{.Random.seed} is restored on exit, matching \ifelse{latex}{\code{stats::simulate}}{\code{\link[stats]{simulate}}}.}

\item{newdata}{Optional assignment \code{data.frame} containing the fitted
person and base-facet columns (and optional weight column). Defaults to the
retained calibration data. Rows with missing/blank identifiers or zero
observation weight are preserved at their row positions as \code{NA_integer_}.}

\item{ability}{\code{"conditional"} (default, conditioning on supplied
\code{theta} or fitted person estimates) or \code{"population"} (drawing one
latent ability per unique person in each replication from an \code{"MML"}
person distribution and sharing that draw across all of that person's ratings).}

\item{theta}{Optional numeric vector of latent abilities for
\code{ability = "conditional"}: either named by Person ID, of length 1, or of
length \code{nrow(newdata)}.}

\item{person_data}{Optional person-covariate \code{data.frame} for new persons
when \code{ability = "population"} and \code{object} uses
\code{population_formula}.}

\item{facet_data}{Optional facet-covariate \code{data.frame} (or named list)
for unseen explanatory facet levels when \code{object} uses
\code{facet_formulas}.}

\item{...}{Unused; must be empty.}
}
\value{
A \code{data.frame} with \code{nrow(newdata)} rows (or \code{object$n_obs} rows
when \code{newdata = NULL}) and \code{nsim} integer columns named \code{sim_1},
..., \code{sim_<nsim>}, carrying \code{"seed"} and \code{"mfrm_simulation"}
attributes.
}
\description{
Generates simulated integer rubric responses on the calibration's retained
assignment or a supplied \code{newdata} assignment for \code{"RSM"} and
\code{"PCM"} fits, holding the fitted calibration parameters fixed.
}
\details{
\code{simulate.mfrm_fit()} uses the same C++ category-probability kernel as
\code{\link{predict.mfrm_fit}} and respects declared \code{category_support}
bounds on each step group. Calibration parameters (facet locations,
interactions, steps, and any MML population parameters) are treated as fixed
(\code{calibration_uncertainty = "fixed"} in
\code{attr(result, "mfrm_simulation")}). The returned \code{nsim}-column data
frame preserves input \code{row.names} and can be converted with
\code{as.matrix()} for \code{score_matrix} in \code{\link{mfrm_batch_fit}}
when all rows are active.
}
\seealso{
\code{\link{fit_mfrm}}, \code{\link{mfrm_batch_fit}},
\code{\link{mfrm_plan_comparison}}
}
\examples{
ratings <- load_mfrmr_data("example_core")
fit <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score")
sim_cond <- simulate(fit, nsim = 3, seed = 42)
head(sim_cond)

# Draw new person abilities once per person per replication from the MML prior
sim_pop <- simulate(fit, nsim = 3, seed = 42, ability = "population")
head(sim_pop)
}
