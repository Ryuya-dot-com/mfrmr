test_that("D7 extreme-only bridge is detected by check_mfrm_connectivity and MML readiness", {
  set.seed(41401)
  mk_block <- function(raters, persons) {
    d <- expand.grid(Person = persons, Item = c("I1", "I2"), Rater = raters, stringsAsFactors = FALSE)
    d$Score <- sample(0:3, nrow(d), replace = TRUE)
    d
  }
  d1 <- mk_block(c("R1", "R2", "R3", "R4"), paste0("P", sprintf("%02d", 1:24)))
  c1 <- check_mfrm_connectivity(d1, "Person", c("Item", "Rater"), "Score",
                                design_rank = TRUE, rating_min = 0L, rating_max = 3L)
  expect_false(c1$informative_connectivity$extreme_only_bridge)

  d7 <- rbind(
    mk_block(c("R1", "R2"), paste0("P", sprintf("%02d", 1:15))),
    mk_block(c("R3", "R4"), paste0("P", sprintf("%02d", 16:30))),
    expand.grid(Person = "P031", Item = c("I1", "I2"), Rater = c("R1", "R2", "R3", "R4"),
                Score = 3L, stringsAsFactors = FALSE)
  )
  c7 <- check_mfrm_connectivity(d7, "Person", c("Item", "Rater"), "Score",
                                design_rank = TRUE, rating_min = 0L, rating_max = 3L)
  expect_true(c7$connected)
  expect_true(c7$design_rank$full_rank)
  expect_true(c7$informative_connectivity$extreme_only_bridge)
  expect_false(c7$informative_connectivity$full_rank)
  expect_match(c7$diagnosis, "Only extreme-score persons link facet subsets")
  expect_match(paste(utils::capture.output(print(c7)), collapse = "\n"), "extreme-only bridge")

  f7 <- suppressWarnings(fit_mfrm(d7, "Person", c("Item", "Rater"), "Score",
                                  model = "RSM", method = "MML",
                                  rating_min = 0L, rating_max = 3L))
  rd7 <- summary(f7)$readiness
  expect_identical(rd7$status, "review_required")
  expect_true("population_assumption_linked" %in% rd7$reason_codes)

  ct7 <- mfrm_contrasts(f7, list(R12 = c(R1 = 1, R2 = -1), R13 = c(R1 = 1, R3 = -1)), facet = "Rater")$estimates
  expect_identical(ct7$Status[1L], "provided")
  expect_true(isTRUE(ct7$WithinPersonSupport[1L]))
  expect_false(identical(ct7$Status[2L], "provided"))
  expect_false(isTRUE(ct7$WithinPersonSupport[2L]))
})

test_that("2-group mml_lrt exposes small-sample sandwich F statistics and halo purification", {
  # Direct unit test of Hotelling F conversion vs asymptotic chi-square
  sw_small <- mfrmr:::.mfrm_dff_sandwich_omnibus(c(0, 0.5), diag(c(0.05, 0.05)), n_clusters = 20L)
  sw_asym <- mfrmr:::.mfrm_dff_sandwich_omnibus(c(0, 0.5), diag(c(0.05, 0.05)), n_clusters = NULL)
  expect_equal(sw_small$stat, sw_asym$stat, tolerance = 1e-12)
  expect_equal(sw_small$df2, 19)
  expect_gt(sw_small$p, sw_asym$p)
  expect_equal(sw_small$p, stats::pf(sw_small$stat, 1, 19, lower.tail = FALSE), tolerance = 1e-12)

  rat <- load_mfrmr_data("example_core")
  fit <- fit_mfrm(rat, "Person", c("Rater", "Criterion"), "Score", method = "MML")
  dff2 <- analyze_dff(fit, "Criterion", "Group", data = rat, method = "mml_lrt", min_obs = 5L)
  expect_true(all(c("SandwichStat", "SandwichP", "SandwichPAdj", "SandwichFlagged") %in% names(dff2$table)))
  expect_true(all(is.finite(dff2$table$SandwichP)))

  # Repeated ratings within person x Rater trigger sandwich purification in 2-group mml_lrt
  dff_pur <- analyze_dff(fit, "Rater", "Group", data = rat, method = "mml_lrt",
                         min_obs = 5L, purify = TRUE)
  expect_identical(dff_pur$purification$criterion, "sandwich")
})

