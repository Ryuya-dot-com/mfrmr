test_that("classification_table supports GPCM (full_predictor & ability_only) and matches compute_information", {
  d <- load_mfrmr_data("example_core")
  plan <- expand.grid(
    Rater = c("R01", "R02"),
    Criterion = c("Content", "Organization", "Language", "Accuracy"),
    stringsAsFactors = FALSE
  )
  th <- c(-1, 0, 1)
  fit_cache <- list()

  for (stype in c("full_predictor", "ability_only")) {
    fit <- fit_mfrm(
      d, "Person", c("Rater", "Criterion"), "Score",
      model = "GPCM", step_facet = "Criterion", slope_facet = "Criterion",
      slope_type = stype, method = "MML"
    )
    fit_cache[[stype]] <- fit
    cls <- classification_table(fit, plan, cut_scores = 0, score_cuts = 12, theta = th,
                                theta_weights = stats::dnorm(th))
    expect_identical(cls$calibration$model, "GPCM")
    expect_identical(cls$calibration$slope_type, stype)
    expect_length(cls$calibration$slopes, nrow(plan))
    expect_true(all(cls$table$Status == "available"))
    expect_true(all(cls$marginal$Status == "available"))
    expect_true(all(is.finite(cls$table$Information) & cls$table$Information > 0))
    expect_true(any(grepl("discrimination-weighted Fisher information", cls$notes)))

    info_ref <- compute_information(
      fit, theta_range = c(-1, 1), theta_points = 3L,
      rating_plan = cbind(plan, Count = 1L)
    )$test_information
    lee <- cls$table[cls$table$Method == "lee_sum", ]
    expect_equal(lee$Information, info_ref$Information, tolerance = 1e-10)
    expect_equal(lee$ExpectedSum, info_ref$ExpectedScore - nrow(plan) * fit$rating_min, tolerance = 1e-10)

    # Fitted population grid works for GPCM
    cls_pop <- classification_table(fit, plan, cut_scores = 0, score_cuts = 12, theta_weights = "fitted")
    expect_identical(cls_pop$settings$theta_weights, "fitted")
    expect_equal(sum(cls_pop$population$NormalizedWeight), 1, tolerance = 1e-12)
  }

  # Paired additional_plan: WLE rejected under GPCM, lee_sum accepted
  fit_g <- fit_cache[["full_predictor"]]
  p1 <- plan[plan$Rater == "R01", ]
  p2 <- plan[plan$Rater == "R02", ]
  expect_error(
    classification_table(fit_g, p1, additional_plan = p2, theta = th, theta_weights = stats::dnorm(th)),
    "equal-slope RSM/PCM"
  )
  add_g <- classification_table(fit_g, p1, additional_plan = p2,
                                cut_scores = 0, score_cuts = 6, combined_score_cuts = 12,
                                theta = th, theta_weights = stats::dnorm(th))$additional
  expect_identical(add_g$method, "lee_sum")
  expect_true(all(is.finite(add_g$marginal$ErrorReduction)))

  # JML GPCM works too
  fit_jml <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                      model = "GPCM", step_facet = "Criterion", slope_facet = "Criterion",
                      method = "JML")
  cls_j <- classification_table(fit_jml, plan, cut_scores = 0, score_cuts = 12, theta = 0,
                                readiness_policy = "review")
  expect_identical(cls_j$calibration$method, "JML")
  expect_true(all(is.finite(cls_j$table$Accuracy)))

  # Unit-slope parity with PCM
  fit_pcm <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                      model = "PCM", step_facet = "Criterion")
  cls_pcm <- classification_table(fit_pcm, plan, cut_scores = 0, score_cuts = 12, theta = th)
  fit_unit <- fit_g
  fit_unit$slopes$Estimate <- 1.0
  fit_unit$step_cumulative <- fit_pcm$step_cumulative
  fit_unit$facets$Estimate <- fit_pcm$facets$Estimate
  cls_unit <- classification_table(fit_unit, plan, cut_scores = 0, score_cuts = 12, theta = th)
  expect_equal(cls_unit$table$Accuracy, cls_pcm$table$Accuracy, tolerance = 1e-10)
  expect_equal(cls_unit$table$Information, cls_pcm$table$Information, tolerance = 1e-10)
})

