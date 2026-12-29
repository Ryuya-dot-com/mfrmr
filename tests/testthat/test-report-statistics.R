test_that("report rounding preserves small probabilities, zeros and missing tests", {
  x <- data.frame(Estimate=c(0,.2,NA),pValue=c(.0009,.001,NA),pAdj=c(.00001,.045,NA))
  md <- format_mfrm_table(x, digits=2)
  expect_match(md, "| 0.00 | &lt; .001 | &lt; .001 |", fixed=TRUE)
  expect_match(md, "| 0.20 | .001 | .045 |", fixed=TRUE)
  expect_match(md, "| NA | NA | NA |", fixed=TRUE)
  expect_identical(x$pValue, c(.0009,.001,NA))
})

test_that("shared criteria do not obscure separate rater panels in the report opening", {
  d <- load_mfrmr_data("example_core")
  d <- d[(d$Person %in% unique(d$Person)[1:24]) == (d$Rater %in% c("R01", "R02")), ]
  w <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score")
  report <- render_mfrm_report(w, include_rater_cards = FALSE, max_unexpected = 0L)
  opening <- strsplit(report, "## Method", fixed = TRUE)[[1L]][1L]
  expect_match(opening, "graph across all facets has 1 connected subset", fixed = TRUE)
  expect_match(opening, "Person-by-Rater graph: 2 connected component", fixed = TRUE)
  expect_match(opening, "No persons are shared", fixed = TRUE)
  expect_length(gregexpr("No persons are shared", report, fixed = TRUE)[[1L]], 1L)
})

test_that("weights, signs and the scale origin survive report formatting", {
  d <- load_mfrmr_data("example_core")
  d$W <- ifelse(d$Rater=="R01",.4,1)
  fs <- c("Rater","Criterion")
  f <- fit_mfrm(d,"Person",fs,"Score",weight="W",positive_facets="Rater",
                noncenter_facet="Rater",person_score="WLE")
  wf <- step_mfrm_diagnose(mfrm_workflow(d,"Person",fs,"Score",fit=f))
  r <- render_mfrm_report(wf)
  expect_match(r,"Ratings scored**: 192 (weight sum = 76.8)",fixed=TRUE)
  expect_match(r,"Uncentered facets: Rater",fixed=TRUE)
  expect_match(r,"nonunit_observation_weights_inference_unvalidated",fixed=TRUE)
  expect_false(grepl("EAP scores shrink",r,fixed=TRUE))
  card <- render_mfrm_report(wf,rater="R01")
  expect_match(card,"LeniencyLogit",fixed=TRUE)
  expect_match(card,"weighted location is descriptive only",fixed=TRUE)
  expect_false(grepl("RankFromLeastSevere|ModelSE|RealSE",card))
  p <- plot(wf,type="raters",draw=FALSE)
  expect_match(p$labels$y,"Leniency")
  expect_true(all(is.na(p$data$RealLow)))
})

test_that("rater screening follows relative severity and excludes unresolved joint tests", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  anchored <- function(value) {
    anchor <- data.frame(Facet = "Rater", Level = "R01", Anchor = value)
    f <- fit_mfrm(d, "Person", fs, "Score", method = "JML", anchors = anchor)
    step_mfrm_diagnose(mfrm_workflow(d, "Person", fs, "Score", fit = f))
  }
  x <- anchored(0)
  y <- anchored(2)
  expect_equal(predict(x$fit), predict(y$fit), tolerance = 1e-6)
  expect_identical(x$diagnostics$raters$DiagnosticFlag, y$diagnostics$raters$DiagnosticFlag)
  expect_equal(glance(y)$flagged_raters, 0L)
  opening <- strsplit(render_mfrm_report(y), "## Method", fixed = TRUE)[[1L]][1L]
  expect_match(opening, "five or fewer finite locations", fixed = TRUE)
  expect_match(opening, "evaluable ratings", fixed = TRUE)
  expect_output(print(y), "five or fewer finite locations")
  expect_match(render_mfrm_report(y, rater = "R01"), "unweighted mean", fixed = TRUE)

  # A separated location in a six-rater panel can exceed both thresholds.
  panel <- data.frame(Estimate = c(6, rep(3, 5)), InfitMnSq = 1, InfitZSTD = 0, Sign = -1)
  flags <- function(rf) .mfrm_classify_raters(rf, "plugin", c(.7, 1.3), 2)$DiagnosticFlag
  expect_identical(flags(panel), c("Markedly Severe", rep("No flag", 5)))
  expect_identical(flags(transform(panel, Estimate = -Estimate, Sign = 1)), flags(panel))
  expect_identical(flags(transform(panel, Sign = 1))[1L], "Markedly Lenient")
  panel$InfitMnSq[1L] <- 1.4
  panel$InfitZSTD[1L] <- NA_real_
  expect_identical(flags(panel)[1L], "Outside MnSq (ZSTD Unavailable)")

  i <- with(y$fit$facets, Facet == "Rater" & Level == "R01")
  y$fit$facets$InfitMnSq[i] <- 1.4
  y$fit$facets$InfitZSTD[i] <- NA_real_
  y <- step_mfrm_diagnose(y)
  expect_equal(glance(y)$flagged_raters, 0L)
  expect_equal(glance(y)$unavailable_raters, 1L)
  expect_match(render_mfrm_report(y), "0 of 3 evaluated raters", fixed = TRUE)
})

