test_that("GMFRM plots compare slopes within facets and show only available intervals", {
  d <- load_mfrmr_data("example_core")
  w <- mfrm_analysis(d, "Person", c("Rater", "Criterion"), "Score", model = "GMFRM",
    method = "MML", step_facet = "Criterion",
    measure = list(slope_facet = c("Criterion", "Rater")))
  f <- w$fit
  p <- plot(f, "slopes")
  z <- plot(w, "slopes", draw = FALSE)
  expected <- exp(ave(log(f$slopes$Estimate), f$slopes$Facet, FUN = mean))
  expect_equal(p$data$Estimate, f$slopes$Estimate)
  expect_equal(p$data$FamilyGM, expected)
  expect_equal(p$data$RelativeSlope, f$slopes$Estimate / expected)
  expect_false("Band" %in% names(p$data))
  expect_equal(z$data, p$data)
  refs <- ggplot2::ggplot_build(p)$data[[1L]]
  expect_equal(sort(refs$xintercept), sort(unique(expected)))
  expect_true(all(refs$linetype == "dashed"))
  expect_true(any(abs(refs$xintercept - 1) > 1e-3))
  expect_equal(unname(as.matrix(p$data[c("Low", "High")])),
               unname(confint(f, component = "slopes")))
  expect_match(p$labels$caption, "geometric mean")
  expect_match(p$labels$caption, "95%")
  caption <- plot(f, "slopes", show_notes = TRUE)$labels$caption
  expect_true(startsWith(caption, p$labels$caption))
  expect_equal(length(gregexpr("dashed line", caption)[[1L]]), 1L)

  # Test missing standard errors separately from a failed fit.
  f$slopes$ModelSE[1L] <- NA_real_
  part <- plot(f, "slopes")
  expect_match(part$labels$caption, "7 of 8")
  expect_false(is.finite(part$data$Low[1L]))
  expect_true(all(is.finite(part$data$Low[-1L])))
  expect_silent(ggplot2::ggplotGrob(part))
  f$slopes$ModelSE[] <- NA_real_
  bare <- plot(f, "slopes")
  expect_false(any(is.finite(bare$data$High)))
  expect_false(any(grepl("95%", c(bare$labels$x, bare$labels$caption))))
  expect_match(bare$labels$caption, "Intervals unavailable")
  if (requireNamespace("plotly", quietly = TRUE)) {
    widget <- plot(w, "slopes", draw = FALSE, interactive = TRUE)
    hover <- unlist(lapply(widget$x$data, function(z) z$text))
    expect_true(any(grepl("Ratio to facet mean", hover)))
    expect_true(any(grepl("95% lower limit", hover)))
    expect_match(paste(unlist(widget$prepend), collapse = " "), "geometric mean")
  }
})

test_that("unidentified discrimination has a visible hold in static and HTML plots", {
  d <- load_mfrmr_data("example_core")
  d$Score[d$Rater == "R01" & d$Score == 1] <- 2
  f <- suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
    model = "GMFRM", step_facet = "Rater", slope_facet = "Rater",
    rating_min = 1, rating_max = 4))
  p <- plot(f, "slopes")
  expect_match(p$labels$caption, "unobserved_step_category")
  expect_false(any(grepl("95%", c(p$labels$x, p$labels$caption))))
  expect_false(any(is.finite(p$data$Estimate)))
  expect_false(any(is.finite(p$data$Low)))
  expect_silent(ggplot2::ggplotGrob(p))
  if (requireNamespace("plotly", quietly = TRUE)) {
    q <- plot(f, "slopes", interactive = TRUE)
    expect_match(paste(unlist(q$prepend), collapse = " "), "unobserved_step_category")
    expect_false(any(vapply(q$x$data, function(tr) identical(tr$mode, "markers"), TRUE)))
  }
})