test_that("classification_table supports 1-stage and 2-stage mfrm_testlet with v=0 parity", {
  d <- load_mfrmr_data("example_core")
  plan <- expand.grid(
    Rater = c("R01", "R02"),
    Criterion = c("Content", "Organization", "Language", "Accuracy"),
    stringsAsFactors = FALSE
  )
  th <- c(-1, 0, 1)

  # v_testlet = 0 matches ordinary fit_mfrm() exactly (for fixed parameters)
  fit_m <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = "RSM")
  qp <- if (identical(Sys.getenv("NOT_CRAN"), "true")) 15L else 11L
  iqp <- if (identical(Sys.getenv("NOT_CRAN"), "true")) 9L else 7L
  fit_t0 <- fit_mfrm_testlet(
    d, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", model = "RSM", fixed_testlet_variance = 0,
    quad_points = qp, inner_quad_points = iqp, verify_quadrature = TRUE
  )
  cls_t0 <- classification_table(fit_t0, plan, cut_scores = 0, score_cuts = 12, theta = th)
  expect_identical(cls_t0$calibration$testlet, "Rater")
  expect_equal(unname(cls_t0$calibration$testlet_variance), 0)
  expect_true(all(cls_t0$table$Status == "available"))
  expect_true(any(grepl("mfrm_testlet", cls_t0$notes)))

  # Inject identical parameters into fit_t0 to verify exact mathematical parity at v=0
  fit_t0_eq <- fit_t0
  for (fnm in c("Rater", "Criterion")) {
    m <- fit_m$facets[fit_m$facets$Facet == fnm, ]
    idx <- which(fit_t0_eq$facets$Facet == fnm)
    fit_t0_eq$facets$Estimate[idx] <- m$Estimate[match(fit_t0_eq$facets$Level[idx], m$Level)]
  }
  st_m <- fit_m$step_cumulative[1L, ]
  fit_t0_eq$step_mat <- matrix(diff(st_m), nrow = 1L)
  cls_m <- classification_table(fit_m, plan, cut_scores = 0, score_cuts = 12, theta = th)
  cls_t0_eq <- classification_table(fit_t0_eq, plan, cut_scores = 0, score_cuts = 12, theta = th)
  expect_equal(cls_t0_eq$table$Accuracy, cls_m$table$Accuracy, tolerance = 1e-10)
  expect_equal(cls_t0_eq$table$Information, cls_m$table$Information, tolerance = 1e-10)
  expect_equal(cls_t0_eq$scores$Probability, cls_m$scores$Probability, tolerance = 1e-10)

  # Positive testlet variance strictly shrinks effective information relative to v = 0
  fit_tpos <- fit_t0_eq
  fit_tpos$testlet_variance[] <- 0.5
  fit_tpos$quadrature[["testlet1"]] <- 15L
  fit_tpos$eval_quadrature[["testlet1"]] <- 15L
  cls_tpos <- classification_table(fit_tpos, plan, cut_scores = 0, score_cuts = 12, theta = 0)
  cls_tpos_pop <- classification_table(fit_tpos, plan, cut_scores = 0, score_cuts = 12,
                                       theta_weights = "fitted")
  expect_lt(cls_tpos$table$Information[1L], cls_t0_eq$table$Information[cls_t0_eq$table$Theta == 0][1L])
  expect_equal(sum(cls_tpos_pop$population$NormalizedWeight), 1, tolerance = 1e-12)

  # Disjoint vs overlapping additional_plan & bootstrap guard
  p1 <- plan[plan$Rater == "R01", ]
  p2 <- plan[plan$Rater == "R02", ]
  expect_error(
    classification_table(fit_t0, p1, additional_plan = p1[1L, ], cut_scores = 0,
                         score_cuts = 6, combined_score_cuts = 7, theta = 0),
    "repeat|disjoint"
  )
  expect_error(
    classification_table(fit_t0, p1, additional_plan = p2, cut_scores = 0, theta = 0),
    "score_cuts"
  )
  expect_error(
    classification_table(fit_t0, p1, additional_plan = p2, cut_scores = 0,
                         score_cuts = 6, combined_score_cuts = 12, theta = 0,
                         theta_weights = 1, calibration_reps = 5L),
    "not supported"
  )
  add_t <- classification_table(fit_t0, p1, additional_plan = p2, cut_scores = 0,
                                score_cuts = 6, combined_score_cuts = 12,
                                theta = th, theta_weights = stats::dnorm(th))$additional
  expect_identical(add_t$method, "lee_sum")
  expect_true(all(is.finite(add_t$marginal$ErrorReduction)))

  # Positive facets sign convention matches fit_mfrm_testlet predictions
  fit_pos <- fit_mfrm_testlet(
    d, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", model = "RSM", positive_facets = "Rater",
    fixed_testlet_variance = 0, quad_points = qp, inner_quad_points = iqp,
    verify_quadrature = TRUE
  )
  cls_pos <- classification_table(fit_pos, plan, cut_scores = 0, score_cuts = 12, theta = th)
  expect_equal(cls_pos$table$ExpectedSum, cls_t0$table$ExpectedSum, tolerance = 1e-5)

  # Pure random grouping column (testlet column not in facets) works
  d_grp <- d
  d_grp$Block <- ifelse(d_grp$Rater %in% c("R01", "R02"), "B1", "B2")
  fit_pure <- fit_mfrm_testlet(
    d_grp, person = "Person", testlet = "Block", facets = c("Rater", "Criterion"),
    score = "Score", model = "RSM", fixed_testlet_variance = 0,
    quad_points = qp, inner_quad_points = iqp,
    verify_quadrature = TRUE
  )
  cls_pure <- classification_table(fit_pure, cbind(Block = "NEW_BLK", plan),
                                   cut_scores = 0, score_cuts = 12, theta = 0)
  expect_true(all(is.finite(cls_pure$table$Accuracy)))

  # Readiness gate rejects unverified testlet fit under readiness_policy = "error"
  fit_unv <- fit_t0
  fit_unv$readiness <- list(ready = FALSE, status = "review_required", reason_codes = "quadrature_unverified")
  expect_error(classification_table(fit_unv, plan, cut_scores = 0, score_cuts = 12, theta = 0), "not ready")
  expect_identical(classification_table(fit_unv, plan, cut_scores = 0, score_cuts = 12, theta = 0,
                                        readiness_policy = "review")$source$status, "review_required")
})

