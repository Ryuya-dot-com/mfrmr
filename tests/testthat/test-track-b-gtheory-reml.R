extract_lme4_vc <- function(fit, order_names) {
  vc <- as.data.frame(lme4::VarCorr(fit))
  out <- stats::setNames(vc$vcov, vc$grp)
  unname(out[order_names])
}

test_that("REML matches lme4::lmer on unbalanced crossed, nested, replicated, and fixed-facet designs", {
  skip_if_not_installed("lme4")

  # 1. 1-facet unbalanced crossed (p x r with 25% missing)
  set.seed(101)
  d1 <- expand.grid(Person = paste0("P", 1:18), Rater = paste0("R", 1:5), stringsAsFactors = FALSE)
  d1 <- d1[-sample(nrow(d1), 22), ]
  p_eff <- stats::setNames(rnorm(18, 0, 1.0), paste0("P", 1:18))
  r_eff <- stats::setNames(rnorm(5, 0, 0.5), paste0("R", 1:5))
  d1$Score <- 2.5 + p_eff[d1$Person] + r_eff[d1$Rater] + rnorm(nrow(d1), 0, 0.6)

  g1 <- mfrm_g_study(d1, scores = "Score", person = "Person", facets = "Rater", method = "reml")
  m1 <- lme4::lmer(Score ~ 1 + (1 | Person) + (1 | Rater), data = d1, REML = TRUE)
  expect_identical(g1$method_code, "reml")
  expect_true(g1$converged)
  expect_equal(g1$reml_loglik, as.numeric(stats::logLik(m1, REML = TRUE)), tolerance = 1e-4)
  expect_equal(g1$variance_components$Estimate, extract_lme4_vc(m1, c("Person", "Rater", "Residual")), tolerance = 1e-4)

  # 2. 2-facet unbalanced crossed (p x r x t with missing cells)
  set.seed(102)
  d2 <- expand.grid(Person = paste0("P", 1:14), Rater = paste0("R", 1:4), Task = paste0("T", 1:3),
                    stringsAsFactors = FALSE)
  d2 <- d2[-sample(nrow(d2), 35), ]
  d2$Score <- 3.0 + rnorm(14, 0, 0.9)[match(d2$Person, paste0("P", 1:14))] +
    rnorm(4, 0, 0.4)[match(d2$Rater, paste0("R", 1:4))] +
    rnorm(3, 0, 0.5)[match(d2$Task, paste0("T", 1:3))] +
    rnorm(nrow(d2), 0, 0.5)
  g2 <- mfrm_g_study(d2, scores = "Score", person = "Person", facets = c("Rater", "Task"), method = "reml")
  m2 <- lme4::lmer(Score ~ 1 + (1 | Person) + (1 | Rater) + (1 | Task) +
                     (1 | Person:Rater) + (1 | Person:Task) + (1 | Rater:Task), data = d2, REML = TRUE)
  expect_equal(g2$reml_loglik, as.numeric(stats::logLik(m2, REML = TRUE)), tolerance = 1e-4)
  expect_equal(g2$variance_components$Estimate,
               extract_lme4_vc(m2, c("Person", "Rater", "Task", "Person:Rater", "Person:Task", "Rater:Task", "Residual")),
               tolerance = 1e-3)

  # 3. 2-facet unbalanced nested (p x (r : t) with unequal raters per task + missing cells)
  set.seed(103)
  rt_map <- data.frame(
    Task = c("T1", "T1", "T1", "T2", "T2", "T3", "T3", "T3"),
    Rater = paste0("R", 1:8),
    stringsAsFactors = FALSE
  )
  d3 <- merge(expand.grid(Person = paste0("P", 1:16), Rater = paste0("R", 1:8), stringsAsFactors = FALSE),
              rt_map, by = "Rater")
  d3 <- d3[-sample(nrow(d3), 24), ]
  d3$RT <- paste0(d3$Rater, ":", d3$Task)
  d3$Score <- 2.0 + rnorm(16, 0, 1.1)[match(d3$Person, paste0("P", 1:16))] +
    rnorm(3, 0, 0.45)[match(d3$Task, paste0("T", 1:3))] +
    rnorm(8, 0, 0.55)[match(d3$Rater, paste0("R", 1:8))] +
    rnorm(nrow(d3), 0, 0.5)
  g3 <- mfrm_g_study(d3, scores = "Score", person = "Person", facets = c("Rater", "Task"),
                     nesting = c(Rater = "Task"), method = "reml")
  m3 <- lme4::lmer(Score ~ 1 + (1 | Person) + (1 | Task) + (1 | Rater:Task) + (1 | Person:Task),
                   data = d3, REML = TRUE)
  expect_equal(g3$reml_loglik, as.numeric(stats::logLik(m3, REML = TRUE)), tolerance = 1e-4)
  g3_nms <- sub(".*,e$", "Residual", g3$variance_components$Component)
  expect_equal(unname(stats::setNames(g3$variance_components$Estimate, g3_nms)[
                 c("Person", "Task", "Rater:Task", "Person:Task", "Residual")]),
               extract_lme4_vc(m3, c("Person", "Task", "Rater:Task", "Person:Task", "Residual")),
               tolerance = 1e-3)

  # 4. Replicated cells (p x r with duplicates)
  set.seed(104)
  d4 <- expand.grid(Person = paste0("P", 1:12), Rater = paste0("R", 1:4), Rep = 1:2, stringsAsFactors = FALSE)
  d4 <- d4[-sample(nrow(d4), 14), ]
  d4$Score <- 3.0 + rnorm(12, 0, 1.0)[match(d4$Person, paste0("P", 1:12))] +
    rnorm(4, 0, 0.5)[match(d4$Rater, paste0("R", 1:4))] +
    rnorm(48, 0, 0.4)[as.integer(interaction(d4$Person, d4$Rater))] +
    rnorm(nrow(d4), 0, 0.35)
  g4 <- mfrm_g_study(d4, scores = "Score", person = "Person", facets = "Rater", method = "reml")
  m4 <- lme4::lmer(Score ~ 1 + (1 | Person) + (1 | Rater) + (1 | Person:Rater), data = d4, REML = TRUE)
  expect_true(g4$has_replicates)
  expect_equal(g4$reml_loglik, as.numeric(stats::logLik(m4, REML = TRUE)), tolerance = 1e-4)
  expect_equal(g4$variance_components$Estimate,
               extract_lme4_vc(m4, c("Person", "Rater", "Person:Rater", "Residual")),
               tolerance = 1e-3)

  # 5. Fixed facet + missing cells + nesting (full suite)
  if (identical(Sys.getenv("NOT_CRAN"), "true")) {
  set.seed(105)
  d5 <- merge(
    expand.grid(Person = paste0("P", 1:12), Rater = paste0("R", 1:6), Criterion = c("C1", "C2"),
                stringsAsFactors = FALSE),
    data.frame(Task = c("T1", "T1", "T1", "T2", "T2", "T2"), Rater = paste0("R", 1:6), stringsAsFactors = FALSE),
    by = "Rater"
  )
  d5 <- d5[-sample(nrow(d5), 28), ]
  d5$Score <- 2.5 + 0.6 * (d5$Criterion == "C2") +
    rnorm(12, 0, 0.9)[match(d5$Person, paste0("P", 1:12))] +
    rnorm(6, 0, 0.4)[match(d5$Rater, paste0("R", 1:6))] +
    rnorm(nrow(d5), 0, 0.45)
  g5 <- mfrm_g_study(d5, scores = "Score", person = "Person", facets = c("Rater", "Task", "Criterion"),
                     nesting = c(Rater = "Task"),
                     facet_roles = c(Rater = "random", Task = "random", Criterion = "fixed"),
                     fixed_weights = list(Criterion = c(C1 = 0.7, C2 = 0.3)),
                     method = "reml")
  m5 <- lme4::lmer(Score ~ Criterion + (1 | Person) + (1 | Task) + (1 | Rater:Task) +
                     (1 | Person:Task) + (1 | Person:Criterion) + (1 | Task:Criterion) +
                     (1 | Rater:Task:Criterion) + (1 | Person:Rater:Task) + (1 | Person:Task:Criterion),
                   data = d5, REML = TRUE)
  expect_equal(g5$reml_loglik, as.numeric(stats::logLik(m5, REML = TRUE)), tolerance = 1e-3)
  expect_equal(g5$fixed_effects$Estimate, unname(lme4::fixef(m5)), tolerance = 1e-3)
  expect_equal(g5$design$fixed_weights$Criterion, c(C1 = 0.7, C2 = 0.3))
  expect_true(all(g5$variance_components$Estimate >= 0))
  expect_identical(g5$variance_components$Role[g5$variance_components$Component == "Person:Criterion"], "universe")
  expect_equal(g5$variance_components$FixedMultiplier[g5$variance_components$Component == "Person:Criterion"],
               0.7^2 + 0.3^2, tolerance = 1e-12)
  }
})

