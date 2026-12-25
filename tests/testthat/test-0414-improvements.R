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
  expect_match(c7$diagnosis, "Only [0-9]+ of [0-9]+ extreme persons link facet subsets")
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
  expect_match(pa$labels$caption, "Only 2 anchors")
  expect_match(attr(pa, "mfrm_notes"), "Only 2 anchors")

  # 1 anchor emits the 1-anchor caption caution
  fa1 <- fit_mfrm(rat, "Person", c("Rater", "Criterion"), "Score",
                  anchors = anc[1L, , drop = FALSE], method = "MML")
  pa1 <- plot(fa1, type = "anchors")
  expect_match(pa1$labels$caption, "Only 1 anchor")
  expect_match(attr(pa1, "mfrm_notes"), "Only 1 anchor")

  # 3 anchors emit no 1-2 anchor caution caption
  anc3 <- data.frame(
    Facet = "Rater", Level = c("R01", "R02", "R03"),
    Anchor = c(r_est$Estimate[r_est$Level == "R01"] - 0.8,
               r_est$Estimate[r_est$Level == "R02"],
               r_est$Estimate[r_est$Level == "R03"]),
    stringsAsFactors = FALSE
  )
  fa3 <- fit_mfrm(rat, "Person", c("Rater", "Criterion"), "Score", anchors = anc3, method = "MML")
  pa3 <- plot(fa3, type = "anchors")
  expect_null(pa3$labels$caption)
  expect_false(grepl("Only [12] anchor", attr(pa3, "mfrm_notes")))

  wf_a <- mfrm_workflow(rat, "Person", c("Rater", "Criterion"), "Score", fit = fa)
  expect_s3_class(plot(wf_a, type = "anchors", draw = FALSE), "ggplot")
})

test_that("Separated-element bridge (all-min R1 linking disjoint R2 and R3) is withheld", {
  set.seed(41402)
  mk <- function(rater, persons) {
    d <- expand.grid(Person = persons, Criterion = c("C1", "C2"), Rater = rater,
                     stringsAsFactors = FALSE)
    d$Score <- sample(0:3, nrow(d), replace = TRUE)
    d
  }
  p_g1 <- paste0("P", sprintf("%02d", 1:16))
  p_g2 <- paste0("P", sprintf("%02d", 17:32))
  d_br <- rbind(
    mk("R2", p_g1),
    mk("R3", p_g2),
    expand.grid(Person = c(p_g1, p_g2), Criterion = c("C1", "C2"), Rater = "R1",
                Score = 0L, stringsAsFactors = FALSE)
  )
  c_br <- check_mfrm_connectivity(d_br, "Person", c("Criterion", "Rater"), "Score",
                                  design_rank = TRUE, rating_min = 0L, rating_max = 3L)
  expect_true(c_br$connected)
  expect_true(c_br$design_rank$full_rank)
  expect_true(c_br$informative_connectivity$extreme_only_bridge)
  expect_true("Rater:R1" %in% c_br$informative_connectivity$extreme_facet_levels)
  expect_match(c_br$diagnosis, "Rater:R1")
  expect_match(paste(utils::capture.output(print(c_br)), collapse = "\n"), "extreme-only bridge")

  f_br <- suppressWarnings(fit_mfrm(d_br, "Person", c("Criterion", "Rater"), "Score",
                                    model = "RSM", method = "MML",
                                    rating_min = 0L, rating_max = 3L))
  rd_br <- summary(f_br)$readiness
  expect_true("population_assumption_linked" %in% rd_br$reason_codes)

  ct_br <- mfrm_contrasts(f_br, list(R23 = c(R2 = 1, R3 = -1)),
                          facet = "Rater", readiness_scope = "partial")$estimates
  expect_identical(ct_br$Status[1L], "inference_not_ready/population_assumption_linked")
  expect_false(isTRUE(ct_br$WithinPersonSupport[1L]))
  expect_true(is.na(ct_br$Estimate[1L]))

  # D5: all-min R1 with connected R2, R3, R4 stays full-rank on remaining levels (not extreme-only bridge)
  d5 <- rbind(
    expand.grid(Person = paste0("P", sprintf("%02d", 1:20)), Criterion = c("C1", "C2"),
                Rater = c("R2", "R3", "R4"), stringsAsFactors = FALSE),
    expand.grid(Person = paste0("P", sprintf("%02d", 1:20)), Criterion = c("C1", "C2"),
                Rater = "R1", stringsAsFactors = FALSE)
  )
  d5$Score <- sample(0:3, nrow(d5), replace = TRUE)
  d5$Score[d5$Rater == "R1"] <- 0L
  c5 <- check_mfrm_connectivity(d5, "Person", c("Criterion", "Rater"), "Score",
                                design_rank = TRUE, rating_min = 0L, rating_max = 3L)
  expect_false(c5$informative_connectivity$extreme_only_bridge)
  expect_true("Rater:R1" %in% c5$informative_connectivity$extreme_facet_levels)
  f5 <- suppressWarnings(fit_mfrm(d5, "Person", c("Criterion", "Rater"), "Score",
                                  model = "RSM", method = "MML",
                                  rating_min = 0L, rating_max = 3L))
  expect_false("population_assumption_linked" %in% summary(f5)$readiness$reason_codes)
})

