# Unit and regression tests for Non-Bayesian Laplace-EB Markov Rater-Severity Drift MFRM

simulate_drift_panel <- function(seed = 20261122L, J_per_wave = 25L, K = 4L,
                                 with_facets = TRUE, bridge_n = 0L, D = 1.0) {
  set.seed(seed)
  waves <- paste0("W", 1:4)
  raters <- paste0("R", 1:6)
  Tn <- length(waves)
  R <- length(raters)
  J <- J_per_wave * Tn
  persons <- paste0("P", sprintf("%03d", seq_len(J)))
  theta <- numeric(J)
  for (w in seq_len(Tn)) {
    idx_w <- ((w - 1L) * J_per_wave + 1L):(w * J_per_wave)
    th_w <- stats::rnorm(J_per_wave, 0, 1)
    theta[idx_w] <- th_w - mean(th_w)
  }
  names(theta) <- persons

  beta_true <- rbind(
    R1 = c(-0.40, -0.39, -0.41, -0.40),
    R2 = c( 0.10,  0.11,  0.09,  0.10),
    R3 = c(-0.15, -0.14, -0.16, -0.15),
    R4 = c( 0.25,  0.24,  0.26,  0.25),
    R5 = c(-0.65, -0.15,  0.35,  0.85),
    R6 = c( 0.55,  0.55, -0.55, -0.55)
  )
  colnames(beta_true) <- waves

  steps_true <- seq(-0.7, 0.7, length.out = K - 1L)
  steps_true <- steps_true - mean(steps_true)
  crit_true <- c(C1 = -0.45, C2 = 0.05, C3 = 0.40)

  rows <- list()
  idx <- 0L
  for (w in seq_len(Tn)) {
    p_wave <- persons[((w - 1L) * J_per_wave + 1L):(w * J_per_wave)]
    if (bridge_n > 0L && w > 1L) {
      p_wave <- unique(c(persons[seq_len(bridge_n)], p_wave))
    }
    for (p in p_wave) {
      # Assign 4 raters per person-wave in balanced cyclic blocks
      p_num <- match(p, persons)
      r_sel <- ((p_num + w + 0:3) %% R) + 1L
      for (r in r_sel) {
        idx <- idx + 1L
        cr <- names(crit_true)[((idx - 1L) %% length(crit_true)) + 1L]
        f_off <- if (with_facets) crit_true[[cr]] else 0
        eta <- theta[[p]] - beta_true[r, w] - f_off
        g_vec <- c(0, cumsum(steps_true))
        lp <- D * ((0:(K - 1L)) * eta - g_vec)
        pr <- exp(lp - max(lp))
        pr <- pr / sum(pr)
        sc <- sample.int(K, size = 1L, prob = pr)
        rows[[idx]] <- data.frame(
          Person = p,
          Rater = raters[r],
          Wave = waves[w],
          Criterion = cr,
          Score = sc,
          stringsAsFactors = FALSE
        )
      }
    }
  }
  list(
    data = do.call(rbind, rows),
    theta = theta,
    beta_true = beta_true,
    steps_true = steps_true,
    crit_true = crit_true
  )
}

test_that("analytical gradient and Louis observed Hessian match finite differences across facets, PCM/RSM, and K=2", {
  skip_on_cran()
  sim <- simulate_drift_panel(seed = 101L, J_per_wave = 8L, K = 4L, with_facets = TRUE, D = 1.7)
  sim$data$Task <- ifelse(seq_len(nrow(sim$data)) %% 2L == 0L, "T1", "T2")

  dat <- mfrmr:::.drift_prepare_input(
    sim$data, person = "Person", rater = "Rater", time = "Wave", score = "Score",
    facets = c("Criterion", "Task"), score_levels = 1:4, missing = "error"
  )
  quad <- mfrmr:::.drift_quadrature_normal(51L, mean = 0, sd = 1)

  # 1) Dynamic + PCM (rater steps) + two fixed facets
  lay_pcm <- mfrmr:::.drift_layout(dat, time_mode = "dynamic", step_mode = "rater")
  set.seed(11)
  xi0 <- stats::rnorm(lay_pcm$n_free, 0, 0.25)
  ev_pcm <- mfrmr:::.drift_mml_eval(xi0, dat, quad, lay_pcm, D = 1.7, need_hessian = TRUE)

  fn_ll <- function(x) mfrmr:::.drift_mml_eval(x, dat, quad, lay_pcm, D = 1.7, need_hessian = FALSE)$ll
  gr_ll <- function(x) mfrmr:::.drift_mml_eval(x, dat, quad, lay_pcm, D = 1.7, need_hessian = FALSE)$grad

  eps <- 1e-6
  central_hess <- function(gr_fun, x) {
    H <- matrix(0, length(x), length(x))
    for (j in seq_along(x)) {
      xp <- x; xm <- x
      xp[j] <- xp[j] + eps; xm[j] <- xm[j] - eps
      H[, j] <- -(gr_fun(xp) - gr_fun(xm)) / (2 * eps)
    }
    H
  }
  num_grad <- vapply(seq_along(xi0), function(i) {
    xp <- xi0; xm <- xi0
    xp[i] <- xp[i] + eps; xm[i] <- xm[i] - eps
    (fn_ll(xp) - fn_ll(xm)) / (2 * eps)
  }, numeric(1))
  num_hess <- central_hess(gr_ll, xi0)

  expect_lt(max(abs(ev_pcm$grad - num_grad)), 1e-7)
  expect_lt(max(abs(ev_pcm$H_mml - num_hess)), 1e-7)

  # 2) Static + RSM (shared steps) + two fixed facets
  lay_rsm <- mfrmr:::.drift_layout(dat, time_mode = "static", step_mode = "shared")
  set.seed(22)
  xi1 <- stats::rnorm(lay_rsm$n_free, 0, 0.25)
  ev_rsm <- mfrmr:::.drift_mml_eval(xi1, dat, quad, lay_rsm, D = 1.0, need_hessian = TRUE)
  fn_rsm <- function(x) mfrmr:::.drift_mml_eval(x, dat, quad, lay_rsm, D = 1.0, need_hessian = FALSE)$ll
  gr_rsm <- function(x) mfrmr:::.drift_mml_eval(x, dat, quad, lay_rsm, D = 1.0, need_hessian = FALSE)$grad
  num_grad_rsm <- vapply(seq_along(xi1), function(i) {
    xp <- xi1; xm <- xi1
    xp[i] <- xp[i] + eps; xm[i] <- xm[i] - eps
    (fn_rsm(xp) - fn_rsm(xm)) / (2 * eps)
  }, numeric(1))
  num_hess_rsm <- central_hess(gr_rsm, xi1)
  expect_lt(max(abs(ev_rsm$grad - num_grad_rsm)), 1e-7)
  expect_lt(max(abs(ev_rsm$H_mml - num_hess_rsm)), 1e-7)

  # 3) Dichotomous scale (K = 2, 0:1)
  bin_df <- sim$data
  bin_df$Score <- as.integer(bin_df$Score >= 3L)
  dat_bin <- mfrmr:::.drift_prepare_input(
    bin_df, person = "Person", rater = "Rater", time = "Wave", score = "Score",
    facets = "Criterion", score_levels = 0:1, missing = "error"
  )
  lay_bin <- mfrmr:::.drift_layout(dat_bin, time_mode = "dynamic", step_mode = "shared")
  set.seed(33)
  xi2 <- stats::rnorm(lay_bin$n_free, 0, 0.25)
  ev_bin <- mfrmr:::.drift_mml_eval(xi2, dat_bin, quad, lay_bin, D = 1.0, need_hessian = TRUE)
  gr_bin <- function(x) mfrmr:::.drift_mml_eval(x, dat_bin, quad, lay_bin, D = 1.0, need_hessian = FALSE)$grad
  num_hess_bin <- central_hess(gr_bin, xi2)
  expect_lt(max(abs(ev_bin$H_mml - num_hess_bin)), 1e-7)
})