test_that("mfrm_calibration_bundle supports frozen mfrm_testlet scoring, privacy, tamper detection, and LOO", {
  d <- load_mfrmr_data("example_core")
  incoming_ids <- c("P001", "P002")
  incoming <- d[d$Person %in% incoming_ids, , drop = FALSE]
  train <- d[!d$Person %in% incoming_ids, , drop = FALSE]

  # 1-stage RSM with positive variance
  qp <- if (identical(Sys.getenv("NOT_CRAN"), "true")) 15L else 11L
  iqp <- if (identical(Sys.getenv("NOT_CRAN"), "true")) 9L else 7L
  fit_t <- fit_mfrm_testlet(
    train, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", model = "RSM",
    quad_points = qp, inner_quad_points = iqp, verify_quadrature = TRUE
  )
  b <- mfrm_calibration_bundle(fit_t, "testlet-rsm-v1")
  expect_s3_class(b, "mfrm_calibration_bundle")
  expect_identical(b$format_version, 2L)
  expect_identical(b$parameters$fit_class, "mfrm_testlet")

  # Privacy: no raw calibration data or fitted person scores stored in bundle
  expect_null(b$parameters$prep$retained_data)
  expect_null(b$parameters$prep$w_vec)
  expect_null(b$parameters$prep$persons)
  expect_false("person" %in% names(b$parameters))

  # RDS round-trip matches predict(fit_t, incoming, type = "person") to machine precision
  rds <- tempfile(fileext = ".rds")
  on.exit(unlink(rds), add = TRUE)
  saveRDS(b, rds)
  b_rd <- readRDS(rds)

  batch <- score_mfrm_bundle(b_rd, incoming, leave_one_out = "Rater", cut_scores = 0)
  expect_s3_class(batch, "mfrm_scoring_batch")
  expect_identical(unname(batch$manifest["scoring_method"]), "EAP")
  ref <- predict(fit_t, newdata = incoming, type = "person")
  ref <- ref[match(batch$scores$Person, ref$Person), ]
  expect_equal(batch$scores$Estimate, ref$Estimate, tolerance = 1e-12)
  expect_equal(batch$scores$SE, ref$SD, tolerance = 1e-12)
  expect_true(all(batch$scores$Status == "converged"))
  expect_true("Category" %in% names(batch$scores))
  expect_true(all(c("influence", "influence_summary") %in% names(batch)))
  expect_true(nrow(batch$influence_summary) > 0L)

  # predict.mfrm_calibration_bundle defaults to "eap" for testlet bundles
  expect_identical(predict(b_rd, incoming), score_mfrm_bundle(b_rd, incoming)$scores)
  expect_error(predict(b_rd, incoming, type = "wle"), "type = 'eap'")

  # render_mfrm_report() labels testlet batches as EAP
  md <- render_mfrm_report(batch, format = "markdown")
  expect_match(md, "EAP scoring")
  expect_match(md, "EAP cuts in logits")

  # Tamper detection & provenance check
  b_bad <- b
  b_bad$parameters$population_mean <- b_bad$parameters$population_mean + 0.1
  expect_error(score_mfrm_bundle(b_bad, incoming), "SHA-256 mismatch")

  fit_tampered <- fit_t
  fit_tampered$population_mean <- fit_tampered$population_mean + 0.1
  expect_error(mfrm_calibration_bundle(fit_tampered, "tampered"), "changed since fitting")

  fit_noprov <- fit_t
  fit_noprov$provenance <- NULL
  expect_error(mfrm_calibration_bundle(fit_noprov, "old"), "Fit-time provenance")

  # Non-ready calibration withholds estimates
  fit_nr <- fit_t
  fit_nr$readiness <- list(ready = FALSE, status = "review_required", reason_codes = "quadrature_unverified")
  fit_nr$provenance <- mfrmr:::.testlet_calibration_provenance(fit_nr, train, fit_t$provenance$specification)
  b_nr <- mfrm_calibration_bundle(fit_nr, "nonready")
  sc_nr <- score_mfrm_bundle(b_nr, incoming)$scores
  expect_true(all(is.na(sc_nr$Estimate)))
  expect_true(all(grepl("calibration_not_ready", sc_nr$Status)))

  # Unit-weight enforcement on retained rows
  inc_w <- incoming
  inc_w$W <- 2.0
  d_w <- train
  d_w$W <- 1.0
  fit_w <- fit_mfrm_testlet(
    d_w, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", weight = "W", model = "RSM", fixed_testlet_variance = 0,
    quad_points = qp, inner_quad_points = iqp,
    verify_quadrature = TRUE
  )
  bw <- mfrm_calibration_bundle(fit_w, "weighted")
  expect_error(score_mfrm_bundle(bw, inc_w), "unit weights")
})

