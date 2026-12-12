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
  expect_identical(predict(readRDS(path), wave), batch$scores)
  expect_identical(predict(b, wave, type = "wle"), batch$scores)
  expect_error(predict(b, wave, type = "eap"), "wle")
  expect_error(predict(b, wave, unexpected = TRUE), "empty")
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
  expect_error(predict(edited, wave), "SHA-256 mismatch")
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
  check <- score_mfrm_bundle(b, wave, "Rater", 0)
  expect_identical(check$influence$Person, out$scores$Person[c(1, 4)])
  expect_equal(check$influence_summary$Unavailable, 2)
  expect_true(all(is.na(check$influence$DecisionChanged)))
})

test_that("frozen scoring preserves criterion rubrics, discrimination, interactions and formula fits", {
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
    check <- score_mfrm_bundle(b, wave, "Criterion", c(-.5, .5))$influence
    direct <- predict(b, wave[wave$Criterion != criteria[1], ])
    expect_equal(check$Estimate[check$Level == criteria[1]], direct$Estimate)
    expect_equal(check$SE[check$Level == criteria[1]], direct$SE)
    bad <- wave[rep(which(wave$Criterion == criteria[1])[1L], 2L), ]
    bad$Score <- c(NA, 3)
    expect_error(score_mfrm_bundle(b, bad), "row 2 falls outside")
  }
  f_form <- fit_mfrm(d, person = "Person", score = "Score", model = "PCM",
    step_facet = "Criterion", category_support = rubric, mml_integration = "fixed",
    formula = ~ Rater + Criterion + Rater:Criterion)
  b_form <- mfrm_calibration_bundle(f_form, "formula-pcm")
  wave <- d[d$Person %in% c("P001", "P002"), ]
  expect_identical(score_mfrm_bundle(b_form, wave)$scores, predict(f_form, wave, type = "wle"))
})

test_that("bundle scoring withholds scores when calibration has structural separation or non-identification", {
  x <- readRDS(test_path("fixtures", "jml-one-shared-essay.rds"))
  d106 <- data.frame(x[1:3], Score = x$r106)
  f106 <- suppressWarnings(fit_mfrm(d106, "Person", c("Rater", "Criterion"), "Score",
    method = "JML", model = "RSM", category_policy = "preserve", rating_min = 1, rating_max = 5))
  b106 <- mfrm_calibration_bundle(f106, "r106-v1")
  expect_identical(b106$manifest[["calibration_readiness"]], "review_required")
  expect_identical(b106$manifest[["calibration_readiness_reasons"]], "structural_likelihood_boundary")
  expect_false(b106$parameters$scale_status$ready)

  incoming <- rbind(
    data.frame(Person = "NewR1", Rater = "R1", Criterion = paste0("C", 1:4), Score = 3L),
    data.frame(Person = "NewR4", Rater = "R4", Criterion = paste0("C", 1:4), Score = 3L)
  )
  scored <- score_mfrm_bundle(b106, incoming)
  expect_true(all(is.na(scored$scores$Estimate)))
  expect_true(all(is.na(scored$scores$SE)))
  expect_identical(scored$scores$Status, rep("no_finite_calibration_mle", 2L))
  expect_identical(scored$scores, predict(f106, incoming, type = "wle"))
  expect_match(render_mfrm_report(scored), "structural_likelihood_boundary", fixed = TRUE)
  blocked <- score_mfrm_bundle(b106, incoming, "Criterion", cut_scores = 0)
  expect_false(any(blocked$influence$Comparable))
  expect_true(all(is.na(blocked$influence$DecisionChanged)))
  expect_true(all(is.na(blocked$scores$Category)))

  # Pure flat non-identification: anchoring R1 identifies Panel A while withholding disconnected Panel B.
  d001 <- data.frame(x[1:3], Score = x$r001)
  d_disc <- subset(d001, !(Person == "P30" & Rater %in% c("R4", "R5", "R6")))
  f_unanc <- suppressWarnings(fit_mfrm(d_disc, "Person", c("Rater", "Criterion"), "Score",
    method = "JML", model = "RSM", category_policy = "preserve", rating_min = 1, rating_max = 5))
  sc_unanc <- score_mfrm_bundle(mfrm_calibration_bundle(f_unanc, "disc-unanc"), incoming)$scores
  expect_true(all(is.na(sc_unanc$Estimate)))
  expect_identical(sc_unanc$Status, rep("unidentified_calibration_scale", 2L))

  f_r1anc <- suppressWarnings(fit_mfrm(d_disc, "Person", c("Rater", "Criterion"), "Score",
    method = "JML", model = "RSM", category_policy = "preserve", rating_min = 1, rating_max = 5,
    anchors = data.frame(Facet = "Rater", Level = "R1", Anchor = 0)))
  sc_r1anc <- score_mfrm_bundle(mfrm_calibration_bundle(f_r1anc, "disc-r1"), incoming)$scores
  expect_true(is.finite(sc_r1anc$Estimate[1L]) && is.finite(sc_r1anc$SE[1L]))
  expect_identical(sc_r1anc$Status[1L], "converged")
  expect_true(is.na(sc_r1anc$Estimate[2L]) && is.na(sc_r1anc$SE[2L]))
  expect_identical(sc_r1anc$Status[2L], "unidentified_calibration_scale")

  # Legacy format_version = 1 bundles without scale_status are rejected rather than scored open.
  b_v1 <- unclass(b106)
  b_v1$sha256 <- NULL
  b_v1$format_version <- 1L
  b_v1$parameters$scale_status <- NULL
  b_v1$manifest[["parameters_sha256"]] <- mfrmr:::.mfrm_sha256(b_v1$parameters)
  b_v1$sha256 <- mfrmr:::.mfrm_sha256(b_v1)
  class(b_v1) <- "mfrm_calibration_bundle"
  expect_error(score_mfrm_bundle(b_v1, incoming), "format_version 1")

  # Fitted WLE via predict(fit, type = "wle") matches newdata = retained_data on separated MML fits.
  d_core <- load_mfrmr_data("example_core")
  d_sep_mml <- d_core
  d_sep_mml$Score[d_sep_mml$Rater == "R01"] <- 4L
  f_sep_mml <- suppressWarnings(fit_mfrm(d_sep_mml, "Person", c("Rater", "Criterion"), "Score",
    method = "MML", control = list(mml_integration = "fixed")))
  w_omit <- predict(f_sep_mml, type = "wle")
  w_ret <- predict(f_sep_mml, newdata = f_sep_mml$encoding$retained_data, type = "wle")
  expect_identical(w_omit, w_ret)
  expect_true(all(is.na(w_omit$Estimate)) && all(is.na(w_omit$SE)))
  expect_match(w_omit$Status[1L], "structural_likelihood_boundary")
})

