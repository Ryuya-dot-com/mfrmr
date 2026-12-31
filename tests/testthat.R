library(testthat)
library(mfrmr)

is_cran_check <- local({
  env <- Sys.getenv("NOT_CRAN")
  if (identical(env, "")) !interactive() else !isTRUE(as.logical(env))
})

# Live native numerics, S3 contracts, inference guards and one complete workflow.
# Exhaustive historical regressions remain in this directory and run with NOT_CRAN=true.
cran_light_tests <- c(
  "0427-input-integrity", "0427-cml-support", "0427-workflow",
  "0427-viewer-variables", "0427-command-line",
  "0426-viewer-readiness", "0426-viewer-audit", "0426-viewer-exercises", "0426-viewer-reproduction",
  "0426-viewer-bias", "0426-viewer-measurement", "0426-viewer-identification",
  "0426-viewer-descriptives", "0426-viewer", "0426-panel", "0426-origin", "0426-sparse-slopes",
  "0426-line-core", "0426-line-display", "0426-line-solvers", "0426-line-stats",
  "0426-gmfrm-interpretation", "0426-gmfrm-plots", "0426-gmfrm-fair",
  "0426-second-scoring", "0426-second-displays", "0426-second-field", "0426-second-inference",
  "0426-direction", "0426-agreement", "0426-inference-support",
  "0426-planning-input", "0426-batch-range",
  "0426-field-index", "0426-dff-reuse",
  "0426-batch-support", "0426-output-scope",
  "0426-classification", "0426-homogeneity", "0426-drift-identification",
  "0426-cut-context", "0426-drift-reading", "0426-testlet-decisions", "0426-plan-scope",
  "0426-drift-targets", "0426-rating-process", "0426-decimal",
  "engine-032",
  "gstudy-facet-roles",
  "jml-panel-contrasts",
  "cml-panel-contrasts",
  "contrast-display",
  "change-design",
  "reference-agreement",
  "interval-decisions",
  "influence",
  "item-only",
  "residual-pca-reference",
  "testlet-comparison",
  "testlet-design",
  "facets-reporting",
  "fit-flags",
  "jml-rating-counts",
  "local-bias-endpoints",
  "person-anchors",
  "calibration-bundle",
  "rating-design-display",
  "connectivity-graph",
  "0425-observation-process", "0425-dependencies", "0425-prediction", "0425-calibration",
  "0425-migration", "0425-legacy-wle", "0425-precision", "0425-selection", "0425-replay", "0425-detached",
  "0424-person-records", "0424-record-outputs",
  "0424-roster-holds", "0424-workflow-holds", "0424-selection-holds", "0424-dff-holds",
  "0424-person-reference", "0424-person-quadrature", "0424-testlet-person", "0424-ability-predictions",
  "0424-fair-outputs", "0424-wright-outputs", "0424-pathway-outputs", "0424-information",
  "0424-cut-stability", "0424-formula", "0424-bundle-readings", "0424-roles", "0424-assignment",
  "0424-refit", "0424-eligibility", "0424-continuity", "0424-bootstrap",
  "0424-settings", "0424-anchors", "0424-screens", "0424-units", "0424-tidy", "0424-gstudy",
  "0423-api",
  "0422-rubric", "0422-rubric-scoring", "0422-rubric-workflow", "0422-rubric-special",
  "0422-selection", "0422-boundary", "0422-partial",
  "0422-nesting", "0422-workflow-data", "0422-update", "0422-rediagnose",
  "0422-rating-codes", "0422-scoring-input", "0422-drift-input", "0422-testlet-input", "0422-g-input",
  "0421-decisions", "0421-sparse",
  "0420-double-scoring", "0420-reml",
  "0419-provenance", "0419-readiness", "0419-timing", "simulate-mfrm-ratings",
  "0418-migration", "0418-dff",
  "0417-common-links",
  "0417-dff-counts",
  "0417-pair-audit",
  "0417-time-support",
  "connectivity-rank",
  "connectivity-links",
  "input-design",
  "batch-identity",
  "tidymfrm",
  "mml-population-boundary",
  "cml-intervals",
  "gmfrm-mml-starts",
  "gmfrm-jml-information",
  "step-constraints",
  "step-formula",
  "group-assessment",
  "group-assignment",
  "pair-design",
  "classification",
  "markov-drift",
  "unified-contracts",
  "0410-attr-exact",
  "0414-improvements",
  "0414-decisions",
  "0415-group-contrasts",
  "0416-coefficient-views", "0416-targets",
  "0416-facet-bridge", "0416-plan-projection", "0416-reml-identification",
  "0416-identification", "0416-inference", "0416-provenance",
  "0416-person-display", "0416-qc-display", "0416-plot-layout",
  "track-5-s3-polish",
  "track-a-decisions",
  "track-b-gtheory-reml",
  "track-c-local-readiness"
)

cran_light_filter <- paste0("(^|/)(test-)?(", paste(cran_light_tests, collapse = "|"), ")$")

if (is_cran_check) {
  local({
    # Schedule independent files on at most two workers. A lower caller
    # limit wins. Each model fit and its numerical libraries stay serial.
    limits <- suppressWarnings(as.integer(c(2L, getOption("Ncpus"),
        Sys.getenv("TESTTHAT_CPUS"))))
    workers <- min(limits[is.finite(limits) & limits > 0L])
    if (tolower(Sys.getenv("TESTTHAT_PARALLEL")) == "false") workers <- 1L
    withr::local_options(Ncpus = workers)
    withr::local_envvar(c(
      TESTTHAT_PARALLEL = if (workers > 1L) "true" else "false",
      TESTTHAT_CPUS = as.character(workers),
      OMP_NUM_THREADS = "1", OPENBLAS_NUM_THREADS = "1",
      MKL_NUM_THREADS = "1", VECLIB_MAXIMUM_THREADS = "1",
      BLIS_NUM_THREADS = "1"
    ))
    test_check("mfrmr", filter = cran_light_filter)
  })
} else {
  test_check("mfrmr")
}
