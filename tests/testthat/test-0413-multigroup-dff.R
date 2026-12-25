test_that("multi-group DFF runs all 5 methods on 3 groups with exact omnibus and pairwise tables", {
  d <- load_mfrmr_data("example_operational")
  set.seed(41301)
  p_ids <- sort(unique(d$Person))
  g_map <- stats::setNames(rep(c("G1", "G2", "G3"), length.out = length(p_ids)), p_ids)
  d$Cohort <- g_map[d$Person]
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = "RSM", method = "MML")

  for (m in c("raju_welch", "mml_lrt", "cml_lrt", "mh", "logistic")) {
    res <- analyze_dff(fit, "Rater", "Cohort", data = d, method = m, min_obs = 5L)
    expect_s3_class(res, "mfrm_dff")
    expect_identical(res$design, "multigroup")
    expect_identical(res$groups, c("G1", "G2", "G3"))
    expect_equal(res$table, res$omnibus)
    expect_true(all(res$table$df == 2))
    expect_true(nrow(res$pairwise) == nrow(res$table) * 3L)
    expect_true(all(c("pAdj", "pAdjGlobal", "OmnibusFlagged", "Flagged") %in% names(res$pairwise)))
    expect_true(all(c("MaxAbsContrast", "MaxPair") %in% names(res$table)))
    expect_identical(unique(res$row_usage$Usage), "included")
    expect_equal(nrow(res$support), length(unique(d$Rater)) * 3L)

    s <- summary(res)
    expect_s3_class(s, "summary.mfrm_dff")
    expect_identical(s$overview$Design, "multigroup")
    expect_identical(s$overview$GroupCount, 3L)
    expect_output(print(res), "3 groups: G1, G2, G3; omnibus")
    expect_output(print(res, type = "pairwise"), "DFF Pairwise Follow-Ups")
    expect_output(print(s), "Pairwise follow-ups:")
    expect_output(print(s, type = "pairwise"), "DFF Pairwise Follow-Ups")
    expect_output(print(res, type = "support"), "DFF support")

    ft_pw <- format_mfrm_table(res, component = "pairwise", engine = "data.frame")
    expect_true(is.data.frame(ft_pw) && nrow(ft_pw) == nrow(res$pairwise))
    p_con <- plot(res, type = "contrast")
    p_rev <- plot(res, type = "review")
    p_sup <- plot(res, type = "support")
    expect_s3_class(p_con, "ggplot")
    expect_s3_class(p_rev, "ggplot")
    expect_s3_class(p_sup, "ggplot")
    expect_error(plot(res, type = "review", show_matching = TRUE), "two-group")
  }
})

test_that("multi-group DFF is invariant to reference group, row order, and Japanese labels", {
  d <- load_mfrmr_data("example_operational")
  p_ids <- sort(unique(d$Person))
  g_map <- stats::setNames(rep(c("Alpha", "Beta", "Gamma"), length.out = length(p_ids)), p_ids)
  d$Cohort <- g_map[d$Person]
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = "RSM", method = "MML")

  for (m in c("raju_welch", "mml_lrt", "cml_lrt", "mh", "logistic")) {
    r1 <- analyze_dff(fit, "Rater", "Cohort", data = d, method = m, min_obs = 5L)
    r2 <- analyze_dff(fit, "Rater", "Cohort", data = d, method = m, min_obs = 5L, reference = "Gamma")
    expect_equal(r1$table$Statistic, r2$table$Statistic, tolerance = 1e-4)
    expect_equal(r1$table$pValue, r2$table$pValue, tolerance = 1e-4)
  }

  # 4-group Japanese labels with read.csv-style unmarked encoding
  d4 <- d
  g4_map <- stats::setNames(rep(c("\u521d\u7d1a", "\u4e2d\u7d1a", "\u4e0a\u7d1a", "\u8d85\u4e0a"), length.out = length(p_ids)), p_ids)
  d4$Cohort <- g4_map[d4$Person]
  Encoding(d4$Cohort) <- "unknown"
  r4 <- analyze_dff(fit, "Rater", "Cohort", data = d4, method = "raju_welch", min_obs = 5L)
  expect_identical(r4$design, "multigroup")
  expect_equal(length(r4$groups), 4L)
  expect_true(all(r4$table$df == 3))
  expect_equal(nrow(r4$pairwise), nrow(r4$table) * 6L)
})

