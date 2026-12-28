\name{make_anchor_table}
\alias{make_anchor_table}
\title{Extract Direct Calibration Anchor Tables from a Fitted Model}
\description{
Extract finite facet locations and optional person estimates from a
baseline \code{\link{fit_mfrm}} object in the \code{data.frame(Facet, Level, Anchor)}
format for a new calibration. Individual ability rows can be used in
ordinary RSM/PCM JML or MML calibrations.
}
\usage{
make_anchor_table(
  fit, facets = NULL, include_person = FALSE, digits = NULL,
  readiness_policy = c("error", "review"))
}
\arguments{
  \item{fit}{A fitted baseline model object returned by \code{\link{fit_mfrm}}.}
  \item{facets}{Optional character vector of distinct non-person facet names.
  The default selects all non-person facets. Use \code{character()} only
  with \code{include_person = TRUE}.}
  \item{include_person}{Logical; if \code{TRUE}, also exports finite person ability estimates in addition to the selected facets. Use \code{facets = character()} to export only abilities. The facet label is \code{"Person"}, or the measured ID column name if another facet already uses that label.}
  \item{digits}{Optional nonnegative integer rounding precision applied to \code{Anchor} values.}
  \item{readiness_policy}{\code{"error"} (default; rejects non-converged or non-inference-ready calibrations) or \code{"review"} (exports finite estimates for manual inspection).}
}
\value{
A tibble with columns \code{Facet}, \code{Level}, and \code{Anchor}.
The value comes from \code{Estimate}. Only finite values are exported.
}
\details{
Match by the pair \code{Facet} and \code{Level}. An unknown facet name
stops extraction, even if the other names are valid. Check the requested
levels against the output
before fixing values in another calibration. Record the source fit, scale
orientation and choice of stable levels. Keep full precision for transfer
and round a copy for display.

The table contains locations only. A later fit treats them as fixed and
does not propagate the baseline standard errors. Exporting EAPs with
unverified quadrature gives a warning. Refit with automatic integration
before using those values as benchmarks. After nonconvergence,
\code{readiness_policy = "review"} warns and exports optimizer endpoints
for inspection only. When the recorded selection or loss process
invalidates calibration inference, both policies withhold anchors.
Use \code{coef()} to inspect descriptive estimates. To reuse thresholds and
other scoring parameters, see \code{\link{mfrm_calibration_bundle}}.
}
\seealso{
\code{\link{anchor_to_baseline}}, \code{\link{detect_anchor_drift}}, \code{\link{fit_mfrm}}
}
\examples{
ratings <- load_mfrmr_data("example_core")
fit_base <- fit_mfrm(ratings, person = "Person", facets = c("Rater", "Criterion"),
                     score = "Score")

anchors <- make_anchor_table(fit_base, facets = "Criterion")
# Check that all four planned levels were exported exactly once.
stopifnot(nrow(anchors) == 4L, !anyDuplicated(anchors$Level),
          setequal(anchors$Level, as.character(ratings$Criterion)))
anchors
}
