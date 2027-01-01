# Shared toy-fit fixtures for testthat.
#
# testthat sources every `helper-*.R` file in this directory before
# running tests, so anything defined here is visible to all
# `test-*.R` files. The goal is to keep test setup focused on what
# is actually being tested rather than re-typing the same
# `load_mfrmr_data() + fit_mfrm() + diagnose_mfrm()` chain.
#
# Each helper is deterministic and fast (the JML toy fit takes
# well under a second on example_core / example_bias). Caching
# fitted models avoids paying that cost more than once when
# multiple tests in the same session ask for the same fixture.

# Mirror the suite selection in tests/testthat.R, including interactive runs.
mfrmr_full_regression <- function() {
  flag <- Sys.getenv("NOT_CRAN")
  if (flag == "") interactive() else isTRUE(as.logical(flag))
}

# Internal fit cache. Diagnostics are computed from the supplied fit so
# changes to its estimates or readiness cannot reuse another fit's results.
.mfrmr_test_cache <- new.env(parent = emptyenv())

# Repository-only integration fixtures occasionally need the development
# namespace. Both `devtools::test()` and installed-package checks load it before
# helpers run. Reloading it here would create stale function/namespace pairs and
# make later mocked-binding tests order-dependent.
.mfrmr_test_ensure_source_namespace <- function(root) {
  if (!file.exists(file.path(root, "DESCRIPTION"))) {
    stop("The mfrmr source root is unavailable.", call. = FALSE)
  }
  if (!"mfrmr" %in% loadedNamespaces()) {
    stop("The mfrmr namespace must be loaded before repository tests run.",
         call. = FALSE)
  }
  invisible(asNamespace("mfrmr"))
}

.mfrmr_test_skip_unless_version <- function(version) {
  testthat::skip_if_not(
    identical(as.character(utils::packageVersion("mfrmr")), version),
    paste("Historical source-bound replay requires mfrmr", version)
  )
}

# Muffle only warnings that a test has explicitly classified as unrelated
# setup noise. Any warning that does not match one of `patterns` continues to
# propagate, so new package warnings cannot be hidden accidentally.
.mfrmr_muffle_expected_warnings <- function(expr, patterns) {
  patterns <- as.character(patterns)
  withCallingHandlers(
    expr,
    warning = function(w) {
      message <- conditionMessage(w)
      matched <- any(vapply(
        patterns,
        function(pattern) grepl(pattern, message, perl = TRUE),
        logical(1)
      ))
      if (matched) {
        invokeRestart("muffleWarning")
      }
    }
  )
}

.cache_key <- function(...) paste(vapply(list(...), function(x) {
  if (is.null(x)) "NULL" else paste(deparse(x), collapse = "|")
}, character(1)), collapse = ":")

#' Toy MFRM fit on `example_core` for tests
#'
#' Returns a deterministic JML fit suitable for smoke / contract
#' tests. The result is cached for repeated calls with the same
#' arguments.
make_toy_fit <- function(method = "JML",
                         maxit = 25,
                         model = "RSM",
                         attach_diagnostics = FALSE,
                         dataset = "example_core") {
  key <- .cache_key("fit", dataset, method, maxit, model, attach_diagnostics)
  if (exists(key, envir = .mfrmr_test_cache, inherits = FALSE)) {
    return(get(key, envir = .mfrmr_test_cache, inherits = FALSE))
  }
  toy <- load_mfrmr_data(dataset)
  fit <- suppressMessages(suppressWarnings(
    fit_mfrm(toy,
             person = "Person",
             facets = c("Rater", "Criterion"),
             score = "Score",
             method = method,
             model = model,
             maxit = maxit)
  ))
  assign(key, fit, envir = .mfrmr_test_cache)
  fit
}

#' Toy diagnostics bundle for the same `example_core` fit
make_toy_diagnostics <- function(fit = NULL,
                                 diagnostic_mode = "legacy",
                                 residual_pca = "none") {
  if (is.null(fit)) fit <- make_toy_fit()
  suppressMessages(suppressWarnings(
    diagnose_mfrm(fit,
                  residual_pca = residual_pca)
  ))
}

