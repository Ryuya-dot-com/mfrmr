# Run only after the full checks. Use each archive's own Rd examples and library.
args <- commandArgs(TRUE)
stopifnot(length(args) == 5L)
pair <- as.integer(args[1L])
role <- args[2L]
lib <- normalizePath(args[3L], mustWork = TRUE)
tarball <- normalizePath(args[4L], mustWork = TRUE)
out <- normalizePath(args[5L], mustWork = TRUE)
sha <- digest::digest(file = tarball, algo = "sha256", serialize = FALSE)
.libPaths(c(lib, .libPaths()))
library(mfrmr)
stopifnot(normalizePath(find.package("mfrmr")) == normalizePath(file.path(lib, "mfrmr")))
topics <- c("analyze_dff", "classification_table", "fit_mfrm_testlet", "mfrm_analysis",
            "diagnose_mfrm", "plot.tidymfrm", "render_mfrm_report")
root <- tempfile()
dir.create(root)
setwd(root)
files <- file.path("mfrmr", "man", paste0(topics, ".Rd"))
utils::untar(tarball, files = files, tar = "internal")
examples <- lapply(files, function(rd) {
  tools::Rd2ex(rd, "topic.R", commentDonttest = TRUE)
  parse("topic.R", keep.source = FALSE)
})
# Independent reference cost for file-system work inside the testing framework.
examples[[length(examples) + 1L]] <- expression(
  testthat::with_reporter(testthat::CheckReporter$new(), {
    testthat::test_that("exact scalar comparisons", {
      for (i in seq_len(100L)) testthat::expect_identical(i, as.integer(i))
    })
  }))
topics <- c(topics, "testthat_100")
targets <- c("mfrm_cpp_fast_fit_spec", "mfrm_cpp_fast_connectivity_spec",
             "mfrm_cpp_hier_testlet_eval", "mfrm_cpp_cut_probabilities",
             "mfrm_cpp_row_predictions", ".mfrm_compute_xi_layout",
             ".mfrm_format_result", ".mfrm_readiness", ".mfrm_local_readiness",
             ".tidymfrm_refresh")
counts <- setNames(integer(length(targets)), targets)
record_call <- function(name) {
  counts[name] <<- counts[name] + 1L
  invisible(NULL)
}
run <- function(i, mode) {
  wd <- tempfile()
  dir.create(wd)
  setwd(wd)
  on.exit({graphics.off(); setwd(root)})
  options(device = function(...) grDevices::pdf(NULL))
  set.seed(426)
  e <- new.env(parent = globalenv())
  counts[] <<- 0L
  mem <- mode == "heap" && isTRUE(capabilities("profmem"))
  nf <- tempfile()
  warnings <- 0L
  before <- gc(reset = TRUE)
  if (mem) Rprofmem(nf, threshold = 16384L)
  start <- proc.time()
  withCallingHandlers(eval(examples[[i]], e), warning = function(w) {
    warnings <<- warnings + 1L
    invokeRestart("muffleWarning")
  })
  elapsed <- proc.time() - start
  if (mem) Rprofmem(NULL)
  after <- gc()
  bytes <- n <- NA_real_
  if (mem) {
    lines <- readLines(nf, warn = FALSE)
    sizes <- as.numeric(sub(" .*", "", grep("^[0-9]+ ", lines, value = TRUE)))
    bytes <- sum(sizes)
    n <- length(sizes)
    unlink(nf)
  }
  data.frame(Pair = pair, Role = role, SHA256 = sha, Topic = topics[i], Mode = mode,
             Expressions = length(examples[[i]]), Warnings = warnings,
             User = elapsed[[1]], System = elapsed[[2]], Elapsed = elapsed[[3]],
             ExtraVCells = after["Vcells", "max used"] - before["Vcells", "used"], Allocations16k = n, Bytes16k = bytes,
             as.list(if (mode == "calls") counts else counts * NA_integer_), check.names = FALSE)
}
for (mode in c("time", "heap", "calls")) {
  if (mode == "calls") {
    ns <- asNamespace("mfrmr")
    for (nm in targets) {
      tracer <- bquote(globalenv()$record_call(.(nm)))
      suppressMessages(trace(nm, tracer = tracer, print = FALSE, where = ns))
    }
  }
  tab <- do.call(rbind, lapply(seq_along(topics), run, mode = mode))
  write.csv(tab, file.path(out, paste0(role, "-", mode, ".csv")), row.names = FALSE)
  print(tab[c("Topic", "Mode", "Elapsed", "Bytes16k", "mfrm_cpp_fast_fit_spec")])
}
# This peak belongs to the supplementary example process only. Collect it
# after all timed work, including both instrumented passes, has finished.
if (.Platform$OS.type == "windows") {
  command <- sprintf("(Get-Process -Id %d).PeakWorkingSet64", Sys.getpid())
  peak <- system2("powershell.exe", c("-NoProfile", "-NonInteractive", "-Command",
                                     shQuote(command)), stdout = TRUE)
  bytes <- as.numeric(trimws(peak))
  stopifnot(length(bytes) == 1L, is.finite(bytes), bytes > 0)
  write.csv(data.frame(Pair = pair, Role = role, Archive = sha,
                       PeakWorkingSetBytes = bytes),
            file.path(out, paste0(role, "-process.csv")), row.names = FALSE)
}
