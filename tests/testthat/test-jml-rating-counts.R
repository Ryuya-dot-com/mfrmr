test_that("calibration counts retain low-variance rows in a boundary PCM", {
  d <- load_mfrmr_data("example_core")
  d$Score[d$Criterion == d$Criterion[1L]] <- max(d$Score)
  fit <- suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
    method = "JML", model = "PCM", step_facet = "Criterion",
    control = list(maxit = 2000L, reltol = 1e-12)))
  counts <- fit$summary
  expect_true(all(fit$person$ExtremeFlag == 0L))
  expect_false(fit$readiness$ready)
  expect_identical(counts$N, nrow(d))
  expect_identical(counts$CalibrationRows, nrow(d))
  expect_lt(counts$FitDiagnosticRows, counts$CalibrationRows)
  expect_equal(counts$FitDiagnosticRows, sum(fit$person$ObsCount))

  # Before row counts were recorded, an ordinary unit-weight fit retained
  # enough information to recover them without recalibration.
  fit$summary$CalibrationRows <- fit$summary$FitDiagnosticRows <- NULL
  fields <- c("N", "CalibrationRows", "FitDiagnosticRows")
  expect_identical(summary(fit)$overview[fields], counts[fields])
})

test_that("fixed scripts with negligible conditional variance still enter local screens", {
  d <- load_mfrmr_data("example_bias")
  d$Score[d$Person == d$Person[1]] <- max(d$Score)
  facets <- c("Rater", "Criterion")
  f <- suppressWarnings(fit_mfrm(d, "Person", facets, "Score", method = "JML",
    bias_facets = facets, anchors = data.frame(Facet = "Person", Level = d$Person[1], Anchor = 40)))
  expect_equal(f$person$ObsCount[f$person$Person == d$Person[1]], 0)
  b <- estimate_bias(f)
  expect_equal(sum(b$table$ActiveRows), nrow(d))
  expect_equal(b$table$ActiveRows, f$local_bias$ActiveRows)
  expect_equal(b$table$ObsScore, f$local_bias$ObsScore)
})

test_that("JML counts rows independently of weight, score reporting and fixed ability", {
  d <- load_mfrmr_data("example_core")
  id <- unique(d$Person)[1:2]
  d$Score[d$Person == id[1]] <- min(d$Score)
  d$Score[d$Person == id[2]] <- max(d$Score)
  d$weight <- ifelse(d$Rater == d$Rater[1], 1.5, 1)
  data <- rbind(d, transform(d[1, ], Score = NA), transform(d[1, ], weight = 0))
  for (n in 0:2) {
    fixed <- id[seq_len(n)]
    anchors <- if (n) data.frame(Facet = "Person", Level = fixed, Anchor = seq_len(n) - 1)
    fit <- suppressWarnings(fit_mfrm(data, "Person", c("Rater", "Criterion"), "Score",
      method = "JML", weight = "weight", anchors = anchors, xtreme = if (n == 0) 0.3 else 0))
    expected <- sum(!d$Person %in% setdiff(id, fixed))
    expect_identical(nobs(fit), nrow(d))
    expect_identical(fit$summary$CalibrationRows, expected)
    expect_identical(fit$summary$FitDiagnosticRows, expected)
    expect_gt(sum(fit$person$ObsCount), expected)
  }
  fit$summary$CalibrationRows <- fit$summary$FitDiagnosticRows <- NULL
  old <- summary(fit)$overview
  expect_identical(old$CalibrationRows, nrow(d))
  expect_identical(old$FitDiagnosticRows, NA_integer_)
})
