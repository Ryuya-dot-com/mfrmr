test_that("the rating threshold changes the Holm family on the same calibration", {
  d <- load_mfrmr_data("example_bias")
  b <- d$Rater == "R01" & d$Group == "B"
  d <- d[!b | d$Person %in% unique(d$Person[b])[1:2], ]
  expect_equal(nrow(d), 344L)
  w <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score",
                     rater_facet = "Rater", rating_min = 1, rating_max = 4) |>
    step_mfrm_measure(method = "MML")
  screen <- function(...) step_mfrm_diagnose(w, dff_group = "Group", dff_method = "raju_welch", ...)
  current <- screen()
  saved <- screen(dff_min_obs = 2L)
  now <- summary(current)
  old <- summary(saved)
  e <- now$dff_eligibility
  i <- match("R01", e$Level)
  expect_equal(c(e$ObsFocal[i], e$PersonsFocal[i]), c(8L, 2L))
  expect_true(e$RepeatedWithinPerson[i])
  expect_equal(e$Reason[i], "below_min_obs")
  expect_false(now$dff_screening$InAdjustment[i])
  expect_true(old$dff_screening$InAdjustment[i])
  expect_equal(c(old$dff_overview$MinObs, now$dff_overview$MinObs), c(2L, 10L))
  expect_equal(c(old$dff_overview$AdjustmentN, now$dff_overview$AdjustmentN), c(4L, 3L))
  expect_equal(c(old$dff_overview$SmallGroupLevels, now$dff_overview$SmallGroupLevels), c(1L, 0L))
  expect_identical(summary(w)$migration$action, "read")
  expect_identical(old$migration$action, "read")
  expect_equal(c(old$migration$dff_min_obs, now$migration$dff_min_obs), c(2L, 10L))
  expect_match(old$methods_specification, "min_obs = 2")
  plot_data <- plot(current, "dff_review", draw = FALSE)$data
  expect_equal(plot_data$PersonsFocal[plot_data$Level == "R01"], 2L)
  expect_equal(plot_data$Decision[plot_data$Level == "R01"], "Excluded")

  # Reconstruct the Holm step-down calculation, independently of p.adjust().
  for (t in list(old$dff, now$dff)) {
    k <- order(t$pValue)
    expect_equal(t$pAdj[k], pmin(1, cummax(rev(seq_along(k)) * t$pValue[k])), tolerance = 1e-12)
  }
  j <- match(now$dff$Level, old$dff$Level)
  expect_equal(now$dff$pValue, old$dff$pValue[j], tolerance = 1e-12)
  expect_equal(old$dff$pAdj[old$dff$Level == "R03"], 1)
  expect_lt(now$dff$pAdj[now$dff$Level == "R03"], 1)

  # A saved vector of group levels cannot identify the original group column.
  partial <- saved
  partial$diagnostics$dff_settings[c("group", "p_adjust")] <- NULL
  overview <- summary(partial)$dff_overview
  expect_equal(nrow(overview), 1L)
  expect_true(is.na(overview$Group) && is.na(overview$AdjustmentN))
  expect_equal(overview$MinObs, 2L)
  expect_error(plot(partial, "dff_review", draw = FALSE), "Rerun DFF")
  expect_error(plot(partial, "wright", rater_display = "dff", draw = FALSE), "Rerun DFF")

  # The 0.3.2 workflow saved only the table, including ratings and decisions.
  saved$diagnostics[c("dff_settings", "dff_eligibility", "dff_support", "dff_row_usage",
                      "split_dff_audited")] <- NULL
  legacy <- summary(saved)
  expect_identical(legacy$migration$action, "rediagnose")
  expect_true(is.na(legacy$migration$dff_min_obs))
  expect_true(is.na(legacy$migration$dff_adjustment))
  expect_identical(legacy$dff$pAdj, old$dff$pAdj)
  expect_true(all(is.na(legacy$dff_overview[c("MinObs", "AdjustmentN", "ElementsExcluded",
                                             "SinglePersonLevels", "SmallGroupLevels")])))
  expect_true(all(is.na(legacy$dff_screening$InAdjustment)))
  expect_match(legacy$dff_review$Evidence[i], "8 ratings, person count unavailable")
  expect_match(legacy$methods_specification, "Rerun DFF screening")
  expect_false(grepl("min_obs =|holm adjustment|using default", legacy$methods_specification))
  expect_error(plot(saved, "dff_review", draw = FALSE), "Rerun DFF")
  expect_error(plot(saved, "dff_contrast", draw = FALSE), "Rerun DFF")
})