test_that("2-stage nested testlet GPCM classification and bundle match Monte Carlo and direct predict", {
  skip_on_cran()
  set.seed(41201)
  n_p <- 24L
  persons <- sprintf("P%02d", seq_len(n_p))
  tasks <- c("T1", "T2")
  raters <- c("R1", "R2")
  crits <- c("C1", "C2")
  grid <- expand.grid(Person = persons, Task = tasks, Rater = raters, Criterion = crits, stringsAsFactors = FALSE)
  theta <- rnorm(n_p, 0, 0.9)
  names(theta) <- persons
  u1 <- rnorm(n_p * length(tasks), 0, 0.35)
  names(u1) <- paste(rep(persons, each = length(tasks)), tasks, sep = ":")
  eta <- theta[grid$Person] + u1[paste(grid$Person, grid$Task, sep = ":")] +
    ifelse(grid$Rater == "R1", -0.2, 0.2) + ifelse(grid$Criterion == "C1", -0.15, 0.15)
  steps <- c(-0.8, 0.8)
  grid$Score <- vapply(eta, function(e) {
    lp <- c(0, e - steps[1L], 2 * e - sum(steps))
    p <- exp(lp - max(lp)); p <- p / sum(p)
    sample.int(3L, 1L, prob = p) - 1L
  }, integer(1))

  train <- grid[!grid$Person %in% c("P01", "P02"), , drop = FALSE]
  incoming <- grid[grid$Person %in% c("P01", "P02"), , drop = FALSE]
  fit_2s <- fit_mfrm_testlet(
    train, person = "Person", testlet = c("Task", "Rater"),
    facets = c("Task", "Rater", "Criterion"), score = "Score",
    model = "GPCM", step_facet = "Criterion", slope_facet = "Criterion",
    quad_points = 15L, inner_quad_points = 9L, leaf_quad_points = 7L,
    verify_quadrature = TRUE
  )
  plan_2s <- expand.grid(Task = tasks, Rater = raters, Criterion = crits, stringsAsFactors = FALSE)
  cls_2s <- classification_table(fit_2s, plan_2s, cut_scores = 0, score_cuts = 8, theta = 0)
  expect_true(all(is.finite(cls_2s$table$Accuracy)))
  expect_equal(sum(cls_2s$scores$Probability), 1, tolerance = 1e-10)

  b_2s <- mfrm_calibration_bundle(fit_2s, "testlet-2s-gpcm")
  sc_2s <- score_mfrm_bundle(b_2s, incoming, leave_one_out = "Task")
  ref_2s <- predict(fit_2s, newdata = incoming, type = "person")
  ref_2s <- ref_2s[match(sc_2s$scores$Person, ref_2s$Person), ]
  expect_equal(sc_2s$scores$Estimate, ref_2s$Estimate, tolerance = 1e-12)
  expect_equal(sc_2s$scores$SE, ref_2s$SD, tolerance = 1e-12)

  # Monte Carlo PMF check for 1-stage testlet model
  set.seed(41202)
  fit_mc <- fit_2s
  fit_mc$prep$has_t2 <- FALSE
  fit_mc$testlet_variance <- stats::setNames(0.6, "Task")
  fit_mc$quadrature[["testlet1"]] <- 21L
  fit_mc$eval_quadrature[["testlet1"]] <- 21L
  tp <- mfrmr:::.mfrm_testlet_plan_parameters(fit_mc, plan_2s)
  exact_pmf <- mfrmr:::.mfrm_testlet_classification_point(0.3, tp, 8, 0)$pmf
  # Simulate full PMF at theta = 0.3 with u1 ~ N(0, 0.6) per Task
  exact_mean <- sum((seq_along(exact_pmf) - 1L) * exact_pmf)
  exact_var <- sum(((seq_along(exact_pmf) - 1L) - exact_mean)^2 * exact_pmf)
  n_sim <- 10000L
  sums <- numeric(n_sim)
  for (tk in tasks) {
    idx <- which(plan_2s$Task == tk)
    u <- rnorm(n_sim, 0, sqrt(0.6))
    for (ii in idx) {
      e_vec <- 0.3 + u + tp$offsets[ii]
      a_i <- tp$alpha[ii]
      sc_i <- tp$step_cum[tp$sg0[ii] + 1L, ]
      lp0 <- rep(0, n_sim)
      lp1 <- a_i * (1 * e_vec - sc_i[2L])
      lp2 <- a_i * (2 * e_vec - sc_i[3L])
      mx <- pmax(lp0, lp1, lp2)
      w0 <- exp(lp0 - mx); w1 <- exp(lp1 - mx); w2 <- exp(lp2 - mx)
      ws <- w0 + w1 + w2
      u_draw <- runif(n_sim)
      sums <- sums + ifelse(u_draw < w0 / ws, 0L, ifelse(u_draw < (w0 + w1) / ws, 1L, 2L))
    }
  }
  emp_pmf <- tabulate(sums + 1L, nbins = length(exact_pmf)) / n_sim
  expect_lt(max(abs(emp_pmf - exact_pmf)), 0.02)
  expect_lt(0.5 * sum(abs(emp_pmf - exact_pmf)), 0.03)
  expect_lt(abs(mean(sums) - exact_mean), 0.08)
  expect_lt(abs(stats::var(sums) - exact_var), 0.25)
})

