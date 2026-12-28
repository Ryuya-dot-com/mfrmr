test_that("declared missing codes give the same WLE roster and scores in both scoring paths", {
  d <- load_mfrmr_data("example_core")
  train <- subset(d, Person != "P012")
  x <- subset(d, Person == "P012")
  fit <- fit_mfrm(train, "Person", c("Rater", "Criterion"), "Score", missing_codes = 99)
  bundle <- mfrm_calibration_bundle(fit, "missing")
  missing <- x
  missing$Score[1] <- 99
  reference <- predict(fit, x[-1, ], type = "wle")
  expect_identical(predict(fit, missing, type = "wle"), reference)
  check <- score_mfrm_bundle(bundle, missing, "Rater", cut_scores = 0)
  expect_identical(check$scores$Estimate, reference$Estimate)
  expect_equal(check$scores$Category, 1)
  expect_equal(check$row_events$Reason, "missing_code")
  missing$Score[1] <- NA
  expect_identical(predict(fit, missing, type = "wle"), reference)
  extra <- rbind(missing, transform(x[1, ], Person = "pending", Rater = "99"),
                 transform(x[2, ], Person = "99"))
  scored <- predict(fit, extra, type = "wle")
  expect_identical(scored, predict(bundle, extra))
  expect_setequal(scored$Person, c("P012", "pending"))
  expect_identical(scored$Status[scored$Person == "pending"], "no_usable_ratings")
  expect_true(is.na(scored$Estimate[scored$Person == "pending"]))
  expect_error(predict(fit, transform(missing, Score = replace(Score, 2, 8)), type = "wle"),
               "row 2.*outside")

  named <- transform(train, ID = Person, Y = Score, W = 1)
  f <- fit_mfrm(named, "ID", c("Rater", "Criterion"), "Y", missing_codes = TRUE, weight = "W")
  incoming <- transform(x, Person = "99", Score = factor(replace(Score, 1, 99)))
  aliased <- predict(f, incoming, type = "wle")
  explicit <- transform(incoming, ID = Person, Y = as.character(Score), W = 1)
  expect_identical(aliased, predict(mfrm_calibration_bundle(f, "aliases"), explicit))
  expect_identical(aliased$Person, "99")
  expect_equal(aliased$Estimate, reference$Estimate)
})

test_that("independent incoming repeats remain visible and contribute to scoring", {
  d <- load_mfrmr_data("example_core")
  x <- subset(d, Person == "P012")
  train <- subset(d, Person != "P012")
  fit <- fit_mfrm(train, "Person", c("Rater", "Criterion"), "Score",
                  spec = list(repeated_ratings = "independent"))
  bundle <- mfrm_calibration_bundle(fit, "repeats")
  repeated <- rbind(x, x[4, ])
  batch <- score_mfrm_bundle(bundle, repeated, "Rater", cut_scores = 0)
  expect_equal(batch$row_events$InputRow, 17)
  expect_identical(batch$row_events$Reason, "independent_repeat")
  expect_true(batch$row_events$Retained)
  expect_equal(batch$manifest[["scoring_retained_rows"]], "17")
  expect_identical(batch$scores$Estimate, predict(fit, repeated, type = "wle")$Estimate)
  expect_equal(batch$scores$Category, 1)
  expect_equal(score_mfrm_bundle(bundle, x, cut_scores = 0)$scores$Category, 2)
  expect_equal(batch$influence$RemovedRows[batch$influence$Level == "R04"], 5)
})
