test_that("deferred workflow updates dispatch on the original workflow expression", {
  facets <- c("Rater", "Criterion")
  wf <- mfrm_analysis(load_mfrmr_data("example_core"), "Person", facets, "Score")
  ctrl <- list(quad_points = 41L)
  direct <- update(wf, control = ctrl)
  deferred <- update(wf, control = ctrl, evaluate = FALSE)
  saved <- list(analysis = wf)
  nested <- update(saved$analysis, control = ctrl, evaluate = FALSE)
  rm(ctrl)
  fit <- fit_mfrm(load_mfrmr_data("example_operational"), "Person", facets, "Score",
                  rating_min = 1, rating_max = 4)
  expect_equal(nobs(wf), 768)
  expect_equal(nobs(fit), 282)
  expect_identical(direct$spec$quad_points, 41L)
  for (result in list(eval(deferred, list(wf = wf), baseenv()),
                      eval(deferred, list(wf = wf, fit = fit), baseenv()),
                      eval(unserialize(serialize(nested, NULL)), list(saved = saved), baseenv()))) {
    expect_s3_class(result, "tidymfrm")
    expect_identical(result$fit$provenance, direct$fit$provenance)
    expect_identical(result$fit$xi, direct$fit$xi)
    expect_identical(result$fit$person, direct$fit$person)
    expect_identical(result$gtheory$d_study, direct$gtheory$d_study)
    expect_null(result$diagnostics)
  }
  expect_error(update(wf, control = list(xtreme = .4), evaluate = FALSE), "fit_mfrm")
})

test_that("refitting keeps fixed anchors but clears their separate benchmark comparison", {
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  baseline <- fit_mfrm(d, "Person", facets, "Score")
  linked <- anchor_to_baseline(d, baseline, "Person", facets, "Score", anchor_facets = "Rater",
                               drift_reference = data.frame(Facet = "Rater", Level = "R01"))
  wf <- mfrm_workflow(d, "Person", facets, "Score", fit = linked)
  expect_true(any(is.finite(wf$anchor_drift$Drift)))
  refit <- update(wf, control = list(quad_points = 41L))
  expect_identical(refit$fit$encoding$anchor_val, wf$fit$encoding$anchor_val)
  expect_null(refit$anchor_drift)
})
