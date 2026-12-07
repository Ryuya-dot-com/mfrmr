# Run from the package root. Read completed simulation checkpoints or the published ledger.
out <- Sys.getenv("MFRMR_TESTLET_OUTPUT", "validation-results/hierarchical-testlet")
checkpoint <- file.path(out, Sys.getenv("MFRMR_T3_CHECKPOINTS", "checkpoints"))
files <- sort(list.files(checkpoint, pattern = "[.]rds$", full.names = TRUE))
dir.create(out, recursive = TRUE, showWarnings = FALSE)
if (length(files)) {
  runs <- do.call(rbind, lapply(files, readRDS))
} else {
  runs <- read.csv("inst/validation/testlet-rsm/hierarchical/runs.csv.gz",
                   na.strings = "NA", stringsAsFactors = FALSE)
}

# Every generated dataset must have its prescribed seed and all paired methods.
conds <- sort(unique(runs$cond_id))
stopifnot(length(conds) == 24L, nrow(runs) == 11200L,
          !anyDuplicated(runs[c("cond_id", "rep", "estimator")]))
for (i in seq_along(conds)) {
  g <- runs[runs$cond_id == conds[i], ]
  methods <- if (i <= 16L) c("additive_MML", "testlet_1stage") else
    c("additive_MML", "testlet_1stage_Task", "testlet_2stage_TaskRater")
  stopifnot(startsWith(conds[i], sprintf("C%02d_", i)),
            setequal(g$rep, seq_len(200L)), setequal(g$estimator, methods),
            all(table(g$rep, g$estimator) == 1L),
            all(g$seed == 74100000L + 10000L * i + g$rep),
            all(g$new_n_sched == if (i <= 16L) 120L else 90L),
            all(g$cal_n_sched == g$new_n_sched),
            all(g$ready | nzchar(g$reason_codes)))
}
if (length(files)) {
  con <- gzfile(file.path(out, "runs.csv.gz"), "wt")
  write.csv(runs, con, row.names = FALSE)
  close(con)
}

