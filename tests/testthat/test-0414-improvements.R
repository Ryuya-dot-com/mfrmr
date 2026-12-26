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

test_that("Contrast-space group-count correction reflects unbalanced small groups", {
  # Unbalanced (8, 60) gives much smaller df2 and larger se_adj than balanced (34, 34)
  V <- diag(c(0.10, 0.02))
  unbal <- mfrmr:::.mfrm_dff_sandwich_omnibus(c(0, 0.5), V, group_clusters = c(8, 60), n_clusters = 68)
  bal <- mfrmr:::.mfrm_dff_sandwich_omnibus(c(0, 0.5), V, group_clusters = c(34, 34), n_clusters = 68)
  expect_lt(unbal$df2, bal$df2)
  expect_lt(unbal$df2, 15)
  expect_gt(unbal$se_adj, bal$se_adj)
  expect_gt(unbal$p, bal$p)
  expect_equal(unbal$p, 2 * stats::pt(-abs(0.5 / unbal$se_adj), df = unbal$df2), tolerance = 1e-12)

  # 3-group working F reference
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

  # Direct guard: any 1-person group returns NA (never falls back to chi-square/n_clusters)
  one_p <- mfrmr:::.mfrm_dff_sandwich_omnibus(c(0, 0.8), diag(c(0.01, 0.02)),
                                              group_clusters = c(1, 60), n_clusters = 61)
  expect_true(is.na(one_p$p) && is.na(one_p$stat) && is.na(one_p$df2) && is.na(one_p$f_stat))
})

test_that("1-person DFF groups are withheld, 2-4 person groups warn, and F/t df columns match p-values", {
  set.seed(41409)
  sim_g <- function(grp_vec, n_items = 4L, n_raters = 3L) {
    ps <- paste0("P", sprintf("%02d", seq_along(grp_vec)))
    th <- stats::setNames(rnorm(length(ps), 0, 1), ps)
    d <- expand.grid(Person = ps, Item = paste0("I", seq_len(n_items)),
                     Rater = paste0("R", seq_len(n_raters)), stringsAsFactors = FALSE)
    d$Group <- grp_vec[match(d$Person, ps)]
    ie <- stats::setNames(seq(-0.3, 0.3, length.out = n_items), paste0("I", seq_len(n_items)))
    re <- stats::setNames(seq(-0.2, 0.2, length.out = n_raters), paste0("R", seq_len(n_raters)))
    eta <- th[d$Person] - ie[d$Item] - re[d$Rater]
    st <- c(-0.7, 0.0, 0.7)
    d$Score <- vapply(eta, function(e) {
      lp <- c(0, e - st[1], 2 * e - sum(st[1:2]), 3 * e - sum(st))
      pr <- exp(lp - max(lp)); pr <- pr / sum(pr)
      sample(0:3, 1L, prob = pr)
    }, integer(1))
    d
  }

  # 1 vs 20 (min_obs = 10 satisfied via 12 ratings from P01)
  d1 <- sim_g(c("G1", rep("G2", 20L)))
  f1 <- fit_mfrm(d1, "Person", c("Item", "Rater"), "Score", model = "RSM", method = "MML",
                 rating_min = 0L, rating_max = 3L)
  dr1 <- analyze_dff(f1, "Item", "Group", data = d1, method = "mml_lrt", min_obs = 1L)
  expect_true(all(dr1$table$InferenceStatus == "review_required"))
  expect_true(all(grepl("single_person_group", dr1$table$InferenceReason, fixed = TRUE)))
  expect_true(all(is.na(dr1$table$SandwichP) & is.na(dr1$table$pValue)))
  expect_true(all(c("SandwichF", "SandwichDf1", "SandwichDf2") %in% names(dr1$table)))
  s1 <- summary(dr1)
  expect_gt(s1$overview$SinglePersonLevels, 0L)
  expect_match(paste(utils::capture.output(print(dr1)), collapse = "\n"), "Single-person group")

  # purify = TRUE must NOT split elements with single-person groups
  dr1_pur <- analyze_dff(f1, "Item", "Group", data = d1, method = "mml_lrt", min_obs = 1L, purify = TRUE)
  expect_length(dr1_pur$purification$split_elements, 0L)

  # Multi-group 1 vs 15 vs 15
  d1m <- sim_g(c("G1", rep("G2", 15L), rep("G3", 15L)))
  f1m <- fit_mfrm(d1m, "Person", c("Item", "Rater"), "Score", model = "RSM", method = "MML",
                  rating_min = 0L, rating_max = 3L)
  dr1m <- analyze_dff(f1m, "Item", "Group", data = d1m, method = "mml_lrt", min_obs = 1L)
  expect_true(all(dr1m$table$InferenceStatus == "review_required"))
  expect_true(all(grepl("single_person_group", dr1m$table$InferenceReason, fixed = TRUE)))
  expect_true(all(is.na(dr1m$table$SandwichP)))
  expect_true(all(c("SandwichF", "SandwichDf1", "SandwichDf2") %in% names(dr1m$table)))
  expect_true("SandwichDf" %in% names(dr1m$pairwise))
  # G2 vs G3 pairwise rows also stay withheld because omnibus model readiness includes single_person_group
  pw_g1 <- dr1m$pairwise[dr1m$pairwise$ReferenceGroup == "G1" | dr1m$pairwise$FocalGroup == "G1", ]
  expect_true(all(is.na(pw_g1$SandwichP)))

  # 3 vs 15 vs 15: SmallGroupLevels > 0, caution printed, exact F/t identities
  d3 <- sim_g(c(rep("G1", 3L), rep("G2", 15L), rep("G3", 15L)))
  f3 <- fit_mfrm(d3, "Person", c("Item", "Rater"), "Score", model = "RSM", method = "MML",
                 rating_min = 0L, rating_max = 3L)
  dr3 <- analyze_dff(f3, "Item", "Group", data = d3, method = "mml_lrt", min_obs = 1L)
  s3 <- summary(dr3)
  expect_gt(s3$overview$SmallGroupLevels, 0L)
  expect_match(paste(utils::capture.output(print(dr3)), collapse = "\n"), "Small group \\(2-4 persons\\)")
  ok_o <- is.finite(dr3$table$SandwichP)
  expect_true(any(ok_o))
  expect_equal(stats::pf(dr3$table$SandwichF[ok_o], dr3$table$SandwichDf1[ok_o],
                         dr3$table$SandwichDf2[ok_o], lower.tail = FALSE),
               dr3$table$SandwichP[ok_o], tolerance = 1e-12)
  ok_pw <- is.finite(dr3$pairwise$SandwichP)
  expect_true(any(ok_pw))
  expect_equal(2 * stats::pt(-abs(dr3$pairwise$Contrast[ok_pw] / dr3$pairwise$SandwichSE[ok_pw]),
                             df = dr3$pairwise$SandwichDf[ok_pw]),
               dr3$pairwise$SandwichP[ok_pw], tolerance = 1e-12)
})

