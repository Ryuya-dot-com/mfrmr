test_that("workflows retain multi-group counts and distinguish untested groups", {
  d <- load_mfrmr_data("example_operational")
  ids <- sort(unique(d$Person))
  d$Cohort <- LETTERS[1L + (match(d$Person, ids) - 1L) %% 3L]
  judge <- as.character(d$Rater[1L])
  d <- d[d$Rater != judge | d$Cohort != "C", ]
  fs <- c("Rater", "Criterion")
  f <- fit_mfrm(d, "Person", fs, "Score", method = "MML")
  a <- analyze_dff(f,"Rater","Cohort",data=d,method="raju_welch",min_obs=3L)
  w <- mfrm_workflow(d,"Person",fs,"Score",fit=f) |>
    step_mfrm_diagnose(dff_group="Cohort",dff_method="raju_welch",dff_min_obs=3L)
  r <- summary(w)$dff_review
  expect_identical(r, summary(a)$review)
  i <- match(judge,r$Level)
  expect_match(r$Evidence[i], "C (0 ratings, 0 people)", fixed=TRUE)
  expect_match(r$NextCheck[i], "Only 2 of 3 groups")
  report <- render_mfrm_report(w,include_rater_cards=FALSE)
  expect_match(report, "C (0 ratings, 0 people)", fixed=TRUE)
  expect_match(report, "Only 2 of 3 groups")
  w$diagnostics$dff_support <- NULL
  expect_match(summary(w)$dff_review$Evidence[i], "Counts unavailable")
})
