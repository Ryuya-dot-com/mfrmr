test_that("the same calibration accompanies distinct observed score universes", {
  ratings <- load_mfrmr_data("example_core")
  fit <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))$fit
  wf <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score", fit = fit)
  show <- function(x, ...) plot(x, "facet_precision", draw = FALSE, ...)
  expect_error(show(wf), "step_mfrm_gtheory")
  mixed <- step_mfrm_gtheory(wf, g_facet_roles = c(Rater = "random", Criterion = "fixed"))
  missing <- mixed
  missing$fit <- NULL
  expect_error(show(missing), "step_mfrm_measure")
  expect_error(show(mixed, facet = "Item"), "fitted facet")
  expect_error(show(mixed, level = 1), "level")
  expect_error(show(mixed, se_type = "sandwich"), "MML")
  p <- show(mixed, level = .90, show_notes = TRUE)
  expect_s3_class(p, "ggplot")
  expect_match(p$labels$caption, "Fixed levels")
  built_all <- ggplot2::ggplot_build(p)
  expect_length(built_all$layout$panel_params, 2L)
  if (mfrmr_full_regression()) {
    pages <- show(mixed, level = .90, per_page = 3, show_notes = TRUE)
    expect_length(pages, 3L)
    expect_match(pages[[2]]$labels$caption, "Fixed levels")
    expect_equal(pages[[2]]$data, show(mixed, level = .90, per_page = 3, page = 2)$data)
    ranges <- function(b) lapply(b$layout$panel_params, function(panel) panel$x.range)
    ref <- ranges(built_all)
    for (piece in pages) {
      built <- ggplot2::ggplot_build(piece)
      expect_equal(ranges(built), ref)
      expect_equal(nrow(built$data[[3L]]), sum(piece$data$Interval))
      expect_equal(piece$data[is.na(piece$data$Facet), ], p$data[is.na(p$data$Facet), ])
    }
    locations <- do.call(rbind, lapply(pages, function(z) z$data[!is.na(z$data$Facet), ]))
    expect_equal(locations, p$data[!is.na(p$data$Facet), ])
  }
  v <- p$data[is.na(p$data$Facet), ]
  f <- p$data[!is.na(p$data$Facet), ]
  expect_equal(nrow(v), 3L)
  expect_equal(nrow(f), 8L)
  expect_true(all(f$Role[f$Facet == "Criterion"] == "fixed"))
  expect_true(all(f$Interval))
  expect_equal(v$Estimate, mixed$gtheory$variance_components$Estimate)
  ci <- confint(mixed$gtheory, component = "variance_components", level = .90)
  expect_equal(v$Lower, unname(ci[, 1]))
  expect_equal(v$Upper, unname(ci[, 2]))
  expect_equal(f$Estimate, fit$facets$Estimate)
  expect_equal(f$SE, fit$facets$ModelSE)
  expect_equal(f$Upper, unname(confint(fit, level = .90)[, 2]))
  both <- show(step_mfrm_gtheory(wf), facet = "Rater", palette = "monochrome")
  expect_equal(both$data$Estimate[!is.na(both$data$Facet)], f$Estimate[f$Facet == "Rater"])
  expect_equal(both$data$Status[both$data$Term == "Person:Criterion"], "unstable_satterthwaite_df")
  expect_false(both$data$Interval[both$data$Term == "Person:Criterion"])
  expect_true(any(both$data$Truncated))
  expect_true(all(both$data$RawEstimate[both$data$Truncated] < 0))
  expect_true(all(both$data$Estimate[both$data$Truncated] == 0))
  expect_match(attr(both, "mfrm_notes")[1], "Henderson")
  path <- tempfile(fileext = ".rds")
  saveRDS(mixed, path)
  expect_identical(show(readRDS(path))$data, show(mixed)$data)
})

