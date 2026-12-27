test_that("nested classification shares each random effect only within its own block", {
  # All three ratings share the outer node. Ratings 1 and 3 share an
  # inner node, while rating 2 draws its own. Enumerate all eight patterns.
  th <- -.3
  a <- c(.6, 1.3, 1.8)
  off <- c(.2, -.5, .7)
  x <- list(offsets = off, sg0 = integer(3), alpha = a, slope_formula = 1L,
            step_cum = matrix(0, 1, 2), step_cat_min = 0L, step_cat_max = 1L,
            K = 1L, has_t2 = TRUE, v1 = .5, v2 = .25,
            u1 = c(-1, 0, 1), w1 = c(.25, .5, .25), u2 = c(-.5, .5), w2 = c(.5, .5),
            blocks = list(list(idx = 1:3, subs = list(c(1L, 3L), 2L))))
  patterns <- as.matrix(expand.grid(0:1, 0:1, 0:1))
  prob <- numeric(nrow(patterns))
  information <- 0
  for (i in 1:3) {
    inner <- 0
    for (u in x$u2) for (v in x$u2) {
      p <- plogis(a * (th + x$u1[i] + c(u, v, u)) + off)
      mass <- apply(patterns, 1, function(y) prod(ifelse(y == 1, p, 1 - p)))
      prob <- prob + x$w1[i] * mass / 4
      fi <- a^2 * p * (1 - p)
      group <- c(fi[1] + fi[3], fi[2])
      inner <- inner + sum(group / (1 + .25 * group)) / 4
    }
    information <- information + x$w1[i] * inner / (1 + .5 * inner)
  }
  z <- .mfrm_testlet_classification_point(th, x, c(1, 3), c(-.5, .7))
  expect_equal(z$pmf, vapply(0:3, function(s) sum(prob[rowSums(patterns) == s]), 0),
               tolerance = 2e-14)
  expect_equal(z$expected, sum(rowSums(patterns) * prob), tolerance = 2e-14)
  expect_equal(z$information, information, tolerance = 2e-14)
})

test_that("conditional classification preserves grid order and singleton results", {
  # Two ratings have unequal slopes, threshold groups and attainable scores.
  th <- c(.5, -2, .5, 0, 1000)
  offset <- c(-.2, .9)
  step <- rbind(c(0, .1, .4), c(0, -.2, .5))
  for (slope in 0:1) {
    g <- .mfrm_classification_grid(th, offset, step, 0:1, 0:1, c(2L, 2L), c(1.4, .7), slope)
    points <- lapply(th, mfrm_classification_point, offsets = offset, cumulative = step,
                     score_cuts = 2L, operational_cuts = 0, step_group0 = 0:1,
                     step_cat_min = 0:1, step_cat_max = c(2L, 2L), alpha = c(1.4, .7),
                     slope_formula = slope)
    expect_identical(g$pmf, do.call(rbind, lapply(points, `[[`, "pmf")))
    expect_identical(g$expected, vapply(points, `[[`, 0, "expected"))
    expect_identical(g$information, vapply(points, `[[`, 0, "information"))
  }
})
