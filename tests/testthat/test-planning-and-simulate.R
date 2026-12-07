test_that("mfrm_plan_comparison aligns analytic information, delta SEs and D-Study projections", {
  d <- load_mfrmr_data("example_core")
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score")
  raters <- sort(unique(as.character(d$Rater)))
  criteria <- sort(unique(as.character(d$Criterion)))
  plan2 <- expand.grid(Rater = raters[1:2], Criterion = criteria, stringsAsFactors = FALSE)
  plan4 <- expand.grid(Rater = raters, Criterion = criteria, stringsAsFactors = FALSE)

  cmp <- mfrm_plan_comparison(fit, plans = list(two_raters = plan2, four_raters = plan4), cut = 0)
  tab <- cmp$comparison
  expect_identical(tab$Plan, c("two_raters", "four_raters"))
  expect_identical(tab$TotalRatingsPerPerson, c(8L, 16L))
  expect_equal(round(tab$Information, 3), c(5.427, 10.920))
  expect_equal(round(tab$LatentSE, 3), c(0.429, 0.303))
  expect_identical(tab$DStudyStatus, c("available", "available"))
  expect_identical(tab$UnobservedContexts, c(0L, 0L))

  # Independent sum of conditional category variances from response probabilities at theta = 0.
  probs4 <- predict(fit, newdata = transform(plan4, theta = 0), type = "probs")
  cats <- seq.int(fit$rating_min, fit$rating_max)
  cell_exp <- as.numeric(probs4 %*% cats)
  cell_var <- rowSums(sweep(outer(cell_exp, cats, `-`)^2, 1L, 0, `+`) * probs4)
  expect_equal(tab$Information[2L], sum(cell_var), tolerance = 1e-12)
  expect_equal(tab$ExpectedSum[2L], sum(cell_exp), tolerance = 1e-12)
  expect_equal(tab$ExpectedAverage[2L], mean(cell_exp), tolerance = 1e-12)

  # Adding one independent calibrated rating increases information by its own contribution.
  plan2_plus1 <- rbind(plan2, plan4[plan4$Rater == raters[3L] & plan4$Criterion == criteria[1L], , drop = FALSE])
  cmp_plus <- mfrm_plan_comparison(fit, plans = list(base = plan2, plus_one = plan2_plus1), cut = 0)
  extra_prob <- predict(fit, newdata = data.frame(theta = 0, Rater = raters[3L], Criterion = criteria[1L]), type = "probs")
  extra_mu <- sum(cats * extra_prob[1L, ])
  extra_var <- sum((cats - extra_mu)^2 * extra_prob[1L, ])
  expect_equal(cmp_plus$comparison$Information[2L] - cmp_plus$comparison$Information[1L],
               extra_var, tolerance = 1e-12)
  expect_identical(cmp_plus$comparison$DStudyStatus[2L], "incomplete_plan_allocation")
  expect_true(is.na(cmp_plus$comparison$G[2L]))

  # Delta-method expected-score SE agrees with numerical differentiation of the score curve.
  eps <- 1e-6
  c_eps <- mfrm_plan_comparison(fit, plans = list(four = plan4), cut = c(-eps, 0, eps))$comparison
  deriv_num <- (c_eps$ExpectedSum[3L] - c_eps$ExpectedSum[1L]) / (2 * eps)
  expect_equal(c_eps$ExpectedSumSE[2L], abs(deriv_num) * c_eps$LatentSE[2L], tolerance = 1e-7)
  expect_equal(c_eps$ExpectedAverageSE[2L], c_eps$ExpectedSumSE[2L] / 16, tolerance = 1e-12)

  # Observed-score columns match mfrm_d_study() on the corresponding balanced counts.
  ds_ref <- mfrm_d_study(fit, design_grid = data.frame(Rater = c(2L, 4L), Criterion = c(4L, 4L)))
  for (col in c("UniverseVar", "RelErrorVar", "AbsErrorVar", "RelSEM", "AbsSEM", "G", "Phi")) {
    expect_equal(tab[[col]], ds_ref[[col]], tolerance = 1e-12)
  }

  # Deliberately different g_data changes observed-score G/Phi while preserving fixed-calibration latent precision.
  alt_g <- d
  alt_g$Score <- ifelse(alt_g$Rater == raters[1L], fit$rating_min, alt_g$Score)
  cmp_alt <- mfrm_plan_comparison(fit, plans = list(two_raters = plan2), cut = 0, g_data = alt_g)
  expect_identical(cmp_alt$metadata$g_study_source, "supplied G-Study data")
  expect_equal(cmp_alt$comparison$Information, tab$Information[1L], tolerance = 1e-12)
  expect_false(isTRUE(all.equal(cmp_alt$comparison$Phi, tab$Phi[1L])))

  # Repeated cell counts withhold classical D-Study projections without losing latent precision.
  rep_plan <- transform(plan2, Count = 2L)
  cmp_rep <- mfrm_plan_comparison(fit, plans = rep_plan, cut = 0)
  expect_identical(cmp_rep$comparison$DStudyStatus, "repeated_cell_counts")
  expect_equal(cmp_rep$comparison$Information, 2 * tab$Information[1L], tolerance = 1e-12)

  out_txt <- paste(capture.output(print(cmp)), collapse = "\n")
  expect_match(out_txt, "Known-Panel Assessment Plan Comparison")
  expect_match(format_mfrm_table(cmp), "two_raters")
  expect_identical(summary(cmp)$comparison, cmp$comparison)
})

