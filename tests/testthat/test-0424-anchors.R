test_that("unknown facet names cannot silently shrink a set of requested anchors or tables", {
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  f <- fit_mfrm(d, "Person", facets, "Score")
  typo <- c("Rtaer", "Criterion", "Taks")
  expect_error(make_anchor_table(f, typo, include_person = TRUE), "Rtaer.*Taks")
  for (policy in c("error", "warn", "silent"))
    expect_error(anchor_to_baseline(d, f, "Person", facets, "Score", typo,
                                    anchor_policy = policy), "Rtaer.*Taks")
  expect_error(make_anchor_table(f, c("Rater", NA_character_)), "facet names")
  expect_error(make_anchor_table(f, c("Rater", "Rater")), "facet names")
  expect_error(fair_average_table(f, facets = typo), "Rtaer.*Taks")
  expect_error(detect_anchor_drift(list(f, f), typo), "Rtaer.*Taks")
  expect_error(detect_anchor_drift(list(f, f), "absent"), "absent")
  all <- anchor_to_baseline(d, f, "Person", facets, "Score", facets, anchor_policy = "error")
  expect_equal(as.integer(table(all$baseline_anchors$Facet)), c(4L, 4L))
  expect_equal(unname(vapply(all$fit$encoding$anchor_fixed, sum, numeric(1))), c(4, 4))
  expect_equal(nrow(make_anchor_table(f, character(), include_person = TRUE)), 48L)
  # A real baseline level that is absent from retained ratings still follows the policy.
  d$wt <- as.integer(d$Rater != "R01")
  expect_error(anchor_to_baseline(d, f, "Person", facets, "Score", "Rater",
                                  anchor_policy = "error", spec = list(weight = "wt")), "Rater/R01")
})

test_that("baseline missing marks propagate independently of the rubric representation", {
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  bounds <- fit_mfrm(d, "Person", facets, "Score", rating_min = 1, rating_max = 4, missing_codes = 0)
  levels <- fit_mfrm(d, "Person", facets, "Score", rating_levels = 1:4, missing_codes = 0)
  d$Score[1L] <- 0
  link <- function(base, ...) anchor_to_baseline(d, base, "Person", facets, "Score", "Rater",
                                                 anchor_policy = "error", ...)$fit
  expect_warning(ref <- link(bounds, missing_codes = 0), "Omitted 1")
  for (base in list(bounds, levels)) {
    expect_warning(result <- link(base), "Omitted 1")
    expect_identical(result$encoding$retained_rows, 2:768)
    expect_identical(result$encoding$row_events$Reason, "missing_code")
    expect_equal(result$encoding$anchor_fixed, ref$encoding$anchor_fixed)
    expect_equal(result$facets$Estimate, ref$facets$Estimate)
    expect_equal(result$person$Estimate, ref$person$Estimate)
    expect_equal(result$loglik, ref$loglik)
    expect_error(link(base, missing_codes = FALSE), "outside|rating_levels")
  }
  d$Score[1L] <- -9
  expect_warning(replaced <- link(bounds, spec = list(missing_codes = -9)), "Omitted 1")
  expect_equal(replaced$facets$Estimate, ref$facets$Estimate)
})

test_that("linking resolves model settings before matching and preserves explicit scoring controls", {
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  base <- fit_mfrm(d, "Person", facets, "Score")
  d$wt <- as.numeric(seq_len(nrow(d)) > 12)
  link <- function(...) anchor_to_baseline(d, base, "Person", facets, "Score", "Rater", ...)$fit
  expect_warning(direct <- link(method = "CML", model = "PCM", step_facet = "Criterion",
                                weight = "wt"), "zero weights: 12")
  expect_warning(from_list <- link(spec = list(method = "CML", model = "PCM", step_facet = "Criterion",
                                                weight = "wt")), "zero weights: 12")
  expect_identical(from_list$encoding$retained_rows, 13:768)
  expect_identical(from_list$method, "CML")
  expect_identical(from_list$model, "PCM")
  expect_equal(from_list$facets, direct$facets)
  expect_equal(from_list$steps, direct$steps)
  expect_identical(link(control = list(person_score = "WLE"))$score_method, "WLE")
  expect_error(link(method = "CML", spec = list(method = "MML")), "method")
  expect_error(link(spec = list(anchors = make_anchor_table(base))), "anchor_facets")
})

test_that("drift keeps a facet called Person distinct from the measured ID", {
  d <- load_mfrmr_data("example_core")
  d$ID <- d$Person
  d$Person <- d$Rater
  f <- fit_mfrm(d, "ID", c("Person", "Criterion"), "Score")
  out <- detect_anchor_drift(list(f, f), include_person = TRUE, independent_waves = TRUE)$table
  expect_equal(sum(out$Facet == "ID"), 48)
  expect_true(all(out$Status[out$Facet == "ID"] == "joint_person_covariance_unavailable"))
  expect_equal(sum(out$Facet == "Person"), 4)
  expect_true(all(is.finite(out$SE[out$Facet == "Person"])))
  expect_identical(names(fair_average_table(f, facets = c("Person", "ID"))$raw_by_facet),
                   c("Person", "ID"))
})

test_that("a group mean cannot be imposed on its observed subset", {
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  group <- data.frame(Facet = "Rater", Level = c("R01", "R99"), Group = "Pair", GroupValue = .25)
  expect_error(fit_mfrm(d, "Person", facets, "Score", group_anchors = group,
                        on_unmatched_anchor = "warn"), "Partially observed.*Pair")
  expect_error(fit_mfrm_testlet(d, "Person", "Rater", facets, "Score", group_anchors = group,
                                on_unmatched_anchor = "warn"), "Partially observed.*Pair")
  expect_error(mfrm_testlet_batch_fit(d, matrix(d$Score), testlet = "Rater", facets = facets,
                                      group_anchors = group, on_unmatched_anchor = "warn"),
               "Partially observed.*Pair")
})

test_that("companion models respect person anchors independently of the column name", {
  d <- load_mfrmr_data("example_core")
  d$Student <- d$Person
  d$Person <- d$Criterion
  fs <- c("Rater", "Person")
  a <- data.frame(Facet = c("Student","Rater"), Level = c("P001","R01"), Anchor = c(-.3,-.3))
  wf <- mfrm_workflow(d, "Student", fs, "Score")
  expect_warning(w <- step_mfrm_measure(wf, testlet = "Criterion", anchors = a),
                 "individual person anchors")
  expect_true(any(is.finite(w$fit$encoding$person_anchor)))
  expect_null(w[["testlet"]])
  expect_null(w[["testlet_comparison"]])
  t <- fit_mfrm_testlet(d, "Student", "Criterion", fs, "Score",
                        anchors = a[2L,,drop = FALSE], fixed_testlet_variance = 0)
  expect_error(anova(t, w$fit), "individual person anchors")
  expect_error(compare_mfrm(w$fit, t), "individual person anchors")
  b <- data.frame(Facet = "Person", Level = as.character(d$Person[1L]), Anchor = -.3)
  other <- suppressWarnings(step_mfrm_measure(wf, testlet = "Criterion", anchors = b))
  expect_false(any(is.finite(other$fit$encoding$person_anchor)))
  expect_s3_class(other[["testlet"]], "mfrm_testlet")
})
