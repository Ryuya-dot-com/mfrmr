library(testthat)
library(mfrmr)

is_cran_check <- local({
  env <- Sys.getenv("NOT_CRAN")
  if (identical(env, "")) !interactive() else !isTRUE(as.logical(env))
})

# Live native numerics, S3 contracts, inference guards and one complete workflow.
# Broader regressions remain in this directory and run with NOT_CRAN=true.
cran_light_tests <- c(
  "engine-032",
  "gstudy-facet-roles",
  "facet-precision",
  "jml-panel-contrasts",
  "cml-panel-contrasts",
  "contrast-display",
  "change-design",
  "reference-agreement",
  "interval-decisions",
  "influence",
  "item-only",
  "residual-pca-reference",
  "testlet-audit",
  "testlet-comparison",
  "testlet-design",
  "facets-reporting",
  "fit-flags",
  "jml-rating-counts",
  "local-bias-endpoints",
  "person-anchors",
  "calibration-bundle",
  "planning-and-simulate",
  "numerical-contracts-033",
  "rating-design-display",
  "connectivity-graph",
  "connectivity-rank",
  "connectivity-links",
  "rating-row-trace",
  "input-design",
  "api-downstream",
  "refit-contracts",
  "batch-identity",
  "tidymfrm",
  "report-statistics",
  "mml-population-boundary",
  "cml-intervals",
  "calibration-release",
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
  "presentation",
  "public-polish",
  "feedback-usability-040",
  "048-audit-fixes",
  "0410-attr-exact",
  "0410-fixes",
  "0411-api-cleanup",
  "0412-gpcm-testlet-ops",
  "0414-improvements",
  "migration-032",
  "p1-contracts",
  "track-5-s3-polish",
  "track-a-decisions",
  "track-b-gtheory-reml",
  "track-c-local-readiness"
)

cran_light_filter <- paste0("(^|/)(test-)?(", paste(cran_light_tests, collapse = "|"), ")$")

if (is_cran_check) {
  local({
    withr::local_options(Ncpus = 1L)
    withr::local_envvar(c(
      TESTTHAT_PARALLEL = "false", TESTTHAT_CPUS = "1",
      OMP_NUM_THREADS = "1", OPENBLAS_NUM_THREADS = "1",
      MKL_NUM_THREADS = "1", VECLIB_MAXIMUM_THREADS = "1",
      BLIS_NUM_THREADS = "1"
    ))
    test_check("mfrmr", filter = cran_light_filter)
  })
} else {
  test_check("mfrmr")
}
