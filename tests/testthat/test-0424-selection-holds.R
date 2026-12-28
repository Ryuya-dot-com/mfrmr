test_that("recorded first-score selection follows the conditional calibration", {
  # Four copies of each pair before removing the second ratings above the cutoff.
  all_pairs <- expand.grid(id = 1:36, r = c("A", "B"))
  all_pairs$y <- c(rep(0:2, 12), rep(rep(0:2, each = 3), 4))
  d <- all_pairs[all_pairs$r == "A" | all_pairs$id %% 3 > 0, ]
  plan <- transform(d[c("id", "r")], Selected = id %% 3 > 0, Initial = r == "A")
  rec <- list(rater = "r", plan = plan, sharing = "score", cutoff = 1,
              missing = "none", dependence = "independent")
  fit <- function(data, records)
    fit_mfrm(data, "id", "r", "y", method = "CML", rating_min = 0, rating_max = 2,
             rating_records = records)
  rule <- list(assignment = "random", sharing = "score", probability = c(1, 1, 0),
               ledger = transform(d[d$r == "A", ], Selected = id %% 3 > 0))
  random <- list(assignment = "random", sharing = "random")
  gap <- function(x, s = NULL, ...)
    mfrm_contrasts(x, list(ab = c(A = 1, B = -1)), "r", selection = s, ...)

  f <- fit(d, rec)
  expect_true(f$converged)
  expect_false(f$readiness$ready)
  expect_identical(f$readiness$reason_codes, "cml_score_selection")
  expect_false(any(f$local_readiness$facets$LocalReady))
  expect_true(all(f$facets$ElementStatus == "review_required"))
  expect_true(all(is.finite(f$facets$Estimate)))
  expect_identical(f$person_intervals$status, "withheld")
  expect_true(all(is.na(c(f$facets$ModelSE, f$steps$ModelSE, f$person$ModelSE))))
  expect_error(gap(f), class = "mfrm_selection_withheld")
  expect_error(gap(f, rule), class = "mfrm_selection_withheld")
  expect_error(gap(f, random), class = "mfrm_selection_withheld")
  expect_error(gap(f, readiness_scope = "partial"), class = "mfrm_selection_withheld")
  expect_error(gap(f, leave_one_out = "person"), class = "mfrm_selection_withheld")
  expect_error(vcov(f), class = "mfrm_selection_withheld")
  expect_true(all(is.na(c(f$xi_covariance_model, f$step_covariance_model, f$covariance_model$r))))
  for (part in c("facets", "steps", "free", "person"))
    expect_true(all(is.na(confint(f, component = part))))
  expect_true(all(is.na(confint(f, se_type = "profile"))))
  expect_identical(attr(confint(f), "reason_code"), "cml_score_selection")
  expect_true(all(is.na(tidy(f)$std.error)))
  expect_true(all(tidy(f)$inference_reason == "cml_score_selection"))
  expect_true(all(is.na(export_facets_tables(f, format = "list")[[1L]][["Model S.E."]])))
  expect_error(make_anchor_table(f), "cml_score_selection")
  z <- score_mfrm_bundle(mfrm_calibration_bundle(f, "selected"), d, cut_scores = list(logit = 0))
  expect_true(all(is.na(z$scores$SE) & is.na(z$scores$Category)))
  saved <- unserialize(serialize(f, NULL))
  expect_error(gap(saved), class = "mfrm_selection_withheld")
  expect_error(gap(update(saved)), class = "mfrm_selection_withheld")
  saved$encoding$cml_selection_hold <- NULL
  expect_error(confint(saved), class = "mfrm_selection_withheld")

  quota <- rec
  quota$sharing <- "quota"
  quota$cutoff <- NULL
  expect_identical(fit(d, quota)$readiness$reason_codes, "cml_quota_selection")
  # No rule is inferred from observed ratings. The misapplied unguarded
  # contrast excludes zero here despite equal counts for all original pairs.
  plain <- fit(d, NULL)
  expect_gt(gap(plain)$estimates$Lower, 0)
  flat <- rule
  flat$probability <- rep(.5, 3)
  expect_identical(gap(plain, flat)$estimates$SelectionStatus, "candidate")
  # Complete initial marks can support an observed-data MML comparison.
  m <- suppressWarnings(fit_mfrm(d, "id", "r", "y", method = "MML", population_sd = 1,
                                  rating_min = 0, rating_max = 2, rating_records = rec))
  expect_identical(gap(m, rule)$estimates$SelectionStatus, "candidate")
  expect_error(gap(m, random), class = "mfrm_selection_withheld")
  expect_error(gap(m, flat), class = "mfrm_selection_withheld")
  # Both raters gave the same score to person 1, so a value check alone fails.
  changed <- rule
  changed$ledger$r[1] <- "B"
  expect_error(gap(m, changed), class = "mfrm_selection_withheld")

  rec$plan <- transform(all_pairs[c("id", "r")], Selected = TRUE, Initial = r == "A")
  rec$cutoff <- 2
  always <- fit(all_pairs, rec)
  expect_true(always$readiness$ready)
  expect_equal(confint(always), confint(fit(all_pairs, NULL)))
  expect_equal(gap(always)$estimates$Estimate, 0, tolerance = 1e-7)
  quota$plan <- rec$plan
  expect_true(fit(all_pairs, quota)$readiness$ready)
})
