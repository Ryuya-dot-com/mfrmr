test_that("saved diagnostics and reports recheck precision even if calibration is ready", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  f <- fit_mfrm(d, "Person", fs, "Score", control = list(mml_integration = "fixed", quad_points = 5L))
  f$person_quadrature_check <- f$person_intervals <- NULL
  expect_true(f$readiness$ready)
  dg <- diagnose_mfrm(f, fit_method = "plugin", mnsq_range = c(.95, 1.05))
  old <- dg
  old$person_intervals <- NULL
  people <- old$measures$Facet == "Person"
  old$measures[people, c("ModelSE", "RealSE", "FairM")] <- .8
  old$reliability <- diagnose_mfrm(make_core_mml())$reliability
  expect_true(is.finite(old$reliability$ModelReliability[1]))
  saved <- summary(old, include_person = TRUE)
  expect_identical(saved$person_intervals$status, "withheld")
  expect_true("person_quadrature_not_verified" %in% saved$person_intervals$reason_codes)
  expect_identical(saved$flagged_elements, summary(dg, include_person = TRUE)$flagged_elements)
  expect_identical(saved$reliability, dg$reliability)
  expect_equal(saved$reliability$NModel[1], 0)
  for (component in c("reliability", "measures"))
    expect_identical(format_mfrm_table(old, component, engine = "data.frame"),
                     format_mfrm_table(dg, component, engine = "data.frame"))
  old$measures$Level[1] <- old$measures$Level[2]
  expect_error(summary(old), "person IDs")
  w <- mfrm_workflow(d, "Person", fs, "Score", fit = f) |> step_mfrm_diagnose()
  w$diagnostics$report_statistics$reliability <- old$reliability
  name <- "Separation, strata, and fixed-effect homogeneity"
  tab <- summary(w)$report_tables[[name]]
  expect_equal(tab$NModel[1], 0)
  expect_true(all(is.na(tab[1, c("ModelReliability", "HomogeneityChiSq", "pValue")])))
  expect_true(all(is.finite(tab$ModelReliability[-1])))
  expect_match(render_mfrm_report(w, include_rater_cards = FALSE), "| Person | 48 | 48 | 0 | 0 |",
               fixed = TRUE)
})

test_that("saved Fair Average tables preserve verified rows, level and transformed units", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  plan <- unique(d[fs])
  plan$Weight <- seq_len(nrow(plan))
  f <- fit_mfrm(d, "Person", fs, "Score", control = list(mml_integration = "adaptive", quad_points = 5L))
  pending <- f$person_quadrature_check$blocked
  expect_true(any(pending) && any(!pending))
  current <- fair_average_table(f, reference_plan = plan, fair_se = TRUE, level = .9,
                                umean = 50, uscale = 10)
  old <- current
  old$readiness <- old$reference_scores$InferenceReason <- NULL
  old$reference_scores[pending, c("Lower", "Upper", "Estimate")] <- 3
  old$stacked[which(pending), c("SE", "FairM")] <- 1
  expect_identical(confint(old, level = .9), current$reference_scores)
  expect_identical(format_mfrm_table(old, engine = "data.frame"),
                   format_mfrm_table(current, engine = "data.frame"))
  expect_output(shown <- print(old, n = 48), "person_quadrature_not_verified")
  expect_identical(shown$stacked, current$stacked)
  expect_identical(shown$raw_by_facet, current$raw_by_facet)
  expect_true(all(shown$reference_scores$Level == .9))
  old$reference_plan$Weight[1] <- 50
  expect_error(format_mfrm_table(old), "reference plan changed")
  old$reference_fit <- NULL
  expect_error(print(old), "original fit")
  detached <- fair_average_table(f)
  expect_identical(format_mfrm_table(detached, engine = "data.frame")$Level, detached$stacked$Level)
  detached$readiness <- NULL
  withheld <- format_mfrm_table(detached, engine = "data.frame")
  expect_true(all(is.na(withheld[c("ExpAvg", "Measure", "SE", "FairM", "FairZ")])))
  expect_true(all(is.finite(withheld$ObsAvg)))
  expect_true(all(grepl("Regenerate", withheld$InferenceReason)))
})