test_that("REML boundary-zero estimates produce valid one-sided profile-likelihood CIs", {
  set.seed(201)
  d <- expand.grid(Person = paste0("P", 1:25), Rater = paste0("R", 1:6), stringsAsFactors = FALSE)
  # Pure person + noise (true rater variance = 0)
  d$Score <- rnorm(25, 0, 1.2)[match(d$Person, paste0("P", 1:25))] + rnorm(nrow(d), 0, 0.5)
  g <- mfrm_g_study(d, scores = "Score", person = "Person", facets = "Rater", method = "reml")
  expect_true(g$variance_components$Boundary[g$variance_components$Component == "Rater"])
  expect_equal(g$variance_components$Estimate[g$variance_components$Component == "Rater"], 0)

  ci <- stats::confint(g, level = 0.95)
  st <- attr(ci, "status")
  expect_identical(unname(ci["Rater", 1L]), 0)
  expect_true(is.finite(ci["Rater", 2L]) && ci["Rater", 2L] > 0)
  expect_identical(unname(st["Rater"]), "reml_profile_boundary")
  expect_true(all(is.finite(ci["Person", ])))
  expect_true(all(is.finite(ci["G", ])))
  expect_true(all(is.finite(ci["Phi", ])))
})

test_that("REML multivariate components are guaranteed symmetric PSD under missingness", {
  set.seed(301)
  n_p <- if (identical(Sys.getenv("NOT_CRAN"), "true")) 20L else 10L
  d <- expand.grid(Person = paste0("P", seq_len(n_p)), Rater = paste0("R", 1:4), Task = paste0("T", 1:2),
                   stringsAsFactors = FALSE)
  d <- d[-sample(nrow(d), min(25L, floor(nrow(d) * 0.16))), ]
  p_lat <- rnorm(n_p, 0, 1.0)[match(d$Person, paste0("P", seq_len(n_p)))]
  d$S1 <- p_lat + rnorm(nrow(d), 0, 0.5)
  d$S2 <- 0.8 * p_lat + rnorm(nrow(d), 0, 0.6)
  d$S3 <- 0.6 * p_lat + rnorm(nrow(d), 0, 0.7)

  g <- mfrm_g_study(d, scores = c("S1", "S2", "S3"), person = "Person",
                    facets = c("Rater", "Task"), weights = c(0.5, 0.3, 0.2), method = "reml")
  expect_length(g$components, nrow(g$variance_components))
  for (u in seq_along(g$components)) {
    M <- g$components[[u]]
    expect_equal(M, t(M), tolerance = 1e-12)
    evs <- eigen(M, symmetric = TRUE, only.values = TRUE)$values
    expect_gte(min(evs), -1e-10)
  }
  ds_w <- mfrm_d_study(g, design_grid = data.frame(Rater = c(1, 2, 4), Task = c(1, 2, 2)),
                       weights = c(0.6, 0.2, 0.2))
  expect_true(all(ds_w$RelErrorVar >= 0))
  expect_true(all(ds_w$AbsErrorVar >= 0))
  expect_true(all(is.finite(ds_w$G)))
})