test_that("mfrm_plan_comparison handles GPCM slopes, nested G-Studies and unready calibrations", {
  d <- load_mfrmr_data("example_core")
  gpcm <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = "GPCM",
                   slope_facet = "Rater", control = list(mml_integration = "fixed"))
  plan <- expand.grid(Rater = c("R01", "R02"), Criterion = sort(unique(as.character(d$Criterion))),
                      stringsAsFactors = FALSE)
  eps <- 1e-6
  cmp_g <- mfrm_plan_comparison(gpcm, plans = list(p = plan), cut = c(0.5 - eps, 0.5, 0.5 + eps))$comparison
  d_num <- (cmp_g$ExpectedSum[3L] - cmp_g$ExpectedSum[1L]) / (2 * eps)
  expect_equal(cmp_g$ExpectedSumSE[2L], abs(d_num) * cmp_g$LatentSE[2L], tolerance = 1e-6)

  # Nested G-Study allocation: 2 distinct raters per criterion vs unbalanced nested allocation.
  nest_data <- do.call(rbind, lapply(sprintf("P%02d", 1:20), function(p) {
    data.frame(
      Person = p,
      Task = rep(c("T1", "T2"), each = 2L),
      Rater = c("R1", "R2", "R3", "R4"),
      Score = sample(1:4, 4L, replace = TRUE),
      stringsAsFactors = FALSE
    )
  }))
  set.seed(101)
  nest_data$Score <- sample(1:4, nrow(nest_data), replace = TRUE)
  # Connect tasks through an anchor so calibration is ready while raters remain nested in tasks.
  nest_fit <- fit_mfrm(nest_data, "Person", c("Rater", "Task"), "Score",
                       anchors = data.frame(Facet = "Rater", Level = c("R1", "R3"), Anchor = c(0, 0)))
  bal_nest <- data.frame(Rater = c("R1", "R2", "R3", "R4"), Task = c("T1", "T1", "T2", "T2"))
  unbal_nest <- bal_nest[1:3, ]
  cmp_n <- mfrm_plan_comparison(nest_fit, plans = list(bal = bal_nest, unbal = unbal_nest),
                                cut = 0, nesting = c(Rater = "Task"))
  expect_identical(cmp_n$comparison$DStudyStatus[1L], "available")
  expect_identical(cmp_n$comparison$DStudyStatus[2L], "unbalanced_nested_plan")

  # Multi-stage nesting reusing local Task labels within Sites matches direct mfrm_d_study().
  set.seed(12)
  pl_multi <- do.call(rbind, lapply(c("S1", "S2"), function(s) {
    do.call(rbind, lapply(c("T1", "T2"), function(tk) {
      data.frame(Site = s, Task = tk, Rater = paste0(s, "_", tk, "_R", 1:2), stringsAsFactors = FALSE)
    }))
  }))
  d_multi <- do.call(rbind, lapply(seq_len(24), function(pi) {
    z <- pl_multi
    z$Person <- sprintf("P%02d", pi)
    z$Score <- pmin(4L, pmax(1L, as.integer(round(2.5 + (pi - 12.5) / 8 + stats::rnorm(nrow(z), 0, 0.7)))))
    z
  }))
  f_multi <- fit_mfrm(d_multi, "Person", c("Site", "Task", "Rater"), "Score",
                      dummy_facets = c("Site", "Task"), control = list(mml_integration = "fixed"))
  cmp_multi <- mfrm_plan_comparison(f_multi, plans = pl_multi, nesting = c(Task = "Site", Rater = "Task"))
  ds_multi <- mfrm_d_study(cmp_multi$g_study, design_grid = data.frame(Site = 2L, Task = 2L, Rater = 2L))
  expect_identical(cmp_multi$comparison$DStudyStatus, "available")
  expect_equal(cmp_multi$comparison$G, ds_multi$G, tolerance = 1e-12)
  expect_equal(cmp_multi$comparison$Phi, ds_multi$Phi, tolerance = 1e-12)

  # Large cell counts exceeding 32-bit integer limits retain finite totals and expected averages.
  big_plan <- unique(d[c("Rater", "Criterion")])
  big_plan$Count <- 2e8
  cmp_big <- mfrm_plan_comparison(gpcm, plans = big_plan, cut = 0)$comparison
  expect_equal(cmp_big$TotalRatingsPerPerson, 16 * 2e8)
  expect_true(is.finite(cmp_big$ExpectedAverage) && is.finite(cmp_big$ExpectedAverageSE))

  # Raters nested in Person (`nesting = c(Rater = "Person")`) evaluate D-Study G and Phi.
  f_p_nest <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", control = list(mml_integration = "fixed"))
  g_p_nest <- d
  g_p_nest$Rater <- paste0(g_p_nest$Person, "_", g_p_nest$Rater)
  pl_p_nest <- unique(d[c("Rater", "Criterion")])
  cmp_p_nest <- mfrm_plan_comparison(f_p_nest, plans = pl_p_nest, g_data = g_p_nest, nesting = c(Rater = "Person"))
  ds_p_nest <- mfrm_d_study(cmp_p_nest$g_study, design_grid = data.frame(Rater = 4L, Criterion = 4L))
  expect_identical(cmp_p_nest$comparison$DStudyStatus, "available")
  expect_equal(cmp_p_nest$comparison$G, ds_p_nest$G, tolerance = 1e-12)
  expect_equal(cmp_p_nest$comparison$Phi, ds_p_nest$Phi, tolerance = 1e-12)

  # Disconnected unanchored JML fit is rejected for planning.
  disc <- rbind(
    data.frame(Person = c("P1", "P1", "P2", "P2"), Rater = c("R1", "R2", "R1", "R2"), Score = c(1L, 2L, 2L, 1L)),
    data.frame(Person = c("P3", "P3", "P4", "P4"), Rater = c("R3", "R4", "R3", "R4"), Score = c(1L, 2L, 2L, 1L))
  )
  bad_fit <- suppressWarnings(fit_mfrm(disc, "Person", "Rater", "Score", method = "JML", warn_connectivity = FALSE))
  expect_error(mfrm_plan_comparison(bad_fit), "not ready for planning")
})

