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
