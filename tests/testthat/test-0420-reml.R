test_that("REML preserves the unit, origin and profile of a crossed score", {
  d <- expand.grid(Person = 1:8, Rater = 1:4)
  y <- with(d, Person + .5 * Rater + .25 * ((Person * Rater) %% 5))
  fit <- function(z) {
    d$Score <- z
    mfrm_g_study(d, "Score", facets = "Rater", method = "reml")
  }
  g <- fit(y)
  # In a balanced crossing, the three orthogonal mean squares are independent.
  m <- matrix(y, 8, 4)
  e <- m - rowMeans(m) - rep(colMeans(m), each = 8L) + mean(m)
  mse <- sum(e^2) / 21
  ms <- c(4 * var(rowMeans(m)), 8 * var(colMeans(m)), mse)
  A <- rbind(c(1/4, 0, -1/4), c(0, 1/8, -1/8), c(0, 0, 1))
  truth <- as.numeric(A %*% ms)
  V <- A %*% diag(2 * ms^2 / c(7, 3, 21)) %*% t(A)
  expect_equal(g$variance_components$Estimate, truth, tolerance = 2e-5)
  expect_lt(max(abs(g$vc_vcov - V) / sqrt(outer(diag(V), diag(V)))), .002)
  moved <- fit(y + 1e5)
  expect_true(moved$converged)
  expect_equal(moved$fixed_effects$Estimate - 1e5, mean(y), tolerance = 1e-6)
  expect_equal(moved$variance_components$Estimate, truth, tolerance = 2e-5)
  expect_equal(moved$reml_loglik, g$reml_loglik, tolerance = 1e-7)

  s <- 1e-6
  small <- fit(y * s)
  expect_true(small$converged)
  expect_equal(small$variance_components$Estimate / s^2, truth, tolerance = 2e-5)
  expect_equal(small$variance_components$SE / s^2, g$variance_components$SE, tolerance = 2e-4)
  expect_equal(small$vc_vcov / s^4, g$vc_vcov, tolerance = 4e-4)
  expect_equal(small$reml_loglik + 31 * log(s), g$reml_loglik, tolerance = 1e-7)
  expect_equal(small$g_study_summary[c("G", "Phi")], g$g_study_summary[c("G", "Phi")],
               tolerance = 1e-5)
  ci <- confint(small)
  # Both endpoints are below the two marginal mean squares. At either
  # endpoint profiling leaves only the residual stratum in the LR.
  v <- unname(ci["Person:Rater,e", ]) / s^2
  expect_true(0 < v[1] && v[1] < mse && mse < v[2])
  expect_equal(21 * (log(v / mse) + mse / v - 1), rep(qchisq(.95, 1), 2), tolerance = 5e-4)
  expect_true(all(is.finite(ci[c("G", "Phi"), ])))
})

test_that("REML distinguishes a small interior variance from the zero boundary", {
  d <- expand.grid(Person = 1:8, Rater = 1:4)
  # MS_error = 8 / 21. Subtracting MS_error / 8 from the variance of
  # rater means leaves .001. A zero SD can nevertheless have zero gradient.
  d$Score <- with(d, Person + (-1)^(Person + Rater) / 2 +
                    (Rater - 2.5) * sqrt((1/21 + .001) * 3/5))
  g <- mfrm_g_study(d, "Score", facets = "Rater", method = "reml")
  vc <- g$variance_components
  expect_true(g$converged)
  expect_false(vc$Boundary[vc$Component == "Rater"])
  expect_lt(abs(vc$Estimate[vc$Component == "Rater"] - .001), 1e-5)
  expect_equal(vc$Estimate[3], 8/21, tolerance = 1e-5)
  expect_lt(g$g_study_summary$Phi, g$g_study_summary$G)
})

test_that("REML coefficient intervals require convergence and relevant covariance", {
  d <- expand.grid(Person = 1:8, Rater = 1:4)
  d$Score <- with(d, Person + .5 * Rater + .25 * ((Person * Rater) %% 5))
  g <- mfrm_g_study(d, "Score", facets = "Rater", method = "reml")
  g$data <- NULL
  original <- confint(g, component = "coefficients")
  expect_true(all(is.finite(original)))
  incomplete <- g
  incomplete$vc_vcov["Rater", "Person"] <- incomplete$vc_vcov["Person", "Rater"] <- NA_real_
  ci <- confint(incomplete, component = "coefficients")
  expect_equal(ci["G", ], original["G", ])
  expect_true(all(is.na(ci["Phi", ])))
  g$converged <- FALSE
  expect_true(all(is.na(confint(g))))
})

