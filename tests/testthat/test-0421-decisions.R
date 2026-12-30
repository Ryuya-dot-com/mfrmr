test_that("a failed REML fit cannot recommend a cheap plan through any saved projection", {
  d <- expand.grid(Person = 1:8, Rater = 1:4)
  d$Score <- with(d, Person + .5 * Rater + 1e-5 * ((Person * Rater) %% 5))
  # Optimizers can take different paths near a residual variance of zero.
  fit <- function(x) mfrm_g_study(x, "Score", facets = "Rater", method = "reml",
                                  d_study_grid = data.frame(Rater = 1:2))
  near <- suppressWarnings(fit(d))
  if (!isTRUE(near$converged)) {
    expect_equal(nrow(near$recommended_for_phi), 0L)
    expect_true(all(is.na(near$d_study$MeetsTargetG)))
  }
  d$Score <- with(d, Person + .5 * Rater + .25 * ((Person * Rater) %% 5))
  g <- fit(d)
  expect_equal(g$recommended_for_phi$Rater, 1)
  # Mimic the old result with numeric estimates, stale flags and a failed optimizer.
  g$converged <- FALSE
  old <- unserialize(serialize(g, NULL))
  expect_equal(nrow(summary(old)$recommended_for_phi), 0L)
  expect_equal(nrow(summary(old)$recommended_for_g), 0L)
  expect_true(is.na(glance(old)$Phi))
  expect_output(print(old), "convergence not established")
  explicit <- mfrm_d_study(old, plan = d)
  expect_true(is.na(explicit$PairG))
  for (z in list(explicit, summary(old)$d_study, as.data.frame(old, component = "d_study"),
                 tidy(old, "d_study"), mfrm_d_study(old))) {
    expect_true(all(is.na(z$MeetsTargetG) & is.na(z$MeetsTargetPhi)))
    expect_true(all(is.na(z$MeetsG80) & is.na(z$MeetsPhi80)))
  }
  z <- mfrm_d_study(old, d_interval = "mls")
  expect_true(all(z$PhiDecision == "Unavailable" & is.na(z$GLower)))
  expect_true(all(is.na(plot(old, view = "Phi")$data$Coefficient)))
})

test_that("future REML intervals use pilot mean squares, with distinct individual and joint evidence", {
  d <- load_mfrmr_data("example_core")
  f <- c("Rater", "Criterion")
  grid <- data.frame(Rater = c(1, 2, 4, 8), Criterion = c(4, 4, 4, 2))
  g <- mfrm_g_study(d, "Score", facets = f, method = "reml", d_study_grid = grid)
  a <- mfrm_d_study(mfrm_g_study(d, "Score", facets = f, method = "anova"), grid)
  for (m in c("mls", "mean_square_region")) {
    z <- mfrm_d_study(g, d_interval = m)
    expect_equal(z[names(g$d_study)], g$d_study)
    for (key in c("G", "Phi")) {
      ci <- as.data.frame(confint(a, parm = key, method = m, assumption = "normal"))
      expect_equal(z[[paste0(key, "Lower")]], ci$Lower, tolerance = 1e-7)
      expect_equal(z[[paste0(key, "Upper")]], ci$Upper, tolerance = 1e-7)
    }
  }
  ci <- confint(g, component = "coefficients")
  z <- mfrm_d_study(g, d_interval = "mls")
  expect_equal(c(z$PhiLower[3], z$PhiUpper[3]), unname(ci["Phi", ]))
  expect_true(z$MeetsTargetPhi[3])
  expect_equal(z$PhiDecision[3], "Uncertain")
  expect_error(mfrm_d_study(g, d_interval = "mls", plan = d), "count grid")
  expect_error(mfrm_d_study(g, d_interval = "mls", weights = 1), "Refit")
  expect_error(mfrm_d_study(g, d_interval = "abc"), "d_interval")
  expect_error(mfrm_d_study(g, d_interval = "mls", d_level = 1), "d_level")
  expect_error(mfrm_g_study(d, "Score", facets = f, d_interval = "mls"), "balanced ANOVA")
  sparse <- mfrm_g_study(d[-1, ], "Score", facets = f, method = "reml", d_study_grid = grid)
  z <- mfrm_d_study(sparse, d_interval = "mls")
  expect_true(all(z$GDecision == "Unavailable" & is.na(z$PhiUpper)))
  expect_match(z$GIntervalStatus[1], "balanced crossing")
})

test_that("the same number of ratings need not give the same absolute decision", {
  # Population components in the 0.4.20 confirmation study.
  r <- c(8, 4, 22, 23)
  t <- c(2, 4, 2, 2)
  tab <- data.frame(G = 1 / (1 + .16/r + .09/t + .25/(r*t)),
                    Phi = 1 / (1 + .41/r + .45/t + .29/(r*t)))
  expect_equal(round(tab$Phi[3], 2), .80)
  tab$GLower <- tab$GUpper <- tab$G
  tab$PhiLower <- c(.6, .8, .75, NA)
  tab$PhiUpper <- c(.80, .9, .79999999, NA)
  tab$IntervalMethod <- "mls"
  tab$GIntervalStatus <- tab$PhiIntervalStatus <- "test"
  z <- mfrmr:::.mfrm_apply_d_targets(tab, c(G = .80, Phi = .80))
  expect_identical(z$MeetsTargetPhi, c(FALSE, TRUE, FALSE, TRUE))
  expect_true(all(z$MeetsTargetG))
  expect_equal(z$PhiDecision, c("Uncertain", "Supported", "Below", "Unavailable"))
})

test_that("interval decisions survive workflow, rendering and display-only target changes", {
  d <- load_mfrmr_data("example_core")
  d <- subset(d, Criterion == "Content")
  w <- step_mfrm_gtheory(mfrm_workflow(d, "Person", "Rater", "Score"),
    g_method = "reml", d_interval = "mls", d_level = .90,
    d_study_grid = data.frame(Rater = c(1, 2, 4, 8)))
  saved <- unserialize(serialize(w, NULL))
  z <- mfrm_d_study(saved)
  expect_equal(z$PhiDecision, tidy(saved, "d_study")$PhiDecision)
  expect_equal(z$PhiLower, saved$gtheory$d_study$PhiLower)
  expect_equal(z$IntervalLevel, rep(.90, 4))
  p <- plot(saved, type = "dstudy", view = "Phi", target_phi = 0)
  expect_true(all(p$data$Decision == "Supported"))
  expect_equal(p$data$Upper, z$PhiUpper)
  expect_equal(saved$gtheory$targets[["Phi"]], .80)
  interval_report <- render_mfrm_report(saved, include_rater_cards = FALSE)
  expect_match(interval_report, "Interval evidence for Phi")
  expect_silent(ggplot2::ggplot_build(plot(saved, type = "dstudy_frontier")))
})
