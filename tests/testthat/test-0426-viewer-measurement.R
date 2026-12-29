measurement_viewer <- new.env(parent = baseenv())
sys.source(system.file("viewer", "measurement.R", package = "mfrmr", mustWork = TRUE),
           measurement_viewer)

test_that("viewer curves reproduce the selected GMFRM context and its category odds", {
  d <- mfrmr_example_core
  names(d)[names(d) == "Criterion"] <- "Rubric ` name"
  d$Rater[d$Rater == "R01"] <- 'A "quoted" ID'
  facets <- c("Rater", "Rubric ` name")
  f <- fit_mfrm(d, "Person", facets, "Score", model = "GPCM", method = "MML",
                step_facet = facets[2], slope_facet = "Rater", rating_min = 1, rating_max = 4)
  curves <- function(context = NULL) measurement_viewer$viewer_measurement(f, "category_curves", context)
  expect_error(curves(), "one rating context")
  expect_error(curves(d[1, "Rater", drop = FALSE]), "every fitted facet")
  expect_error(curves(d[1:2, facets]), "one rating context")
  view <- curves(d[1, rev(facets)])
  expect_match(view$note, d$Rater[1], fixed = TRUE)
  z <- view$plot$data
  expect_identical(levels(z$Category), as.character(1:4))
  expect_equal(as.numeric(tapply(z$Probability, z$theta, sum)), rep(1, length(unique(z$theta))))
  slope <- f$slopes$Estimate[f$slopes$Level == d$Rater[1]]
  location <- sum(f$facets$Estimate[f$facets$Level %in% c(d$Rater[1], "Content")])
  steps <- f$steps$Estimate[f$steps$ScaleLevel == "Content"]
  for (theta in c(-2, 0, 2)) {
    odds <- diff(log(z$Probability[z$theta == theta]))
    expect_equal(odds, slope * (theta - location - steps))
  }
  env <- new.env(parent = baseenv())
  env$fit <- f
  env$print <- identity
  eval(parse(text = view$code), env)
  expect_equal(env$measurement_plot$data, z)
  expect_silent(ggplot2::ggplot_build(env$measurement_plot))
})

test_that("viewer maps and diagnostics preserve the engine's locations and residuals", {
  f <- fit_mfrm(mfrmr_example_core, "Person", c("Rater", "Criterion"), "Score",
                method = "JML", rating_min = 1, rating_max = 4)
  measure <- function(type) measurement_viewer$viewer_measurement(f, type)
  map <- measure("wright")
  expect_match(map$note, "48 of 48")
  points <- Filter(function(x) inherits(x$geom, "GeomPoint"), map$plot$layers)[[1]]$data
  expect_equal(sort(points$Logit[points$Panel == "Rater"]),
               sort(f$facets$Estimate[f$facets$Facet == "Rater"]))
  expect_equal(sort(points$Logit[points$Panel == "Step offsets"]), sort(f$steps$Estimate))
  pathway <- measure("pathway")
  expect_equal(pathway$plot$data$FitMnSq, f$facets$InfitMnSq)
  qq <- measure("residual_qq")
  expect_equal(qq$plot$data$Observed, sort(as.numeric(residuals(f, type = "pearson"))))
  for (view in list(map, pathway, qq)) {
    expect_s3_class(view$plot, "ggplot")
    expect_null(view$plot$labels$title)
    expect_null(view$plot$labels$subtitle)
    expect_length(view$warnings, 0)
  }
})

test_that("viewer shows a hold when steps or conditional probabilities are unavailable", {
  d <- mfrmr_example_core
  d$Score[d$Rater == "R01" & d$Score == 1] <- 2L
  facets <- c("Rater", "Criterion")
  f <- suppressWarnings(fit_mfrm(d, "Person", facets, "Score", model = "PCM", method = "JML",
                                 step_facet = "Rater", rating_min = 1, rating_max = 4))
  for (rater in c("R01", "R02")) {
    context <- d[match(rater, d$Rater), facets]
    view <- measurement_viewer$viewer_measurement(f, "category_curves", context)
    expect_match(view$note, "withheld for R01")
    expect_match(view$warnings[1], "Category curves withheld")
    if (rater == "R02") expect_true(any(grepl("prediction rows withheld", view$warnings)))
    layers <- ggplot2::ggplot_build(view$plot)$data
    expect_length(layers, 1L)
    expect_match(layers[[1]]$label, "Category curves withheld")
  }
  map <- measurement_viewer$viewer_measurement(f, "wright")
  expect_match(map$note, "withheld for R01")
  expect_true(any(grepl("colours withheld", map$warnings)))
  expect_true(all(is.na(measurement_viewer$viewer_measurement(f, "pathway")$plot$data$Low)))
})

test_that("viewer respects calibration failure before showing predictions and residuals", {
  d <- mfrmr_example_core
  facets <- c("Rater", "Criterion")
  f <- suppressWarnings(fit_mfrm(d, "Person", facets, "Score", method = "MML",
                                 control = list(maxit = 1L)))
  expect_error(measurement_viewer$viewer_measurement(f, "category_curves", d[1, facets]),
               "failed calibration")
  qq <- measurement_viewer$viewer_measurement(f, "residual_qq")
  expect_match(qq$note, "Check convergence")
  expect_match(ggplot2::ggplot_build(qq$plot)$data[[1L]]$label, "Diagnostics withheld")
})