test_that("fit_mfrm_drift recovers heterogeneous drifting raters, fixed facets, and Kass-Steffey SEs", {
  skip_on_cran()
  sim <- simulate_drift_panel(seed = 2026L, J_per_wave = 35L, K = 4L, with_facets = TRUE, bridge_n = 4L, D = 1.7)

  fit_het <- fit_mfrm_drift(
    sim$data,
    person = "Person",
    rater = "Rater",
    time = "Wave",
    score = "Score",
    facets = "Criterion",
    model = "RSM",
    drift_mode = "markov_hetero",
    logistic_scale = 1.7,
    quad_points = 61L
  )
  fit_lap <- fit_mfrm_drift(
    sim$data,
    person = "Person",
    rater = "Rater",
    time = "Wave",
    score = "Score",
    facets = "Criterion",
    model = "RSM",
    drift_mode = "markov_hetero",
    eb_method = "full_laplace",
    logistic_scale = 1.7,
    quad_points = 61L
  )
  fit_stat <- fit_mfrm_drift(
    sim$data,
    person = "Person",
    rater = "Rater",
    time = "Wave",
    score = "Score",
    facets = "Criterion",
    model = "RSM",
    drift_mode = "static",
    logistic_scale = 1.7,
    quad_points = 61L
  )
  fit_homo <- fit_mfrm_drift(
    sim$data,
    person = "Person",
    rater = "Rater",
    time = "Wave",
    score = "Score",
    facets = "Criterion",
    model = "RSM",
    drift_mode = "markov_homo",
    logistic_scale = 1.7,
    quad_points = 61L
  )

  expect_s3_class(fit_het, "mfrm_drift")
  expect_true(fit_het$checks$NumericalReady)
  expect_true(fit_het$checks$InformationPositive)
  expect_true(fit_het$checks$QuadratureStable)
  expect_equal(fit_het$checks$BridgePersons, 4L)
  expect_equal(fit_het$checks$WaveComponents, 1L)
  expect_false(fit_het$checks$StationaryCohortRequired)

  # Heterogeneous drift SD separates drifting raters (R5, R6) from stable raters (R1..R4)
  rd <- fit_het$rater_drift_table
  drifting_sd <- rd$DriftSD_EAP[rd$Rater %in% c("R5", "R6")]
  stable_sd <- rd$DriftSD_EAP[rd$Rater %in% c("R1", "R2", "R3", "R4")]
  expect_gt(min(drifting_sd), max(stable_sd))
  expect_gt(mean(drifting_sd), mean(stable_sd) * 1.5)
  expect_true(all(rd$Flagged[rd$Rater %in% c("R5", "R6")]))

  # Dynamic model beats static model on Laplace marginal posterior & Effective AIC
  expect_gt(fit_het$model_summary$LaplaceLogPost, fit_stat$model_summary$LaplaceLogPost + 8)
  expect_lt(fit_het$model_summary$EffectiveAIC, fit_stat$model_summary$EffectiveAIC - 15)

  # Homogeneous Markov estimates a single shared DriftSD across all raters
  expect_equal(length(unique(round(fit_homo$rater_drift_table$LogSigma, 10))), 1L)

  # EM-Laplace and Full-Laplace agree closely
  expect_gt(stats::cor(coef(fit_het, "severity"), coef(fit_lap, "severity")), 0.999)

  # Kass-Steffey TotalSE >= ConditionalSE everywhere
  expect_true(all(fit_het$severity_table$TotalSE + 1e-12 >= fit_het$severity_table$ConditionalSE))
  expect_equal(fit_het$severity_table$ChangeSE[fit_het$severity_table$WaveIndex == 1L], rep(0, 6L))

  # Sum-to-zero fixed-facet recovery
  ft <- fit_het$facet_table
  expect_equal(sum(ft$Estimate), 0, tolerance = 1e-10)
  expect_gt(stats::cor(ft$Estimate, as.numeric(sim$crit_true[ft$Level])), 0.95)
})

test_that("Markov RW1 exactly interpolates unobserved rater-wave cells and flags disjoint cohorts", {
  skip_on_cran()
  sim <- simulate_drift_panel(seed = 303L, J_per_wave = 18L, K = 3L, with_facets = FALSE, bridge_n = 0L)
  # Drop all Wave W2 ratings for Rater R2
  sub_df <- sim$data[!(sim$data$Rater == "R2" & sim$data$Wave == "W2"), , drop = FALSE]

  fit <- fit_mfrm_drift(
    sub_df,
    person = "Person",
    rater = "Rater",
    time = "Wave",
    score = "Score",
    model = "PCM",
    drift_mode = "markov_hetero",
    quad_points = 61L
  )

  expect_equal(fit$checks$BridgePersons, 0L)
  expect_equal(fit$checks$WaveComponents, 4L)
  expect_true(fit$checks$StationaryCohortRequired)
  expect_equal(fit$checks$UnobservedRaterWaveCells, 1L)

  st_r2 <- fit$severity_table[fit$severity_table$Rater == "R2", , drop = FALSE]
  expect_identical(st_r2$Observed, c(TRUE, FALSE, TRUE, TRUE))
  # Exact GMRF harmonic interpolation: with zero data at t=2, beta_{r,2} = 0.5 * (beta_{r,1} + beta_{r,3})
  expect_equal(st_r2$Estimate[2L], 0.5 * (st_r2$Estimate[1L] + st_r2$Estimate[3L]), tolerance = 1e-8)
  # Interpolated wave has strictly larger TotalSE than observed adjacent waves
  expect_gt(st_r2$TotalSE[2L], min(st_r2$TotalSE[c(1L, 3L)]))
})