test_that("anchored and unready calibrations do not acquire spurious precision", {
  d <- load_mfrmr_data("example_core")
  a <- data.frame(Facet = "Rater", Level = "R01", Anchor = 0)
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", anchors = a, method = "MML")
  wf <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score", fit = fit) |>
    step_mfrm_gtheory(g_data = d)
  p <- plot(wf, "facet_precision", draw = FALSE, se_type = "sandwich")
  expect_true(any(grepl("few independent persons", attr(p, "mfrm_notes"))))
  ct <- mfrm_contrasts(fit, list(R23 = c(R02 = 1, R03 = -1)), "Rater",
                       se_type = "sandwich", tolerance = .1)
  expected <- vapply(ct$exposure$Level, function(id) length(unique(d$Person[d$Rater == id])), 0L)
  expect_equal(ct$exposure$Persons, unname(expected))
  expect_match(summary(ct)$NextCheck, "few independent persons")
  expect_output(print(ct), "SharedPersons")
  old <- ct
  old$estimates$NextCheck <- sub(" Person-clustered.*$", "", ct$estimates$NextCheck)
  expect_identical(summary(old), summary(ct))
  expect_match(levels(p$data$Panel)[1L], "separate data")
  fc <- p$data[!is.na(p$data$Facet), ]
  expect_equal(fc$Status[fc$Level == "R01"], "Fixed by constraint")
  expect_false(fc$Interval[fc$Level == "R01"])
  expect_equal(fc$SE[-1], fit$facets$SandwichSE[-1])
  wf$fit$converged <- FALSE
  held <- plot(wf, "facet_precision", draw = FALSE)$data
  expect_false(any(held$Interval[!is.na(held$Facet)]))
  expect_true(any(held$Interval[is.na(held$Facet)]))
})

test_that("testlet plots keep person-block variance separate from rater locations", {
  fit <- make_rater_testlet("example_core")
  p <- plot(fit, "facet_precision", facet = "Rater", se_type = "sandwich", level = .90)
  expect_length(ggplot2::ggplot_build(p)$layout$panel_params, 2L)
  expect_equal(p$data$Term[1:2], c("Between persons", "Within person / Rater"))
  expect_equal(p$data$Estimate[1:2], fit$variance_components$Estimate[-1])
  expect_equal(p$data$Lower[1:2], confint(fit, "variance", level = .90, se_type = "sandwich")$Lower[-1])
  if (mfrmr_full_regression()) {
    pages <- plot(fit, facet = "Rater", se_type = "sandwich", level = .90, per_page = 2)
    expect_length(pages, 2L)
    expect_equal(pages[[2L]]$data, p$data[c(1, 2, 5, 6), ])
    expect_equal(plot(fit, facet = "Rater", se_type = "sandwich", level = .90,
                      per_page = 2, page = 2)$data, pages[[2L]]$data)
  }
  r <- subset(confint(fit, "facets", level = .90, se_type = "sandwich"), Facet == "Rater")
  expect_equal(p$data$Upper[-(1:2)], r$Upper)
  expect_equal(p$data$SE[-(1:2)], r$SE)
  expect_false(any(p$data$Term == "PopulationMean"))
  expect_error(plot(fit, facet = "missing"), "fitted facet")
  held <- fit
  held$readiness$ready <- FALSE
  held$readiness$reason_codes <- "review_required"
  expect_false(any(plot(held)$data$Interval))
  if (mfrmr_full_regression()) {
    fixed_fit <- fit_mfrm_testlet(load_mfrmr_data("example_core"), "Person", "Rater",
      c("Rater", "Criterion"), "Score", rating_min = 1, rating_max = 4, fixed_testlet_variance = 0)
    fixed <- plot(fixed_fit)$data
    boundary <- plot(make_rater_testlet("example_operational"))$data
    expect_equal(fixed$Status[2], "Fixed by constraint")
    expect_equal(boundary$Status[2], "Variance boundary")
    expect_false(fixed$Interval[2] || boundary$Interval[2])
  }
})
