test_that("unidentified GMFRM reference withholds adjusted scores even on estimable tasks", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  d$Score[d$Rater == "R01" & d$Score == 4] <- 3L
  calibrate <- function(steps) suppressWarnings(fit_mfrm(d, "Person", fs, "Score",
    method = "MML", model = "GMFRM", slope_facet = "Rater", step_facet = steps,
    rating_min = 1, rating_max = 4,
    control = list(mml_integration = "fixed", quad_points = 121L)))
  f <- calibrate("Rater")
  expect_true(f$converged)
  expect_true("unobserved_step_category" %in% f$readiness$reason_codes)
  withheld <- function(z) all(c("FairM", "FairZ") %in% names(z)) &&
    all(is.na(z$FairM)) && all(is.na(z$FairZ))
  expect_true(withheld(f$facets))
  expect_true(withheld(f$person))
  old <- f
  old$facets$FairM <- old$facets$FairZ <- 99
  old$person$FairM <- old$person$FairZ <- 99
  old <- unserialize(serialize(old, NULL))
  expect_true(withheld(summary(old)$facets))
  expect_true(withheld(as.data.frame(old, component = "facets")))
  expect_true(withheld(as.data.frame(old, component = "person")))
  expect_warning(y <- predict(old, type = "fair"), "Fair averages withheld")
  expect_true(all(is.na(y)))
  t <- fair_average_table(old, facets = fs)
  expect_true(withheld(t$stacked))
  expect_true(all(vapply(t$raw_by_facet, withheld, logical(1))))
  task <- t$raw_by_facet$Criterion
  expect_true(all(is.finite(task$Measure)))
  expect_equal(task$Measure, f$facets$Estimate[f$facets$Facet == "Criterion"])
  expect_equal(sum(task$RatingRows), nrow(d))
  expect_equal(weighted.mean(task$ObsAvg, task$ObsCount), mean(d$Score))
  expect_true(all(grepl("unobserved_step_category", t$stacked$InferenceReason)))
  t$stacked$FairM <- t$raw_by_facet$Rater$FairZ <- 99
  expect_true(withheld(.mfrm_refresh_fair_table(t)$stacked))
  t$model <- NULL
  expect_true(withheld(.mfrm_refresh_fair_table(t)$raw_by_facet$Rater))
  z <- diagnose_mfrm(old, include_person_fit = FALSE)
  expect_true(all(is.na(z$measures$FairM)))
  z$measures$FairM <- 99
  expect_true(all(is.na(.mfrm_refresh_diagnostic_measures(z)$measures$FairM)))
  a <- export_facets_tables(old, format = "list")[["Table 7 - Measures"]]
  expect_true(all(is.na(a[c("Fair(M) Average", "Fair(Z) Average")])))

  # The same ratings with fully supported task steps retain adjusted values.
  ok <- calibrate("Criterion")
  expect_true(ok$readiness$ready)
  expect_true(all(is.finite(ok$facets$FairM)) && all(is.finite(ok$facets$FairZ)))
  expect_equal(unname(predict(ok, type = "fair")), ok$person$FairM)
  expect_equal(fair_average_table(ok, facets = fs)$stacked$FairM, ok$facets$FairM)
})
