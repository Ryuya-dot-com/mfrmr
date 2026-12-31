test_that("an EAP pass requires an attainable total, independent of the evaluation grid", {
  f <- make_core_mml()
  plan <- expand.grid(Rater = c("R01", "R02"),
                      Criterion = c("Content", "Organization", "Language", "Accuracy"))
  run <- function(g, cut) classification_table(f, plan, theta = g, theta_weights = 1 * (g %in% c(0, 4)),
    cut_scores = list(logit = 2.25), score_cuts = list(category_sum = 24), operational_cuts = list(logit = cut))
  # Independent posterior mean and probability for a perfect response.
  ptop <- function(x) {
    p <- rep(1, length(x))
    for (j in seq_len(nrow(plan))) {
      b <- sum(f$facets$Estimate[f$facets$Level %in% unlist(lapply(plan[j, ], as.character))])
      w <- exp(sweep(outer(x - b, 0:3), 2, c(0, cumsum(f$steps$Estimate))))
      p <- p * w[, 4] / rowSums(w)
    }
    p
  }
  density <- function(x) dnorm(x, f$population$coefficients, f$population$sigma) * ptop(x)
  area <- function(g) integrate(g, -12, 12, rel.tol = 1e-11)$value
  top <- area(function(x) x * density(x)) / area(density)
  expect_true(2.2 < top && top < 2.25)
  grid <- c(seq(-3, 0, length.out = 23), 4)
  for (g in list(grid, sort(c(grid, -.1)), seq(-3, 4, .025))) {
    no <- run(g, 2.25)
    yes <- run(g, 2.2)
    a <- no$eap_normal
    b <- yes$eap_normal
    expect_identical(a$basis, "eap_by_category_sum")
    expect_equal(max(a$decisions$Estimate), top, tolerance = 1e-9)
    expect_true(all(diff(a$decisions$Estimate) > 0))
    expect_equal(a$marginal$Accuracy, .5)
    expect_equal(subset(a$table, Theta == 4)$Accuracy, 0)
    expect_equal(subset(b$table, Theta == 4)$Accuracy, ptop(4), tolerance = 1e-10)
    expect_equal(b$marginal$Accuracy, subset(yes$marginal, Method == "lee_sum")$Accuracy)
    expect_equal(sum(b$classification_matrix$Probability), 1)
    expect_equal(no$scores, yes$scores)
  }
})

test_that("EAP respects PCM support, multiple cuts and numerically unresolved decisions", {
  d <- load_mfrmr_data("example_core")
  d$Score[d$Criterion == "Content"] <- pmax(2, d$Score[d$Criterion == "Content"])
  support <- data.frame(Level = c("Content", "Organization", "Language", "Accuracy"),
                        Min = c(2, 1, 1, 1), Max = 4)
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                model = "PCM", step_facet = "Criterion", category_support = support)
  plan <- data.frame(Rater = "R01", Criterion = c("Content", "Language"))
  run <- function(cuts) classification_table(f, plan, cut_scores = list(logit = cuts),
    score_cuts = list(category_sum = rep(2, length(cuts))), theta = 0, theta_weights = 1)$eap_normal
  x <- run(c(-.5, .5))
  expect_identical(x$status, "available")
  expect_equal(x$decisions$SumScore, 1:6)
  expect_equal(sum(x$probabilities$Probability), 1)
  expect_equal(x$decisions$Category, 1L + findInterval(x$decisions$Estimate, c(-.5, .5)))
  near <- run(x$decisions$Estimate[3] + 1e-13)
  expect_identical(near$status, "eap_cut_unresolved")
  expect_true(all(is.na(near$probabilities$Probability)))
  expect_true(is.na(near$marginal$Accuracy))
})

test_that("a total cannot replace a slope-weighted or block response pattern", {
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = "GPCM", slope_facet = "Criterion")
  tst <- fit_mfrm_testlet(d, "Person", "Rater", c("Rater", "Criterion"), "Score",
                          fixed_testlet_variance = .2, quad_points = 15L, inner_quad_points = 9L)
  plan <- expand.grid(Rater = c("R01", "R02"), Criterion = c("Content", "Language"))
  run <- function(x, p = plan) classification_table(x, p, cut_scores = list(logit = .2),
    score_cuts = list(category_sum = 4), theta = c(-1, 1), theta_weights = c(1, 1),
    readiness_policy = "review")
  gs <- run(f)
  ts <- run(tst)
  expect_identical(gs$eap_normal$status, "eap_requires_slope_patterns")
  expect_identical(ts$eap_normal$status, "eap_requires_testlet_patterns")
  for (out in list(gs, ts)) {
    e <- out$eap_normal
    expect_true(all(e$table$Status == e$status))
    expect_true(all(is.na(e$classification_matrix$Probability)))
    expect_true(all(is.na(e$table$Accuracy)))
    expect_true(all(is.finite(out$marginal$Accuracy)))
    expect_true(any(grepl(e$status, out$notes, fixed = TRUE)))
  }
  same <- run(f, plan[1:2, ])
  expect_identical(same$eap_normal$status, "available")
  expect_true(all(is.finite(same$eap_normal$table$Accuracy)))
})

