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
    expect_exact(decisions$InferenceStatus, "ready")
    expect_value(decisions$ClearFail_Model, if (tail_p <= .05) 8 else 0)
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
      expect_flag(g$readiness$ready)
      expect_equal(g$loglik, f$loglik, tolerance = 1e-10)
      expect_equal(g$person$Estimate - shift, f$person$Estimate, tolerance = 1e-8)
      expect_value(g$steps$Estimate, f$steps$Estimate)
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
    expect_flag(fit$readiness$ready)
    if (drop(16) < 0) {
      expect_false(ci$Interval)
      expect_exact(ci$Status, "Profile upper bound at search cap")
    } else {
      expect_exact(ci$Status, "Profile boundary")
      expect_value(ci$Lower, 0)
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
    expect_value(nrow(ci), 0L)
    expect_exact(ci$SEType, character())
    expect_exact(summary(f, se_type = se)$facets, ci)
    expect_exact(tidy(f, se_type = se)$inference_status, character())
    expect_value(nrow(confint(f, "variance", se_type = se)), 3L)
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

test_that("PCM conditional likelihood and curvature agree with complete pattern enumeration", {
  # Shift each task to zero for enumeration. The three rosters have
  # observed totals {1, 3}, {2, 3} and {2}, with maxima 5, 4 and 3.
  support <- data.frame(Level = c("A", "B", "C"), Min = c(1, 2, 1), Max = c(2, 4, 3))
  patterns <- expand.grid(A = 0:1, B = 0:2, C = 0:2)
  total <- rowSums(patterns)
  panel <- function(tasks, keep) {
    z <- patterns[keep, ]
    # A second person with the same pattern moves the MLE away from zero.
    y <- rbind(z, z[1, ])
    ids <- paste0(paste(tasks, collapse = ""), seq_len(nrow(y)))
    do.call(rbind, lapply(tasks, function(task) data.frame(
      Person = ids, Task = task, Score = y[[task]] + support$Min[match(task, support$Level)])))
  }
  d <- rbind(panel(c("A", "B", "C"), total %in% c(1, 3)),
             panel(c("B", "C"), rev(which(patterns$A == 0 & total %in% c(2, 3)))),
             panel(c("A", "C"), patterns$B == 0 & total == 2))
  fit <- function(x) fit_mfrm(x, "Person", "Task", "Score", model = "PCM", method = "CML",
    step_facet = "Task", category_support = support, rating_min = 1, rating_max = 4)
  f <- fit(d)
  expect_true(f$readiness$ready && f$iterations > 1L)
  expect_identical(names(f$xi), c("Task:A", "Task:B", "B:Step_1", "C:Step_1"))
  # Centred locations give A-C and B-C. For two centred thresholds,
  # only the middle score has a nonzero cumulative step coefficient.
  S <- with(patterns, -cbind(A - C, B - C, B == 1, C == 1))
  ll <- 0
  score <- numeric(4)
  info <- matrix(0, 4, 4)
  for (x in split(d, d$Person)) {
    y <- x$Score - support$Min[match(x$Task, support$Level)]
    absent <- setdiff(names(patterns), x$Task)
    ok <- total == sum(y) & rowSums(patterns[absent]) == 0
    observed <- which(rowSums(sweep(as.matrix(patterns[ok, x$Task]), 2, y)^2) == 0)
    z <- S[ok, , drop = FALSE]
    delta <- sweep(z, 2, z[observed, ])
    mass <- exp(drop(delta %*% f$xi))
    ll <- ll - log(sum(mass))
    p <- mass / sum(mass)
    mu <- drop(crossprod(p, delta))
    score <- score - mu
    info <- info + crossprod(delta, p * delta) - tcrossprod(mu)
  }
  expect_lt(abs(f$loglik - ll), 1e-10)
  expect_lt(max(abs(score)), 1e-7)
  expect_equal(unname(f$xi_information), unname(info), tolerance = 1e-10)
  expect_equal(unname(f$xi_covariance_model), unname(solve(info)), tolerance = 1e-10)
  reversed <- fit(d[nrow(d):1, ])
  expect_equal(reversed$xi, f$xi, tolerance = 1e-8)
  expect_equal(reversed$xi_information, f$xi_information, tolerance = 1e-8)
})

test_that("balanced binary ratings have exact initial JML and fully anchored CML likelihoods", {
  d <- expand.grid(Person = 1:8, Task = 1:2)
  d$Score <- with(d, (Task + Person) %% 2)
  f <- fit_mfrm(d, "Person", "Task", "Score", method = "JML", control = list(maxit = 1L))
  expect_true(f$converged && f$iterations == 1L)
  expect_lt(abs(f$loglik + nrow(d) * log(2)), 1e-12)
  expect_lt(max(abs(c(f$xi, f$person$Estimate))), 1e-12)
  a <- data.frame(Facet = "Task", Level = 1:2, Anchor = c(-.5, .5))
  g <- fit_mfrm(d, "Person", "Task", "Score", method = "CML", anchors = a)
  expect_equal(dim(g$xi_information), c(0L, 0L))
  # Four 10 and four 01 patterns have conditional odds exp(1).
  expect_lt(abs(g$loglik - 4 * log(dlogis(1))), 1e-12)
})

test_that("revisiting a quadrature order preserves its likelihood and posterior variance", {
  d <- expand.grid(Person = 1:8, Task = 1:2)
  d$Score <- with(d, (Task + Person) %% 2)
  encode <- function(sd) .mfrm_encode_dataset(d, "Person", "Task", "Score",
    method_in = "MML", population_formula = ~ 0, population_sd = sd)
  # Reuse the smallest rule at a different population SD, then revisit it
  # after cycling through more than eight orders.
  orders <- c(seq(5L, 19L, 2L), 5L, 21L, 23L, 5L)
  sd <- c(1, 1.5)
  enc <- lapply(sd, encode)
  errors <- vapply(seq_along(orders), function(k) {
    q <- orders[k]
    j <- if (k == 9L) 2L else 1L
    f <- mfrm_cpp_fast_fit_spec(enc[[j]], list(method_code = 2L, quad_points = q))
    if (!isTRUE(f$converged) || length(f$person_se) != 8L || length(f$person_est) != 8L) return(Inf)
    # Golub-Welsch for a normal measure. Each person contributes one 0 and one 1.
    J <- matrix(0, q, q)
    i <- seq_len(q - 1L)
    J[cbind(i, i + 1L)] <- sqrt(i)
    gh <- eigen(J + t(J), symmetric = TRUE)
    theta <- gh$values * sd[j]
    mass <- dlogis(theta) * gh$vectors[1, ]^2
    variance <- sum(mass * theta^2) / sum(mass)
    max(abs(c(f$loglik - 8 * log(sum(mass)), f$person_est, f$person_se^2 - variance)))
  }, numeric(1))
  expect_lt(max(errors), 1e-10)
})

test_that("Henderson covariance matches dense projections with unequal and singleton groups", {
  n <- 37L
  i <- seq_len(n)
  groups <- list(i, rev(i), 1L + i %% 17L, 1L + (i > 5L) + (i > 27L))
  V <- outer(i, i, function(a, b) .4^abs(a - b)) + tcrossprod(i / n)
  H <- diag(n) - 1 / n
  # For centred group projections P and Q the covariance is 2 tr(P V Q V).
  terms <- lapply(groups, function(g) {
    average <- outer(g, g, "==") / tabulate(g)[g]
    H %*% average %*% H %*% V
  })
  ref <- vapply(terms, function(a) vapply(terms, function(b) 2 * sum(a * t(b)), 0),
                numeric(length(groups)))
  actual <- mfrm_cpp_centered_trace(V, rowMeans(V), mean(V), groups)
  expect_equal(actual, ref, tolerance = 1e-11)
})

test_that("reversed MML contrasts certify only complete positive-weight support", {
  f <- make_core_mml()
  D <- .mfrm_structural_contrasts(f)$contrasts
  expect_equal(nrow(unique(rbind(D, -D))), nrow(D))
  expect_null(.mfrm_structural_contrasts(f, boundary_only = TRUE))
  expect_identical(.mfrm_structural_boundary(f)$status, "not_detected_sufficient_test")
  # Keep all the original rows but leave the first rater at the top endpoint.
  e <- f$encoding
  f$encoding$weight[e$facet_mat0[, 1] == 0L & e$score0 != 3L] <- 0
  a <- .mfrm_structural_boundary(f)
  expect_true(a$detected)
  expect_identical(a$status, "no_finite_structural_mle")
  expect_gt(a$max_contrast, 0)
})

test_that("a likelihood refit retains the convergence decision, penalty and warm start", {
  f <- make_core_mml()
  for (limit in c(1L, 100L)) {
    ctrl <- list(method_code = 2L, quad_points = 9L, maxit = limit, facet_l2_pen = .25)
    raw <- mfrm_cpp_fast_fit_spec(f$encoding, ctrl)
    ctrl$likelihood_only <- TRUE
    ref <- raw[c("converged", "loglik", "xi_est")]
    expect_exact(mfrm_cpp_fast_fit_spec(f$encoding, ctrl), ref)
    batch <- mfrm_cpp_fast_batch_warm_list(list(f$encoding), list(ctrl), 1L)
    expect_exact(batch[[1L]], ref)
    expect_exact(raw$converged, limit > 1L)
  }
})

test_that("summed scores keep each ability's categories and impossible totals separate", {
  a <- c(0, .2, .1, .4, .3, 0, 0, 0, 0)
  b <- c(.125, 0, .375, 0, 0, 0, 0, 0, .5)
  p <- rbind(a, b, b, b, a, a)
  # Enumerate the 81 outcomes directly, including zeros at the endpoints.
  ref <- t(vapply(c(1, 3, 5), function(i) {
    joint <- outer(p[i, ], p[i + 1, ])
    vapply(2:18, function(s) sum(joint[row(joint) + col(joint) == s]), 0)
  }, numeric(17)))
  expect_equal(mfrm_cpp_sum_distribution(p, 2L), ref, tolerance = 1e-15)
  expect_error(mfrm_cpp_sum_distribution(p, 4L), "dimensions")
  expect_error(.mfrm_classification_pmf(p * 2), "numerically unresolved")
})

test_that("repeated ratings keep separate contributions under adaptive quadrature", {
  d <- expand.grid(Person = 1:15, Task = 1:3, Round = 1:2)
  d$Score <- with(d, (Person * Task + Round + Person %/% 4L) %% 4L)
  d$Weight <- with(d, ifelse(Round == 1L, .5, 1.5))
  e <- .mfrm_encode_dataset(d, "Person", "Task", "Score", weight = "Weight", repeated_ratings = "independent",
                            method_in = "MML", population_formula = ~ 0, population_sd = 1)
  a <- list(method_code = 2L, adaptive_quad = TRUE, quad_points = 15L)
  fit <- mfrm_cpp_fast_fit_spec(e,a)
  expect_true(fit$converged)
  # A zero-weight row forces separate calculation for every repeat.
  for (j in c("person0","score0","step_group0")) e[[j]] <- c(e[[j]], e[[j]][1L])
  e$facet_mat0 <- rbind(e$facet_mat0, e$facet_mat0[1L, , drop=FALSE])
  e$weight <- c(e$weight, 0)
  e$n_obs <- e$n_obs+1L
  ref <- mfrm_cpp_fast_fit_spec(e,a)
  fields <- c("converged","iterations","loglik","max_abs_grad","person_eap","person_psd",
              "xi_est","xi_info","xi_cov_model","xi_cov_sandwich")
  expect_true(all(fields %in% names(fit)) && all(fields %in% names(ref)))
  expect_true(identical(fit[fields],ref[fields],num.eq=FALSE,single.NA=FALSE))
})

test_that("testlet fair scores integrate each person's uncertainty and each new block", {
  f <- make_rater_testlet("example_core")
  plan <- data.frame(Rater = "R02", Criterion = "Content")
  # These three normal nodes and masses integrate polynomials up to degree five.
  z <- c(-sqrt(3), 0, sqrt(3))
  w <- c(1, 4, 1) / 6
  shift <- sum(f$facets$Estimate[f$facets$Level %in% unlist(plan)])
  cuts <- c(0, cumsum(f$step_mat[1, ]))
  expected <- function(theta) {
    x <- theta + z * sqrt(sum(f$testlet_variance)) - shift
    p <- exp(sweep(outer(x, 0:3), 2, cuts))
    sum(w * drop(p %*% (1:4)) / rowSums(p))
  }
  # A short final batch must keep its own people, nodes and weights.
  i <- rep_len(1:3, 3001L)
  mu <- c(-1.25, .1, 1.8)
  sd <- c(0, .5, 1.1)
  a <- .testlet_fair_scores_eval(f, seq_along(i), mu[i], sd[i],
                                 reference_plan = plan, gh_order = 3L)
  target <- vapply(1:3, function(j)
    sum(w * vapply(mu[j] + sd[j] * z, expected, numeric(1))), numeric(1))
  expect_equal(a$Estimate, target[i], tolerance = 1e-12)
  expect_equal(a$PlugIn, vapply(mu, expected, numeric(1))[i], tolerance = 1e-12)
})

test_that("adaptive posterior means agree with direct weighted integration", {
  d <- expand.grid(Person = 1:15, Task = 1:3, Round = 1:2)
  d$Score <- with(d, (Person * Task + Round + Person %/% 4L + (Task == 1L) * (Person > 6L)) %% 4L)
  d$Weight <- with(d, ifelse(Round == 1L, .5, 1.5))
  e <- .mfrm_encode_dataset(d, "Person", "Task", "Score", weight = "Weight", repeated_ratings = "independent",
                            method_in = "MML", population_formula = ~ 0, population_sd = 1)
  a <- list(method_code = 2L, adaptive_quad = TRUE, quad_points = 61L)
  fit <- mfrm_cpp_fast_fit_spec(e,a)
  # Integrate the likelihood of all six ratings directly on the ability scale.
  cuts <- c(0, cumsum(fit$step_est[1, ]))
  ref <- vapply(c(2, 7, 12), function(id) {
    rows <- which(d$Person == id)
    integrand <- function(theta) {
      density <- stats::dnorm(theta)
      for (i in rows) {
        x <- theta - fit$facet_est[[1]][d$Task[i]]
        p <- exp(sweep(outer(x, 0:3), 2, cuts))
        density <- density * (p[, 1 + d$Score[i]] / rowSums(p)) ^ d$Weight[i]
      }
      density
    }
    moment <- function(k) stats::integrate(function(x) x^k * integrand(x), -12, 12,
                                    rel.tol = 1e-11, abs.tol = 1e-17)$value
    moment(1) / moment(0)
  }, 0)
  expect_true(fit$converged)
  expect_equal(fit$person_eap[c(2, 7, 12)], ref, tolerance = 1e-10)
})

test_that("shared posterior totals retain repeated ratings and the full covariance", {
  d <- expand.grid(Person = 1:24, Task = 1:3, Occasion = 1:2)
  d <- subset(d, !(Task == 2 & Person %% 3 == 0))
  d$Score <- with(d, (Person * Task + Occasion + Person %/% 4L) %% 4L)
  e <- .mfrm_encode_dataset(d, "Person", "Task", "Score",
    repeated_ratings = "independent", method_in = "MML")
  ctrl <- list(method_code = 2L, quad_points = 15L)
  a <- mfrm_cpp_fast_fit_spec(e, ctrl)
  expect_true(a$converged)
  # A zero-weight rating forces the general weighted accumulation.
  for (key in c("person0", "score0", "step_group0")) e[[key]] <- c(e[[key]], e[[key]][1L])
  e$facet_mat0 <- rbind(e$facet_mat0, e$facet_mat0[1L, , drop = FALSE])
  e$weight <- c(e$weight, 0)
  e$n_obs <- e$n_obs + 1L
  b <- mfrm_cpp_fast_fit_spec(e, ctrl)
  fields <- c("iterations", "converged", "loglik", "max_abs_grad", "xi_est",
              "person_eap", "person_psd", "xi_info", "xi_cov_model", "xi_cov_sandwich")
  expect_true(all(fields %in% names(a)) && all(fields %in% names(b)))
  expect_identical(a[fields], b[fields])
  ctrl$compute_diagnostics <- FALSE
  expect_identical(b[fields], mfrm_cpp_fast_fit_spec(e, ctrl)[fields])
})

test_that("fixed quadrature preserves short panels, full blocks and trailing ratings", {
  d <- expand.grid(Person = 1:30, Task = 1:9)
  d <- subset(d, Task <= 7L + Person %% 3L)
  d$Score <- with(d, (Person * Task + Task + Person %/% 4L) %% 4L)
  e <- .mfrm_encode_dataset(d, "Person", "Task", "Score", method_in = "MML")
  # A zero-weight copy sends every person through the general row loop.
  ref <- e
  for (key in c("person0", "score0", "step_group0")) ref[[key]] <- c(e[[key]], e[[key]][1L])
  ref$facet_mat0 <- rbind(e$facet_mat0, e$facet_mat0[1L, , drop = FALSE])
  ref$weight <- c(e$weight, 0)
  ref$n_obs <- e$n_obs + 1L
  fields <- c("iterations", "converged", "loglik", "max_abs_grad", "xi_est",
              "person_eap", "person_psd", "xi_info", "xi_cov_model", "xi_cov_sandwich")
  for (q in 9:12) {
    ctrl <- list(method_code = 2L, quad_points = q)
    x <- mfrm_cpp_fast_fit_spec(e, ctrl)
    y <- mfrm_cpp_fast_fit_spec(ref, ctrl)
    expect_true(x$converged)
    expect_identical(x[fields], y[fields])
  }
})
