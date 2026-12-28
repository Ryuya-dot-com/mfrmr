test_that("rater and pathway plots hide absolute locations when one level moves the origin", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  for (endpoint in c(1L, 4L)) {
    d$Score[d$Rater == "R01"] <- endpoint
    f <- suppressWarnings(fit_mfrm(d, "Person", fs, "Score", rating_min = 1, rating_max = 4))
    w <- step_mfrm_diagnose(mfrm_workflow(d, "Person", fs, "Score", fit = f),
                            readiness_scope = "partial")
    expect_true(all(is.na(tidy(w, "raters")$estimate)))
    dg <- diagnose_mfrm(f, readiness_scope = "partial")
    views <- suppressMessages(list(
      plot(w, "raters", draw = FALSE),
      plot(w, "raters", fit_statistic = "outfit", draw = FALSE),
      plot(w, "pathway", facet = "Rater", draw = FALSE),
      plot(f, "raters", fit_method = "both"),
      plot(dg, facet = "Rater")))
    expect_true(all(c("RealLow", "RealHigh", "PlotInfit", "FitZSTD") %in% names(views[[1]]$data)))
    for (p in views[-1])
      expect_true(all(c("Low", "High", "FitMnSq", "FitZSTD") %in% names(p$data)))
    for (p in views) {
      expect_equal(nrow(p$data), 0)
      expect_match(p$labels$caption, "origin")
      expect_no_error(ggplot2::ggplot_build(p))
    }
    expect_true(any(grepl("0/3 (1 withheld)", attr(views[[1L]], "mfrm_notes"), fixed = TRUE)))
    all_facets <- plot(f, "pathway")
    expect_identical(unique(all_facets$data$Facet), "Criterion")
    expect_match(all_facets$labels$caption, "4 of 8")
    if (endpoint == 4L && requireNamespace("plotly", quietly = TRUE)) {
      h <- suppressMessages(plot(w, "raters", draw = FALSE, interactive = TRUE))
      expect_match(as.character(h$prepend[[1L]]), "origin")
      expect_false(any(vapply(h$x$data, function(z) identical(z$mode, "markers"), TRUE)))
    }
  }
})

test_that("paired fit segments use the same endpoints as the plotted symbols", {
  d <- load_mfrmr_data("example_core")
  w <- mfrm_analysis(d, "Person", c("Rater", "Criterion"), "Score")
  r <- subset(w$fit$facets, Facet == "Rater")
  expect_true(any(abs(r$PostInfitMnSq - r$InfitMnSq) > .01))
  for (t in c("raters", "pathway")) {
    p <- plot(w, t, facet = "Rater", fit_statistic = "both", fit_method = "both", draw = FALSE)
    layer <- which(vapply(p$layers, function(x) inherits(x$geom, "GeomSegment"), TRUE))
    g <- ggplot2::ggplot_build(p)$data[[layer]]
    expect_equal(g$x, c(r$InfitMnSq, r$OutfitMnSq))
    expect_equal(g$xend, c(r$PostInfitMnSq, r$PostOutfitMnSq))
    expect_equal(g$y, g$yend)
  }
})

test_that("both-basis displays retain the calibration hold without optional notes", {
  d <- load_mfrmr_data("example_core")
  f <- suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                                 control = list(maxit = 1L)))
  expect_false(f$converged)
  p <- plot(f, "pathway", fit_method = "both")
  expect_match(p$labels$caption, "Calibration failed")
  expect_true(all(is.na(p$data$Low) & is.na(p$data$High)))
  expect_true(all(plot(f, "raters")$data$FitBand == "Review required"))
})