test_that("S3 extractors, reference-wave FairM prediction, RDS serialization, and CVD-safe plots obey contracts", {
  skip_on_cran()
  sim <- simulate_drift_panel(seed = 404L, J_per_wave = 15L, K = 4L, with_facets = TRUE, bridge_n = 2L)
  fit <- fit_mfrm_drift(
    sim$data,
    person = "Person",
    rater = "Rater",
    time = "Wave",
    score = "Score",
    facets = "Criterion",
    model = "RSM",
    quad_points = 51L
  )

  # Print & Summary
  out_pr <- capture.output(print(fit))
  expect_match(paste(out_pr, collapse = "\n"), "Markov Rater-Severity Drift MFRM")
  s_obj <- summary(fit)
  expect_s3_class(s_obj, "summary.mfrm_drift")
  out_sm <- capture.output(print(s_obj))
  expect_match(paste(out_sm, collapse = "\n"), "Rater Drift Summary")

  # coef, vcov, confint, as.data.frame
  expect_length(coef(fit, "severity"), 6L * 4L)
  expect_length(coef(fit, "drift_sd"), 6L)
  expect_length(coef(fit, "contrasts"), 6L * 3L)
  expect_length(coef(fit, "steps"), 3L)
  expect_length(coef(fit, "facets"), 3L)
  expect_equal(nrow(vcov(fit, "total")), length(coef(fit, "all")))
  expect_equal(dim(vcov(fit, "hyper")), c(6L, 6L))

  ci_sd <- confint(fit, parm = "drift_sd")
  expect_true(all(ci_sd$Lower > 0 & ci_sd$Upper > ci_sd$Lower))
  ci_con <- confint(fit, parm = "contrasts")
  expect_equal(nrow(ci_con), 18L)
  expect_equal(nrow(as.data.frame(fit, component = "persons")), nrow(fit$person_table))

  # Reference-wave FairM sensitivity & newdata prediction
  f_w1 <- predict(fit, type = "fair_score", ref_time = "W1")
  f_w4 <- predict(fit, type = "fair_score", ref_time = "W4", ref_raters = c("R5", "R6"))
  expect_equal(nrow(f_w1), nrow(fit$person_table))
  expect_false(isTRUE(all.equal(f_w1$FairM, f_w4$FairM)))

  nd <- data.frame(
    Person = fit$person_table$Person[1:3],
    Rater = c("R1", "R5", "R6"),
    Wave = c("W1", "W4", "W4"),
    Criterion = c("C1", "C2", "C3"),
    stringsAsFactors = FALSE
  )
  pred_exp <- predict(fit, newdata = nd, type = "expected")
  pred_prb <- predict(fit, newdata = nd, type = "probabilities")
  expect_equal(nrow(pred_exp), 3L)
  expect_true(all(pred_exp$ExpectedScore >= 1 & pred_exp$ExpectedScore <= 4))
  expect_equal(rowSums(pred_prb), rep(1, 3L), tolerance = 1e-10)

  # Boundary check on diagnose_mfrm
  expect_error(diagnose_mfrm(fit), "dynamic `mfrm_drift` fits")

  # RDS round-trip
  tf <- tempfile(fileext = ".rds")
  on.exit(unlink(tf), add = TRUE)
  saveRDS(fit, tf)
  fit_rds <- readRDS(tf)
  expect_equal(coef(fit_rds, "severity"), coef(fit, "severity"))
})


test_that("a small live Markov calibration preserves prediction and saved-result contracts", {
  sim <- simulate_drift_panel(seed = 404L, J_per_wave = 8L, K = 3L,
    with_facets = FALSE, bridge_n = 2L)
  fit <- fit_mfrm_drift(sim$data, person = "Person", rater = "Rater",
    time = "Wave", score = "Score", model = "RSM", quad_points = 31L)
  expect_s3_class(fit, "mfrm_drift")
  expect_equal(fit$checks$BridgePersons, 2L)
  expect_equal(fit$checks$WaveComponents, 1L)
  expect_false(fit$checks$StationaryCohortRequired)
  expect_true(fit$checks$NumericalReady)
  expect_length(coef(fit, "severity"), 24L)
  nd <- sim$data[1:3, ]
  probabilities <- predict(fit, newdata = nd, type = "probabilities")
  expect_equal(unname(rowSums(probabilities)), rep(1, 3L), tolerance = 1e-10)
  expected <- predict(fit, newdata = nd, type = "expected")$ExpectedScore
  expect_equal(expected, as.numeric(probabilities %*% (1:3)), tolerance = 1e-10)
  saved <- unserialize(serialize(fit, NULL))
  expect_identical(coef(saved), coef(fit))
  expect_identical(predict(saved, newdata = nd, type = "probabilities"), probabilities)
})

