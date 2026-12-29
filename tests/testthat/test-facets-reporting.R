test_that("fixed facet and person locations have no estimated uncertainty in reports", {
  d <- load_mfrmr_data("example_bias")
  anchors <- data.frame(Facet = c("Person", "Rater"), Level = c(d$Person[1], d$Rater[1]),
                        Anchor = c(0.2, -0.6), stringsAsFactors = FALSE)
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "JML", anchors = anchors)
  expect_true(fit$readiness$ready)
  diag <- diagnose_mfrm(fit)
  fixed <- subset(diag$measures, Fixed)
  expect_equal(fixed$Estimate, anchors$Anchor)
  expect_true(all(is.na(fixed$ModelSE) & is.na(fixed$RealSE)))
  raters <- subset(diag$reliability, Facet == "Rater")
  persons <- subset(diag$reliability, Facet == "Person")
  expect_equal(raters$NTotal, length(unique(d$Rater)))
  expect_equal(persons$NTotal, length(unique(d$Person)))
  for (row in list(raters, persons))
    expect_equal(c(row$NModel, row$NReal), row$NTotal - c(1, 1))
  expect_equal(raters$df, raters$NTotal - 2)
  expect_true(is.na(persons$df) && is.na(persons$pValue))
  expect_identical(persons$InferenceReason, "joint_person_covariance_unavailable")
  for (basis in c("model", "real")) {
    tidy_f <- tidy(fit, component = "facets", se_type = basis)
    level <- subset(tidy_f, facet == "Rater" & term == anchors$Level[2L])
    expect_identical(level$inference_status, "fixed_by_design")
    expect_true(all(is.na(level[c("std.error", "real.se", "sandwich.se", "conf.low", "conf.high")])))
  }
  wf <- step_mfrm_diagnose(mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score", fit = fit))
  rater <- subset(tidy(wf, "raters"), term == anchors$Level[2L])
  expect_identical(rater$inference_status, "fixed_by_design")
  expect_true(is.na(rater$real.se) && is.na(rater$std.error))
  skip_if_not_installed("openxlsx")
  path <- export_facets_tables(fit)
  on.exit(unlink(path), add = TRUE)
  elements <- openxlsx::read.xlsx(path, sheet = 1, startRow = 3, check.names = FALSE, sep.names = " ")
  fixed <- elements[as.logical(elements[["Fixed by design"]]), ]
  expect_equal(fixed$Measure, anchors$Anchor)
  expect_equal(fixed[["Inference status"]], rep("fixed_by_design", 2))
  expect_equal(fixed$Reason, rep("fixed_by_design", 2))
  expect_true(all(is.na(fixed[["Model S.E."]]) & is.na(fixed[["Real S.E."]])))
  free <- subset(elements, Facet == "Rater" & Element != anchors$Level[2L])
  expect_true(all(free[["Model S.E."]] > 0 & free[["Real S.E."]] > 0))
})