test_that("reopening a calibration under review withholds cached tests in every report", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  f <- fit_mfrm(d, "Person", fs, "Score", method = "MML")
  w <- step_mfrm_diagnose(mfrm_workflow(d, "Person", fs, "Score", fit = f))
  expect_true(all(is.finite(summary(w)$pairwise_bias$pAdj)))
  # Simulate a change in readiness with the same estimates and fit identity.
  w$fit$converged <- FALSE
  path <- tempfile(fileext = ".rds")
  on.exit(unlink(path))
  saveRDS(w, path)
  w <- readRDS(path)
  a <- summary(w)
  pw <- a$pairwise_bias
  expect_equal(nrow(pw), 24L)
  expect_true(all(is.na(pw[c("pValue", "pAdj", "Lower95", "Upper95", "ContrastSE", "t")])))
  expect_true(all(pw$NTested == 0 & pw$InferenceReason == "optimizer_not_converged"))
  h <- a$report_tables[["Separation, strata, and fixed-effect homogeneity"]]
  expect_true(all(is.na(h$pValue) & is.na(h$HomogeneityChiSq)))
  ag <- a$report_tables[["Expected agreement and model-based kappa"]]
  expect_true(ag$Pairs == 0 && ag$ObservedPairs > 0 && is.na(ag$ModelBasedKappa))
  expect_true(all(is.na(tidy(w, "raters")$screen_flagged)))
  expect_true(is.na(glance(w)$flagged_raters))
  expect_identical(glance(w)$evaluated_raters, 0L)
  expect_output(print(w), "No evaluable rater screens")
  expect_match(format_mfrm_table(w, "bias"), "optimizer_not_converged")
  p <- plot(w, "raters", draw = FALSE)
  expect_identical(p$data$RecommendedAction, tidy(w, "raters")$action)
  expect_true(all(is.na(p$data$ScreenFlagged)))
  md <- render_mfrm_report(w, include_rater_cards = FALSE)
  expect_match(md, "0 of 24 pairwise contrasts tested")
  expect_match(md, "Withheld pairwise contrasts")
  expect_false(grepl("Top Pairwise Bias Contrasts", md, fixed = TRUE))
  expect_true(all(is.finite(w$diagnostics$bias$pairwise$pAdj)))
})

