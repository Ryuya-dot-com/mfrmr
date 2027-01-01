test_that("zero-variance testlet MML matches fit_mfrm MML for RSM, PCM, and anchors", {
  d <- load_mfrmr_data("example_core")

  f_rsm <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                    model = "RSM", method = "MML")
  q_rsm <- tail(f_rsm$quadrature_check$orders, 1L)
  t_rsm <- fit_mfrm_testlet(
    d, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", model = "RSM", fixed_testlet_variance = 0,
    quad_points = q_rsm, verify_quadrature = TRUE
  )
  w <- list(r1_minus_r2 = c(R01 = 1, R02 = -1))
  sm <- summary(t_rsm, facet_contrasts = w, contrast_facet = "Rater",
                level = .90, se_type = "sandwich", response_id = "Person")
  direct <- mfrm_contrasts(t_rsm, w, "Rater", level = .90, se_type = "sandwich", response_id = "Person")
  expect_identical(sm$contrasts, direct)
  classified <- summary(t_rsm, facet_contrasts = w, contrast_facet = "Rater", level = .90,
                        se_type = "sandwich", response_id = "Person", tolerance = .30)$contrasts
  expect_identical(classified$estimates, summary(direct, tolerance = .30))
  expect_identical(vcov(sm$contrasts), direct$covariance)
  expect_output(print(sm), "r1_minus_r2")
  expect_equal(sm$facets$ConfidenceLevel, rep(.9, nrow(sm$facets)))
  expect_warning(
    expect_identical(summary(t_rsm, level = .90), summary(t_rsm, conf.level = .90)),
    class = "mfrm_deprecated_arg"
  )
  expect_warning(
    expect_error(summary(t_rsm, level = .80, conf.level = .90), "same value"),
    class = "mfrm_deprecated_arg"
  )
  expect_error(summary(t_rsm, facet_contrats_typo = w), "empty")
  expect_error(vcov(t_rsm, facet_contrasts = w), "empty")
  expect_true(t_rsm$readiness$ready)
  expect_identical(t_rsm$n_free_par, f_rsm$n_free_par)
  expect_identical(nobs(t_rsm), nobs(f_rsm))
  expect_equal(as.numeric(logLik(t_rsm)), as.numeric(logLik(f_rsm)), tolerance = 1e-8)
  expect_equal(AIC(t_rsm), AIC(f_rsm), tolerance = 1e-7)
  expect_equal(anova(f_rsm, t_rsm, nested = FALSE)$LRTBasis[2L], "not_requested")
  expect_equal(anova(t_rsm, f_rsm, nested = FALSE)$LRTBasis[2L], "not_requested")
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
    fixed_testlet_variance = 0, quad_points = q_pcm, verify_quadrature = TRUE
  )
  expect_true(t_pcm$readiness$ready)
  expect_lt(compare_mfrm(f_pcm, t_pcm)$score_summary$MaxAbsChange, 1e-5)
  expect_error(compare_mfrm(f_rsm, t_pcm), "same unpenalized")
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
    quad_points = 21L, inner_quad_points = 11L, verify_quadrature = TRUE
  )
  expect_equal(subset(t_anc$facets, Facet == "Rater" & Level %in% c("R01", "R02"))$Estimate,
               c(-0.2, 0.2), tolerance = 1e-12)
  c_fix <- mfrm_contrasts(t_anc, list(fixed_pair = c(R01 = 1, R02 = -1),
                                      free_pair = c(R03 = 1, R01 = -1)), facet = "Rater")
  expect_identical(c_fix$estimates$Status, c("fixed_by_design", "provided"))
  expect_true(is.na(c_fix$estimates$SE[1L]) && is.finite(c_fix$estimates$SE[2L]))
  f_anc <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML", anchors = anc)
  anchored <- compare_mfrm(f_anc, t_anc, facet_contrasts = w, tolerance = .3)
  expect_identical(anchored$contrasts$SecondStatus, "fixed_by_design")
  expect_true(is.na(anchored$contrasts$DecisionChanged))
  expect_error(compare_mfrm(f_anc, t_rsm), "identical anchors")

  d_na <- d
  d_na$Score[1L] <- NA
  expect_error(
    fit_mfrm_testlet(d_na, "Person", "Rater", c("Rater", "Criterion"), "Score", missing = "error"),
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
    quad_points = 31L, inner_quad_points = 15L, verify_quadrature = TRUE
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
    verify_quadrature = TRUE
  )
  fit_1s_rsm <- fit_mfrm_testlet(
    grid, person = "Person", testlet = c("Task", "Rater"),
    facets = c("Task", "Rater", "Criterion"), score = "Score", model = "RSM",
    fixed_testlet_variance = c(NA_real_, 0),
    quad_points = 21L, inner_quad_points = 11L, leaf_quad_points = 11L,
    verify_quadrature = TRUE
  )
  expect_true(fit_2s_rsm$readiness$ready)
  observed <- check_mfrm_testlet_design(grid, testlet = c("Task", "Rater"),
    facets = c("Task", "Rater", "Criterion"))
  expect_identical(observed$stages, summary(fit_2s_rsm)$block_design)
  expect_true(all(observed$stages$DeepestPairs > 0))
  two <- plot(fit_2s_rsm, facet = "Rater")$data
  expect_equal(two$Blocks[2:3], observed$stages$Blocks)
  expect_equal(two$RepeatedBlocks[2:3], observed$stages$RepeatedBlocks)
  expect_identical(two$Status[1:3], summary(fit_2s_rsm)$variance_intervals$Status)
  expect_identical(summary(fit_1s_rsm)$variance_intervals$Fixed, c(FALSE, FALSE, TRUE))
  expect_equal(two$Term[2:3], c("Within person / Task", "Within person / Task:Rater"))
  expect_equal(two$Estimate[2:3], unname(fit_2s_rsm$testlet_variance))
  expect_equal(plot(fit_1s_rsm)$data$Status[3], "Fixed by constraint")
  expect_gt(fit_2s_rsm$testlet_variance[["Task"]], 0.20)
  expect_gt(fit_2s_rsm$testlet_variance[["Task:Rater"]], 0.30)
  expect_gt(as.numeric(logLik(fit_2s_rsm)) - as.numeric(logLik(fit_1s_rsm)), 15)

  fit_2s_pcm <- fit_mfrm_testlet(
    grid, person = "Person", testlet = c("Task", "Rater"),
    facets = c("Task", "Rater", "Criterion"), score = "Score",
    model = "PCM", step_facet = "Criterion",
    quad_points = 21L, inner_quad_points = 11L, leaf_quad_points = 11L,
    verify_quadrature = TRUE
  )
  expect_true(fit_2s_pcm$readiness$ready)
  expect_equal(nrow(fit_2s_pcm$steps), 12L)

  batch_fits <- mfrm_testlet_batch_fit(
    grid, score_matrix = smat, person = "Person", testlet = c("Task", "Rater"),
    facets = c("Task", "Rater", "Criterion"), score = "Score", model = "RSM",
    quad_points = 21L, inner_quad_points = 11L, leaf_quad_points = 11L,
    verify_quadrature = TRUE
  )
  expect_length(batch_fits, 2L)
  expect_true(all(vapply(batch_fits, function(f) isTRUE(f$readiness$ready), logical(1))))
  expect_equal(batch_fits[[1L]]$loglik, fit_2s_rsm$loglik, tolerance = 1e-6)
  expect_equal(batch_fits[[1L]]$facets$Estimate, fit_2s_rsm$facets$Estimate, tolerance = 1e-4)
})

