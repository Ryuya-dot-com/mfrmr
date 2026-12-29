\name{mfrm_batch_fit}
\alias{mfrm_batch_fit}
\title{Fit the same rating model to multiple samples}
\description{
How often can you draw inferences across repeated samples? Give one
score column per sample for a shared assignment or a list of data frames
for different assignments. With \code{return_fits = FALSE}, check
\code{InferenceReady} and \code{Reason} alongside \code{Converged} for every attempt.
In MML, an endpoint total can remove the only informative link between
panels. Check each column even when the assignment is identical.

The numerical fits can run on multiple native C++ workers. R callbacks
receive results in input order.
}
\usage{
mfrm_batch_fit(
  data, person, facets, score = "score", score_matrix = NULL,
  model = c("RSM", "PCM", "GPCM"),
  method = c("MML", "JML", "JML_jeffreys", "CML"),
  step_facet = NULL, slope_facet = NULL, slope_reference = NULL,
  slope_type = c("full_predictor", "ability_only"),
  gpcm_mml_identification = c("free_population",
    "fixed_standard_normal", "unconstrained_slopes"),
  gpcm_scale_unit = c("auto", "constraints"),
  person_score = c("auto", "EAP", "WLE"),
  rating_min = NULL, rating_max = NULL, anchors = NULL,
  group_anchors = NULL, dummy_facets = NULL,
  population_formula = NULL, person_data = NULL, step_constraints = NULL,
  category_support = NULL, facet_formulas = NULL, facet_data = NULL,
  slope_prior_sd = NULL, quad_points = 31L,
  mml_integration = c("auto", "fixed", "adaptive"), xtreme = 0,
  whexact = FALSE, facets_compat = FALSE, bias_facets = NULL, maxit = 400L, reltol = 1e-9,
  threads = 1L, return_fits = TRUE, weight = NULL,
  noncenter_facet = "Person", positive_facets = NULL,
  centering_scope = c("auto", "remainder", "facet"), person_id = NULL,
  population_sd = NULL, facet_interactions = NULL,
  interaction_policy = "strict", interaction_prior_sd = NULL,
  facet_shrinkage = c("none", "empirical_bayes", "laplace"),
  facet_prior_sd = NULL, on_unmatched_anchor = "error", repeated_ratings = "review",
  missing_codes = NULL, FUN = NULL, replicate_id = NULL,
  on_error = c("stop", "record"), rating_levels = NULL)
}
\arguments{
  \item{data}{A template \code{data.frame} (when \code{score_matrix} is supplied) or a list of \code{data.frame}s of observed ratings.}
  \item{person}{Character string naming the person identifier column.}
  \item{facets}{Character vector of non-person facet column names.}
  \item{score}{Character string naming the numeric rating column.}
  \item{score_matrix}{Optional integer/numeric matrix (\code{nrow(data) x R}) of
  replicated scores. Supply plain numeric values in every column. Check signedness and
  rubric bounds before combining imported columns into a matrix, which may discard type
  information. Missing scores are omitted per column. Inferred limits span
  retained ratings in columns that pass input checks and the declared
  category support. With \code{on_error = "record"}, a column that
  fails the category span check on its own cannot widen the inferred
  range for the other columns. If individually plausible ranges give
  an implausible shared range, verify the common rubric. No grade,
  including 99, is automatically treated as missing.
  A later estimation or callback failure leaves these
  limits unchanged. Set both limits to keep a fixed rubric across batches.}
  \item{missing_codes}{Missing-code policy as in \code{\link{fit_mfrm}}, applied before row selection in each replicate.}
  \item{model}{\code{"GMFRM"} is accepted as an alias for \code{"GPCM"}; fitted objects retain the code \code{"GPCM"}. Measurement model family (\code{"RSM"}, \code{"PCM"}, or \code{"GPCM"}).}
  \item{method}{Estimation method (\code{"MML"}, \code{"JML"}, \code{"JML_jeffreys"}, or \code{"CML"}).}
  \item{step_facet}{Facet owning thresholds for PCM or GMFRM. Omit for
    RSM. See \code{\link{fit_mfrm}} for shared steps.}
  \item{slope_facet}{Facet(s) owning discrimination slopes when \code{model = "GPCM"}.}
  \item{slope_reference}{Reference slope facet constrained to geometric mean 1 in 2-family \code{GPCM}.}
  \item{slope_type}{GPCM parameterization: \code{"full_predictor"} or \code{"ability_only"}.}
  \item{gpcm_mml_identification}{Scale identification rule for GPCM MML estimation.}
  \item{gpcm_scale_unit}{How distinct anchors interact with the GPCM scale constraints; see \code{spec} in \code{\link{fit_mfrm}}.}
  \item{person_score}{For JML use \code{"auto"}. CML uses WLE and rejects EAP. Primary person ability estimator (\code{"auto"}, \code{"EAP"}, or \code{"WLE"}).}
  \item{rating_levels}{All numeric rubric grades in strictly increasing
    order, including unused grades. For ordered half points use
    \code{seq(1, 4, by = 0.5)}. Omit \code{rating_min} and \code{rating_max}
    when declaring grades. Each adjacent transition is one model step.}
  \item{rating_min}{Minimum integer rubric score.}
  \item{rating_max}{Maximum integer rubric score.}
  \item{on_unmatched_anchor}{An unobserved anchor level raises an error. Use \code{"warn"} to continue with an explicit warning and inference review.}
  \item{repeated_ratings}{Use \code{"review"} to flag repeated person-facet assignments or \code{"independent"} for known independent repeat occasions.}
  \item{anchors}{Ordinary RSM/PCM JML accepts person and script benchmarks as in \code{\link{fit_mfrm}}. Optional element anchor table.}
  \item{group_anchors}{Optional group-mean anchor table.}
  \item{dummy_facets}{Optional dummy facets fixed at 0.}
  \item{population_formula}{Optional latent-regression formula for \code{MML}.}
  \item{person_data}{Optional person covariate \code{data.frame} (or list of \code{data.frame}s).}
  \item{step_constraints}{Optional step-constraint declarations.}
  \item{category_support}{Optional per-level category support bounds.}
  \item{facet_formulas}{Optional explanatory facet covariate formulas.}
  \item{facet_data}{Optional covariate tables for explanatory facets.}
  \item{slope_prior_sd}{Optional log-normal prior SD regularizing GPCM log-slopes.}
  \item{quad_points}{Integer number of quadrature points, at least five, for \code{MML} (default \code{31L}).}
  \item{mml_integration}{Integration mode: \code{"auto"} (MML default), \code{"fixed"}, or \code{"adaptive"}. See \code{\link{fit_mfrm}} for automatic refinement and the person-level checks at a manually selected order.}
  \item{xtreme}{JML adjustment in weighted total-score units. The default
  \code{0} leaves unanchored extreme totals without finite measures or Fair
  averages. See \code{\link{fit_mfrm}} for the effect on calibration.}
  \item{whexact}{Include the Wilson-Hilferty \eqn{q/3} term in plug-in ZSTD
(\code{FALSE} by default). Posterior-integrated ZSTD always includes this
term. This option leaves mean squares, estimates and standard errors unchanged.}
  \item{facets_compat}{Logical preset for unpenalized \code{JML}: sets
  \code{xtreme = 0.3} and \code{whexact = FALSE} unless explicitly overridden
  (matching \code{FACETS} table conventions while flagging adjusted extremes in
  \code{MeasureState}).}
  \item{bias_facets}{Optional target and context facet names for local bias. Each returned fit identifies both elements, the target direction and the individual t interval.}
  \item{maxit}{Maximum optimization iterations (default \code{400L}).}
  \item{reltol}{Relative convergence tolerance (default \code{1e-9}).}
  \item{threads}{Number of C++ worker threads (default \code{1L}). When the CRAN check environment variable \code{_R_CHECK_LIMIT_CORES_} is enabled, requests are capped at two workers.}
  \item{return_fits}{Keep complete fits by default. Use \code{FALSE} for a
  compact per-replicate summary when \code{FUN} is absent.}
  \item{FUN}{Optional R function receiving one fit or failure record at a
  time in input order. Leave \code{return_fits = TRUE} for this mode.
  Each return value, including \code{NULL}, occupies one list position.}
  \item{replicate_id}{One unique nonempty ID per replicate. Otherwise
  complete unique list or column names identify replicates, with local
  positions used for unnamed inputs. Use stable IDs across blocks.}
  \item{on_error}{The default stops on invalid input or a callback error.
  Use \code{"record"} to keep individual encoding or callback failures.
  Shared design and argument checks can still stop the call.}
  \item{weight}{Optional column name of nonnegative observation weights.}
  \item{noncenter_facet}{Facet left uncentered to set the scale origin (default \code{"Person"}).}
  \item{positive_facets}{Optional character vector of facets oriented positively (\code{Sign = +1}).}
  \item{centering_scope}{Under \code{"auto"}, applied anchors set the origin of their facet. Explicit \code{"remainder"} centers the unanchored elements and \code{"facet"} centers the entire partially anchored facet. See \code{\link{fit_mfrm}}.}
  \item{person_id}{Optional person identifier column name in \code{person_data}.}
  \item{population_sd}{Optional positive SD for a fixed zero-mean RSM/PCM MML population when no formula is supplied. With a formula, the SD stays fixed and identifiable mean coefficients are estimated. Fixing the SD emits one \code{mfrm_fixed_population_warning} per distinct assumption in the batch. With \code{return_fits = FALSE}, the compact result carries replicate-specific assumptions in \code{population_assumptions_by_replicate} when retained anchors differ, or the shared assumption in its \code{"fixed_population"} attribute. With centered facets, the default estimates the common population mean and SD. See \code{\link{fit_mfrm}}.}
  \item{facet_interactions}{Optional list of length-2 character vectors declaring joint zero-margin 2-way facet interactions.}
  \item{interaction_policy}{Interaction identification policy: \code{"strict"} (default), \code{"observed_cells"}, or \code{"regularized"} (for \code{MML}/\code{JML}).}
  \item{interaction_prior_sd}{Optional positive normal prior SD in logits for interaction terms when \code{interaction_policy = "regularized"}.}
  \item{facet_shrinkage}{Facet regularization mode: \code{"none"} (default), \code{"empirical_bayes"}, or \code{"laplace"}.}
  \item{facet_prior_sd}{Optional prior SD for \code{facet_shrinkage}.}
}
\value{
By default, a list of fitted objects or failure records. With \code{FUN},
a list of callback results. Both lists carry an \code{"elapsed_sec"}
attribute. With \code{return_fits = FALSE}, a compact data frame records
convergence, iteration counts, log-likelihoods, \code{RetainedRows},
\code{OmittedRows}, \code{RepeatedRows} and \code{InferenceReady}.
For manual MML integration, \code{QuadratureStatus} reports
\code{person_moments_stable} if all checked EAPs and posterior SDs agree,
\code{person_quadrature_not_verified} if any require review, or
\code{exact_fixed_abilities} for fixed abilities. The person check holds
calibration constant. Keep the fits to see which persons require review.
The compact result's \code{"row_events"} attribute contains a field-level event table per
replicate. Recorded input or solver errors appear in
\code{attr(result, "errors")}. A likelihood boundary can prevent inference
without producing an error. Inspect \code{Reason} even when
\code{Converged} is true.
}
\details{
\subsection{Choosing inputs}{
For different assignments, supply one data frame per replicate. For
a common assignment, column j of \code{score_matrix} holds all ratings
for replicate j. Each score must correspond to the same template row
in every column. Use the same rubric across replicates. A planned row
with a missing score and an assignment without that row have different
omission counts even when they yield the same complete ratings.
}
The same model and method checks as in \code{\link{fit_mfrm}} apply
before fitting any replicate, including with \code{on_error = "record"}.
For JML and CML omit \code{population_formula}, \code{person_data},
\code{person_id} and \code{population_sd}. For RSM and PCM omit
\code{slope_facet}, \code{slope_reference} and \code{slope_prior_sd}
and leave \code{slope_type} at its default.

Keep the random seed, replicate IDs and scoring rules with your results.
Count all attempted fits, then converged fits and those ready for inference.
For interval studies also count available intervals and hits for each
target, using full fits or a callback. Readiness alone cannot establish
coverage. Report the number of hits relative to both available intervals
and all attempts.

Rows of \code{score_matrix} match template rows by position. The function
never reorders rating rows. It stops if row names reveal a conflict,
such as the same labels in a different order. Check the row order yourself
when either input lacks informative row names.

A list of person tables must have one table per replicate. If
named, both inputs must use the same unique IDs. Tables are aligned by
ID with a warning on reordering. If both inputs are unnamed, matching
is positional. The rule also applies with a score matrix.

The compact result includes \code{ReplicateID}, \code{Reason},
\code{FailedStage} and \code{CallbackError}. Custom results, explicitly
identified lists and lists in recording mode carry this information in
\code{attr(result, "status")}. In recording mode, an encoding failure
produces a list with \code{error}, \code{converged} and \code{readiness}.
Inspect \code{error} before extracting estimates. A failed callback
returns a \code{NULL} placeholder and preserves the fit status. Use
\code{attr(result, "row_events")[[id]]} with a character ID on the
compact result. Export those tables separately before writing CSV.

The same rubric and anchor checks apply as in \code{\link{fit_mfrm}}.
CML requires unit observation weights on retained ratings and rejects Laplace
facet regularization. Nonfinite conditional likelihood solutions are marked
unavailable for inference. The compact output retains the readiness status.
For unpenalized GMFRM JML, the batch warns once for each distinct joint
information or convergence issue. Set \code{return_fits = TRUE} to inspect
each replicate with \code{summary()} and \code{tidy()}.
Empirical Bayes shrinkage uses the final calibration after quadrature refinement.
With \code{return_fits = FALSE}, estimation and refinement use blocks of
up to eight replicates. The score matrix or encoded inputs remain in memory.
Complete fits and callbacks still use the full batch. To further limit
memory use, split the columns into blocks, retain global replicate
IDs and use the same declared rating bounds across all blocks. See
\code{vignette("mfrmr-workflow", package = "mfrmr")} for a paired example.
Numerical controls are supplied directly. For two-facet \code{step_formula}
models use \code{\link{fit_mfrm}} per replicate.
}
\seealso{
\code{\link{fit_mfrm}} for a single sample,
\code{\link{simulate_mfrm_ratings}} for known generating values,
\code{\link{fit_mfrm_testlet}} for batches with shared block effects.
}
\examples{
ratings <- load_mfrmr_data("example_core")
# The second assignment leaves out R04 for the first person.
# Four fewer planned ratings, zero missing scores in either input.
keep <- !(ratings$Rater == "R04" & ratings$Person == ratings$Person[1])
versions <- mfrm_batch_fit(
  list(full = ratings, partial = ratings[keep, ]),
  person = "Person", facets = c("Rater", "Criterion"), score = "Score",
  rating_min = 1, rating_max = 4, return_fits = FALSE
)
versions[c("ReplicateID", "RetainedRows", "OmittedRows", "InferenceReady", "Reason")]
stopifnot(diff(versions$RetainedRows) == -4, all(versions$OmittedRows == 0))
# For a simulation, use independently generated scores in each column.
fit <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score", method = "CML")

# Draw ratings independently at the fitted person and facet values.
# This plug-in simulation lets total scores vary even though CML conditions
# on the totals when fitting each draw. Four draws illustrate the workflow.
probs <- fitted(fit, type = "probs")
cats <- as.integer(colnames(probs))
set.seed(123)
sim_mat <- replicate(4L, vapply(seq_len(nrow(probs)), function(i) {
  sample(cats, 1L, prob = probs[i, ])
}, integer(1)))

runs <- mfrm_batch_fit(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  score_matrix = sim_mat,
  method = "CML",
  rating_min = 1,
  rating_max = 4,
  threads = 1L,
  replicate_id = paste0("draw", seq_len(ncol(sim_mat))),
  return_fits = FALSE
)
runs[c("ReplicateID", "RetainedRows", "Converged", "InferenceReady", "Reason")]
stopifnot(nrow(runs) == ncol(sim_mat))
# Keep unsuccessful draws in the denominator.
c(attempted = nrow(runs), converged = sum(runs$Converged),
  ready = sum(runs$InferenceReady))
}
