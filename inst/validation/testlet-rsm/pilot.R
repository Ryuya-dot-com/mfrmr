# From the repository root, with the current development build installed.
source("inst/validation/testlet-rsm/fit.R")
source("inst/validation/rater-inference/rating-generators.R")
out <- "inst/validation/testlet-rsm"
facets <- c("Rater", "Criterion")
baseline <- read.csv("inst/validation/rater-inference/halo-runs.csv.gz")
jobs <- subset(baseline, model == "RSM" & halo_sd %in% c(0, .8) & replicate <= 12L)
stopifnot(nrow(jobs) == 48L, !anyDuplicated(jobs[c("panel", "halo_sd", "seed")]),
          all(jobs$ready), all(jobs$seed == 4200000L + jobs$replicate))

run <- function(job, orders = c(31L, 61L), refine = FALSE) {
  ratings <- halo_ratings("RSM", job$panel, job$halo_sd, job$seed)
  row <- data.frame(panel = job$panel, sd = job$halo_sd, seed = job$seed,
                    ordinary = job$estimate, ordinary_se = job$model_se,
                    quad = NA_integer_, converged = FALSE, ready = FALSE,
                    information = FALSE, local_boundary = NA, person_boundary = NA,
                    estimate = NA_real_, se = NA_real_, local_var = NA_real_,
                    person_var = NA_real_, pop_mean = NA_real_, grid_disagrees = NA, review = "")
  for (order in orders) {
    row$quad <- order
    fit <- tryCatch(fit_testlet_rsm(ratings, "Person", "Score", "Rater", facets, 0:2,
                                    quad_points = order, refine = refine), error = identity)
    if (inherits(fit, "error")) {
      row$review <- conditionMessage(fit)
      break
    }
    checks <- fit$checks
    row$grid_disagrees <- checks$LogLikDifference >= 1e-6 ||
      checks$GradientDifference >= 1e-5 || checks$MomentDifference >= 1e-6
    row$converged <- checks$Convergence == 0L
    row$ready <- checks$NumericalReady
    row$information <- checks$InformationPositive
    row$local_boundary <- checks$EstimatedVarianceBoundary
    row$person_boundary <- checks$EstimatedPersonVarianceBoundary
    row$estimate <- unname(diff(fit$facets$Rater[c("R1", "R2")]))
    row$local_var <- fit$testlet_variance
    row$person_var <- fit$person_variance
    row$pop_mean <- fit$population_mean
    if (row$ready && row$information) {
      # With a two-level orthonormal sum contrast, Var(R2 - R1) = 2 Var(beta).
      if (!row$local_boundary && !row$person_boundary) row$se <- sqrt(2 * fit$covariance[1, 1])
      row$review <- if (!is.finite(row$se)) "estimated_variance_boundary" else ""
      break
    }
    row$review <- paste("gradient", signif(checks$MaxProjectedGradient, 4),
                        "grid_gradient_diff", signif(checks$GradientDifference, 4),
                        "positive_information", row$information)
  }
  row
}

summarize <- function(d) {
  ok <- d$ready & d$information
  a <- d[ok, ]
  available <- is.finite(d$se)
  covered <- available & abs(d$estimate - .8) <= qnorm(.975) * d$se
  among <- if (any(available)) binom.test(sum(covered), sum(available))$conf.int else c(NA, NA)
  overall <- binom.test(sum(covered), nrow(d))$conf.int
  change <- a$estimate - a$ordinary
  data.frame(panel = d$panel[1], local_var_true = d$sd[1]^2, attempts = nrow(d),
             converged = sum(d$converged), ready = sum(ok), local_zero = sum(a$local_boundary),
             ordinary = mean(a$ordinary), testlet = mean(a$estimate),
             change = mean(change), change_mcse = sd(change)/sqrt(length(change)),
             ordinary_rmse = sqrt(mean((a$ordinary - .8)^2)),
             testlet_rmse = sqrt(mean((a$estimate - .8)^2)),
             local_var = mean(a$local_var), local_var_rmse = sqrt(mean((a$local_var - d$sd[1]^2)^2)),
             person_var = mean(a$person_var), intervals = sum(available), covered = sum(covered),
             covered_if_available = if (any(available)) sum(covered)/sum(available) else NA_real_,
             available_mc_low = among[1], available_mc_high = among[2],
             covered_per_attempt = sum(covered)/nrow(d),
             per_attempt_mc_low = overall[1], per_attempt_mc_high = overall[2],
             mean_width = if (any(available)) 2*qnorm(.975)*mean(d$se[available]) else NA_real_)
}
write_summary <- function(results, path) {
  tab <- do.call(rbind, lapply(split(results, list(results$panel, results$sd)), summarize))
  write.csv(tab, path, row.names = FALSE)
  print(tab, row.names = FALSE, digits = 4)
}

if (sys.nframe() == 0L) {
  mode <- match.arg(commandArgs(TRUE)[1L], c("primary", "recheck"))
  if (mode == "primary") {
    results <- do.call(rbind, lapply(seq_len(nrow(jobs)), function(i) run(jobs[i, ])))
    write.csv(results, file.path(out, "attempts.csv"), row.names = FALSE)
    write_summary(results, file.path(out, "primary-summary.csv"))
  } else {
    results <- read.csv(file.path(out, "attempts.csv"))
    stopifnot("grid_disagrees" %in% names(results), identical(as.integer(results$seed), jobs$seed),
              identical(results$panel, jobs$panel), identical(results$sd, jobs$halo_sd))
    failed <- which(!results$ready | !results$information)
    if (length(failed)) {
      rechecks <- do.call(rbind, lapply(failed, function(i) {
        grid <- isTRUE(results$grid_disagrees[i])
        run(jobs[i, ], orders = if (grid) 121L else 61L, refine = !grid)
      }))
      stopifnot(identical(names(results), names(rechecks)))
      write.csv(rechecks, file.path(out, "rechecks.csv"), row.names = FALSE)
      results[failed, ] <- rechecks
    }
    write_summary(results, file.path(out, "summary.csv"))
  }
}