test_that("Gate T1: predict() newdata fair_score and exact conditional log_predictive sum to 1", {
  set.seed(2026043)
  # 1-stage & 2-stage small rubric (categories 0..2, 2 criteria => 3^2 = 9 patterns per sub-block)
  persons <- sprintf("P%02d", 1:24)
  grid <- expand.grid(
    Person = persons,
    Task = c("T1", "T2"),
    Rater = c("R1", "R2"),
    Criterion = c("C1", "C2"),
    KEEP.OUT.ATTRS = FALSE,
    stringsAsFactors = FALSE
  )
  th <- stats::setNames(stats::rnorm(length(persons), 0, 0.8), persons)
  u_pt <- stats::rnorm(length(persons) * 2L, 0, 0.5)
  names(u_pt) <- as.vector(outer(persons, c("T1", "T2"), paste, sep = ":"))
  u_ptr <- stats::rnorm(length(persons) * 4L, 0, 0.6)
  names(u_ptr) <- as.vector(outer(names(u_pt), c("R1", "R2"), paste, sep = ":"))
  b_t <- c(T1 = -0.2, T2 = 0.2)
  b_r <- c(R1 = 0.3, R2 = -0.3)
  b_c <- c(C1 = -0.25, C2 = 0.25)
  cs <- c(0, -0.5, 0.0)
  eta <- th[grid$Person] + u_pt[paste(grid$Person, grid$Task, sep = ":")] +
    u_ptr[paste(grid$Person, grid$Task, grid$Rater, sep = ":")] -
    b_t[grid$Task] - b_r[grid$Rater] - b_c[grid$Criterion]
  lg <- outer(eta, 0:2) - matrix(cs, nrow(grid), 3L, byrow = TRUE)
  pr <- exp(lg - apply(lg, 1L, max))
  pr <- pr / rowSums(pr)
  grid$Score <- rowSums(stats::runif(nrow(grid)) > t(apply(pr, 1L, cumsum))[, 1:2])

  # Hold out P01's second rater (R2) on T2 to test 2-stage conditional prediction within an observed Task!
  held_mask <- grid$Person == "P01" & grid$Task == "T2" & grid$Rater == "R2"
  train <- grid[!held_mask, , drop = FALSE]

  fit_2s <- fit_mfrm_testlet(
    train, person = "Person", testlet = c("Task", "Rater"),
    facets = c("Task", "Rater", "Criterion"), score = "Score", model = "RSM",
    quad_points = 15L, inner_quad_points = 9L, leaf_quad_points = 9L,
    verify_quadrature = TRUE
  )
  expect_true(fit_2s$readiness$ready)

  # 1. newdata = train recovers fitted person EAP/SD and fair_score exactly
  p_replay <- predict(fit_2s, newdata = train, type = "person")
  p_replay <- p_replay[match(fit_2s$person$Person, p_replay$Person), ]
  expect_equal(p_replay$Estimate, fit_2s$person$Estimate, tolerance = 1e-12)
  expect_equal(p_replay$SD, fit_2s$person$SD, tolerance = 1e-12)

  f_in <- predict(fit_2s, type = "fair_score")
  f_replay <- predict(fit_2s, newdata = train, type = "fair_score")
  f_replay <- f_replay[match(f_in$Person, f_replay$Person), ]
  expect_equal(f_replay$Estimate, f_in$Estimate, tolerance = 1e-12)
  expect_equal(f_replay$Lower, f_in$Lower, tolerance = 1e-12)
  expect_equal(f_replay$Upper, f_in$Upper, tolerance = 1e-12)
  expect_true("ObsCount" %in% names(f_replay))

  plan_df <- data.frame(
    Task = c("T1", "T2"),
    Rater = c("R1", "R2"),
    Criterion = c("C1", "C2"),
    Weight = c(1, 3),
    stringsAsFactors = FALSE
  )
  f_plan <- predict(fit_2s, newdata = grid[held_mask, ], type = "fair_score", reference_plan = plan_df)
  expect_equal(nrow(f_plan), 1L)
  expect_true(all(f_plan$Lower <= f_plan$Estimate & f_plan$Estimate <= f_plan$Upper))
  expect_true(f_plan$Estimate >= 0 && f_plan$Estimate <= 2)

  # 2. Enumerate all 3^2 = 9 score patterns for P01's held-out (T2, R2) sub-block
  pats <- as.matrix(expand.grid(0:2, 0:2))
  lp_known <- numeric(nrow(pats))
  lp_unseen <- numeric(nrow(pats))
  base_block <- grid[held_mask, , drop = FALSE]
  base_block <- base_block[order(base_block$Criterion), , drop = FALSE]
  for (i in seq_len(nrow(pats))) {
    nd_k <- base_block
    nd_k$Score <- as.integer(pats[i, ])
    res_k <- predict(fit_2s, newdata = nd_k, type = "log_predictive")
    expect_true(res_k$InCalibration)
    lp_known[i] <- res_k$LogPredictive

    nd_u <- nd_k
    nd_u$Person <- "NEW_P99"
    res_u <- predict(fit_2s, newdata = nd_u, type = "log_predictive")
    expect_false(res_u$InCalibration)
    lp_unseen[i] <- res_u$LogPredictive
  }
  expect_equal(sum(exp(lp_known)), 1.0, tolerance = 1e-12)
  expect_equal(sum(exp(lp_unseen)), 1.0, tolerance = 1e-12)
})