test_that("estimate_bias(method = 'joint') annotates EffectivePersons and LowSupport without dropping LRT", {
  rat <- load_mfrmr_data("example_core")
  # Make R04 x Accuracy sparse (keep only 5 persons)
  p_keep <- utils::head(sort(unique(rat$Person)), 5L)
  d_sp <- rat[!(rat$Rater == "R04" & rat$Criterion == "Accuracy" & !rat$Person %in% p_keep), ]
  fit <- fit_mfrm(d_sp, "Person", c("Rater", "Criterion"), "Score", method = "MML")
  bj <- estimate_bias(fit, "Rater", "Criterion", method = "joint")
  expect_true(all(c("EffectivePersons", "LowSupport") %in% names(bj$table)))
  expect_false(is.null(bj$lrt))
  sp_row <- bj$table[bj$table$LevelA == "R04" & bj$table$LevelB == "Accuracy", ]
  expect_true(nrow(sp_row) == 1L && sp_row$EffectivePersons < 15L && isTRUE(sp_row$LowSupport))
  txt <- paste(utils::capture.output(print(summary(bj))), collapse = "\n")
  expect_match(txt, "Low-support interaction cell")
})

test_that("mfrm_contrasts readiness_scope = 'partial' recovers non-separated contrasts accurately", {
  rat <- load_mfrmr_data("example_core")
  for (sep_r in c("R01", "R04")) {
    rsep <- rat
    rsep$Score[rsep$Rater == sep_r] <- min(rsep$Score)
    fs <- suppressWarnings(fit_mfrm(rsep, "Person", c("Rater", "Criterion"), "Score",
                                    model = "RSM", method = "MML"))
    fsub <- fit_mfrm(rsep[rsep$Rater != sep_r, ], "Person", c("Rater", "Criterion"), "Score",
                     model = "RSM", method = "MML")
    cw <- list(R23 = c(R02 = 1, R03 = -1),
               S2 = stats::setNames(c(1, -1), c(sep_r, "R02")))
    cs_st <- mfrm_contrasts(fs, cw, facet = "Rater", readiness_scope = "strict")$estimates
    cs_pa <- mfrm_contrasts(fs, cw, facet = "Rater", readiness_scope = "partial")$estimates
    cs_sw <- mfrm_contrasts(fs, cw, facet = "Rater", se_type = "sandwich", readiness_scope = "partial")$estimates
    cs_rf <- mfrm_contrasts(fsub, list(R23 = c(R02 = 1, R03 = -1)), facet = "Rater")$estimates
    expect_true(startsWith(cs_st$Status[1L], "inference_not_ready"))
    expect_identical(cs_pa$Status[1L], "provided")
    expect_equal(cs_pa$Estimate[1L], cs_rf$Estimate[1L], tolerance = 1e-2)
    expect_equal(cs_pa$SE[1L], cs_rf$SE[1L], tolerance = 1e-2)
    expect_identical(cs_pa$Status[2L], "no_finite_contrast_mle")
    expect_identical(cs_sw$Status[1L], "partial_sandwich_unavailable")
  }
})

test_that("S3 consistency fixes and plot(..., type = 'anchors') work cleanly", {
  rat <- load_mfrmr_data("example_core")
  fit <- fit_mfrm(rat, "Person", c("Rater", "Criterion"), "Score", method = "MML")

  # diagnose_mfrm accepts rater_facet without criterion_facet
  dg <- diagnose_mfrm(fit, rater_facet = "Rater")
  expect_null(dg$rating_patterns$criterion_facet)
  expect_equal(nrow(dg$rating_patterns$by_rater), 4L)
  expect_true(all(is.na(dg$rating_patterns$units$MultiCriterionUnits)))

  # tidy.mfrm_testlet supports component = "population" and confint guides parm vs component
  ft <- readRDS(system.file("examples", "core-testlet.rds", package = "mfrmr"))
  tp <- tidy(ft, component = "population")
  expect_true(all(c("term", "parameter", "scale", "estimate", "std.error", "conf.low", "conf.high",
                    "inference_status", "inference_reason") %in% names(tp)))
  expect_true(all(c("PopulationMean", "PersonVariance") %in% tp$term))
  expect_error(confint(ft, component = "facets"), "uses `parm`")

  # plot(fit, type = 'anchors') errors without anchors, and shows exact sign with shifted anchors
  expect_error(plot(fit, type = "anchors"), "No anchored facet elements")
  r_est <- fit$facets[fit$facets$Facet == "Rater", ]
  # Anchor R01 0.8 logits BELOW its true severity (so positive displacement expected), R02 at fitted
  anc <- data.frame(
    Facet = "Rater", Level = c("R01", "R02"),
    Anchor = c(r_est$Estimate[r_est$Level == "R01"] - 0.8, r_est$Estimate[r_est$Level == "R02"]),
    stringsAsFactors = FALSE
  )
  fa <- fit_mfrm(rat, "Person", c("Rater", "Criterion"), "Score", anchors = anc, method = "MML")
  pa <- plot(fa, type = "anchors")
  expect_s3_class(pa, "ggplot")
  expect_gt(pa$data$Displacement[pa$data$Level == "R01"], 0.2)
  wf_a <- mfrm_workflow(rat, "Person", c("Rater", "Criterion"), "Score", fit = fa)
  expect_s3_class(plot(wf_a, type = "anchors", draw = FALSE), "ggplot")
})
