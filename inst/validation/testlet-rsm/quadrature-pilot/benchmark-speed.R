# Replay the original ratings with the installed development kernel, from the repository root.
source("inst/validation/testlet-rsm/quadrature-pilot/simulate.R")
study <- "inst/validation/testlet-rsm/quadrature-pilot"
saved <- "validation-results/testlet-speed"
dir.create(saved, showWarnings = FALSE, recursive = TRUE)

max_gap <- function(a, b) {
  stopifnot(length(a) == length(b), identical(is.na(a), is.na(b)))
  if (all(is.na(a))) return(NA_real_)
  max(abs(a - b), na.rm = TRUE)
}

# The before timings include input preparation and all fit diagnostics. On
# replay, the original per-block kernel path supplies the same-grid reference.
cases <- data.frame(rep = c(1, 1, 2, 2, 1, 1), blocks = c(3, 30, 30, 30, 3, 3),
                    nodes = c(31, 121, 121, 181, 61, 121),
                    essay = c(FALSE, FALSE, FALSE, FALSE, TRUE, TRUE))
essay <- new.env()
sys.source("inst/validation/testlet-rsm/essay-study/simulate.R", envir = essay)
timings <- list()
for (i in seq_len(nrow(cases))) {
  x <- cases[i, ]
  seed <- 6910000L + x$rep
  d <- cohort(seed, x$blocks)$ratings
  args <- list(data = d, person = "person", score = "score", testlet = "block",
               facets = "criterion", score_levels = 0:1)
  stub <- sprintf("old-%d-%d-%d", x$rep, x$blocks, x$nodes)
  if (x$essay) {
    seed <- 6800001L
    args <- list(data = essay$cohort(seed, essay$variance["reference"], "A")$data,
                 person = "Person", score = "Score", testlet = "Essay",
                 facets = essay$facets, score_levels = 0:2)
    stub <- sprintf("old-essay-1-3-%d", x$nodes)
  }
  reference_file <- file.path(saved, paste0(stub, ".rds"))
  if (!file.exists(reference_file)) {
    elapsed <- system.time({
      input <- do.call(mfrm_testlet_data, args)
      input$.cpp_csr <- mfrm_testlet_csr(input, reuse_patterns = FALSE)
      f <- mfrm_testlet_fit(input, x$nodes, 300L, NULL, 16, refine = TRUE)
    })
    saveRDS(list(time = elapsed, fit = f), reference_file)
  }
  old <- readRDS(reference_file)
  base <- old$fit
  for (inner in unique(c(x$nodes, 31L))) {
    times <- numeric(3L)
    for (j in seq_along(times)) {
      times[j] <- system.time(f <- do.call(fit_testlet_rsm, c(args, list(quad_points = x$nodes,
        refine = TRUE, inner_quad_points = inner))))[["elapsed"]]
    }
    flags <- c("NumericalReady", "InformationPositive", "EstimatedVarianceBoundary",
               "EstimatedPersonVarianceBoundary", "Convergence")
    stopifnot(identical(f$checks[flags], base$checks[flags]))
    parameter_gap <- max_gap(f$parameters, base$parameters)
    se_gap <- max_gap(sqrt(diag(f$covariance)), sqrt(diag(base$covariance)))
    ll_gap <- abs(f$loglik - base$loglik)
    # Compare person scores after applying each calibration's step-centering convention.
    n_facet_coef <- sum(lengths(f$facets) - 1L)
    ix <- n_facet_coef + seq_len(length(args$score_levels) - 1L)
    eap_gap <- max_gap(f$moments[, 1] + f$population_mean, base$moments[, 1] - mean(base$parameters[ix]))
    sd_gap <- max_gap(f$moments[, 2], base$moments[, 2])
    stopifnot(ll_gap < 1e-7, max(c(parameter_gap, se_gap, eap_gap, sd_gap), na.rm = TRUE) < 1e-5)
    timings[[length(timings) + 1L]] <- data.frame(seed, blocks = x$blocks, outer = x$nodes,
      inner, before_s = old$time[["elapsed"]], after_s = median(times),
      after_min_s = min(times), after_max_s = max(times), ready = f$checks$NumericalReady,
      loglik_gap = ll_gap, parameter_gap, se_gap, eap_gap, sd_gap)
  }
}
write.csv(do.call(rbind, timings), file.path(study, "speed.csv"), row.names = FALSE)

# Compare the optimized fit with all original attempts, including previously withheld scores.
prior <- read.csv(file.path(study, "attempts.csv"))
persons <- read.csv(gzfile(file.path(study, "person-scores.csv.gz")))
replay <- lapply(seq_len(nrow(prior)), function(i) {
  a <- prior[i, ]
  b <- run_order(a$seed, a$blocks, a$nodes, cohort(a$seed, a$blocks), inner_order = 31L)
  p <- subset(persons, seed == a$seed & blocks == a$blocks & nodes == a$nodes)
  status <- c("converged", "usable", "local_zero", "person_zero")
  stopifnot(all(a[status] == b$trial[status]), identical(p$person, b$persons$person))
  data.frame(seed = a$seed, blocks = a$blocks, outer = a$nodes, inner = 31L, usable = a$usable,
    local_variance_gap = abs(a$local_variance - b$trial$local_variance),
    person_variance_gap = abs(a$person_variance - b$trial$person_variance),
    contrast_gap = abs(a$contrast - b$trial$contrast),
    contrast_se_gap = max_gap(a$contrast_se, b$trial$contrast_se),
    eap_gap = max_gap(p$eap, b$persons$eap), sd_gap = max_gap(p$conditional_sd, b$persons$conditional_sd))
})
replay <- do.call(rbind, replay)
stopifnot(nrow(replay) == 42L, max(as.matrix(replay[endsWith(names(replay), "_gap")]), na.rm = TRUE) < 1e-5)
write.csv(replay, file.path(study, "speed-replay.csv"), row.names = FALSE)
