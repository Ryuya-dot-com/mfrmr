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
observation weight are preserved at their row positions as \code{NA}.}

\item{ability}{\code{"conditional"} (default, conditioning on supplied
\code{theta} or fitted person estimates) or \code{"population"} (drawing one
latent ability per unique person in each replication from an \code{"MML"}
person distribution and sharing that draw across all of that person's ratings).}

\item{theta}{Optional numeric vector of latent abilities for
\code{ability = "conditional"}: either named by Person ID, of length 1, or of
length equal to the number of assignment rows before exclusions.
Named values must cover each active ID exactly once. An unnamed row
vector lets the same person have different abilities on different rows.
To simulate stable ability, reuse one value per ID.}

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
when \code{newdata = NULL}) and \code{nsim} columns named \code{sim_1},
..., \code{sim_<nsim>}, carrying \code{"seed"} and \code{"mfrm_simulation"}
attributes. Values are the original grades when \code{rating_levels}
was specified and integer categories otherwise. When refitting generated
ratings, supply the same \code{rating_levels} as in the calibration.
}
\description{
Generates simulated rubric responses on the calibration's retained
assignment or a supplied \code{newdata} assignment for \code{"RSM"} and
\code{"PCM"} fits, holding the fitted calibration parameters fixed.
}
\details{
Conditional simulation asks how ratings could vary for these abilities
under the fitted model. Supply finite \code{theta} for new IDs or for
nonfinite person estimates. Population simulation asks how ratings could
vary across new draws of people under the MML population assumptions.
Neither option estimates how the calibration itself varies. Positive
row weights do not replicate rows. Preserve the fitted model, assignment
in row order, seed, RNG settings and package versions.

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
\code{\link{simulate_mfrm_ratings}} for known predictors and thresholds,
\code{\link{fit_mfrm}}, \code{\link{mfrm_batch_fit}},
\code{\link{mfrm_plan_comparison}}
}
\examples{
ratings <- load_mfrmr_data("example_core")
fit <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                 method = "MML", rating_min = 1, rating_max = 4)
# Rows follow rating assignments. Each column is a complete replication.
sim_cond <- simulate(fit, nsim = 3, seed = 42)
head(sim_cond)

# Draw new person abilities once per person per replication from the MML prior
sim_pop <- simulate(fit, nsim = 3, seed = 43, ability = "population")
head(sim_pop)
attr(sim_pop, "mfrm_simulation", exact = TRUE)
# Means in score units illustrate random variation. Three draws cannot
# establish bias, interval coverage or model adequacy.
rbind(fixed_people = colMeans(sim_cond), new_draws = colMeans(sim_pop))
}
