split_rsm <- function(anchors = NULL, data = readRDS(test_path("fixtures", "split-43130001.rds"))) {
  suppressWarnings(fit_mfrm(data, "Person", c("Rater", "Criterion"), "Score",
                           method = "CML", rating_min = 1, rating_max = 5, anchors = anchors))
}

panel_weights <- list(D = setNames(rep(c(-1, 1) / 3, each = 3), c("A1","A2","A3","B1","B2","B3")),
                      A21 = c(A2 = 1, A1 = -1), B21 = c(B2 = 1, B1 = -1))

test_that("conditional patterns independently reproduce the split RSM likelihood and covariance", {
  d <- readRDS(test_path("fixtures", "split-43130001.rds"))
  f <- split_rsm(data = d)
  patterns <- as.matrix(expand.grid(rep(list(0:4), 4)))
  steps <- sapply(1:4, function(k) rowSums(patterns >= k)) %*% contr.sum(4)
  X <- cbind(contr.sum(6)[match(d$Rater, names(panel_weights$D)), ],
             contr.sum(4)[match(d$Criterion, paste0("C", 1:4)), ])
  # Subtract the observed sufficient statistic separately for each person.
  delta <- lapply(split(seq_len(nrow(d)), d$Person), function(i) {
    y <- d$Score[i] - 1L
    j <- rowSums(patterns) == sum(y)
    S <- -cbind(patterns[j, , drop = FALSE] %*% X[i, ], steps[j, , drop = FALSE])
    observed <- which(rowSums(sweep(patterns[j, , drop = FALSE], 2, y, "-")^2) == 0)
    sweep(S, 2, S[observed, ], "-")
  })
  A <- do.call(rbind, delta)
  expect_equal(qr(A)$rank, 10L)
  # All pattern increments <= 0, with a strict decrease somewhere,
  # would certify recession. Drop a dependent column to remove the alias.
  B <- A[, qr(A)$pivot[1:10]]
  L <- cbind(B, -B)
  lp <- lpSolve::lp("max", -colSums(L), rbind(L, 1), rep("<=", nrow(L) + 1L),
                    c(rep(0, nrow(L)), 1))
  expect_equal(lp$status, 0L)
  expect_lt(abs(lp$objval), 1e-8)
  ll <- 0
  score <- numeric(11)
  H <- matrix(0, 11, 11)
  for (a in delta) {
    z <- exp(drop(a %*% f$xi))
    pr <- z / sum(z)
    mu <- drop(crossprod(pr, a))
    ll <- ll - log(sum(z))
    score <- score - mu
    H <- H + crossprod(a, pr * a) - tcrossprod(mu)
  }
  ref <- .mfrm_cml_contrast_moments(f, .mfrm_cml_design_cache(f$encoding, f$xi_layout))
  expect_lt(max(abs(c(ref$loglik - ll, ll - f$loglik, ref$score - score, score,
                      ref$information - H))), 1e-7)
  # Choose one origin for the reference calculation, retain the three steps.
  j <- setdiff(1:11, 6L)
  R <- cbind(contr.sum(6), matrix(0, 6, 6))[, j]
  V <- R %*% solve(H[j, j]) %*% t(R)
  W <- rbind(c(-1,1,0,0,0,0), c(0,0,0,-1,1,0))
  result <- mfrm_contrasts(f, panel_weights, "Rater", tolerance = .3)
  expect_identical(result$estimates$Status, c("unidentified_contrast", "provided", "provided"))
  expect_true(all(is.na(vcov(result)[1, ])))
  expect_true(all(is.na(result$estimates$NonuniqueValue)))
  expect_lt(max(abs(vcov(result)[2:3, 2:3] - W %*% V %*% t(W))), 1e-7)
  expect_equal(result$estimates$SE[2]^2, V[1,1] + V[2,2] - 2 * V[1,2], tolerance = 1e-7)
  expect_gt(abs(V[1,2]), 1e-4)
  expect_false(f$readiness$ready)
  expect_identical(result$anchors, f$encoding$anchor_application)
  expect_match(result$design$CovarianceBasis, "identified conditional")
  expect_identical(attr(confint(result), "reason_code"), c(D = "unidentified_contrast"))
  expect_identical(result$estimates$Decision[1], "hold")
})

test_that("changing the origin preserves the within-panel CML contrasts with and without anchors", {
  a <- data.frame(Facet = "Criterion", Level = paste0("C", 1:3), Anchor = c(-.45, -.15, .15))
  for (i in list(integer(), 1:2)) {
    f <- split_rsm(if (length(i)) a[i, ])
    get_result <- function(fit, w = panel_weights) mfrm_contrasts(fit, w, "Rater", tolerance = .3)
    local <- get_result(f)
    rev <- get_result(f, lapply(panel_weights, `-`))
    expect_identical(local$estimates$Status, rev$estimates$Status)
    expect_equal(coef(local), -coef(rev))
    expect_equal(local$estimates$Lower, -rev$estimates$Upper)
    expect_equal(vcov(local), vcov(rev))
    expect_true(is.na(coef(local)[1]))
    for (shift in c(0, .5)) {
      known <- a[if (length(i)) 1:3 else c(1, 3), ]
      known$Anchor[known$Level == "C3"] <- .15 + shift
      reference <- get_result(split_rsm(known))
      expect_equal(coef(local)[2:3], coef(reference)[2:3], tolerance = 1e-7)
      expect_equal(vcov(local)[2:3,2:3], vcov(reference)[2:3,2:3], tolerance = 1e-7)
      if (shift == 0) origin <- coef(reference)[1]
      else expect_equal(coef(reference)[1], origin - .5, tolerance = 1e-7)
    }
  }
})

test_that("conditional contrasts cannot bypass failed checks, missing information or fixed values", {
  f <- split_rsm()
  result <- function(x, ...) mfrm_contrasts(x, panel_weights, "Rater", ...)$estimates
  for (case in c("optimizer", "boundary", "solver", "predictors", "likelihood", "review")) {
    invalid <- f
    if (case == "optimizer") invalid$converged <- FALSE
    if (case == "boundary") invalid$boundary_audit$detected <- TRUE
    if (case == "solver") invalid$boundary_audit$status <- "solver_unavailable"
    if (case == "predictors") invalid$step_cumulative[1, 2] <- 0
    if (case == "likelihood") invalid$loglik <- f$loglik - 1
    if (case == "review") invalid$encoding$weight[1] <- 2
    expect_true(all(is.na(result(invalid)$SE)), info = case)
  }
  expect_true(all(result(f, se_type = "sandwich")$Status == "sandwich_requires_MML"))
  mixed <- mfrm_contrasts(f, list(tiny = 1e-8 * panel_weights$D,
    within = c(B1 = -2, A1 = -1, A2 = 1, B2 = 2)), "Rater")
  expect_identical(mixed$estimates$Status, c("unidentified_contrast", "provided"))
  expect_equal(unname(coef(mixed)[2]), sum(result(f)$Estimate[2:3] * c(1, 2)))
  a <- data.frame(Facet = "Rater", Level = c("A1","A2"), Anchor = c(-.2, 0))
  fixed <- result(split_rsm(a))
  expect_identical(fixed$Status, c("unidentified_contrast", "fixed_by_design", "provided"))
  expect_equal(fixed$Estimate[2], .2)
  expect_true(is.na(fixed$SE[2]))
})
