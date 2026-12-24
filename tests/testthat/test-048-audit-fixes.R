test_that("D-study plan is invariant to row order and ID relabelling", {
  d <- load_mfrmr_data("example_core")
  d_gap <- d[-seq(1, 120, by = 10), ]
  g <- mfrm_g_study(
    d_gap, score = "Score", person = "Person",
    facets = c("Rater", "Criterion"),
    facet_roles = c(Rater = "random", Criterion = "fixed"),
    method = "reml", missing = "omit"
  )
  crits <- sort(unique(d_gap$Criterion))
  plan_partial <- rbind(
    expand.grid(Person = paste0("X", 1:8), Rater = "R1", Criterion = crits, stringsAsFactors = FALSE),
    expand.grid(Person = paste0("X", 9:10), Rater = c("R1", "R2"), Criterion = crits, stringsAsFactors = FALSE)
  )
  res_orig <- mfrm_d_study(g, plan = plan_partial)

  set.seed(20261224)
  plan_shuf <- plan_partial[sample.int(nrow(plan_partial)), ]
  res_shuf <- mfrm_d_study(g, plan = plan_shuf)
  expect_equal(res_shuf$G, res_orig$G, tolerance = 1e-12)
  expect_equal(res_shuf$Phi, res_orig$Phi, tolerance = 1e-12)
  expect_equal(res_shuf$MaxRelSEM, res_orig$MaxRelSEM, tolerance = 1e-12)

  # Relabelling IDs in a way that flips appearance order vs sort order
  p_map <- stats::setNames(sprintf("Z%02d", rev(seq_len(10))), paste0("X", 1:10))
  plan_relab <- plan_partial
  plan_relab$Person <- unname(p_map[plan_relab$Person])
  res_relab <- mfrm_d_study(g, plan = plan_relab)
  expect_equal(res_relab$G, res_orig$G, tolerance = 1e-12)
  expect_equal(res_relab$Phi, res_orig$Phi, tolerance = 1e-12)
  expect_equal(res_relab$MinRelSEM, res_orig$MinRelSEM, tolerance = 1e-12)
  expect_equal(res_relab$MaxRelSEM, res_orig$MaxRelSEM, tolerance = 1e-12)

  # Manual exact variance check for X1..X8 (1 rater) vs X9..X10 (2 raters)
  vc <- g$variance_components
  s_p <- vc$Estimate[vc$Component == "Person"]
  s_r <- vc$Estimate[vc$Component == "Rater"]
  s_pc <- vc$Estimate[vc$Component == "Person:Criterion"]
  s_pr <- vc$Estimate[vc$Component == "Person:Rater"]
  s_rc <- vc$Estimate[vc$Component == "Rater:Criterion"]
  s_e <- vc$Estimate[vc$Component == "Person:Rater:Criterion,e"]
  K <- length(crits)
  u_exp <- s_p + s_pc / K
  rel_1 <- s_pr + s_e / K
  rel_2 <- s_pr / 2 + s_e / (2 * K)
  rel_bar <- (8 * rel_1 + 2 * rel_2) / 10
  expect_equal(res_orig$G, u_exp / (u_exp + rel_bar), tolerance = 1e-10)
  expect_equal(res_orig$MaxRelSEM, sqrt(max(rel_1, rel_2)), tolerance = 1e-10)
  expect_equal(res_orig$MinRelSEM, sqrt(min(rel_1, rel_2)), tolerance = 1e-10)
})

test_that("D-study plan respects fixed_weights and matches design_grid when crossed", {
  set.seed(101)
  P <- 20; R <- 3
  p_eff <- rnorm(P, 0, 1.0)
  r_eff <- rnorm(R, 0, 0.3)
  d <- expand.grid(
    Person = sprintf("P%02d", 1:P),
    Rater = sprintf("R%02d", 1:R),
    Task = c("A", "B"),
    stringsAsFactors = FALSE
  )
  d$Score <- p_eff[match(d$Person, sprintf("P%02d", 1:P))] +
    r_eff[match(d$Rater, sprintf("R%02d", 1:R))] +
    ifelse(d$Task == "A", 0.5, -0.5) +
    ifelse(d$Task == "A", rnorm(nrow(d), 0, 0.2), rnorm(nrow(d), 0, 0.2))
  fw <- list(Task = c(A = 0.9, B = 0.1))
  g <- mfrm_g_study(
    d, score = "Score", person = "Person",
    facets = c("Rater", "Task"),
    facet_roles = c(Rater = "random", Task = "fixed"),
    fixed_weights = fw,
    method = "reml"
  )
  plan_full <- expand.grid(
    Person = sprintf("P%02d", 1:5),
    Rater = c("R01", "R02"),
    Task = c("A", "B"),
    stringsAsFactors = FALSE
  )
  d_grid <- mfrm_d_study(g, design_grid = data.frame(Rater = 2L))
  d_plan <- mfrm_d_study(g, plan = plan_full)
  expect_equal(d_plan$G, d_grid$G, tolerance = 1e-10)
  expect_equal(d_plan$Phi, d_grid$Phi, tolerance = 1e-10)

  # Unknown fixed facet level errors cleanly
  bad_plan <- plan_full
  bad_plan$Task[1L] <- "UNKNOWN"
  expect_error(mfrm_d_study(g, plan = bad_plan), "unknown level")
})