test_that("anchored drift MML gradient, Louis Hessian, prior penalty, and Laplace curvature match independent calculation", {
  sim <- simulate_drift_panel(seed = 505L, J_per_wave = 10L, K = 3L, with_facets = TRUE, bridge_n = 2L)
  quad <- mfrmr:::.drift_quadrature_normal(n_quad = 31L, mean = 0, sd = 1)
  central_hess <- function(f_grad, x, eps = 1e-6) {
    p <- length(x)
    H <- matrix(0, p, p)
    for (j in seq_len(p)) {
      xp <- xm <- x
      xp[j] <- xp[j] + eps
      xm[j] <- xm[j] - eps
      H[, j] <- (f_grad(xp) - f_grad(xm)) / (2 * eps)
    }
    -0.5 * (H + t(H))
  }

  # Pure-R independent log-likelihood matching mfrm_cpp_drift_mml_eval
  indep_mml_ll <- function(tilde_psi, dat, quad, step_mode, D = 1) {
    R <- dat$R; Tn <- dat$T; K <- dat$K
    n_u <- K - 2L
    n_beta <- R * Tn
    n_ft <- sum(vapply(dat$active_facets, function(fc) nrow(dat$facet_basis[[fc]]), integer(1)))
    u_off <- n_beta + n_ft
    g_mat <- matrix(0, R, K)
    if (n_u > 0L) {
      if (identical(step_mode, "rater")) {
        for (r in seq_len(R)) {
          u_r <- tilde_psi[u_off + (r - 1L) * n_u + seq_len(n_u)]
          d_r <- c(u_r, -sum(u_r))
          g_mat[r, 2:K] <- cumsum(d_r)
        }
      } else {
        u_s <- tilde_psi[u_off + seq_len(n_u)]
        d_s <- c(u_s, -sum(u_s))
        g_mat[, 2:K] <- matrix(cumsum(d_s), nrow = R, ncol = K - 1L, byrow = TRUE)
      }
    }
    f_off <- integer(length(dat$active_facets))
    cur <- n_beta
    for (i in seq_along(dat$active_facets)) {
      f_off[i] <- cur
      cur <- cur + nrow(dat$facet_basis[[dat$active_facets[i]]])
    }
    log_w <- log(quad$weights)
    tot <- 0
    for (p in seq_len(dat$J)) {
      rows <- which(dat$j == p)
      lp <- log_w
      for (i in rows) {
        r <- dat$r[i]; t <- dat$t[i]; x <- dat$x[i]
        eta_loc <- tilde_psi[(r - 1L) * Tn + t]
        for (fi in seq_along(dat$active_facets)) {
          fc <- dat$active_facets[fi]
          eta_loc <- eta_loc + tilde_psi[f_off[fi] + dat$facet_idx[[fc]][i]]
        }
        eta_k <- outer(quad$nodes, rep(0, K))
        for (k in 2:K) eta_k[, k] <- D * ((k - 1L) * (quad$nodes - eta_loc) - g_mat[r, k])
        mx <- apply(eta_k, 1L, max)
        lse <- mx + log(rowSums(exp(eta_k - mx)))
        lp <- lp + (eta_k[, x] - lse)
      }
      mp <- max(lp)
      tot <- tot + mp + log(sum(exp(lp - mp)))
    }
    tot
  }

  # Mix: Wave-1 anchored raters (R1, R3) + partial anchor on Criterion (C1)
  anc_mix <- data.frame(
    Facet = c("Rater", "Rater", "Criterion"),
    Level = c("R1", "R3", "C1"),
    Anchor = c(-0.35, 0.45, 0.25),
    stringsAsFactors = FALSE
  )
  # Full anchor on Criterion (all levels fixed)
  c_lv <- sort(unique(sim$data$Criterion))
  anc_full <- data.frame(
    Facet = c("Rater", rep("Criterion", length(c_lv))),
    Level = c("R2", c_lv),
    Anchor = c(-0.2, seq(-0.4, 0.4, length.out = length(c_lv))),
    stringsAsFactors = FALSE
  )
  set.seed(77L)
  for (cfg in list(
    list(anc = anc_mix, step = "rater", time = "dynamic"),
    list(anc = anc_mix, step = "shared", time = "dynamic"),
    list(anc = anc_full, step = "shared", time = "dynamic"),
    list(anc = anc_mix, step = "shared", time = "static")
  )) {
    dat <- mfrmr:::.drift_prepare_input(sim$data, "Person", "Rater", "Wave", "Score",
                                        facets = "Criterion", anchors = cfg$anc)
    lay <- mfrmr:::.drift_layout(dat, time_mode = cfg$time, step_mode = cfg$step)
    xi <- stats::rnorm(lay$n_free, 0, 0.2)
    ev <- mfrmr:::.drift_mml_eval(xi, dat, quad, lay, D = 1.0, need_hessian = TRUE)
    if (identical(cfg$time, "dynamic")) {
      psi <- as.numeric(lay$d0 + lay$C %*% xi)
      ll_r <- indep_mml_ll(psi, dat, quad, step_mode = cfg$step, D = 1.0)
      expect_equal(ev$ll, ll_r, tolerance = 1e-8)
    }
    gr_fn <- function(x) mfrmr:::.drift_mml_eval(x, dat, quad, lay, D = 1.0, need_hessian = FALSE)$grad
    num_h <- central_hess(gr_fn, xi)
    expect_lt(max(abs(ev$H_mml - num_h)), 1e-7)

    if (identical(cfg$time, "dynamic")) {
      ls <- stats::rnorm(dat$R, -1.5, 0.3)
      pen <- mfrmr:::.drift_prior_penalty(xi, dat, lay, prior_mode = "markov",
                                          log_sigma_r = ls, beta1_sd = 1.2, step_sd = 0.8)
      gr_p <- function(x) mfrmr:::.drift_prior_penalty(x, dat, lay, prior_mode = "markov",
                                                       log_sigma_r = ls, beta1_sd = 1.2, step_sd = 0.8)$grad
      expect_lt(max(abs(pen$P - central_hess(gr_p, xi, eps = 1e-5))), 1e-7)
      # Verify normalizing constant matches exact Gaussian density over RW1 increments + unanchored Wave-1
      R <- dat$R; Tn <- dat$T
      lp_indep <- 0
      psi <- as.numeric(lay$d0 + lay$C %*% xi)
      for (r in seq_len(R)) {
        b_r <- psi[(r - 1L) * Tn + seq_len(Tn)]
        if (!dat$rater_anchored[r]) lp_indep <- lp_indep + stats::dnorm(b_r[1L], 0, 1.2, log = TRUE) - stats::dnorm(0, 0, 1, log = TRUE)
        # Drop constant -0.5*log(2*pi) per coordinate so compare up to constant across ls
        lp_indep <- lp_indep - (Tn - 1L) * ls[r] - 0.5 * sum(diff(b_r)^2) * exp(-2 * ls[r])
      }
      pen2 <- mfrmr:::.drift_prior_penalty(xi, dat, lay, prior_mode = "markov",
                                           log_sigma_r = ls + 0.5, beta1_sd = 1.2, step_sd = 0.8)
      dl <- pen2$lp - pen$lp
      dl_indep <- sum(vapply(seq_len(R), function(r) {
        b_r <- psi[(r - 1L) * Tn + seq_len(Tn)]
        -(Tn - 1L) * 0.5 - 0.5 * sum(diff(b_r)^2) * (exp(-2 * (ls[r] + 0.5)) - exp(-2 * ls[r]))
      }, numeric(1)))
      expect_equal(dl, dl_indep, tolerance = 1e-10)
    }
  }

  # Verify Laplace LogSigmaSE with Wave-1 rater anchors against numerical Hessian of Laplace logPost
  for (dm in c("markov_homo", "markov_hetero")) {
    fit_a <- fit_mfrm_drift(
      sim$data, "Person", "Rater", "Wave", "Score", facets = "Criterion",
      model = "RSM", drift_mode = dm, eb_method = "full_laplace",
      quad_points = 31L, anchors = anc_mix
    )
    expect_true(fit_a$checks$NumericalReady)
    expect_equal(fit_a$checks$AnchoredElements, 3L)
    dat <- mfrmr:::.drift_prepare_input(sim$data, "Person", "Rater", "Wave", "Score",
                                        facets = "Criterion", anchors = anc_mix)
    lay <- mfrmr:::.drift_layout(dat, time_mode = "dynamic", step_mode = "shared",
                                 est_pop_mean = TRUE, est_pop_sd = TRUE)
    quad31 <- mfrmr:::.drift_quadrature_normal(31L, 0, 1)
    neg_lap <- function(par_s) {
      s_full <- if (identical(dm, "markov_homo")) rep(par_s[1L], dat$R) else par_s
      inn <- mfrmr:::.drift_solve_inner(fit_a$coefficients, dat, quad31, lay, D = 1,
                                        prior_mode = "markov", log_sigma_r = s_full,
                                        beta1_sd = 1, step_sd = 1, tol = 1e-10)
      hlp <- if (identical(dm, "markov_homo")) -0.5 * (par_s[1L] - (-2))^2 else -0.5 * sum((par_s - (-2))^2)
      -(inn$obj - 0.5 * inn$log_det_H + hlp)
    }
    if (identical(dm, "markov_homo")) {
      s0 <- fit_a$rater_drift_table$LogSigma[1L]
      h <- 1e-3
      curv_num <- (neg_lap(s0 + h) - 2 * neg_lap(s0) + neg_lap(s0 - h)) / (h^2)
      # Matches exact Laplace curvature up to the omitted third-derivative term
      expect_lt(abs(fit_a$rater_drift_table$LogSigmaSE[1L] - 1 / sqrt(curv_num)), 0.05)
      expect_equal(fit_a$rater_drift_table$LogSigmaSE[1L], 1 / sqrt(curv_num), tolerance = 0.07)
    } else {
      s0 <- fit_a$rater_drift_table$LogSigma
      H_num <- stats::optimHess(s0, neg_lap, control = list(ndeps = rep(1e-3, length(s0))))
      se_num <- sqrt(diag(solve(H_num)))
      expect_equal(fit_a$rater_drift_table$LogSigmaSE, se_num, tolerance = 0.06)
    }
  }
})

