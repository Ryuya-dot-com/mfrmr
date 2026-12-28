test_that("an optional reference weight never matches a facet name by prefix", {
  d <- load_mfrmr_data("example_core")
  d$WeightClass <- as.integer(factor(d$Criterion))
  fs <- c("Rater", "WeightClass")
  f <- fit_mfrm(d, "Person", fs, "Score", model = "PCM", step_facet = "WeightClass")
  plan <- unique(d[fs])
  a <- fair_average_table(f, reference_plan = plan, fair_se = TRUE)
  b <- fair_average_table(f, reference_plan = transform(plan, Weight = 1), fair_se = TRUE)
  expect_equal(a$reference_plan$NormalizedWeight, rep(1 / nrow(plan), nrow(plan)))
  expect_identical(a$reference_scores, b$reference_scores)
  expect_equal(confint(a), b$reference_scores)
  expect_error(confint(fair_average_table(f)), "reference_plan")
  w <- fair_average_table(f, reference_plan = transform(plan, Weight = WeightClass))
  expect_equal(w$reference_plan$NormalizedWeight, plan$WeightClass / sum(plan$WeightClass))
  expect_gt(max(abs(a$reference_scores$Estimate - w$reference_scores$Estimate)), 1e-5)
})

test_that("a failed calibration cannot leak Fair scores through fitted-person prediction", {
  d <- load_mfrmr_data("example_core")
  f <- suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", control = list(maxit = 1L)))
  expect_false(f$converged)
  expect_true(all(is.na(format_mfrm_table(f, "fit", engine = "data.frame")$FairM)))
  expect_warning(y <- predict(f, type = "fair"), "Calibration failed")
  expect_identical(names(y), as.character(f$person$Person))
  expect_true(all(is.na(y)))
  expect_true(all(is.na(tidy(f, "persons")$fair_m)))
  expect_true(all(is.na(tidy(f, "facets")$fair_m)))
  expect_true(all(is.na(as.data.frame(f, component = "person")$FairM)))
})

test_that("an extreme rater cannot set the origin of the reported Fair(Z)", {
  d <- load_mfrmr_data("example_core")
  d$Score[d$Rater == "R01"] <- 1L
  fit <- suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score"))
  expect_true(fit$converged)
  expect_true(all(is.na(coef(fit, "facets")[paste0("Rater:R0", 1:4)])))
  a <- suppressWarnings(fair_average_table(fit))$raw_by_facet
  expect_true(all(is.na(a$Rater[c("Measure", "SE", "FairZ")])))
  expect_true(is.na(a$Rater$FairM[a$Rater$Level == "R01"]))
  expect_true(is.finite(a$Rater$FairM[a$Rater$Level == "R02"]))
  expect_equal(a$Rater$ObsCount[a$Rater$Level == "R01"], 192)
  expect_equal(a$Person$ObsAvg[1], mean(d$Score[d$Person == "P001"]))
  expect_equal(a$Person$DiagnosticObsAvg[1], mean(d$Score[d$Person == "P001" & d$Rater != "R01"]))
  expect_equal(a$Person$DiagnosticWeight[1], 12)
})

test_that("Fair tables separate original rubric observations from diagnostic weights", {
  d <- load_mfrmr_data("example_core")
  d$Score[d$Person == "P001"] <- 1L
  d$Score <- c(0, .25, 1, 3)[d$Score]
  d$W <- ifelse(d$Rater == "R01", 2, 1)
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", weight = "W", method = "JML",
                rating_levels = c(0, .25, 1, 3))
  tab <- fair_average_table(f)$raw_by_facet
  p <- tab$Person[1, ]
  expect_equal(c(p$RatingRows, p$ObsCount, p$ObsAvg, p$DiagnosticWeight), c(16, 20, 0, 0))
  expect_true(is.na(p$Measure) && is.na(p$DiagnosticObsAvg))
  expect_match(p$InferenceReason, "extreme_person_score")
  expect_equal(p$InferenceStatus, "review_required")
  expect_equal(tab$Rater$ObsAvg[1], mean(d$Score[d$Rater == "R01"]))
  expect_equal(tab$Rater$DiagnosticObsAvg[1], mean(d$Score[d$Rater == "R01" & d$Person != "P001"]))
})

test_that("JML reports and individual cards show the retained and diagnostic means", {
  d <- load_mfrmr_data("example_core")
  d$Score[d$Person == "P001"] <- 1L
  w <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score")
  w <- step_mfrm_diagnose(step_mfrm_measure(w, method = "JML"))
  z <- format_mfrm_table(w, "fit", engine = "data.frame", digits = 8)
  row <- z[z$Facet == "Rater" & z$Level == "R01", ]
  expect_equal(c(row$RatingRows, row$DiagnosticWeight), c(192, 188))
  expect_equal(row$ObsAvg, mean(d$Score[d$Rater == "R01"]), tolerance = 1e-8)
  expect_equal(row$DiagnosticObsAvg, mean(d$Score[d$Rater == "R01" & d$Person != "P001"]), tolerance = 1e-8)
  md <- render_mfrm_report(w, include_plots = FALSE)
  card <- render_mfrm_report(w, rater = "R01")
  for (text in list(md, card)) {
    expect_match(text, "Observed averages use all retained ratings", fixed = TRUE)
    expect_match(text, "2.557", fixed = TRUE)
    expect_match(text, "2.590", fixed = TRUE)
  }
})
