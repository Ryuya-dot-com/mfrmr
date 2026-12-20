endpoint_ratings <- function(end = 2L, w = .025) {
  d <- expand.grid(Person = 1:16, Rater = 1:2, Criterion = 1:3)
  d$Score <- 2L + (d$Person + d$Rater * d$Criterion) %% 4L
  target <- d$Rater == 1 & d$Criterion == 2
  d <- d[!target | d$Person <= 4L, ]
  target <- d$Rater == 1 & d$Criterion == 2
  d$Score[target] <- end
  d$Weight <- ifelse(target, w, 1)
  d
}

endpoint_fit <- function(d) {
  fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = "PCM",
    step_facet = "Criterion", method = "JML", rating_min = 2, rating_max = 5,
    weight = "Weight", bias_facets = c("Rater", "Criterion"), category_policy = "preserve")
}

test_that("local endpoints require a finite root on the original weighted rubric", {
  for (end in c(2L, 5L)) for (w in c(.01, .025, .02500025, 1)) {
    d <- endpoint_ratings(end, w)
    f <- endpoint_fit(d)
    b <- estimate_bias(f, "Rater", "Criterion")
    x <- subset(b$table, LevelA == "1" & LevelB == "2")
    built <- subset(f$local_bias, LevelA == "1" & LevelB == "2")
    expect_equal(x$ActiveRows, 4)
    expect_equal(x$ObsCount, 4*w)
    expect_equal(c(x$MinPossibleScore, x$ObsScore, x$MaxPossibleScore), 4*w*c(2, end, 5))
    expect_equal(x$Endpoint, if (end == 2) "minimum" else "maximum")
    expect_equal(x$ScoreAdjustment, if (end == 2) .3 else -.3)
    expect_equal(x$AdjustedScore, x$ObsScore + x$ScoreAdjustment)
    expect_equal(x$UnusedCellCategories, if (end == 2) "3, 4, 5" else "2, 3, 4")
    expect_equal(x$UnusedLadderCategories, "")
    expect_identical(x$CellStatus, built$CellStatus)
    expect_equal(x$BiasSize, built$BiasEstimate)
    expect_identical(x$InferenceReason, built$InferenceReason)
    expect_equal(x$pValue, built$pValue)
    affected <- subset(b$pairwise, TargetLevel == "1" & (Context1 == "2" | Context2 == "2"))
    expect_equal(nrow(affected), 2L)
    expect_equal(is.finite(affected$Contrast), rep(w > .025, 2L))
    expect_true(all(is.finite(subset(b$pairwise, TargetLevel == "1" & Context1 == "1" & Context2 == "3")$Contrast)))
    if (w <= .025) {
      expect_equal(x$CellStatus, "adjusted_score_not_interior")
      expect_match(x$InferenceReason, "nonunit_observation_weights")
      expect_true(all(is.na(x[c("BiasSize", "TargetMeasure", "BiasSE", "t", "pValue", "pAdj")])))
      expect_true(all(is.na(affected[c("ContrastSE", "df", "t", "pValue", "pAdj")])))
      expect_true(all(grepl(x$CellStatus, affected$InferenceReason, fixed = TRUE)))
    } else {
      expect_equal(x$CellStatus, "converged")
      expect_true(is.finite(x$BiasSize))
      expect_identical(is.finite(x$pValue), w == 1)
      ix <- d$Rater == 1 & d$Criterion == 2
      prob <- predict(f, newdata = d[ix, ], type = "probs")
      k <- 0:3
      score <- function(delta) {
        lp <- sweep(log(prob), 2L, delta*k, "-")
        mass <- exp(lp - apply(lp, 1L, max))
        sum(w * drop((mass / rowSums(mass)) %*% k)) - (x$AdjustedScore - x$MinPossibleScore)
      }
      expect_equal(x$BiasSize, uniroot(score, c(-40, 40), tol = 1e-10)$root, tolerance = 1e-6)
    }
  }
})