test_that("Gate T1: anchors, duplicates, weights, response_id, connectivity, step bounds, and downstream guards", {
  d <- load_mfrmr_data("example_core")

  # 1. Unmatched anchors: error by default, withheld under warn
  anc_bad_facet <- data.frame(Facet = "NoSuchFacet", Level = "X", Anchor = 0, stringsAsFactors = FALSE)
  expect_error(
    fit_mfrm_testlet(d, "Person", "Rater", c("Rater", "Criterion"), "Score", anchors = anc_bad_facet),
    "not in `facets`"
  )
  anc_unobs <- data.frame(Facet = "Rater", Level = "R99", Anchor = 0.0, stringsAsFactors = FALSE)
  expect_error(
    fit_mfrm_testlet(d, "Person", "Rater", c("Rater", "Criterion"), "Score", anchors = anc_unobs),
    "Unmatched anchor in retained ratings"
  )
  expect_warning(
    fit_warn_anc <- fit_mfrm_testlet(
      d, "Person", "Rater", c("Rater", "Criterion"), "Score",
      anchors = anc_unobs, on_unmatched_anchor = "warn",
      quad_points = 11L, inner_quad_points = 7L, verify_quadrature = FALSE
    ),
    "Unmatched anchor"
  )
  expect_false(fit_warn_anc$readiness$ready)
  expect_true("unmatched_anchor" %in% fit_warn_anc$readiness$reason_codes)

  # 2. Duplicate cells and nonunit weights
  d_dup <- rbind(d, d[1:2, ])
  expect_warning(
    fit_dup_rev <- fit_mfrm_testlet(
      d_dup, "Person", "Rater", c("Rater", "Criterion"), "Score",
      quad_points = 15L, inner_quad_points = 9L, verify_quadrature = FALSE
    ),
    "Repeated rating cells"
  )
  expect_false(fit_dup_rev$readiness$ready)
  expect_true("repeated_rating_cells_require_review" %in% fit_dup_rev$readiness$reason_codes)

  fit_dup_ind <- fit_mfrm_testlet(
    d_dup, "Person", "Rater", c("Rater", "Criterion"), "Score",
    repeated_ratings = "independent",
    quad_points = 15L, inner_quad_points = 9L, verify_quadrature = TRUE
  )
  expect_true(fit_dup_ind$readiness$ready)

  d_wt <- d
  d_wt$W <- rep(1.0, nrow(d_wt))
  d_wt$W[1:5] <- 1.5
  fit_wt <- fit_mfrm_testlet(
    d_wt, "Person", "Rater", c("Rater", "Criterion"), "Score", weight = "W",
    quad_points = 15L, inner_quad_points = 9L, verify_quadrature = FALSE
  )
  expect_false(fit_wt$readiness$ready)
  expect_true("nonunit_observation_weights_inference_unvalidated" %in% fit_wt$readiness$reason_codes)
  expect_true(all(is.na(fit_wt$facets$ModelSE)))
  expect_error(vcov(fit_wt), "Covariance matrix is unavailable|Non-unit observation weights")

  # 3. Non-model response_id preserved in retained_data + blank response_id normalized to NA
  d_resp <- d
  d_resp$EssayID <- paste0("E_", d_resp$Person)
  fit_resp <- fit_mfrm_testlet(
    d_resp, "Person", "Rater", c("Rater", "Criterion"), "Score",
    quad_points = 15L, inner_quad_points = 9L, verify_quadrature = FALSE
  )
  r_lvs <- fit_resp$facets$Level[fit_resp$facets$Facet == "Rater"]
  con_spec <- list(r12 = stats::setNames(c(1, -1), r_lvs[1:2]))
  c_ok <- mfrm_contrasts(fit_resp, con_spec, facet = "Rater", response_id = "EssayID")$estimates
  expect_equal(c_ok$SharedResponses, c_ok$SharedPersons)

  d_resp_blank <- d_resp
  d_resp_blank$EssayID[d_resp_blank$Rater == r_lvs[1L]][1L] <- "   "
  fit_resp_blank <- fit_mfrm_testlet(
    d_resp_blank, "Person", "Rater", c("Rater", "Criterion"), "Score",
    quad_points = 15L, inner_quad_points = 9L, verify_quadrature = FALSE
  )
  c_blank <- mfrm_contrasts(fit_resp_blank, con_spec, facet = "Rater", response_id = "EssayID")$estimates
  expect_true(is.na(c_blank$SharedResponses))

  # 4. Disconnected / population-linked design and PCM unobserved step category
  set.seed(2026044)
  d_disc <- rbind(
    expand.grid(Person = paste0("A", 1:10), Rater = c("R1", "R2"), Occ = c("O1", "O2"), stringsAsFactors = FALSE),
    expand.grid(Person = paste0("B", 1:10), Rater = c("R3", "R4"), Occ = c("O3", "O4"), stringsAsFactors = FALSE)
  )
  d_disc$Score <- sample(0:2, nrow(d_disc), replace = TRUE)
  expect_warning(
    fit_disc <- fit_mfrm_testlet(
      d_disc, person = "Person", testlet = "Rater", facets = "Rater", score = "Score",
      repeated_ratings = "independent",
      quad_points = 11L, inner_quad_points = 7L, verify_quadrature = FALSE
    ),
    "Disconnected rating design"
  )
  expect_false(fit_disc$readiness$ready)
  expect_true("disconnected_design" %in% fit_disc$readiness$reason_codes)
  c_disc <- mfrm_contrasts(fit_disc, list(ab = c(R1 = 1, R3 = -1)), facet = "Rater")$estimates
  expect_identical(c_disc$Status, "cross_subset_link_unverified")
  expect_true(is.na(c_disc$Estimate) && is.na(c_disc$SE))

  # PCM unobserved category in direct and batch fits
  d_pcm_gap <- d
  cr_first <- sort(unique(d$Criterion))[1L]
  s_max <- max(d$Score)
  s_min <- min(d$Score)
  d_pcm_gap$Score[d_pcm_gap$Criterion == cr_first & d_pcm_gap$Score == s_max] <- s_min
  fit_gap <- fit_mfrm_testlet(
    d_pcm_gap, "Person", "Rater", c("Rater", "Criterion"), "Score",
    model = "PCM", step_facet = "Criterion", rating_min = s_min, rating_max = s_max,
    quad_points = 11L, inner_quad_points = 7L, verify_quadrature = FALSE
  )
  expect_false(fit_gap$readiness$ready)
  expect_true("unobserved_step_category" %in% fit_gap$readiness$reason_codes)

  smat_gap <- cbind(d$Score, d_pcm_gap$Score)
  bf_gap <- mfrm_testlet_batch_fit(
    d, score_matrix = smat_gap, person = "Person", testlet = "Rater",
    facets = c("Rater", "Criterion"), score = "Score", model = "PCM", step_facet = "Criterion",
    rating_min = s_min, rating_max = s_max, quad_points = 15L, inner_quad_points = 9L
  )
  expect_true(bf_gap[[1L]]$readiness$ready)
  expect_false(bf_gap[[2L]]$readiness$ready)
  expect_true("unobserved_step_category" %in% bf_gap[[2L]]$readiness$reason_codes)

  # 5. Downstream class guards, frozen bundle parity & anova() boundary awareness
  expect_error(diagnose_mfrm(fit_resp), "mfrm_testlet")
  tb_unv <- mfrm_calibration_bundle(fit_resp, "testlet-unverified")
  expect_s3_class(tb_unv, "mfrm_calibration_bundle")
  sub_d <- d[d$Person %in% fit_resp$person$Person[1:2], ]
  ts_unv <- score_mfrm_bundle(tb_unv, sub_d)
  expect_true(all(is.na(ts_unv$scores$Estimate)))
  expect_true(all(grepl("calibration_not_ready", ts_unv$scores$Status)))

  fit_0 <- fit_mfrm_testlet(
    d, "Person", "Rater", c("Rater", "Criterion"), "Score",
    model = "RSM", fixed_testlet_variance = 0,
    quad_points = 15L, inner_quad_points = 9L, verify_quadrature = TRUE
  )
  fit_1_rsm <- fit_mfrm_testlet(
    d, "Person", "Rater", c("Rater", "Criterion"), "Score",
    model = "RSM", quad_points = 15L, inner_quad_points = 9L, verify_quadrature = TRUE
  )
  tb <- mfrm_calibration_bundle(fit_1_rsm, "testlet-v1")
  ts <- score_mfrm_bundle(tb, sub_d)
  pr_ref <- predict(fit_1_rsm, newdata = sub_d, type = "person")
  pr_ref <- pr_ref[match(ts$scores$Person, pr_ref$Person), ]
  expect_equal(ts$scores$Estimate, pr_ref$Estimate, tolerance = 1e-12)
  expect_equal(ts$scores$SE, pr_ref$SD, tolerance = 1e-12)
  fit_1_pcm <- fit_mfrm_testlet(
    d, "Person", "Rater", c("Rater", "Criterion"), "Score",
    model = "PCM", step_facet = "Criterion",
    quad_points = 15L, inner_quad_points = 9L, verify_quadrature = TRUE
  )
  expect_error(anova(fit_1_rsm, fit_gap), "same retained rating observations")
  shuffled <- fit_1_pcm
  i <- rev(seq_len(shuffled$n_obs))
  shuffled$prep$retained_data <- shuffled$prep$retained_data[i, , drop = FALSE]
  shuffled$prep$w_vec <- shuffled$prep$w_vec[i]
  expect_equal(anova(fit_1_rsm, shuffled)$LRStat, anova(fit_1_rsm, fit_1_pcm)$LRStat)

  av <- anova(fit_0, fit_1_rsm, fit_1_pcm)
  expect_equal(nrow(av), 3L)
  expect_identical(av$LRTBasis[2L], "variance_boundary_self_liang_1987")
  expect_true(is.na(av$PValue[2L]))
  expect_identical(av$LRTBasis[3L], "interior_chi_square")
  expect_true(is.finite(av$PValue[3L]))
})