test_that("JML endpoint ratings remain in the denominator when residuals are undefined", {
  d <- load_mfrmr_data("example_core")
  d$Score[d$Person == d$Person[1L]] <- 4L
  fs <- c("Rater", "Criterion")
  f <- fit_mfrm(d, "Person", fs, "Score", method = "JML")
  base <- mfrm_workflow(d, "Person", fs, "Score", fit = f)
  w <- step_mfrm_diagnose(base)
  z <- residuals(f, type = "pearson")
  expect_identical(which(!is.finite(z)), which(d$Person == d$Person[1L]))
  obs <- augment(w)
  expect_identical(augment(base), obs)
  expect_identical(is.na(obs$UnexpectedFlag), !is.finite(z))
  expect_equal(nrow(w$diagnostics$unexpected), sum(abs(z[is.finite(z)]) >= 2))
  g <- glance(w)
  expect_equal(c(g$evaluated_ratings, g$unavailable_ratings), c(752, 16))
  expect_identical(g$unexpected_ratings, nrow(w$diagnostics$unexpected))
  expect_match(render_mfrm_report(w), "of 752 evaluable ratings")
  expect_match(render_mfrm_report(w, rater = "R01"), "of 188 evaluable ratings")
  s <- summary(diagnose_mfrm(f), top_n = 0)
  expect_equal(c(s$n_evaluated, s$n_unavailable, s$n_unexpected), c(752, 16, g$unexpected_ratings))
  # Legacy FALSE entries at nonfinite residuals are repaired without refitting.
  w$diagnostics$observations$UnexpectedFlag[!is.finite(z)] <- FALSE
  expect_identical(augment(w), obs)
  expect_identical(glance(w), g)
  # Isolate the display rule for a wholly unavailable set.
  base$fit$person$Estimate[] <- Inf
  none <- step_mfrm_diagnose(base)
  expect_true(is.na(glance(none)$unexpected_ratings))
  expect_true(is.na(summary(diagnose_mfrm(base$fit))$n_unexpected))
  expect_match(render_mfrm_report(none), "No evaluable standardized residuals")
})

test_that("rater review separates missing inputs from a negative decision", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  f <- fit_mfrm(d, "Person", fs, "Score")
  r <- f$facets$Facet == "Rater"
  f$facets$PostInfitMnSq[r] <- c(NA, 1.4, 1, 1.4)
  f$facets$PostInfitZSTD[r] <- c(2, NA, NA, 2)
  w <- step_mfrm_diagnose(mfrm_workflow(d, "Person", fs, "Score", fit = f))
  expect_identical(tidy(w, "raters")$screen_flagged, c(NA, NA, FALSE, TRUE))
  expect_identical(tidy(w, "raters")$flag[3:4], c("No fit flag (location N/A)", "Above Upper Fit Bound"))
  g <- glance(w)
  expect_identical(c(g$flagged_raters, g$evaluated_raters, g$unavailable_raters), c(1L, 2L, 2L))
  p <- plot(w, "raters", draw = FALSE)
  expect_true(any(grepl("1 of 2 evaluated raters", attr(p, "mfrm_notes"))))
  expect_identical(p$data$ScreenFlagged, c(NA, FALSE, TRUE))
  expect_match(render_mfrm_report(w, rater = "R03"), "within bounds")
  expect_match(render_mfrm_report(w, rater = "R04"), "High Infit alone")
  expect_identical(plot(w, "raters", zstd_limit = 3, draw = FALSE)$data$ScreenFlagged, c(NA, FALSE, FALSE))
  legacy <- w
  legacy$diagnostics$mnsq_range <- NULL
  legacy$diagnostics$raters$DiagnosticFlag <- "Acceptable"
  expect_warning(out <- tidy(legacy, "raters"), "Saved screening limits are incomplete")
  expect_identical(out$screen_flagged, tidy(w, "raters")$screen_flagged)
  expect_warning(old_plot <- plot(legacy, "raters", draw = FALSE), "Saved screening limits")
  expect_identical(old_plot$data$ScreenFlagged, p$data$ScreenFlagged)
  expect_null(plot(w, "raters", fit_statistic = "both", draw = FALSE)$data$ScreenFlagged)
})

test_that("custom screening limits and decisions remain recoverable from output", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  f <- fit_mfrm(d, "Person", fs, "Score", method = "MML")
  bounds <- c(.9146, 1.304)
  wf <- step_mfrm_diagnose(mfrm_workflow(d, "Person", fs, "Score", fit = f),
                           mnsq_range = bounds, zstd_limit = .918)
  expect_identical(wf$diagnostics$raters$DiagnosticFlag[2L], "Below Lower Fit Bound")
  for (report in list(render_mfrm_report(wf), render_mfrm_report(wf, rater = "R02"))) {
    expect_match(report, "[0.9146, 1.304]", fixed = TRUE)
    expect_match(report, ">= 0.918", fixed = TRUE)
    expect_match(report, "Infit MnSq = 0.91458", fixed = TRUE)
  }
  notes <- attr(plot(wf, type = "raters", draw = FALSE), "mfrm_notes")
  expect_match(notes[1L], "[0.9146, 1.304]", fixed = TRUE)
  expect_match(notes[1L], ">= 0.918", fixed = TRUE)
  near <- c(.7, .7 + .Machine$double.eps, 1.3, 1.96)
  expect_identical(as.numeric(.mfrm_screen_number(near)), near)
  expect_false(any(grepl("TAM", notes)))
})