test_that("deleting a rater changes only exposed scores on the same frozen scale", {
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score")
  b <- mfrm_calibration_bundle(f, "sensitivity")
  wave <- subset(d, Person != "P001" | Rater == "R04")
  wave$Person <- factor(wave$Person, levels = rev(unique(wave$Person)))
  wave$Score[wave$Person == "P002"] <- NA
  plain <- score_mfrm_bundle(b, wave)
  expect_identical(names(plain), c("scores", "manifest", "row_events"))
  expect_identical(score_mfrm_bundle(b, wave, "Rater")$scores, plain$scores)
  expect_error(score_mfrm_bundle(b, wave, "Unknown"), "calibrated facet")
  expect_error(score_mfrm_bundle(b, wave, c("Rater", "Criterion")), "calibrated facet")
  expect_error(score_mfrm_bundle(b, wave, cut_scores = c(1, 0)), "strictly increasing")
  cut <- plain$scores$Estimate[1]
  expect_identical(score_mfrm_bundle(b, wave, cut_scores = cut)$scores$Category[1], 2L)
  checks <- score_mfrm_bundle(b, wave, leave_one_out = "Rater", cut_scores = c(-.4, 0, .4))
  x <- checks$influence
  expect_false("P002" %in% x$Person)
  expect_identical(x$Status[x$Person == "P001"], "no_usable_ratings")
  expect_true(is.na(x$DecisionChanged[x$Person == "P001"]))
  expect_true(is.na(x$Change[x$Person == "P001"]))
  expect_true(all(x$RemovedRows == 4L))
  for (r in unique(x$Level)) {
    direct <- predict(b, wave[wave$Rater != r, ])
    sub <- x[x$Level == r & x$Comparable, ]
    i <- match(sub$Person, direct$Person)
    expect_identical(sub$Estimate, direct$Estimate[i])
    expect_identical(sub$SE, direct$SE[i])
    expect_equal(sub$Change, direct$Estimate[i] - plain$scores$Estimate[match(sub$Person, plain$scores$Person)])
    expect_equal(sub$Category, 1L + rowSums(outer(sub$Estimate, c(-.4, 0, .4), ">=")))
    s <- subset(checks$influence_summary, Level == r)
    expect_equal(s$Affected, sum(x$Level == r))
    expect_equal(s$Unavailable, as.integer(r == "R04"))
    expect_equal(s$Changed, sum(sub$DecisionChanged))
    expect_equal(s$Changed, s$Higher + s$Lower)
  }
  temp <- tempfile(fileext = ".rds")
  on.exit(unlink(temp), add = TRUE)
  saveRDS(checks, temp)
  expect_match(render_mfrm_report(readRDS(temp)), "Score sensitivity by omitted level")
  checks$influence$Estimate[1] <- 100
  expect_error(render_mfrm_report(checks), "Decision results differ")
  empty <- score_mfrm_bundle(b, transform(wave, Score = NA_integer_), "Rater", 0)
  expect_equal(nrow(empty$influence), 0)
  expect_equal(nrow(empty$influence_summary), 0)
  expect_true(all(is.na(empty$scores$Category)))
})