test_that("summary(fit) matches MML posterior Infit/Outfit, masks unestimable elements, and truncates per facet", {
  d <- load_mfrmr_data("example_operational")
  wf <- mfrm_analysis(d, "Person", c("Rater", "Criterion"), "Score", model = "RSM")
  fit <- wf$fit
  sf_txt <- paste(capture.output(print(summary(fit))), collapse = "\n")
  sw_txt <- paste(capture.output(print(summary(wf))), collapse = "\n")
  td <- tidy(wf, "raters")
  dg <- diagnose_mfrm(fit)$measures
  r05_post <- round(td$infit_mnsq[td$term == "R05"], 3)
  r05_dg <- round(dg$InfitMnSq[dg$Facet == "Rater" & dg$Level == "R05"], 3)
  r05_plug <- round(fit$facets$InfitMnSq[fit$facets$Facet == "Rater" & fit$facets$Level == "R05"], 3)
  expect_equal(r05_post, r05_dg)
  expect_false(identical(r05_post, r05_plug))
  expect_match(sf_txt, sprintf("R05\\s+[-0-9.]+\\s+[-0-9.]+\\s+[-0-9.]+\\s+%.3f", r05_post))
  expect_match(sw_txt, sprintf("R05\\s+[-0-9.]+\\s+[-0-9.]+\\s+[-0-9.]+\\s+%.3f", r05_post))
  expect_true(all(c("InfitMnSq", "PostInfitMnSq") %in% names(summary(fit)$facets)))

  # All-minimum rater prints "not estimable" and unanchored siblings print "origin shifted"
  d_ext <- d
  d_ext$Score[d_ext$Rater == "R01"] <- min(d_ext$Score)
  wf_ext <- suppressWarnings(mfrm_analysis(d_ext, "Person", c("Rater", "Criterion"), "Score", model = "RSM"))
  sf_ext <- paste(capture.output(print(summary(wf_ext$fit))), collapse = "\n")
  sw_ext <- paste(capture.output(print(summary(wf_ext))), collapse = "\n")
  expect_match(sf_ext, "Rater\\s+R01\\s+not estimable")
  expect_match(sw_ext, "Rater\\s+R01\\s+not estimable")
  expect_match(sf_ext, "Rater\\s+R02\\s+origin shifted")
  expect_match(sw_ext, "Rater\\s+R02\\s+origin shifted")
  expect_match(sf_ext, "origin shifted by separated element")
  expect_false(grepl("R01\\s+(28|31)\\.", sf_ext))
  expect_false(grepl("R01\\s+(28|31)\\.", sw_ext))
  # Criterion is unaffected
  expect_match(sf_ext, "Criterion\\s+Content\\s+[-0-9.]+")
  # tidy() masks separated and origin-shifted siblings while preserving Criterion and mfrm_contrasts()
  td_ext_f <- tidy(wf_ext$fit, "facets")
  expect_true(all(is.na(td_ext_f$estimate[td_ext_f$facet == "Rater"])))
  expect_true(all(is.finite(td_ext_f$estimate[td_ext_f$facet == "Criterion"])))
  td_ext_r <- tidy(wf_ext, "raters")
  expect_true(all(is.na(td_ext_r$estimate)))
  # Raw fit$facets retains numeric values for likelihoods/contrasts, while mfrm_contrasts withholds separated pairs
  r_raw <- wf_ext$fit$facets[wf_ext$fit$facets$Facet == "Rater", ]
  expect_true(is.finite(r_raw$Estimate[r_raw$Level == "R02"] - r_raw$Estimate[r_raw$Level == "R03"]))
  ct_r12 <- mfrm_contrasts(wf_ext$fit, list(d12 = c(R01 = 1, R02 = -1)), "Rater")$estimates
  expect_true(is.na(ct_r12$Estimate[1L]))
  # summary(fit)$facets matches posterior MML Infit/Outfit directly
  expect_equal(round(summary(fit)$facets$InfitMnSq[summary(fit)$facets$Level == "R05"], 3), r05_post)

  # Per-facet truncation keeps later facets visible and supports max_rows = Inf
  sf_big <- summary(fit)
  r_rows <- sf_big$facets[sf_big$facets$Facet == "Rater", , drop = FALSE]
  c_rows <- sf_big$facets[sf_big$facets$Facet == "Criterion", , drop = FALSE]
  r_20 <- r_rows[rep(seq_len(nrow(r_rows)), length.out = 20L), , drop = FALSE]
  r_20$Level <- sprintf("R%02d", seq_len(20L))
  sf_big$facets <- rbind(r_20, c_rows)
  txt_12 <- paste(capture.output(print(sf_big)), collapse = "\n")
  expect_match(txt_12, "R12")
  expect_false(grepl("R13", txt_12))
  expect_match(txt_12, "8 more Rater rows; pass max_rows = Inf")
  expect_match(txt_12, "Criterion")
  txt_inf <- paste(capture.output(print(sf_big, max_rows = Inf)), collapse = "\n")
  expect_match(txt_inf, "R20")
  expect_false(grepl("more Rater rows", txt_inf))
})