test_that("finite corrections crossing expectation are flagged without changing estimates", {
  for (end in c(2L, 5L)) {
    f <- endpoint_fit(endpoint_ratings(end, .03))
    b <- estimate_bias(f, "Rater", "Criterion")
    x <- subset(b$table, LevelA == "1" & LevelB == "2")
    expect_true(x$CrossedExpected)
    expect_equal(x$CellStatus, "converged")
    expect_true((x$ObsScore-x$ExpScore)*(x$AdjustedScore-x$ExpScore) < 0)
    expect_equal(x$BiasSize, subset(f$local_bias, CrossedExpected)$BiasEstimate)
    expect_identical(b$table, estimate_bias(f, "Rater", "Criterion", endpoint_adjustment = "fixed")$table)
    expect_equal(sum(b$pairwise$CrossedExpected), 2L)
    expect_equal(sum(b$pairwise$CrossedExpected1), 1L)
    expect_equal(sum(b$pairwise$CrossedExpected2), 1L)
    expect_true(all(is.na(b$pairwise$pAdj)))
    expect_match(paste(capture.output(print(b)), collapse = " "), "crossed the expected score")
    for (type in c("forest", "pairwise")) {
      expect_message(p <- plot(b, type = type), "crossed the expected score")
      expect_true(any(grepl("check correction", p$data$Label, fixed = TRUE)))
      expect_null(p$labels$caption)
      expect_true(any(grepl("crossed the expected score", attr(p, "mfrm_notes"))))
    }
    expect_warning(
      dff <- analyze_dff(f, facet = "Rater", group = "Criterion", method = "raju_welch",
                         focal = "2", min_obs = 1L),
      "Excluded 32 ratings from 16 persons"
    )
    expect_true(subset(dff$table, Level == "1")$FocalCrossedExpected)
    alt <- estimate_bias(f, "Rater", "Criterion", endpoint_adjustment = "facets")
    y <- subset(alt$table, LevelA == "1" & LevelB == "2")
    expect_equal(abs(y$ScoreAdjustment), .015)
    expect_false(y$CrossedExpected)
    expect_equal(sign(y$BiasSize), -sign(x$BiasSize))
    expect_true(all(is.na(alt$table$pValue)))
    expect_true(is.null(f$encoding$facets_endpoint))
  }
})

test_that("FACETS adjustment uses the minimum of active weights within each cell", {
  d <- endpoint_ratings(2, 1)
  ix <- d$Rater == 1 & d$Criterion == 2
  d$Weight[ix] <- c(0, .25, .5, 2)
  d$Weight[which(!ix)[1]] <- .01
  expect_warning(f <- endpoint_fit(d), "zero weights: 1")
  a <- estimate_bias(f, "Rater", "Criterion", endpoint_adjustment = "facets")
  x <- subset(a$table, LevelA == "1" & LevelB == "2")
  expect_equal(x$MinActiveWeight, .25)
  expect_equal(x$ActiveRows, 3)
  expect_equal(x$ScoreAdjustment, .125)
  expect_equal(x$AdjustmentRule, "half_minimum_cell_weight")
  expect_equal(a$endpoint_adjustment, "facets")
  expect_true(all(a$table$ScoreAdjustment[a$table$Endpoint == "none"] == 0))
  expect_error(estimate_bias(f, method = "joint", endpoint_adjustment = "facets"), "only to local")
  expect_error(estimate_bias(f, endpoint_adjustment = "other"), "arg")
  f <- endpoint_fit(endpoint_ratings(5, 2))
  b <- estimate_bias(f, endpoint_adjustment = "facets")
  expect_equal(subset(b$table, LevelA == "1" & LevelB == "2")$ScoreAdjustment, -1)
  old <- estimate_bias(f)
  old$table$CrossedExpected <- NULL
  old$pairwise$CrossedExpected <- old$pairwise$CrossedExpected1 <- old$pairwise$CrossedExpected2 <- NULL
  expect_s3_class(summary(old), "summary.mfrm_bias")
  expect_s3_class(suppressMessages(plot(old)), "ggplot")
})