test_that("mfrm_d_study(plan = ...) evaluates balanced, partial double-scoring, and multi-plan lists", {
  d <- load_mfrmr_data("example_core")
  g_reml <- mfrm_g_study(d, scores = "Score", person = "Person", facets = c("Rater", "Criterion"), method = "reml")
  g_urg <- mfrm_g_study(d, scores = "Score", person = "Person", facets = c("Rater", "Criterion"), method = "urgenova")

  # Balanced plan matches grid projection identically
  plan_1r <- expand.grid(Person = paste0("X", 1:10), Rater = "R1", Criterion = c("C1", "C2"),
                         stringsAsFactors = FALSE)
  plan_2r <- expand.grid(Person = paste0("X", 1:10), Rater = c("R1", "R2"), Criterion = c("C1", "C2"),
                         stringsAsFactors = FALSE)
  p_grid1 <- mfrm_d_study(g_reml, design_grid = data.frame(Rater = 1, Criterion = 2))
  res_1r <- mfrm_d_study(g_reml, plan = plan_1r)
  expect_equal(res_1r$G, p_grid1$G, tolerance = 1e-10)
  expect_equal(res_1r$Phi, p_grid1$Phi, tolerance = 1e-10)

  # Partial double scoring (80% 1-rater, 20% 2-rater) lies strictly between 1-rater and 2-rater
  plan_mix <- rbind(
    expand.grid(Person = paste0("X", 1:8), Rater = "R1", Criterion = c("C1", "C2"), stringsAsFactors = FALSE),
    expand.grid(Person = paste0("X", 9:10), Rater = c("R1", "R2"), Criterion = c("C1", "C2"), stringsAsFactors = FALSE)
  )
  cmp <- mfrm_d_study(g_reml, plan = list(single = plan_1r, partial20 = plan_mix, double = plan_2r))
  expect_equal(nrow(cmp), 3L)
  expect_identical(cmp$Plan, c("single", "partial20", "double"))
  expect_true(cmp$G[2L] >= cmp$G[1L] && cmp$G[2L] <= cmp$G[3L])
  expect_true(cmp$MinRelSEM[2L] <= cmp$MaxRelSEM[2L])
  psem <- attr(cmp, "person_sem")
  expect_equal(nrow(psem), 30L)
  expect_true(all(c("Plan", "Person", "Ratings", "RelSEM", "AbsSEM") %in% names(psem)))

  # Works identically on urgenova G-study objects too
  cmp_urg <- mfrm_d_study(g_urg, plan = list(single = plan_1r, partial20 = plan_mix))
  expect_equal(nrow(cmp_urg), 2L)
  expect_true(all(is.finite(cmp_urg$G)))
})