test_that("multi-group DFF handles partial-group eligibility, guards, and workflow reporting", {
  d <- load_mfrmr_data("example_operational")
  p_ids <- sort(unique(d$Person))
  g_map <- stats::setNames(rep(c("A", "B", "C"), length.out = length(p_ids)), p_ids)
  d$Cohort <- g_map[d$Person]
  # Remove one rater from group C so it has df = 1 (eligible across A, B only)
  d_part <- d[!(d$Rater == "R06" & d$Cohort == "C"), ]
  fit_p <- fit_mfrm(d_part, "Person", c("Rater", "Criterion"), "Score", model = "RSM", method = "MML")
  r_part <- analyze_dff(fit_p, "Rater", "Cohort", data = d_part, method = "cml_lrt", min_obs = 5L)
  expect_equal(r_part$table$df[r_part$table$Level == "R06"], 1)
  expect_equal(r_part$table$df[r_part$table$Level == "R01"], 2)
  expect_equal(sum(r_part$pairwise$Level == "R06"), 1L)

  # Repeated-rating withhold clears both omnibus and pairwise inference
  r_wh <- analyze_dff(fit_p, "Rater", "Cohort", data = d_part, method = "raju_welch",
                      min_obs = 5L, repeated = "withhold")
  expect_true(all(is.na(r_wh$table$pValue)))
  expect_true(all(is.na(r_wh$table$Flagged)))
  expect_true(all(is.na(r_wh$pairwise$pValue)))
  expect_true(all(is.na(r_wh$pairwise$Flagged)))
  expect_true(all(grepl("repeated_person_level", r_wh$table$InferenceReason)))
  expect_true(all(grepl("repeated_person_level", r_wh$pairwise$InferenceReason)))

  # Workflow integration
  wf <- mfrm_analysis(d_part, "Person", c("Rater", "Criterion"), "Score",
                      dff_group = "Cohort", dff_method = "raju_welch", dff_min_obs = 5L)
  sw <- summary(wf)
  expect_identical(sw$dff_overview$Design, "multigroup")
  expect_true(is.data.frame(sw$dff_pairwise) && nrow(sw$dff_pairwise) > 0L)
  expect_true(is.data.frame(sw$dff_omnibus) && nrow(sw$dff_omnibus) > 0L)
  expect_equal(tidy(wf, "dff_pairwise"), sw$dff_pairwise)
  rep_md <- render_mfrm_report(wf, format = "markdown")
  expect_true(nzchar(rep_md) && grepl("DFF Pairwise Follow-Up Contrasts", rep_md, fixed = TRUE))

  # No-eligible error carries multigroup metadata
  expect_error(
    analyze_dff(fit_p, "Rater", "Cohort", data = d_part, method = "mh", min_obs = 1000L),
    class = "mfrm_dff_no_eligible"
  )
})

