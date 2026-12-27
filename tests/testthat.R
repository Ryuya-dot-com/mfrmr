library(testthat)
library(mfrmr)

is_cran_check <- local({
  env <- Sys.getenv("NOT_CRAN")
  if (identical(env, "")) !interactive() else !isTRUE(as.logical(env))
})

# Live native numerics, S3 contracts, inference guards and one complete workflow.
# Exhaustive historical regressions remain in this directory and run with NOT_CRAN=true.
cran_light_tests <- c(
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
