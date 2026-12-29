test_that("companion EAP decisions keep direction and use the stated tail", {
  d <- load_mfrmr_data("example_core")
  rubric <- list(construct = "Perceived accentedness", low_label = "No accent",
                 high_label = "Strong accent")
  run <- function(direction) mfrm_analysis(d, "Person", c("Rater", "Criterion"),
    "Score", testlet = "Rater", rating_min = 1, rating_max = 4, direction = direction)
  w <- run(rubric)
  decide <- function(f, k) predict(f, type = "decision", cut_scores = list(logit = k))
  expect_identical(w$testlet$direction, w$fit$direction)
  expect_error(decide(w$testlet, 0), "none")
  expect_error(classification_table(w$testlet, cut_scores = list(logit = 0)), "higher-is-passing")
  rubric$decision <- "lower"
  low <- run(rubric)
  f <- low$testlet
  cut <- f$person$Estimate[1]
  x <- decide(f, cut)
  expect_identical(x$Decision[1], "Pass")
  expect_equal(x$Category[1], 1)
  expect_equal(x$PassProb[1], .5)
  expect_equal(x$PassProb, pnorm((cut - x$Estimate) / x$SD))
  expect_equal(attr(x, "summary")$PassCount, sum(x$Estimate <= cut))
  expect_true(all(x$DecisionRule == "EAP <= logit cut"))
  y <- decide(f, c(a = -1, b = 1))
  expect_equal(y$ProbBelow_a, pnorm((-1 - y$Estimate) / y$SD))
  expect_equal(y$ProbBelow_b, pnorm((1 - y$Estimate) / y$SD))
  expect_equal(y$Decision_b == "Pass", y$Estimate <= 1)
  expect_false(any(grepl("ProbAbove", names(y))))
  expect_error(classification_table(f, cut_scores = list(logit = 0)), "higher-is-passing")
  new <- d[d$Person %in% c("P001", "P002"), ]
  for (i in c("fit", "testlet")) {
    b <- mfrm_calibration_bundle(w[[i]], "same")
    b2 <- mfrm_calibration_bundle(low[[i]], "same")
    expect_equal(b$format_version, 4L)
    expect_false(identical(b$sha256, b2$sha256))
    expect_error(score_mfrm_bundle(b, new, cut_scores = list(logit = 0)), "none")
    plain <- predict(b, new)
    expect_identical(attr(plain, "direction"), w$fit$direction)
    expect_equal(attr(plain, "rating_endpoints"), c(1, 4))
    plain_report <- render_mfrm_report(score_mfrm_bundle(b, new))
    expect_match(plain_report, "No pass/fail rule")
    batch <- score_mfrm_bundle(unserialize(serialize(b2, NULL)), new,
      leave_one_out = "Rater", cut_scores = list(logit = plain$Estimate[1]))
    expect_equal(batch$scores$Category[1], 1)
    expect_equal(batch$scores$Estimate, plain$Estimate)
    report <- render_mfrm_report(batch)
    expect_match(report, "4 = Strong accent")
    expect_match(report, "equality enters the lower category")
    b$direction$low_label <- "Changed"
    expect_error(predict(b, new), "SHA-256")
  }
})