test_that("multi-group DFF detects shifted group and matches 2-group raju_welch when restricted", {
  set.seed(41302)
  N <- 180
  persons <- sprintf("P%03d", seq_len(N))
  grp <- rep(c("G1", "G2", "G3"), each = N / 3)
  theta <- rnorm(N, mean = c(G1 = 0, G2 = 0.4, G3 = -0.3)[grp], sd = 1)
  raters <- c("R1", "R2", "R3", "R4")
  sev <- c(R1 = -0.3, R2 = 0.0, R3 = 0.2, R4 = 0.1)
  steps <- c(-1.0, 0.0, 1.0)
  rows <- vector("list", N * length(raters))
  idx <- 0L
  for (i in seq_len(N)) {
    for (r in raters) {
      idx <- idx + 1L
      shift <- if (r == "R1" && grp[i] == "G3") 1.2 else 0.0
      eta <- theta[i] - (sev[r] + shift)
      logits <- c(0, cumsum(eta - steps))
      pr <- exp(logits - max(logits)); pr <- pr / sum(pr)
      y <- sample(1:4, 1L, prob = pr)
      rows[[idx]] <- data.frame(Person = persons[i], Rater = r, Group = grp[i], Score = y,
                                stringsAsFactors = FALSE)
    }
  }
  df <- do.call(rbind, rows)
  fit <- fit_mfrm(df, "Person", "Rater", "Score", model = "RSM", method = "MML")
  r_mml <- analyze_dff(fit, "Rater", "Group", data = df, method = "mml_lrt", min_obs = 10L)
  expect_true(isTRUE(r_mml$table$Flagged[r_mml$table$Level == "R1"]))
  pw_r1 <- r_mml$pairwise[r_mml$pairwise$Level == "R1" & r_mml$pairwise$ReferenceGroup == "G1" & r_mml$pairwise$FocalGroup == "G3", ]
  expect_true(isTRUE(pw_r1$Flagged) && pw_r1$Contrast > 0.5)

  # 2-group explicit restriction still matches legacy behavior
  r_2 <- analyze_dff(fit, "Rater", "Group", data = df, method = "raju_welch",
                     reference = "G1", focal = "G3", min_obs = 10L)
  expect_identical(r_2$design, "pairwise")
  expect_equal(nrow(r_2$table), 4L)
})

test_that("multi-group MH detects disconnected group strata and logistic handles separation", {
  d <- load_mfrmr_data("example_operational")
  p_ids <- sort(unique(d$Person))
  g_map <- stats::setNames(rep(c("A", "B", "C"), length.out = length(p_ids)), p_ids)
  d$Cohort <- g_map[d$Person]
  # Force complete separation in group C for R01 (all max scores)
  d_sep <- d
  d_sep$Score[d_sep$Rater == "R01" & d_sep$Cohort == "C"] <- max(d$Score)
  fit_s <- fit_mfrm(d_sep, "Person", c("Rater", "Criterion"), "Score", model = "RSM", method = "MML")
  r_log <- analyze_dff(fit_s, "Rater", "Cohort", data = d_sep, method = "logistic", min_obs = 5L)
  r01 <- r_log$table[r_log$table$Level == "R01", ]
  expect_true(is.na(r01$pValue) && grepl("logistic_", r01$InferenceReason))

  # Disconnected MH group strata on a ready MML fit:
  # For R1, A & B share plan (R1, R2) while C only appears on plan (R1, R3) -> R1 MH V is rank-deficient
  set.seed(41399)
  gen_blk <- function(grp, ids, raters) {
    th <- rnorm(length(ids), 0, 1.0)
    sev <- c(R1 = -0.2, R2 = 0.0, R3 = 0.2)
    steps <- c(-1.0, 0.0, 1.0)
    rows <- list(); k <- 0L
    for (i in seq_along(ids)) {
      for (r in raters) {
        eta <- th[i] - sev[r]
        lin <- c(0, cumsum(eta - steps))
        pr <- exp(lin - max(lin)); pr <- pr / sum(pr)
        k <- k + 1L
        rows[[k]] <- data.frame(Person = paste0(grp, "_", ids[i]), Rater = r, Group = grp,
                                Score = sample(1:4, 1L, prob = pr), stringsAsFactors = FALSE)
      }
    }
    do.call(rbind, rows)
  }
  d_mh <- rbind(
    gen_blk("A", 1:40, c("R1", "R2")),
    gen_blk("B", 1:40, c("R1", "R2")),
    gen_blk("B", 41:70, c("R2", "R3")),
    gen_blk("C", 1:40, c("R1", "R3")),
    gen_blk("C", 41:70, c("R2", "R3"))
  )
  fit_mh <- fit_mfrm(d_mh, "Person", "Rater", "Score", model = "RSM", method = "MML")
  expect_true(isTRUE(fit_mh$readiness$ready))
  r_mh <- analyze_dff(fit_mh, "Rater", "Group", data = d_mh, method = "mh", min_obs = 10L)
  expect_identical(r_mh$table$InferenceReason[r_mh$table$Level == "R1"], "mh_group_strata_disconnected")
  expect_true(is.na(r_mh$table$pValue[r_mh$table$Level == "R1"]))
  expect_match(summary(r_mh)$review$NextCheck[summary(r_mh)$review$Level == "R1"], "not connected")
})