test_that("local intervals follow the cell or contrast test and target direction", {
  d <- load_mfrmr_data("example_bias")
  fit <- function(...) fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "JML", ...)
  plain <- fit()
  pos <- fit(positive_facets = "Rater")
  b <- estimate_bias(plain, "Rater", "Criterion")
  rev <- estimate_bias(pos, "Rater", "Criterion", p_adjust = "none")
  swap <- estimate_bias(pos, "Criterion", "Rater")
  expect_equal(rev$table$BiasSize, -b$table$BiasSize, tolerance = 1e-6)
  expect_equal(rev$table$t, -b$table$t, tolerance = 1e-6)
  expect_equal(rev$table$ObsExpAvg, b$table$ObsExpAvg, tolerance = 1e-6)
  expect_equal(rev$table$pValue, b$table$pValue, tolerance = 1e-6)
  expect_equal(rev$pairwise$Contrast, -b$pairwise$Contrast, tolerance = 1e-6)
  expect_equal(rev$pairwise$pValue, b$pairwise$pValue, tolerance = 1e-6)
  idx <- match(paste(rev$table$LevelA, rev$table$LevelB), paste(swap$table$LevelB, swap$table$LevelA))
  expect_equal(swap$table$BiasSize[idx], -rev$table$BiasSize, tolerance = 1e-6)
  expect_equal(swap$table$pValue[idx], rev$table$pValue, tolerance = 1e-6)
  expect_true(all(rev$table$TargetSign == 1 & rev$table$PositiveDirection == "Higher expected ratings"))
  expect_true(all(swap$table$TargetSign == -1 & swap$table$PositiveDirection == "Lower expected ratings"))
  for (type in c("forest", "pairwise")) {
    p <- plot(rev, type = type)
    rows <- p$data
    expect_null(p$labels$title)
    expect_null(p$labels$subtitle)
    expect_null(p$labels$caption)
    direction <- "Rater: positive = higher expected ratings"
    expect_true(direction %in% attr(p, "mfrm_notes"))
    caption <- plot(rev, type = type, show_notes = TRUE)$labels$caption
    expect_match(caption, direction, fixed = TRUE)
    expect_true("Unadjusted p < .05" %in% levels(rows$Status))
    expect_equal(rows$High, rows$Est + qt(.975, rows$df) * rows$SE)
    expect_equal(rows$Low, rows$Est - qt(.975, rows$df) * rows$SE)
    expect_equal(rows$High, rows$Upper95)
    expect_equal(rows$Low, rows$Lower95)
    expect_equal(rows$Low > 0 | rows$High < 0, rows$pValue < .05)
    bars <- ggplot2::ggplot_build(p)$data[[2L]]
    expect_equal(bars$xmin, rows$Low)
    expect_equal(bars$xmax, rows$High)
  }
  expect_true("Holm adjusted p < .05" %in% levels(plot(b)$data$Status))
  b$p_adjust <- b$table$PositiveDirection <- b$pairwise$PositiveDirection <- NULL
  expect_true("Reported pAdj < .05" %in% levels(plot(b)$data$Status))
  expect_warning(joint <- estimate_bias(plain, "Rater", "Criterion", method = "joint"), "Nested LRT")
  p <- plot(joint)
  expect_true(any(is.finite(p$data$High)))
  expect_equal(p$data$High, p$data$Estimate + qnorm(.975) * p$data$ModelSE)
  expect_match(p$labels$x, "Wald")
  skip_if_not_installed("openxlsx")
  path <- export_facets_tables(pos, interaction_facets = c("Rater", "Criterion"), p_adjust = "none")
  on.exit(unlink(path), add = TRUE)
  note <- openxlsx::read.xlsx(path, sheet = 1L, rows = 2L, colNames = FALSE)[[1]]
  expect_match(note, sprintf("retained %d, calibration %d, fit diagnostics %d",
    nrow(d), pos$summary$CalibrationRows, pos$summary$FitDiagnosticRows), fixed = TRUE)
  for (i in 2:3) {
    rows <- openxlsx::read.xlsx(path, sheet = i, startRow = 3, check.names = FALSE, sep.names = " ")
    ref <- if (i == 2L) rev$table else rev$pairwise
    expect_equal(rows[["Target sign"]], ref$TargetSign)
    expect_identical(rows[["Positive direction"]], ref$PositiveDirection)
    expect_equal(rows[["Prob. (unadjusted)"]], ref$pValue)
    expect_equal(rows[["pAdj (none)"]], ref$pValue)
    expect_equal(rows[["Lower 95% (unadjusted)"]], ref$Lower95)
    expect_equal(rows[["Upper 95% (unadjusted)"]], ref$Upper95)
    expect_equal(rows[["Tests in facet pair"]], rep(sum(is.finite(ref$pValue)), nrow(ref)))
  }
  expect_equal(rows[["Unrounded d.f."]], rev$pairwise$dfUnrounded)
})