test_that("printed probabilities, selected cutoffs and zero-row requests agree with the data", {
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML")
  diag <- diagnose_mfrm(f)
  expect_true(is.na(diag$reliability$pValue[1L]))
  p <- diag$reliability$pValue[-1L]
  expect_true(all(p > 0 & p < .001))
  out <- capture.output(print(diag))
  expect_equal(sum(grepl("< .001", out, fixed = TRUE)), length(p))
  s <- summary(diag, top_n = 0)
  expect_equal(nrow(s$unexpected), 0L)
  expect_equal(s$n_unexpected, nrow(diag$unexpected))
  expect_error(summary(diag, top_n = .5), "top_n")
  b <- estimate_bias(f)
  cut <- summary(b, p_cut = .0004, top_n = 0, digits = 1)
  expect_equal(nrow(cut$top_rows), 0L)
  expect_equal(nrow(cut$pairwise), 0L)
  expect_equal(cut$overview$Cells, nrow(b$table))
  expect_true(any(grepl("p <= 0.0004", capture.output(print(cut)), fixed = TRUE)))
  expect_error(summary(b, top_n = -1), "top_n")
  expect_error(summary(b, p_cut = c(.01, .05)), "p_cut")
  expect_error(summary(b, p_cut = 2), "p_cut")
  expect_true(is.numeric(diag$reliability$pValue))
})

test_that("agreement, common-plan scores and the focused card reuse fitted results", {
  skip_on_cran()
  ratings <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  wf <- make_core_workflow()
  plan <- data.frame(Rater = c("R01", "R02"), Criterion = c("Content", "Organization"))
  out <- summary(wf, reference_plan = plan)
  ag <- out$report_tables[["Expected agreement and model-based kappa"]]

  rows <- split(seq_len(nrow(ratings)), interaction(ratings$Person, ratings$Criterion))
  pairs <- do.call(cbind, lapply(rows, combn, m = 2L))
  probs <- predict(wf, type = "probs")
  observed <- mean(ratings$Score[pairs[1L, ]] == ratings$Score[pairs[2L, ]])
  expected <- mean(rowSums(probs[pairs[1L, ], ] * probs[pairs[2L, ], ]))
  expect_equal(ag$Pairs, ncol(pairs))
  expect_equal(ag$ExpectedExact, expected)
  expect_equal(ag$ModelBasedKappa, (observed - expected) / (1 - expected))
  expect_equal(out$metadata$calibration$PersonScoring, "EAP")
  fair <- out$report_tables[["Common-plan Fair Average"]]
  ci <- confint(wf$fit, "person")
  plan$theta <- ci[1L, 1L]
  expect_equal(fair$Lower[1L], mean(predict(wf$fit, plan, type = "response")))
  expect_true(all(fair$Lower <= fair$Estimate & fair$Estimate <= fair$Upper))

  md <- render_mfrm_report(wf, rater = "R03")
  expect_match(md, "Rater: R03", fixed = TRUE)
  expect_match(md, "Criterion halo screen", fixed = TRUE)
  expect_false(grepl("Rater: R01", md, fixed = TRUE))
  expect_error(render_mfrm_report(wf, rater = "Absent"), "known rater ID")
})

