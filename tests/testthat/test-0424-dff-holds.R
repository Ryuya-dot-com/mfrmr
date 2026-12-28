test_that("DFF withholds group precision with its test, including on a saved result", {
  d <- load_mfrmr_data("example_core")
  d$Form <- LETTERS[1L + as.integer(sub("P", "", d$Person)) %% 3L]
  fit <- function(...) fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", ...)
  f <- fit()
  bad <- suppressWarnings(fit(control = list(maxit = 1L)))
  expect_false(bad$converged)
  for (method in c("mml_lrt", "cml_lrt", "raju_welch", "logistic", "mh")) {
    screen <- analyze_dff(f, "Rater", "Form", method = method)
    held <- analyze_dff(f, "Rater", "Form", method = method, repeated = "withhold")
    failed <- analyze_dff(bad, "Rater", "Form", method = method)
    expect_true(all(is.finite(screen$table$pAdj)))
    expect_identical(held$pairwise$Contrast, screen$pairwise$Contrast)
    for (result in list(held, failed)) {
      expect_true(all(is.na(result$table$pAdj) & is.na(result$table$Flagged)))
      expect_true(all(is.na(result$pairwise$pAdjGlobal) & is.na(result$pairwise$OmnibusFlagged)))
      if (method != "mh") {
        expect_equal(nrow(result$group_estimates), 12L)
        expect_true(all(is.na(result$group_estimates$SE)))
        result$group_estimates$SE <- 1
        expect_true(all(is.na(summary(unserialize(serialize(result, NULL)))$group_estimates$SE)))
      }
    }
    if (method != "mh") {
      expect_true(all(is.finite(screen$group_estimates$SE)))
      expect_identical(held$group_estimates$Estimate, screen$group_estimates$Estimate)
    }
  }
})

test_that("a repeated-rating hold precedes purification for both split estimators", {
  d <- load_mfrmr_data("example_core")
  d$Form <- LETTERS[1L + as.integer(sub("P", "", d$Person)) %% 3L]
  i <- d$Rater == "R01" & d$Form == "A"
  d$Score[i] <- pmin(4L, d$Score[i] + 1L)
  fs <- c("Rater", "Criterion")
  f <- fit_mfrm(d, "Person", fs, "Score")
  for (method in c("cml_lrt", "mml_lrt")) for (ng in 2:3) {
    run <- function(repeated, purify) analyze_dff(f, "Rater", "Form", method = method,
      reference = if (ng == 2L) "A", focal = if (ng == 2L) "B", repeated = repeated, purify = purify)
    screen <- run("screen", TRUE)
    expect_true("R01" %in% screen$purification$split_elements)
    held <- run("withhold", TRUE)
    expect_identical(held$table, run("withhold", FALSE)$table)
    expect_false(held$purification$enabled)
    expect_identical(held$purification$iterations, 0L)
    expect_identical(held$purification$reason, "repeated_person_level")
    expect_null(held$purification$history)
    held$purification <- screen$purification
    expect_length(summary(held)$purification$split_elements, 0L)
    expect_false(any(grepl("Split: R01", capture.output(print(held)), fixed = TRUE)))
  }
  wf <- step_mfrm_diagnose(mfrm_workflow(d, "Person", fs, "Score", fit = f),
    dff_group = "Form", dff_method = "mml_lrt", dff_repeated = "withhold", dff_purify = TRUE)
  expect_true(all(is.na(wf$diagnostics$dff_group_estimates$SE)))
  wf$diagnostics$dff_group_estimates$SE <- 1
  wf$diagnostics$dff_settings$purification <- screen$purification
  restored <- unserialize(serialize(wf, NULL))
  expect_true(all(is.na(summary(restored)$dff_group_estimates$SE)))
  report <- render_mfrm_report(restored)
  expect_false(grepl("stepwise purification ran", report, fixed = TRUE))
  expect_match(report, "Purification withheld", fixed = TRUE)
})

