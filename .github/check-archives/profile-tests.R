# Sample a separate serial run. Neither the official check nor its per-file
# replay is instrumented. Assign each sample to at most one stack category.
args <- commandArgs(TRUE)
path <- file.path(args[1], "scripts", "run-regression.R")
out <- args[3]
dir.create(out, recursive = TRUE, showWarnings = FALSE)
stopifnot(args[2] == "cran", file.exists(path))
program <- parse(path, keep.source = FALSE)
store <- new.env(parent = globalenv())
profile <- tempfile()
for (expr in program) {
  measure <- is.call(expr) && identical(expr[[1]], as.name("<-")) &&
    identical(expr[[2]], as.name("result"))
  if (measure) {
    store$reporter <- "check"
    Rprof(profile, interval = .01, gc.profiling = TRUE)
  }
  eval(expr, store)
  if (measure) Rprof(NULL)
}
stopifnot(file.exists(profile))
samples <- readLines(profile, warn = FALSE)[-1L]
samples <- samples[nzchar(samples)]
groups <- c(GC = "<GC>", LanguageSetup = "reset_gettext_cache",
            ExpectationLocation = "find_expectation_srcref",
            Comparison = "waldo_compare", TestReporting = "register_expectation",
            Testlet = "mfrm_cpp_hier_testlet_eval", Fit = "mfrm_cpp_fast_fit_spec",
            Batch = "mfrm_cpp_fast_batch", Prediction = "mfrm_cpp_row_predictions",
            Connectivity = "mfrm_cpp_fast_connectivity_spec",
            Preparation = ".mfrm_encode_dataset", Audit = ".mfrm_readiness",
            PostFit = ".mfrm_format_result", GStudy = "mfrm_g_study",
            DFF = "analyze_dff", Report = "render_mfrm_report", Plot = "plot.tidymfrm")
label <- rep("Other", length(samples))
for (key in rev(names(groups))) label[grepl(groups[key], samples, fixed = TRUE)] <- key
freq <- function(x, file) {
  tab <- data.frame(sort(table(x), decreasing = TRUE))
  names(tab) <- c("Group", "Samples")
  tab$Percent <- 100 * tab$Samples / sum(tab$Samples)
  write.csv(tab, file.path(out, file), row.names = FALSE)
}
freq(label, "stack.csv")
freq(sub('^"([^"]+)".*', "\\1", samples), "self.csv")
cat("Wall profile samples on Windows", length(samples), "\n")
