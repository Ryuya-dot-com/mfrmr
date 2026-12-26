inference_case <- function() {
  if (!is.null(.mfrmr_test_cache$inference_case)) return(.mfrmr_test_cache$inference_case)
  z <- readRDS(testthat::test_path("fixtures", "latent-group-contrasts.rds"))$base
  f <- fit_mfrm(z$d, "Person", c("Rater", "Criterion"), "interaction",
    method = "MML", model = "RSM", person_data = z$p, population_formula = ~ X * G,
    rating_min = 0, rating_max = 3)
  .mfrmr_test_cache$inference_case <- mfrm_workflow(z$d, "Person", c("Rater", "Criterion"), "interaction", fit = f)
  .mfrmr_test_cache$inference_case
}

test_that("A withheld primary comparison survives truncation and stays in the family", {
  wf <- inference_case()
  req <- list(group = "G", covariate = "X", reference = 0, at = c(seq(-1.5, 1.5, length.out = 12), 3),
              standardize = rep(1, 13), primary = "standardized", adjust = "bonferroni")
  s <- summary(wf, group_contrasts = req)
  z <- s$report_tables[["Latent group contrasts"]]
  expect_equal(which(z$Primary), 14L)
  expect_equal(which(z$Status == "extrapolation"), 13:14)
  expect_equal(attr(z, "basis", exact = TRUE)$FamilySize, 15)
  expect_equal(z$Lower, z$Estimate - qnorm(.05 / 30, lower.tail = FALSE) * z$SE)
  expect_equal(z$Upper, z$Estimate + qnorm(.05 / 30, lower.tail = FALSE) * z$SE)
  for (obj in list(s, summary(wf$fit, group_contrasts = req))) {
    expect_output(print(obj), "13 provided, 2 withheld .*extrapolation=2")
    expect_output(print(obj), "3 rows omitted")
    expect_output(print(obj, max_rows = 1), "Primary comparison.*standardized.*withheld.*extrapolation")
    expect_output(print(obj, max_rows = 1, digits = 1), "95% Bonferroni")
    expect_false(any(grepl("rows omitted", capture.output(print(obj, max_rows = Inf)))))
  }
  req$standardize[13] <- 0
  y <- summary(wf, group_contrasts = req)$report_tables[["Latent group contrasts"]]
  expect_true(y$Status[14] == "provided" && is.finite(y$SE[14]))
  expect_equal(z$Lower[1:12], y$Lower[1:12])
  req$reference <- 1
  rev <- summary(wf$fit, group_contrasts = req)$group_contrasts
  expect_equal(rev$Upper, -y$Lower)
})

test_that("Primary comparisons label a prespecified row without changing estimates", {
  f <- inference_case()$fit
  get <- function(...) mfrm_group_contrasts(f, "G", "X", c(-1.5, 0, 1.5), 0, ...)
  z <- get()
  expect_false(any(z$Primary))
  expect_true(all(z$Adjustment == "none"))
  expect_equal(get(primary = 0)$Lower, z$Lower)
  expect_identical(which(get(primary = 0)$Primary), 2L)
  expect_identical(which(get(primary = "group_means")$Primary), 4L)
  for (bad in list("standardized", "same_x", "0", .5, NA_real_, Inf, c(0, 1.5), TRUE))
    expect_error(get(primary = bad), "primary")
  expect_error(get(adjust = "automatic"), "arg")
  bon <- get(level = .9, adjust = "bonferroni", se_type = "sandwich")
  expect_equal(bon$Upper, bon$Estimate + qnorm(1 - .1 / 8) * bon$SE)
})

