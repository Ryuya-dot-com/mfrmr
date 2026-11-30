# Paired reanalysis of the six saved calibration cohorts. Run from the repo root.
source("inst/validation/testlet-rsm/quadrature-pilot/simulate.R")
out <- "inst/validation/testlet-rsm/quadrature-pilot"
reference <- read.csv(file.path(out, "comparisons.csv"))
saved <- read.csv(gzfile(file.path(out, "person-scores.csv.gz")))
diagnostic <- read.csv(file.path(out, "recheck.csv"))

# The single targeted recheck saved summary diagnostics separately from person
# moments. Use its retained fit when available, otherwise replay only that fit.
rechecked_persons <- function(seed, blocks, d, ids) {
  at <- diagnostic[diagnostic$seed == seed & diagnostic$blocks == blocks, ]
  stopifnot(nrow(at) == 1L)
  path <- file.path("validation-results/testlet-speed",
                    sprintf("old-%d-%d-%d.rds", seed - 6910000L, blocks, at$nodes))
  if (file.exists(path)) {
    f <- readRDS(path)$fit
    stopifnot(f$checks$NumericalReady, f$checks$InformationPositive,
              !f$checks$EstimatedPersonVarianceBoundary, f$checks$Convergence == 0L,
              abs(f$parameters[3L] - at$local_variance) < 1e-7,
              abs(f$parameters[4L] - at$person_variance) < 1e-7,
              identical(ids, sort(unique(d$ratings$person))), nrow(f$moments) == length(ids))
    return(data.frame(person = ids, truth = d$ability, eap = f$moments[, 1L] - f$parameters[2L],
                      conditional_sd = f$moments[, 2L]))
  }
  x <- run_order(seed, blocks, at$nodes, d, inner_order = 31L)
  stopifnot(x$trial$usable, x$trial$converged, !x$trial$person_zero,
            abs(x$trial$local_variance - at$local_variance) < 1e-6,
            abs(x$trial$person_variance - at$person_variance) < 1e-6)
  x$persons
}

counts <- function(model, seed, blocks, truth, eap, sd, converged, ready) {
  stopifnot(length(eap) == length(truth), length(sd) == length(truth), all(is.finite(truth)))
  returned <- ready & is.finite(eap) & is.finite(sd) & sd > 0
  half_width <- qnorm(.975) * sd[returned]
  data.frame(seed, blocks, model, converged, ready, attempted = length(truth),
             returned = sum(returned), covered = sum(abs(eap[returned] - truth[returned]) <= half_width),
             mean_width = if (any(returned)) 2 * mean(half_width) else NA_real_)
}

results <- lapply(seq_len(nrow(reference)), function(i) {
  a <- reference[i, ]
  d <- cohort(a$seed, a$blocks)
  ids <- sort(unique(d$ratings$person))
  s <- saved[saved$seed == a$seed & saved$blocks == a$blocks & saved$nodes == a$reference_nodes, ]
  if (!a$reference_usable) s <- rechecked_persons(a$seed, a$blocks, d, ids)
  stopifnot(identical(s$person, ids), max(abs(d$ability - s$truth)) < 1e-12)
  # Occasion IDs denote distinct performances. The ordinary comparison
  # deliberately treats the marks as conditionally independent given ability.
  f <- mfrmr::fit_mfrm(d$ratings, "person", "criterion", "score", model = "RSM",
                       method = "MML", rating_min = 0L, rating_max = 1L,
                       repeated_ratings = "independent")
  stopifnot(identical(f$person$Person, ids))
  if (isTRUE(a$reference_local_var == 0) && f$readiness$ready) {
    stopifnot(max(abs(s$eap - f$person$EAP), abs(s$conditional_sd - f$person$PosteriorSD)) < 1e-5)
  }
  rbind(counts("ordinary", a$seed, a$blocks, s$truth, f$person$EAP, f$person$PosteriorSD,
               f$converged, f$readiness$ready),
        counts("testlet", a$seed, a$blocks, s$truth, s$eap, s$conditional_sd, TRUE, TRUE))
})
results <- do.call(rbind, results)
stopifnot(nrow(results) == 36L, all(results$covered <= results$returned),
          all(results$returned <= results$attempted), all(results$attempted == 40L),
          all(table(results$blocks, results$model) == 6L))
write.csv(results, file.path(out, "person-intervals.csv"), row.names = FALSE)

summary <- do.call(rbind, lapply(split(results, list(results$blocks, results$model)), function(x) {
  per_attempt <- x$covered / x$attempted
  data.frame(blocks = x$blocks[1], model = x$model[1], cohorts = nrow(x), converged = sum(x$converged),
             attempted = sum(x$attempted), returned = sum(x$returned), covered = sum(x$covered),
             coverage_returned = sum(x$covered) / sum(x$returned), coverage_all = mean(per_attempt),
             mcse_all = sd(per_attempt) / sqrt(nrow(x)),
             width = weighted.mean(x$mean_width, x$returned, na.rm = TRUE))
}))
print(summary, row.names = FALSE, digits = 4)
paired <- merge(subset(results, model == "ordinary"), subset(results, model == "testlet"),
                by = c("seed", "blocks"), suffixes = c("_ordinary", "_testlet"))
paired$gain <- with(paired, covered_testlet / attempted_testlet - covered_ordinary / attempted_ordinary)
print(t(vapply(split(paired$gain, paired$blocks), function(x)
  c(difference = mean(x), paired_mcse = sd(x) / sqrt(length(x))), numeric(2))))
