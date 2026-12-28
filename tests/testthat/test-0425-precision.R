test_that("EAP reliability uses the complete target group and verified precision", {
  d <- load_mfrmr_data("example_core")
  fit <- function(...) fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", ...)
  rel <- function(x) c(x$population$eap_reliability, summary(x)$population$eap_reliability,
                       glance(x)$eap_reliability)
  fixed <- data.frame(Facet = "Person", Level = sprintf("P%03d", 1:4), Anchor = c(-2, 1, 2, -1))
  f <- fit(anchors = fixed)
  free <- !f$person$Person %in% fixed$Level
  v <- var(f$person$EAP[free])
  ratio <- v / (v + mean(f$person$PosteriorSD[free]^2))
  r <- diagnose_mfrm(f)$reliability[1, ]
  expect_equal(r$NModel, 44)
  expect_equal(c(rel(f), r$ModelReliability), rep(ratio, 4))
  f <- fit(control = list(mml_integration = "adaptive", quad_points = 5))
  r <- diagnose_mfrm(f)$reliability[1, ]
  expect_identical(r$InferenceReason, "person_quadrature_not_verified")
  expect_gt(r$NModel, 0)
  expect_lt(r$NModel, nrow(f$person))
  expect_equal(r$NModel, sum(is.finite(confint(f, component = "person")[, 1])))
  expect_true(all(is.na(c(rel(f), r$ModelReliability, r$RealReliability, r$ModelSeparation,
                          r$Strata, r$HomogeneityChiSq, r$pValue))))
  for (records in list(list(dependence = "halo"), list(missing = "score"))) {
    x <- fit(rating_records = records)
    expect_true(all(is.na(rel(x))))
    x$population$eap_reliability <- .90
    expect_true(all(is.na(rel(x)[-1])))
    expect_true(is.na(diagnose_mfrm(x)$reliability$ModelReliability[1]))
  }
  g <- fit(person_score = "WLE")
  expect_true(all(is.finite(rel(g))))
  expect_false(isTRUE(all.equal(rel(g)[1], diagnose_mfrm(g)$reliability$ModelReliability[1])))
})

test_that("partial record reviews cannot reopen predictions", {
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", rating_records = list(dependence = "halo"))
  for (lost in c("rating_record_hold", "rating_records")) {
    x <- f
    x$person_intervals <- x$encoding[[lost]] <- NULL
    expect_identical(glance(x)$person_interval_status, "withheld")
    expect_match(glance(x)$person_interval_reason, "rating_record_review_changed")
    expect_identical(summary(x)$migration$action, "refit")
    expect_true(all(is.na(predict(x, newdata = d, type = "wle")$SE)))
  }
  x <- f
  x$encoding$rating_records$dependence <- "independent"
  expect_match(glance(x)$person_interval_reason, "rating_record_review_changed")
})

test_that("unequal exposure without a recorded CML selection rule calls for review", {
  d <- expand.grid(id = 1:36, r = c("A", "B"))
  d$y <- c(rep(0:2, 12), rep(rep(0:2, each = 3), 4))
  d <- d[d$r == "A" | d$id %% 3 > 0, ]
  fit <- function(records = NULL)
    fit_mfrm(d, "id", "r", "y", method = "CML", rating_min = 0, rating_max = 2, rating_records = records)
  gap <- function(x) mfrm_contrasts(x, list(ab = c(A = 1, B = -1)), "r")
  f <- fit()
  for (x in list(f, update(f))) {
    expect_identical(summary(x)$migration$action, "check_selection")
    expect_message(ci <- confint(gap(x)), "first scores")
    expect_gt(ci[1, 1], 0)
    expect_match(attr(ci, "selection_review"), "quota")
  }
  expect_message(make_anchor_table(f), "first scores")
  b <- mfrm_calibration_bundle(f, "test")
  expect_message(score_mfrm_bundle(b, d), "first scores")
  g <- fit(list(sharing = "random"))
  expect_identical(summary(g)$migration$action, "read")
  expect_no_message(confint(gap(g)))
  expect_no_message(score_mfrm_bundle(mfrm_calibration_bundle(g, "test"), d))
  z <- fit(list(sharing = "score", cutoff = 1))
  z$person_intervals <- z$encoding$cml_selection_hold <- NULL
  expect_error(gap(z), class = "mfrm_selection_withheld")
})
