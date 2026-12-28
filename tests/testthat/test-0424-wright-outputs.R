test_that("Wright map points and annotations respect the reportable origin", {
  d <- load_mfrmr_data("example_core")
  d$Score[d$Rater == "R01"] <- 1
  f <- suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                                 method = "JML", rating_min = 1, rating_max = 4))
  t <- tidy(f)
  expect_true(all(is.na(t$estimate[t$facet == "Rater"])))
  p <- plot(f, "wright", rater_display = "infit")
  expect_match(p$labels$caption, "shifted origin")
  raters <- attr(p, "mfrm_wright_raters", exact = TRUE)
  expect_true(all(is.na(raters$Logit)))
  expect_true(all(is.na(raters$FitMnSq)))
  expect_true(all(raters$Status == "Withheld"))
  for (layer in p$layers) {
    if ("Panel" %in% names(layer$data)) expect_false(any(layer$data$Panel == "Rater"))
  }
  expect_s3_class(ggplot2::ggplotGrob(p), "gtable")
})

test_that("failed calibration cannot screen raters on the Wright map", {
  d <- load_mfrmr_data("example_core")
  f <- suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                                 control = list(maxit = 1L)))
  expect_false(f$converged)
  expect_warning(p <- plot(f, "wright", rater_display = "infit"), "screening withheld")
  expect_match(p$labels$caption, "Calibration failed")
  raters <- attr(p, "mfrm_wright_raters", exact = TRUE)
  expect_true(all(is.na(raters$FitMnSq)))
  expect_true(all(raters$Status == "Withheld"))
  expect_s3_class(ggplot2::ggplotGrob(p), "gtable")
})

test_that("Wright overlays reject lost settings before printing and preserve a shared ruler", {
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score")
  expect_error(plot(f, "wright", person_group = "Group", person_display = "dots"), "person_group")
  expect_error(plot(f, "wright", person_group = "Group", person_fill = "fair_average"), "constant")
  expect_error(plot(f, "wright", density_overlay = TRUE, person_fill = "fair_average"), "constant")
  expect_error(plot(f, "wright", rater_display = "infit", person_fill = "fair_average"), "constant")
  ruler <- function(r) {
    p <- plot(f, "wright", person_group = "Group", fair_average = TRUE, show_notes = TRUE,
              reference_plan = data.frame(Rater = r, Criterion = "Content"))
    expect_s3_class(ggplot2::ggplotGrob(p), "gtable")
    expect_false(grepl("Each tile", p$labels$caption))
    attr(p, "mfrm_fair_average", exact = TRUE)
  }
  a <- ruler("R02")
  b <- ruler("R04")
  i <- match(a$FairAverage, b$FairAverage)
  expect_true(any(!is.na(i)))
  expect_true(all(a$Logit[!is.na(i)] < b$Logit[i[!is.na(i)]]))
})