test_that("workflow bootstrap forwards group_anchors, positive_facets, and interactions", {
  d <- load_mfrmr_data("example_core")
  ga <- data.frame(Facet = "Rater", Level = c("R01", "R02"), Group = "G1", Anchor = 0.0, stringsAsFactors = FALSE)
  set.seed(42)
  wf <- mfrm_analysis(
    d, person = "Person", facets = c("Rater", "Criterion"), score = "Score",
    method = "MML", group_anchors = ga, positive_facets = "Criterion",
    bootstrap = 4L
  )
  expect_false(is.null(wf$bootstrap))
  bt <- wf$bootstrap[!wf$bootstrap$Fixed & is.finite(wf$bootstrap$BootLower95), ]
  expect_gt(nrow(bt), 0L)
  # Point estimate must lie within or close to the bootstrap interval (not from a flipped/wrong model)
  expect_true(all(bt$Estimate >= bt$BootLower95 - 1.0 & bt$Estimate <= bt$BootUpper95 + 1.0))
})

test_that("default MML with one all-minimum rater withholds FairM and pass rates", {
  d <- load_mfrmr_data("example_core")
  d$Score[d$Rater == "R01"] <- 1L
  wf <- suppressWarnings(mfrm_analysis(
    d, person = "Person", facets = c("Rater", "Criterion"), score = "Score",
    method = "MML", rating_min = 1, rating_max = 4, cut_scores = 2.5
  ))
  expect_false(summary(wf$fit)$readiness$ready)
  expect_true(all(is.na(wf$fit$person$FairM)))
  dec <- wf$diagnostics$decisions
  expect_equal(dec$DecisionEligible, 0L)
  expect_true(is.na(dec$PassCount))
  expect_true(is.na(dec$PassRatePct))
})

test_that("JML 1-rating max score is held pending by default and never overconfident at min_obs = 1", {
  d <- load_mfrmr_data("example_core")[, c("Person", "Rater", "Criterion", "Score")]
  d_ext <- rbind(
    d,
    data.frame(Person = "P_ONE", Rater = "R01", Criterion = "Content", Score = 4L, stringsAsFactors = FALSE)
  )
  wf_def <- mfrm_analysis(
    d_ext, person = "Person", facets = c("Rater", "Criterion"), score = "Score",
    method = "JML", cut_scores = 3.2
  )
  dec_def <- wf_def$diagnostics$decisions
  expect_equal(dec_def$InsufficientExposureCount, 1L)
  expect_equal(dec_def$PendingCount, 1L)
  expect_equal(dec_def$DecisionEligible, nrow(wf_def$fit$person) - 1L)

  # Direct C++ check: if P(Y = max | theta_cut) = 0.22 for 1 rating, prob = 0.78 (< 0.95)
  p_cut_val <- 0.22
  res <- mfrmr:::mfrm_cpp_cut_probabilities(
    n_person = 1L, n_cat = 2L,
    person0 = 0L, score0 = 1L, weight = 1.0,
    base_eta_obs = 0.0,
    step_cum_mat = matrix(c(0.0, 0.0), nrow = 1L),
    step_group0 = 0L, step_cat_min = 0L, step_cat_max = 1L,
    alpha_obs = double(0), slope_formula = 0L, mode = "profile_lr",
    person_theta = NA_real_, person_extreme_flag = 1L,
    person_cut_theta = stats::qlogis(p_cut_val),
    pop_mu = 0.0, pop_sigma = NA_real_
  )
  expect_equal(res$prob[1L], 1 - p_cut_val, tolerance = 1e-8)
  expect_lt(res$prob[1L], 0.95)
  expect_equal(res$z[1L], stats::qnorm(1 - p_cut_val), tolerance = 1e-6)
})

