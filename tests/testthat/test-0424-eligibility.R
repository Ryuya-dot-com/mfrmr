test_that("unconverged optimizer endpoints cannot determine pass or fail", {
  d <- load_mfrmr_data("example_core")
  for (method in c("MML", "JML", "CML")) {
    w <- suppressWarnings(mfrm_analysis(d, "Person", c("Rater", "Criterion"), "Score",
      method = method, control = list(maxit = 1L), cut_scores = list(fair = 2.5)))
    expect_false(w$fit$converged)
    tab <- w$diagnostics$decisions
    expect_equal(tab$DecisionEligible, 0L)
    expect_equal(tab$PendingCount, 48L)
    expect_true(all(is.na(c(tab$PassCount, tab$PassRatePct, tab$CutLogit))))
    expect_match(tab$InferenceReason, "optimizer_not_converged")
    expect_false(grepl("cut_outside_open", tab$InferenceReason))
    # Old output could contain definite decisions even after a failed fit.
    w$diagnostics$decisions$PassCount <- 24L
    expect_equal(summary(w)$decisions, tab)
    p <- plot(w, "persons", draw = FALSE)
    expect_true(all(attr(p, "person_decisions")$Decision == "Pending"))
    expect_match(unique(p$data$DecisionSummary), "did not converge")
    expect_error(plot(w, "cut_sensitivity", draw = FALSE), "did not converge")
  }
  expect_match(render_mfrm_report(w, include_rater_cards = FALSE), "All decisions are pending")
  o <- load_mfrmr_data("example_operational")
  for (k in c(1L, 400L)) {
    op <- suppressWarnings(mfrm_analysis(o, "Person", c("Rater", "Criterion"), "Score",
      rating_min = 1, rating_max = 4, measure = list(control = list(maxit = k)),
      cut_scores = list(fair = 2.5)))
    decisions <- attr(plot(op, "persons", draw = FALSE), "person_decisions")
    expect_identical(op$fit$converged, k == 400L)
    expect_equal(sum(decisions$Decision == "Pending"), if (k == 1L) 48L else 0L)
    expect_equal(op$diagnostics$decisions$PassCount, if (k == 1L) NA_integer_ else 19L)
  }
})

test_that("unavailable decisions, cutoff probabilities and intervals keep separate denominators", {
  d <- load_mfrmr_data("example_core")
  w <- mfrm_analysis(d, "Person", c("Rater", "Criterion"), "Score",
    diagnose = list(cut_scores = list(fair = 2.5), min_obs_for_decision = 20L))
  tab <- w$diagnostics$decisions
  expect_equal(tab$DecisionEligible, 0L)
  expect_equal(tab$ModelIntervalCount, 48L)
  expect_equal(tab$Available_ModelSE, 0L)
  expect_equal(tab$EAP_WLE_Compared, 0L)
  expect_true(is.na(tab$EAP_WLE_Discordant))
  expect_true(is.na(tab$ExtremeShrinkageReversal))
  expect_match(tab$InferenceReason, "some_cutoff_probabilities_unavailable")
  expect_false(grepl("some_person_intervals_unavailable", tab$InferenceReason))
  expect_true(is.na(tab$ExpectedPersons))
  ready <- step_mfrm_diagnose(w, cut_scores = list(fair = c(2.5, 4)))
  tab <- summary(ready)$decisions
  expect_equal(tab$EAP_WLE_Compared, c(48L, 48L))
  expect_equal(tab$EAP_WLE_Discordant, c(0L, 0L))
  expect_equal(tab$Available_ModelSE, c(48L, 0L))
  expect_equal(tab$ModelIntervalCount, c(48L, 48L))
  old <- ready$fit
  old$person$WLE <- NULL
  tab <- .tidymfrm_cut_decisions(old, 2.5)
  expect_equal(tab$DecisionEligible, 48L)
  expect_equal(tab$EAP_WLE_Compared, 0L)
  expect_true(is.na(tab$EAP_WLE_Discordant))
  expect_match(tab$InferenceReason, "some_wle_comparisons_unavailable")
})

test_that("the fitted cohort and roster remain distinct in saved decisions and plots", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  roster <- d[c("Person", fs)]
  d$Score[d$Person == "P001"] <- NA_integer_
  w <- suppressWarnings(mfrm_analysis(d, "Person", fs, "Score",
    expected_design = roster, cut_scores = list(fair = 2.5)))
  tab <- w$diagnostics$decisions
  expect_equal(c(tab$ExpectedPersons, tab$ExpectedOnlyPersons, tab$UnexpectedPersons),
               c(48L, 1L, 0L))
  expect_equal(c(tab$TotalPersons, tab$DecisionEligible, tab$PendingCount), c(47L, 47L, 0L))
  expect_equal(tab$PassRatePct, 100 * tab$PassCount / 47)
  expect_match(tab$InferenceReason, "roster_person_mismatch")
  expect_equal(tab$InferenceStatus, "review_required")
  # Equal cohort sizes alone cannot detect a change in membership.
  plan <- roster[roster$Person != "P002", ]
  w <- suppressWarnings(mfrm_workflow(d, "Person", fs, "Score", fit = w$fit,
    expected_design = plan))
  w <- step_mfrm_diagnose(w, cut_scores = list(fair = 2.5))
  tab <- w$diagnostics$decisions
  expect_equal(c(tab$ExpectedPersons, tab$ExpectedOnlyPersons, tab$UnexpectedPersons),
               c(47L, 1L, 1L))
  w$diagnostics$decisions$ExpectedOnlyPersons <- NULL
  expect_equal(summary(w)$decisions, tab)
  people <- plot(w, "persons", draw = FALSE)
  cuts <- plot(w, "cut_sensitivity", cut_grid = c(2.5, 3), draw = FALSE)
  expect_equal(attr(people, "cut_table"), as.data.frame(tab))
  expect_equal(attr(cuts, "cut_table")[1L, ], as.data.frame(tab))
  expect_match(render_mfrm_report(w, include_rater_cards = FALSE), "Reconcile the roster")
})
