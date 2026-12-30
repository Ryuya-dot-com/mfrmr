# Run separately after all checks, with a common set of native inputs on this runner.
args <- commandArgs(TRUE)
pair <- as.integer(args[1])
role <- args[2]
lib <- normalizePath(args[3], mustWork = TRUE)
archive <- normalizePath(args[4], mustWork = TRUE)
out <- normalizePath(args[5], mustWork = TRUE)
scratch <- normalizePath(args[6], mustWork = TRUE)
.libPaths(c(lib, .libPaths()))
library(mfrmr)
stopifnot(normalizePath(find.package("mfrmr")) == normalizePath(file.path(lib, "mfrmr")))
sha <- function(x) digest::digest(file = x, algo = "sha256", serialize = FALSE)
input <- file.path(scratch, "input.rds")
ns <- asNamespace("mfrmr")
if (role == "prepare") {
  set.seed(426)
  d <- load_mfrmr_data("example_core")
  sets <- list()
  for (model in c("RSM", "PCM", "GPCM")) {
    fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML",
                    model = model, step_facet = if (model != "RSM") "Criterion",
                    slope_facet = if (model == "GPCM") "Rater")
    ctrl <- fit$control
    ctrl$warm_init <- NULL
    ctrl$quad_points <- 31L
    for (adaptive in c(FALSE, TRUE)) {
      ctrl$adaptive_quad <- adaptive
      label <- paste(model, if (adaptive) "adaptive" else "fixed")
      sets[[label]] <- list(list(ds = fit$encoding, ctrl_r = ctrl))
    }
  }
  setwd(tempdir())
  rd <- "mfrmr/man/fit_mfrm_testlet.Rd"
  utils::untar(archive, files = rd, tar = "internal")
  tools::Rd2ex(rd, "testlet.R", commentDonttest = TRUE)
  records <- new.env()
  records$x <- list()
  records$fields <- names(formals(ns$mfrm_cpp_hier_testlet_eval))
  options(mfrmr.replay = records)
  trace("mfrm_cpp_hier_testlet_eval", where = ns, print = FALSE, tracer = quote({
    rec <- getOption("mfrmr.replay")
    rec$x[[length(rec$x) + 1L]] <- mget(rec$fields, inherits = FALSE)
  }))
  set.seed(426)
  invisible(eval(parse("testlet.R"), new.env()))
  sets$Testlet <- records$x
  stopifnot(length(records$x) > 0L)
  saveRDS(sets, input, compress = FALSE)
} else {
  stopifnot(role %in% c("baseline", "candidate"))
  sets <- readRDS(input)
  rows <- lapply(names(sets), function(label) {
    cases <- sets[[label]]
    f <- if (label == "Testlet") ns$mfrm_cpp_hier_testlet_eval else ns$mfrm_cpp_fast_fit_spec
    run <- function() lapply(cases, function(x) do.call(f, x))
    ref <- run()
    n <- if (label == "Testlet") 2L else if (grepl("fixed", label)) 65L else 6L
    gc()
    t <- proc.time()
    for (j in seq_len(n)) y <- run()
    dt <- proc.time() - t
    stopifnot(identical(y, ref, num.eq = FALSE, single.NA = FALSE))
    data.frame(Pair = pair, Role = role, Archive = sha(archive), Input = sha(input),
               Task = label, Cases = length(cases), Repeats = n, CPU = sum(dt[1:2]),
               Elapsed = dt[[3]], Result = digest::digest(y, algo = "sha256"))
  })
  tab <- do.call(rbind, rows)
  write.csv(tab, file.path(out, paste0(role, "-engines.csv")), row.names = FALSE)
  print(tab[c("Task", "Cases", "Repeats", "CPU", "Elapsed")])
}
