test_that("G and D studies follow their own scores and rows on read and update", {
  d <- load_mfrmr_data("example_core")
  d$Other <- d$Score
  d$W <- as.integer(d$Rater != "R02")
  rows <- d$W == 0
  start <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score")
  expect_warning(w <- step_mfrm_measure(start, method = "JML", weight = "W"), "zero weights")
  for (score in c("Score", "Other")) {
    study <- function(x) step_mfrm_gtheory(x, g_scores = score)
    saved <- unserialize(serialize(study(w), NULL))
    changed <- saved
    changed$data[[score]][rows] <- 5L - d[[score]][rows]
    expect_identical(fitted(changed), fitted(saved))
    expect_true(is.na(glance(changed)$g_coef) && is.na(glance(changed)$phi_coef))
    expect_match(summary(changed)$gtheory_reason, "step_mfrm_gtheory")
    expect_equal(nrow(tidy(changed, "g_study")), 0L)
    expect_null(tidy(changed, "d_study"))
    expect_error(mfrm_d_study(changed), "step_mfrm_gtheory")
    expect_null(update(changed)[["gtheory"]])
    fresh <- study(mfrm_workflow(changed$data, "Person", c("Rater", "Criterion"),
                                 "Score", fit = w$fit))
    expect_equal(glance(study(changed))$g_coef, glance(fresh)$g_coef)
    expect_false(isTRUE(all.equal(glance(fresh)$g_coef, glance(saved)$g_coef)))
    separate <- step_mfrm_gtheory(saved, g_data = d, g_scores = score)
    separate$data <- changed$data
    expect_equal(glance(separate)$g_coef, glance(saved)$g_coef)
  }
  only <- step_mfrm_gtheory(start, g_scores = "Other")
  only$data$Other[rows] <- 5L - d$Score[rows]
  expect_true(is.na(glance(only)$g_coef))
})

test_that("group changes invalidate only DFF and the revised screen uses current labels", {
  d <- load_mfrmr_data("example_core")
  d$W <- 1
  d$W[1L] <- 0
  screen <- function(w) step_mfrm_diagnose(w, dff_group = "Group", dff_method = "raju_welch")
  start <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score")
  expect_warning(w <- step_mfrm_measure(start, method = "JML", weight = "W"), "zero weights")
  original <- screen(w)
  changed <- unserialize(serialize(original, NULL))
  changed$data$Group[1L] <- NA
  changed$data$Note <- "checked"
  expect_identical(tidy(changed, "dff"), tidy(original, "dff"))
  changed$data$Group <- ifelse(d$Group == "A", "B", "A")
  s <- summary(changed)
  expect_null(s$dff)
  expect_null(s$dff_support)
  expect_match(s$dff_reason, "step_mfrm_diagnose")
  expect_equal(nrow(tidy(changed, "dff")), 0L)
  expect_equal(nrow(s$rater_diagnostics), 4L)
  expect_equal(augment(changed), augment(original))
  expect_match(render_mfrm_report(changed), "saved DFF groups")
  expect_equal(tidy(screen(changed), "dff")$Contrast, -tidy(original, "dff")$Contrast)
  old <- changed
  old$diagnostics[c("dff_settings", "dff_row_usage")] <- NULL
  expect_null(summary(old)$dff)
  changed$data$Group <- NULL
  expect_match(summary(changed)$dff_reason, "dff_group")
})

test_that("input row references follow excluded records without moving calibration rows", {
  d <- load_mfrmr_data("example_core")
  d$W <- 1
  d$W[1L] <- 0
  start <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score")
  expect_warning(w <- step_mfrm_measure(start, weight = "W"), "zero weights")
  saved <- step_mfrm_diagnose(w)
  for (legacy in c(FALSE, TRUE)) {
    x <- saved
    if (legacy) x$design_basis <- NULL
    x$data <- d[-1L, ]
    obs <- augment(x)
    expect_identical(obs$.row_id, seq_len(nrow(x$data)))
    expect_identical(obs$.calibration_row, which(d$W > 0))
    expect_equal(obs$Observed, x$data$Score[obs$.row_id])
    cases <- summary(x)$unexpected_top10
    expect_gt(nrow(cases), 0L)
    expect_equal(cases$.row_id, cases$.calibration_row - 1L)
    x$data <- rbind(transform(d[1:2, ], Score = NA), x$data)
    expect_identical(augment(x)$.row_id, which(!is.na(x$data$Score)))
    expect_equal(augment(x), augment(step_mfrm_diagnose(x)))
  }
})

test_that("drift and testlet audits check their own assignments independently", {
  d <- load_mfrmr_data("example_core")
  d$Wave <- 1L + (as.integer(factor(d$Person)) + as.integer(factor(d$Criterion))) %% 2L
  d$Block <- d$Rater
  start <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score",
                         occasion = "Wave", testlet = "Block")
  w <- unserialize(serialize(step_mfrm_measure(start), NULL))
  expect_gt(nrow(tidy(w, "drift")), 0L)
  expect_gt(nrow(tidy(w, "testlet")), 0L)
  x <- w
  x$data$Wave <- 3L - d$Wave
  expect_equal(nrow(tidy(x, "drift")), 0L)
  expect_match(summary(x)$drift_reason, "occasions")
  expect_equal(tidy(x, "testlet"), tidy(w, "testlet"))
  expect_equal(fitted(x), fitted(w))
  x <- w
  x$data$Block[1] <- "R02"
  expect_equal(nrow(tidy(x, "testlet")), 0L)
  expect_null(summary(x)$testlet_comparison)
  expect_match(summary(x)$testlet_reason, "blocks")
  expect_equal(tidy(x, "drift"), tidy(w, "drift"))
})

test_that("a recorded plan alone includes completely absent people in roster review", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  plan <- d[c("Person", fs)]
  records <- list(plan = plan, rater = "Rater", sharing = "random",
                  dependence = "independent", missing = "random")
  decide <- function(x) step_mfrm_diagnose(x, cut_scores = list(fair = 2.5))
  for (absent in c(FALSE, TRUE)) {
    data <- if (absent) d[d$Person != "P001", ] else d[-1L, ]
    w <- mfrm_workflow(data, "Person", fs, "Score") |>
      step_mfrm_measure(rating_records = records) |> decide()
    attached <- mfrm_workflow(data, "Person", fs, "Score", fit = w$fit,
                              expected_design = plan) |> decide()
    s <- summary(w)$decisions
    expect_equal(s, summary(attached)$decisions)
    expect_equal(s$TotalPersons, 48L - absent)
    expect_equal(s$ExpectedPersons, 48L)
    expect_equal(s$ExpectedOnlyPersons, as.integer(absent))
    expect_identical(s$InferenceStatus, if (absent) "review_required" else "ready")
    if (absent) expect_match(s$InferenceReason, "roster_person_mismatch")
    old <- w
    old$planned_coverage <- old$design_basis$roster <- NULL
    expect_equal(summary(old)$decisions, s)
  }
})
