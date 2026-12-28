test_that("EAP comparisons require verified posterior scores on both sides", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  b <- fit_mfrm_testlet(d, "Person", "Rater", fs, "Score",
                        fixed_testlet_variance = 0, quad_points = 51L)
  b$person <- b$person[rev(seq_len(nrow(b$person))), ]
  fit <- function(rule, primary = "EAP")
    fit_mfrm(d, "Person", fs, "Score", method = "MML", person_score = primary,
             control = list(mml_integration = rule, quad_points = 5L))
  compare <- function(a, b) compare_mfrm(a, b, cut_scores = list(logit = 0))
  coarse <- fit("fixed")
  wle <- fit("fixed", "WLE")
  adaptive <- fit("adaptive")
  old <- adaptive
  old$person_quadrature_check <- NULL
  for (f in list(coarse, wle, old, adaptive)) {
    eap <- predict(f, type = "eap")
    for (cmp in list(compare(f, b), compare(b, f))) {
      p <- cmp$persons
      use <- is.finite(eap$SE[match(p$Person, eap$Person)])
      expect_identical(p$Comparable, use)
      expect_identical(p$InferenceReason == "person_quadrature_not_verified", !use)
      expect_true(all(is.finite(p$FirstEAP) & is.finite(p$SecondEAP)))
      expect_identical(is.finite(p$Change), use)
      expect_identical(!is.na(p$DecisionChanged), use)
      expect_equal(cmp$classification$Comparable, sum(use))
      expect_equal(cmp$score_summary$Changed, if (any(use)) 0L else NA_integer_)
      expect_true(all(is.finite(cmp$table$DeltaAIC)) && all(is.finite(cmp$facets$Change)))
    }
  }
  expect_equal(compare(coarse, b)$score_summary$Comparable, 0)
  expect_equal(compare(adaptive, b)$score_summary$Comparable, 41)
  expect_true(all(is.finite(confint(wle, "person"))))
  wf <- mfrm_workflow(d, "Person", fs, "Score", fit = wle)
  wf$testlet <- b
  wf <- step_mfrm_diagnose(wf, cut_scores = list(fair = 2.5))
  expect_equal(wf$diagnostics$decisions$DecisionEligible, 48)
  expect_null(wf$testlet_comparison$classification)
  expect_equal(summary(unserialize(serialize(wf, NULL)))$testlet_comparison$score_summary$Comparable, 0)

  good <- fit_mfrm(d, "Person", fs, "Score", method = "MML")
  pair <- unserialize(serialize(compare(good, b), NULL))
  saved <- summary(pair)
  expect_equal(saved$classification$Comparable, 48)
  saved$comparison_basis$eap_precision_checked <- pair$comparison_basis$eap_precision_checked <- NULL
  expect_output(print(saved), "lacks EAP precision checks")
  reviewed <- summary(pair)
  expect_null(reviewed$score_summary)
  expect_null(reviewed$classification)
  expect_identical(reviewed$table, saved$table)
  expect_identical(reviewed$variance_intervals, saved$variance_intervals)
  b$person$SD[1:2] <- c(NA, 0)
  for (cmp in list(compare(good, b), compare(b, good))) {
    fail <- cmp$persons$Person %in% b$person$Person[1:2]
    expect_identical(cmp$persons$InferenceReason == "eap_precision_unavailable", fail)
    expect_equal(cmp$classification$Comparable, 46)
  }
})

test_that("conditional log predictions distinguish overlapping cells and new observations", {
  d <- transform(load_mfrmr_data("example_core"), Task = Rater, W = 1)
  i <- which(d$Person == "P001")
  train <- d
  train$W[i[2]] <- 0
  fit <- function(policy)
    fit_mfrm_testlet(train, "Person", "Task", c("Rater", "Criterion"), "Score",
                     fixed_testlet_variance = .2, weight = "W", repeated_ratings = policy)
  logp <- function(f, x) predict(f, x, type = "log_predictive")
  f <- fit("review")
  independent <- fit("independent")
  replay <- d[i[1], ]
  held <- d[i[2], ]
  changed <- transform(replay, Person = " P001 ", Score = 5 - Score)
  expect_message(all_rows <- logp(f, train), "overlap calibration")
  expect_true(all(all_rows$CalibrationOverlap))
  expect_true(all(all_rows$Status == "calibration_overlap_requires_review"))
  expect_message(z <- logp(f, rbind(changed, held, transform(replay, Person = "new"),
                                     transform(replay, Person = "P002", Score = NA),
                                     transform(replay, Person = "P003", Task = "next"))),
                 "overlap calibration for 1")
  expect_identical(z$InCalibration, c(TRUE, FALSE, TRUE, TRUE))
  expect_identical(z$CalibrationOverlap, c(TRUE, FALSE, NA, FALSE))
  expect_identical(z$Status, c("calibration_overlap_requires_review", "converged",
                               "no_usable_ratings", "converged"))
  expect_true(is.finite(z$LogPredictive[1]))
  expect_message(a <- logp(f, replay), "overlap calibration")
  expect_silent(b <- logp(independent, replay))
  expect_true(b$CalibrationOverlap)
  expect_identical(b$Status, "converged")
  expect_equal(a$LogPredictive, b$LogPredictive)
  expect_silent(out <- logp(f, held))
  expect_true(out$InCalibration && !out$CalibrationOverlap && is.finite(out$LogPredictive))
  expect_warning(twice <- logp(f, rbind(held, held)), "Repeated rating cells")
  expect_true(is.na(twice$LogPredictive))
  expect_true(is.finite(logp(independent, rbind(held, held))$LogPredictive))
})
