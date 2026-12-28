test_that("a finished person calculation cannot rescue a failed calibration", {
  d <- load_mfrmr_data("example_core")
  f <- suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                                 method = "MML", control = list(maxit = 1L)))
  expect_false(f$converged)
  expect_true(all(is.finite(f$person$EAP) & is.finite(f$person$PosteriorSD)))
  b <- mfrm_calibration_bundle(f, "failed")
  for (p in list(predict(f, type = "eap"), predict(f, type = "wle"),
                 predict(f, d, type = "wle"), predict(b, d))) {
    expect_identical(p$Person, f$person$Person)
    expect_true(all(is.na(p$Estimate) & is.na(p$SE)))
    expect_true(all(grepl("optimizer_not_converged", p$Status, fixed = TRUE)))
  }
})

test_that("fitted EAP and WLE predictions distinguish anchors and computed scores", {
  d <- load_mfrmr_data("example_core")
  anchors <- data.frame(Facet = "Person", Level = "P001", Anchor = .35)
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML", anchors = anchors)
  for (type in c("eap", "wle")) {
    p <- predict(f, type = type)
    expect_identical(p$Estimate, f$person[[toupper(type)]])
    expect_identical(p$SE, if (type == "eap") f$person$PosteriorSD else f$person$WLE_SE)
    expect_identical(p$Status[1], "fixed_anchor")
    expect_true(is.na(p$SE[1]))
    expect_true(all(p$Status[-1] == "converged" & is.finite(p$SE[-1])))
  }
})

test_that("unverified posterior precision follows EAP even on a WLE fit", {
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML",
                person_score = "WLE", control = list(quad_points = 5L, mml_integration = "adaptive"))
  held <- f$person_quadrature_check$blocked
  expect_true(any(held) && any(!held))
  p <- predict(f, type = "eap")
  expect_identical(p$Estimate, f$person$EAP)
  expect_identical(is.na(p$SE), held)
  expect_identical(p$Status == "point_only/person_quadrature_not_verified", held)
  expect_identical(p$SE[!held], f$person$PosteriorSD[!held])
  w <- predict(f, type = "wle")
  expect_true(all(w$Status == "converged" & is.finite(w$SE)))
  f$person_quadrature_check <- NULL
  expect_true(all(is.na(predict(f, type = "eap")$SE)))
  expect_identical(predict(f, type = "wle"), w)
})

test_that("response and link SEs respect the origin of the ability", {
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML",
                control = list(quad_points = 5L, mml_integration = "adaptive"))
  held <- f$person_quadrature_check$blocked
  rows <- c(which(held)[1L], which(!held)[1L])
  nd <- d[match(f$person$Person[rows], d$Person), ]
  for (type in c("response", "link")) {
    fitted <- predict(f, type = type, se.fit = TRUE)
    expect_identical(is.na(fitted$se.fit), held[f$encoding$person0 + 1L])
    conditional <- predict(f, nd, type = type, se.fit = TRUE)
    expect_identical(is.na(conditional$se.fit), c(TRUE, FALSE))
    given <- predict(f, nd, type = type, theta = f$person$Estimate[rows], se.fit = TRUE)
    expect_identical(given$fit, conditional$fit)
    expect_true(all(is.finite(given$se.fit)))
  }
})

test_that("repeated or weighted calibration cannot certify person precision", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  weighted <- fit_mfrm(transform(d, W = 6), "Person", fs, "Score", method = "MML", weight = "W")
  expect_warning(repeated <- fit_mfrm(d[rep(seq_len(nrow(d)), 6L), ], "Person", fs, "Score",
                                      method = "MML"), "Repeated person-facet")
  for (type in c("eap", "wle")) {
    w <- predict(weighted, type = type)
    r <- predict(repeated, type = type)
    expect_true(all(is.finite(w$Estimate) & is.finite(r$Estimate)))
    expect_true(all(is.na(w$SE) & is.na(r$SE)))
    expect_true(all(w$Status == "point_only/nonunit_observation_weights_inference_unvalidated"))
    expect_true(all(r$Status == "point_only/repeated_rating_cells_require_review"))
  }
  # The saved calibration does not retain individual calibration weights.
  # A unit-weight scoring wave must still respect the fit-time review.
  wave <- transform(subset(d, Person %in% c("P001", "P002")), W = 1)
  b <- unserialize(serialize(mfrm_calibration_bundle(weighted, "weighted"), NULL))
  batch <- score_mfrm_bundle(b, wave, "Rater", list(logit = 0))
  expect_identical(predict(weighted, wave, type = "wle"), predict(b, wave))
  expect_true(all(is.finite(batch$scores$Estimate) & is.na(batch$scores$SE) & is.na(batch$scores$Category)))
  expect_true(all(!batch$influence$Comparable & is.na(batch$influence$DecisionChanged)))
  expect_match(render_mfrm_report(batch), "Nonunit observation weights")
  batch$manifest <- batch$manifest[names(batch$manifest) != "scoring_weight_review"]
  expect_error(render_mfrm_report(batch), "Rescore")
})

test_that("weights confined to incoming observations affect only their own scores", {
  d <- transform(load_mfrmr_data("example_core"), W = 1)
  x <- subset(d, Person %in% c("P001", "P002"))
  f <- fit_mfrm(subset(d, !Person %in% x$Person), "Person", c("Rater", "Criterion"),
                "Score", method = "MML", weight = "W")
  b <- mfrm_calibration_bundle(f, "untouched")
  x$W[x$Person == "P002" & x$Rater == "R01"] <- 0
  base <- score_mfrm_bundle(b, x, cut_scores = list(logit = 0))
  x$W[x$Person == "P001" & x$Rater == "R01"] <- .5
  batch <- score_mfrm_bundle(b, x, "Rater", list(logit = 0))
  expect_identical(predict(f, x, type = "wle"), predict(b, x))
  expect_identical(batch$scores[2, ], base$scores[2, ])
  expect_true(is.finite(batch$scores$SE[2]))
  expect_identical(batch$scores$Status[1], "point_only/nonunit_observation_weights_inference_unvalidated")
  expect_true(is.finite(batch$scores$Estimate[1]))
  expect_true(all(is.na(batch$scores[1, c("SE", "Category")])))
  z <- subset(batch$influence, Person == "P001")
  expect_identical(is.finite(z$SE), z$Level == "R01")
  expect_true(all(!z$Comparable & is.na(z$Change) & is.na(z$DecisionChanged)))
  expect_match(render_mfrm_report(batch), "Nonunit observation weights")
})
