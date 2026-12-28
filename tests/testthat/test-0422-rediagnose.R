test_that("companion classifications follow the current cutoffs and eligibility, including on reload", {
  d <- load_mfrmr_data("example_core")
  wf <- mfrm_analysis(d, "Person", c("Rater", "Criterion"), "Score",
                      rating_min = 1, rating_max = 4, testlet = "Rater", cut_scores = 2.8)
  original <- wf$testlet_comparison
  expect_equal(original$score_summary$Changed, 1L)
  expect_match(summary(wf)$methods_specification, "Rater; readiness", fixed = TRUE)
  no_class <- function(w) {
    cmp <- summary(w)$testlet_comparison
    expect_equal(cmp$persons$Change, original$persons$Change)
    expect_null(cmp$classification)
    expect_null(cmp$score_summary$Changed)
    expect_false(any(c("FirstCategory", "SecondCategory", "DecisionChanged") %in% names(cmp$persons)))
    expect_false(any(grepl("decision flips", capture.output(print(w)), fixed = TRUE)))
  }
  edge <- step_mfrm_diagnose(wf, cut_scores = 1)
  expect_equal(edge$diagnostics$decisions$PassCount, 48L)
  expect_match(edge$testlet_comparison_reason, "common finite logit")
  no_class(edge)
  cleared <- step_mfrm_diagnose(wf, cut_scores = NULL)
  expect_null(cleared$diagnostics$decisions)
  expect_null(cleared$testlet_comparison_reason)
  no_class(cleared)
  pending <- step_mfrm_diagnose(wf, cut_scores = 2.8, min_obs_for_decision = 17L)
  expect_equal(pending$diagnostics$decisions$DecisionEligible, 0L)
  expect_match(pending$testlet_comparison_reason, "No eligible")
  no_class(pending)
  changed <- step_mfrm_diagnose(pending, cut_scores = c(1, 2.5))
  current <- changed$diagnostics$decisions$CutLogit[2]
  expect_equal(changed$testlet_comparison$classification$CutScore, current)
  expect_equal(changed$testlet_comparison$score_summary$Changed, 0L)
  expect_equal(changed$testlet_comparison, compare_mfrm(wf$fit, wf$testlet, cut_scores = current))
  expect_output(print(changed), "EAP decision flips = 0 of 48")

  old <- wf
  old$diagnostics$min_obs_for_decision <- NULL
  no_class(unserialize(serialize(old, NULL)))
  expect_equal(old$testlet_comparison, original)
  old <- wf
  old$testlet$prep$retained_data$Score[1] <- .5
  failed <- step_mfrm_diagnose(old, cut_scores = 2.5)
  expect_null(failed$testlet_comparison)
  expect_match(summary(failed)$testlet_comparison_reason, "same retained")
  expect_false(any(grepl("decision flips", capture.output(print(failed)), fixed = TRUE)))
})

test_that("testlet EAP changes omit pending decisions by person ID", {
  d <- load_mfrmr_data("example_core")[-1L, ]
  wf <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score", testlet = "Rater") |>
    step_mfrm_measure()
  wf$testlet$person <- wf$testlet$person[48:1, ]
  checked <- step_mfrm_diagnose(wf, cut_scores = c(2.5, 2.8), min_obs_for_decision = 16L)
  cmp <- checked$testlet_comparison
  expect_equal(cmp$score_summary$Comparable, 48L)
  expect_equal(cmp$classification$Comparable, c(47L, 47L))
  expect_equal(cmp$classification$Unavailable, checked$diagnostics$decisions$PendingCount)
  expect_identical(is.na(cmp$persons$DecisionChanged), cmp$persons$Person == "P001")
  expect_equal(cmp$score_summary$Changed, sum(cmp$persons$DecisionChanged, na.rm = TRUE))
  bad <- wf$testlet
  bad$readiness <- list(ready = FALSE, reason_codes = "quadrature_sensitivity_not_stable")
  held <- compare_mfrm(wf$fit, bad, cut_scores = 0, warn_constraints = FALSE)
  expect_equal(held$classification$Comparable, 0L)
  expect_true(is.na(held$classification$Changed))
  expect_true(is.na(held$score_summary$Changed))
})
