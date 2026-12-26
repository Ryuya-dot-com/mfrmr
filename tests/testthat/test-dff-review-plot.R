test_that("review pages use the original inference family and one scale", {
  d <- load_mfrmr_data("example_bias")
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML")
  a <- analyze_dff(f, "Rater", "Group")
  b <- plot(a, type = "review", level = c("R04", "R01", "R02"), per_page = 2L)
  expect_s3_class(b, "mfrm_plot_pages")
  expect_identical(b[[1]]$data$Level, c("R04", "R01"))
  expect_identical(b[[2]]$data$Level, "R02")
  expect_equal(b[[1]]$data$pAdj, a$table$pAdj[c(4, 1)])
  expect_equal(b[[1]]$data$High, (a$table$Contrast + qnorm(.975) * a$table$SandwichSE)[c(4, 1)])
  limits <- function(p) ggplot2::ggplot_build(p)$layout$panel_params[[1]]$x.range
  expect_equal(limits(b[[1]]), limits(b[[2]]))
  expect_match(b[[2]]$labels$x, "4 tests")
  expect_error(plot(a, type = "review", level = "unknown"), "saved DFF")
  old <- a
  old$quadrature_orders <- NULL
  prior <- plot(old, type = "review")$data
  expect_true(all(is.na(prior$pAdj) & is.na(prior$Low) & prior$Status == "unavailable"))
  expect_identical(prior$Est, a$table$Contrast)

  mh <- analyze_dff(f, "Rater", "Group", method = "mh")
  r <- plot(mh, type = "review")
  expect_equal(r$data$FocalN[1L], "4/12")
  expect_match(r$labels$x, "A minus B")
  wf <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score", fit = f)
  none <- suppressWarnings(step_mfrm_diagnose(wf, dff_group = "Group", dff_min_obs = 1000L))
  absent <- plot(none, "dff_review", draw = FALSE)
  expect_identical(absent$data$Status, rep("excluded", 4L))
  expect_true(all(is.na(absent$data$Est) & is.na(absent$data$pAdj)))
  expect_no_error(ggplot2::ggplotGrob(absent))
  expect_error(plot(wf, "dff_review", draw = FALSE), "Rerun DFF")
  expect_error(plot(a, type = "review", show_matching = TRUE), "MH result")
  expect_error(plot(mh, type = "support", show_matching = TRUE), "type = 'review'")
})

test_that("MH review aligns person counts by group and level across pages and workflows", {
  d <- load_mfrmr_data("example_bias")
  d$Score[d$Rater == "R01"] <- 2
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML",
                rating_min = 1, rating_max = 4)
  a <- analyze_dff(f, "Rater", "Group", method = "mh", min_obs = 2L)
  view <- function(a, ...) plot(a, type = "review", show_matching = TRUE, ...)
  p <- view(a)
  expect_equal(p$data$PersonsFocal[1], 12)
  expect_equal(p$data$MatchedPersonsFocal[1], 5)
  expect_equal(p$data$UsablePersonsFocal[1], 0)
  expect_identical(p$data$Value[1], "No variation")
  expect_identical(p$data$Decision[1], "Withheld")
  expect_true(is.na(p$data$Est[1]))
  expect_equal(p$data$pAdj, a$table$pAdj)
  expect_match(p$labels$x, "3 tests")
  expect_null(p$labels$title)
  expect_null(p$labels$subtitle)
  a$mh_persons <- a$mh_persons[rev(seq_len(nrow(a$mh_persons))), ]
  expect_identical(view(a)$data, p$data)
  selected <- view(a, level = c("R04", "R01"), per_page = 1L, page = 2L)
  expect_identical(selected$data$Level, "R01")
  expect_match(selected$labels$x, "3 tests")
  segments <- function(p) {
    built <- ggplot2::ggplot_build(p)
    bars <- Filter(function(x) all(c("xend", "yend") %in% names(x)), built$data)
    vapply(bars, function(b) b$xend[1] - b$x[1], numeric(1))
  }
  widths <- segments(p)
  expect_equal(widths / widths[1], rep(c(12, 5, 0) / 12, 2))
  expect_equal(segments(selected), widths)
  wf <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score", fit = f)
  run <- function(minimum) step_mfrm_diagnose(wf, dff_group = "Group", dff_method = "mh",
                                              dff_min_obs = minimum)
  review <- function(x) plot(x, "dff_review", draw = FALSE, show_matching = TRUE)
  expect_identical(review(run(2L))$data, p$data)
  expect_warning(none <- run(1000L), "No elements")
  empty <- review(none)
  expect_true(all(is.na(empty$data$MatchedPersonsRef) & is.na(empty$data$UsablePersonsFocal)))
  expect_true(all(empty$data$Decision == "Excluded"))
  expect_no_error(ggplot2::ggplotGrob(empty))
  expect_error(plot(a, type = "review", show_matching = NA), "TRUE or FALSE")
  old <- a
  old$mh_matching <- NULL
  expect_error(view(old), "Rerun MH")
  a$mh_persons <- a$mh_persons[-1L, ]
  expect_error(view(a), "Rerun MH")
})
