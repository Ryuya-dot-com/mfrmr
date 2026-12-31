test_that("the fitted unit changes absolute slopes and preserves within-facet ratios", {
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = "GMFRM",
    slope_facet = "Rater", step_facet = "Common", rating_min = 1, rating_max = 4)
  g <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = "GMFRM",
    slope_facet = "Rater", step_facet = "Common", rating_min = 1, rating_max = 4,
    population_sd = 1, spec = list(gpcm_mml_identification = "unconstrained_slopes",
                                    noncenter_facet = "Criterion"))
  a <- tidy(f, "slopes")
  b <- tidy(g, "slopes")
  expect_true(all(a$inference_status == "ready" & b$inference_status == "ready"))
  expect_equal(f$loglik, g$loglik, tolerance = 1e-7)
  expect_gt(max(abs(a$estimate - b$estimate)), .01)
  expect_equal(a$relative_slope, b$relative_slope, tolerance = 1e-5)
  expect_true(all(a$scale_constraint == "GM fixed at 1"))
  expect_true(all(b$scale_constraint == "GM free"))
  expect_equal(b$relative_slope, b$estimate / exp(mean(log(b$estimate))))
  expect_equal(summary(g)$slopes$RelativeSlope, b$relative_slope)
  expect_equal(as.data.frame(g, component = "slopes")$FamilyGM, b$family_gm)
  expect_equal(b$conf.low, unname(confint(g, "slopes")[, 1L]))
  expect_match(summary(g)$methods_specification, "GM free")
  expect_match(paste(capture.output(print(f)), collapse = " "), "within-facet")
  # A fitted GM of one is not sufficient to infer a constraint.
  g$slopes$Estimate[] <- 1
  expect_true(all(.mfrm_slope_display(g)$ScaleConstraint == "GM free"))
  g$slopes$Estimate[1L] <- NA_real_
  expect_true(all(is.na(.mfrm_slope_display(g)$RelativeSlope)))
})

test_that("a step boundary reaches tidy, diagnostics, summaries and interval tables", {
  d <- load_mfrmr_data("example_core")
  d$Score[d$Rater == "R01" & d$Score == 4L] <- 3L
  w <- suppressWarnings(mfrm_analysis(d, "Person", c("Rater", "Criterion"), "Score",
    method = "MML", model = "GMFRM", step_facet = "Rater", rating_min = 1, rating_max = 4,
    measure = list(slope_facet = "Rater")))
  expect_true("unobserved_step_category" %in% w$fit$readiness$reason_codes)
  s <- tidy(w, "slopes")
  expect_true(all(is.na(s$estimate) & is.na(s$relative_slope) & is.na(s$family_gm)))
  expect_true(all(is.na(s$std.error) & is.na(s$sandwich.se) & is.na(s$conf.low)))
  expect_true(all(grepl("unobserved_step_category", s$inference_reason)))
  expect_true(all(is.na(summary(w)$measurement_slopes$Estimate)))
  expect_true(all(is.na(.mfrm_parameter_table(w$fit, "slopes", "model", .95)$Estimate)))
  expect_true(all(is.finite(w$fit$slopes$Estimate)))
  expect_match(paste(capture.output(print(summary(w))), collapse = " "), "Inference withheld")
})
