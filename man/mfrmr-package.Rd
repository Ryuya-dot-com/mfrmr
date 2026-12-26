\name{mfrmr-package}
\alias{mfrmr}
\alias{mfrmr-package}
\docType{package}
\title{Many-Facet Rasch Measurement, Diagnostics, and Generalizability in R}
\description{
\pkg{mfrmr} estimates examinee ability, rater severity, criterion difficulty,
and category step thresholds on a common logit scale using fast C++ likelihood
estimation (\code{MML} by default, plus \code{JML}, \code{JML_jeffreys}, and
\code{CML}). It also provides assignment connectivity checks, rater and person
fit diagnostics, \code{Fair(M)} scores, bias/DFF screening, \pkg{ggplot2}
Wright maps and reports, and Generalizability (\code{G-Study}) and Decision
(\code{D-Study}) planning.
}
\section{Where to start}{
Start with one row per rating. Specify the full allowed score range
even if a category happens to be absent. The default rating scale
model (RSM) shares category step offsets. Marginal maximum likelihood
(MML) integrates over a population of abilities. The default person
score is a posterior mean (EAP) that can shrink towards the population
mean. With the default signs, a larger ability predicts higher scores
and a larger rater location predicts stricter ratings.

\enumerate{
  \item \strong{Offline quick start}: run \code{vignette("mfrmr-get-started", package = "mfrmr")} for a short end-to-end guide from rating sheet to report.
  \item \strong{Check your data}: use \code{\link{describe_mfrm_data}} and \code{\link{check_mfrm_connectivity}} before fitting.
  \item Run \code{\link{mfrm_analysis}}. Inspect \code{glance(wf)}
  before reading estimates. Connection and convergence alone cannot
  establish that all comparisons are estimable. For an earlier JML
  specification see \code{\link{mfrmr_migration}}. Use \code{occasion}
  for changes over time and \code{testlet} for shared within-person effects.
}
\itemize{
  \item \code{\link{mfrmr_messages}} explains errors, warnings and withheld results.
  \item \code{\link{mfrmr_migration}} describes how to audit and reproduce earlier settings.
  \item \strong{Direct calibration}: \code{\link{fit_mfrm}} (\code{RSM}, \code{PCM}, \code{GPCM}; including \code{Facet = "Person"} benchmark anchors in ordinary MML or JML), \code{\link{fit_mfrm_testlet}} (\code{RSM}, \code{PCM}, \code{GPCM} within-person random blocks with profile-likelihood variance CIs), and \code{\link{fit_mfrm_drift}} (wave-indexed drift with optional facet and Wave-1 rater anchors).
  \item \strong{Design checks and contrasts}: \code{\link{check_mfrm_connectivity}}, \code{\link{check_mfrm_testlet_design}}, \code{\link{describe_mfrm_data}}, and \code{\link{mfrm_contrasts}}.
  \item \strong{Diagnostics, bias, and reporting}: \code{\link{diagnose_mfrm}} (including \code{lz}/\code{lz*} person fit), \code{\link{fair_average_table}}, \code{\link{classification_table}} (\code{RSM}, \code{PCM}, \code{GPCM}, and \code{mfrm_testlet}), \code{\link{estimate_bias}}, \code{\link{analyze_dff}}, \code{\link{format_mfrm_table}}, \code{\link{export_facets_tables}}, and \code{\link{render_mfrm_report}}.
  \item \strong{Linking and frozen scoring}: \code{\link{anchor_to_baseline}}, \code{\link{make_anchor_table}}, \code{\link{detect_anchor_drift}}, \code{\link{mfrm_calibration_bundle}}, and \code{\link{score_mfrm_bundle}} (WLE for \code{mfrm_fit}; EAP for \code{mfrm_testlet}).
  \item Compare latent group means on a fixed panel with
  \code{\link{mfrm_group_contrasts}}. Use \code{\link{analyze_dff}} to
  investigate whether facet locations differ by group.
  \item \strong{Generalizability planning}: \code{\link{mfrm_g_study}}, \code{\link{mfrm_d_study}}, \code{\link{compute_information}} and \code{\link{mfrm_plan_comparison}}.
  \item \strong{Advanced / simulation batch engines}: \code{\link{mfrm_batch_fit}} and \code{\link{mfrm_testlet_batch_fit}} (documented under \code{\link{fit_mfrm_testlet}}).
}
}
\examples{
ratings <- load_mfrmr_data("example_core")
wf <- mfrm_analysis(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "RSM", method = "MML", rating_min = 1, rating_max = 4
)
# Check whether the calibration is ready before reading the rater table.
glance(wf)[c("connected", "converged", "inference_status")]
# Compare locations in logits. Infit near one indicates residual
# variation near its model expectation. A flag calls for review.
tidy(wf, "raters")[c("term", "estimate", "std.error", "fit_basis", "infit_mnsq")]
# Keep these details with the original ratings for a methods section.
summary(wf)$methods_specification
}