test_that("fit_mfrm_drift orders Wave1..Wave10 naturally and rejects ambiguous character times", {
  ord_wave <- mfrmr:::.drift_order_time_levels(c("Wave1", "Wave10", "Wave2"))
  expect_identical(ord_wave, c("Wave1", "Wave2", "Wave10"))
  ord_iso <- mfrmr:::.drift_order_time_levels(c("2026-10-01", "2026-02-01", "2026-01-15"))
  expect_identical(ord_iso, c("2026-01-15", "2026-02-01", "2026-10-01"))
  expect_error(
    mfrmr:::.drift_order_time_levels(c("Apr", "Aug", "Feb")),
    "factor"
  )
  f_time <- factor(c("Apr", "Aug", "Feb"), levels = c("Apr", "Feb", "Aug"))
  expect_identical(mfrmr:::.drift_order_time_levels(f_time), c("Apr", "Feb", "Aug"))
})

test_that("AIC.mfrm_drift blocks comparison of models fitted to different score data", {
  set.seed(123)
  d1 <- expand.grid(
    Person = sprintf("P%02d", 1:12),
    Rater = c("R1", "R2", "R3"),
    Wave = c("Wave1", "Wave2"),
    stringsAsFactors = FALSE
  )
  d1$Score <- sample(1:4, nrow(d1), replace = TRUE)
  d2 <- d1
  d2$Score[1L] <- if (d2$Score[1L] == 4L) 1L else 4L
  m1 <- fit_mfrm_drift(d1, "Person", "Rater", "Wave", "Score", model = "RSM", drift_mode = "static", quad_points = 61L)
  m2 <- fit_mfrm_drift(d2, "Person", "Rater", "Wave", "Score", model = "RSM", drift_mode = "static", quad_points = 61L)
  expect_false(identical(m1$input$data_hash, m2$input$data_hash))
  expect_error(AIC(m1, m2), "same ratings")
})

test_that("penalized interaction models are rejected by LRT/AIC comparison, profile CI, and split DFF", {
  d <- load_mfrmr_data("example_core")
  f_base <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML")
  f_reg <- fit_mfrm(
    d, "Person", c("Rater", "Criterion"), "Score", method = "MML",
    facet_interactions = list(c("Rater", "Criterion")),
    spec = list(interaction_policy = "regularized"),
    control = list(interaction_prior_sd = 2.0)
  )
  expect_true(mfrmr:::.mfrm_is_penalized(f_reg))
  cmp <- suppressWarnings(anova(f_base, f_reg))
  expect_true(all(is.na(cmp$ChiSq)) || isTRUE(attr(cmp, "lrt_status") == "ineligible") || is.null(cmp$pValue) || all(is.na(cmp$pValue)))
  expect_error(confint(f_reg, se_type = "profile"), "unpenalized")
  expect_error(analyze_dff(f_reg, facet = "Rater", group = "Group", method = "mml_lrt"), "unpenalized")
})

test_that("interrater_agreement keeps unobserved gap when categories = NULL", {
  d <- data.frame(
    Person = c("P1", "P1", "P2", "P2", "P3", "P3"),
    Rater = c("R1", "R2", "R1", "R2", "R1", "R2"),
    Score = c(0, 2, 2, 3, 3, 3)
  )
  ag <- interrater_agreement(d, person = "Person", rater = "Rater", score = "Score")
  # Pairs: (0,2) not adjacent, (2,3) adjacent, (3,3) exact/adjacent => 2/3
  expect_equal(ag$summary$Estimate[ag$summary$Metric == "AdjacentAgreement"], 2 / 3, tolerance = 1e-12)
})

test_that("anonymize two-pass replacement avoids swapping pseudonym-like IDs", {
  map <- c(Rater_01 = "Rater_02", Rater_02 = "Rater_01")
  res <- mfrmr:::.mfrm_replace_ids_in_text("Rater_01 - Rater_02", map)
  expect_identical(res, "Rater_02 - Rater_01")
})

test_that("mfrm_analysis accepts centering_scope = 'facet' and rejects 'all'", {
  d <- load_mfrmr_data("example_core")
  anc <- data.frame(Facet = "Rater", Level = "R01", Anchor = 0.0, stringsAsFactors = FALSE)
  wf <- mfrm_analysis(
    d, person = "Person", facets = c("Rater", "Criterion"), score = "Score",
    anchors = anc, centering_scope = "facet"
  )
  expect_identical(wf$fit$encoding$centering_scope, 1L)
  expect_error(
    mfrm_analysis(d, person = "Person", facets = c("Rater", "Criterion"), score = "Score", centering_scope = "all"),
    "arg"
  )
})
