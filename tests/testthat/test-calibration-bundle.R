test_that("a saved calibration replays fixed scores and identifies both waves", {
  d <- load_mfrmr_data("example_core")
  incoming <- d$Person %in% c("P001", "P002")
  train <- d[!incoming, ]
  wave <- d[incoming, ]
  fit <- fit_mfrm(train, "Person", c("Rater", "Criterion"), "Score")
  b <- mfrm_calibration_bundle(fit, "writing-v1")
  path <- tempfile(fileext = ".rds")
  on.exit(unlink(path), add = TRUE)
  saveRDS(b, path)
  batch <- score_mfrm_bundle(readRDS(path), wave)
  expect_identical(batch$scores, predict(fit, wave, type = "wle"))
  expect_equal(batch$scores$Estimate, c(.6424503, 1.5619559), tolerance = 1e-6)
  expect_equal(batch$scores$SE, c(.3167672, .3797722), tolerance = 1e-6)
  expect_identical(score_mfrm_bundle(b, wave[wave$Person == "P002", ])$scores$Estimate,
                   batch$scores$Estimate[2L])
  expect_identical(batch$manifest[["final_quad_points"]], as.character(fit$control$quad_points))
  expect_identical(batch$manifest[["calibration_mfrmr"]], as.character(getNamespaceVersion("mfrmr")))
  expect_identical(batch$manifest[["calibration_retained_sha256"]],
                   score_mfrm_bundle(b, train)$manifest[["scoring_retained_sha256"]])
  expect_identical(score_mfrm_bundle(b, wave[rev(names(wave))])$manifest, batch$manifest)
  changed <- wave
  changed$Score[1L] <- 1L
  changed <- score_mfrm_bundle(b, changed)
  expect_false(identical(changed$manifest[["scoring_input_sha256"]], batch$manifest[["scoring_input_sha256"]]))
  expect_false(identical(changed$manifest[["scores_sha256"]], batch$manifest[["scores_sha256"]]))
  expect_identical(changed$manifest[["bundle_sha256"]], b$sha256)
  other_train <- train
  other_train$Score[1L] <- if (train$Score[1L] == 1L) 2L else 1L
  other <- fit_mfrm(other_train, "Person", c("Rater", "Criterion"), "Score")$provenance$manifest
  expect_identical(other[["specification_sha256"]], b$manifest[["specification_sha256"]])
  expect_false(identical(other[["calibration_input_sha256"]], b$manifest[["calibration_input_sha256"]]))
  expect_false(identical(other[["parameters_sha256"]], b$manifest[["parameters_sha256"]]))
  expect_identical(batch$manifest, score_mfrm_bundle(b, wave)$manifest)
  for (format in c("markdown", "html")) {
    report <- render_mfrm_report(batch, format)
    expect_match(report, b$sha256, fixed = TRUE)
    expect_match(report, batch$manifest[["scores_sha256"]], fixed = TRUE)
    expect_match(report, "P002")
  }
  wf <- mfrm_workflow(train, "Person", c("Rater", "Criterion"), "Score", fit = fit)
  expect_match(render_mfrm_report(wf), fit$provenance$manifest[["calibration_input_sha256"]], fixed = TRUE)
  edited <- b
  edited$parameters$facets$Estimate[1L] <- 100
  expect_error(score_mfrm_bundle(edited, wave), "SHA-256 mismatch")
  edited <- fit
  edited$facets$Estimate[1L] <- 100
  expect_error(mfrm_calibration_bundle(edited, "edited"), "changed since fitting")
  edited <- batch
  edited$scores$SE[1L] <- 100
  expect_error(render_mfrm_report(edited), "Scores differ")
  expect_error(score_mfrm_bundle(b, transform(wave, Rater = "new")), "Unknown level")
  expect_error(score_mfrm_bundle(b, transform(wave, Score = 5)), "outside the fitted rubric")
  fit$provenance <- NULL
  expect_error(mfrm_calibration_bundle(fit, "old"), "Fit-time provenance")
  expect_equal(predict(fit, wave, type = "wle"), batch$scores)
})

