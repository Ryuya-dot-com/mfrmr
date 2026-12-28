test_that("saved diagnostics and updates cannot mix changed observations with a calibration", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  d$Weight <- 1
  w <- mfrm_workflow(d, "Person", fs, "Score") |>
    step_mfrm_measure(method = "JML", weight = "Weight") |>
    step_mfrm_gtheory() |>
    step_mfrm_diagnose()
  changed <- unserialize(serialize(w, NULL))
  changed$data$Score <- 5 - d$Score
  expect_error(step_mfrm_diagnose(changed), "same retained ratings")
  expect_error(update(changed), "same retained ratings")
  expect_error(summary(changed), "same retained ratings")
  wrong <- w
  wrong$data$Weight[1] <- 2
  expect_error(update(wrong), "same retained ratings")
  wrong <- w
  wrong$data$Rater[1] <- "R02"
  expect_error(augment(wrong), "same retained ratings")
  correct <- w
  correct$data$Rater <- factor(correct$data$Rater)
  correct$data$Comment <- "checked"
  expect_equal(fitted(update(correct)), fitted(w))

  remeasure <- function(x) step_mfrm_measure(x, method = "JML", weight = "Weight")
  fresh <- remeasure(changed)
  expect_null(fresh[["gtheory"]])
  expect_match(fresh$gtheory_reason, "step_mfrm_gtheory")
  obs <- step_mfrm_diagnose(fresh)$diagnostics$observations
  expect_equal(obs$Observed, changed$data$Score)
  expect_equal(sign(obs$StdResidual), sign(obs$Residual))
  expect_identical(remeasure(correct)$gtheory, w$gtheory)
  separate <- step_mfrm_gtheory(w, g_data = d)
  separate$data$Score <- changed$data$Score
  expect_identical(remeasure(separate)$gtheory, separate$gtheory)
})

test_that("reattaching a conflicting calibration cannot erase the assignment hold", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  p <- d[c("Person", fs)]
  rec <- list(plan = p, rater = "Rater", sharing = "none", dependence = "independent", missing = "none")
  fit <- fit_mfrm(d, "Person", fs, "Score", rating_records = rec)
  attach_fit <- function(x, plan = NULL)
    mfrm_workflow(d, "Person", fs, "Score", fit = x, expected_design = plan)
  conflict <- attach_fit(fit, p[-1, ])
  detached <- attach_fit(unserialize(serialize(conflict$fit, NULL)))
  expect_match(glance(detached)$person_interval_reason, "assignment_roster_conflict")
  expect_error(step_mfrm_measure(detached), "Reconcile")
  expect_error(update(detached), "saved refit design")
  expect_true(all(is.finite(confint(step_mfrm_measure(attach_fit(fit, p)), component = "person"))))

  flagged <- transform(p, Initial = TRUE)
  flagged$Initial[1] <- FALSE
  held <- attach_fit(attach_fit(fit, flagged)$fit)
  replay <- step_mfrm_measure(held, rating_records = list(plan = p[nrow(p):1, ]))
  expect_identical(replay$fit$encoding$rating_records$plan$Initial, rev(flagged$Initial))
  expect_match(glance(replay)$person_interval_reason, "selection_history_conflict")
  expect_true(all(is.na(confint(replay, component = "person"))))
  expect_error(step_mfrm_measure(held, rating_records = list(plan = transform(p, Initial = TRUE))),
               "single assignment")
})

test_that("partial record updates preserve an established selection rule", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  start <- mfrm_workflow(d, "Person", fs, "Score")
  for (rule in c("score", "quota")) {
    rec <- list(sharing = rule, missing = "none", dependence = "independent")
    if (rule == "score") rec$cutoff <- 8
    w <- step_mfrm_measure(start, rating_records = rec)
    expect_error(step_mfrm_measure(w, rating_records = list(sharing = "random")), "selection rule")
    expect_error(step_mfrm_measure(w, spec = list(rating_records = list(sharing = "unknown"))),
                 "selection rule")
    if (rule == "score") {
      expect_error(step_mfrm_measure(w, rating_records = list(cutoff = 9)), "selection rule")
      expect_equal(step_mfrm_measure(w, rating_records = list(cutoff = 8L))$fit$encoding$rating_records$cutoff, 8)
    }
    damaged <- w
    damaged$fit$encoding$rating_records$sharing <- "random"
    expect_error(step_mfrm_measure(damaged), "Reconcile")
    z <- step_mfrm_measure(w, rating_records = list(missing = "random"))
    expect_identical(z$fit$encoding$rating_records$sharing, rule)
    expect_identical(z$fit$encoding$rating_records$cutoff, rec$cutoff)
    expect_match(glance(z)$person_interval_reason, "selection_history_unverified")
  }
})