test_that("Sensitivity uses retained ratings, the original fit and both support checks", {
  wf <- inference_case()
  req <- list(group = "G", covariate = "X", at = c(-1.5, 0, 1.5, 3), reference = 0,
              standardize = c(1, 2, 5, 0), primary = 0)
  base <- summary(wf$fit, group_contrasts = req)$group_contrasts
  expect_null(attr(base, "sensitivity", exact = TRUE))
  req$anchor_levels <- c("R2", "R3", "R4")
  req$anchor_reason <- "Independent double scoring"
  s <- summary(wf, group_contrasts = req)
  split <- s$report_tables[["Latent group contrasts"]]
  tab <- s$report_tables[["Rater anchor sensitivity"]]
  expect_identical(tab, attr(split, "sensitivity", exact = TRUE))
  expect_equal(tab$Specified, split$Estimate)
  expect_equal(tab$AllShared, base$Estimate)
  expect_equal(tab$Difference, split$Estimate - base$Estimate)
  expect_gt(abs(tab$Difference[2]), 1e-5)
  expect_true(is.na(tab$Difference[4]) && tab$SpecifiedStatus[4] == "extrapolation")
  expect_false(any(tab$AllSharedSinglePerson | tab$SpecifiedSinglePerson))
  graph <- plot(wf, "group_contrasts", group_contrasts = req, draw = FALSE, view = "sensitivity")
  expect_equal(graph$data$Estimate, c(tab$AllShared, tab$Specified))
  expect_equal(graph$data$Difference, rep(tab$Difference, 2L))
  expect_false(any(c("Lower", "Upper", "SE") %in% names(graph$data)))
  expect_match(graph$labels$x, "Descriptive only")
  expect_output(print(s), "Fixed observed raters only")
  expect_output(print(s), "R2, R3, R4.*Change in primary estimate")
  expect_output(print(s), "Independent double scoring")
})

test_that("Latent contrast plots preserve withheld targets and the requested comparison family", {
  wf <- inference_case()
  req <- list(group = "G", covariate = "X", reference = 0, at = c(-1.5, 0, 1.5, 3),
              standardize = c(1, 2, 3, 0), primary = "standardized", adjust = "bonferroni")
  g <- plot(wf, "group_contrasts", draw = FALSE, group_contrasts = req, se_type = "both", level = .9)
  model <- summary(wf$fit, group_contrasts = req, level = .9)$group_contrasts
  sandwich <- summary(wf$fit, group_contrasts = req, level = .9, se_type = "sandwich")$group_contrasts
  expect_equal(g$data$Estimate, c(model$Estimate, sandwich$Estimate))
  expect_equal(g$data$Lower, c(model$Lower, sandwich$Lower))
  expect_equal(g$data$Upper, c(model$Upper, sandwich$Upper))
  expect_identical(which(g$data$Primary), c(5L, 11L))
  expect_match(g$labels$x, "90% Bonferroni (m = 6)", fixed = TRUE)
  drawn <- ggplot2::ggplot_build(g)$data[[2L]]
  expect_equal(drawn$x, g$data$Estimate)
  expect_equal(drawn$xmin, g$data$Lower)
  expect_equal(drawn$xmax, g$data$Upper)
  expect_true(all(is.na(drawn$x[c(4, 10)])))
  pages <- plot(wf$fit, "group_contrasts", group_contrasts = req, per_page = 3, level = .9, ask = FALSE)
  expect_s3_class(pages, "mfrm_plot_pages")
  expect_identical(pages[[1]]$scales$get_scales("x")$limits, pages[[2]]$scales$get_scales("x")$limits)
  expect_identical(pages[[2]]$data$Status, c("extrapolation", "provided", "provided"))
  expect_equal(pages[[2]]$data$Lower, model$Lower[4:6])
  labels <- ggplot2::ggplot_build(pages[[2]])$layout$panel_params[[1]]$y$get_labels()
  expect_true(any(grepl("Withheld", labels)) && any(grepl("primary", labels)))
  support <- plot(wf$fit, "group_contrasts", group_contrasts = req, view = "support")
  expect_identical(support$data$Outside, c(FALSE, FALSE, FALSE, TRUE))
  expect_equal(support$data$Weight, c(1, 2, 3, 0) / 6)
  expect_identical(support$layers[[1]]$data$Minimum, attr(model, "support", exact = TRUE)$Minimum)
  expect_error(plot(wf$fit, "group_contrasts", group_contrasts = req, view = "sensitivity"), "split refit")
  expect_error(plot(wf$fit, "group_contrasts"), "named list")
  expect_error(plot(wf$fit, "group_contrasts", group_contrasts = req, view = "support", se_type = "both"), "forest")
  expect_error(plot(wf, "group_contrasts", draw = FALSE, request = req), class = "mfrm_unused_argument")
})
