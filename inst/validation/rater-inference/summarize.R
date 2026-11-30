# Rscript summarize.R {halo|bias} expected-replicates results-directory
args <- commandArgs(TRUE)
stopifnot(length(args) == 3L)
study <- match.arg(args[1L], c("halo", "bias"))
B <- as.integer(args[2L])
out <- args[3L]
x <- read.csv(file.path(out, paste0(study, "-runs.csv.gz")),
              colClasses = c(status = "character", error = "character", warning = "character"))
keys <- if (study == "halo") c("model", "panel", "halo_sd") else c("per_cell", "effect")
groups <- split(x, x[keys], drop = TRUE)
expected_conditions <- if (study == "halo") 12L else 6L
stopifnot(B >= 1L, nrow(x) == B * expected_conditions, length(groups) == expected_conditions,
          all(vapply(groups, function(g) identical(sort(g$replicate), seq_len(B)), logical(1))))
if (study == "halo") {
  stopifnot(setequal(x$model, c("RSM", "PCM")), setequal(x$panel, c("complete", "weak")),
            setequal(x$halo_sd, c(0, .4, .8)))
} else {
  stopifnot(setequal(x$per_cell, c(50L, 100L)), setequal(x$effect, c(0, .25, .5)))
}
save_table <- function(name, parts) {
  write.csv(do.call(rbind, parts), file.path(out, paste0(name, ".csv")), row.names = FALSE)
}

# A logical NA denotes an unavailable decision. A zero in a cell fraction is
# an observed complete family in which none of the 40 tests rejected.
rate_summary <- function(event, binary = TRUE) {
  usable <- event[is.finite(event)]
  n <- length(usable)
  p <- if (n) mean(usable) else NA_real_
  mcse <- lower <- upper <- NA_real_
  if (n && binary) {
    ci <- binom.test(sum(usable), n)$conf.int
    lower <- ci[1L]
    upper <- ci[2L]
    mcse <- sqrt(p * (1 - p) / n)
  } else if (n >= 2L) {
    mcse <- sd(usable) / sqrt(n)
    margin <- qt(.975, n - 1L) * mcse
    lower <- max(0, p - margin)
    upper <- min(1, p + margin)
  }
  data.frame(available = n, unavailable = length(event) - n,
             rate = p, mcse = mcse, mc_lower = lower, mc_upper = upper,
             event_per_attempt = sum(usable) / length(event))
}
counts <- function(g) {
  data.frame(g[1L, keys, drop = FALSE], attempts = nrow(g), converged = sum(g$converged),
             ready = sum(g$ready), errors = sum(nzchar(g$error)))
}

if (study == "halo") {
  truth <- .8
  z <- qnorm(.975)
  coverage <- lapply(groups, function(g) {
    do.call(rbind, lapply(c("model", "sandwich"), function(basis) {
      se <- g[[paste0(basis, "_se")]]
      difference <- g[[paste0(basis, "_endpoint_difference")]]
      ok <- g$ready & !nzchar(g$error) & is.finite(se) & se > 0 & is.finite(g$estimate)
      if (any(ok)) stopifnot(all(is.finite(difference[ok])), all(difference[ok] < 1e-8))
      event <- rep(NA, nrow(g))
      event[ok] <- abs(g$estimate[ok] - truth) <= z * se[ok]
      e <- g$estimate[ok] - truth
      data.frame(counts(g), basis, truth, covered = sum(event, na.rm = TRUE), rate_summary(event),
                 bias = mean(e), rmse = sqrt(mean(e^2)), empirical_sd = sd(e),
                 mean_se = mean(se[ok]), mean_width = 2 * z * mean(se[ok]))
    }))
  })
  save_table("halo-coverage", coverage)
} else {
  target_results <- lapply(groups, function(g) {
    ok <- g$ready & !nzchar(g$error) & is.finite(g$target_raw) & is.finite(g$bias_se)
    projection <- g$effect[1] * (1 - 1/8) * (1 - 1/5)
    data.frame(counts(g), target_available = sum(ok), projected_effect = projection,
               target_mean = mean(g$estimate[ok]), mean_minus_projection = mean(g$estimate[ok]) - projection,
               empirical_sd = sd(g$estimate[ok]), mean_se = mean(g$bias_se[ok]),
               complete_families = sum(g$available_cells == 40L & g$ready & !nzchar(g$error)))
  })
  save_table("bias-target", target_results)
  rates <- lapply(groups, function(g) {
    complete <- g$ready & !nzchar(g$error) & g$available_cells == 40L
    if (any(complete)) stopifnot(all(g$holm_difference[complete] < 1e-12))
    stopifnot(all(g$holm_flags <= g$raw_flags), all(g$raw_flags <= g$available_cells),
              all(g$available_cells <= 40L))
    do.call(rbind, lapply(c("raw", "holm"), function(adjustment) {
      p <- g[[paste0("target_", adjustment)]]
      available <- if (adjustment == "holm") complete else g$ready & !nzchar(g$error)
      target <- ifelse(available & is.finite(p), p < .05, NA)
      row <- function(metric, event, binary = TRUE)
        data.frame(counts(g), adjustment, metric, rate_summary(event, binary))
      target_row <- row("target_rejection", target)
      if (g$effect[1] != 0) return(target_row)
      flags <- g[[paste0(adjustment, "_flags")]]
      rbind(target_row, row("cell_false_positive", ifelse(complete, flags / 40, NA_real_), FALSE),
            row("familywise_error", ifelse(complete, flags > 0, NA)))
    }))
  })
  save_table("bias-rates", rates)
}
if (any(nzchar(x$error))) stop("Results contain runtime errors; inspect the recorded attempts.")