test_that("export_facets_tables merges Excel header rows and keeps Column A compact", {
  skip_if_not_installed("openxlsx")
  d <- load_mfrmr_data("example_core")
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = "RSM")
  xlsx <- tempfile(fileext = ".xlsx")
  on.exit(unlink(xlsx), add = TRUE)
  export_facets_tables(fit, file = xlsx)
  zdir <- tempfile()
  on.exit(unlink(zdir, recursive = TRUE), add = TRUE)
  utils::unzip(xlsx, files = c("xl/worksheets/sheet1.xml", "xl/sharedStrings.xml"), exdir = zdir)
  xml <- paste(readLines(file.path(zdir, "xl/worksheets/sheet1.xml"), warn = FALSE), collapse = "\n")
  sst <- paste(readLines(file.path(zdir, "xl/sharedStrings.xml"), warn = FALSE), collapse = "\n")
  expect_match(xml, '<mergeCell ref="A1:[A-Z]+1"/>')
  expect_match(xml, '<mergeCell ref="A2:[A-Z]+2"/>')
  m <- regmatches(xml, regexpr('<col min="1" max="1" width="([0-9.]+)"', xml))
  expect_true(nzchar(m))
  col_a_width <- as.numeric(sub('.*width="([0-9.]+)".*', "\\1", m))
  expect_lt(col_a_width, 30)
  expect_match(sst, "plug-in person point estimates")
})

