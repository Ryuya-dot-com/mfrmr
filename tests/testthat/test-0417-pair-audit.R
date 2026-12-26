pair_audit_plan <- function() {
  data.frame(RatingID = 1:8, Person = rep(1:4, each = 2),
             Group = rep(1:2, each = 4), Activity = c("solo", "talk"),
             Task = c("individual", "shared"), Criterion = c("S", "G"),
             Rater = c("A", "B", "B", "A", "B", "B", "A", "A"))
}

test_that("an unscored substitute is on the roster but supplies no links", {
  plan <- pair_audit_plan()
  d <- transform(plan, Score = 1:8 %% 3)
  d$Rater[5] <- "X"
  d$Score[5] <- NA
  x <- check_mfrm_connectivity(d, pair_plan = plan, rating_min = 0, rating_max = 2)
  r <- subset(as.data.frame(x, component = "raters"), Stage == "Observed")
  expect_setequal(r$Rater, c("A", "B", "X"))
  expect_identical(r$Block == r$Block[1], r$Rater != "X")
  expect_equal(x$observed$tasks$Raters, c(2, 2))
  expect_equal(x$observed$locations$rank, 7)
  expect_equal(x$observed$locations$columns, 8)
  comparison <- subset(summary(x)$comparisons, Target == "Rater")
  expect_equal(comparison$Identifiable, c(1, 1))
  expect_equal(comparison$Total, c(1, 3))
  expect_equal(plot(x)$data$Label[c(4, 8)], c("1 / 1", "1 / 3"))
  expect_output(print(summary(x)), "substitutes with no scores")
  d$Score[] <- NA
  none <- check_mfrm_connectivity(d, pair_plan = plan, rating_min = 0, rating_max = 2)
  expect_equal(none$observed$comparisons$Total[4], 3)
  expect_equal(none$observed$comparisons$Identifiable, rep(0, 4))
})

test_that("a planned gap can be retained or omitted during reassignment", {
  plan <- transform(pair_audit_plan(), Expected = TRUE)
  plan <- rbind(plan, transform(plan[1, ], RatingID = 9, Expected = FALSE, Rater = "X"))
  d <- transform(plan, Score = c(1:8 %% 3, NA))
  d$Rater[1] <- "X"
  check <- function(z) check_mfrm_connectivity(z, pair_plan = plan, rating_min = 0, rating_max = 2)
  omitted <- check(d[-9, ])
  kept <- check(d[c(9, 1:8), ])
  expect_identical(kept$observed, omitted$observed)
  expect_identical(summary(kept), summary(omitted))
  expect_identical(which(kept$records$Reassigned), 1L)
  expect_equal(kept$records$ObservedRow[9], 1)
  expect_output(print(kept), "Planned gaps 1")
  d$Rater[9] <- "unused"
  expect_true(is.na(check(d)$records$ActualRater[9]))
  d$Score[9] <- 1
  expect_error(check(d), "score in a planned gap")
  d$Score[9] <- NA
  expect_error(check(rbind(d, d[9, ])), "Duplicate RatingID")
  plan$Expected[9] <- TRUE
  d$Rater[9] <- "X"
  expect_error(check(d), "Duplicate Person/Criterion/Rater")
})
