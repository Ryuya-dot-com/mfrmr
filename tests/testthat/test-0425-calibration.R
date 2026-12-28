test_that("informative loss constrains the entire free calibration across methods", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  x <- d[-which(d$Score == 1)[1], ]
  rec <- list(plan = d[c("Person", fs)], rater = "Rater", sharing = "random",
              missing = "score", dependence = "independent")
  fit <- function(method, records = rec)
    fit_mfrm(x, "Person", fs, "Score", method = method, rating_records = records)
  for (method in c("MML", "JML", "JML_jeffreys", "CML")) {
    f <- fit(method)
    expect_true(f$converged)
    expect_false(f$readiness$ready)
    expect_false(any(f$local_readiness$facets$LocalReady))
    expect_true(all(is.finite(coef(f, "facets"))))
    expect_true(all(is.na(c(f$facets$ModelSE, f$steps$ModelSE, f$person$ModelSE,
                            f$population$table$ModelSE, f$xi_covariance_model,
                            f$xi_covariance_sandwich))))
    expect_true(all(is.na(confint(f))))
    expect_error(vcov(f), class = "mfrm_selection_withheld")
    expect_error(make_anchor_table(f, readiness_policy = "review"), class = "mfrm_selection_withheld")
    expect_error(mfrm_contrasts(f, list(ab = c(R01 = 1, R02 = -1)), "Rater",
                                readiness_scope = "partial"), class = "mfrm_selection_withheld")
    expect_true(all(is.na(tidy(f)$std.error)))
    expect_true(all(is.finite(confint(fit(method, utils::modifyList(rec, list(missing = "random")))))))
  }
  f <- fit("MML")
  for (part in c("population", "free", "steps", "person"))
    expect_true(all(is.na(confint(f, component = part))))
  expect_true(all(is.na(confint(f, se_type = "profile"))))
  expect_error(vcov(f, se_type = "sandwich"), class = "mfrm_selection_withheld")
  fair <- fair_average_table(f, reference_plan = unique(d[fs]), fair_se = TRUE)$reference_scores
  expect_true(all(is.finite(fair$Estimate) & fair$Status == "descriptive_only" &
                  is.na(fair$Lower) & is.na(fair$Upper)))
  expect_false(update(f)$readiness$ready)
  f$encoding$observation_hold <- NULL
  expect_error(confint(f), class = "mfrm_selection_withheld")
  expect_false(fit("MML", list(missing = "score"))$readiness$ready)
})
