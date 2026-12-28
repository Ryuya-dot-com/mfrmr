test_that("inclusive decisions do not split a tied score when ratings are reordered", {
  set.seed(925203002L)
  d <- expand.grid(Person = seq_len(60L), Rater = c("A", "B"))
  d$Score <- rbinom(nrow(d), 1, plogis(rnorm(60)[d$Person] - c(.3, -.3)[d$Rater]))
  total <- rowSums(matrix(d$Score, ncol = 2L))
  # For b and -b the total-one posterior under N(0,1) is even.
  cuts <- .5 + c(-.Machine$double.eps, 0, .Machine$double.eps)
  for (i in 1:3) {
    x <- d[sample.int(nrow(d)), ]
    w <- suppressWarnings(step_mfrm_measure(mfrm_workflow(x, "Person", "Rater", "Score"),
                                           method = "MML", population_sd = 1))
    z <- step_mfrm_diagnose(w, cut_scores = list(fair = cuts))
    tab <- z$diagnostics$decisions
    expect_equal(tab$PassCount, c(45, 45, sum(total == 2)))
    expect_true(all(tab$PendingCount == 0))
    p <- w$fit$person
    expect_true(all(p$FairM[match(which(total == 1), p$Person)] == .5))
    by_id <- attr(.tidymfrm_cut_decisions(w$fit, .5, by_person = TRUE), "person_decisions")
    expect_identical(by_id$Decision[match(seq_along(total), by_id$Person)],
                     ifelse(total >= 1, "Pass", "Fail"))
  }
})

test_that("reflected decimal ratings recover the middle only for a symmetric scale", {
  set.seed(925205001)
  eta <- outer(rnorm(100), c(.6, .3, -.3, -.6), "-")
  u <- matrix(runif(400), 100L, 4L) * (1 + exp(eta + .6) + exp(2 * eta))
  a <- (u > 1) + (u > 1 + exp(eta + .6))
  a <- a[rowSums(a) %in% 1:7, ][1:30, ]
  y <- rbind(a, 2 - a[, 4:1]) * .5
  d <- expand.grid(Person = 1:60, Rater = LETTERS[1:4])
  d$Score <- c(y)
  f <- fit_mfrm(d[sample.int(240), ], "Person", "Rater", "Score", rating_levels = c(0, .5, 1))
  expect_true(all(f$person$FairM[match(which(rowSums(y) == 2), f$person$Person)] == .5))
  expect_equal(.tidymfrm_cut_decisions(f, .5)$PassCount, sum(rowSums(y) >= 2))
  f$encoding$rating_levels <- c(0, .5 - 1e-12, 1)
  expect_null(.mfrm_fair_midpoint(f))
})

test_that("unresolved deviations are withheld, not promoted or rounded away", {
  x <- c(-1e-10, -1e-14, 0, 1e-14, 1e-10, NA_real_)
  expect_identical(.mfrm_cut_pass(x, 0), c(FALSE, NA, TRUE, NA, TRUE, NA))
  expect_identical(.mfrm_point_category(x, c(-1, 0, 1)), c(2L, NA, 3L, NA, 3L, NA))
  f <- fit_mfrm(load_mfrmr_data("example_core"), "Person", c("Rater", "Criterion"), "Score")
  at <- f$person$FairM[1]
  tab <- .tidymfrm_cut_decisions(f, c(at - 1e-10, at + 1e-14, at + 1e-10), by_person = TRUE)
  expect_match(tab$InferenceReason[2], "cut_numerically_unresolved")
  by_id <- attr(tab, "person_decisions")
  expect_identical(by_id$Decision[by_id$Person == f$person$Person[1]], c("Pass", "Pending", "Fail"))
})
