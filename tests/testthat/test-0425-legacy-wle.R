test_that("a missing WLE status cannot restore uncertainty after a weight review", {
  d <- load_mfrmr_data("example_core")
  d$w <- rep(c(1, 2), length.out = nrow(d))
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", weight = "w")
  f$person$WLEStatus <- NULL
  old <- unserialize(serialize(f, NULL))
  stored <- predict(old, type = "wle")
  expect_true(all(is.finite(stored$Estimate) & is.na(stored$SE)))
  expect_identical(stored$Estimate, old$person$WLE)
  expect_identical(stored$Status, predict(old, d, type = "wle")$Status)
  expect_true(all(stored$Status == "point_only/nonunit_observation_weights_inference_unvalidated"))
})

test_that("recorded WLEs without convergence flags differ from uncomputed scores", {
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score")
  f$person$WLEStatus[1:2] <- NA_character_
  f$person[2, c("WLE", "WLE_SE")] <- NA_real_
  p <- predict(f, type = "wle")
  expect_identical(p$Status[1:3], c("convergence_not_recorded", "not_computed", "converged"))
  expect_identical(p$Estimate, f$person$WLE)
  expect_identical(p$SE, f$person$WLE_SE)
})