test_that("a single local rating yields a point and explains its missing t interval", {
  d <- load_mfrmr_data("example_bias")
  one <- which(d$Rater == d$Rater[1] & d$Criterion == d$Criterion[1])
  fit <- fit_mfrm(d[-one[-1L], ], "Person", c("Rater", "Criterion"), "Score", method = "JML")
  b <- estimate_bias(fit, "Rater", "Criterion")
  p <- plot(b, top_n = nrow(b$table))
  row <- subset(p$data, ObsCount == 1)
  expect_equal(nrow(row), 1L)
  expect_true(is.finite(row$Est) && is.na(row$pValue) && is.na(row$Low) && is.na(row$High))
  expect_identical(row$InferenceReason, "insufficient_degrees_of_freedom")
  notes <- summary(b, top_n = 1)$notes
  expect_true(sprintf("%d of %d pairwise contrasts tested.", sum(is.finite(b$pairwise$pValue)),
                      nrow(b$pairwise)) %in% notes)
  expect_true(any(grepl("bias can go undetected", notes)))
  expect_true(any(grepl("bias can go undetected", attr(p, "mfrm_notes"))))
  for (tab in list(b$table, b$pairwise)) {
    tested <- is.finite(tab$pValue)
    expect_true(any(!tested) && any(tested))
    expect_equal(unique(tab$NTested), sum(tested))
    expect_equal(tab$pAdj[tested], p.adjust(tab$pValue[tested], "holm"))
    expect_true(all(is.na(tab$Lower95[!tested]) & is.na(tab$Upper95[!tested])))
  }
  expect_null(p$labels$caption)
  expect_true(any(grepl("degrees of freedom", attr(p, "mfrm_notes"))))
})

test_that("batch and single fit screens identify the same target and local interval", {
  d <- load_mfrmr_data("example_bias")
  facets <- c("Rater", "Criterion")
  fits <- mfrm_batch_fit(list(d), "Person", facets, "Score", method = "JML",
                         positive_facets = "Criterion", bias_facets = rev(facets))
  single <- fit_mfrm(d, "Person", facets, "Score", method = "JML",
                     positive_facets = "Criterion", bias_facets = rev(facets))
  fields <- c("FacetA", "LevelA", "FacetB", "LevelB", "TargetSign", "PositiveDirection",
              "ObsExpAvg", "ActiveRows", "Lower95", "Upper95", "InferenceStatus")
  for (fit in list(fits[[1]], single)) {
    ref <- estimate_bias(fit, "Criterion", "Rater")$table
    expect_equal(fit$local_bias[fields], ref[fields])
    expect_true(all(ref$TargetSign == 1))
    expect_equal(fit$local_bias$BiasEstimate, ref$BiasSize)
  }
  expect_error(estimate_bias(single, "Rater", "Rater"), "distinct")
})

test_that("each pair of facets has separate cell and contrast test counts", {
  d <- load_mfrmr_data("example_bias")
  d <- rbind(transform(d, Task = "A"), transform(d, Task = "B", Score = 5L - Score))
  f <- fit_mfrm(d, "Person", c("Rater", "Task", "Criterion"), "Score", method = "JML")
  b <- estimate_bias(f, interaction_facets = "all", p_adjust = "bonferroni")
  for (tab in list(b$table, b$pairwise)) {
    expect_gt(length(unique(tab$NTested)), 1L)
    for (family in split(tab, tab$Pair)) {
      expect_equal(unique(family$NTested), nrow(family))
      expect_equal(family$pAdj, p.adjust(family$pValue, "bonferroni"))
    }
  }
  expect_match(paste(capture.output(print(b)), collapse = " "), "pAdj uses bonferroni")
})

test_that("separation denominators distinguish one eligible rater from none", {
  d <- load_mfrmr_data("example_bias")
  raters <- unique(d$Rater)
  for (n_free in 0:1) {
    anchors <- data.frame(Facet = "Rater", Level = head(raters, length(raters) - n_free), Anchor = 0)
    fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "JML", anchors = anchors)
    row <- subset(diagnose_mfrm(fit)$reliability, Facet == "Rater")
    expect_equal(c(row$NTotal, row$NModel, row$NReal), c(length(raters), n_free, n_free))
    expect_true(is.na(row$ModelReliability) && is.na(row$RealSeparation) && is.na(row$pValue))
  }
})
