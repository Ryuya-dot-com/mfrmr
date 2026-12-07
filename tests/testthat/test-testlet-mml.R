test_that("zero-variance testlet MML matches fit_mfrm MML for RSM, PCM, and anchors", {
  d <- load_mfrmr_data("example_core")

  f_rsm <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                    model = "RSM", method = "MML")
  q_rsm <- tail(f_rsm$quadrature_check$orders, 1L)
  t_rsm <- fit_mfrm_testlet(
    d, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", model = "RSM", fixed_testlet_variance = 0,
    quad_points = q_rsm, verify_quadrature = FALSE
  )
  expect_true(t_rsm$readiness$ready)
  expect_identical(t_rsm$n_free_par, f_rsm$n_free_par)
  expect_identical(nobs(t_rsm), nobs(f_rsm))
  expect_equal(as.numeric(logLik(t_rsm)), as.numeric(logLik(f_rsm)), tolerance = 1e-8)
  expect_equal(AIC(t_rsm), AIC(f_rsm), tolerance = 1e-7)
  expect_equal(BIC(t_rsm), BIC(f_rsm), tolerance = 1e-7)
  expect_equal(t_rsm$facets$Estimate, f_rsm$facets$Estimate, tolerance = 1e-6)
  expect_equal(t_rsm$steps$Estimate, f_rsm$steps$Estimate, tolerance = 1e-6)
  expect_equal(t_rsm$facets$ModelSE, f_rsm$facets$ModelSE, tolerance = 1e-5)
  expect_equal(t_rsm$facets$SandwichSE, f_rsm$facets$SandwichSE, tolerance = 1e-5)
  expect_equal(t_rsm$person$Estimate, f_rsm$person$Estimate, tolerance = 1e-6)

  f_pcm <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                    model = "PCM", step_facet = "Criterion", method = "MML")
  q_pcm <- tail(f_pcm$quadrature_check$orders, 1L)
  t_pcm <- fit_mfrm_testlet(
    d, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", model = "PCM", step_facet = "Criterion",
    fixed_testlet_variance = 0, quad_points = q_pcm, verify_quadrature = FALSE
  )
  expect_true(t_pcm$readiness$ready)
  expect_identical(t_pcm$n_free_par, f_pcm$n_free_par)
  expect_equal(as.numeric(logLik(t_pcm)), as.numeric(logLik(f_pcm)), tolerance = 1e-8)
  expect_equal(t_pcm$facets$Estimate, f_pcm$facets$Estimate, tolerance = 1e-6)
  expect_equal(t_pcm$steps$Estimate, f_pcm$steps$Estimate, tolerance = 1e-6)
  expect_equal(t_pcm$facets$ModelSE, f_pcm$facets$ModelSE, tolerance = 1e-5)
  expect_equal(t_pcm$facets$SandwichSE, f_pcm$facets$SandwichSE, tolerance = 1e-5)

  anc <- data.frame(Facet = "Rater", Level = c("R01", "R02"), Anchor = c(-0.2, 0.2),
                    stringsAsFactors = FALSE)
  t_anc <- fit_mfrm_testlet(
    d, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", model = "RSM", anchors = anc,
    quad_points = 21L, inner_quad_points = 11L, verify_quadrature = FALSE
  )
  expect_equal(subset(t_anc$facets, Facet == "Rater" & Level %in% c("R01", "R02"))$Estimate,
               c(-0.2, 0.2), tolerance = 1e-12)
  c_fix <- mfrm_contrasts(t_anc, list(fixed_pair = c(R01 = 1, R02 = -1),
                                      free_pair = c(R03 = 1, R01 = -1)), facet = "Rater")
  expect_identical(c_fix$estimates$Status, c("fixed_by_design", "provided"))
  expect_true(is.na(c_fix$estimates$SE[1L]) && is.finite(c_fix$estimates$SE[2L]))

  d_na <- d
  d_na$Score[1L] <- NA
  expect_error(
    fit_mfrm_testlet(d_na, "Person", "Rater", c("Rater", "Criterion"), "Score", missing = "fail"),
    "incomplete row"
  )
  t_na <- fit_mfrm_testlet(d_na, "Person", "Rater", c("Rater", "Criterion"), "Score",
                           missing = "omit", quad_points = 15L, inner_quad_points = 9L,
                           verify_quadrature = FALSE)
  expect_equal(nobs(t_na), nrow(d) - 1L)
})

