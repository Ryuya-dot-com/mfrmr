\name{make_anchor_table}
\alias{make_anchor_table}
\title{Choose Baseline Locations to Fix in Another Calibration}
\description{
Pass a baseline fit and the facet names you intend to hold fixed.
Match the returned \code{Facet} and \code{Level} to the new rating
plan before supplying the \code{Anchor} values in logits to
\code{\link{fit_mfrm}}. To score against the complete saved calibration,
use \code{\link{mfrm_calibration_bundle}} instead.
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

The table contains locations only. Matching labels and a lack of relative
drift flags cannot establish stability. A shift common to all anchors
survives neither mean nor median alignment. Use independent evidence of
stability before linking. A later fit treats the anchors as fixed and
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
# The second calibration fixes these criteria at the exported locations.
# Reuse the same sheet here to check the transfer, not to estimate drift.
linked <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                   anchors = anchors, rating_min = 1, rating_max = 4)
fixed <- subset(linked$facets, Facet == "Criterion")
stopifnot(all(abs(fixed$Estimate - anchors$Anchor[match(fixed$Level, anchors$Level)]) < 1e-10))
}
