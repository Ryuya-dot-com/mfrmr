test_that("fit_mfrm_testlet supports positive_facets matching fit_mfrm MML", {
  d <- load_mfrmr_data("example_core")
  f_pos <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                    model = "RSM", method = "MML", positive_facets = "Rater")
  q_ord <- tail(f_pos$quadrature_check$orders, 1L)
  t_pos <- fit_mfrm_testlet(
    d, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", model = "RSM", positive_facets = "Rater",
    fixed_testlet_variance = 0, quad_points = q_ord, verify_quadrature = TRUE
  )
  expect_true(t_pos$readiness$ready)
  expect_identical(unique(subset(t_pos$facets, Facet == "Rater")$Sign), 1L)
  expect_identical(unique(subset(t_pos$facets, Facet == "Criterion")$Sign), -1L)
  expect_equal(as.numeric(logLik(t_pos)), as.numeric(logLik(f_pos)), tolerance = 1e-6)
  expect_equal(t_pos$facets$Estimate, f_pos$facets$Estimate, tolerance = 1e-4)
  cmp <- compare_mfrm(f_pos, t_pos)
  expect_lt(cmp$score_summary$MaxAbsChange, 1e-4)

  c_pos <- mfrm_contrasts(t_pos, list(r12 = c(R01 = 1, R02 = -1)), facet = "Rater")
  expect_identical(c_pos$estimates$FacetSign, 1L)
  expect_identical(c_pos$estimates$PositiveLocation, "easier / more lenient")

  expect_equal(length(fitted(t_pos)), nrow(d))
  expect_equal(length(residuals(t_pos, type = "pearson")), nrow(d))
  expect_error(
    fit_mfrm_testlet(d, "Person", "Rater", c("Rater", "Criterion"), "Score",
                     positive_facets = "NoSuchFacet"),
    "positive_facets"
  )
  t_neg <- fit_mfrm_testlet(
    d, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", model = "RSM",
    fixed_testlet_variance = 0, quad_points = q_ord, verify_quadrature = TRUE
  )
  expect_equal(anova(t_neg, t_pos)$LRTBasis[2L], "nesting_not_verified")
})