test_that("DFF respects the selected groups and distinguishes unavailable tests from unflagged ones", {
  d <- subset(load_mfrmr_data("example_core"), Criterion == "Content")
  d$Form <- LETTERS[1L + as.integer(sub("P", "", d$Person)) %% 3L]
  f <- fit_mfrm(d, "Person", "Rater", "Score")
  run <- function(repeated) analyze_dff(f, "Rater", "Form", method = "cml_lrt",
    repeated = repeated, purify = TRUE)
  a <- run("screen")
  b <- run("withhold")
  expect_true(a$purification$enabled)
  expect_identical(a$table, b$table)
  expect_identical(a$group_estimates, b$group_estimates)
  expect_identical(a$purification, b$purification)
  update <- mfrmr:::.mfrm_dff_next_purify_set
  tb <- data.frame(Level = c("R01", "R02"), pValue = c(NA_real_, NA_real_), Flagged = c(NA, NA))
  expect_false(update(tb, character(), tb$Level, "", 0L)$converged)
  tb$pValue[2L] <- 0.8
  tb$Flagged[2L] <- FALSE
  expect_identical(update(tb, "R01", tb$Level, "R01", 1L)$D_next, "R01")
})

test_that("a CML split refit respects selection recorded on a different estimator", {
  d <- expand.grid(id = 1:54, r = c("A", "B"))
  d$y <- c(rep(0:2, 18), rep(rep(0:2, each = 3), 6))
  d$group <- LETTERS[1L + (d$id - 1L) %/% 18L]
  d <- d[d$r == "A" | d$id %% 3L > 0L, ]
  rec <- list(rater = "r", sharing = "score", missing = "none", dependence = "independent",
              cutoff = 1, plan = transform(d[c("id", "r")], Selected = id %% 3L > 0L, Initial = r == "A"))
  fit <- function(records) {
    expect_warning(f <- fit_mfrm(d, "id", "r", "y", method = "MML", population_sd = 1,
      rating_min = 0, rating_max = 2, rating_records = records), "Person population fixed")
    f
  }
  run <- function(f, focal = NULL) {
    analyze_dff(f, "r", "group", method = "cml_lrt", purify = TRUE,
                reference = "A", focal = focal)
  }
  screen <- run(fit(NULL))
  expect_true(any(is.finite(screen$table$pAdj)))
  selected <- fit(rec)
  for (x in list(run(selected), run(selected, "B"))) {
    expect_true(all(grepl("cml_score_selection", x$table$InferenceReason, fixed = TRUE)))
    expect_true(all(is.na(x$table$pAdj)))
    expect_false(x$purification$enabled)
    expect_true(all(is.na(x$group_estimates$SE)))
  }
  wf <- step_mfrm_diagnose(mfrm_workflow(d, "id", "r", "y", fit = selected),
    dff_group = "group", dff_method = "cml_lrt")
  wf$diagnostics$dff <- screen$table
  wf$diagnostics$dff_pairwise <- screen$pairwise
  wf$diagnostics$dff_group_estimates <- screen$group_estimates
  restored <- summary(unserialize(serialize(wf, NULL)))
  expect_true(all(grepl("cml_score_selection", restored$dff$InferenceReason, fixed = TRUE)))
  expect_true(all(is.na(restored$dff_pairwise$pAdjGlobal)))
  expect_true(all(is.na(restored$dff_group_estimates$SE)))
})

test_that("group SEs are matched by element and a local Welch failure stays local", {
  tbl <- data.frame(Level = c("R1", "R2"), InferenceStatus = c("review_required", "ready"),
                    InferenceReason = c("test_statistic_unavailable", ""))
  cells <- data.frame(Level = c("R2", "R1", "R1", "R2"), Group = c("A", "B", "A", "B"),
                      SE = c(.1, NA_real_, .3, .4))
  check <- mfrmr:::.mfrm_dff_group_estimates
  expect_identical(check(cells, tbl)$SE, c(.1, NA_real_, NA_real_, .4))
  cells$CellStatus <- c("converged", "failed", "converged", "converged")
  expect_identical(check(cells, tbl), cells)
  tbl$InferenceReason[1] <- "test_statistic_unavailable; repeated_person_level"
  expect_identical(check(cells, tbl)$SE, c(.1, NA_real_, NA_real_, .4))
})
