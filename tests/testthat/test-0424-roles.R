test_that("agreement follows the scorer across fitted and saved objects", {
  d <- load_mfrmr_data("example_core")
  names(d)[names(d) == "Rater"] <- "Judge"
  w <- mfrm_analysis(d, "Person", c("Criterion", "Judge"), "Score", rater_facet = "Judge")
  a <- interrater_agreement(w$fit)
  expect_identical(a$settings$rater, "Judge")
  expect_equal(a$summary, w$diagnostics$report_statistics$agreement$summary)
  expect_equal(a$summary, interrater_agreement(w$fit, rater = "Judge")$summary)
  expect_output(print(a), "Rater column: Judge")
  names(d)[names(d) == "Judge"] <- "Staff"
  fs <- c("Criterion", "Staff")
  f <- fit_mfrm(d, "Person", fs, "Score")
  expect_error(interrater_agreement(f), class = "mfrm_ambiguous_rater")
  w <- mfrm_analysis(d, "Person", fs, "Score", rater_facet = "Staff")
  g <- unserialize(serialize(w$fit, NULL))
  expect_identical(interrater_agreement(g)$settings$rater, "Staff")
  expect_identical(interrater_agreement(update(g))$settings$rater, "Staff")
  expect_equal(interrater_agreement(g)$summary, a$summary)
  expect_identical(mfrm_workflow(d, "Person", fs, "Score", fit = g)$spec$rater_facet, "Staff")
  expect_error(describe_mfrm_data(d, "Person", fs, "Score", include_agreement = TRUE,
                                  rater_facet = fs), "single rater_facet")
})

test_that("failed calibrations retain observations but withhold adjusted scores in every table", {
  d <- load_mfrmr_data("example_core")
  f <- suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                                 control = list(maxit = 1L)))
  expect_false(f$converged)
  expect_warning(a <- fair_average_table(f), "Calibration failed")
  for (s in c(list(a$stacked), a$raw_by_facet)) {
    expect_true(all(is.na(s[c("ExpAvg", "FairM", "FairZ", "Measure", "SE")])))
    expect_true(all(is.finite(s$ObsAvg)))
    expect_true(all(grepl("optimizer_not_converged", s$InferenceReason)))
  }
  expect_output(print(a), "Calibration requires review")
  expect_true(all(is.na(format_mfrm_table(a, engine = "data.frame")$FairM)))
  b <- fair_average_table(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score"))
  expect_true(all(is.finite(b$stacked$FairM)))
  b$readiness <- NULL
  b$stacked$InferenceReason <- NULL
  expect_output(print(b), "Regenerate")
  expect_true(all(grepl("Regenerate", format_mfrm_table(b, engine = "data.frame")$InferenceReason)))
})
