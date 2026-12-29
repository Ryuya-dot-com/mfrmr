test_that("companion models retain the observation process without discarding point estimates", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  plan <- d[c("Person", fs)]
  d$Wave <- 1L + (as.integer(factor(d$Person)) + as.integer(factor(d$Criterion))) %% 2L
  x <- d[-which(d$Score == 1)[1L], ]
  workflow <- function(missing, dependence = "independent") {
    rec <- list(plan = plan, rater = "Rater", missing = missing, sharing = "random",
                dependence = dependence)
    mfrm_analysis(x, "Person", fs, "Score", testlet = "Rater", occasion = "Wave",
                  cut_scores = list(fair = 2.5), measure = list(rating_records = rec))
  }
  ok <- workflow("random")
  lost <- unserialize(serialize(suppressWarnings(workflow("score")), NULL))
  expect_false(lost$fit$readiness$ready)
  for (engine in c("drift", "testlet")) {
    expect_null(lost[[engine]])
    expect_match(lost[[paste0(engine, "_reason")]], "score_dependent_missing")
    lost[[engine]] <- ok[[engine]]
  }
  lost$testlet_comparison <- ok$testlet_comparison
  refreshed <- .tidymfrm_refresh(lost)
  expect_null(refreshed[["testlet"]])
  expect_null(refreshed[["drift"]])
  expect_null(refreshed[["testlet_comparison"]])
  held <- unserialize(serialize(workflow("random", "halo"), NULL))
  reason <- "local_dependence"
  for (key in c("testlet", "drift")) {
    z <- held[[key]]
    expect_identical(glance(z)$inference_ready, key == "testlet")
    expect_identical(glance(z)$person_interval_status, "withheld")
    expect_identical(glance(z)$person_interval_reason, reason)
    expect_output(print(z), reason)
    expect_output(print(summary(z)), reason)
    expect_identical(glance(ok[[key]])$person_interval_status, "conditional")
    p <- tidy(z, "persons")
    q <- tidy(ok[[key]], "persons")
    expect_equal(p$estimate, q$estimate)
    expect_true(all(is.finite(q$std.error) & is.finite(q$conf.low) & is.finite(q$conf.high)))
    expect_true(all(is.na(p$std.error) & is.na(p$conf.low) & is.na(p$conf.high)))
    expect_true(all(p$inference_status == "withheld" & p$inference_reason == reason))
    if (key == "testlet") expect_equal(tidy(z), tidy(ok[[key]]))
  }
  expect_true(held$drift$checks$NumericalReady)
  expect_identical(glance(held$drift)$record_issue, reason)
  expect_true(glance(ok$drift)$inference_ready)
  expect_equal(tidy(held$drift)$estimate, tidy(ok$drift)$estimate)
  expect_true(all(is.na(held$drift$severity_table$FlaggedDrift)))
  expect_true(all(is.na(held$drift$rater_drift_table$Flagged)))
  expect_true(all(tidy(held$drift)$inference_reason == reason))
  expect_match(summary(held$drift)$methods_specification, "local_dependence")
  expect_match(plot(held$drift)$labels$caption, "halo")
  expect_true(all(is.finite(confint(ok$drift, "contrasts")$Lower)))
  for (type in c("total", "conditional")) {
    expect_true(all(is.na(vcov(held$drift, type))))
    for (part in c("severity", "contrasts", "steps", "facets", "population", "drift_sd"))
      expect_true(all(is.na(confint(held$drift, part, se_type = type)$Lower)))
  }
  expect_true(all(is.na(predict(held$drift)$ThetaPSD)))
  expect_true(all(is.finite(predict(ok$drift)$ThetaPSD)))
  expect_true(all(is.na(held$testlet$person$FairLower) & is.na(held$testlet$person$FairUpper)))
  pair <- held$testlet_comparison$persons
  expect_equal(nrow(pair), 48L)
  expect_true(all(!pair$Comparable & is.na(pair$FirstSD) & is.na(pair$SecondSD)))
  expect_true(all(ok$testlet_comparison$persons$Comparable))
  expect_true(all(is.finite(ok$testlet_comparison$persons$SecondSD)))
  expect_identical(held$testlet_comparison$comparison_basis$person_record_hold, reason)
  wave <- d[d$Person %in% c("P001", "P002"), ]
  wave$Person <- paste0("new-", wave$Person)
  for (nd in list(NULL, wave)) {
    fair <- predict(held$testlet, nd, type = "fair_score", level = 0.90)
    expect_equal(fair$Estimate, predict(ok$testlet, nd, type = "fair_score")$Estimate)
    expect_true(all(is.finite(fair$Estimate) & is.na(fair$Lower) & is.na(fair$Upper)))
    decision <- function(w) predict(w$testlet, nd, type = "decision", cut_scores = list(logit = 0))
    b <- decision(held)
    expect_true(all(is.finite(b$Estimate) & is.na(b$PassProb) & is.na(b$Decision) & is.na(b$Category)))
    expect_true(all(is.finite(decision(ok)$PassProb)))
    expect_equal(attr(b, "summary")$DecisionEligible, 0L)
  }
  frozen <- function(w) {
    bundle <- unserialize(serialize(mfrm_calibration_bundle(w$testlet, "saved"), NULL))
    score_mfrm_bundle(bundle, wave, "Rater", list(logit = 0))
  }
  batch <- frozen(held)
  expect_equal(batch$scores$Estimate, frozen(ok)$scores$Estimate)
  expect_true(all(is.finite(batch$scores$Estimate) & is.na(batch$scores$SE) & is.na(batch$scores$Category)))
  expect_true(all(!batch$influence$Comparable & is.na(batch$influence$DecisionChanged)))
  expect_identical(batch$manifest[["scoring_person_record_hold"]], reason)
  expect_match(render_mfrm_report(batch), reason)
  # Old saved workflows may contain an unrestricted secondary fit and comparison.
  held$testlet <- ok$testlet
  held$testlet_comparison <- ok$testlet_comparison
  held$drift <- ok$drift
  restored <- .tidymfrm_refresh(held)
  expect_true(all(is.na(restored$drift$person_table$ThetaPSD)))
  expect_true(all(is.na(restored$drift$severity_table$ChangeSE)))
  expect_true(all(is.na(restored$drift$rater_drift_table$Flagged)))
  expect_true(all(is.na(restored$testlet$person$SD)))
  expect_false(any(restored$testlet_comparison$persons$Comparable))
  expect_error(frozen(restored), "changed since fitting")
})

