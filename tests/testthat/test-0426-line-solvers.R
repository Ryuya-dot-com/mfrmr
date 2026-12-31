test_that("concentrated posteriors resolve cuts on either side of a mode", {
  d <- expand.grid(Person = 1:8, Task = 1:10, Rater = 1:20)
  d$Score <- with(d, (Task + Rater + Person) %% 2)
  plan <- list(plan = d[1:3], rater = "Rater", dependence = "independent",
               missing = "none", sharing = "none")
  for (s in c(4, 10)) {
    c0 <- if (s == 4) .235 else .205
    wf <- suppressWarnings(mfrm_analysis(
      d, "Person", c("Task", "Rater"), "Score", rating_min = 0, rating_max = 1,
      population_sd = s, rating_records = plan, cut_scores = list(fair = plogis(c0))))
    # Every item and rater is balanced, each person has 100 successes.
    expect_lt(max(abs(wf$fit$facets$Estimate)), 1e-10)
    unscaled <- function(t) exp(dnorm(t, 0, s, log = TRUE) + 100 * log(4 * dlogis(t)))
    tail_p <- integrate(unscaled, c0, Inf, rel.tol = 1e-12)$value /
      integrate(unscaled, -Inf, Inf, rel.tol = 1e-12)$value
    decisions <- summary(wf)$decisions
    expect_identical(decisions$InferenceStatus, "ready")
    expect_equal(decisions$ClearFail_Model, if (tail_p <= .05) 8 else 0)
    cuts <- plogis(c(-c0, 0, c0))
    screen <- .tidymfrm_cut_decisions(wf$fit, cuts, by_person = TRUE)
    by_id <- attr(screen, "person_decisions")
    expect_equal(by_id$ModelScreenValue,
                 c(1 - tail_p, .5, tail_p)[match(by_id$CutFairM, cuts)], tolerance = 1e-8)
  }
})

test_that("the requested iteration budget includes JML refinement", {
  d <- load_mfrmr_data("example_core")
  for (limit in c(1L, 3L)) {
    for (i in 1:5) {
      ctrl <- list(maxit = limit)
      if (i == 4L) ctrl <- c(ctrl, list(facet_shrinkage = "laplace", facet_prior_sd = 1))
      f <- suppressWarnings(fit_mfrm(
        d, "Person", c("Rater", "Criterion"), "Score", rating_min = 1, rating_max = 4,
        method = c("JML", "JML_jeffreys", "JML", "JML", "MML")[i],
        model = if (i == 3L) "GMFRM" else "RSM", slope_facet = if (i == 3L) "Rater",
        control = ctrl))
      expect_lte(f$iterations, limit)
      if (limit == 1L) {
        expect_false(f$converged)
        expect_false(f$readiness$ready)
      }
    }
  }
})

test_that("conditioning removes a common shift while WLE retains it", {
  for (m in c(2, 9)) {
    d <- expand.grid(Person = 1:9, Task = if (m == 2) 1:4 else 1:9)
    d$Score <- with(d, (Task + Person) %% m)
    run <- function(shift) {
      a <- data.frame(Facet = "Task", Level = unique(d$Task), Anchor = shift)
      fit_mfrm(d, "Person", "Task", "Score", rating_min = 0, rating_max = m - 1,
               method = "CML", anchors = a)
    }
    f <- run(0)
    for (shift in c(-1, 1) * (floor(250 / (m - 1)) + 1)) {
      g <- run(shift)
      expect_true(g$readiness$ready)
      expect_equal(g$loglik, f$loglik, tolerance = 1e-10)
      expect_equal(g$person$Estimate - shift, f$person$Estimate, tolerance = 1e-8)
      expect_equal(g$steps$Estimate, f$steps$Estimate)
    }
  }
})

test_that("profile searches resolve newly active integration axes", {
  for (n in 3:6) {
    d <- expand.grid(Criterion = 0:1, Rater = 1:2, Person = seq_len(n))
    d$Score <- with(d, ifelse(Rater == 1, Criterion, Person %% 2))
    a <- data.frame(Facet = rep(c("Criterion", "Rater"), each = 2),
                    Level = c(0:1, 1:2), Anchor = 0)
    fit <- fit_mfrm_testlet(d, testlet = "Rater", facets = c("Criterion", "Rater"),
                            rating_min = 0, rating_max = 1, fixed_population_mean = 0,
                            fixed_person_variance = 0, anchors = a)
    ci <- confint(fit, "variance", interval = "profile")[3, ]
    # With only block variance free the likelihood factors into two
    # independent integrals per person, for the 01 and 00 (or 11) blocks.
    ll <- function(v) {
      x <- integrate(function(u) dnorm(u) * dlogis(sqrt(v) * u),
                     -Inf, Inf, rel.tol = 1e-12)$value
      n * log(x * (.5 - x))
    }
    drop <- function(v) 2 * (ll(0) - ll(v)) - qchisq(.95, 1)
    expect_true(fit$readiness$ready)
    if (drop(16) < 0) {
      expect_false(ci$Interval)
      expect_identical(ci$Status, "Profile upper bound at search cap")
    } else {
      expect_identical(ci$Status, "Profile boundary")
      expect_equal(ci$Lower, 0)
      expect_lt(abs(drop(ci$Upper)), 2e-5)
    }
  }
})

test_that("testlets with no fixed facets return typed empty facet tables", {
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm_testlet(d, testlet = "Rater", repeated_ratings = "independent",
                        rating_min = 1, rating_max = 4)
  f <- unserialize(serialize(f, NULL))
  expect_true(f$readiness$ready)
  for (se in c("model", "sandwich")) {
    ci <- confint(f, "facets", se_type = se)
    expect_equal(nrow(ci), 0L)
    expect_identical(ci$SEType, character())
    expect_identical(summary(f, se_type = se)$facets, ci)
    expect_identical(tidy(f, se_type = se)$inference_status, character())
    expect_equal(nrow(confint(f, "variance", se_type = se)), 3L)
  }
})

test_that("testlet residuals are invariant to a common score offset", {
  d <- load_mfrmr_data("example_core")
  run <- function(b, labels = FALSE) {
    x <- transform(d, Score = Score + b)
    args <- if (labels) list(rating_levels = b + 1:4) else list(rating_min = b + 1, rating_max = b + 4)
    f <- do.call(fit_mfrm_testlet, c(list(data = x, testlet = "Rater",
                facets = c("Rater", "Criterion"), fixed_testlet_variance = 0), args))
    expect_true(f$readiness$ready)
    residuals(f, type = "pearson")
  }
  baseline <- run(0)
  expect_true(all(is.finite(baseline)))
  for (labels in c(FALSE, TRUE)) expect_equal(run(1e8, labels), baseline, tolerance = 1e-10)
})