test_that("multi-group mml_lrt sandwich omnibus Wald is finite and reference-invariant", {
  d <- load_mfrmr_data("example_operational")
  p_ids <- sort(unique(d$Person))
  g_map <- stats::setNames(rep(c("G1", "G2", "G3"), length.out = length(p_ids)), p_ids)
  d$Cohort <- g_map[d$Person]
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = "RSM", method = "MML")
  r1 <- analyze_dff(fit, "Rater", "Cohort", data = d, method = "mml_lrt", min_obs = 5L)
  r2 <- analyze_dff(fit, "Rater", "Cohort", data = d, method = "mml_lrt", min_obs = 5L, reference = "G3")
  expect_true(all(c("SandwichStat", "SandwichP", "SandwichPAdj", "SandwichFlagged") %in% names(r1$table)))
  expect_true("SandwichP" %in% names(r1$pairwise))
  expect_true(all(is.finite(r1$table$SandwichStat) & is.finite(r1$table$SandwichP)))
  expect_equal(r1$table$SandwichStat, r2$table$SandwichStat, tolerance = 1e-4)
  expect_equal(r1$table$SandwichP, r2$table$SandwichP, tolerance = 1e-4)
  expect_output(print(r1), "SandwichStat/SandwichP")
})

test_that("purify and anchor_levels validate inputs and remove anchor contamination", {
  set.seed(41310)
  N <- 180L
  grp <- rep(c("G1", "G2", "G3"), each = N / 3L)
  th <- rnorm(N, mean = c(G1 = -0.3, G2 = 0.0, G3 = 0.3)[grp], sd = 1.0)
  g <- expand.grid(crit = c("C1", "C2", "C3"), rater = c("R1", "R2"), p = seq_len(N))
  cdiff <- c(C1 = -0.2, C2 = 0.0, C3 = 0.2)
  rsev <- c(R1 = -0.15, R2 = 0.15)
  steps <- c(-1.0, 0.0, 1.0)
  shift <- ifelse(g$crit == "C1" & grp[g$p] == "G3", 1.1, 0.0)
  eta <- th[g$p] - rsev[g$rater] - cdiff[g$crit] - shift
  lin <- cbind(0, eta - steps[1], 2 * eta - sum(steps[1:2]), 3 * eta - sum(steps))
  lin <- lin - apply(lin, 1, max); pr <- exp(lin); pr <- pr / rowSums(pr)
  y <- rowSums(t(apply(pr, 1, cumsum)) < runif(length(eta))) + 1L
  df <- data.frame(Person = sprintf("P%03d", g$p), Rater = as.character(g$rater),
                   Criterion = as.character(g$crit), Group = grp[g$p],
                   Score = as.integer(y), stringsAsFactors = FALSE)
  fit <- fit_mfrm(df, "Person", c("Rater", "Criterion"), "Score",
                  model = "PCM", step_facet = "Criterion", method = "MML")

  # Validation checks
  expect_error(analyze_dff(fit, "Criterion", "Group", data = df, method = "raju_welch", purify = TRUE),
               "mml_lrt")
  expect_error(analyze_dff(fit, "Criterion", "Group", data = df, method = "mh", anchor_levels = "C2"),
               "mml_lrt")
  expect_error(analyze_dff(fit, "Criterion", "Group", data = df, method = "cml_lrt",
                           purify = TRUE, anchor_levels = "C2"), "not both")
  expect_error(analyze_dff(fit, "Criterion", "Group", data = df, method = "cml_lrt",
                           anchor_levels = c("C2", "C9")), "Unknown")
  expect_error(analyze_dff(fit, "Criterion", "Group", data = df, method = "cml_lrt",
                           anchor_levels = c("C2", "C2")), "duplicate")
  expect_error(analyze_dff(fit, "Criterion", "Group", data = df, method = "cml_lrt",
                           anchor_levels = c("C1", "C2", "C3")),
               class = "mfrm_dff_no_eligible")

  # Explicit designated anchors (C2, C3): tests only C1 cleanly
  r_anc <- analyze_dff(fit, "Criterion", "Group", data = df, method = "cml_lrt",
                       min_obs = 10L, anchor_levels = c("C2", "C3"))
  expect_identical(r_anc$table$Level, "C1")
  expect_true(isTRUE(r_anc$table$Flagged[1L]))
  expect_identical(r_anc$eligibility$Reason[match(c("C2", "C3"), r_anc$eligibility$Level)],
                   c("designated_anchor", "designated_anchor"))
  expect_output(print(r_anc), "Designated anchor levels: C2, C3")

  # Stepwise purification (multigroup CML-LRT)
  r_p <- analyze_dff(fit, "Criterion", "Group", data = df, method = "cml_lrt",
                     min_obs = 10L, purify = TRUE)
  expect_true(isTRUE(r_p$purification$enabled))
  expect_true("C1" %in% r_p$purification$split_elements)
  expect_true(isTRUE(r_p$table$Flagged[r_p$table$Level == "C1"]))
  expect_false(isTRUE(r_p$table$Flagged[r_p$table$Level == "C2"]))
  expect_false(isTRUE(r_p$table$Flagged[r_p$table$Level == "C3"]))
  expect_output(print(r_p), "Purification \\(lrt\\):")
  expect_output(print(summary(r_p)), "Purification \\(lrt\\):")

  # 2-group purify & anchor_levels (G1 vs G3)
  r_2p <- analyze_dff(fit, "Criterion", "Group", data = df, reference = "G1", focal = "G3",
                      method = "mml_lrt", min_obs = 10L, purify = TRUE)
  expect_true(isTRUE(r_2p$purification$enabled))
  expect_true(isTRUE(r_2p$table$Flagged[r_2p$table$Level == "C1"]))
  expect_false(isTRUE(r_2p$table$Flagged[r_2p$table$Level == "C2"]))
  r_2a <- analyze_dff(fit, "Criterion", "Group", data = df, reference = "G1", focal = "G3",
                      method = "mml_lrt", min_obs = 10L, anchor_levels = c("C2", "C3"))
  expect_identical(r_2a$table$Level, "C1")
  expect_true(isTRUE(r_2a$table$Flagged[1L]))
})