test_that("reattaching a conflicting plan retains coverage but cannot re-enable intervals", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  plan <- d[c("Person", fs)]
  rec <- list(plan = plan, rater = "Rater", sharing = "random",
              dependence = "independent", missing = "none")
  f <- fit_mfrm(d, "Person", fs, "Score", rating_records = rec)
  attach <- function(plan, fit = f) mfrm_workflow(d, "Person", fs, "Score", fit = fit, expected_design = plan)
  first <- attach(plan[nrow(plan):1L, ])
  expect_true(all(is.finite(confint(first, component = "person"))))
  bad <- attach(plan[-1L, ])
  expect_equal(bad$planned_coverage$UnexpectedObservedCells, 1L)
  expect_true(all(is.na(confint(bad, component = "person"))))
  expect_true(all(is.na(predict(bad, type = "wle")$SE)))
  expect_match(glance(bad)$person_interval_reason, "assignment_roster_conflict")
  expect_true(all(is.finite(f$person$ModelSE)))
  # A stale workflow must be checked even if retained rows have not changed.
  first$spec$expected_design <- plan[-1L, ]
  expect_true(all(is.na(confint(first, component = "person"))))
  expect_true(all(is.na(predict(first, type = "wle")$SE)))
  new <- attach(plan[-1L, ], fit_mfrm(d, "Person", fs, "Score"))
  expect_true(all(is.na(new$fit$person$ModelSE)))
  expect_match(glance(new)$person_interval_reason, "unplanned_ratings")
})

test_that("partial record updates retain omitted assumptions and the assignment plan", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  plan <- d[c("Person", fs)]
  rec <- list(plan = plan, missing = "score", dependence = "independent")
  w <- mfrm_analysis(d[-1L, ], "Person", fs, "Score", measure = list(rating_records = rec))
  z <- step_mfrm_measure(w, rating_records = list(sharing = "random"))
  expect_identical(z$fit$encoding$rating_records$plan, plan)
  expect_match(glance(z)$person_interval_reason, "score_dependent_missing")
  expect_true(all(is.na(confint(z, component = "person"))))
  corrected <- step_mfrm_measure(z, spec = list(rating_records = list(missing = "random")))
  expect_identical(glance(corrected)$person_interval_status, "conditional")
  expect_true(all(is.finite(confint(corrected, component = "person"))))
  expect_error(step_mfrm_measure(z, rating_records = list(sharing = "random", sharing = "score")), "named")
  expect_error(step_mfrm_measure(z, rating_records = list(missing = NULL)), "explicit values")
})
