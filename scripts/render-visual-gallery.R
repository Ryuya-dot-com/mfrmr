# Run from the package root with the matching mfrmr build installed.
# Generates man/figures/visual-gallery.png from vignettes/articles/visual-gallery.Rmd.
recipe <- tempfile(fileext = ".R")
knitr::purl("vignettes/articles/visual-gallery.Rmd", output = recipe,
  documentation = 0, quiet = TRUE)
gallery <- new.env(parent = globalenv())
tryCatch(sys.source(recipe, envir = gallery), finally = unlink(recipe))

figures <- list(gallery$rater_gg, gallery$plan_gg, gallery$curve_gg)
titles <- c("Rater severity and fit screen", "D-study dependability projections",
  "Conditional category probabilities")
for (i in seq_along(figures)) {
  figures[[i]] <- figures[[i]] + ggplot2::labs(title = titles[i]) +
    ggplot2::theme(
      text = ggplot2::element_text(size = 13),
      plot.title = ggplot2::element_text(size = 15.5, face = "bold", colour = "#0f172a"),
      legend.position = "bottom",
      legend.box = "vertical",
      legend.text = ggplot2::element_text(size = 10.5),
      legend.title = ggplot2::element_text(size = 11, face = "bold"),
      axis.title = ggplot2::element_text(size = 12),
      plot.margin = ggplot2::margin(12, 16, 12, 16)
    )
}

dir.create("man/figures", showWarnings = FALSE)
grDevices::png("man/figures/visual-gallery.png", width = 2400, height = 960,
  res = 160, bg = "white")
tryCatch({
  grid::grid.newpage()
  grid::pushViewport(grid::viewport(layout = grid::grid.layout(1, 3)))
  for (i in seq_along(figures)) print(figures[[i]], newpage = FALSE,
    vp = grid::viewport(layout.pos.row = 1, layout.pos.col = i))
}, finally = grDevices::dev.off())
cat("Wrote man/figures/visual-gallery.png from vignettes/articles/visual-gallery.Rmd.\n")