test_that("refined quadrature can reopen an estimated zero variance but respects a fixed zero", {
    # Small positive optimum missed when a boundary from the initial grid is held fixed.
    set.seed(910646, kind = "Mersenne-Twister", normal.kind = "Inversion")
    i <- rep(1:60, each = 16)
    j <- rep(rep(1:4, each = 4), 60)
    k <- rep(1:4, 240)
    eta <- rnorm(60)[i] + .35 * rnorm(240)[(i - 1) * 4 + j] -
        c(-.6, -.2, .2, .6)[j] - c(-.3, -.1, .1, .3)[k]
    invisible(rnorm(60)) # Preserve the second-skill draws from the simulation.
    weights <- cbind(1, exp(eta + 1), exp(2 * eta + 1), exp(3 * eta))
    u <- runif(length(i)) * rowSums(weights)
    score <- (u >= 1) + (u >= 1 + weights[, 2]) + (u >= rowSums(weights[, 1:3]))
    pairs <- combn(1:4, 2)[, rep(1:6, 10)]
    d <- data.frame(Person = paste0("p", i), Rater = paste0("r", j),
                    Criterion = LETTERS[k], Score = score)[j == pairs[1, i] | j == pairs[2, i], ]
    refit <- function(q, fixed = NULL)
        fit_mfrm_testlet(d, "Person", "Rater", c("Rater", "Criterion"), "Score",
                         rating_min = 0, rating_max = 3, quad_points = q, inner_quad_points = 15L,
                         fixed_testlet_variance = fixed, verify_quadrature = TRUE)
    coarse <- refit(31L)
    fine <- refit(63L)
    constrained <- refit(31L, 0)
    expect_true(coarse$readiness$ready && fine$readiness$ready)
    expect_gt(coarse$testlet_variance[1], .001)
    expect_lt(abs(coarse$testlet_variance[1] - fine$testlet_variance[1]), 1e-6)
    expect_equal(coarse$person$Estimate, fine$person$Estimate, tolerance = 1e-5)
    expect_equal(unname(constrained$testlet_variance), 0)
    expect_gt(coarse$loglik, constrained$loglik)
})

