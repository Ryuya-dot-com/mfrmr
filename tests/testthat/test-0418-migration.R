test_that("One rating separates a historical Real-SE interval from the current Model-SE interval", {
  d <- load_mfrmr_data("example_core")
  i <- with(d, Person == "P001" & Rater == "R02" & Criterion == "Content")
  expect_identical(as.numeric(d$Score[i]), 2)
  d$Score[i] <- 3L
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                method = "JML", rating_min = 1, rating_max = 4)
  f$provenance <- NULL
  f$package_version <- "0.4.5"
  before <- serialize(f, NULL)
  s <- summary(f)
  expect_identical(s$migration$action, "check_intervals")
  expect_identical(s$migration$calibration_version, "0.4.5")
  expect_identical(s$migration$reader_version, as.character(packageVersion("mfrmr")))
  expect_message(default <- tidy(f), "ModelSE.*RealSE")
  r <- subset(s$facets, Facet == "Rater" & Level == "R01")
  expect_equal(r$Estimate, -.19414312935, tolerance = 1e-7)
  for (basis in c("real", "model")) {
    se <- if (basis == "real") r$RealSE else r$ModelSE
    bounds <- r$Estimate + qnorm(c(.025, .975)) * se
    expect_identical(bounds[2] > 0, basis == "real")
    z <- subset(tidy(f, se_type = basis), facet == "Rater" & term == "R01")
    expect_equal(z$std.error, se)
    expect_equal(z$interval.se, se)
    expect_equal(c(z$conf.low, z$conf.high), bounds, tolerance = 1e-12)
    expect_equal(unname(confint(f, parm = "facets", se_type = basis)["Rater:R01", ]),
                 bounds, tolerance = 1e-12)
    if (basis == "real") {
      p <- plot(f, "raters", facet = "Rater")
      a <- subset(p$data, Level == "R01")
      expect_equal(c(a$Low, a$High), bounds, tolerance = 1e-12)
    } else expect_equal(subset(default, facet == "Rater" & term == "R01"), z)
  }
  expect_identical(serialize(f, NULL), before)
  f$package_version <- NULL
  expect_identical(summary(f)$migration$calibration_version, "unknown")
  expect_message(tidy(f, "persons"), "ModelSE")
  f$control$xtreme <- NULL
  expect_identical(summary(f)$migration$action, "recover_specification")
  expect_match(summary(f)$methods_specification, "xtreme = unknown")
})

test_that("Cutoffs use raw Fair averages and separate intervals from decisions", {
  d <- load_mfrmr_data("example_core")
  d$Score[d$Person == "P001"] <- 1L
  d$Score[d$Person == "P002"] <- 4L
  base <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score",
                        rating_min = 1, rating_max = 4) |>
    step_mfrm_measure(method = "JML")
  score <- tidy(base, "persons")
  check <- is.finite(score$fair_m)
  at <- score$fair_m[which(check)[1]]
  grid <- c(1, 2.5, 4, at, at + 1e-10)
  wf <- step_mfrm_diagnose(base, cut_scores = grid)
  s <- summary(wf)
  tab <- as.data.frame(s$decisions)
  expect_equal(s$migration$min_obs_for_decision, 2L)
  expect_equal(sum(is.finite(score$conf.low) & is.finite(score$conf.high)), 46L)
  expect_true(all(tab$ModelIntervalCount == 46L & tab$FiniteMeasureCount == 46L))
  expect_equal(tab$DecisionEligible[match(c(1, 2.5, 4), tab$CutFairM)], c(46, 48, 46))
  expect_equal(tab$PassCount[tab$CutFairM == 2.5], 25)
  expect_equal(tab$ExtremeResolved[tab$CutFairM == 2.5], 2L)
  expect_true(all(tab$DecisionEligible + tab$PendingCount == 48L))
  n_pass <- vapply(tab$CutFairM, function(u) sum(score$fair_m[check] >= u) + (u > 1 && u < 4), 0)
  expect_equal(tab$PassCount, n_pass)
  expect_gt(n_pass[tab$CutFairM == at], n_pass[tab$CutFairM == at + 1e-10])
  p <- plot(wf, "cut_sensitivity", cut_grid = grid, draw = FALSE)
  expect_equal(attr(p, "cut_table", exact = TRUE), tab)
  decision_report <- render_mfrm_report(wf, include_rater_cards = FALSE)
  expect_match(decision_report, "Finite 95% model intervals: 46 of 48", fixed = TRUE)
  old <- wf
  old$diagnostics$min_obs_for_decision <- NULL
  a <- summary(old)
  expect_null(a$decisions)
  expect_identical(a$migration$action, "rediagnose")
  expect_equal(a$migration$cut_scores, sort(grid))
  expect_error(plot(old, "cut_sensitivity", draw = FALSE), "min_obs_for_decision")
  expect_error(plot(old, "persons", draw = FALSE), "min_obs_for_decision")
  legacy_report <- render_mfrm_report(old, include_rater_cards = FALSE)
  expect_match(legacy_report, "Cutoff decisions withheld")
  expect_identical(old$diagnostics$decisions, wf$diagnostics$decisions)
  again <- step_mfrm_diagnose(old, cut_scores = grid, min_obs_for_decision = 2)
  expect_equal(summary(again)$decisions, s$decisions)
})

test_that("Saved targets survive partial metadata loss and reference lines stay explicit", {
  d <- subset(load_mfrmr_data("example_core"), Criterion == "Content")
  g <- mfrm_g_study(d, "Score", facets = "Rater", d_study_grid = data.frame(Rater = 1:4),
                    method = "urgenova", target_g = .8043, target_phi = .75)
  old <- g
  old$targets <- NULL
  expect_identical(summary(old)$targets, g$targets)
  expect_identical(mfrm_d_study(old)$MeetsTargetG, g$d_study$MeetsTargetG)
  broken <- old
  broken$d_study$TargetPhi[1] <- .80
  expect_error(summary(broken), "inconsistent saved targets")
  old$d_study$TargetG <- NULL
  expect_error(summary(old), "Incomplete")
  old$d_study$TargetPhi <- NULL
  s <- summary(old)
  expect_match(s$target_note, "reference only")
  expect_identical(s$targets, c(G = .8, Phi = .8))
  expect_identical(s$d_study$MeetsTargetG, g$d_study$MeetsG80)
  p <- plot(old, view = "G")
  expect_true(all(p$data$ReferenceOnly))
  expect_true(any(grepl("reference only", attr(p, "mfrm_notes", exact = TRUE))))
  expect_false(any(plot(old, view = "G", target_g = .75)$data$ReferenceOnly))
})

test_that("Word keeps six decimal places for pass rates across a split table", {
  skip_if_not_installed("officer")
  x <- data.frame(CutFairM = 2.5, TotalPersons = 48L, DecisionEligible = 48L,
                  FiniteMeasureCount = 46L, ModelIntervalCount = 46L, ExtremeResolved = 2L,
                  PendingCount = 0L, PassCount = 25L, PassRatePct = 100*25/48, pAdj = .0001)
  writer <- mfrmr:::.mfrm_docx_writer(6L)
  doc <- writer(officer::read_docx(), "Decisions", x)
  path <- tempfile(fileext = ".docx")
  on.exit(unlink(path), add = TRUE)
  print(doc, target = path)
  text <- officer::docx_summary(officer::read_docx(path))$text
  expect_true(all(c("52.083333", "25", "< .001") %in% text))
  expect_match(mfrmr:::.tidymfrm_fmt_df_md(x, 6L), "52.083333", fixed = TRUE)
})
