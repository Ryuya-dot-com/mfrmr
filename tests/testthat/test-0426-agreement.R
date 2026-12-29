test_that("agreement counts steps on the rubric and differences in score units", {
  grades <- c(1, 1, 2, 3, 3, 2, 3, 1)
  for (rubric in list(1:3, c(1, 1.5, 2), c(0, 10, 20), c(.1, .5, 9))) {
    d <- data.frame(Person = rep(1:4, 2), Rater = rep(c("A", "B"), each = 4),
                    Score = rubric[grades])
    a <- describe_mfrm_data(d, "Person", "Rater", "Score", rating_levels = rubric)$agreement
    ref <- interrater_agreement(d, categories = rubric, metric = "exact")
    expect_equal(a$pairs$AdjacentCount, 2)
    expect_equal(a$pairs$Adjacent, ref$pairwise$AdjacentAgreement)
    expect_equal(a$summary$AdjacentAgreement, .5)
    expect_equal(a$pairs$MAD, mean(abs(d$Score[1:4] - d$Score[5:8])))
  }

  d <- data.frame(Person = rep(1:5, each = 2), Rater = c("A", "B"),
                  Score = rep(1:5/10, each = 2), w = c(.1, 1))
  pair <- describe_mfrm_data(d, "Person", "Rater", "Score", weight = "w",
                             rating_levels = 1:5/10)$agreement$pairs
  expect_equal(pair$ExactCount, 5)
  expect_equal(pair$MAD, 0, tolerance = 0)
})

test_that("repeats compare weighted mean positions without rounding to a grade", {
  # The first rater's means are 0.75 and 1.5 on positions 0, 1, 2.
  d <- data.frame(Person = rep(1:2, each = 3), Rater = c("A", "A", "B"),
                  Score = c(0, 1, 10, 1, 10, 1), w = c(1, 3, 1, 1, 1, 1))
  a <- describe_mfrm_data(d, "Person", "Rater", "Score", weight = "w",
                          rating_levels = c(0, 1, 10), repeated_ratings = "independent")$agreement
  expect_equal(a$summary$RepeatedCells, 2)
  expect_equal(a$pairs$N, 2)
  expect_equal(a$pairs$ExactCount, 0)
  expect_equal(a$pairs$AdjacentCount, 1)
  expect_equal(a$pairs$MAD, mean(c(9.25, 4.5)))
})

test_that("decimal peer means preserve missingness strata and their denominators", {
  d <- data.frame(Person = rep(1:5, each = 2), Rater = c("A", "B"),
                  Score = c(NA, .1, .1, .1, .2, .1, .3, .1, .5, .1))
  inspect <- function(data, rubric) {
    describe_mfrm_data(data, "Person", "Rater", "Score", rating_levels = rubric)$missing_by_other_score
  }
  z <- inspect(d, c(.1, .2, .3, .5))
  near <- z[which(abs(z$OtherMean - .1) < 1e-12), ]
  expect_equal(near$Cells, 6)
  expect_equal(near$MissingScoreCells, 1)
  expect_equal(near$UnavailableRate, 1/6)
  d <- data.frame(Person = rep(1:3, each = 3), Rater = c("A", "B", "C"),
                  Score = c(NA, .1, .3, .3, .2, .2, .1, .2, .200000001))
  marks <- c(.1, .2, .200000001, .3)
  z <- inspect(d, marks)
  expect_equal(z$Cells[which(z$OtherMean == .2)], 2)
  expect_equal(z$MissingScoreCells[which(z$OtherMean == .2)], 1)
  expect_equal(z$Cells[which(abs(z$OtherMean - .2000000005) < 1e-12)], 1)
  expect_equal(z, inspect(d[9:1, ], marks))
})

