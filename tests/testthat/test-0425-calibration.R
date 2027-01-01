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
    expect_flag(f$converged)
    expect_flag(f$readiness$ready, FALSE)
    expect_flag(any(f$local_readiness$facets$LocalReady), FALSE)
    expect_flag(all(is.finite(coef(f, "facets"))))
    expect_flag(all(is.na(c(f$facets$ModelSE, f$steps$ModelSE, f$person$ModelSE,
                            f$population$table$ModelSE, f$xi_covariance_model,
                            f$xi_covariance_sandwich))))
    expect_flag(all(is.na(confint(f))))
    expect_error(vcov(f), class = "mfrm_selection_withheld")
    expect_error(make_anchor_table(f, readiness_policy = "review"), class = "mfrm_selection_withheld")
    expect_error(mfrm_contrasts(f, list(ab = c(R01 = 1, R02 = -1)), "Rater",
                                readiness_scope = "partial"), class = "mfrm_selection_withheld")
    expect_flag(all(is.na(tidy(f)$std.error)))
    expect_flag(all(is.finite(confint(fit(method, utils::modifyList(rec, list(missing = "random")))))))
  }
  f <- fit("MML")
  for (part in c("population", "free", "steps", "person"))
    expect_flag(all(is.na(confint(f, component = part))))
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

test_that("group refits cannot undo a hold on the source observations", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  d$Form <- LETTERS[as.integer(sub("P", "", d$Person)) %% 3L + 1L]
  x <- d[-which(d$Score == 1L)[1L], ]
  fit <- function(loss) fit_mfrm(x, "Person", fs, "Score",
    rating_records = list(plan = d[c("Person", fs)], rater = "Rater", sharing = "random",
                          missing = loss, dependence = "independent"))
  ok <- fit("random")
  bad <- fit("score")
  for (m in c("mml_lrt", "cml_lrt")) for (ng in 2:3) {
    screen <- function(f, purify = FALSE) analyze_dff(f, "Rater", "Form", method = m,
      reference = if (ng == 2L) "A", focal = if (ng == 2L) "B", purify = purify)
    expect_flag(all(is.finite(screen(ok)$table$pAdj)))
    z <- screen(bad, TRUE)
    expect_flag(all(is.na(z$table$pAdj) & is.na(z$table$Flagged)))
    expect_flag(all(grepl("score_dependent_missing", z$table$InferenceReason)))
    expect_flag(z$purification$enabled, FALSE)
    if (ng == 3L) {
      expect_flag(all(is.na(z$pairwise$pAdjGlobal)))
      expect_flag(all(is.na(summary(z)$group_estimates$SE)))
    }
  }
})