# Ratio of totals. Its Monte Carlo SE treats each independently simulated cohort as one cluster.
ratio_mcse <- function(hits, denom) {
  if (!sum(denom)) return(c(rate = NA_real_, mcse = NA_real_))
  rate <- sum(hits) / sum(denom)
  c(rate = rate, mcse = sd(hits - rate * denom) / (sqrt(length(hits)) * mean(denom)))
}
mean_or_na <- function(x) if (length(x) && any(is.finite(x))) mean(x[is.finite(x)]) else NA_real_
interval <- function(target, scheduled, provided, covered, width = NULL) {
  stopifnot(!anyNA(c(scheduled, provided, covered)), all(covered <= provided),
            all(provided <= scheduled), all(covered >= 0))
  conditional <- ratio_mcse(covered, provided)
  all_attempts <- ratio_mcse(covered, scheduled)
  data.frame(target, scheduled = sum(scheduled), provided = sum(provided), covered = sum(covered),
             coverage_given_provided = unname(conditional[1]), mcse_given_provided = unname(conditional[2]),
             coverage_all_scheduled = unname(all_attempts[1]), mcse_all_scheduled = unname(all_attempts[2]),
             mean_width = if (is.null(width) || !sum(provided)) NA_real_ else
               weighted.mean(width[provided > 0], provided[provided > 0]))
}
groups <- split(runs, list(runs$cond_id, runs$estimator), drop = TRUE)
intervals <- list()
diagnostics <- list()
variances <- list()
baseline <- subset(runs, estimator == "additive_MML")
for (g in groups) {
  key <- g[1, c("cond_id", "model", "design", "true_v1", "true_v2", "estimator")]
  one <- rep(1L, nrow(g))
  iv <- rbind(interval("rater_contrast_model", one, g$contrast_m_prov, g$contrast_m_cov, g$contrast_m_width),
              interval("rater_contrast_sandwich", one, g$contrast_s_prov, g$contrast_s_cov, g$contrast_s_width),
              interval("calibration_ability", g$cal_n_sched, g$cal_th_prov, g$cal_th_cov, g$cal_th_width),
              interval("new_ability", g$new_n_sched, g$new_th_prov, g$new_th_cov, g$new_th_width),
              interval("new_expected_score", g$new_n_sched, g$new_fr_prov, g$new_fr_cov, g$new_fr_width))
  for (component in c("vp", "v1", "v2")) {
    est <- g[[paste0(component, "_est")]]
    if (all(is.na(est))) next
    free <- any(!is.na(g[[paste0(component, "_m_prov")]]))
    variances[[length(variances) + 1L]] <- data.frame(
      key, component, free, attempts = nrow(g), estimates = sum(is.finite(est)),
      mean_estimate = mean_or_na(est), sd_estimate = sd(est, na.rm = TRUE),
      boundary = if (free) sum(g[[paste0(component, "_bound")]], na.rm = TRUE) else NA_integer_)
    if (free) {
      for (se in c("m", "s")) {
        pre <- paste(component, se, sep = "_")
        iv <- rbind(iv, interval(pre, one, g[[paste0(pre, "_prov")]], g[[paste0(pre, "_cov")]]))
      }
    }
  }
  intervals[[length(intervals) + 1L]] <- cbind(key[rep(1L, nrow(iv)), ], iv)
  base <- baseline[match(g$seed, baseline$seed), ]
  pair_gain <- g$mean_held_lp - base$mean_held_lp
  stopifnot(all(g$cond_id == base$cond_id), all(g$rep == base$rep))
  err <- g$contrast_est - .8
  diagnostics[[length(diagnostics) + 1L]] <- data.frame(
    key, attempts = nrow(g), converged = sum(g$converged), ready = sum(g$ready),
    median_fit_seconds = median(g$elapsed_sec, na.rm = TRUE),
    rater_estimates = sum(is.finite(err)), rater_bias = mean_or_na(err),
    rater_rmse = sqrt(mean_or_na(err^2)),
    median_model_width = median(g$contrast_m_width, na.rm = TRUE),
    median_sandwich_width = median(g$contrast_s_width, na.rm = TRUE),
    calibration_ability_rmse = sqrt(weighted.mean(g$cal_th_rmse[g$cal_th_prov > 0]^2, g$cal_th_prov[g$cal_th_prov > 0])),
    new_ability_rmse = sqrt(weighted.mean(g$new_th_rmse[g$new_th_prov > 0]^2, g$new_th_prov[g$new_th_prov > 0])),
    new_expected_score_rmse = sqrt(weighted.mean(g$new_fr_rmse[g$new_fr_prov > 0]^2, g$new_fr_prov[g$new_fr_prov > 0])),
    heldout_pairs = sum(is.finite(pair_gain)), heldout_gain = mean_or_na(pair_gain),
    heldout_gain_mcse = sd(pair_gain, na.rm = TRUE) / sqrt(sum(is.finite(pair_gain))),
    aic_pairs = sum(is.finite(g$aic - base$aic)), aic_favors_estimator = sum(g$aic < base$aic - 1e-8, na.rm = TRUE),
    bic_pairs = sum(is.finite(g$bic - base$bic)), bic_favors_estimator = sum(g$bic < base$bic - 1e-8, na.rm = TRUE))
}
save_summary <- function(x, filename) {
  x <- do.call(rbind, x)
  write.csv(x[order(x$cond_id, x$estimator), ], file.path(out, filename), row.names = FALSE)
}
save_summary(intervals, "intervals.csv")
save_summary(variances, "variances.csv")
save_summary(diagnostics, "performance.csv")
reason <- ifelse(runs$ready, "ready", runs$reason_codes)
counts <- aggregate(list(count = rep(1L, nrow(runs))),
                    list(cond_id = runs$cond_id, estimator = runs$estimator, reason = reason), sum)
write.csv(counts, file.path(out, "readiness.csv"), row.names = FALSE)
cat(length(unique(runs$seed)), "paired datasets,", nrow(runs), "fits verified. Results in", out, "\n")