test_that("an exact EAP tie enters the higher category on a symmetric plan", {
  counts <- c(14, 6, 10, 10)
  d <- data.frame(Person = rep(1:40, 2), Item = rep(c("A", "B"), each = 40),
    Score = c(rep(c(1, 0, 1, 0), counts), rep(c(0, 1, 1, 0), counts)))
  expect_warning(f <- fit_mfrm(d, "Person", "Item", "Score", population_sd = 1),
                 class = "mfrm_fixed_population_warning")
  x <- classification_table(f, data.frame(Item = c("A", "B")), cut_scores = list(logit = 0),
                            score_cuts = 1, theta = 1)
  expect_identical(x$eap_normal$status, "available")
  expect_identical(x$eap_normal$decisions$Category, c(1L, 2L, 2L))
  expect_equal(x$eap_normal$decisions$Estimate[2], 0)
  expect_equal(x$eap_normal$table$Accuracy, x$table$Accuracy[x$table$Method == "lee_sum"])
})

test_that("known halo blocks independent calibration resampling but retains the hypothetical plan", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  declared <- make_halo_mml()
  a <- unique(d[d$Rater == "R01", fs])
  run <- function(f, reps) classification_table(f, a, additional_plan = transform(a, Rater = "R04"),
    cut_scores = list(logit = 0), theta = c(-1, 1), theta_weights = c(1, 1),
    score_cuts = 6, combined_score_cuts = 12, calibration_reps = reps, calibration_seed = 426)
  expect_warning(x <- run(declared, 3), "local_dependence")
  tab <- x$additional$calibration$summary
  expect_identical(tab$Reason, "local_dependence")
  expect_equal(tab$Attempted, 0L)
  expect_true(is.na(tab$BootstrapSE))
  expect_null(x$additional$calibration$replicates)
  expect_true(any(grepl("hypothetical plan", x$notes, fixed = TRUE)))
  expect_warning(y <- run(make_core_mml(), 3), "4000 usable")
  expect_equal(y$additional$calibration$summary$Attempted, 3L)
  fields <- setdiff(names(y$additional$marginal), c("SourceRecordStatus", "SourceRecordHold"))
  expect_equal(x$additional$marginal[fields], y$additional$marginal[fields])
  expect_identical(x$additional$marginal$SourceRecordHold, "local_dependence")
  expect_identical(y$additional$marginal$SourceRecordHold, "")
})

test_that("automatic refinement preserves checks across fixed and adaptive orders", {
  d <- load_mfrmr_data("example_core")
  run <- function(rule) suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"),
    "Score", population_sd = 2, mml_integration = rule, quad_points = 5L))
  auto <- run("auto")
  expect_true(length(auto$quadrature_check$fixed_history) > 1L)
  expect_true(auto$quadrature_check$stable)
  # Recompute every intermediate result with full inference, even if discarded.
  manual <- run("fixed")
  for (step in auto$quadrature_check$fixed_history) {
    manual <- .mfrm_refine_quadrature_once(manual)
    expect_identical(step, manual$quadrature_check)
  }
  expect_false(manual$quadrature_check$stable)
  expect_false(manual$readiness$ready)
  reference <- .mfrm_run_quad_sequence(manual, adaptive = TRUE, limit = 255, initial = 5L)
  expect_identical(auto$quadrature_check$history, reference$quadrature_check$history)
  for (k in c("population", "person", "facets", "steps", "readiness", "xi_covariance_model"))
    expect_identical(auto[[k]], reference[[k]])
})

test_that("a WLE pilot keeps primary scores and full diagnostics across bootstrap draws", {
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  fit <- fit_mfrm(d, "Person", facets, "Score", person_score = "WLE")
  pilot <- unserialize(serialize(fit, NULL))
  a <- unique(d[d$Rater == "R01", facets])
  b <- transform(a, Rater = "R02")
  run <- function(f, reps = 0L) classification_table(f, a, additional_plan = b,
    score_cuts = 6, combined_score_cuts = 12,
    theta = c(-1, -.5, .5, -1), theta_weights = rep(.25, 4),
    calibration_reps = reps, calibration_seed = 41L)$additional
  expect_warning(x <- run(fit, 2L), "4000 usable")
  expect_identical(fit, pilot)
  d$Score <- simulate(fit, ability = "population", seed = 41L)[[1L]]
  full <- fit_mfrm(d, "Person", facets, "Score", person_score = "WLE",
                   rating_min = 1, rating_max = 4)
  expected <- run(full)
  expect_equal(x$calibration$replicates$ErrorReduction[1], expected$marginal$ErrorReduction)
  expect_equal(unname(x$calibration$by_score[1, ]), expected$by_score$ErrorReduction)
})
