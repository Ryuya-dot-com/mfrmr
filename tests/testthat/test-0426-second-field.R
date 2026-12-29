test_that("a recorded scorer takes precedence over a misleading facet name", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Teacher", "RaterTask")
  names(d)[match(c("Rater", "Criterion"), names(d))] <- fs
  f <- fit_mfrm(d, "Person", fs, "Score", rating_records = list(rater = "Teacher"),
    positive_facets = "Teacher", rating_min = 1, rating_max = 4,
    direction = list(construct = "Perceived accentedness", low_label = "None", high_label = "Strong"))
  expected <- interrater_agreement(d, rater = "Teacher", context_facets = "RaterTask",
                                  categories = 1:4)$summary
  attached <- mfrm_workflow(d, "Person", fs, "Score", fit = f)
  for (fit in list(f, unserialize(serialize(attached$fit, NULL)), update(f))) {
    expect_equal(interrater_agreement(fit)$summary, expected)
    expect_setequal(summary(fit)$category_use$Rater, unique(d$Teacher))
    expect_identical(unique(.mfrm_parameter_table(fit, "raters", "model", .95)$Group), "Teacher")
  }
  expect_error(mfrm_workflow(d, "Person", fs, "Score", fit = f,
                             rater_facet = "RaterTask"), "must agree")
  expect_error(interrater_agreement(f, rater = "RaterTask"), "must agree")
  p <- plot(f, "raters")
  expect_setequal(p$data$Level, unique(d$Teacher))
  expect_true(all(p$data$Sign == 1))
  expect_match(p$labels$caption, "higher ratings")
  wr <- plot(f, "wright", highlight_raters = "R01")
  expect_setequal(attr(wr, "mfrm_wright_raters")$Element, unique(d$Teacher))
  for (type in c("raters", "category_use"))
    expect_error(plot(f, type, facet = "RaterTask"), "must agree")
  expect_error(plot(f, "wright", facet = "RaterTask", highlight_raters = "R01"), "must agree")
})

test_that("complete workflow scores survive G-study checks after weight exclusions", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  rec <- list(plan = d[c("Person", fs)], rater = "Rater", dependence = "independent",
              sharing = "random", missing = "score")
  d$Weight <- as.numeric(abs(d$Score - ave(d$Score, d$Person)) < 1.5)
  w <- mfrm_workflow(d, "Person", fs, "Score", rating_levels = 1:4)
  z <- suppressWarnings(step_mfrm_measure(w, weight = "Weight", rating_records = rec))
  a <- step_mfrm_gtheory(z)
  b <- step_mfrm_gtheory(z, g_data = d)
  expect_equal(nrow(a$gtheory$d_study), 36L)
  expect_equal(a$gtheory$d_study$Phi, b$gtheory$d_study$Phi)
  saved <- unserialize(serialize(a, NULL))
  expect_null(summary(saved)$gtheory_reason)
  expect_equal(tidy(saved, "d_study")$Phi, b$gtheory$d_study$Phi)
  expect_identical(glance(saved)$person_interval_status, "withheld")
})

test_that("recovering missing grades preserves observed marks by assignment", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  rec <- list(plan = d[c("Person", fs)], rater = "Rater", dependence = "independent",
              sharing = "random", missing = "score")
  raw <- d
  lost <- abs(d$Score - ave(d$Score, d$Person)) >= 1.5
  raw$Score[lost] <- 99L
  held <- suppressWarnings(step_mfrm_measure(
    mfrm_workflow(raw, "Person", fs, "Score", missing_codes = 99, rating_levels = 1:4),
    rating_records = rec))
  expect_null(step_mfrm_gtheory(held)$gtheory)
  ordered <- step_mfrm_gtheory(held, g_data = d)
  reversed <- step_mfrm_gtheory(held, g_data = d[nrow(d):1, ])
  expect_equal(nrow(ordered$gtheory$d_study), 36L)
  expect_equal(reversed$gtheory$d_study$Phi, ordered$gtheory$d_study$Phi)
  broken <- d
  idx <- c(which(!lost & d$Score == 1)[1L], which(!lost & d$Score == 4)[1L])
  broken$Score[idx] <- d$Score[rev(idx)]
  expect_equal(table(broken$Score), table(d$Score))
  check <- step_mfrm_gtheory(held, g_data = broken)
  expect_null(check$gtheory)
  expect_match(check$gtheory_reason, "recovered_grade_mismatch")
  expect_error(mfrm_plan_comparison(held$fit, g_data = broken, theta_points = 3L),
               "Calibration is not ready for planning")
  pilot <- transform(broken, Person = paste0("pilot-", Person))
  expect_equal(nrow(step_mfrm_gtheory(held, g_data = pilot)$gtheory$d_study), 36L)
})