test_that("missing positive-weight fixed levels do not silently redefine the score", {
  d <- expand.grid(Person=1:9, Rater=1:4, Task=1:2)
  d$Score <- with(d, Person + .5*Rater + Task + sin(Person*Rater*Task))
  d <- subset(d, Person != 1 | Task == 1)
  names(d)[3] <- "Task form"
  fit <- function(w) mfrm_g_study(d, "Score", facets=c("Rater","Task form"), method="reml",
      facet_roles=c(Rater="random","Task form"="fixed"),
      fixed_weights=list("Task form"=c("1"=1-w,"2"=w)))
  x <- fit(.3)
  # Independent dense GLS for both fixed columns on the incomplete panel.
  X <- x$reml_design$X
  v <- x$variance_components$Estimate
  V <- diag(tail(v, 1L), nrow(d))
  for (j in seq_along(x$reml_design$Z_list))
    V <- V + v[j] * tcrossprod(as.matrix(x$reml_design$Z_list[[j]]))
  W <- crossprod(X, solve(V))
  beta <- solve(W %*% X, W %*% d$Score)
  expect_equal(x$fixed_effects$Estimate, as.numeric(beta), tolerance = 1e-7)
  expect_equal(x$reml_design$missing_fixed, 1)
  expect_match(x$g_study_summary$GStatus, "Missing positive-weight")
  expect_true(is.na(x$g_study_summary$G) && is.na(x$g_study_summary$Phi))
  expect_true(all(is.na(confint(x, component="coefficients"))))
  expect_true(all(is.finite(x$d_study$G)))
  y <- fit(0)
  expect_true(is.finite(y$g_study_summary$G))
  expect_equal(x$variance_components$Estimate, y$variance_components$Estimate)
})

test_that("REML reuses an identical standardized sum in its own variance units", {
  d <- expand.grid(Person = 1:8, Rater = 1:4)
  d$A <- with(d, Person + Rater + (Person * Rater) %% 5)
  d$B <- with(d, 2 * Person - Rater + (Person + Rater) %% 3)
  fits <- 0L
  fit <- .mfrm_reml_fit_scaled
  local_mocked_bindings(.mfrm_reml_fit_scaled = function(...) {
    fits <<- fits + 1L
    fit(...)
  }, .package = "mfrmr")
  run <- function(w) mfrm_g_study(d, c("A", "B"), facets = "Rater", weights = w, method = "reml")
  average <- run(c(.5, .5))
  expect_identical(fits, 4L)  # mean, A, B and difference
  weighted <- run(c(.7, .3))
  expect_identical(fits, 9L)  # the sum now needs its own fit
  expect_equal(average$components, weighted$components, tolerance = 1e-10)
  expect_false(identical(average$variance_components$Estimate, weighted$variance_components$Estimate))
})

test_that("two sampled levels call for caution on the absolute coefficient", {
  d <- expand.grid(Person=1:8, Rater=1:2)
  d$Score <- with(d, Person + .5*Rater + .25*((Person*Rater) %% 5))
  g <- mfrm_g_study(d,"Score",facets="Rater",method="reml")
  ci <- confint(g,component="coefficients")
  expect_match(attr(ci,"caution"),"two levels")
  expect_null(attr(confint(g,parm="G",component="coefficients"),"caution"))
})

