test_that("losing one whole response can split a panel despite multiple shared traits", {
  # A--B and B--C each have their own response. The third panel is separate.
  d <- data.frame(Person = c(1,1,1,1,2,2,3,3,4,5), Essay = "E",
                  Trait = c("x","x","y","y","x","x","x","x","x","x"),
                  Rater = c("A","B","A","B","B","C","D","E","A","C"))
  audit <- function(z) check_mfrm_connectivity(z, "Person", c("Rater", "Trait"),
    score = NULL, response_id = "Essay", rater_facet = "Rater")
  x <- audit(d)
  expect_equal(x$double_scoring$responses$LinksLost, c(2,2,1,0,0))
  expect_equal(x$double_scoring$responses$RatersLost, c(0,0,2,0,0))
  expect_output(print(x), "Removing one response")
  # Two distinct cells of one response form alternate paths. Both disappear.
  d <- transform(d[1:6, ], Rater = c("A","B","A","C","B","C"))
  expect_equal(audit(d)$double_scoring$responses$LinksLost, c(2,0))
  # With a distinct response for each edge the cycle survives every deletion.
  d$Essay[3:4] <- "F"
  expect_equal(audit(d)$double_scoring$responses$LinksLost, c(0,0,0))
  d$Trait[4] <- "x"
  # A and C no longer share a criterion on the same essay.
  expect_equal(audit(d)$double_scoring$responses$LinksLost, c(2,0,2))
  expect_identical(audit(d[6:1, ]), audit(d))
})

test_that("score profiles compare like cells without treating repeats as first scores", {
  d <- data.frame(Person = c(1:4, 3, 4), Rater = rep(c("a","b"), c(4,2)),
                  Essay = "E", Score = c(1,2,4,5,4,3))
  audit <- function(z) check_mfrm_connectivity(z, "Person", "Rater", "Score",
    response_id = "Essay", rater_facet = "Rater", rating_min = 1, rating_max = 5,
    double_scoring = TRUE)
  x <- audit(d)
  s <- summary(x)$score_profile
  expect_equal(s$SingleCells, c(2,0))
  expect_equal(s$SingleMean, c(1.5,NA))
  expect_equal(s$SharedMean, c(4.5,3.5))
  expect_output(print(x), "how responses were selected")
  d <- rbind(d, transform(d[4, ], Score = 3))
  expect_warning(repeat_audit <- audit(d[7:1, ]), "Repeated person-facet")
  expect_equal(repeat_audit$score_profile$Repeated, c(1,0))
  expect_equal(repeat_audit$score_profile$SharedMean, c(4,3.5))
  d$Score[5] <- NA
  expect_warning(y <- audit(d[1:6, ]), "Omitted 1")
  expect_equal(y$score_profile$SingleCells, c(3,0))
  expect_equal(y$double_scoring$responses$LinksLost, c(0,0,0,1))
  expect_identical(summary(unserialize(serialize(y, NULL))), summary(y))
})

.sparse_panel <- function() {
  withr::local_seed(721001)
  d <- expand.grid(Person = 1:96, Rater = 1:2, Criterion = 1:2)
  theta <- .65 + .70 * rnorm(96)
  eta <- theta[d$Person] - c(-.79, .79)[d$Rater] - c(-.2, .2)[d$Criterion]
  d$Score <- simulate_mfrm_ratings(eta, -2:2)
  allocate <- function(ordering) {
    k <- ordering[d$Person]
    d[(d$Rater == 1 & k <= 60) | (d$Rater == 2 & k > 36), ]
  }
  list(random = allocate(sample.int(96)), sorted = allocate(rank(theta)))
}

test_that("equal overlap counts can mask opposite score patterns across raters", {
  panels <- .sparse_panel()
  audit <- function(rows) {
    check_mfrm_connectivity(rows, "Person", c("Rater", "Criterion"), "Score",
      response_id = "Person", rater_facet = "Rater", rating_min = 0, rating_max = 5,
      double_scoring = TRUE)
  }
  random <- audit(panels$random)
  sorted <- audit(panels$sorted)
  expect_identical(random$double_scoring$overview, sorted$double_scoring$overview)
  a <- sorted$double_scoring$overview
  expect_equal(c(a$Rows, a$SharedResponses, a$Components), c(240, 24, 1))
  p <- summary(sorted)$score_profile
  expect_equal(p$SharedMean - p$SingleMean, c(5/18, 29/72, -11/36, -2/3))
  expect_false(identical(random$score_profile, p))
  expect_output(print(sorted), "can bias severity comparisons")
  expect_output(print(summary(sorted)), "can bias severity comparisons")
})

test_that("pair comparability follows IDs when counts mask a changed comparison", {
  d <- data.frame(RatingID = 1:8, Person = rep(1:4, each = 2), Group = rep(1:2, each = 4),
                  Activity = c("solo", "talk"), Task = c("individual", "shared"),
                  Criterion = c("S", "G"), Rater = c("A","B","B","A","B","B","A","A"))
  p <- d
  p$Rater[1] <- "C"
  s <- transform(d, Score = 1:8 %% 3)
  s$Rater[3] <- "C"
  audit <- function(z) check_mfrm_connectivity(z, pair_plan = p, rating_min = 0, rating_max = 2)
  x <- audit(s)
  z <- summary(x)
  expect_equal(z$comparisons$Identifiable[c(1,5)], c(1,1))
  expect_equal(unname(unlist(z$stability[1,-1])), c(1,0,1,1,0))
  expect_equal(z$stability$Retained[2], 2)
  expect_identical(summary(audit(s[8:1, ]))$stability, z$stability)
  expect_identical(summary(unserialize(serialize(x, NULL))), z)
  expect_output(print(z), "different partner")
  p <- d
  s <- transform(d, Score = c(1,0,1,2,2,1,0,1))
  expect_equal(summary(audit(s))$stability$Retained[4], 1)
  expect_equal(audit(s)$observed$rotation$Separation, "Detected")
  s$Score[4] <- NA
  expect_equal(summary(audit(s))$stability$Lost[4], 1)
  expect_equal(audit(s)$observed$rotation$Separation, "Not checked")
  s$Rater[4] <- "X"
  expect_equal(summary(audit(s))$stability$AddedRoster[4], 0)
})

test_that("a sparse severity contrast needs joint information and an identified population", {
  panels <- .sparse_panel()
  fit <- function(rows, method) fit_mfrm(rows, "Person", c("Rater", "Criterion"),
    "Score", method = method, model = "RSM", rating_min = 0, rating_max = 5)
  gap <- function(x) mfrm_contrasts(x, list(gap = c("2" = 1, "1" = -1)),
                                    facet = "Rater")$estimates
  x <- fit(panels$random, "MML")
  b <- gap(x)
  # Free calibration with TAM 4.3-25 and ConQuest 5.72.3 on the same 240 rows.
  expect_lt(abs(b$Estimate - 1.36013281), 1e-4)
  expect_lt(abs(x$loglik + 336.40200755), 1e-4)
  # Full observed information includes log SD. Curvature along the
  # severity coordinate alone gives 0.15307 for this contrast.
  expect_lt(abs(b$SE - 0.23793558), 1e-4)
  y <- suppressWarnings(fit(panels$sorted, "MML"))
  expect_true("population_variance_not_resolved" %in% y$readiness$reason_codes)
  expect_true(is.na(gap(y)$SE))
  z <- gap(fit(panels$sorted, "CML"))
  expect_identical(z$Status, "provided")
  expect_equal(z$CMLNonExtremeSharedPersons, 24)
  expect_lt(abs(z$Estimate - 1.38668934), 1e-4)
})
