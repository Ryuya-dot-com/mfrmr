ga_schedule <- function(design = "split") {
  person <- rep(1:8, each = 2)
  group <- (person + 1L) %/% 2L
  shared <- rep(c(FALSE, TRUE), 8)
  rotate <- switch(design, nested = FALSE, rotated = shared,
                   split = shared | person %% 2L == 0L)
  data.frame(RatingID = paste0("id", 1:16), Person = person, Group = group,
             Activity = ifelse(shared, group, person), Task = c("individual", "shared"),
             Criterion = c("S", "G"), Rater = if (design == "nested") group else
               ifelse(rotate, group %% 4L + 1L, group))
}

test_that("person-rater connectivity and conditional location contrasts are distinct", {
  compare <- function(design) {
    z <- .mfrm_ga_assignment(ga_schedule(design), rating_max = 2)$planned
    m <- z$locations
    c(z$components, m$rank, m$columns, length(unique(m$groups$Block)),
      length(unique(m$raters$Block)))
  }
  expect_equal(compare("nested"), c(4, 12, 15, 1, 4))
  expect_equal(compare("rotated"), c(1, 12, 15, 4, 4))
  expect_equal(compare("split"), c(1, 15, 15, 1, 1))
})

test_that("missing records, blank scores and planned gaps stay distinct", {
  p <- ga_schedule()
  d <- transform(p, Score = 1:16 %% 3L)
  one <- .mfrm_ga_assignment(p, d[-1, ], rating_max = 2, rating_min = 0)
  expect_false(one$observed$all_members_both_tasks)
  expect_equal(one$observed$locations$rank, 15)
  expect_equal(one$observed$comparisons$Identifiable, c(28, 28, 6, 6))
  expect_equal(one$records$Status[1], "missing_record")
  expect_equal(one$observed$members$Partner[1], "2")
  d$Score[5] <- NA
  v <- .mfrm_ga_assignment(p, d[16:2, ], rating_max = 2, rating_min = 0)
  expect_equal(v$records$Status[c(1, 5)], c("missing_record", "missing_score"))
  expect_equal(v$records$ObservedRow[c(1, 5)], c(NA_integer_, 12L))
  expect_equal(v$observed$locations$rank, 14)
  expect_equal(length(unique(v$observed$locations$groups$Block)), 1)
  r <- v$observed$locations$raters
  expect_equal(r$Block == r$Block[r$Rater == "2"], r$Rater == "2")
  expect_equal(sum(v$observed$categories$Ratings), 14)
  expect_equal(v$observed$tasks$Ratings, c(6, 8))
  p$Expected <- seq_len(nrow(p)) != 1L
  w <- .mfrm_ga_assignment(p, d[-1, ], rating_max = 2, rating_min = 0)
  expect_equal(w$records$Status[1L], "planned_gap")
  expect_equal(w$planned$tasks$Ratings, c(7, 8))
  expect_error(.mfrm_ga_assignment(p, d, rating_max = 2, rating_min = 0), "id1")
  d$Score[1L] <- NA
  template <- .mfrm_ga_assignment(p, d, rating_max = 2, rating_min = 0)
  expect_equal(template$records$Status[1L], "planned_gap")
  expect_equal(template$observed, w$observed)
})

test_that("a missing partner, reassignment and no score variation trigger separate reviews", {
  p <- ga_schedule()
  d <- transform(p, Score = 1)
  z <- .mfrm_ga_assignment(p, d[-(1:2), ], rating_max = 2, rating_min = 0)
  expect_equal(z$observed$groups$shared, c(1, 2, 2, 2))
  expect_equal(z$observed$members$shared, c(0, rep(1, 7)))
  expect_equal(z$observed$comparisons$Identifiable, c(21, 21, 6, 6))
  expect_true(any(grepl("partner", z$review)))
  expect_true(any(grepl("variation", z$review)))
  d$Rater[1] <- 5L
  z <- .mfrm_ga_assignment(p, d, rating_max = 2, rating_min = 0)
  expect_equal(which(z$records$Reassigned), 1)
  expect_equal(z$observed$locations$columns, 16)
  expect_equal(z$planned$locations$columns, 15)
  expect_true(z$observed$all_members_both_tasks)
  expect_equal(z$observed$distinct_scores, 1)
  expect_equal(.mfrm_ga_assignment(p, d[FALSE, ], rating_max = 2, rating_min = 0)$observed$locations$rank, 0)
  solo <- .mfrm_ga_assignment(p, subset(d, Task == "shared"), rating_max = 2, rating_min = 0)
  expect_equal(length(unique(solo$observed$locations$groups$Block)), 4)
  expect_equal(solo$observed$groups$Both, rep(0L, 4))
  blank <- .mfrm_ga_assignment(p, transform(p, Score = NA), rating_max = 2, rating_min = 0)
  expect_true(all(blank$records$Status == "missing_score"))
  expect_equal(blank$observed$comparisons$Identifiable, rep(0, 4))
})

test_that("losing both partners' task scores affects different person comparisons", {
  p <- ga_schedule()
  d <- transform(p, Score = 1:16 %% 3L)
  a <- .mfrm_ga_assignment(p, d[-c(1, 3), ], rating_max = 2, rating_min = 0)$observed
  b <- .mfrm_ga_assignment(p, d[-c(2, 4), ], rating_max = 2, rating_min = 0)$observed
  expect_equal(a$comparisons$Identifiable, c(16, 28, 3, 6))
  expect_equal(b$comparisons$Identifiable, c(28, 16, 3, 6))
  expect_equal(a$comparisons$Total, b$comparisons$Total)
  expect_equal(a$locations$persons$Individual[1:2], c(1, 1))
  expect_true(all(a$locations$persons$Individual[3:8] != 1))
  expect_false(a$all_members_both_tasks)
  expect_length(a$review, 1L)
})

test_that("records with duplicate cells, conflicting identities or invalid scores need review", {
  p <- ga_schedule()
  d <- transform(p, Score = 1)
  expect_error(.mfrm_ga_assignment(p, rbind(d, d[1, ]), rating_max = 2, rating_min = 0), "Duplicate RatingID.*id1")
  extra <- transform(d[1, ], RatingID = "extra")
  expect_error(.mfrm_ga_assignment(p, rbind(d, extra), rating_max = 2, rating_min = 0), "Person/Criterion/Rater.*extra")
  d$Activity[2] <- 99
  expect_error(.mfrm_ga_assignment(p, d, rating_max = 2, rating_min = 0), "id2")
  expect_error(.mfrm_ga_assignment(d, rating_max = 2, rating_min = 0), "activity")
  expect_error(.mfrm_ga_assignment(p[-(1:2), ], rating_max = 2), "two people")
  expect_error(.mfrm_ga_assignment(p, transform(p, Score = as.Date("2025-01-01")), rating_max = 2, rating_min = 0), "numeric Score")
  for (bad in list(3, -1, NaN, Inf, 1.5))
    expect_error(.mfrm_ga_assignment(p, transform(p, Score = bad), rating_max = 2, rating_min = 0), "id1")
  p$Criterion[1L] <- "G"
  expect_error(.mfrm_ga_assignment(p, rating_max = 2), "criterion")
  expect_error(.mfrm_ga_assignment(p, d, rating_max = 2), "rating_min")
})