test_that("a free rater variance can leave zero on the last quadrature refinement", {
  # Simulated panel. At 243 ability nodes the right derivative at zero is +5.40.
  scores <- c("21111211", "32322231", "33333333", "10200000", "30103123", "32203103",
              "32333122", "33333232", "10101021", "32113230", "32223233", "10001000",
              "32333333", "20112100", "32212221", "21222022", "22122131", "10100000",
              "33213221", "11000000", "33333122", "33333333", "00201000", "33233221",
              "33333332", "01212000", "22202111", "32322231", "22112032", "31111212",
              "31222132", "00000000", "20212110", "21222121", "21101100", "32222000")
  pairs <- combn(4, 2)[, rep(1:6, each = 3, times = 2)]
  d <- data.frame(Person = rep(sprintf("P%02d", 1:36), each = 8),
                  Rater = paste0("R", rep(as.vector(pairs), each = 4)),
                  Criterion = rep(LETTERS[1:4], 72), Group = rep(c("A", "B"), each = 144),
                  Score = as.integer(unlist(strsplit(scores, ""))))
  linked <- fit_mfrm_testlet(d, testlet = "Rater", facets = c("Rater", "Criterion", "Group"),
                             rating_min = 0, rating_max = 3, quad_points = 31L, inner_quad_points = 15L)
  expect_true(linked$checks$NumericalReady)
  expect_identical(linked$readiness$reason_codes, "population_assumption_linked")
  expect_true(all(is.na(linked$person$Estimate)))

  # Separate fixture with one score changed and no between-person facet.
  d$Score[1] <- 3L
  fit <- function(q, fixed = NULL)
    fit_mfrm_testlet(d, testlet = "Rater", facets = c("Rater", "Criterion"),
                     rating_min = 0, rating_max = 3, quad_points = q, inner_quad_points = 15L,
                     fixed_testlet_variance = fixed)
  coarse <- fit(31L)
  fine <- fit(63L)
  fixed <- fit(31L, 0)
  expect_true(coarse$readiness$ready && fine$readiness$ready)
  expect_lt(coarse$checks$MaxProjectedGradient, 5e-4)
  expect_gt(coarse$testlet_variance[1], .13)
  expect_lt(abs(coarse$testlet_variance[1] - fine$testlet_variance[1]), 1e-4)
  expect_lt(abs(coarse$loglik - fine$loglik), 1e-5)
  expect_equal(coarse$person$Estimate, fine$person$Estimate, tolerance = 1e-4)
  expect_equal(unname(fixed$testlet_variance), 0)
  expect_gt(coarse$loglik, fixed$loglik + .25)
})