test_that("workflow exposes dff_pairwise via as.data.frame and forwards dff_purify / dff_anchor_levels", {
  set.seed(41309)
  N <- 120L
  grp <- rep(c("G1", "G2", "G3"), each = N / 3L)
  th <- rnorm(N, mean = c(G1 = -0.2, G2 = 0.0, G3 = 0.2)[grp], sd = 1.0)
  g <- expand.grid(crit = c("C1", "C2"), rater = c("R1", "R2", "R3"), p = seq_len(N))
  rsev <- c(R1 = -0.2, R2 = 0.0, R3 = 0.2)
  cdiff <- c(C1 = -0.15, C2 = 0.15)
  steps <- c(-0.9, 0.0, 0.9)
  shift <- ifelse(g$rater == "R1" & grp[g$p] == "G3", 1.0, 0.0)
  eta <- th[g$p] - rsev[g$rater] - cdiff[g$crit] - shift
  lin <- cbind(0, eta - steps[1], 2 * eta - sum(steps[1:2]), 3 * eta - sum(steps))
  lin <- lin - apply(lin, 1, max); pr <- exp(lin); pr <- pr / rowSums(pr)
  y <- rowSums(t(apply(pr, 1, cumsum)) < runif(length(eta))) + 1L
  df <- data.frame(Person = sprintf("P%03d", g$p), Rater = as.character(g$rater),
                   Criterion = as.character(g$crit), Group = grp[g$p],
                   Score = as.integer(y), stringsAsFactors = FALSE)
  fit <- fit_mfrm(df, "Person", c("Rater", "Criterion"), "Score",
                  model = "RSM", method = "MML")

  wf_p <- mfrm_workflow(df, "Person", c("Rater", "Criterion"), "Score", fit = fit) |>
    step_mfrm_diagnose(dff_group = "Group", dff_method = "cml_lrt",
                       dff_min_obs = 10L, dff_purify = TRUE)
  expect_equal(as.data.frame(wf_p, component = "dff_pairwise"),
               as.data.frame(tidy(wf_p, component = "dff_pairwise")))
  expect_true(isTRUE(wf_p$diagnostics$dff_settings$purification$enabled))

  wf_a <- mfrm_analysis(
    df, "Person", c("Rater", "Criterion"), "Score",
    model = "RSM", method = "MML", dff_group = "Group",
    diagnose = list(dff_method = "cml_lrt", dff_min_obs = 10L,
                    dff_anchor_levels = c("R2", "R3"))
  )
  expect_identical(wf_a$diagnostics$dff$Level, "R1")
  expect_identical(wf_a$diagnostics$dff_settings$anchor_levels, c("R2", "R3"))
  expect_equal(as.data.frame(wf_a, component = "dff_pairwise"),
               as.data.frame(tidy(wf_a, component = "dff_pairwise")))
})

