test_that("test information identifies exposure before plotting and never changes plans in plot", {
  d <- load_mfrmr_data("example_core")
  d <- d[-1, ]
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score")
  plan <- transform(d[1, c("Rater", "Criterion")], Count = 5)
  info <- function(...) compute_information(fit, c(-1, 1), 3L, ...)
  expect_error(plot(fit, "category_curves", facet = "Rater"), "newdata")
  for (cls in c("mfrm_bias", "mfrm_dff", "mfrm_drift"))
    expect_error(plot(structure(list(), class = cls), newdata = d), "empty")
  diagnostic <- diagnose_mfrm(fit)
  expect_error(plot(diagnostic, newdata = plan), class = "mfrm_unused_argument")
  expect_error(plot(diagnostic, type = "residual_pca", rating_plan = plan), class = "mfrm_unused_argument")
  a <- info()
  b <- info(exposure_basis = "per_person_average")
  expect_equal(a$rating_count, nrow(unique(d[c("Rater", "Criterion")])))
  expect_equal(a$observed_mean_count, nrow(d) / length(unique(d$Person)))
  expect_equal(a$observed_mean_count, b$rating_count)
  caption <- plot(a)$labels$caption
  expect_match(caption, "one per observed combination")
  expect_match(caption, "Observed mean")
  expect_match(plot(b)$labels$caption, "Average exposure")
  expect_match(plot(info(exposure_basis = "observed_total"))$labels$caption, "Pooled exposure")
  expect_match(plot(a, "ccc")$labels$caption, "locations to zero")
  p <- info(rating_plan = plan, by = "Criterion")
  for (type in c("information", "level_information", "ccc"))
    expect_match(plot(p, type)$labels$caption, "5 ratings")
  expect_match(plot(p)$labels$caption, "fixed calibration")
  expect_error(info(rating_plan = plan, exposure_basis = "observed_total"), "Omit exposure_basis")
  expect_error(plot(a, rating_plan = plan), "compute_information")
  expect_error(plot(a, exposure_basis = "per_person_average"), "compute_information")
  expect_error(plot(a, "ccc", newdata = plan), "category_curves")
  expect_error(plot(a, "ccc", by = "Criterion"), "compute_information")
  expect_error(plot(a, "ccc", "viridis", 11, plan), "arg")
  a$rating_count <- a$observed_mean_count <- NULL
  expect_match(plot(a)$labels$caption, paste(sum(a$exposures$Count), "ratings"))
})

test_that("two-facet category panels identify fitted pairs and retain their probabilities", {
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                model = "PCM", step_formula = ~Rater + Criterion)
  info <- compute_information(f, c(-1, 1), 3L)
  fig <- plot(info, "ccc", show_notes = TRUE)
  expect_match(fig$labels$caption, "fitted locations")
  expect_false(grepl("zero", fig$labels$caption))
  cells <- unique(d[c("Rater", "Criterion")])
  panels <- ggplot2::ggplot_build(fig)$layout$layout
  labels <- paste("Rater", cells$Rater, "/ Criterion", cells$Criterion)
  expect_setequal(as.character(panels$ScaleLevel), labels)
  pred <- predict(f, transform(cells, theta = 0), type = "probs")
  z <- subset(fig$data, Theta == 0)
  expect_equal(z$Probability, unname(pred[cbind(match(z$ScaleLevel, labels),
                                                match(z$Category, colnames(pred)))]))
  bad <- suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                                    control = list(maxit = 1L)))
  expect_false(bad$converged)
  expect_error(plot(bad, "steps"), "failed calibration")
  expect_error(plot(bad, "category_curves", newdata = cells), "failed calibration")
  expect_error(compute_information(bad), "not ready")
})

test_that("diagnostic plots keep pending people without exposing provisional scores", {
  d <- load_mfrmr_data("example_core")
  for (method in c("MML", "JML", "CML")) {
    w <- suppressWarnings(mfrm_analysis(d, "Person", c("Rater", "Criterion"), "Score",
      method = method, control = list(maxit = 1L), cut_scores = list(fair = 2.5)))
    p <- plot(w, "persons", draw = FALSE)
    expect_equal(nrow(attr(p, "person_decisions")), 48L)
    expect_false(any(attr(p, "person_decisions")$Plotted))
    expect_true(all(is.na(p$data$FairM)))
    plain <- plot(w$fit, "persons")
    expect_true(all(is.na(plain$data$FairM)))
    expect_null(plain$data$Band)
    for (kind in c("persons", "qc", "person_fit", "residual_qq")) {
      panel <- plot(w, kind, draw = FALSE)
      layers <- ggplot2::ggplot_build(panel)$data
      expect_length(layers, 1L)
      expect_match(layers[[1L]]$label, "withheld")
    }
  }
  held <- suppressWarnings(plot(w, "dashboard", draw = FALSE))
  steps <- ggplot2::ggplot_build(held$steps)$data
  expect_length(steps, 1L)
  expect_match(steps[[1L]]$label, "Category curves withheld")
  expect_s3_class(ggplot2::ggplotGrob(held$fourth), "gtable")
})
