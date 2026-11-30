source("inst/validation/testlet-rsm/essay-study/simulate.R")

read_primary <- function() {
  key <- expand.grid(rep = 1:100, condition = names(variance), stringsAsFactors = FALSE)
  rows <- lapply(seq_len(nrow(key)), function(i) {
    k <- key[i, ]
    path <- file.path(cache_dir, sprintf("%s-%03d.rds", k$condition, k$rep))
    d <- readRDS(path)
    stopifnot(nrow(d) == 2L, identical(d$model, c("ordinary", "testlet")),
              all(d$seed == 6800000L + k$rep), all(d$condition == k$condition))
    d
  })
  do.call(rbind, rows)
}

# Retry only missing estimates without changing the acceptance criteria.
recheck <- function(row) {
  train <- cohort(row$seed, row$local_true, "A")$data
  test <- cohort(row$test_seed, row$local_true, "B")
  design <- prediction_design(train, test)
  analyze(train, design$all, design$past, test$theta, row$model, row$seed,
          row$condition, fit_orders = c(61L, 121L), refine = FALSE)
}

summary_row <- function(d) {
  a <- subset(d, model == "ordinary")
  b <- subset(d, model == "testlet")
  stopifnot(identical(a$seed, b$seed), all(a$test_seed == b$test_seed))
  fits <- a$ready & b$ready
  pred <- a$pred_ok & b$pred_ok
  dif <- b$log_score[pred] - a$log_score[pred]
  n <- length(dif)
  k <- b$k[fits] - a$k[fits]
  ll <- b$ll[fits] - a$ll[fits]
  stopifnot(all(k == 1L), all(ll > -1e-5), n > 1)
  delta_aic <- 2*k - 2*ll
  delta_bic <- log(67)*k - 2*ll
  se <- sd(dif)/sqrt(n)
  half <- qt(.975, n-1L)*se
  rmse <- function(x) sqrt(mean(x^2))
  aci <- binom.test(sum(delta_aic < 0), length(delta_aic))$conf.int
  bci <- binom.test(sum(delta_bic < 0), length(delta_bic))$conf.int
  data.frame(condition = d$condition[1], variance = d$local_true[1],
     attempts = nrow(a), ordinary_converged = sum(a$converged), testlet_converged = sum(b$converged),
     ordinary_ready = sum(a$ready), testlet_ready = sum(b$ready), fit_pairs = sum(fits), pred_pairs = n,
     log_gain = mean(dif), mcse = se, mc_low = mean(dif)-half, mc_high = mean(dif)+half,
     geom_ratio = exp(mean(dif)), testlet_predictive_wins = sum(dif > 1e-8),
     predictive_ties = sum(abs(dif) <= 1e-8),
     mean_delta_aic = mean(delta_aic), testlet_aic_wins = sum(delta_aic < 0),
     aic_mc_low = aci[1], aic_mc_high = aci[2],
     mean_delta_bic = mean(delta_bic), testlet_bic_wins = sum(delta_bic < 0),
     bic_mc_low = bci[1], bic_mc_high = bci[2],
     zero_local = sum(b$local_hat[b$ready] == 0), mean_local = mean(b$local_hat[b$ready]),
     mean_local_mcse = sd(b$local_hat[b$ready])/sqrt(sum(b$ready)),
     local_rmse = rmse(b$local_hat[b$ready]-b$local_true[b$ready]),
     ordinary_rater_mean = mean(a$rater_diff[fits]), testlet_rater_mean = mean(b$rater_diff[fits]),
     ordinary_rater_rmse = rmse(a$rater_diff[fits]-.8), testlet_rater_rmse = rmse(b$rater_diff[fits]-.8),
     ordinary_eap_rmse = sqrt(mean(a$mse[pred])), testlet_eap_rmse = sqrt(mean(b$mse[pred])),
     ordinary_sd = mean(a$mean_sd[pred]), testlet_sd = mean(b$mean_sd[pred]))
}

if (sys.nframe() == 0L) {
  primary <- read_primary()
  write.csv(primary, file.path(study_dir, "primary-attempts.csv"), row.names = FALSE)
  sumtab <- function(d) do.call(rbind, lapply(names(variance), function(cond)
    summary_row(d[d$condition == cond, ])))
  write.csv(sumtab(primary), file.path(study_dir, "primary-summary.csv"), row.names = FALSE)
  final <- primary
  bad <- which(!primary$pred_ok)
  if (length(bad)) {
    replay <- parallel::mclapply(bad, function(i) {
      p <- primary[i, ]
      dest <- file.path(cache_dir, sprintf("retry-%s-%d-%s.rds", p$condition, p$seed, p$model))
      if (file.exists(dest)) return(readRDS(dest))
      row <- recheck(p)
      tmp <- tempfile(tmpdir = cache_dir)
      saveRDS(row, tmp)
      stopifnot(file.rename(tmp, dest))
      row
    }, mc.cores = 4L, mc.set.seed = FALSE)
    replay <- do.call(rbind, replay)
    stopifnot(identical(replay$model, primary$model[bad]), identical(replay$seed, primary$seed[bad]),
              identical(replay$condition, primary$condition[bad]))
    write.csv(replay, file.path(study_dir, "rechecks.csv"), row.names = FALSE)
    replace <- which(replay$pred_ok | (!primary$ready[bad] & replay$ready))
    final[bad[replace], ] <- replay[replace, ]
  }
  result <- sumtab(final)
  write.csv(result, file.path(study_dir, "summary.csv"), row.names = FALSE)
  print(result[,c("condition","attempts","fit_pairs","pred_pairs","log_gain","mc_low","mc_high",
                  "testlet_aic_wins","testlet_bic_wins","mean_local")], row.names=FALSE)
}
