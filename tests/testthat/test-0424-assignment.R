test_that("first-score selection is checked against the actual fitted records", {
  d <- expand.grid(id = 1:40, r = c("A", "B"))
  d$y <- rep(c(0, 1, 1, 0, 1), 16)
  d$y[41:80] <- rep(c(1, 0, 1, 0), 10)
  d <- d[d$r == "A" | d$id <= 30, ]
  ledger <- transform(d[d$r == "A", ], Selected = id <= 30)
  rule <- list(assignment = "random", sharing = "score", ledger = ledger, probability = c(.8, .5))
  contrast <- function(f, s = NULL) mfrm_contrasts(f, list(ab = c(A = 1, B = -1)), "r", selection = s)
  f <- fit_mfrm(d, "id", "r", "y", method = "CML", rating_min = 0, rating_max = 1)
  expect_match(summary(contrast(f))$NextCheck, "first scores")
  expect_error(contrast(f, rule), class = "mfrm_selection_withheld")
  expect_error(contrast(f, list(sharing = "quota")), "quota")
  g <- suppressWarnings(fit_mfrm(d, "id", "r", "y", method = "MML", rating_min = 0, rating_max = 1,
                population_sd = 1))
  expect_identical(contrast(g, rule)$estimates$SelectionStatus, "candidate")
  expect_equal(contrast(g, rule)$estimates$Estimate, contrast(g)$estimates$Estimate)
  expect_error(contrast(g, list(sharing = "score")), "Recover")
  rule$ledger$y[1] <- 1
  expect_error(contrast(g, rule), "Reconcile")
  expect_warning(h <- contrast(g, list(assignment = "background", sharing = "random")), "pre-rating")
  expect_match(summary(h)$NextCheck, "pre-rating")
})