test_that("coef() avoids spurious link warning on raw-separated facet and summary aligns with contrasts on cascade separation", {
  rat <- load_mfrmr_data("example_core")
  # Fully crossed with 1 all-min rater (raw-separated): coef() must not emit mfrm_population_link_warning
  r_raw <- rat
  r_raw$Score[r_raw$Rater == "R01"] <- min(r_raw$Score)
  f_raw <- suppressWarnings(fit_mfrm(r_raw, "Person", c("Rater", "Criterion"), "Score",
                                     model = "RSM", method = "MML"))
  expect_false("population_assumption_linked" %in% summary(f_raw)$readiness$reason_codes)
  expect_no_warning(coef(f_raw), class = "mfrm_population_link_warning")

  # Cascade separation: R1 gives min to everyone except 1 all-max person P01
  set.seed(41410)
  d_cas <- expand.grid(Person = paste0("P", sprintf("%02d", 1:20)),
                       Criterion = c("C1", "C2"), Rater = c("R1", "R2", "R3"),
                       stringsAsFactors = FALSE)
  d_cas$Score <- sample(0:3, nrow(d_cas), replace = TRUE)
  d_cas$Score[d_cas$Rater == "R1"] <- 0L
  d_cas$Score[d_cas$Person == "P01"] <- 3L
  f_cas <- suppressWarnings(fit_mfrm(d_cas, "Person", c("Criterion", "Rater"), "Score",
                                     model = "RSM", method = "MML", rating_min = 0L, rating_max = 3L))
  rd_cas <- summary(f_cas)$readiness
  expect_identical(rd_cas$status, "review_required")
  expect_true("population_assumption_linked" %in% rd_cas$reason_codes)
  ct_cas <- mfrm_contrasts(f_cas, list(R12 = c(R1 = 1, R2 = -1), R23 = c(R2 = 1, R3 = -1)),
                           facet = "Rater")$estimates
  expect_false(isTRUE(ct_cas$WithinPersonSupport[1L]))
  expect_true(is.na(ct_cas$Estimate[1L]))
  expect_true(isTRUE(ct_cas$WithinPersonSupport[2L]))
  expect_identical(ct_cas$Status[2L], "provided")
})
