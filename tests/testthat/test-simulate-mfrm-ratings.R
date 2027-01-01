test_that("Known predictors reproduce independent adjacent odds for shared and row-specific steps", {
  eta <- rep(seq(-3, 3, .5), each = 100)
  u <- rep((seq_len(100) - .5) / 100, 13)
  common <- c(-1, .2, 1)
  by_row <- matrix(common, length(eta), 3L, byrow = TRUE)
  by_row[seq(2, length(eta), 2), ] <- rep(c(1, -1, 0), each = length(eta) / 2)
  for (steps in list(common, by_row)) {
    expected <- vapply(seq_along(eta), function(i) {
      tau <- if (is.matrix(steps)) steps[i, ] else steps
      mass <- c(1, cumprod(exp(eta[i] - tau)))
      1L + sum(u[i] >= cumsum(mass)[1:3] / sum(mass))
    }, integer(1))
    expect_identical(simulate_mfrm_ratings(eta, steps, 1, u), expected)
  }
})

test_that("Known predictors preserve the planning tie convention, integer scores and row order", {
  draw <- simulate_mfrm_ratings
  u <- c(first = 0, next1 = .25, next2 = .5, next3 = .75, last = 1)
  expect_identical(draw(rep(0, 5), c(0, 0, 0), -2, u), setNames(c(-2L, -1L, 0L, 1L, 1L), names(u)))
  expect_identical(draw(c(person = 0), matrix(0, 1, 1), uniforms = .5), 1L)
  expect_identical(draw(numeric(), matrix(numeric(), 0, 2), uniforms = numeric()), integer())
  expect_identical(draw(c(-800, 800), -1:1, uniforms = c(.99, .01)), c(0L, 3L))
  expect_identical(draw(2000000000L, rep(2000000000L, 2), uniforms = .5), 1L)
  expect_identical(draw(0, 0, .Machine$integer.max - 1, .5), .Machine$integer.max)
})

test_that("Known predictors use one draw per rating and leave supplied uniforms untouched", {
  withr::local_seed(2026L)
  eta <- c(-.7, 0, .4)
  state <- .Random.seed
  actual <- simulate_mfrm_ratings(eta, -1:1)
  after <- .Random.seed
  set.seed(2026L)
  expect_identical(.Random.seed, state)
  u <- runif(3)
  expect_identical(.Random.seed, after)
  expect_identical(simulate_mfrm_ratings(eta, -1:1, uniforms = u), actual)
  expect_identical(.Random.seed, after)
})

test_that("Invalid specifications fail before drawing or recycling", {
  draw <- simulate_mfrm_ratings
  withr::local_seed(19L)
  before <- .Random.seed
  for (x in list(TRUE, NA_real_, Inf, factor("x"), matrix(1)))
    expect_error(draw(x, 0), "eta")
  for (x in list(NULL, numeric(), NA_real_, c(0, Inf), array(1, c(1, 1, 1)), matrix(1, 1, 0)))
    expect_error(draw(0, x), "threshold|step")
  expect_error(draw(c(0, 1), matrix(1), uniforms = c(.2, .7)), "threshold row")
  for (x in list(.1, NA_real_, Inf, .Machine$integer.max, -.Machine$integer.max - 1, 1:2))
    expect_error(draw(0, 0, x), "rating_min")
  for (x in list(0, c(0, NA), c(-.1, 0), c(0, 1.1), c(TRUE, FALSE), matrix(.5, 2)))
    expect_error(draw(c(0, 1), 0, uniforms = x), "uniforms")
  expect_error(draw(1e308, c(0, 0)), "finite category logits")
  expect_identical(.Random.seed, before)
})

test_that("Rating draws respect finite log odds at endpoints and after a large location shift", {
  draw <- simulate_mfrm_ratings
  expect_identical(draw(c(1000, -1000), -2:2, rating_min = 1,
                        uniforms = c(low = 0, high = 1)), c(low = 1L, high = 6L))
  # The fourth mass is exp(2) times each of the first three, even after a shift.
  u <- c(.05, .15, .20, .6)
  for (origin in c(0, 1e16)) {
    tau <- origin + c(0, 0, -2)
    for (s in list(tau, matrix(tau, 4, 3, byrow = TRUE))) {
      expect_identical(draw(rep(origin, 4), s, uniforms = u), c(0L, 1L, 2L, 3L))
    }
  }
})

test_that("Sparse assignments keep person predictors, step rows and matched draws aligned", {
  d <- expand.grid(person = 1:4, rater = 1:2, criterion = 1:2)
  theta <- c(-1, 0, .4, 1)
  eta <- theta[d$person] - c(-.79, .79)[d$rater] - c(-.2, .2)[d$criterion]
  u <- (seq_len(nrow(d)) - .5) / nrow(d)
  pcm <- outer(c(1.45, .55)[d$criterion], -2:2)
  draw <- simulate_mfrm_ratings
  shared <- draw(eta, -2:2, uniforms = u)
  separate <- draw(eta, pcm, uniforms = u)
  expect_false(identical(shared, separate))
  keep <- c(15, 2, 8, 4, 12, 1, 9)
  expect_identical(draw(eta[keep], pcm[keep, , drop = FALSE], uniforms = u[keep]), separate[keep])
  expect_identical(draw(eta[keep], -2:2, uniforms = u[keep]), shared[keep])
  # Widening a rater's steps can reduce use of the extremes at fixed severity.
  expect_identical(draw(c(0, 0), outer(c(1, 2), -2:2), uniforms = c(.01, .01)), c(0L, 1L))
})

test_that("A missing category in one simulated PCM ladder does not redefine the scale", {
  withr::local_seed(721001)
  d <- expand.grid(Person = 1:96, Rater = 1:2, Criterion = 1:2)
  theta <- .65 + .70 * rnorm(96)
  eta <- theta[d$Person] - c(-.79, .79)[d$Rater] - c(-.2, .2)[d$Criterion]
  tau <- outer(c(1.45, .55)[d$Criterion], -2:2)
  d$Score <- simulate_mfrm_ratings(eta, tau)
  expect_equal(tapply(d$Score, d$Criterion, min)[[1L]], 1L)
  expect_equal(min(d$Score), 0L)
  fit <- suppressWarnings(fit_mfrm(d, person = "Person", facets = c("Rater", "Criterion"),
    score = "Score", method = "MML", model = "PCM", step_facet = "Criterion",
    rating_min = 0, rating_max = 5))
  expect_equal(fit$rating_min, 0)
  expect_equal(fit$step_support_audit$unobserved_by_group[["1"]], 0)
  expect_true("unobserved_step_category" %in% fit$readiness$reason_codes)
  expect_false(any(fit$readiness$local$persons$LocalReady))
  gap <- mfrm_contrasts(fit, list(gap = c("2" = 1, "1" = -1)), facet = "Rater")
  expect_true(is.na(gap$estimates$SE))
})

test_that("simulated scores use each scale's support and the lower side of a tie", {
  p <- rbind(c(.125, .375, .25, .25), c(0, .25, .75, 0))
  u <- c(.125, .25, .5, .25 + .Machine$double.eps, .75, 1)
  y <- .mfrm_sample_categories(p, 0:1, 0:1, 3:2, 1L, u)
  expect_identical(y, matrix(c(1L, 2L, 2L, 3L, 3L, 3L), 2L))
})