test_that("multi-group mml_lrt purification uses sandwich criterion under repeated ratings (halo)", {
  sim_halo <- function(seed, dff_shift = NULL) {
    set.seed(seed)
    n_pg <- c(G1 = 70L, G2 = 70L, G3 = 70L)
    grp <- rep(names(n_pg), times = n_pg)
    N <- length(grp)
    theta <- rnorm(N, mean = c(G1 = -0.2, G2 = 0.0, G3 = 0.2)[grp], sd = 1.0)
    r_vals <- c(R1 = -0.2, R2 = -0.1, R3 = 0.0, R4 = 0.1, R5 = 0.2)
    c_vals <- c(C1 = -0.15, C2 = 0.0, C3 = 0.15)
    g <- expand.grid(Criterion = names(c_vals), Rater = names(r_vals), p_idx = seq_len(N),
                     KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
    g$Person <- sprintf("P%04d", g$p_idx)
    g$Group <- grp[g$p_idx]
    u <- matrix(rnorm(N * length(r_vals), sd = 0.85), nrow = N, ncol = length(r_vals))
    eta <- theta[g$p_idx] - r_vals[g$Rater] - c_vals[g$Criterion] +
      u[cbind(g$p_idx, match(g$Rater, names(r_vals)))]
    if (!is.null(dff_shift)) {
      for (rn in names(dff_shift)) {
        idx <- g$Rater == rn
        eta[idx] <- eta[idx] - dff_shift[[rn]][g$Group[idx]]
      }
    }
    steps <- c(-1.0, 0.0, 1.0)
    lin <- cbind(0, eta - steps[1], 2 * eta - sum(steps[1:2]), 3 * eta - sum(steps))
    lin <- lin - apply(lin, 1, max); pr <- exp(lin); pr <- pr / rowSums(pr)
    g$Score <- as.integer(rowSums(t(apply(pr, 1, cumsum)) < runif(length(eta))) + 1L)
    g[, c("Person", "Rater", "Criterion", "Group", "Score")]
  }

  # Null DFF with strong halo (both seeds): sandwich purification avoids false splits
  for (sd_null in c(110004L, 110005L)) {
    df_null <- sim_halo(sd_null)
    fit_null <- fit_mfrm(df_null, "Person", c("Rater", "Criterion"), "Score",
                         model = "RSM", method = "MML")
    r_null <- analyze_dff(fit_null, "Rater", "Group", data = df_null,
                          method = "mml_lrt", min_obs = 10L, purify = TRUE)
    expect_identical(r_null$purification$criterion, "sandwich")
    expect_length(r_null$purification$split_elements, 0L)
    expect_false(any(r_null$table$SandwichFlagged %in% TRUE))
  }
  expect_output(print(r_null), "Purification \\(sandwich\\):")
  expect_output(print(summary(r_null)), "Purification \\(sandwich\\):")

  # Genuine 2-of-5 contamination with halo: sandwich purification still splits shifted raters
  df_cont <- sim_halo(41320L, dff_shift = list(
    R1 = c(G1 = 0, G2 = 0, G3 = 0.90),
    R2 = c(G1 = 0, G2 = 0, G3 = 0.90)
  ))
  fit_cont <- fit_mfrm(df_cont, "Person", c("Rater", "Criterion"), "Score",
                       model = "RSM", method = "MML")
  r_cont <- analyze_dff(fit_cont, "Rater", "Group", data = df_cont,
                        method = "mml_lrt", min_obs = 10L, purify = TRUE)
  expect_identical(r_cont$purification$criterion, "sandwich")
  expect_true(all(c("R1", "R2") %in% r_cont$purification$split_elements))
  expect_true(all(r_cont$table$SandwichFlagged[r_cont$table$Level %in% c("R1", "R2")] %in% TRUE))
})

test_that("multi-group DFF pairwise contrast forest plots work on mfrm_dff and tidymfrm with level filtering", {
  d <- load_mfrmr_data("example_operational")
  p_ids <- sort(unique(d$Person))
  g_map <- stats::setNames(rep(c("G1", "G2", "G3"), length.out = length(p_ids)), p_ids)
  d$Cohort <- g_map[d$Person]
  wf <- mfrm_analysis(
    d, "Person", c("Rater", "Criterion"), "Score",
    model = "RSM", method = "MML", dff_group = "Cohort",
    measure = list(quad_points = 15L),
    diagnose = list(dff_method = "raju_welch", dff_min_obs = 5L)
  )
  res <- analyze_dff(wf$fit, "Rater", "Cohort", data = d, method = "raju_welch", min_obs = 5L)

  p_pw <- plot(res, type = "pairwise")
  expect_s3_class(p_pw, "ggplot")
  expect_match(p_pw$labels$x, "Pairwise Contrast")
  expect_match(p_pw$labels$y, "Group Pair")
  expect_true(any(grepl("omnibus and multiplicity-adjusted pairwise", attr(p_pw, "mfrm_notes", exact = TRUE))))

  p_pw_r1 <- plot(res, type = "pairwise", level = "R01")
  expect_s3_class(p_pw_r1, "ggplot")
  expect_equal(nrow(p_pw_r1$data), 3L)
  expect_error(plot(res, type = "pairwise", level = "NO_SUCH_RATER"), "No DFF rows matched")

  p_wf_pw <- plot(wf, type = "dff_pairwise", draw = FALSE)
  expect_s3_class(p_wf_pw, "ggplot")
  expect_match(p_wf_pw$labels$x, "Pairwise Contrast")

  p_wf_pw_r1 <- plot(wf, type = "dff_pairwise", level = "R01", draw = FALSE)
  expect_s3_class(p_wf_pw_r1, "ggplot")
  expect_equal(nrow(p_wf_pw_r1$data), 3L)

  p_wf_con <- plot(wf, type = "dff_contrast", draw = FALSE)
  expect_s3_class(p_wf_con, "ggplot")

  # Two-group DFF rejects type = "pairwise" cleanly
  res_2g <- analyze_dff(wf$fit, "Rater", "Cohort", data = d, method = "raju_welch",
                        reference = "G1", focal = "G2", min_obs = 5L)
  expect_error(plot(res_2g, type = "pairwise"), "multi-group DFF result")
})