test_that("Workflow g_method = 'auto' selects REML for incomplete/nested fixed facets and supports all S3 methods", {
  d <- load_mfrmr_data("example_core")
  n_p <- 16L
  d_sub <- d[d$Person %in% utils::head(unique(d$Person), n_p), , drop = FALSE]
  d_miss <- d_sub[-c(1, 5, 12, 20), , drop = FALSE]
  d_miss$Score[3] <- NA

  wf <- mfrm_workflow(d_miss, "Person", c("Rater", "Criterion"), "Score") |>
    step_mfrm_gtheory(g_facet_roles = c(Rater = "random", Criterion = "fixed"), g_method = "auto")
  expect_identical(wf$gtheory$method_code, "reml")
  expect_true(wf$gtheory$converged)

  # S3 contract verification (avoid recomputing identical profile CIs twice on CRAN)
  expect_true(is.matrix(stats::vcov(wf$gtheory)))
  if (identical(Sys.getenv("NOT_CRAN"), "true")) {
    ci <- stats::confint(wf$gtheory)
    expect_true(is.matrix(ci))
    tb_g <- tidy(wf$gtheory, component = "g_study")
    expect_true(all(c("Component", "Estimate", "conf.low", "conf.high", "interval_status") %in% names(tb_g)))
  }
  tb_d <- tidy(wf$gtheory, component = "d_study")
  expect_true(nrow(tb_d) > 0L)
  sm <- summary(wf$gtheory)
  expect_true(!is.null(sm$fixed_effects) && is.finite(sm$reml_loglik))
  txt <- paste(utils::capture.output(print(wf$gtheory)), collapse = "\n")
  expect_match(txt, "Sparse REML")
  expect_s3_class(plot(wf$gtheory, type = "dstudy"), "ggplot")
  expect_s3_class(plot(wf$gtheory, type = "variance"), "ggplot")

  # mfrm_analysis forwards g_method and renders cleanly (reuse fast fixed quadrature on CRAN)
  if (identical(Sys.getenv("NOT_CRAN"), "true")) {
    ana <- mfrm_analysis(d_miss, "Person", c("Rater", "Criterion"), "Score",
                         g_facet_roles = c(Rater = "random", Criterion = "fixed"), g_method = "auto")
    expect_identical(ana$gtheory$method_code, "reml")
    md <- render_mfrm_report(ana)
    expect_match(md, "REML model")
  } else {
    ana <- mfrm_analysis(d_miss, "Person", c("Rater", "Criterion"), "Score",
                         measure = list(control = list(mml_integration = "fixed", quad_points = 15L)),
                         gtheory = list(g_facet_roles = c(Rater = "random", Criterion = "fixed"),
                                        g_method = "auto"))
    expect_identical(ana$gtheory$method_code, "reml")
  }
})

test_that("repeated REML updates match dense GLS at zero and positive variances", {
  d <- expand.grid(Person = 1:6, Rater = 1:4)[-c(2, 7, 16), ]
  X <- cbind(1, seq_len(nrow(d)) %% 3 == 0)
  y <- with(d, sin(Person * Rater) + Rater / 3)
  Z <- lapply(d, function(id) Matrix::sparseMatrix(i = seq_along(id), j = id, x = 1))
  cache <- .mfrm_reml_cache(X, Z)
  rhs <- Matrix::solve(cache$chol0, cbind(cache$ZtX, as.numeric(Matrix::crossprod(cache$Z, y))),
                       system = "P")
  for (v in list(c(.2, 0, .7), c(0, 1.1, .4), c(.5, .3, .9))) {
    fit <- .mfrm_reml_eval(cache, rhs, crossprod(X, y)[, 1L], sum(y^2),
                           sqrt(v[1:2] / v[3]), sigma2_e = v[3])
    V <- v[3] * diag(nrow(d)) + v[1] * outer(d$Person, d$Person, "==") +
      v[2] * outer(d$Rater, d$Rater, "==")
    W <- solve(V)
    H <- crossprod(X, W %*% X)
    beta <- solve(H, crossprod(X, W %*% y))
    r <- y - X %*% beta
    dev <- (nrow(d) - ncol(X)) * log(2 * pi) + determinant(V)$modulus +
      determinant(H)$modulus + drop(crossprod(r, W %*% r))
    expect_equal(fit$beta, as.numeric(beta), tolerance = 1e-12)
    expect_equal(fit$dev, as.numeric(dev), tolerance = 1e-12)
  }
})