test_that("person variance can leave zero on the last quadrature refinement", {
  set.seed(32, kind = "Mersenne-Twister", normal.kind = "Inversion")
  d <- expand.grid(Criterion = LETTERS[1:3], Rater = c("A", "B"), Person = 1:16)
  p <- plogis(rep(rnorm(32, 0, 1.65), each = 3) + c(-.5, 0, .5))
  d$Score <- rbinom(nrow(d), 2, p)
  fit <- function(q, fixed = NULL)
    fit_mfrm_testlet(d, testlet = "Rater", facets = c("Rater", "Criterion"),
                     inner_quad_points = q, fixed_person_variance = fixed)
  coarse <- fit(7L)
  fine <- fit(127L)
  fixed <- fit(7L, 0)
  expect_true(coarse$readiness$ready && fine$readiness$ready)
  expect_lt(coarse$checks$MaxProjectedGradient, 5e-4)
  expect_gt(coarse$person_variance, .3)
  expect_lt(abs(coarse$person_variance - fine$person_variance), 1e-4)
  expect_equal(coarse$person$Estimate, fine$person$Estimate, tolerance = 1e-4)
  expect_equal(coarse$vcov_free_model, fine$vcov_free_model, tolerance = 1e-4)
  expect_equal(fixed$person_variance, 0)
  expect_gt(coarse$loglik, fixed$loglik)
})

test_that("a reopened small person variance has stable variance component SEs", {
  # Three scores per rater, two raters per person, from a simulated 12-person panel.
  scores <- c("312322", "121000", "010211", "201221", "110233", "221222",
              "110310", "212333", "111220", "101222", "200123", "100333")
  d <- expand.grid(Criterion = 1:3, Rater = 1:2, Person = 1:12)
  d$Score <- as.integer(unlist(strsplit(scores, "")))
  fit <- function(q)
    fit_mfrm_testlet(d, testlet = "Rater", facets = c("Rater", "Criterion"),
                     inner_quad_points = q)
  a <- fit(15L)
  b <- fit(127L)
  expect_true(a$readiness$ready && b$readiness$ready)
  expect_gt(a$person_variance, 0)
  for (se in c("model", "sandwich")) {
    x <- confint(a, "variance", se_type = se)
    y <- confint(b, "variance", se_type = se)
    expect_lt(max(abs(x$SE - y$SE)), 1e-4)
    expect_lt(max(abs(x$Upper - y$Upper)), 1e-3)
  }
})