test_that("raw and retained hashes follow calibrated input and exclusion rules", {
  d <- load_mfrmr_data("example_core")
  d$Weight <- 1
  d$Weight[2] <- 0
  d$Score[3] <- 99
  d$Weight[4] <- 2
  calibrate <- function(data, value = 0) {
    fit <- suppressWarnings(fit_mfrm(data, "Person", c("Rater", "Criterion"), "Score",
      method = "JML", weight = "Weight", missing_codes = TRUE,
      anchors = data.frame(Facet = "Rater", Level = "R01", Anchor = value)))
    mfrm_calibration_bundle(fit, paste0("anchor-", value))
  }
  b <- calibrate(d)
  changed <- d
  changed$Score[2] <- 1
  b2 <- calibrate(changed)
  expect_false(identical(b$manifest[["calibration_input_sha256"]], b2$manifest[["calibration_input_sha256"]]))
  expect_identical(b$manifest[["calibration_retained_sha256"]], b2$manifest[["calibration_retained_sha256"]])
  anchored <- calibrate(d, .3)
  expect_false(identical(b$manifest[["specification_sha256"]], anchored$manifest[["specification_sha256"]]))
  wave <- d[1:4, ]
  out <- score_mfrm_bundle(b, wave)
  expect_identical(out$manifest[["scoring_retained_rows"]], "2")
  expect_identical(out$row_events$Reason, c("zero_weight", "missing_code", "nonunit_weight"))
  expect_identical(out$scores$Status[2:3], rep("no_usable_ratings", 2L))
  expect_true(all(is.na(out$scores$Estimate[2:3])))
  effective <- score_mfrm_bundle(b, wave[c(1, 4), ])
  expect_identical(effective$manifest[["scoring_retained_sha256"]], out$manifest[["scoring_retained_sha256"]])
  expect_identical(effective$scores$Estimate, out$scores$Estimate[c(1, 4)])
  expect_error(score_mfrm_bundle(b, subset(wave, select = -Weight)), "Missing scoring column.*Weight")
  expect_error(score_mfrm_bundle(b, transform(wave, Weight = -1)), "Invalid observation weight")
  expect_true(all(is.na(score_mfrm_bundle(b, wave[2:3, ])$scores$SE)))
  expect_identical(nrow(score_mfrm_bundle(b, transform(wave, Person = NA_character_))$scores), 0L)
  expect_identical(out, score_mfrm_bundle(b, wave))
})

test_that("frozen scoring preserves criterion rubrics, discrimination and interactions", {
  d <- load_mfrmr_data("example_core")
  criteria <- sort(unique(as.character(d$Criterion)))
  binary <- d$Criterion == criteria[1]
  d$Score[binary] <- as.integer(d$Score[binary] >= 3L) + 1L
  rubric <- data.frame(Level = criteria, Min = 1L, Max = ifelse(criteria == criteria[1], 2L, 4L))
  for (model in c("PCM", "GPCM")) {
    f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = model,
      step_facet = "Criterion", category_support = rubric, mml_integration = "fixed",
      slope_facet = if (model == "GPCM") "Rater",
      facet_interactions = if (model == "PCM") c("Rater", "Criterion"))
    b <- mfrm_calibration_bundle(f, model)
    wave <- d[d$Person %in% c("P001", "P002"), ]
    wave$Person <- paste0("new-", wave$Person)
    expect_identical(score_mfrm_bundle(b, wave)$scores, predict(f, wave, type = "wle"))
    bad <- wave[rep(which(wave$Criterion == criteria[1])[1L], 2L), ]
    bad$Score <- c(NA, 3)
    expect_error(score_mfrm_bundle(b, bad), "row 2 falls outside")
  }
})
