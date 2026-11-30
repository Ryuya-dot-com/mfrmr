# Rscript simulate.R {halo|bias} replicates workers output-directory
library(mfrmr)
args <- commandArgs(TRUE)
stopifnot(length(args) == 4L)
study <- match.arg(args[1L], c("halo", "bias"))
count <- as.integer(args[2L])
workers <- as.integer(args[3L])
stopifnot(count >= 1L, count < 100000L, workers >= 1L,
          .Platform$OS.type != "windows" || workers == 1L)
out <- args[4L]
dir.create(out, recursive = TRUE, showWarnings = FALSE)
z <- qnorm(.975)
facets <- c("Rater", "Criterion")

script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE))
source(file.path(dirname(normalizePath(script)), "rating-generators.R"))

halo_result <- function(fit, result) {
  pars <- coef(fit, type = "facets")
  result$estimate <- unname(pars["Rater:R2"] - pars["Rater:R1"])
  if (result$ready) {
    for (basis in c("model", "sandwich")) {
      V <- vcov(fit, facet = "Rater", se_type = basis)[c("R1","R2"), c("R1","R2")]
      se <- sqrt(drop(crossprod(c(-1, 1), V %*% c(-1, 1))))
      result[[paste0(basis, "_se")]] <- se
      limits <- confint(fit, component = "facets", se_type = basis)["Rater:R2", ]
      result[[paste0(basis, "_endpoint_difference")]] <-
        max(abs(result$estimate + c(-1,1) * z * se - 2 * limits))
    }
  }
  result
}

bias_result <- function(fit, result) {
  tab <- estimate_bias(fit, "Rater", "Criterion")$table
  target <- which(tab$LevelA == "R4" & tab$LevelB == "C3")
  stopifnot(nrow(tab) == 40L, !anyDuplicated(tab[c("LevelA","LevelB")]),
            all(tab$ObsCount == result$per_cell), length(target) == 1L)
  result$estimate <- tab$BiasSize[target]
  result$bias_se <- tab$BiasSE[target]
  result$target_raw <- tab$pValue[target]
  result$target_holm <- tab$pAdj[target]
  available <- is.finite(tab$pValue) & is.finite(tab$pAdj)
  result$available_cells <- sum(available)
  result$raw_flags <- sum(tab$pValue[available] < .05)
  result$holm_flags <- sum(tab$pAdj[available] < .05)
  if (all(available)) {
    result$holm_difference <- max(abs(tab$pAdj - p.adjust(tab$pValue, "holm")))
  }
  result$unavailable_reasons <- paste(unique(tab$InferenceReason[!available]), collapse = " | ")
  result
}

# Trace the first dataset of each condition through the user's reporting APIs.
check_workflow <- function(d, fit, result) {
  wf <- step_mfrm_diagnose(mfrm_workflow(d, "Person", facets, "Score", fit = fit))
  if (study == "halo") {
    for (basis in c("model", "sandwich")) {
      limits <- confint(fit, component = "facets", se_type = basis)["Rater:R2", ]
      raters <- tidy(wf, "raters", se_type = basis)
      r2 <- raters[raters$term == "R2", ]
      stopifnot(nrow(r2) == 1L, max(abs(c(r2$conf.low, r2$conf.high) - limits)) < 1e-8)
      report <- render_mfrm_report(wf, se_type = basis, digits = 7L, include_rater_cards = FALSE)
      stopifnot(all(vapply(sprintf("%.7f", limits), grepl, logical(1), x = report, fixed = TRUE)))
    }
  } else {
    cells <- wf$diagnostics$bias$table
    target <- subset(cells, LevelA == "R4" & LevelB == "C3")
    stopifnot(nrow(target) == 1L, identical(target$pValue, result$target_raw),
              identical(target$pAdj, result$target_holm))
  }
}

conditions <- if (study == "halo") {
  expand.grid(model = c("RSM", "PCM"), panel = c("complete", "weak"),
              halo_sd = c(0, .4, .8), stringsAsFactors = FALSE)
} else {
  expand.grid(per_cell = c(50L, 100L), effect = c(0, .25, .5))
}

one <- function(rep_id) {
  do.call(rbind, lapply(seq_len(nrow(conditions)), function(j) {
    result <- conditions[j, , drop = FALSE]
    result$replicate <- rep_id
    result$converged <- result$ready <- FALSE
    result$status <- "fit_error"
    result$estimate <- NA_real_
    if (study == "halo") {
      result$seed <- 4200000L + rep_id
      d <- halo_ratings(result$model, result$panel, result$halo_sd, result$seed)
      model <- result$model
      result$model_se <- result$sandwich_se <- NA_real_
      result$model_endpoint_difference <- result$sandwich_endpoint_difference <- NA_real_
    } else {
      result$seed <- 4300000L + as.integer(result$per_cell == 100L) * 100000L + rep_id
      d <- bias_ratings(result$per_cell, result$effect, result$seed)
      model <- "RSM"
      result$bias_se <- result$target_raw <- result$target_holm <- NA_real_
      result$available_cells <- result$raw_flags <- result$holm_flags <- 0L
      result$holm_difference <- NA_real_
      result$unavailable_reasons <- ""
    }
    warnings <- character()
    result$error <- ""
    tryCatch(withCallingHandlers({
      fit <- fit_mfrm(d, "Person", facets, "Score", model = model,
                      step_facet = if (model == "PCM") "Criterion",
                      rating_min = 0L, rating_max = if (study == "halo") 2L else 4L)
      result$converged <- isTRUE(fit$converged)
      result$ready <- isTRUE(fit$readiness$ready)
      result$status <- paste(c(fit$readiness$status, fit$readiness$reason_codes), collapse = " ")
      result <- if (study == "halo") halo_result(fit, result) else bias_result(fit, result)
      if (rep_id == 1L && result$ready) check_workflow(d, fit, result)
    }, warning = function(w) {
      warnings <<- unique(c(warnings, conditionMessage(w)))
      invokeRestart("muffleWarning")
    }), error = function(e) result$error <<- conditionMessage(e))
    result$warning <- paste(warnings, collapse = " | ")
    result
  }))
}

runs <- if (workers == 1L) lapply(seq_len(count), one) else
  parallel::mclapply(seq_len(count), one, mc.cores = workers, mc.set.seed = FALSE)
stopifnot(all(vapply(runs, is.data.frame, logical(1))))
runs <- do.call(rbind, runs)
stopifnot(nrow(runs) == count * nrow(conditions))
file <- gzfile(file.path(out, paste0(study, "-runs.csv.gz")), "wt")
tryCatch(write.csv(runs, file, row.names = FALSE), finally = close(file))
writeLines(c(paste("Study", study, "replicates", count, "workers", workers),
             trimws(capture.output(sessionInfo()), which = "right")),
           file.path(out, paste0(study, "-session.txt")))
cat(study, nrow(runs), "attempts;", sum(runs$ready), "ready;", sum(nzchar(runs$error)), "errors\n")