test_that("repeated single-rating leaves use each parent's own conditional weights", {
  d <- expand.grid(Task = 1:2, Rater = 1:2, Person = 1:8)
  d$Criterion <- 1L + (d$Person + d$Task + d$Rater) %% 2L
  d$Score <- (d$Person + d$Rater) %% 4L
  # Include two leaves with two observations, and a non-unit singleton.
  extra <- d[c(1, 6), ]
  extra$Criterion <- 3L - extra$Criterion
  d <- rbind(d, extra)
  d$Weight <- 1
  d$Weight[9] <- 1.5
  a <- .testlet_prepare_data(d, testlet = c("Task", "Rater"),
    facets = c("Task", "Rater", "Criterion"), model = "PCM",
    step_facet = "Criterion", weight = "Weight")
  # Distinct design indices force the unshared calculation on the same rows.
  b <- a
  ix <- a$csr$entry_design + 1L
  b$design_X <- a$design_X[ix, , drop = FALSE]
  b$design_offset <- a$design_offset[ix]
  b$design_step_group <- a$design_step_group[ix]
  b$csr$entry_design <- seq_along(ix) - 1L
  lay <- .testlet_param_layout(a)
  x <- seq(-.4, .6, length.out = lay$n_par)
  rules <- lapply(list(q0 = 9L, q1 = 7L, q2 = 11L), .testlet_gauss_hermite)
  for (v in list(c(.6, 1.2, .4), c(0, .5, 0), c(.8, 0, .4))) {
    x[c(lay$idx_vth, lay$idx_v1, lay$idx_v2)] <- v
    for (grad in c(TRUE, FALSE)) {
      y <- .testlet_eval_objective(a, lay, x, rules, grad)
      z <- .testlet_eval_objective(b, lay, x, rules, grad)
      expect_equal(y, z, tolerance = 1e-10)
    }
  }
})

test_that("a zero person variance can beat an interior optimum in a sparse panel", {
  d <- expand.grid(Person = 1:36, Rater = 1:2, Criterion = 1:3)
  d <- subset(d, Person <= 2 | Rater == 1 + (Person - 1) %% 2)
  scores <- paste0("312233313012001003112332312332330123111111130100012100121",
                   "203311132032220231311033110120200100012221231321223110203")
  d$Score <- as.integer(strsplit(scores, "")[[1]])
  facets <- c("Rater", "Criterion")
  fit <- fit_mfrm_testlet(d, testlet = "Rater", facets = facets)
  fixed <- fit_mfrm_testlet(d, testlet = "Rater", facets = facets,
                            fixed_person_variance = 0)
  expect_equal(fit$person_variance, 0)
  expect_false(fit$fixed_spec$fixed_person_variance)
  expect_equal(attr(logLik(fit), "df"), attr(logLik(fixed), "df") + 1L)
  expect_lt(abs(AIC(fit) - AIC(fixed) - 2), 2e-4)
  expect_lt(abs(BIC(fit) - BIC(fixed) - log(fit$n_person)), 2e-4)
  expect_lt(abs(fit$loglik - fixed$loglik), 1e-4)
  expect_lt(abs(fit$loglik + 144.2563), 1e-4)
  expect_true("person_variance_at_boundary" %in% fit$readiness$reason_codes)
  expect_true(all(is.na(fit$person$Estimate)))
  expect_false(any(confint(fit, "variance")$Interval))
  expect_error(predict(fit), "withheld")
  b <- mfrm_testlet_batch_fit(d, cbind(3 - d$Score, d$Score), testlet = "Rater",
                             facets = facets, quad_points = 31L, verify_quadrature = TRUE)
  expect_equal(b[[2]]$parameters_free, fit$parameters_free, tolerance = 1e-5)
  expect_identical(b[[2]]$readiness, fit$readiness)
})

test_that("a better nested solution at the search limit withholds inference", {
  d <- expand.grid(Person = 1:24, Task = 1:2, Rater = 1:2, Criterion = 1:2)
  d <- subset(d, Criterion == 1 + (Person + Task + Rater) %% 2 |
                (Person == Task & Task == Rater))
  scores <- paste0("33301013201222023103121013033203332202322013211203",
                   "101110333003101113100213321102300323221301131102")
  d$Score <- as.integer(strsplit(scores, "")[[1]])
  fit <- fit_mfrm_testlet(d, testlet = c("Task", "Rater"),
                          facets = c("Task", "Rater", "Criterion"), include_fair = TRUE)
  expect_identical(tail(names(fit$person), 3L), c("FairUpper", "FairLower", "FairM"))
  expect_true(all(is.na(fit$person$FairM)))
  expect_gt(fit$loglik, -121.99)
  expect_true(fit$checks$SearchBoundary)
  expect_false(fit$readiness$ready)
  expect_true(all(is.na(fit$person$Estimate)))
  expect_false(any(confint(fit, "variance")$Interval))
  expect_error(vcov(fit), "unavailable")
})