#' Loads the toy data + fit + diagnostics into the calling test_that
#' block under the conventional `.toy` / `.fit` / `.diag` names.
#'
#' Tests that follow the `.toy / .fit / .diag` convention can replace
#' an opening `local({ ... })` block with a single call to
#' `local_toy_fit()` inside `test_that()`.
local_toy_fit <- function(envir = parent.frame(),
                          method = "JML",
                          maxit = 25,
                          model = "RSM",
                          dataset = "example_core",
                          diagnostic_mode = "legacy") {
  envir$.toy <- load_mfrmr_data(dataset)
  envir$.fit <- make_toy_fit(method = method, maxit = maxit,
                              model = model, dataset = dataset)
  envir$.diag <- make_toy_diagnostics(envir$.fit,
                                       diagnostic_mode = diagnostic_mode)
  invisible(envir)
}


# Live, session-local calibrations for downstream tests. Fit modified inputs,
# fixed variances and independent numerical references at their call sites.
make_core_mml <- function() {
  if (is.null(.mfrmr_test_cache$core_mml)) {
    .mfrmr_test_cache$core_mml <- fit_mfrm(load_mfrmr_data("example_core"),
      "Person", c("Rater", "Criterion"), "Score", method = "MML")
  }
  .mfrmr_test_cache$core_mml
}

make_core_wle <- function() {
  if (is.null(.mfrmr_test_cache$core_wle)) {
    .mfrmr_test_cache$core_wle <- fit_mfrm(load_mfrmr_data("example_core"),
      "Person", c("Rater", "Criterion"), "Score", person_score = "WLE")
  }
  .mfrmr_test_cache$core_wle
}

# Only the display fixtures use this calibration. Refit if the data change.
make_endpoint_fit <- function(d, fs) {
  key <- if (all(d$Score[d$Rater == "R01"] == 4L)) "upper" else "lower"
  previous <- .mfrmr_test_cache[[key]]
  if (!identical(previous$data, d) || !identical(previous$facets, fs)) {
    fit <- suppressWarnings(fit_mfrm(d, "Person", fs, "Score", rating_min = 1, rating_max = 4))
    .mfrmr_test_cache[[key]] <- list(data = d, facets = fs, fit = fit)
  }
  .mfrmr_test_cache[[key]]$fit
}

make_unconverged_mml <- function() {
  if (is.null(.mfrmr_test_cache$unconverged_mml)) {
    .mfrmr_test_cache$unconverged_mml <- suppressWarnings(fit_mfrm(
      load_mfrmr_data("example_core"), "Person", c("Rater", "Criterion"), "Score",
      control = list(maxit = 1L)))
  }
  .mfrmr_test_cache$unconverged_mml
}

make_halo_mml <- function() {
  if (is.null(.mfrmr_test_cache$halo_mml)) {
    .mfrmr_test_cache$halo_mml <- fit_mfrm(load_mfrmr_data("example_core"),
      "Person", c("Rater", "Criterion"), "Score", rating_records = list(dependence = "halo"))
  }
  .mfrmr_test_cache$halo_mml
}

make_five_node_mml <- function(integration) {
  key <- paste0("five_node_", integration)
  if (is.null(.mfrmr_test_cache[[key]])) {
    .mfrmr_test_cache[[key]] <- fit_mfrm(load_mfrmr_data("example_core"),
      "Person", c("Rater", "Criterion"), "Score",
      control = list(mml_integration = integration, quad_points = 5L))
  }
  .mfrmr_test_cache[[key]]
}

make_unconverged_decisions <- function(method) {
  key <- paste0("unconverged_decisions_", method)
  if (is.null(.mfrmr_test_cache[[key]])) {
    .mfrmr_test_cache[[key]] <- suppressWarnings(mfrm_analysis(
      load_mfrmr_data("example_core"), "Person", c("Rater", "Criterion"), "Score",
      method = method, control = list(maxit = 1L), cut_scores = list(fair = 2.5)))
  }
  .mfrmr_test_cache[[key]]
}

make_rater_slopes <- function() {
  if (is.null(.mfrmr_test_cache$rater_slopes)) {
    .mfrmr_test_cache$rater_slopes <- fit_mfrm(load_mfrmr_data("example_core"),
      "Person", c("Rater", "Criterion"), "Score", model = "GMFRM",
      slope_facet = "Rater", step_facet = "Common", rating_min = 1, rating_max = 4)
  }
  .mfrmr_test_cache$rater_slopes
}

