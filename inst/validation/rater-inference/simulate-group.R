# Rscript simulate-group.R <installed-library> <number-of-seeds> <workers> <checkpoint-directory> [all|CML]
args <- commandArgs(TRUE)
stopifnot(length(args) %in% 4:5)
mode <- if (length(args) == 5L) match.arg(args[5L], c("all", "CML")) else "all"
methods <- if (mode == "CML") "CML" else c("CML", "MML_common", "MML_group")
.libPaths(c(normalizePath(args[1L], mustWork = TRUE), .libPaths()))
library(mfrmr)
n <- as.integer(args[2L])
workers <- as.integer(args[3L])
out <- args[4L]
stopifnot(n >= 1L, n <= 1000L, workers >= 1L, identical(.libPaths()[1L], dirname(find.package("mfrmr"))),
          as.character(packageVersion("mfrmr")) == "0.4.0", "formula" %in% names(formals(fit_mfrm)),
          .Platform$OS.type != "windows" || workers == 1L)
dir.create(out, recursive = TRUE, showWarnings = FALSE)
script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE))
pkg <- find.package("mfrmr")
signature <- unname(tools::md5sum(c(script, file.path(pkg, "R", "mfrmr.rdb"),
                                    list.files(file.path(pkg, "libs"), full.names = TRUE,
                                               recursive = TRUE, pattern = "[.](so|dll)$"))))
signature <- c(signature, mode)
receipt <- file.path(out, "identity.rds")
if (file.exists(receipt)) stopifnot(identical(readRDS(receipt), signature)) else saveRDS(signature, receipt)

d <- load_mfrmr_data("example_bias")
names(d)[names(d) == "Criterion"] <- "Task"
person <- match(d$Person, sort(unique(d$Person)))
rater <- match(d$Rater, paste0("R0", 1:4))
task <- match(d$Task, sort(unique(d$Task)))
B <- as.integer(d$Group == "B")
target <- rater == 1L & B == 1L
two <- head(sort(unique(person[target])), 2L)
panels <- list(`12` = rep(TRUE, nrow(d)), `2` = !target | person %in% two, `0` = !target)
stopifnot(length(unique(person)) == 48L, all(table(d$Rater, d$Group) == 48L),
          all(vapply(panels, sum, integer(1)) == c(384, 344, 336)))
eta_fixed <- -c(-.45, -.15, .15, .45)[rater] - c(-.6, -.2, .2, .6)[task]
step_cost <- cumsum(c(0, -1, 0, 1))

analyze <- function(dat, method, identified) {
  result <- list(identified = identified, full_converged = FALSE, full_ready = FALSE,
                 estimate = NA_real_, se = NA_real_, reduced_attempted = FALSE,
                 reduced_converged = FALSE, reduced_ready = FALSE,
                 full_ll = NA_real_, reduced_ll = NA_real_, lrt_p = NA_real_,
                 lrt_df = NA_real_, reason = "", warning = "")
  warnings <- character()
  common <- list(data = dat, person = "Person", score = "Score", rating_min = 1, rating_max = 4,
                 method = if (method == "CML") "CML" else "MML")
  if (method == "MML_group") {
    common$population_formula <- ~ Group
    common$person_data <- unique(dat[c("Person", "Group")])
  }
  stage <- "full"
  tryCatch(withCallingHandlers({
    full <- do.call(fit_mfrm, c(common, list(formula = ~ Rater + Task + Rater:Group)))
    result$full_ll <- full$loglik
    result$full_converged <- isTRUE(full$converged)
    result$full_ready <- isTRUE(full$readiness$ready)
    if (result$full_ready) {
      stage <- "contrast"
      cells <- coef(full, type = "interactions")
      result$estimate <- unname(cells["Rater:Group:R01:A"] - cells["Rater:Group:R01:B"])
      V <- vcov(full, facet = "Rater:Group")[c("R01:A", "R01:B"), c("R01:A", "R01:B")]
      result$se <- sqrt(drop(c(-1, 1) %*% V %*% c(-1, 1)))
      stopifnot(is.finite(result$estimate), is.finite(result$se), result$se > 0)
    } else {
      result$reason <- paste(full$readiness$reason_codes, collapse = "|")
    }
    if (identified && result$full_ready) {
      stage <- "reduced"
      result$reduced_attempted <- TRUE
      reduced <- do.call(fit_mfrm, c(common, list(facets = c("Rater", "Task", "Group"), dummy_facets = "Group")))
      result$reduced_converged <- isTRUE(reduced$converged)
      result$reduced_ready <- isTRUE(reduced$readiness$ready)
      result$reduced_ll <- reduced$loglik
      stage <- "LRT"
      cmp <- anova(reduced, full)
      if (is.null(cmp$lrt)) {
        result$reason <- paste(c(cmp$comparison_basis$lrt_status, reduced$readiness$reason_codes), collapse = "|")
      } else {
        stopifnot(nrow(cmp$lrt) == 1L, cmp$lrt$df == 3L, is.finite(cmp$lrt$pValue))
        result$lrt_df <- cmp$lrt$df
        result$lrt_p <- cmp$lrt$pValue
      }
    }
  }, warning = function(w) {
    warnings <<- unique(c(warnings, conditionMessage(w)))
    invokeRestart("muffleWarning")
  }), error = function(e) {
    result$reason <<- paste(stage, conditionMessage(e), sep = ": ")
  })
  result$warning <- paste(warnings, collapse = " | ")
  as.data.frame(result)
}

path <- function(i) file.path(out, sprintf("seed-%04d.rds", i))
run <- function(i) {
  seed <- 8100000L + i
  set.seed(seed)
  ability <- rnorm(48L)
  u <- runif(nrow(d))
  rows <- list()
  for (gap in c(0, .6)) for (effect in c(0, .5)) {
    contrast <- ifelse(rater == 1L, effect, -effect / 3)
    eta <- ability[person] + (B - .5) * gap + eta_fixed - (.5 - B) * contrast
    mass <- exp(sweep(outer(eta, 0:3), 2L, step_cost, "-"))
    draw <- u * rowSums(mass)
    d$Score <- 1L + (draw > mass[, 1L]) + (draw > rowSums(mass[, 1:2])) + (draw > rowSums(mass[, 1:3]))
    for (p in names(panels)) {
      dat <- d[panels[[p]], ]
      freq <- tabulate(dat$Score, 4L)
      for (method in methods) {
        row <- analyze(dat, method, p != "0" || method == "MML_common")
        rows[[length(rows) + 1L]] <- data.frame(seed, gap, effect, overlap = as.integer(p), method,
            ratings = nrow(dat), cat1 = freq[1], cat2 = freq[2], cat3 = freq[3], cat4 = freq[4], row)
      }
    }
  }
  tab <- do.call(rbind, rows)
  stopifnot(nrow(tab) == 12L * length(methods))
  tmp <- paste0(path(i), ".", Sys.getpid(), ".tmp")
  saveRDS(tab, tmp)
  stopifnot(file.rename(tmp, path(i)))
  i
}

todo <- which(!file.exists(path(seq_len(n))))
cat("Workers", workers, "PID", Sys.getpid(), "seeds pending", length(todo), "\n")
for (chunk in split(todo, ceiling(seq_along(todo) / (3L * workers)))) {
  completed <- parallel::mclapply(chunk, run, mc.cores = workers, mc.set.seed = FALSE)
  stopifnot(identical(unname(unlist(completed)), unname(chunk)))
  cat(format(Sys.time()), "completed through seed index", tail(chunk, 1L), "\n")
  flush.console()
}