test_that("1-stage testlet RSM de-attenuates rater contrasts, restores person intervals, and supports S3 methods", {
  set.seed(2026041)
  P <- 180L
  persons <- sprintf("P%03d", seq_len(P))
  raters <- c("R1", "R2", "R3", "R4")
  criteria <- paste0("C", 1:5)
  theta_true <- stats::rnorm(P, mean = 0.1, sd = 1.0)
  names(theta_true) <- persons
  beta_r <- c(R1 = 0.50, R2 = -0.30, R3 = 0.10, R4 = -0.30)
  beta_c <- c(C1 = -0.40, C2 = -0.20, C3 = 0.00, C4 = 0.20, C5 = 0.40)
  steps_true <- c(-1.1, 0.0, 1.1)
  cum_steps <- c(0, cumsum(steps_true))
  sd_halo <- 0.90

  grid <- expand.grid(Person = persons, Rater = raters, Criterion = criteria,
                      KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
  pr_key <- paste(grid$Person, grid$Rater, sep = ":")
  u_keys <- unique(pr_key)
  u_halo <- stats::setNames(stats::rnorm(length(u_keys), 0, sd_halo), u_keys)

  eta <- theta_true[grid$Person] + u_halo[pr_key] - beta_r[grid$Rater] - beta_c[grid$Criterion]
  logits <- outer(eta, 0:3) - matrix(cum_steps, nrow(grid), 4L, byrow = TRUE)
  probs <- exp(logits - apply(logits, 1L, max))
  probs <- probs / rowSums(probs)
  u_unif <- stats::runif(nrow(grid))
  grid$Score <- 1L + rowSums(u_unif > t(apply(probs, 1L, cumsum))[, 1:3])

  is_held <- grid$Person %in% persons[1:30] & grid$Rater == "R4"
  train <- grid[!is_held, ]
  held  <- grid[is_held, ]

  fit_ord <- fit_mfrm_testlet(
    train, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", model = "RSM", fixed_testlet_variance = 0,
    quad_points = 31L, inner_quad_points = 15L, verify_quadrature = FALSE
  )
  fit_tst <- fit_mfrm_testlet(
    train, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", model = "RSM",
    quad_points = 31L, inner_quad_points = 15L, verify_quadrature = TRUE
  )

  expect_true(fit_tst$readiness$ready)
  expect_true(fit_tst$checks$QuadratureStable)
  expect_gt(as.numeric(logLik(fit_tst)) - as.numeric(logLik(fit_ord)), 80)
  expect_lt(AIC(fit_tst), AIC(fit_ord))
  expect_gt(fit_tst$testlet_variance[["Rater"]], 0.45)
  expect_lt(fit_tst$testlet_variance[["Rater"]], 1.35)

  # Rater contrast R1 - R2 (true = 0.80): testlet MML corrects downward attenuation of additive MML
  c_ord <- mfrm_contrasts(fit_ord, list(r12 = c(R1 = 1, R2 = -1)), facet = "Rater")$estimates
  c_tst <- mfrm_contrasts(fit_tst, list(r12 = c(R1 = 1, R2 = -1)), facet = "Rater",
                          se_type = "sandwich")$estimates
  expect_gt(c_tst$Estimate, c_ord$Estimate + 0.10)
  expect_lt(abs(c_tst$Estimate - 0.80), abs(c_ord$Estimate - 0.80))
  expect_identical(c_tst$Status, "provided")

  # Person posterior intervals widen and substantially improve empirical 95% coverage
  expect_gt(mean(fit_tst$person$SD), mean(fit_ord$person$SD) * 1.25)
  cov_ord <- mean(fit_ord$person$Lower <= theta_true[fit_ord$person$Person] &
                  theta_true[fit_ord$person$Person] <= fit_ord$person$Upper)
  cov_tst <- mean(fit_tst$person$Lower <= theta_true[fit_tst$person$Person] &
                  theta_true[fit_tst$person$Person] <= fit_tst$person$Upper)
  expect_gt(cov_tst, cov_ord + 0.10)

  # S3 extractors & genuine held-out block prediction
  expect_match(paste(capture.output(print(fit_tst)), collapse = "\n"), "Person -> Rater")
  sm <- summary(fit_tst, se_type = "sandwich")
  expect_match(paste(capture.output(print(sm)), collapse = "\n"), "Variance components")
  expect_true(all(is.finite(coef(fit_tst, type = "all"))))
  expect_equal(dim(vcov(fit_tst, facet = "Rater", se_type = "sandwich")), c(4L, 4L))
  expect_equal(nrow(confint(fit_tst, parm = "variance")), 3L)
  expect_identical(nrow(as.data.frame(fit_tst, component = "person")), P)

  fair_df <- predict(fit_tst, type = "fair_score")
  expect_true(all(fair_df$Lower <= fair_df$Estimate & fair_df$Estimate <= fair_df$Upper))
  expect_true(all(fair_df$Estimate >= 1 & fair_df$Estimate <= 4))

  p_new <- predict(fit_tst, newdata = held, type = "person")
  lp_tst <- predict(fit_tst, newdata = held, type = "log_predictive")
  lp_ord <- predict(fit_ord, newdata = held, type = "log_predictive")
  expect_equal(nrow(p_new), 30L)
  expect_equal(nrow(lp_tst), 30L)
  expect_gt(sum(lp_tst$LogPredictive), sum(lp_ord$LogPredictive) + 3)
})

test_that("2-stage hierarchical testlet RSM/PCM and mfrm_testlet_batch_fit recover nested variances", {
  set.seed(2026042)
  P <- 60L
  persons <- sprintf("P%02d", seq_len(P))
  tasks <- c("T1", "T2", "T3")
  raters <- c("R1", "R2", "R3")
  criteria <- c("C1", "C2", "C3", "C4")

  grid <- expand.grid(Person = persons, Task = tasks, Rater = raters, Criterion = criteria,
                      KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
  theta_p <- stats::setNames(stats::rnorm(P, 0, 0.9), persons)
  beta_t <- c(T1 = -0.25, T2 = 0.00, T3 = 0.25)
  beta_r <- c(R1 = 0.30, R2 = 0.00, R3 = -0.30)
  beta_c <- c(C1 = -0.30, C2 = -0.10, C3 = 0.10, C4 = 0.30)
  steps_c <- list(
    C1 = c(-1.0, 0.0, 1.0),
    C2 = c(-0.6, 0.0, 0.6),
    C3 = c(-1.2, 0.0, 1.2),
    C4 = c(-0.8, 0.0, 0.8)
  )

  sim_one <- function() {
    pt_key <- paste(grid$Person, grid$Task, sep = ":")
    ptr_key <- paste(grid$Person, grid$Task, grid$Rater, sep = ":")
    u_pt <- stats::setNames(stats::rnorm(length(unique(pt_key)), 0, 0.70), unique(pt_key))
    u_ptr <- stats::setNames(stats::rnorm(length(unique(ptr_key)), 0, 0.80), unique(ptr_key))
    eta <- theta_p[grid$Person] + u_pt[pt_key] + u_ptr[ptr_key] -
      beta_t[grid$Task] - beta_r[grid$Rater] - beta_c[grid$Criterion]
    y <- integer(nrow(grid))
    for (cr in criteria) {
      ix <- which(grid$Criterion == cr)
      cs <- c(0, cumsum(steps_c[[cr]]))
      lg <- outer(eta[ix], 0:3) - matrix(cs, length(ix), 4L, byrow = TRUE)
      pr <- exp(lg - apply(lg, 1L, max))
      pr <- pr / rowSums(pr)
      y[ix] <- 1L + rowSums(stats::runif(length(ix)) > t(apply(pr, 1L, cumsum))[, 1:3])
    }
    y
  }

  smat <- cbind(sim_one(), sim_one())
  grid$Score <- smat[, 1L]

  fit_2s_rsm <- fit_mfrm_testlet(
    grid, person = "Person", testlet = c("Task", "Rater"),
    facets = c("Task", "Rater", "Criterion"), score = "Score", model = "RSM",
    quad_points = 21L, inner_quad_points = 11L, leaf_quad_points = 11L,
    verify_quadrature = FALSE
  )
  fit_1s_rsm <- fit_mfrm_testlet(
    grid, person = "Person", testlet = c("Task", "Rater"),
    facets = c("Task", "Rater", "Criterion"), score = "Score", model = "RSM",
    fixed_testlet_variance = c(NA_real_, 0),
    quad_points = 21L, inner_quad_points = 11L, leaf_quad_points = 11L,
    verify_quadrature = FALSE
  )
  expect_true(fit_2s_rsm$readiness$ready)
  expect_gt(fit_2s_rsm$testlet_variance[["Task"]], 0.20)
  expect_gt(fit_2s_rsm$testlet_variance[["Task:Rater"]], 0.30)
  expect_gt(as.numeric(logLik(fit_2s_rsm)) - as.numeric(logLik(fit_1s_rsm)), 15)

  fit_2s_pcm <- fit_mfrm_testlet(
    grid, person = "Person", testlet = c("Task", "Rater"),
    facets = c("Task", "Rater", "Criterion"), score = "Score",
    model = "PCM", step_facet = "Criterion",
    quad_points = 21L, inner_quad_points = 11L, leaf_quad_points = 11L,
    verify_quadrature = FALSE
  )
  expect_true(fit_2s_pcm$readiness$ready)
  expect_equal(nrow(fit_2s_pcm$steps), 12L)

  batch_fits <- mfrm_testlet_batch_fit(
    grid, score_matrix = smat, person = "Person", testlet = c("Task", "Rater"),
    facets = c("Task", "Rater", "Criterion"), score = "Score", model = "RSM",
    quad_points = 21L, inner_quad_points = 11L, leaf_quad_points = 11L,
    verify_quadrature = FALSE
  )
  expect_length(batch_fits, 2L)
  expect_true(all(vapply(batch_fits, function(f) isTRUE(f$readiness$ready), logical(1))))
  expect_equal(batch_fits[[1L]]$loglik, fit_2s_rsm$loglik, tolerance = 1e-6)
  expect_equal(batch_fits[[1L]]$facets$Estimate, fit_2s_rsm$facets$Estimate, tolerance = 1e-4)
})