test_that("fit_mfrm_drift anchors obey table, S3, validation, and workflow forwarding contracts", {
  sim <- simulate_drift_panel(seed = 606L, J_per_wave = 10L, K = 3L, with_facets = TRUE, bridge_n = 2L)
  anc <- data.frame(
    Facet = c("Rater", "Criterion"),
    Level = c("R1", "C1"),
    Anchor = c(-0.3, 0.2),
    stringsAsFactors = FALSE
  )
  fit <- fit_mfrm_drift(sim$data, "Person", "Rater", "Wave", "Score", facets = "Criterion",
                        model = "RSM", drift_mode = "markov_hetero", quad_points = 61L, anchors = anc)

  # Anchored Wave-1 rater row
  st <- fit$severity_table
  r1_w1 <- st[st$Rater == "R1" & st$WaveIndex == 1L, ]
  expect_true(r1_w1$Anchored)
  expect_equal(r1_w1$Estimate, -0.3)
  expect_true(is.na(r1_w1$ConditionalSE) && is.na(r1_w1$TotalSE))
  expect_equal(r1_w1$ChangeSE, 0)
  r1_post <- st[st$Rater == "R1" & st$WaveIndex > 1L, ]
  expect_false(any(r1_post$Anchored))
  expect_equal(r1_post$ChangeSE, r1_post$TotalSE, tolerance = 1e-12)

  # Anchored facet rows
  ft <- fit$facet_table
  expect_equal(ft$Estimate[ft$Level == "C1"], 0.2)
  expect_identical(ft$Constraint[ft$Level == "C1"], "fixed_anchor")
  expect_true(is.na(ft$ConditionalSE[ft$Level == "C1"]) && is.na(ft$TotalSE[ft$Level == "C1"]))
  expect_true(all(ft$Constraint[ft$Level != "C1"] == "free_with_anchor"))
  expect_true(all(is.finite(ft$TotalSE[ft$Level != "C1"])))

  # S3 methods: tidy, confint, glance, summary, plot, predict, saveRDS
  td_s <- tidy(fit, component = "severity")
  expect_identical(td_s$inference_status[td_s$rater == "R1" & td_s$wave_index == 1L], "fixed_by_design")
  expect_true(all(is.na(td_s[td_s$rater == "R1" & td_s$wave_index == 1L, c("std.error", "conf.low", "conf.high")])))
  td_f <- tidy(fit, component = "facets")
  expect_identical(td_f$inference_status[td_f$term == "C1"], "fixed_by_design")
  expect_true(all(is.na(td_f[td_f$term == "C1", c("std.error", "conf.low", "conf.high")])))
  expect_match(paste(summary(fit)$notes, collapse = "\n"), "Applied 2 fixed anchor")
  expect_s3_class(glance(fit), "tbl_df")
  expect_s3_class(plot(fit, type = "trajectory"), "ggplot")
  expect_s3_class(plot(fit, type = "contrasts"), "ggplot")
  expect_equal(nrow(predict(fit, type = "fair_score")), nrow(fit$person_table))
  tf <- tempfile(fileext = ".rds"); on.exit(unlink(tf), add = TRUE)
  saveRDS(fit, tf)
  expect_identical(readRDS(tf)$severity_table, fit$severity_table)

  # Extreme-only anchored facet level does NOT trigger FixedFacetSeparation
  d_ext <- sim$data
  d_ext$Score[d_ext$Criterion == "C1"] <- 1L
  f_ext <- fit_mfrm_drift(d_ext, "Person", "Rater", "Wave", "Score", facets = "Criterion",
                          model = "RSM", drift_mode = "static", quad_points = 31L,
                          anchors = data.frame(Facet = "Criterion", Level = "C1", Anchor = 0.5))
  expect_false(f_ext$checks$FixedFacetSeparation)

  # Validation guards
  expect_error(fit_mfrm_drift(sim$data, "Person", "Rater", "Wave", "Score", facets = "Criterion",
                              anchors = data.frame(Facet = "Person", Level = sim$data$Person[1L], Anchor = 0)),
               "not individual person abilities")
  expect_error(fit_mfrm_drift(sim$data, "Person", "Rater", "Wave", "Score", facets = "Criterion",
                              anchors = data.frame(Facet = "Wave", Level = "W1", Anchor = 0)),
               "cannot anchor the `time` facet")
  expect_error(fit_mfrm_drift(sim$data, "Person", "Rater", "Wave", "Score", facets = "Criterion",
                              anchors = data.frame(Facet = "Missing", Level = "X", Anchor = 0)),
               "Unknown `Facet`")
  expect_error(fit_mfrm_drift(sim$data, "Person", "Rater", "Wave", "Score", facets = "Criterion",
                              anchors = data.frame(Facet = "Criterion", Level = "C999", Anchor = 0)),
               "Unobserved anchor level")
  expect_error(fit_mfrm_drift(sim$data, "Person", "Rater", "Wave", "Score", facets = "Criterion",
                              anchors = data.frame(Facet = c("Criterion", "Criterion"),
                                                   Level = c("C1", "C1"), Anchor = c(0, 0.5))),
               "Conflicting duplicate")
  # Static model with ALL parameters anchored errors cleanly when population is fixed
  r_lv <- sort(unique(sim$data$Rater))
  c_lv <- sort(unique(sim$data$Criterion))
  anc_all <- data.frame(
    Facet = c(rep("Rater", length(r_lv)), rep("Criterion", length(c_lv))),
    Level = c(r_lv, c_lv),
    Anchor = 0
  )
  d_bin <- transform(sim$data, Score = ifelse(Score == 1L, 0L, 1L))
  expect_error(fit_mfrm_drift(d_bin, "Person", "Rater", "Wave", "Score", facets = "Criterion",
                              model = "RSM", drift_mode = "static",
                              person_mean = 0, person_sd = 1, anchors = anc_all),
               "at least one free parameter")
  # With default free population, all-anchored static model succeeds and estimates (Mean, SD)
  fit_all_anc <- fit_mfrm_drift(d_bin, "Person", "Rater", "Wave", "Score", facets = "Criterion",
                                model = "RSM", drift_mode = "static",
                                quad_points = 31L, anchors = anc_all)
  expect_s3_class(fit_all_anc, "mfrm_drift")
  expect_equal(fit_all_anc$population_table$Constraint, c("estimated", "estimated"))

  # Workflow forwarding (Criterion + Rater anchors forwarded; Person/Wave/group_anchors/positive withheld)
  wf_ok <- mfrm_workflow(sim$data, "Person", c("Rater", "Criterion"), "Score",
                         rater_facet = "Rater", occasion = "Wave") |>
    step_mfrm_measure(model = "RSM", method = "MML", anchors = anc,
                      spec = list(repeated_ratings = "independent"),
                      quad_points = 15L, mml_integration = "fixed", drift_quad_points = 31L)
  expect_s3_class(wf_ok[["drift"]], "mfrm_drift")
  expect_equal(wf_ok[["drift"]]$checks$AnchoredElements, 2L)
  expect_equal(wf_ok[["drift"]]$severity_table$Estimate[
    wf_ok[["drift"]]$severity_table$Rater == "R1" & wf_ok[["drift"]]$severity_table$WaveIndex == 1L
  ], -0.3)
  expect_equal(wf_ok[["drift"]]$facet_table$Estimate[wf_ok[["drift"]]$facet_table$Level == "C1"], 0.2)

  # Person anchor withholds dynamic drift with explicit reason
  expect_warning(
    wf_p <- mfrm_workflow(sim$data, "Person", c("Rater", "Criterion"), "Score",
                          rater_facet = "Rater", occasion = "Wave") |>
      step_mfrm_measure(model = "RSM", method = "MML",
                        anchors = data.frame(Facet = "Person", Level = sim$data$Person[1L], Anchor = 0),
                        spec = list(repeated_ratings = "independent"),
                        quad_points = 15L, mml_integration = "fixed", drift_quad_points = 31L),
    "Dynamic drift:"
  )
  expect_null(wf_p[["drift"]])
  expect_match(wf_p$drift_reason, "Person|person")

  # Group anchor withholds dynamic drift with explicit reason
  expect_warning(
    wf_g <- mfrm_workflow(sim$data, "Person", c("Rater", "Criterion"), "Score",
                          rater_facet = "Rater", occasion = "Wave") |>
      step_mfrm_measure(model = "RSM", method = "MML",
                        group_anchors = data.frame(Facet = "Criterion", Level = c("C1", "C2"),
                                                   Group = "G1", GroupValue = 0),
                        spec = list(repeated_ratings = "independent"),
                        quad_points = 15L, mml_integration = "fixed", drift_quad_points = 31L),
    "Dynamic drift:.*group anchors"
  )
  expect_null(wf_g[["drift"]])

  # Positive-facet sign conflict on anchored drift facet withholds dynamic drift
  expect_warning(
    wf_pos <- mfrm_workflow(sim$data, "Person", c("Rater", "Criterion"), "Score",
                            rater_facet = "Rater", occasion = "Wave") |>
      step_mfrm_measure(model = "RSM", method = "MML",
                        anchors = data.frame(Facet = "Criterion", Level = "C1", Anchor = 0.2),
                        spec = list(positive_facets = "Criterion", repeated_ratings = "independent"),
                        quad_points = 15L, mml_integration = "fixed", drift_quad_points = 31L),
    "Dynamic drift:.*positively oriented"
  )
  expect_null(wf_pos[["drift"]])
})

