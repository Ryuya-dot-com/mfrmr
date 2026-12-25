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
\enumerate{
  \item \strong{Offline quick start}: run \code{vignette("mfrmr-get-started", package = "mfrmr")} for a short end-to-end guide from rating sheet to report.
  \item \strong{Check your data}: use \code{\link{describe_mfrm_data}} and \code{\link{check_mfrm_connectivity}} before fitting.
  \item \strong{Run one call}: call \code{\link{mfrm_analysis}} (defaults to \code{model = "RSM", method = "MML"}; add \code{method = "JML", control = list(facets_compat = TRUE)} for \code{FACETS} alignment, or \code{occasion} / \code{testlet} for companion drift and halo audits), then inspect \code{glance(wf)}, \code{tidy(wf, "raters")}, and \code{plot(wf, type = "wright")}.
}
\itemize{
  \item \code{\link{mfrmr_messages}} explains errors, warnings and withheld results.
  \item \code{\link{mfrmr_migration}} describes how to audit and reproduce earlier settings.
  \item \strong{Direct calibration}: \code{\link{fit_mfrm}} (\code{RSM}, \code{PCM}, \code{GPCM}; including \code{Facet = "Person"} benchmark anchors in ordinary MML or JML), \code{\link{fit_mfrm_testlet}} (\code{RSM}, \code{PCM}, \code{GPCM} within-person random blocks with profile-likelihood variance CIs), and \code{\link{fit_mfrm_drift}} (wave-indexed drift with optional facet and Wave-1 rater anchors).
  \item \strong{Design checks and contrasts}: \code{\link{check_mfrm_connectivity}}, \code{\link{check_mfrm_testlet_design}}, \code{\link{describe_mfrm_data}}, and \code{\link{mfrm_contrasts}}.
  \item \strong{Diagnostics, bias, and reporting}: \code{\link{diagnose_mfrm}} (including \code{lz}/\code{lz*} person fit), \code{\link{fair_average_table}}, \code{\link{classification_table}} (\code{RSM}, \code{PCM}, \code{GPCM}, and \code{mfrm_testlet}), \code{\link{estimate_bias}}, \code{\link{analyze_dff}}, \code{\link{format_mfrm_table}}, \code{\link{export_facets_tables}}, and \code{\link{render_mfrm_report}}.
  \item \strong{Linking and frozen scoring}: \code{\link{anchor_to_baseline}}, \code{\link{make_anchor_table}}, \code{\link{detect_anchor_drift}}, \code{\link{mfrm_calibration_bundle}}, and \code{\link{score_mfrm_bundle}} (WLE for \code{mfrm_fit}; EAP for \code{mfrm_testlet}).
  \item \strong{Generalizability planning}: \code{\link{mfrm_g_study}}, \code{\link{mfrm_d_study}}, and \code{\link{compute_information}}.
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
  model = "RSM"
)
glance(wf)[c("connected", "converged", "inference_status")]
tidy(wf, "raters")[c("term", "estimate", "std.error", "infit_mnsq")]
}