test_that("classification_table adds $eap_normal reflecting EAP shrinkage for off-center cuts", {
  d <- load_mfrmr_data("example_core")
  plan <- expand.grid(
    Rater = c("R01", "R02"),
    Criterion = c("Content", "Organization", "Language", "Accuracy"),
    stringsAsFactors = FALSE
  )
  qp <- if (identical(Sys.getenv("NOT_CRAN"), "true")) 15L else 11L
  iqp <- if (identical(Sys.getenv("NOT_CRAN"), "true")) 9L else 7L
  fit_t <- fit_mfrm_testlet(
    d, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", model = "RSM", fixed_testlet_variance = 0,
    quad_points = qp, inner_quad_points = iqp, verify_quadrature = TRUE
  )
  cls <- classification_table(fit_t, plan, cut_scores = 1, score_cuts = 16,
                              theta_weights = "fitted")
  expect_true("eap_normal" %in% names(cls))
  rud <- cls$marginal[cls$marginal$Method == "rudner_normal", ]
  eap <- cls$eap_normal$marginal
  # Above the cohort mean (+1 logit), EAP shrinkage lowers false passes and raises false fails
  expect_lt(eap$Overclassification, rud$Overclassification)
  expect_gt(eap$Underclassification, rud$Underclassification)
  expect_true(any(grepl("EAP posterior shrinkage", cls$notes)))
})

test_that("mfrm_analysis aligns GPCM testlet step_facet and check_mfrm_connectivity works without slope_facet", {
  d <- load_mfrmr_data("example_core")
  # check_mfrm_connectivity(model = "GPCM") works without slope_facet
  conn <- check_mfrm_connectivity(d, "Person", c("Rater", "Criterion"), "Score", model = "GPCM")
  expect_true(conn$connected)

  # mfrm_analysis(model = "GPCM", slope_facet = "Criterion", testlet = "Rater") forwards resolved step_facet
  qp_gt <- if (identical(Sys.getenv("NOT_CRAN"), "true")) 15L else 11L
  wf_gt <- mfrm_analysis(
    d, "Person", c("Rater", "Criterion"), "Score",
    model = "GPCM", slope_facet = "Criterion", testlet = "Rater",
    measure = list(quad_points = qp_gt)
  )
  expect_identical(wf_gt$fit$encoding$step_facet, "Criterion")
  expect_identical(wf_gt$testlet$step_facet, "Criterion")
  expect_false(is.null(wf_gt$testlet_comparison))
})

test_that("multi-facet GPCM requires explicit slope_facet and is invariant to facets order", {
  d <- load_mfrmr_data("example_core")
  expect_error(
    fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = "GPCM"),
    "Specify `slope_facet`"
  )
  expect_error(
    fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
             model = "GPCM", slope_facet = c("Rater", "Criterion")),
    "Specify `step_facet`"
  )
  expect_error(
    fit_mfrm_testlet(d, person = "Person", testlet = "Rater",
                     facets = c("Rater", "Criterion"), score = "Score", model = "GPCM"),
    "Specify `slope_facet`"
  )
  f1 <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                 model = "GPCM", slope_facet = "Criterion")
  f2 <- fit_mfrm(d, "Person", c("Criterion", "Rater"), "Score",
                 model = "GPCM", slope_facet = "Criterion")
  expect_equal(f1$loglik, f2$loglik, tolerance = 1e-8)
  expect_identical(f1$encoding$step_facet, "Criterion")
  expect_identical(f2$encoding$step_facet, "Criterion")
})
