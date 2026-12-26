test_that("QC labels the displayed quantities and preserves strict MnSq boundaries", {
  f <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))$fit
  f$facets$InfitMnSq[1:4] <- c(.70, .699999, 1.30, 1.300001)
  f$person$OutfitMnSq[1:2] <- c(1.50, 1.500001)
  p <- plot(f, "qc")
  expect_true(inherits(p, "ggplot"))
  expect_null(p$labels$title)
  expect_null(p$labels$subtitle)
  facets <- subset(p$data, Panel == "1. Facet Infit MnSq")
  persons <- subset(p$data, Panel == "2. Person Outfit MnSq")
  expect_equal(facets$Target, paste(f$facets$Facet, f$facets$Level, sep = " / "))
  expect_equal(facets$Status[1:4] == "Flagged", c(FALSE, TRUE, FALSE, TRUE))
  expect_equal(persons$Target, as.character(f$person$Person))
  expect_equal(persons$Status[1:2] == "Flagged", c(FALSE, TRUE))
  strips <- p$facet$params$labeller(data.frame(Panel = levels(p$data$Panel)))[[1L]]
  expect_match(strips[1L], "Plug-in MnSq outside 0.70-1.30", fixed = TRUE)
  expect_match(strips[2L], "ability (logits)", fixed = TRUE)
  expect_match(strips[2L], "MnSq > 1.50", fixed = TRUE)
  expect_match(strips[4L], "normal quantile", fixed = TRUE)
  expect_match(strips[4L], "|z| >= 2", fixed = TRUE)

  b <- ggplot2::ggplot_build(p + ggplot2::labs(shape = "Screen", colour = "Screen"))
  axes <- b$layout$panel_params
  expect_equal(axes[[1L]]$x$get_labels(), as.character(f$facets$Level))
  expect_equal(axes[[3L]]$x$get_labels(), c("1 to 2", "2 to 3", "3 to 4"))
  limits <- Filter(function(x) "yintercept" %in% names(x), b$data)[[1L]]
  expect_equal(limits$yintercept, c(.70, 1.30, 1.50, -2, 2))
  expect_equal(as.integer(limits$PANEL), c(1L, 1L, 2L, 4L, 4L))
})

test_that("QC tracks sorted Pearson residuals back to retained and original rows", {
  f <- readRDS(system.file("examples", "operational-mml.rds", package = "mfrmr"))$fit
  # An omitted record changes calibration row numbers but leaves residuals intact.
  f$encoding$retained_rows <- seq_len(f$n_obs) + 1L
  z <- residuals(f, type = "pearson")
  p <- plot(f, "qc")
  q <- subset(p$data, Panel == "4. Residual Q-Q")
  expect_equal(q$Y, sort(z[is.finite(z)]))
  expect_equal(q$Y, z[q$RetainedRow])
  expect_equal(q$X, qnorm((seq_len(nrow(q)) - .5) / nrow(q)))
  expect_equal(q$Status == "Flagged", abs(q$Y) >= 2)
  expect_equal(q$InputRow, q$RetainedRow + 1L)
  expect_equal(q$Target, paste("Row", q$InputRow))
  expect_equal(q$Person, as.character(f$encoding$retained_data$Person[q$RetainedRow]))
  f$encoding$retained_rows <- NULL
  old <- subset(plot(f, "qc")$data, Panel == "4. Residual Q-Q")
  expect_true(all(is.na(old$InputRow)))
  expect_equal(old$Target, paste("Retained row", q$RetainedRow))
})

test_that("QC step comparisons stay within ladders and omit unavailable thresholds", {
  f <- readRDS(system.file("examples", "measurement-fits.rds", package = "mfrmr"))$gpcm
  f$steps$Estimate[1:6] <- c(0, -.5, .5, -1, NA, 1)
  p <- plot(f, "qc", palette = "monochrome")
  steps <- subset(p$data, Panel == "3. Step Thresholds (Logits)")
  expect_equal(steps$Status[1:5] == "Flagged", c(FALSE, TRUE, FALSE, FALSE, FALSE))
  expect_equal(steps$Target[c(2, 5)], c("Accuracy / 2 to 3", "Content / 3 to 4"))
  links <- Filter(function(x) inherits(x$geom, "GeomSegment"), p$layers)[[1L]]$data
  scale <- f$steps$ScaleLevel[is.finite(f$steps$Estimate)]
  expect_equal(nrow(links), length(scale) - length(unique(scale)))
  expect_equal(scale[links$X], scale[links$PrevX])
  strips <- p$facet$params$labeller(data.frame(Panel = levels(p$data$Panel)))[[1L]]
  expect_match(strips[1L], "Posterior MnSq", fixed = TRUE)
  expect_match(strips[3L], "1 of 7", fixed = TRUE)
  expect_no_warning(ggplot2::ggplotGrob(p))
})
