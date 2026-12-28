test_that("testlet fair scores and predictive likelihoods retain the scoring roster", {
  d <- load_mfrmr_data("example_core")
  d$W <- 1
  x <- subset(d, Person %in% c("P001", "P002", "P003"))
  x$Person <- paste0("N", x$Person)
  x$Score[x$Person == "NP002"] <- NA
  plan <- unique(d[c("Rater", "Criterion")])[1:3, ]
  for (variance in c(0, .2)) {
    fit <- fit_mfrm_testlet(d, testlet = "Rater", facets = c("Rater", "Criterion"),
                            fixed_testlet_variance = variance, weight = "W")
    fit <- unserialize(serialize(fit, NULL))
    person <- predict(fit, x, type = "person")
    fair <- predict(fit, x, type = "fair_score", reference_plan = plan)
    logp <- predict(fit, x, type = "log_predictive")
    expect_identical(fair$Person, unique(x$Person))
    expect_identical(logp$Person, person$Person)
    expect_identical(fair$Status, person$Status)
    expect_identical(logp$Status, person$Status)
    expect_identical(fair$ObsCount, person$ObsCount)
    held <- fair$Person == "NP002"
    expect_identical(fair$Status[held], "no_usable_ratings")
    expect_true(all(is.na(fair[held, c("Estimate", "PlugIn", "Lower", "Upper")])))
    expect_true(is.na(logp$LogPredictive[held]))
    scored <- predict(fit, x[x$Person != "NP002", ], type = "fair_score", reference_plan = plan)
    expect_equal(fair[!held, ], scored, ignore_attr = TRUE)

    # Retain known and new people even if no one has usable evidence.
    z <- rbind(transform(x[1, ], Person = "P003", W = 0),
               transform(x[1, ], Person = "new", Criterion = NA),
               transform(x[1, ], Person = NA_character_))
    empty <- predict(fit, z, type = "fair_score")
    lp <- predict(fit, z, type = "log_predictive")
    expect_identical(empty$Person, c("P003", "new"))
    expect_identical(lp$Person, empty$Person)
    expect_identical(lp$InCalibration, c(TRUE, FALSE))
    expect_true(all(empty$ObsCount == 0 & is.na(empty$Estimate) & is.na(empty$Lower) & is.na(empty$Upper)))
    expect_true(all(lp$Status == "no_usable_ratings" & is.na(lp$LogPredictive)))
    expect_identical(empty$Status, lp$Status)
    batch <- score_mfrm_bundle(mfrm_calibration_bundle(fit, "testlet"), x)$scores
    expect_identical(batch$Status[match(fair$Person, batch$Person)], fair$Status)
  }
})

test_that("testlet reference weights are exact, checked and applied to each endpoint", {
  d <- load_mfrmr_data("example_core")
  fit <- fit_mfrm_testlet(d, testlet = "Rater", facets = c("Rater", "Criterion"),
                          fixed_testlet_variance = .2)
  plan <- data.frame(Rater = c("R02", "R04"), Criterion = c("Content", "Language"))
  fair <- function(plan) predict(fit, type = "fair_score", reference_plan = plan)
  typo <- transform(plan, Weights = c(1, 99))
  expect_error(fair(typo), "reference_plan")
  expect_error(predict(fit, type = "person", reference_plan = typo), "reference_plan")
  expect_error(predict(fit, transform(d[1, ], Score = NA), reference_plan = typo), "reference_plan")
  expect_error(fair(transform(plan, NormalizedWeight = c(.01, .99))), "reference_plan")
  expect_error(fair(rbind(plan, plan[1, ])), "duplicate")
  expect_error(fair(transform(plan, Weight = c(1, Inf))), "Weight")
  expect_error(fair(transform(plan, Weight = c(1e-300, 1e300))), "Weight")
  expect_equal(fair(plan), fair(transform(plan, Weight = 1)))
  a <- fair(plan[1, ])
  b <- fair(plan[2, ])
  weighted <- fair(transform(plan, Weight = c(1, 99)))
  for (nm in c("Estimate", "PlugIn", "Lower", "Upper"))
    expect_equal(weighted[[nm]], .01 * a[[nm]] + .99 * b[[nm]], tolerance = 1e-10)
  expect_gt(max(abs(weighted$Lower - fair(plan)$Lower)), .3)
  for (kind in c("person", "decision", "log_predictive"))
    expect_error(predict(fit, d[1, ], type = kind, reference_plan = plan), "fair_score")
  fit$person[c("FairM", "FairLower", "FairUpper")] <- NULL
  expect_error(predict(fit, type = "person", reference_plan = plan), "fair_score")
})
