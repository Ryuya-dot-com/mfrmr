\name{mfrmr-package}
\alias{mfrmr}
\alias{mfrmr-package}
\docType{package}
\title{Fast Estimation, Diagnostics, and Generalizability for Many-Facet Models}
\description{
Estimates Many-Facet Rasch Measurement models (\code{RSM}, \code{PCM}, and \code{GPCM}/\code{GMFRM}) including step constraints, declarative category support, explanatory facet covariates, and joint interactions via high-speed C++ Joint Maximum Likelihood (\code{JML}), Jeffreys-penalized JML with Block-Schur standard errors (\code{JML_jeffreys}), Gauss-Hermite and Laplace-adaptive Marginal Maximum Likelihood (\code{MML}, with \code{EAP}, Warm's \code{WLE}, latent regression, and sandwich covariances), Conditional Maximum Likelihood (\code{CML}), hierarchical random-testlet MML, and Markov rater drift models. Also provides graph connectivity and design-rank checks, \code{Fair(M)}, \code{Real SE}, \code{RajuSA-Welch} local/pairwise bias (\code{FACETS} Tables 7, 13, and 14), parallel split-element differential facet functioning (DFF), color-vision-safe \pkg{ggplot2} graphics, and Generalizability (\code{G-Study}) and Decision (\code{D-Study}) planning.
}
\section{Where to start}{
\itemize{
  \item \code{\link{mfrmr_messages}} explains errors, warnings and withheld results.
  \item \code{\link{mfrmr_migration}} describes how to audit and reproduce earlier settings.
  \item \strong{One-stop FACETS-aligned workflow}: \code{\link{mfrm_analysis}} with \code{model = "RSM", method = "JML"} (omit \code{method} for the package default \code{"MML"}).
  \item \strong{Direct calibration}: \code{\link{fit_mfrm}} (\code{RSM}, \code{PCM}, \code{GPCM}), \code{\link{fit_mfrm_testlet}} (within-person random blocks), and \code{\link{fit_mfrm_drift}} (wave-indexed drift).
  \item \strong{Design checks and contrasts}: \code{\link{check_mfrm_connectivity}}, \code{\link{check_mfrm_testlet_design}}, \code{\link{describe_mfrm_data}}, and \code{\link{mfrm_contrasts}}.
  \item \strong{Diagnostics, bias, and reporting}: \code{\link{diagnose_mfrm}}, \code{\link{fair_average_table}}, \code{\link{estimate_bias}}, \code{\link{analyze_dff}}, \code{\link{mfrmr_output_guide}}, and \code{\link{render_mfrm_report}}.
  \item \strong{Generalizability planning}: \code{\link{mfrm_g_study}}, \code{\link{mfrm_d_study}}, and \code{\link{compute_information}}.
}
}
\examples{
ratings <- load_mfrmr_data("example_core")
fit <- fit_mfrm(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "RSM",
  method = "JML"
)
summary(fit)$overview
}