make_unidentified_slopes <- function() {
  if (is.null(.mfrmr_test_cache$unidentified_slopes)) {
    d <- load_mfrmr_data("example_core")
    d$Score[d$Rater == "R01" & d$Score == 1] <- 2
    .mfrmr_test_cache$unidentified_slopes <- suppressWarnings(fit_mfrm(
      d, "Person", c("Rater", "Criterion"), "Score", model = "GMFRM",
      step_facet = "Rater", slope_facet = "Rater", rating_min = 1, rating_max = 4))
  }
  .mfrmr_test_cache$unidentified_slopes
}

make_missing_top_step_workflow <- function() {
  if (is.null(.mfrmr_test_cache$missing_top_step)) {
    d <- load_mfrmr_data("example_core")
    d$Score[d$Rater == "R01" & d$Score == 4L] <- 3L
    .mfrmr_test_cache$missing_top_step <- suppressWarnings(mfrm_analysis(
      d, "Person", c("Rater", "Criterion"), "Score", method = "MML", model = "GMFRM",
      step_facet = "Rater", rating_min = 1, rating_max = 4, measure = list(slope_facet = "Rater")))
  }
  .mfrmr_test_cache$missing_top_step
}

make_core_analysis <- function() {
  if (is.null(.mfrmr_test_cache$core_analysis)) {
    .mfrmr_test_cache$core_analysis <- mfrm_analysis(load_mfrmr_data("example_core"),
      "Person", c("Rater", "Criterion"), "Score")
  }
  .mfrmr_test_cache$core_analysis
}

make_core_cut_analysis <- function() {
  if (is.null(.mfrmr_test_cache$core_cut_analysis)) {
    .mfrmr_test_cache$core_cut_analysis <- mfrm_analysis(load_mfrmr_data("example_core"),
      "Person", c("Rater", "Criterion"), "Score", cut_scores = list(fair = 2.5))
  }
  .mfrmr_test_cache$core_cut_analysis
}

shifted_dff_data <- function() {
  d <- load_mfrmr_data("example_core")
  d$Form <- LETTERS[1L + as.integer(sub("P", "", d$Person)) %% 3L]
  i <- d$Rater == "R01" & d$Form == "A"
  d$Score[i] <- pmin(4L, d$Score[i] + 1L)
  d
}

# Only the unsplit calibration is shared. Each group comparison fits its own splits.
make_shifted_dff_setup <- function() {
  if (is.null(.mfrmr_test_cache$shifted_dff)) {
    d <- shifted_dff_data()
    .mfrmr_test_cache$shifted_dff <- list(data = d,
      fit = fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score"))
  }
  .mfrmr_test_cache$shifted_dff
}

# Share the loaded code only. testServer creates a fresh session each time.
# Tests that instrument the server environment must build a separate app.
make_viewer_server <- function() {
  if (is.null(.mfrmr_test_cache$viewer_server)) {
    .mfrmr_test_cache$viewer_server <- mfrmr_viewer(run = FALSE)$serverFuncSource()
  }
  .mfrmr_test_cache$viewer_server
}

make_rater_testlet <- function(dataset) {
  key <- paste0("rater_testlet_", dataset)
  if (is.null(.mfrmr_test_cache[[key]])) {
    .mfrmr_test_cache[[key]] <- fit_mfrm_testlet(load_mfrmr_data(dataset),
      "Person", "Rater", c("Rater", "Criterion"), "Score", rating_min = 1, rating_max = 4)
  }
  .mfrmr_test_cache[[key]]
}

make_core_workflow <- function() {
  key <- "core_workflow_mml"
  if (!exists(key, envir = .mfrmr_test_cache, inherits = FALSE)) {
    value <- mfrm_analysis(load_mfrmr_data("example_core"), "Person",
      c("Rater", "Criterion"), "Score", dff_group = "Group", cut_scores = 2.5,
      compare_methods = "JML")
    assign(key, value, envir = .mfrmr_test_cache)
  }
  get(key, envir = .mfrmr_test_cache, inherits = FALSE)
}


# Downstream-contract tests use the shipped calibration, never a silent refit.
read_example_bundle <- function(name = "core-jml") {
  readRDS(system.file("examples", paste0(name, ".rds"), package = "mfrmr",
    mustWork = TRUE))
}
