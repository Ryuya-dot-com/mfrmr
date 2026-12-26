test_that("REML refuses the one-rating covariance alias after filtering complete rows", {
  d <- subset(load_mfrmr_data("example_core"), Criterion == "Content")
  keep <- as.integer(factor(d$Person)) %% 4 == as.integer(factor(d$Rater)) %% 4
  one <- d[keep, ]
  expect_true(all(table(one$Person) == 1L) && all(table(one$Rater) == 12L))
  # The original two-rater projection gave G = .703848, but the observable
  # covariance stays fixed as person variance trades off against residual.
  K <- outer(one$Person, one$Person, "==") * 1
  I <- diag(nrow(one))
  expect_equal(.1 * K + .9 * I, .9 * K + .1 * I)
  expect_error(mfrm_g_study(one, "Score", facets = "Rater", method = "reml",
    d_study_grid = data.frame(Rater = 2)), "rank 2 of 3.*Person",
    class = "mfrm_gstudy_unavailable")
  d$Second <- ifelse(keep, 5 - d$Score, NA_real_)
  expect_error(mfrm_g_study(d, c("Score", "Second"), facets = "Rater",
    missing = "omit", method = "reml"), class = "mfrm_gstudy_unavailable")
})

test_that("REML checks independence after projecting out fixed effects", {
  d <- expand.grid(Person = 1:2, Rater = 1:2, Task = 1:2)[c(1, 5, 2, 3, 4), ]
  d$Score <- c(1, 4, 3, 2, 3)
  # The singleton task supplies no within-task contrast. All six raw
  # covariance kernels are independent but only three remain after projection.
  K <- lapply(d[1:3], function(x) outer(x, x, "==") * 1)
  kernels <- c(K[1:2], list(K$Person * K$Rater, K$Person * K$Task,
                             K$Rater * K$Task, diag(nrow(d))))
  Q <- qr.Q(qr(model.matrix(~ factor(Task), d)), complete = TRUE)[, -(1:2)]
  expect_equal(qr(vapply(kernels, as.numeric, numeric(25)))$rank, 6L)
  restricted <- vapply(kernels, function(k) as.numeric(crossprod(Q, k %*% Q)), numeric(9))
  expect_equal(qr(restricted)$rank, 3L)
  expect_error(mfrm_g_study(d, "Score", facets = c("Rater", "Task"),
    facet_roles = c(Rater = "random", Task = "fixed"), method = "reml"),
    "rank 3 of 6", class = "mfrm_gstudy_unavailable")
})

test_that("Identifiable incomplete designs retain boundary estimates and saved projections", {
  d <- subset(load_mfrmr_data("example_core"), Criterion == "Content")
  d <- d[as.integer(factor(d$Person)) <= 24, ]
  d <- d[-seq(2, nrow(d), by = 7), ]
  p <- as.integer(factor(d$Person))
  d$Score <- p / 20 + sin(2 * p * as.integer(factor(d$Rater)))
  g <- mfrm_g_study(d, "Score", facets = "Rater", method = "reml")
  expect_true(g$reml_design$identified && g$converged)
  # Independent dense residual-contrast likelihood with 82 observations.
  v <- g$variance_components$Estimate
  expect_equal(v, c(.150959107, 0, .522469306), tolerance = 2e-5)
  expect_true(g$variance_components$Boundary[2])
  future <- data.frame(Rater = 2)
  expected <- v[1] / (v[1] + v[3] / 2)
  expect_equal(mfrm_d_study(g, future)$G, expected)

  # Older objects carry the matrices but no marker. Recheck them even
  # when an earlier version stored finite estimates and projected G.
  g$reml_design$identified <- NULL
  expect_equal(mfrm_d_study(g, future)$G, expected)
  g$reml_design$Z_list$Person <- Matrix::Diagonal(nrow(d))
  expect_error(mfrm_d_study(g, future), class = "mfrm_gstudy_unavailable")
  expect_error(mfrm_d_study(g, plan = d), class = "mfrm_gstudy_unavailable")
  expect_error(summary(g), class = "mfrm_gstudy_unavailable")
  g$reml_design$Z_list <- NULL
  expect_error(mfrm_d_study(g, future), "Recreate this REML")
  g$reml_design <- NULL
  expect_error(mfrm_d_study(g, future), "Recreate this REML")
})