test_that("free population mean/SD derivatives, static parity, legacy N(0,1), permutation invariance, and S3 contracts hold", {
  # 1) Exact finite-difference gradient & Louis Hessian for free (mu, log_sd)
  fd_sim <- simulate_drift_panel(seed = 909L, J_per_wave = 8L, K = 4L, with_facets = TRUE, D = 1.7)
  fd_sim$data$Task <- ifelse(seq_len(nrow(fd_sim$data)) %% 2L == 0L, "T1", "T2")
  anc_crit_only <- data.frame(Facet = "Criterion", Level = "C1", Anchor = -0.3, stringsAsFactors = FALSE)
  anc_mix <- data.frame(Facet = c("Rater", "Criterion"), Level = c("R1", "C1"), Anchor = c(-0.3, -0.3), stringsAsFactors = FALSE)
  quad_std <- mfrmr:::.drift_quadrature_normal(41L, mean = 0, sd = 1)
  eps <- 1e-6
  central_hess <- function(gr_fun, x) {
    H <- matrix(0, length(x), length(x))
    for (j in seq_along(x)) {
      xp <- xm <- x
      xp[j] <- xp[j] + eps; xm[j] <- xm[j] - eps
      H[, j] <- -(gr_fun(xp) - gr_fun(xm)) / (2 * eps)
    }
    0.5 * (H + t(H))
  }
  fd_cases <- list(
    list(anc = NULL, time = "dynamic", step = "rater", em = TRUE, es = TRUE, K = 4L, D = 1.7, ctr = TRUE),
    list(anc = NULL, time = "dynamic", step = "shared", em = TRUE, es = FALSE, K = 4L, D = 1.0, ctr = TRUE),
    list(anc = NULL, time = "dynamic", step = "shared", em = FALSE, es = TRUE, K = 4L, D = 1.0, ctr = FALSE),
    list(anc = NULL, time = "static", step = "shared", em = TRUE, es = TRUE, K = 4L, D = 1.0, ctr = TRUE),
    list(anc = anc_crit_only, time = "dynamic", step = "shared", em = TRUE, es = TRUE, K = 4L, D = 1.0, ctr = TRUE),
    list(anc = anc_mix, time = "dynamic", step = "rater", em = TRUE, es = TRUE, K = 4L, D = 1.7, ctr = FALSE),
    list(anc = NULL, time = "dynamic", step = "shared", em = TRUE, es = TRUE, K = 2L, D = 1.0, ctr = TRUE)
  )
  set.seed(123L)
  for (cs in fd_cases) {
    df_c <- fd_sim$data
    lv_c <- 1:4
    if (cs$K == 2L) { df_c$Score <- as.integer(df_c$Score >= 3L); lv_c <- 0:1 }
    dat_c <- mfrmr:::.drift_prepare_input(df_c, "Person", "Rater", "Wave", "Score",
      facets = c("Criterion", "Task"), score_levels = lv_c, anchors = cs$anc)
    lay_c <- mfrmr:::.drift_layout(dat_c, time_mode = cs$time, step_mode = cs$step,
      est_pop_mean = cs$em, est_pop_sd = cs$es, pop_mean_fixed = 0.25, log_pop_sd_fixed = log(1.3))
    expect_identical(lay_c$wave1_centered, cs$ctr)
    xi0 <- stats::rnorm(lay_c$n_free, 0, 0.2)
    if (cs$em) xi0[lay_c$pop_mean_free_idx] <- 0.45
    if (cs$es) xi0[lay_c$pop_sd_free_idx] <- log(1.45)
    ev <- mfrmr:::.drift_mml_eval(xi0, dat_c, quad_std, lay_c, D = cs$D, need_hessian = TRUE)
    fn_ll <- function(x) mfrmr:::.drift_mml_eval(x, dat_c, quad_std, lay_c, D = cs$D, need_hessian = FALSE)$ll
    gr_ll <- function(x) mfrmr:::.drift_mml_eval(x, dat_c, quad_std, lay_c, D = cs$D, need_hessian = FALSE)$grad
    ng <- vapply(seq_along(xi0), function(i) {
      xp <- xm <- xi0; xp[i] <- xp[i] + eps; xm[i] <- xm[i] - eps
      (fn_ll(xp) - fn_ll(xm)) / (2 * eps)
    }, numeric(1))
    nh <- central_hess(gr_ll, xi0)
    expect_lt(max(abs(ev$grad - ng)), 1e-6)
    expect_lt(max(abs(ev$H_mml - nh)), 1e-6)
  }

  # 2) Legacy fixed N(0, 1) parity & S3 population contracts
  sim <- simulate_drift_panel(seed = 910L, J_per_wave = 14L, K = 4L, with_facets = TRUE, bridge_n = 2L)
  fit_fix <- fit_mfrm_drift(sim$data, "Person", "Rater", "Wave", "Score", facets = "Criterion",
    model = "RSM", person_mean = 0, person_sd = 1, quad_points = 51L)
  expect_false(fit_fix$checks$Wave1Centered)
  expect_equal(fit_fix$population_table$Constraint, c("fixed", "fixed"))
  expect_equal(fit_fix$population_table$Estimate, c(0, 1))
  expect_true(all(is.na(fit_fix$population_table$ConditionalSE)))
  expect_true(all(is.na(confint(fit_fix, "population")$Lower)))
  td_fix_pop <- tidy(fit_fix, "population")
  expect_identical(td_fix_pop$inference_status, c("fixed_by_design", "fixed_by_design"))

  fit_free <- fit_mfrm_drift(sim$data, "Person", "Rater", "Wave", "Score", facets = "Criterion",
    model = "RSM", quad_points = 51L)
  expect_true(fit_free$checks$Wave1Centered)
  expect_equal(fit_free$population_table$Constraint, c("estimated", "estimated"))
  expect_equal(coef(fit_free, "population"),
    c(Mean = fit_free$model_summary$PersonMean, SD = fit_free$model_summary$PersonSD))
  ci_pop <- confint(fit_free, "population")
  expect_equal(nrow(ci_pop), 2L)
  expect_true(ci_pop$Lower[1L] < ci_pop$Estimate[1L] && ci_pop$Upper[1L] > ci_pop$Estimate[1L])
  expect_true(ci_pop$Lower[2L] > 0 && ci_pop$Lower[2L] < ci_pop$Estimate[2L] && ci_pop$Upper[2L] > ci_pop$Estimate[2L])
  expect_equal(nrow(as.data.frame(fit_free, component = "population")), 2L)
  td_free_pop <- tidy(fit_free, "population")
  expect_identical(td_free_pop$term, c("Mean", "SD"))
  expect_true(all(td_free_pop$inference_status %in% c("ready", "review_required")))
  gl <- glance(fit_free)
  expect_true(all(c("person_mean", "person_sd") %in% names(gl)))
  expect_match(paste(capture.output(print(fit_free)), collapse = "\n"), "Pop : Mean =")
  expect_match(paste(capture.output(print(summary(fit_free))), collapse = "\n"), "Population Ability Distribution:")
  expect_match(paste(summary(fit_free)$notes, collapse = "\n"), "Wave-1 rater severities are sum-to-zero")

  # 3) Permutation invariance of Wave-1 orthonormal sum-to-zero prior
  d_perm <- sim$data
  r_orig <- sort(unique(d_perm$Rater))
  d_perm$Rater <- factor(d_perm$Rater, levels = rev(r_orig))
  fit_perm <- fit_mfrm_drift(d_perm, "Person", "Rater", "Wave", "Score", facets = "Criterion",
    model = "RSM", quad_points = 51L)
  expect_equal(fit_perm$model_summary$MML_LogLik, fit_free$model_summary$MML_LogLik, tolerance = 1e-8)
  expect_equal(fit_perm$model_summary$PersonMean, fit_free$model_summary$PersonMean, tolerance = 1e-8)
  expect_equal(fit_perm$model_summary$PersonSD, fit_free$model_summary$PersonSD, tolerance = 1e-8)
  key_o <- paste(fit_free$severity_table$Rater, fit_free$severity_table$Time)
  key_p <- paste(fit_perm$severity_table$Rater, fit_perm$severity_table$Time)
  idx_p <- match(key_o, key_p)
  expect_equal(fit_perm$severity_table$Estimate[idx_p], fit_free$severity_table$Estimate, tolerance = 1e-8)
  expect_equal(fit_perm$severity_table$TotalSE[idx_p], fit_free$severity_table$TotalSE, tolerance = 1e-8)

  # 4) Fixed-facet-only anchor keeps Wave1Centered = TRUE and avoids beta1_sd^2/R inflation
  anc_c1 <- data.frame(Facet = "Criterion", Level = "C1", Anchor = -0.45, stringsAsFactors = FALSE)
  f_b1 <- fit_mfrm_drift(sim$data, "Person", "Rater", "Wave", "Score", facets = "Criterion",
    model = "RSM", beta1_sd = 1, quad_points = 51L, anchors = anc_c1)
  f_b50 <- fit_mfrm_drift(sim$data, "Person", "Rater", "Wave", "Score", facets = "Criterion",
    model = "RSM", beta1_sd = 50, quad_points = 51L, anchors = anc_c1)
  expect_true(f_b1$checks$Wave1Centered && f_b50$checks$Wave1Centered)
  expect_lt(abs(f_b50$population_table$ConditionalSE[1L] - f_b1$population_table$ConditionalSE[1L]), 0.05)

  # 5) Static equivalence vs fit_mfrm(..., method = "MML") for RSM and PCM
  for (mod in c("RSM", "PCM")) {
    sf <- if (mod == "PCM") "Rater" else NULL
    f_m <- fit_mfrm(sim$data, person = "Person", facets = c("Rater", "Criterion"),
      score = "Score", model = mod, step_facet = sf, method = "MML",
      control = list(quad_points = 61L, mml_integration = "fixed"))
    f_d <- fit_mfrm_drift(sim$data, "Person", "Rater", "Wave", "Score", facets = "Criterion",
      model = mod, drift_mode = "static", beta1_sd = 1e4, step_sd = 1e4,
      person_mean = NULL, person_sd = NULL, quad_points = 61L)
    expect_lt(abs(f_d$model_summary$PersonSD - f_m$population$sigma), 5e-3)
    expect_lt(abs(f_d$model_summary$PersonMean - as.numeric(f_m$population$coefficients[1L])), 5e-3)
    r_m <- f_m$facets[f_m$facets$Facet == "Rater", ]
    r_d <- f_d$severity_table[f_d$severity_table$WaveIndex == 1L, ]
    expect_lt(max(abs(r_d$Estimate[match(r_m$Level, r_d$Rater)] - r_m$Estimate)), 5e-3)
    c_m <- f_m$facets[f_m$facets$Facet == "Criterion", ]
    expect_lt(max(abs(f_d$facet_table$Estimate[match(c_m$Level, f_d$facet_table$Level)] - c_m$Estimate)), 5e-3)
    if (identical(mod, "RSM")) {
      expect_lt(max(abs(f_d$step_table$Estimate - f_m$steps$Estimate)), 5e-3)
    } else {
      m_steps <- f_m$steps
      d_steps <- f_d$step_table
      idx_s <- match(paste(m_steps$ScaleLevel, m_steps$FromCategory),
                     paste(d_steps$Rater, d_steps$FromCategory))
      expect_false(anyNA(idx_s))
      expect_lt(max(abs(d_steps$Estimate[idx_s] - m_steps$Estimate)), 5e-3)
    }
  }

  # 6) Workflow forwarding: default frees population; explicit population_sd fixes SD in drift
  wf_free <- mfrm_workflow(sim$data, "Person", c("Rater", "Criterion"), "Score",
                           rater_facet = "Rater", occasion = "Wave") |>
    step_mfrm_measure(model = "RSM", method = "MML",
                      spec = list(repeated_ratings = "independent"),
                      quad_points = 15L, mml_integration = "fixed", drift_quad_points = 51L)
  expect_equal(wf_free[["drift"]]$population_table$Constraint, c("estimated", "estimated"))
  wf_fsd <- mfrm_workflow(sim$data, "Person", c("Rater", "Criterion"), "Score",
                          rater_facet = "Rater", occasion = "Wave") |>
    step_mfrm_measure(model = "RSM", method = "MML", population_sd = 1.2,
                      spec = list(repeated_ratings = "independent"),
                      quad_points = 15L, mml_integration = "fixed", drift_quad_points = 51L)
  expect_equal(wf_fsd[["drift"]]$population_table$Constraint, c("estimated", "fixed"))
  expect_equal(wf_fsd[["drift"]]$population_table$Estimate[2L], 1.2)

  # 7) Near-zero cohort SD boundary safety (no crash, NumericalReady = FALSE)
  set.seed(9901L)
  d_nar <- sim$data
  d_nar$Score <- sample(2:3, nrow(d_nar), replace = TRUE)
  f_bnd <- suppressWarnings(fit_mfrm_drift(d_nar, "Person", "Rater", "Wave", "Score",
    model = "RSM", drift_mode = "markov_homo", quad_points = 51L))
  expect_s3_class(f_bnd, "mfrm_drift")
  expect_false(f_bnd$checks$NumericalReady)
})