test_that("drift comparison requires a common reference and detects no change in identical data", {
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  group <- data.frame(Facet = "Rater", Level = unique(d$Rater), Group = "all", GroupValue = .75)
  fit <- fit_mfrm(d, "Person", facets, "Score", method = "JML", group_anchors = group,
                  spec = list(centering_scope = "remainder"))
  unlinked <- anchor_to_baseline(d, fit, "Person", facets, "Score", anchor_facets = "Rater")
  expect_true(all(is.na(unlinked$drift$Drift) & is.na(unlinked$drift$Flag)))
  expect_true(is.na(summary(unlinked)$n_flagged))
  reference <- data.frame(Facet = "Rater", Level = "R01")
  linked <- anchor_to_baseline(d, fit, "Person", facets, "Score", anchor_facets = "Rater",
                               drift_reference = reference)
  comparable <- linked$drift$Status == "conditional_on_baseline"
  expect_equal(sum(comparable), 3L)
  expect_equal(linked$drift$Drift[comparable], rep(0, 3), tolerance = 1e-6)
  expect_true(all(!linked$drift$Flag[comparable]))
  expect_error(anchor_to_baseline(subset(d, Rater != "R01"), fit, "Person", facets, "Score",
                                  anchor_facets = "Rater", anchor_policy = "error"), "absent")
})

test_that("assignment robustness measures preserve disconnected and parallel paths", {
  panels <- c(R1 = "A", R2 = "A", R3 = "B", R4 = "B")
  result <- lapply(0:2, function(n) {
    pair <- rbind(matrix(rep(c(1, 2), 3), ncol = 2, byrow = TRUE),
                  matrix(rep(c(3, 4), 3), ncol = 2, byrow = TRUE))
    if (n >= 1) pair[3, 2] <- 3
    if (n >= 2) pair[6, 2] <- 1
    d <- data.frame(Person = rep(1:6, each = 2), Rater = paste0("R", c(t(pair))), Score = rep(1:2, 6))
    check_mfrm_connectivity(d, "Person", "Rater", "Score",
                            rater_panels = panels)$rater_linkage$robustness
  })
  expect_equal(vapply(result, function(x) x$overview$FiedlerValue, 0), c(0, 0.1744269, 0.2907246),
               tolerance = 1e-6)
  expect_equal(vapply(result, function(x) x$panel_resistance$EffectiveResistance, 0), c(Inf, 29 / 12, 1.5))
})

test_that("multivariate report names the covariance and the reason for unavailable weights", {
  ratings <- load_mfrmr_data("example_core")
  d <- subset(ratings, Criterion %in% c("Content", "Organization"),
              select = c("Person", "Rater", "Criterion", "Score"))
  wide <- reshape(d, idvar = c("Person", "Rater"), timevar = "Criterion", direction = "wide")
  wf <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score") |>
    step_mfrm_gtheory(g_data = wide, g_facets = "Rater", g_weights = c(.6, .4),
                      g_scores = c("Score.Content", "Score.Organization"))
  out <- summary(wf)$report_tables
  eff <- out[["Effective weights at observed rating counts"]]
  expect_true(all(eff$Status[eff$Target == "Universe score"] == "non_psd_target_covariance"))
  expect_true(all(is.na(eff$EffectiveWeight[eff$Target == "Universe score"])))
  expect_equal(sum(eff$EffectiveWeight[eff$Target == "Absolute error"]), 1)
  html <- render_mfrm_report(wf, "html")
  expect_match(html, "supplied G-Study data", fixed = TRUE)
})

test_that("the sparse Fiedler solver accepts symmetric Matrix input", {
  skip_if_not_installed("RSpectra")
  d <- expand.grid(Person = 1:129, Rater = c("R1", "R2"))
  d$Score <- rep(1:2, length.out = nrow(d))
  conn <- check_mfrm_connectivity(d, "Person", "Rater", "Score", network = TRUE)
  expect_identical(conn$rater_linkage$robustness$overview$Status, "available")
  expect_equal(conn$rater_linkage$robustness$overview$FiedlerValue, 2, tolerance = 1e-8)
})

test_that("constant observed ratings do not create halo or central tendency screens", {
  d <- load_mfrmr_data("example_core")
  d$Score[d$Rater == "R04"] <- 4
  wf <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score") |>
    step_mfrm_measure(method = "JML_jeffreys") |> step_mfrm_diagnose()
  screen <- .mfrm_rater_card(wf, "R04", "Criterion", 3L)$tables
  expect_true(all(screen[["Central tendency screen"]]$Status == "no_observed_score_variation"))
  expect_true(all(screen[["Criterion halo screen"]]$Status == "no_observed_score_variation"))
  expect_true(all(is.na(screen[["Criterion halo screen"]]$ResidualCorrelation)))
})