test_that("confint.mfrm_testlet computes exact profile-likelihood variance CIs including boundary zero", {
  set.seed(20260491)
  P <- 80L
  persons <- sprintf("P%03d", seq_len(P))
  raters <- c("R1", "R2", "R3")
  criteria <- c("C1", "C2", "C3")
  grid <- expand.grid(Person = persons, Rater = raters, Criterion = criteria,
                      KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
  th <- stats::setNames(stats::rnorm(P, 0, 0.9), persons)
  u_key <- paste(grid$Person, grid$Rater, sep = ":")
  u_id <- unique(u_key)
  u1 <- stats::setNames(stats::rnorm(length(u_id), 0, 0.75), u_id)
  br <- c(R1 = 0.25, R2 = 0.0, R3 = -0.25)
  bc <- c(C1 = -0.25, C2 = 0.0, C3 = 0.25)
  cs <- c(0, -1.0, -1.0, 0.0)
  eta <- th[grid$Person] + u1[u_key] - br[grid$Rater] - bc[grid$Criterion]
  logits <- outer(eta, 0:3) - matrix(cs, nrow(grid), 4L, byrow = TRUE)
  probs <- exp(logits - apply(logits, 1L, max))
  probs <- probs / rowSums(probs)
  grid$Score <- 1L + rowSums(stats::runif(nrow(grid)) > t(apply(probs, 1L, cumsum))[, 1:3])

  # Interior testlet variance profile CI
  fit_int <- fit_mfrm_testlet(grid, "Person", "Rater", c("Rater", "Criterion"), "Score",
                              model = "RSM", quad_points = 21L, inner_quad_points = 11L,
                              verify_quadrature = TRUE, include_fair = FALSE)
  expect_true(fit_int$readiness$ready)
  ci_p <- confint(fit_int, parm = "variance", interval = "profile", level = 0.95)
  expect_identical(ci_p$SEType, rep("profile", 3L))
  expect_true(all(ci_p$Interval))
  tv_row <- ci_p[ci_p$Component == "TestletVariance:Rater", ]
  expect_identical(tv_row$Status, "Profile estimated")
  expect_true(tv_row$Lower > 0 && tv_row$Lower < tv_row$Estimate && tv_row$Estimate < tv_row$Upper)

  # Independently verify the upper profile bound satisfies 2*(ll_hat - ll(Upper)) == qchisq(0.95, 1)
  fit_at_hi <- fit_mfrm_testlet(grid, "Person", "Rater", c("Rater", "Criterion"), "Score",
                                model = "RSM", fixed_testlet_variance = tv_row$Upper,
                                quad_points = unname(fit_int$eval_quadrature["ability"]),
                                inner_quad_points = unname(fit_int$eval_quadrature["testlet1"]),
                                verify_quadrature = FALSE, include_fair = FALSE)
  lrt_hi <- 2 * (as.numeric(logLik(fit_int)) - as.numeric(logLik(fit_at_hi)))
  expect_equal(lrt_hi, stats::qchisq(0.95, df = 1), tolerance = 0.05)

  # Validation errors
  expect_error(confint(fit_int, parm = "facets", interval = "profile"), "parm = 'variance'")
  expect_error(confint(fit_int, parm = "variance", se_type = "sandwich", interval = "profile"), "sandwich")

  # Boundary-zero testlet variance: valid one-sided [0, U] profile bound
  d <- load_mfrmr_data("example_core")
  fit_zero <- fit_mfrm_testlet(d, "Person", "Rater", c("Rater", "Criterion"), "Score",
                               model = "RSM", quad_points = 21L, inner_quad_points = 11L,
                               verify_quadrature = TRUE, include_fair = FALSE)
  if (isTRUE(fit_zero$testlet_variance[[1L]] == 0)) {
    ci_z <- confint(fit_zero, parm = "variance", interval = "profile", level = 0.95)
    z_row <- ci_z[ci_z$Component == "TestletVariance:Rater", ]
    expect_identical(z_row$Status, "Profile boundary")
    expect_true(z_row$Interval)
    expect_equal(z_row$Lower, 0.0)
    expect_true(is.finite(z_row$Upper) && z_row$Upper > 0)
  } else {
    ci_z <- confint(fit_zero, parm = "variance", interval = "profile", level = 0.95)
    expect_true(any(ci_z$Interval))
  }
})

test_that("predict.mfrm_testlet decision classification and review hints work cleanly", {
  d <- load_mfrmr_data("example_core")
  fit_t <- fit_mfrm_testlet(d, "Person", "Rater", c("Rater", "Criterion"), "Score",
                            model = "RSM", quad_points = 21L, inner_quad_points = 11L)
  dec1 <- predict(fit_t, type = "decision", cut_scores = 0.0, level = 0.95)
  expect_true(all(c("Person", "Estimate", "SD", "Category", "PassProb", "Decision", "Certainty") %in% names(dec1)))
  expect_true(all(dec1$PassProb >= 0 & dec1$PassProb <= 1))
  sm1 <- attr(dec1, "summary")
  expect_equal(sm1$DecisionEligible, nrow(fit_t$person))
  expect_equal(sm1$ClearPass + sm1$Borderline + sm1$ClearFail, nrow(fit_t$person))
  expect_equal(sm1$PassCount, sum(dec1$Decision == "Pass"))

  dec2 <- predict(fit_t, type = "decision", cut_scores = c(low = -0.5, high = 0.5))
  expect_true(all(c("ProbAbove_low", "ProbAbove_high") %in% names(dec2)))
  expect_true(all(dec2$ProbAbove_low >= dec2$ProbAbove_high))
  expect_equal(nrow(attr(dec2, "summary")), 2L)

  held <- d[d$Person %in% head(unique(d$Person), 5L), ]
  dec_new <- predict(fit_t, newdata = held, type = "decision", cut_scores = 0.0)
  expect_equal(nrow(dec_new), 5L)

  expect_error(predict(fit_t, type = "decision"), "cut_scores")
  expect_error(predict(fit_t, type = "decision", cut_scores = c(1, 0)), "increasing")
  expect_error(predict(fit_t, type = "person", cut_scores = 0), "type = 'decision'")

  # Plain-English actionable review message when verification is skipped
  fit_unv <- fit_mfrm_testlet(d, "Person", "Rater", c("Rater", "Criterion"), "Score",
                              model = "RSM", fixed_testlet_variance = 0, verify_quadrature = FALSE)
  out_txt <- paste(capture.output(print(fit_unv)), collapse = "\n")
  expect_match(out_txt, "verify_quadrature = TRUE")
})

test_that("fit_mfrm_drift withholds total SEs when hyperparameter curvature is non-positive", {
  set.seed(20260492)
  P <- 24L; R <- 3L; Tn <- 3L
  grid <- expand.grid(Person = sprintf("P%02d", seq_len(P)),
                      Rater = sprintf("R%d", seq_len(R)),
                      Wave = seq_len(Tn),
                      KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
  th <- stats::setNames(stats::rnorm(P, 0, 0.9), unique(grid$Person))
  br <- c(R1 = 0.3, R2 = 0.0, R3 = -0.3)
  drift_eff <- ifelse(grid$Rater == "R1", 0.45 * (grid$Wave - 2),
               ifelse(grid$Rater == "R3", -0.35 * (grid$Wave - 2), 0.0))
  eta <- th[grid$Person] - (br[grid$Rater] + drift_eff)
  cs <- c(0, -1.0, -1.0, 0.0)
  logits <- outer(eta, 0:3) - matrix(cs, nrow(grid), 4L, byrow = TRUE)
  probs <- exp(logits - apply(logits, 1L, max)); probs <- probs / rowSums(probs)
  grid$Score <- 1L + rowSums(stats::runif(nrow(grid)) > t(apply(probs, 1L, cumsum))[, 1:3])

  dr <- fit_mfrm_drift(grid, "Person", "Rater", "Wave", "Score",
                       drift_mode = "markov_homo", model = "RSM",
                       quad_points = 81L, delta_sigma = 1.0, maxit = 120L)
  expect_true(all(is.finite(dr$severity_table$ConditionalSE)))
  fake_bad <- dr
  # Force large conditional covariance at s = 0 so quadratic -tr(A V A V) dominates +2 S_r
  fake_bad$vcov_conditional <- fake_bad$vcov_conditional * 500
  fake_bad$rater_drift_table$LogSigma[] <- 0.0
  res <- mfrmr:::.drift_recompute_homo_hyper(fake_bad)
  expect_false(res$checks$HyperCurvaturePositive)
  expect_true(isTRUE(res$hyper_se_unavailable))
  expect_true(all(is.na(res$rater_drift_table$LogSigmaSE)))
  expect_true(all(is.na(res$rater_drift_table$DriftSD_EAP)))
  expect_true(all(is.na(res$severity_table$TotalSE)))
  expect_true(all(is.na(res$severity_table$FlaggedDrift)))
  expect_true(all(is.finite(res$severity_table$ConditionalSE)))
  txt <- paste(capture.output(print(res)), collapse = "\n")
  expect_match(txt, "conditional|non-positive|Review:")
})

test_that("mfrm_analysis and mfrm_workflow integrate companion random-testlet audits", {
  d <- load_mfrmr_data("example_core")
  wf <- mfrm_analysis(
    d, person = "Person", facets = c("Rater", "Criterion"), score = "Score",
    model = "RSM", method = "MML", testlet = "Rater", cut_scores = c(2.0, 3.0)
  )
  expect_s3_class(wf$testlet, "mfrm_testlet")
  expect_s3_class(wf$testlet_comparison, "mfrm_comparison")
  expect_equal(nrow(tidy(wf, "testlet")), 3L)
  expect_equal(nrow(as.data.frame(wf, component = "testlet")), 3L)
  expect_equal(nrow(summary(wf)$testlet), 3L)
  expect_s3_class(summary(wf)$testlet_comparison, "mfrm_comparison")
  out_wf <- paste(capture.output(print(wf)), collapse = "\n")
  expect_match(out_wf, "Random testlet")
  wf_upd <- update(wf, control = list(quad_points = 21L))
  expect_null(wf_upd$testlet)
  expect_null(wf_upd$testlet_comparison)
  expect_null(wf_upd$drift)

  # Pipeable mfrm_workflow() -> step_mfrm_measure() -> step_mfrm_diagnose()
  wf2 <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score", testlet = "Rater") |>
    step_mfrm_measure(model = "RSM", method = "MML") |>
    step_mfrm_diagnose(cut_scores = 2.5)
  expect_s3_class(wf2$testlet, "mfrm_testlet")
  expect_s3_class(wf2$testlet_comparison, "mfrm_comparison")

  # Incompatible option cleanly withholds companion testlet with reason
  d_dum <- transform(d, Dummy = "G1")
  expect_warning(
    wf_inc <- mfrm_workflow(d_dum, "Person", c("Rater", "Criterion", "Dummy"), "Score", testlet = "Rater") |>
      step_mfrm_measure(model = "RSM", method = "MML", dummy_facets = "Dummy"),
    "Companion random-testlet"
  )
  expect_null(wf_inc$testlet)
  expect_match(wf_inc$testlet_reason, "dummy_facets")
  expect_equal(nrow(tidy(wf_inc, "testlet")), 0L)
})