test_that("Excel reports the selected adjustment and marks affected contexts", {
  skip_on_cran()
  skip_if_not_installed("openxlsx")
  f <- endpoint_fit(endpoint_ratings(2, .03))
  for (rule in c("fixed", "facets")) {
    path <- export_facets_tables(f, endpoint_adjustment = rule)
    on.exit(unlink(path), add = TRUE)
    read <- function(n) openxlsx::read.xlsx(path, n, startRow = 3L, check.names = FALSE, sep.names = " ")
    cells <- read(2L)
    x <- cells[cells[["Target element"]] == "1" & cells[["Context"]] == "2", ]
    expect_equal(x[["Minimum active weight"]], .03)
    expect_equal(x[["Signed adjustment"]], if (rule == "fixed") .3 else .015)
    expect_identical(x[["Correction crossed expected score"]], rule == "fixed")
    pairs <- read(3L)
    expect_equal(sum(pairs[["Correction crossed expected score 1"]]), as.integer(rule == "fixed"))
    expect_equal(sum(pairs[["Correction crossed expected score 2"]]), as.integer(rule == "fixed"))
  }
})

test_that("missing local measures propagate to Excel, plots and group contrasts", {
  f <- endpoint_fit(endpoint_ratings())
  b <- estimate_bias(f, "Rater", "Criterion")
  expect_message(p <- plot(b), "adjusted_score_not_interior")
  expect_null(p$labels$caption)
  expect_message(noted <- plot(b, show_notes = TRUE), "adjusted_score_not_interior")
  expect_match(noted$labels$caption, "adjusted_score_not_interior")
  expect_no_warning(
    dff <- analyze_dff(f, facet = "Rater", group = "Criterion", method = "raju_welch",
                       reference = "1", focal = "2", min_obs = 1L)
  )
  r <- subset(dff$table, Level == "1")
  expect_equal(r$FocalCellStatus, "adjusted_score_not_interior")
  expect_equal(r$ReferenceCellStatus, "converged")
  expect_true(is.na(r$Contrast) && is.na(r$Flagged))
  expect_match(r$InferenceReason, r$FocalCellStatus, fixed = TRUE)

  skip_if_not_installed("openxlsx")
  path <- export_facets_tables(f, interaction_facets = c("Rater", "Criterion"))
  on.exit(unlink(path), add = TRUE)
  read <- function(sheet) openxlsx::read.xlsx(path, sheet, startRow = 3L, check.names = FALSE, sep.names = " ")
  cells <- read(2L)
  r <- cells[cells[["Cell status"]] == "adjusted_score_not_interior", ]
  expect_equal(nrow(r), 1L)
  expect_equal(r[["Active rating rows"]], 4)
  expect_equal(r[["Tests in facet pair"]], 0)
  expect_equal(r[["Adjusted weighted score"]], r[["Maximum possible weighted score"]])
  expect_true(all(is.na(r[c("Bias Size", "Local target measure", "Prob. (unadjusted)", "pAdj (holm)")])))
  expect_equal(r[["Unused categories in cell"]], "3, 4, 5")
  pairs <- read(3L)
  expect_equal(pairs[["Active rating rows 1"]], b$pairwise$ActiveRows1)
  expect_equal(pairs[["Active rating rows 2"]], b$pairwise$ActiveRows2)
  expect_equal(pairs[["Weight sum 1"]], b$pairwise$Obs1)
  expect_equal(pairs[["Weight sum 2"]], b$pairwise$Obs2)
  expect_true(all(is.na(pairs[["Lower 95% (unadjusted)"]]) & is.na(pairs[["Upper 95% (unadjusted)"]])))
  affected <- pairs[is.na(pairs[["Target Contrast"]]), ]
  expect_equal(nrow(affected), 2L)
  expect_true(all(grepl("adjusted_score_not_interior", affected$Reason)))
})