test_that("Bell-McCaffrey / HTZ group-cluster scaling reflects unbalanced small groups", {
  # Unbalanced (8, 60) gives much smaller df2 and larger se_adj than balanced (34, 34)
  V <- diag(c(0.10, 0.02))
  unbal <- mfrmr:::.mfrm_dff_sandwich_omnibus(c(0, 0.5), V, group_clusters = c(8, 60), n_clusters = 68)
  bal <- mfrmr:::.mfrm_dff_sandwich_omnibus(c(0, 0.5), V, group_clusters = c(34, 34), n_clusters = 68)
  expect_lt(unbal$df2, bal$df2)
  expect_lt(unbal$df2, 15)
  expect_gt(unbal$se_adj, bal$se_adj)
  expect_gt(unbal$p, bal$p)
  expect_equal(unbal$p, 2 * stats::pt(-abs(0.5 / unbal$se_adj), df = unbal$df2), tolerance = 1e-12)

  # 3-group HTZ scaling
  mg_unbal <- mfrmr:::.mfrm_dff_sandwich_omnibus(c(0, 0.3, -0.2), diag(c(0.12, 0.04, 0.04)),
                                                 group_clusters = c(8, 30, 30), n_clusters = 68)
  mg_bal <- mfrmr:::.mfrm_dff_sandwich_omnibus(c(0, 0.3, -0.2), diag(c(0.12, 0.04, 0.04)),
                                               group_clusters = c(23, 23, 22), n_clusters = 68)
  expect_lt(mg_unbal$df2, mg_bal$df2)
  expect_gt(mg_unbal$p, mg_bal$p)

  # Strict permutation / reference-group invariance with non-diagonal covariance
  est3 <- c(0.15, -0.25, 0.40)
  V3 <- matrix(c(0.14, 0.02, 0.01,
                 0.02, 0.06, -0.01,
                 0.01, -0.01, 0.03), 3L, 3L)
  gc3 <- c(8, 20, 60)
  base3 <- mfrmr:::.mfrm_dff_sandwich_omnibus(est3, V3, group_clusters = gc3, n_clusters = 88)
  for (perm in list(c(3L, 1L, 2L), c(2L, 3L, 1L), c(3L, 2L, 1L))) {
    p3 <- mfrmr:::.mfrm_dff_sandwich_omnibus(est3[perm], V3[perm, perm, drop = FALSE],
                                             group_clusters = gc3[perm], n_clusters = 88)
    expect_equal(p3$stat, base3$stat, tolerance = 1e-12)
    expect_equal(p3$df2, base3$df2, tolerance = 1e-12)
    expect_equal(p3$p, base3$p, tolerance = 1e-12)
  }
})
