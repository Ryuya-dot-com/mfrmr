test_that("practical decisions use signed, unrounded interval limits and eligibility", {
  x <- data.frame(
    Lower = c(-.2, .4, .4 + 1e-13, -.5, -.5, -.3, NA, .7, .7, 0, -.1, -.1),
    Upper = c(.4, .5, .5, -.2, -.2 - 1e-13, .5, .1, Inf, .2, 0, .1, .1),
    Status = c(rep("provided", 9), "fixed_by_design", "unidentified_contrast", NA),
    Level = .95
  )
  decisions <- .mfrm_contrast_output(x, c(-.2, .4))
  expect_identical(decisions[names(x)], x)
  expect_identical(decisions$Decision,
    c("equivalent", "hold", "review", "hold", "review", rep("hold", 7)))
  expect_identical(decisions$DecisionReason, c("inside_tolerance", "overlaps_tolerance_boundary",
    "above_tolerance", "overlaps_tolerance_boundary", "below_tolerance", "overlaps_tolerance_boundary",
    rep("invalid_interval", 3), "fixed_by_design", "unidentified_contrast", "missing_status"))
  reversed <- transform(x, Lower = -Upper, Upper = -Lower)
  flipped <- .mfrm_contrast_output(reversed, c(-.4, .2))
  expect_identical(flipped$Decision, decisions$Decision)
  expect_identical(flipped$DecisionReason[c(3, 5)], c("below_tolerance", "above_tolerance"))
  expect_identical(.mfrm_contrast_output(decisions, .2), .mfrm_contrast_output(x, c(-.2, .2)))
  expect_equal(nrow(.mfrm_contrast_output(x[FALSE, ], 0)), 0L)
  missing <- data.frame(Lower = NA, Upper = NA, Status = "fixed_by_design")
  expect_identical(.mfrm_contrast_output(missing, .3)$DecisionReason, "fixed_by_design")
  flagged <- transform(x, Provided = NA)
  expect_true(all(.mfrm_contrast_output(flagged, .3)$Decision == "hold"))
  expect_identical(.mfrm_contrast_output(flagged, .3)$DecisionReason[1L], "interval_unavailable")
  for (bad in list(-1, c(.1, -.1), c(0, Inf), NA_real_, matrix(.2), 1:3))
    expect_error(.mfrm_contrast_output(x, bad), "tolerance")
  expect_error(.mfrm_contrast_output(x["Lower"], .3), "Status")
})

test_that("contrast interpretation travels through fitting, summaries and saved results", {
  fit <- readRDS(system.file("examples", "bias-jml.rds", package = "mfrmr"))$fit
  w <- list(gap = c(Accuracy = 1, Content = -1))
  original <- mfrm_contrasts(fit, w)
  assessed <- mfrm_contrasts(fit, w, tolerance = .3)
  expect_false("Decision" %in% names(original$estimates))
  expect_identical(summary(original, tolerance = .3), assessed$estimates)
  expect_identical(summary(assessed), assessed$estimates)
  expect_identical(vcov(original), vcov(assessed))
  expect_identical(summary(fit, facet_contrasts = w, contrast_facet = "Criterion",
                           tolerance = .3)$contrasts, assessed)
  expect_output(print(assessed), "Pointwise")
  expect_output(print(assessed), "Decision")
  expect_error(summary(fit, tolerance = .3), "facet_contrasts")
  saved <- original
  saved$estimates[c("Note", "IntervalScope")] <- NULL
  expect_identical(summary(saved, tolerance = c(-.3, .3)), assessed$estimates)
  expect_identical(summary(saved), original$estimates)
  expect_false("mfrm_interval_decisions" %in% getNamespaceExports("mfrmr"))
})