test_that("local and ladder-wide category omissions have different scopes", {
  d <- endpoint_ratings()
  d$Score[d$Criterion == 2 & d$Score == 5] <- 4L
  f <- suppressWarnings(endpoint_fit(d))
  b <- estimate_bias(f, "Rater", "Criterion")
  x <- subset(b$table, LevelA == "1" & LevelB == "2")
  expect_equal(x$UnusedCellCategories, "3, 4, 5")
  expect_equal(x$UnusedLadderCategories, "2 [5]")
  expect_true(all(b$table$UnusedLadderCategories[b$table$LevelB != "2"] == ""))
})

test_that("all-withheld cells retain the screening denominator and have empty plots", {
  d <- expand.grid(Person = 1:4, Rater = 1:2, Criterion = 1:2)
  d$Score <- ifelse(d$Rater == d$Criterion, 3L, 0L)
  d$Weight <- .025
  f <- suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "JML",
    weight = "Weight", rating_min = 0, rating_max = 3, category_policy = "preserve"))
  b <- estimate_bias(f, "Rater", "Criterion")
  expect_equal(b$summary$Cells, 4L)
  expect_equal(b$summary$EstimatedCells, 0L)
  expect_equal(b$summary$UnavailableCells, 4L)
  expect_true(all(b$table$NTested == 0L) && all(b$pairwise$NTested == 0L))
  expect_true(any(grepl("No local tests were available", summary(b)$notes)))
  expect_identical(b$summary$MaxAbsBias, NA_real_)
  expect_identical(b$summary$RMSBias, NA_real_)
  overview <- summary(b)$overview
  expect_identical(overview$MeanAbsBias, NA_real_)
  expect_identical(overview$MaxAbsBias, NA_real_)
  for (type in c("forest", "pairwise")) {
    expect_message(p <- plot(b, type = type), "No estimable")
    expect_null(p$labels$title)
    expect_null(p$labels$caption)
    expect_true(any(grepl("adjusted_score_not_interior", attr(p, "mfrm_notes"))))
    expect_no_warning(ggplot2::ggplot_build(p))
  }
  b$pairwise <- NULL
  expect_message(p <- plot(b, type = "pairwise"), "No pairwise contrasts available")
  expect_null(p$labels$title)
  expect_null(p$labels$caption)
  expect_true("No pairwise contrasts available" %in% attr(p, "mfrm_notes"))
})

test_that("mixed GPCM ladders check the sufficient statistic for the fitted slope formula", {
  d <- expand.grid(Person = 1:12, Rater = 1:2, Task = 1:2, Criterion = 1:2)
  d$Score <- ifelse(d$Criterion == 1L, 0L, 2L) + (d$Person + d$Rater + d$Task) %% 2L
  target <- d$Rater == 1 & d$Task == 1
  d$Score[target] <- ifelse(d$Criterion[target] == 1L, 0L, 2L)
  f <- suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Task", "Criterion"), "Score", model = "PCM",
    step_facet = "Criterion", method = "JML", category_support = data.frame(Level = 1:2, Min = c(0,2), Max = c(1,3))))
  # Supply known slopes to the native fixed-calibration calculation.
  # A high slope on the 2..3 ladder raises the minimum slope-weighted total.
  st <- .mfrm_fit_state(f)
  slope <- ifelse(st$enc$step_group0 == 0L, 1, 3)
  cell <- mfrm_cpp_fast_bias_pairwise(st$enc, st$theta, st$theta_exclude, st$beta_list,
    st$step_cum, 0L, 1L, TRUE, slope)$cells[[1L]]
  i <- which(cell$level_a == 0 & cell$level_b == 0)
  expect_equal(cell$endpoint[i], "minimum")
  expect_true(cell$min_score[i] < cell$adjusted_score[i] && cell$adjusted_score[i] < cell$max_score[i])
  expect_equal(cell$status[i], "adjusted_slope_score_not_interior")
  expect_true(is.na(cell$bias_est[i]))
  flat <- estimate_bias(f, "Rater", "Task")$table
  expect_equal(subset(flat, LevelA == "1" & LevelB == "1")$CellStatus, "converged")
})
