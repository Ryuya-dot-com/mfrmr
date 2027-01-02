# Run against an installed copy of the same package sources.
# Rscript scripts/run-regression.R SOURCE cran|integration|all|inventory OUTPUT
args <- commandArgs(TRUE)
if (length(args) != 3L || !args[2L] %in% c("cran", "integration", "all", "inventory"))
  stop("Usage: Rscript run-regression.R SOURCE cran|integration|all|inventory OUTPUT")
source_dir <- normalizePath(args[1L], winslash = "/", mustWork = TRUE)
tested <- Sys.getenv("MFRMR_TEST_LIBRARY")
if (nzchar(tested)) {
  stopifnot(identical(normalizePath(find.package("mfrmr")),
                      normalizePath(file.path(tested, "mfrmr"), mustWork = TRUE)))
}
inventory <- args[2L] == "inventory"
mode <- if (inventory) "cran" else args[2L]
dir.create(args[3L], recursive = TRUE, showWarnings = FALSE)
output <- normalizePath(args[3L], winslash = "/", mustWork = TRUE)
selection <- new.env(parent = baseenv())
for (expr in parse(file.path(source_dir, "tests", "testthat.R"))) {
  if (is.call(expr) && identical(expr[[1L]], as.name("<-")) &&
      as.character(expr[[2L]]) %in%
        c("cran_light_tests", "integration_tests"))
    eval(expr, selection)
}
# Both selections use the routine NOT_CRAN=false branches. Run the
# additional files in their own process against the checked installation.
routine <- selection$cran_light_tests
integration <- selection$integration_tests
combined <- c(routine, integration)
stopifnot(length(routine) > 0L, !anyDuplicated(combined),
          all(grepl("^[a-z0-9-]+$", combined)),
          all(file.exists(file.path(source_dir, "tests", "testthat", paste0("test-", combined, ".R")))))
if (mode == "integration" && !length(integration))
  stop("No integration cases are registered in these sources.")
selected <- switch(mode, cran = routine, integration = integration, all = NULL)
filter <- if (is.null(selected)) NULL else paste0("^(", paste(selected, collapse="|"), ")$")
Sys.setenv(NOT_CRAN = if (mode == "all") "true" else "false",
  TESTTHAT_PARALLEL = if (mode == "cran") "false" else "true",
  TESTTHAT_CPUS = if (mode == "cran") "1" else "2",
  OMP_NUM_THREADS = "1", OPENBLAS_NUM_THREADS = "1", MKL_NUM_THREADS = "1")
options(Ncpus = if (mode == "cran") 1L else 2L)
reporter <- "summary"
if (inventory) {
  # Count completed cases, including calls made through other functions.
  # Trace in a separate process so that timing runs remain uninstrumented.
  ns <- loadNamespace("mfrmr")
  exports <- sort(getNamespaceExports(ns))
  own <- exports[vapply(exports, exists, logical(1), mode = "function",
                        envir = ns, inherits = FALSE)]
  groups <- setNames(own, own)
  if (all(c("tidymfrm", "mfrm_analysis") %in% own) &&
      identical(ns$tidymfrm, ns$mfrm_analysis)) groups["tidymfrm"] <- "mfrm_analysis"
  calls <- new.env(parent = emptyenv())
  calls$current <- NULL
  calls$tests <- setNames(vector("list", length(unique(groups))), unique(groups))
  record_call <- function(name) {
    if (!is.null(calls$current))
      calls$tests[[name]] <- union(calls$tests[[name]], calls$current)
    invisible(NULL)
  }
  for (name in own) {
    tracer <- bquote(globalenv()$record_call(.(groups[[name]])))
    suppressMessages(trace(name, tracer = tracer, print = FALSE, where = ns))
  }
  tracker <- R6::R6Class("CaseTracker", inherit = testthat::Reporter, public = list(
    start_test = function(context, test) { calls$current <- test },
    end_test = function(context, test) { calls$current <- NULL }
  ))
  reporter <- testthat::MultiReporter$new(list(tracker$new(), testthat::SummaryReporter$new()))
}
started <- proc.time()[["elapsed"]]
result <- testthat::test_dir(file.path(source_dir, "tests", "testthat"),
  package = "mfrmr", load_package = "installed", filter = filter,
  reporter = reporter, stop_on_failure = FALSE)
elapsed <- proc.time()[["elapsed"]] - started
tab <- as.data.frame(result)
saveRDS(result, file.path(output, paste0(args[2L], "-results.rds")))
write.csv(tab[setdiff(names(tab), "result")],
  file.path(output, paste0(args[2L], "-results.csv")), row.names = FALSE)
counts <- colSums(tab[c("failed", "error", "skipped", "warning", "passed")])
print(counts)
cat("Mode:", args[2L], "\nTest files:", length(unique(tab$file)),
    "\nElapsed seconds:", elapsed, "\n")
writeLines(c(capture.output(print(counts)), paste("Elapsed seconds:", elapsed),
  capture.output(sessionInfo())), file.path(output, paste0(args[2L], "-session.txt")))
if (any(tab$failed > 0L | tab$error)) quit(status = 1L)

if (!is.null(selected) && !setequal(unique(tab$file), paste0("test-", selected, ".R")))
  stop("Registered files and files in the test result do not match.")
if (inventory) {
  if (anyDuplicated(tab$test)) stop("Case names must be unique for the call inventory.")
  completed <- tab$test[!tab$skipped & tab$passed > 0L]
  counts <- vapply(calls$tests, function(x) sum(completed %in% x), 0L)
  coverage <- data.frame(
    FunctionName = vapply(names(counts), function(x) paste(own[groups == x], collapse = " / "), ""),
    CompletedCases = counts, row.names = NULL
  )
  write.csv(coverage, file.path(output, "calls.csv"), row.names = FALSE)
  if (any(counts == 0L))
    stop("No completed routine case called: ", paste(names(counts)[counts == 0L], collapse = ", "))
  cat(length(counts), "export groups observed in completed routine cases.\n")
}