test_that("two random tasks retain uncertainty at interior and zero task variance", {
  d <- expand.grid(Person = 1:24, Rater = 1:6, Task = 1:2)
  # All main effects and interactions are independent Gaussian draws.
  truth <- 1 / (1 + (.25 + .16) / 6 + (.36 + .09) / 2 + (.04 + .25) / 12)
  for (seed in c(420113, 420143)) {
    set.seed(seed)
    d$Score <- with(d, 4 + rnorm(24)[Person] + .5 * rnorm(6)[Rater] +
      .6 * rnorm(2)[Task] + .4 * rnorm(144)[Person + 24 * (Rater - 1)] +
      .3 * rnorm(48)[Person + 24 * (Task - 1)] +
      .2 * rnorm(12)[Rater + 6 * (Task - 1)] + .5 * rnorm(288))
    fit <- mfrm_g_study(d, "Score", facets = c("Rater", "Task"), method = "reml")
    expect_identical(fit$variance_components$Boundary[3], seed == 420143)
    saved <- fit$g_study_summary
    old <- confint(fit, component = "coefficients", phi_method = "logit_delta")
    current <- confint(fit, component = "coefficients")
    expect_identical(saved, fit$g_study_summary)
    expect_identical(old["G", ], current["G", ])
    expect_identical(attr(current, "status")[["Phi"]], "phi_mls")
    expect_gt(old["Phi", 1], truth)
    expect_true(current["Phi", 1] < truth && current["Phi", 2] > truth)
    expect_identical(current, confint(fit, "coefficients", phi_method = "mls"))
    expect_equal(confint(fit, 2, component = "coefficients")[1, ], current[2, ])
    if (seed == 420113) {
      # Independently inverted using orthonormal Helmert contrasts.
      expect_equal(unname(current[2, ]), c(.17593635438, .95808715474), tolerance = 1e-7)
      expect_equal(unname(confint(fit, "coefficients", level = .90)[2, ]),
                   c(.44608374631, .95240646125), tolerance = 1e-7)
      expect_match(attr(current, "caution"), "two levels")
    }
  }
})

test_that("Phi uses the observed score weights and equal replication", {
  d <- expand.grid(Person = 1:9, Rater = 1:3, Task = 1:2)
  d$Score <- with(d, Person + .5 * Rater + Task + sin(Person * Rater * Task))
  phi <- function(x) unname(confint(x, component = "coefficients")["Phi", ])
  one <- function(x) mfrm_g_study(x, "Score", facets = "Rater", method = "reml")
  collapse <- function(w) {
    s <- subset(d, Task == 1)
    s$Score <- w * s$Score + (1 - w) * d$Score[d$Task == 2]
    phi(one(s))
  }
  both <- mfrm_g_study(d, "Score", facets = c("Task", "Rater"), method = "reml",
    facet_roles = c(Task = "fixed", Rater = "random"),
    fixed_weights = list(Task = c("2" = .3, "1" = .7)))
  expect_equal(phi(both), collapse(.7), tolerance = 1e-8)
  expect_equal(phi(one(d)), collapse(.5), tolerance = 1e-8)
  s <- subset(d, Task == 1)
  s$Alt <- d$Score[d$Task == 2]
  composite <- mfrm_g_study(s, c("Score","Alt"), facets = "Rater", weights = c(.7,.3), method = "reml")
  expect_equal(phi(composite), collapse(.7), tolerance = 1e-8)
  expect_equal(phi(one(transform(s, Score = Score * 1e-6))), phi(one(s)), tolerance = 1e-8)
  expect_equal(phi(one(transform(s[nrow(s):1, ], Score = Score + 1e5))), phi(one(s)), tolerance = 1e-7)
})

test_that("Phi method selection distinguishes missing information from zero variance", {
  d <- expand.grid(Person = 1:8, Rater = 1:4)
  d$Score <- with(d, Person + .5 * Rater + .25 * ((Person * Rater) %% 5))
  fit <- function(x) mfrm_g_study(x, "Score", facets = "Rater", method = "reml")
  g <- fit(d)
  no_data <- g
  no_data$data <- NULL
  for (x in list(no_data, fit(d[-1, ]), fit(rbind(d[-1, ], transform(d[2, ], Score = Score + .25))))) {
    ci <- confint(x, "coefficients")
    expect_identical(attr(ci, "status")[["Phi"]], "reml_logit_delta")
    expect_match(attr(ci, "caution"), "logit delta")
    expect_error(confint(x, "coefficients", phi_method = "mls"), "balanced crossing")
    expect_equal(ci["Phi", ], confint(x, "coefficients", phi_method = "logit_delta")["Phi", ])
  }
  expect_error(confint(g, "coefficients", phi_method = "bad"), "arg")
  expect_error(confint(g, "coefficients", level = .01, phi_method = "mls"), "confidence level")
  expect_null(attr(confint(g, "G", component = "coefficients"), "caution"))
  g$converged <- FALSE
  expect_true(all(is.na(confint(g, "coefficients"))))
  constant_rater_means <- fit(transform(d, Score = Person + (-1)^(Person + Rater) / 2))
  ci <- confint(constant_rater_means, "coefficients")
  expect_identical(attr(ci, "status")[["Phi"]], "unavailable_phi_mls")
  expect_true(all(is.na(ci["Phi", ])))
  expect_true(all(is.finite(ci["G", ])))
})