test_that("testlet fair scores can be deferred and batch reducers keep column positions", {
  d <- load_mfrmr_data("example_core")
  args <- list(data = d, testlet = "Rater", facets = c("Rater", "Criterion"),
               fixed_testlet_variance = 0, verify_quadrature = TRUE)
  fit <- do.call(fit_mfrm_testlet, c(args, list(include_fair = FALSE)))
  expect_true(fit$readiness$ready)
  expect_false(any(c("FairM", "FairLower", "FairUpper") %in% names(fit$person)))
  fair <- predict(fit, type = "fair_score")
  legacy <- do.call(fit_mfrm_testlet, c(args, list(include_fair = TRUE)))
  expect_identical(legacy$person$FairM, fair$Estimate)
  expect_identical(legacy$person$FairLower, fair$Lower)
  expect_identical(legacy$person$FairUpper, fair$Upper)
  expect_error(do.call(fit_mfrm_testlet, c(args, list(include_fair = NA))), "include_fair")

  args$score_matrix <- cbind(d$Score, NA_real_, d$Score)
  keep <- function(f) if (is.null(f$error)) f$parameters_free else NULL
  full <- do.call(mfrm_testlet_batch_fit, args)
  small <- do.call(mfrm_testlet_batch_fit, c(args, list(FUN = keep)))
  expect_identical(small, lapply(full, keep))
  expect_length(small, 3L)
  expect_null(small[[2]])
  expect_error(do.call(mfrm_testlet_batch_fit, c(args, list(FUN = TRUE))), "FUN")
  expect_error(do.call(mfrm_testlet_batch_fit, c(args, list(FUN = function(f) stop("callback")))),
               "callback")
})

test_that("high quadrature orders retain all positive weights and the same derivatives", {
  d <- expand.grid(Person = 1:6, Task = 1:2, Rater = 1:2, Criterion = 1:2)
  d$Score <- (d$Person + d$Task + d$Rater + d$Criterion) %% 4L
  a <- .testlet_prepare_data(d, testlet = c("Task", "Rater"),
                             facets = c("Task", "Rater", "Criterion"))
  lay <- .testlet_param_layout(a)
  x <- numeric(lay$n_par)
  x[c(lay$idx_vth, lay$idx_v1, lay$idx_v2)] <- c(1.66, 12.83, 16)
  orders <- list(q0 = 7L, q1 = 9L, q2 = 127L)
  raw <- lapply(orders, .testlet_gauss_hermite)
  cached <- lapply(orders, .testlet_rules())
  expect_length(cached$q2$nodes, 127L)
  expect_true(all(cached$q2$weights > 0))
  expect_identical(cached$q2, raw$q2)
  ref <- .testlet_eval_objective(a, lay, x, raw)
  expect_equal(.testlet_eval_objective(a, lay, x, cached), ref, tolerance = 1e-10)
  opt <- .testlet_eval_objective(a, lay, x, cached, scores = FALSE)
  expect_null(opt$person_scores_free)
  expect_equal(opt, ref[names(opt)], tolerance = 1e-10)
})

test_that("profile brackets reuse verified endpoints only on a common quadrature grid", {
  # Quadratic likelihood with nuisance optimum beta = variance. At 90%,
  # the upper root is between 2.2 and 3.4 and the lower limit is zero.
  fit <- list(
    variance_components = data.frame(
      Component = c("PopulationMean", "PersonVariance", "TestletVariance"),
      Estimate = c(0, 1, 0.5), ModelSE = c(NA, 0.15, NA), AtBoundary = FALSE
    ),
    fixed_spec = list(fixed_population_mean = TRUE, fixed_testlet1_variance = TRUE),
    readiness = list(ready = TRUE),
    layout = list(n_par = 4L, ng = 0L, idx_mu = 2L, idx_v1 = 3L, idx_vth = 4L),
    parameters_free = c(1, 0, 0.5, 1),
    eval_quadrature = c(ability = 7L, testlet1 = 7L)
  )
  profile <- .testlet_profile_variance_ci
  env <- new.env(parent = environment(profile))
  environment(profile) <- env
  env$.testlet_rebuild_prep <- function(object) list(has_t2 = FALSE)
  refined <- fail <- FALSE
  lower_checks <- integer()
  env$.testlet_eval_objective <- function(prep, lay, par, rules, ...) {
    v <- par[4L]
    if (fail && v > 3) stop("No finite likelihood")
    n <- length(rules$q0$nodes)
    # Count final checks on the testlet axis at the lower bracket endpoint.
    if (length(rules$q1$nodes) == 15L && abs(v - 2.2) < 1e-10) {
      lower_checks <<- c(lower_checks, n)
    }
    err <- if (refined && v > 3 && n == 7L) 0.01 else 0
    list(loglik = -0.5 * ((par[1L] - v)^2 + (v - 1)^2) + err,
         gradient_free = c(v - par[1L], 0, 0, par[1L] - 2 * v + 1))
  }
  ci <- profile(fit, 0.90)
  expect_identical(lower_checks, 7L)
  expect_identical(ci$Interval, c(FALSE, TRUE, FALSE))
  expect_equal(ci$Lower[2], 0)
  expect_lt(abs(ci$Upper[2] - 1 - stats::qnorm(0.95)), 1e-4)

  # Refining at the upper endpoint invalidates the earlier lower endpoint.
  lower_checks <- integer()
  refined <- TRUE
  expect_equal(profile(fit, 0.90), ci, tolerance = 1e-10)
  expect_identical(lower_checks, c(7L, 15L))

  fail <- TRUE
  failed <- profile(fit, 0.90)
  expect_identical(failed$Status[2], "Profile optimization failed")
  expect_true(is.na(failed$Lower[2]) && is.na(failed$Upper[2]))
  fit$readiness <- list(ready = FALSE, reason_codes = "population_assumption_linked")
  held <- profile(fit, 0.90)
  expect_identical(held$Status[2], "Inference withheld")
  expect_false(any(held$Interval))
})
