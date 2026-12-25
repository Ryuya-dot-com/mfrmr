test_that("attr() getters use exact = TRUE and ignore prefix-matching custom attributes", {
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML")

  # Plot notes must not pick up prefix-matching custom attributes
  p <- plot(f, type = "wright")
  attr(p, "mfrm_notes_custom") <- "LEAKED_NOTE"
  orig_notes <- attr(p, "mfrm_notes", exact = TRUE)
  p2 <- plot(f, type = "wright", show_notes = TRUE)
  attr(p2, "mfrm_notes_custom") <- "LEAKED_NOTE"
  p2$labels$caption <- NULL
  expect_null(attr(mfrmr:::.mfrm_apply_plot_notes(p2, show_notes = TRUE), "mfrm_notes", exact = TRUE) |>
    (\(x) if (any(grepl("LEAKED_NOTE", x, fixed = TRUE))) x else NULL)())

  # Fresh ggplot with only prefix-matching attributes must not inherit mfrm_notes
  bare <- ggplot2::ggplot(data.frame(x = 1, y = 1), ggplot2::aes(x, y)) + ggplot2::geom_point()
  attr(bare, "mfrm_notes_extra") <- "SHOULD_NOT_APPEAR"
  res_bare <- mfrmr:::.mfrm_apply_plot_notes(bare, show_notes = TRUE)
  expect_null(res_bare$labels$caption)

  # Plotly wrapper must not leak prefix-matching custom attributes
  if (requireNamespace("plotly", quietly = TRUE)) {
    p_pl <- plot(f, type = "steps")
    attr(p_pl, "mfrm_notes") <- NULL
    attr(p_pl, "mfrm_notes_extra") <- "LEAKED_PLOTLY_NOTE"
    attr(p_pl, "mfrm_fair_average_extra") <- "LEAKED_FAIR"
    attr(p_pl, "mfrm_wright_legend_extra") <- "LEAKED_LEGEND"
    attr(p_pl, "mfrm_wright_raters_extra") <- "LEAKED_RATERS"
    attr(p_pl, "mfrm_fair_bands_extra") <- "LEAKED_BANDS"
    w <- mfrmr:::.mfrm_plotly(p_pl, "steps", show_notes = TRUE)
    expect_null(attr(w, "mfrm_notes", exact = TRUE))
    expect_null(attr(w, "mfrm_fair_average", exact = TRUE))
  }

  # D-Study interval helper must not partial-match prefixed custom attributes
  fake_ci <- data.frame(
    Scenario = 1L, Kind = "composite", Score = "Total", Metric = "G",
    Estimate = 0.8, PointStatus = "ok", Lower = 0.7, Upper = 0.9,
    Level = 0.95, MethodCode = "delta", Method = "Delta",
    Status = "ok", Available = TRUE, stringsAsFactors = FALSE
  )
  fake_obj <- list(
    gstudy = list(design = NULL, components = NULL, mean_products = NULL, degrees_of_freedom = NULL),
    negative_components = "raw"
  )
  attr(fake_ci, "negative_components_extra") <- "zero"
  attr(fake_ci, "source_summary_extra") <- fake_obj$gstudy
  attr(fake_ci, "notes_extra") <- "LEAKED_DSTUDY_NOTE"
  expect_error(
    mfrmr:::.mfrm_mvds_interval_source(fake_ci, fake_obj),
    "do not match"
  )
  expect_null(attr(fake_ci, "notes", exact = TRUE))
})