test_that("agreement keeps ordinary NA separate from invalid numeric grades", {
  d <- data.frame(Person = rep(1:4, each = 2), Rater = c("A", "B"),
                  Score = c(1, 1, 2, 2, 3, 3, 4, NA))
  expect_equal(interrater_agreement(d, categories = 1:4)$pairwise$N, 3)
  ref <- data.frame(Person = 1:4, Score = 1:4)
  for (bad in c(Inf, -Inf, NaN)) {
    d$Score[8] <- bad
    expect_error(interrater_agreement(d, categories = 1:4), "observed score at row 8")
    expect_error(interrater_agreement(d, categories = 1:4, reference = ref), "observed score at row 8")
    expect_error(interrater_agreement(d, categories = 1:4,
                 reference = transform(ref, Score = replace(Score, 2, bad))), "reference score at row 2")
  }
})

test_that("a display limit preserves pair order including zero overlap and the full summary", {
  d <- data.frame(Person = 1:12, Rater = rep(1:3, each = 4), Score = rep(1:4, 3))
  inspect <- function(data, n = NULL) {
    describe_mfrm_data(data, "Person", "Rater", "Score", agreement_top_n = n)
  }
  empty <- inspect(d, 1)
  expect_equal(empty$linkage_summary$SparseLevels, 0)
  expect_equal(empty$linkage_summary$LinkingPersons, 0)
  expect_equal(empty$agreement$summary$UnavailablePairs, 3)
  expect_equal(empty$agreement$pairs$N, 0)
  expect_true(is.na(empty$agreement$pairs$Exact))

  d <- rbind(d, data.frame(Person = c(5, 6, 7, 8), Rater = c(3, 3, 4, 4), Score = c(1, 2, 4, 3)))
  full <- inspect(d)$agreement
  expect_equal(full$pairs$N[1], 0)
  expect_equal(full$summary$Pairs, 6)
  expect_equal(full$summary$AvailablePairs, 2)
  expect_equal(full$summary$UnavailableCorrelationPairs, 4)
  expect_equal(full$summary$TotalPairs, 4)
  expect_equal(full$summary$ExactAgreement, .5)
  for (n in c(1, 4, 10)) {
    top <- inspect(d, n)$agreement
    expect_identical(top$pairs, head(full$pairs, n))
    expect_identical(top$summary, full$summary)
  }
})

test_that("selecting one metric preserves pairwise kappa and unused rubric positions", {
  d <- data.frame(Person = rep(1:6, 2), Rater = rep(c("A", "B"), each = 6),
                  Score = c(1, 1, 2, 2, 5, 5, 1, 2, 1, 5, 2, 5))
  for (w in c("quadratic", "linear", "unweighted")) {
    run <- function(m, grades = 0:7) interrater_agreement(d, categories = grades, metric = m, weights = w)
    full <- run("all")
    expect_equal(full$pairwise$AdjacentAgreement, 4/6)
    for (m in c("exact", "kappa", "icc", "gwet_ac2", "krippendorff_alpha")) {
      z <- run(m)
      expect_equal(z$pairwise, full$pairwise)
      expect_equal(z$summary, full$summary[full$summary$Metric %in% z$summary$Metric, ])
    }
    wide <- run("icc", 0:800)
    expect_equal(wide$summary, full$summary[full$summary$Metric %in% wide$summary$Metric, ])
    expect_equal(wide$pairwise, full$pairwise)
  }
})

test_that("decimal gap warnings show original scores and tibble input is quiet", {
  d <- data.frame(Person = rep(1:5, each = 2), Rater = c("A", "B"),
                  Score = c(1, 1, 1, 1.5, 2.5, 3, 3, 3, 3, 3))
  gap <- "1.5 at input row 4, 2.5 at input row 5"
  expect_warning(describe_mfrm_data(d, "Person", "Rater", "Score", rating_levels = seq(1, 3, .5)), gap)
  expect_warning(.mfrm_encode_dataset(d, "Person", "Rater", "Score",
                                      rating_levels = seq(1, 3, .5)), gap)
  x <- tibble::as_tibble(load_mfrmr_data("example_operational"))
  expect_warning(describe_mfrm_data(x, "Person", c("Rater", "Criterion"), "Score",
                                    rating_min = 1, rating_max = 4), NA)
})
