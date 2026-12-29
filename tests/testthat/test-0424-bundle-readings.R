test_that("incoming copies withhold only affected WLE scores and decisions", {
  d <- transform(load_mfrmr_data("example_core"), W = 1, Score = Score / 2)
  x <- subset(d, Person %in% c("P001", "P002"))
  f <- fit_mfrm(subset(d, !Person %in% x$Person), "Person", c("Rater", "Criterion"),
                "Score", weight = "W", rating_levels = seq(.5, 2, .5))
  b <- mfrm_calibration_bundle(f, "repeated")
  base <- score_mfrm_bundle(b, x, cut_scores = list(logit = 0))
  # A copied panel, and the same panel copied only for one assessor.
  expect_warning(doubled <- predict(b, rbind(x, x)), "Repeated rating cells")
  expect_true(all(is.na(doubled$Estimate) & is.na(doubled$SE)))
  copy <- subset(x, Person == "P001" & Rater == "R01")
  ignored <- subset(x, Person == "P002")[1, ]
  y <- rbind(x, transform(copy, Person = " P001 "), transform(ignored, Score = NA),
             transform(ignored, W = 0))
  expect_warning(batch <- score_mfrm_bundle(b, y, "Rater", list(logit = 0)), "Repeated rating cells")
  expect_warning(direct <- predict(f, y, type = "wle"), "Repeated rating cells")
  expect_identical(direct, batch$scores[names(direct)])
  expect_identical(batch$scores[2, ], base$scores[2, ])
  expect_identical(batch$scores$Status[1], "repeated_rating_cells_require_review")
  expect_true(all(is.na(batch$scores[1, c("Estimate", "SE", "Category")])))
  expect_equal(sum(batch$row_events$Reason == "repeated_cell"), nrow(copy))
  z <- subset(batch$influence, Person == "P001")
  expect_true(all(!z$Comparable & is.na(z$DecisionChanged) & is.na(z$Change)))
  expect_identical(is.finite(z$Estimate), z$Level == "R01")
  expect_match(render_mfrm_report(batch), "withheld pending review")
  legacy <- base
  legacy$row_events <- batch$row_events
  expect_error(render_mfrm_report(legacy), "Rescore")
})

test_that("the review uses cell identity even with unlike ratings and aliased columns", {
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm(transform(d, ID = Person, Y = Score), "ID", c("Rater", "Criterion"), "Y")
  x <- subset(d, Person == "P001")
  y <- rbind(x, transform(x[1, ], Person = " P001 ", Score = 5 - Score))
  expect_warning(s <- predict(f, y, type = "wle"), "Repeated rating cells")
  expect_identical(s$Status, "repeated_rating_cells_require_review")
  expect_true(is.na(s$Estimate) && is.na(s$SE))
})

test_that("testlet EAP, decision, fair and predictive scores share the incoming review", {
  d <- load_mfrmr_data("example_core")
  x <- subset(d, Person %in% c("P001", "P002"))
  f <- fit_mfrm_testlet(subset(d, !Person %in% x$Person), testlet = "Rater",
                        facets = c("Rater", "Criterion"), fixed_testlet_variance = 0)
  b <- mfrm_calibration_bundle(f, "testlet")
  y <- rbind(x, subset(x, Person == "P001")[1, ])
  expect_warning(batch <- score_mfrm_bundle(b, y, "Rater", list(logit = 0)), "Repeated rating cells")
  expect_identical(batch$scores$Status, c("repeated_rating_cells_require_review", "converged"))
  expect_true(is.na(batch$scores$Category[1]))
  expect_identical(predict(b, x)$Estimate[2], batch$scores$Estimate[2])
  expect_false(any(subset(batch$influence, Person == "P001")$Comparable))
  for (type in c("person", "decision", "fair_score", "log_predictive")) {
    cuts <- if (type == "decision") list(logit = 0)
    expect_warning(out <- predict(f, y, type = type, cut_scores = cuts), "Repeated rating cells")
    fields <- setdiff(names(out), c("Person", "ObsCount", "Status", "InCalibration"))
    # The decision rule describes the plan even when a person cannot be scored.
    if (type == "decision") {
      policy <- c("CutLogit", "DecisionRule", "ProbabilityBasis", "CertaintyLevel",
                  "ClearPassMin", "ClearFailMax")
      expect_true(all(vapply(out[policy], function(v) !is.na(v[1]) && identical(v[1], v[2]), logical(1))))
      expect_true(all(c("Estimate", "SD", "PassProb", "Category", "Decision", "Certainty") %in% fields))
      fields <- setdiff(fields, policy)
    }
    expect_true(all(is.na(out[out$Person == "P001", fields])))
    ref <- predict(f, x, type = type, cut_scores = cuts)
    expect_equal(out[out$Person == "P002", fields], ref[ref$Person == "P002", fields])
  }
  independent <- fit_mfrm_testlet(subset(d, !Person %in% x$Person), testlet = "Rater",
                                  facets = c("Rater", "Criterion"), fixed_testlet_variance = 0,
                                  repeated_ratings = "independent")
  accepted <- score_mfrm_bundle(mfrm_calibration_bundle(independent, "testlet"), y)
  expect_identical(accepted$row_events$Reason, "independent_repeat")
  expect_true(all(is.finite(accepted$scores$Estimate)))
  expect_match(render_mfrm_report(accepted), "independent occasions")
})

test_that("a calibration under repeat review cannot silently certify a clean new cohort", {
  d <- load_mfrmr_data("example_core")
  x <- subset(d, Person %in% c("P001", "P002"))
  train <- subset(d, !Person %in% x$Person)
  expect_warning(f <- fit_mfrm(rbind(train, train[1, ]), "Person", c("Rater", "Criterion"), "Score"),
                 "Repeated person-facet")
  b <- mfrm_calibration_bundle(f, "review")
  out <- predict(b, x)
  expect_identical(out, predict(f, x, type = "wle"))
  expect_true(all(is.na(out$Estimate) & is.na(out$SE)))
  expect_true(all(out$Status == "calibration_not_ready/repeated_rating_cells_require_review"))
  expect_match(render_mfrm_report(score_mfrm_bundle(b, x)), "calibration_not_ready", fixed = TRUE)
})
