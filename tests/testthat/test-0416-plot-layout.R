test_that("fit keys and dashboard panels fit a report page without changing the analysis", {
  saved <- readRDS(system.file("examples", "operational-mml.rds", package = "mfrmr"))
  wf <- mfrm_workflow(load_mfrmr_data(saved$dataset), "Person", c("Rater", "Criterion"),
                      "Score", fit = saved$fit) |>
    step_mfrm_diagnose(cut_scores = c(2.5, 3), min_obs_for_decision = 6L)
  grDevices::pdf(NULL, width = 7.2, height = 4.5)
  on.exit(grDevices::dev.off())
  page <- grDevices::dev.size("in")

  # Measure the rendered keys, not the number of characters in their labels.
  key_width <- function(p) {
    g <- ggplot2::ggplotGrob(p)
    key <- g$grobs[[match("guide-box-bottom", g$layout$name)]]
    grid::convertWidth(grid::grobWidth(key), "in", valueOnly = TRUE)
  }
  for (type in c("pathway", "raters")) {
    p <- plot(wf, type, fit_statistic = "both", palette = "viridis", draw = FALSE)
    width <- key_width(p)
    expect_gt(width, 0)
    expect_lt(width, page[1L] - .25)
    expect_equal(nlevels(p$data$FitBand), if (type == "pathway") 3L else 4L)
  }

  dash <- plot(wf, "dashboard", fit_statistic = "both", palette = "viridis", draw = FALSE)
  map_labels <- function(d) d$wright$scales$get_scales("x")$labels
  original <- map_labels(dash)
  expansion <- dash$raters$scales$get_scales("x")$expand
  small <- mfrmr:::.tidymfrm_dashboard_panels(dash, page / 2)
  widths <- vapply(small, key_width, numeric(1))
  expect_true(all(widths > 0 & widths < page[1L] / 2 - .12))
  expect_true(any(grepl("Rater\n(n = 6)", map_labels(small), fixed = TRUE)))
  expect_identical(small$raters$data, dash$raters$data)
  expect_identical(small$fourth$data, dash$fourth$data)
  cuts <- attr(small$fourth, "cut_table", exact = TRUE)
  expect_identical(cuts, attr(dash$fourth, "cut_table", exact = TRUE))
  expect_equal(cuts$PendingCount, c(6, 6))
  expect_identical(print(dash), dash)
  expect_identical(dash$raters$scales$get_scales("x")$expand, expansion)
  expect_identical(map_labels(mfrmr:::.tidymfrm_dashboard_panels(dash, c(6, 4))), original)

  explicit <- plot(wf, "dashboard", compact = FALSE, draw = FALSE)
  medium <- mfrmr:::.tidymfrm_dashboard_panels(explicit, c(4.5, 3))
  expect_false(any(grepl("(n = 6)", map_labels(medium), fixed = TRUE)))
  expect_match(medium$raters$labels$y, "\n", fixed = TRUE)
  expect_identical(gsub("\n", " ", medium$raters$labels$y), explicit$raters$labels$y)
  noted <- plot(wf, "dashboard", show_notes = TRUE, draw = FALSE)
  compact <- mfrmr:::.tidymfrm_dashboard_panels(noted, page / 2)
  expect_match(compact$fourth$labels$caption, "individual panel")
  expect_identical(attr(compact$fourth, "mfrm_notes", exact = TRUE),
                   attr(noted$fourth, "mfrm_notes", exact = TRUE))
  expect_gt(nchar(noted$fourth$labels$caption), nchar(compact$fourth$labels$caption))

  # An unavailable ZSTD requires an additional, distinguishable status.
  wf$diagnostics$raters$PostOutfitMnSq[1L] <- 1.99
  wf$diagnostics$raters$PostOutfitZSTD[1L] <- NA_real_
  missing <- plot(wf, "dashboard", fit_statistic = "both", draw = FALSE)
  r <- mfrmr:::.tidymfrm_dashboard_panels(missing, page / 2)$raters
  expect_true(any(r$data$FitBand == "Outside MnSq (ZSTD Unavailable)"))
  expect_lt(key_width(r), page[1L] / 2 - .12)

  wf$fit$converged <- FALSE
  expect_warning(held <- plot(wf, "dashboard", draw = FALSE), "Fair average colours withheld")
  expect_match(mfrmr:::.tidymfrm_dashboard_panels(held, page / 2)$wright$labels$caption,
               "Review the calibration")
})