test_that("simulate.mfrm_fit preserves RNG state, row IDs, category support, moments and person dependence", {
  d <- load_mfrmr_data("example_core")
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score")

  set.seed(777)
  seed_before <- .Random.seed
  s1 <- simulate(fit, nsim = 2L, seed = 2026L)
  seed_after <- .Random.seed
  s2 <- simulate(fit, nsim = 2L, seed = 2026L)
  s3 <- simulate(fit, nsim = 2L, seed = 2027L)
  expect_identical(seed_before, seed_after)
  expect_identical(s1, s2)
  expect_false(identical(s1, s3))
  expect_identical(dim(s1), c(fit$n_obs, 2L))
  expect_identical(names(s1), c("sim_1", "sim_2"))
  expect_identical(attr(s1, "mfrm_simulation")$calibration_uncertainty, "fixed")

  # Category support, row names, missing assignments and zero weights.
  criteria <- sort(unique(as.character(d$Criterion)))
  d_sub <- d
  bin <- d_sub$Criterion == criteria[1L]
  d_sub$Score[bin] <- as.integer(d_sub$Score[bin] >= 3L) + 1L
  d_sub$Weight <- 1.0
  rubric <- data.frame(Level = criteria, Min = 1L, Max = ifelse(criteria == criteria[1L], 2L, 4L))
  pcm <- fit_mfrm(d_sub, "Person", c("Rater", "Criterion"), "Score", model = "PCM",
                  step_facet = "Criterion", weight = "Weight", category_support = rubric,
                  control = list(mml_integration = "fixed"))

  nd <- data.frame(
    Person = c("P001", "P001", NA_character_, "P002", "P002"),
    Rater = c("R01", "R02", "R01", "R01", "R02"),
    Criterion = c(criteria[1L], criteria[2L], criteria[1L], criteria[1L], ""),
    Weight = c(1, 0, 1, 1, 1),
    row.names = paste0("row_", 1:5),
    stringsAsFactors = FALSE
  )
  sim_nd <- simulate(pcm, nsim = 200L, seed = 99L, newdata = nd)
  expect_identical(rownames(sim_nd), paste0("row_", 1:5))
  expect_true(all(is.na(sim_nd[c(2L, 3L, 5L), ])))
  expect_true(all(unlist(sim_nd[c(1L, 4L), ]) %in% 1:2))

  # Conditional category frequencies and moments match analytic probabilities within Monte Carlo error.
  cell_nd <- expand.grid(
    Person = "NewP",
    Rater = c("R01", "R03"),
    Criterion = criteria,
    stringsAsFactors = FALSE
  )
  sim_mc <- simulate(pcm, nsim = 4000L, seed = 1234L, newdata = cell_nd, theta = 0.35)
  theo_p <- predict(pcm, newdata = transform(cell_nd, theta = 0.35), type = "probs")
  cats <- 1:4
  theo_mu <- as.numeric(theo_p %*% cats)
  emp_mu <- rowMeans(sim_mc)
  expect_true(max(abs(emp_mu - theo_mu)) < 0.05)
  for (r_i in seq_len(nrow(cell_nd))) {
    emp_p <- as.numeric(table(factor(as.integer(sim_mc[r_i, ]), levels = cats))) / ncol(sim_mc)
    expect_true(max(abs(emp_p - theo_p[r_i, ])) < 0.03)
  }

  # Population simulation induces within-person correlation across ratings, whereas fixed-theta simulation does not.
  panel_nd <- expand.grid(
    Person = sprintf("N%03d", 1:250),
    Rater = c("R01", "R02"),
    Criterion = criteria[1:2],
    stringsAsFactors = FALSE
  )
  panel_nd <- panel_nd[order(panel_nd$Person), ]
  rownames(panel_nd) <- NULL
  sim_fixed0 <- simulate(fit, nsim = 1L, seed = 314L, newdata = panel_nd, theta = 0)$sim_1
  sim_pop1 <- simulate(fit, nsim = 1L, seed = 314L, newdata = panel_nd, ability = "population")$sim_1
  mat_fixed <- matrix(sim_fixed0, nrow = 250L, ncol = 4L, byrow = TRUE)
  mat_pop <- matrix(sim_pop1, nrow = 250L, ncol = 4L, byrow = TRUE)
  cor_fixed <- mean(stats::cor(mat_fixed)[upper.tri( diag(4L) )])
  cor_pop <- mean(stats::cor(mat_pop)[upper.tri( diag(4L) )])
  expect_true(abs(cor_fixed) < 0.12)
  expect_true(cor_pop > 0.25)

  # Latent-regression population simulation and round-trip batch refit on a planner-style assignment.
  persons_u <- sort(unique(as.character(d$Person)))
  pdata <- data.frame(
    Person = persons_u,
    Group = rep(c("A", "B"), length.out = length(persons_u)),
    stringsAsFactors = FALSE
  )
  reg_fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                      population_formula = ~ Group, person_data = pdata,
                      control = list(mml_integration = "fixed"))
  new_p <- data.frame(Person = c("U1", "U2"), Group = c("A", "B"), stringsAsFactors = FALSE)
  new_nd <- expand.grid(Person = c("U1", "U2"), Rater = "R01", Criterion = criteria, stringsAsFactors = FALSE)
  sim_reg <- simulate(reg_fit, nsim = 5L, seed = 55L, newdata = new_nd,
                      ability = "population", person_data = new_p)
  expect_identical(dim(sim_reg), c(nrow(new_nd), 5L))
  expect_error(simulate(reg_fit, nsim = 1L, newdata = new_nd, ability = "population"), "person_data")

  # Direct handoff to mfrm_batch_fit(score_matrix = ...).
  sim_batch <- simulate(fit, nsim = 3L, seed = 808L, ability = "population")
  bf <- mfrm_batch_fit(fit$encoding$retained_data, "Person", c("Rater", "Criterion"), "Score",
                       score_matrix = as.matrix(sim_batch), method = "JML", threads = 1L)
  expect_length(bf, 3L)
  expect_true(all(vapply(bf, function(f) isTRUE(f$converged), logical(1))))

  # estimator/model guards
  jml_fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "JML")
  expect_error(simulate(jml_fit, ability = "population"), "requires an 'MML' calibration")
  gpcm_fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = "GPCM",
                       slope_facet = "Rater", control = list(mml_integration = "fixed"))
  expect_error(simulate(gpcm_fit), "supports 'RSM' and 'PCM'")

  # Unseen explanatory level in a model with interactions fails explicitly before simulation/prediction.
  rcov <- data.frame(Rater = c("R01", "R02", "R03", "R04"), Exp = c(-1.5, -0.5, 0.5, 1.5))
  int_exp_fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                          facet_formulas = list(Rater = ~ Exp), facet_data = list(Rater = rcov),
                          facet_interactions = list(c("Rater", "Criterion")),
                          control = list(mml_integration = "fixed"))
  nd_unseen_int <- data.frame(Person = c("P001", "P001"), Rater = c("R01", "R_new"),
                              Criterion = c(criteria[1L], criteria[1L]), stringsAsFactors = FALSE)
  rcov_ext <- list(Rater = rbind(rcov, data.frame(Rater = "R_new", Exp = 0.0)))
  expect_error(simulate(int_exp_fit, nsim = 6L, newdata = nd_unseen_int, facet_data = rcov_ext),
               "Rater: R_new.*uncalibrated interaction.*Rater:Criterion")
  expect_error(predict(int_exp_fit, newdata = nd_unseen_int, facet_data = rcov_ext),
               "Rater: R_new.*uncalibrated interaction.*Rater:Criterion")

  # Unseen explanatory level on a GPCM slope_facet fails explicitly instead of defaulting slope to 1.
  gpcm_exp_fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = "GPCM",
                           step_facet = "Criterion", slope_facet = "Rater",
                           facet_formulas = list(Rater = ~ Exp), facet_data = list(Rater = rcov),
                           control = list(mml_integration = "fixed"))
  nd_unseen_sl <- data.frame(Person = "New1", Rater = "R_new",
                             Criterion = criteria[1:2], Score = c(2L, 3L), stringsAsFactors = FALSE)
  expect_error(predict(gpcm_exp_fit, newdata = nd_unseen_sl, facet_data = rcov_ext, type = "wle"),
               "Rater: R_new.*uncalibrated discrimination.*Rater")
  expect_error(predict(gpcm_exp_fit, newdata = nd_unseen_sl, facet_data = rcov_ext, type = "response"),
               "Rater: R_new.*uncalibrated discrimination.*Rater")
})
