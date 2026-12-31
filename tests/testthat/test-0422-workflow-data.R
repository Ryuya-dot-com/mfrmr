test_that("the first calibration and saved reports exclude the last zero-weight bridge", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  x <- d[(d$Person <= "P024") == (d$Rater <= "R02"), ]
  x <- rbind(x, d[which(d$Person == "P001" & d$Rater == "R03")[1], ])
  x$w <- as.integer(seq_len(nrow(x)) != nrow(x))
  build <- function(fit = NULL) mfrm_workflow(x, "Person", fs, "Score",
    expected_design = x[c("Person", fs)], fit = fit)
  plan <- build()
  expect_equal(plan$connectivity$rater_linkage$n_components, 1)
  first <- suppressWarnings(step_mfrm_measure(plan, weight = "w"))
  attached <- build(first$fit)
  legacy <- first
  legacy$design_basis <- NULL
  legacy$connectivity$rater_linkage <- plan$connectivity$rater_linkage
  legacy$planned_coverage <- plan$planned_coverage
  for (a in list(first, unserialize(serialize(legacy, NULL)))) {
    s <- summary(a)
    expect_identical(s$connectivity$rater_linkage, attached$connectivity$rater_linkage)
    expect_identical(s$planned_coverage, attached$planned_coverage)
    expect_identical(s$missing_by_level, attached$missing_by_level)
    expect_equal(s$planned_coverage$ObservedCells, 384)
    expect_equal(s$planned_coverage$MissingExpectedCells, 1)
    text_report <- render_mfrm_report(a)
    expect_match(text_report, "Person-by-Rater graph: 2 connected")
    html_report <- render_mfrm_report(a, "html")
    expect_match(html_report, "1 not observed")
  }
})

test_that("G studies use the same codes across stages and keep separate inputs independent", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  d$Score[1:4] <- 0
  raw <- mfrm_workflow(d, "Person", fs, "Score")
  steps <- suppressWarnings(step_mfrm_measure(raw, missing_codes = 0)) |>
    step_mfrm_gtheory() |> step_mfrm_diagnose()
  direct <- suppressWarnings(mfrm_analysis(d, "Person", fs, "Score", missing_codes = 0))
  spec <- suppressWarnings(mfrm_analysis(d, "Person", fs, "Score", rating_min = 1, rating_max = 4,
                                          measure = list(spec = list(missing_codes = 0))))
  expect_warning(reused <- step_mfrm_gtheory(spec, g_data = d), "outside the declared rubric")
  expect_null(reused$gtheory)
  separate <- step_mfrm_gtheory(spec, g_data = transform(d, Other = Score), g_scores = "Other")
  expect_equal(separate$gtheory$n_obs, 768)
  before <- step_mfrm_gtheory(raw)
  expect_null(suppressWarnings(step_mfrm_measure(before, missing_codes = 0))$gtheory)
  old <- steps
  old$design_basis <- NULL
  old$data <- d
  old$gtheory <- before$gtheory
  old_summary <- summary(old)
  expect_null(old_summary$d_study)
  expect_match(old_summary$gtheory_reason, "Missing codes")
  expect_error(mfrm_d_study(old), "step_mfrm_gtheory")
  d$Score[1:4] <- NA
  ref <- suppressWarnings(mfrm_analysis(d, "Person", fs, "Score"))
  grid <- ref$gtheory$d_study
  expect_true(grid$MeetsTargetG[grid$Rater == 2 & grid$Criterion == 4])
  for (w in list(steps, direct, spec, step_mfrm_gtheory(old))) {
    expect_equal(w$fit$n_obs, 764L)
    expect_equal(w$gtheory$n_obs, 764L)
    expect_equal(as.data.frame(w$gtheory$d_study), as.data.frame(grid))
    expect_equal(augment(w)$.row_id, 5:768)
    expect_equal(sum(w$fit$encoding$row_events$Reason == "missing_code"), 4)
  }
})

test_that("companion fits respect code exclusions and measurement row selection", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  d$Wave <- ifelse(d$Criterion %in% unique(d$Criterion)[1:2], 1, 2)
  d$W <- 1
  d$W[5] <- 0
  d$Score[2] <- 99
  w <- suppressWarnings(mfrm_analysis(d, "Person", fs, "Score", rating_min = 1, rating_max = 4,
    testlet = "Rater", occasion = "Wave", expected_design = d[c("Person", fs)],
    measure = list(weight = "W", spec = list(missing_codes = TRUE), control = list(quad_points = 25L))))
  expect_equal(w$spec$quad_points, 25)
  expect_equal(w$fit$n_obs, 766)
  expect_equal(w$planned_coverage$MissingExpectedCells, 2)
  expect_equal(w$testlet$n_obs, 766)
  expect_equal(w$drift$model_summary$NObs, 766)
  expect_equal(w$gtheory$n_obs, 767)
  expect_equal(augment(w)$.row_id, setdiff(1:768, c(2, 5)))
})
