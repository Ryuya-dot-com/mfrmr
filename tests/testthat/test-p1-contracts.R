test_that("P1-1: deprecated aliases warn with mfrm_deprecated_arg and reject conflicts", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  f <- fit_mfrm(d, "Person", fs, "Score", method = "MML")
  wf <- step_mfrm_diagnose(mfrm_workflow(d, "Person", fs, "Score", fit = f))
  plan <- data.frame(Rater = "R01", Criterion = "Content")

  # fair_average_table: level canonical, ci_level deprecated alias
  ref_fa <- fair_average_table(f, reference_plan = plan, fair_se = TRUE, level = 0.90)
  expect_warning(
    old_fa <- fair_average_table(f, reference_plan = plan, fair_se = TRUE, ci_level = 0.90),
    class = "mfrm_deprecated_arg"
  )
  expect_equal(old_fa$reference_scores, ref_fa$reference_scores)
  expect_warning(
    expect_error(
      fair_average_table(f, reference_plan = plan, fair_se = TRUE, level = 0.80, ci_level = 0.90),
      "same value"
    ),
    class = "mfrm_deprecated_arg"
  )

  # summary.mfrm_fit / summary.tidymfrm / format_mfrm_table / render_mfrm_report
  ct <- list(diff = c(R01 = 1, R02 = -1))
  expect_warning(
    s_fit <- summary(f, facet_contrasts = ct, contrast_facet = "Rater", conf.level = 0.90),
    class = "mfrm_deprecated_arg"
  )
  expect_equal(s_fit$contrasts$estimates$Level[1L], 0.90)
  expect_warning(
    s_wf <- summary(wf, facet_contrasts = ct, contrast_facet = "Rater", conf.level = 0.90),
    class = "mfrm_deprecated_arg"
  )
  expect_equal(s_wf$report_tables[["Main facet contrasts"]]$Lower, s_fit$contrasts$estimates$Lower)
  expect_warning(
    tbl_old <- format_mfrm_table(wf, "raters", conf.level = 0.90),
    class = "mfrm_deprecated_arg"
  )
  expect_identical(tbl_old, format_mfrm_table(wf, "raters", level = 0.90))
  expect_warning(
    rep_old <- render_mfrm_report(wf, se_type = "model", conf.level = 0.90, include_rater_cards = FALSE),
    class = "mfrm_deprecated_arg"
  )
  expect_identical(rep_old, render_mfrm_report(wf, se_type = "model", level = 0.90, include_rater_cards = FALSE))

  # missing = "fail" deprecated alias
  d_na <- d
  d_na$Score[1L] <- NA
  expect_warning(
    expect_error(check_mfrm_testlet_design(d_na, testlet = "Rater", facets = fs, missing = "fail"), "incomplete"),
    class = "mfrm_deprecated_arg"
  )
  expect_warning(
    expect_error(fit_mfrm_testlet(d_na, testlet = "Rater", facets = fs, missing = "fail"), "incomplete"),
    class = "mfrm_deprecated_arg"
  )
  expect_warning(
    expect_error(mfrm_g_study(d_na, scores = "Score", person = "Person", facets = fs, missing = "fail"), "incomplete|missing"),
    class = "mfrm_deprecated_arg"
  )
  d_w <- d_na
  d_w$Wave <- ifelse(as.integer(factor(d_w$Person)) <= 24L, "W1", "W2")
  expect_warning(
    expect_error(
      fit_mfrm_drift(d_w, "Person", "Rater", "Wave", "Score", facets = "Criterion", missing = "fail"),
      "incomplete"
    ),
    class = "mfrm_deprecated_arg"
  )

  # DFF min_obs defaults align at 10L
  expect_identical(as.integer(formals(analyze_dff)$min_obs), 10L)
  expect_identical(as.integer(formals(step_mfrm_diagnose)$dff_min_obs), 10L)
  expect_true(all(c("diagnose", "...") %in% names(formals(mfrm_analysis))))
})

test_that("P1-2: small-panel location screen is separated from No flag and diagnose_mfrm clarifies Outfit", {
  # 4-rater panel
  p4 <- data.frame(Estimate = c(2, 0, -1, -1), InfitMnSq = 1, InfitZSTD = 0, Sign = -1)
  c4 <- mfrmr:::.mfrm_classify_raters(p4, "plugin", c(0.7, 1.3), 2)
  expect_identical(c4$DiagnosticFlag, rep("No fit flag (location N/A)", 4L))
  expect_identical(c4$LocationScreenStatus, rep("not_applicable_small_panel", 4L))

  # 5-rater panel (Samuelson's inequality: max |z| = 4/sqrt(5) < 2)
  p5 <- data.frame(Estimate = c(5, 0, 0, 0, -5), InfitMnSq = 1, InfitZSTD = 0, Sign = -1)
  c5 <- mfrmr:::.mfrm_classify_raters(p5, "plugin", c(0.7, 1.3), 2)
  expect_identical(c5$DiagnosticFlag, rep("No fit flag (location N/A)", 5L))
  expect_identical(c5$LocationScreenStatus, rep("not_applicable_small_panel", 5L))

  # 6-rater panel: independent LocationScreenStatus even when Infit flag fires
  p6 <- data.frame(Estimate = c(6, rep(0, 5)), InfitMnSq = c(1.5, rep(1, 5)), InfitZSTD = c(3, rep(0, 5)), Sign = -1)
  c6 <- mfrmr:::.mfrm_classify_raters(p6, "plugin", c(0.7, 1.3), 2)
  expect_identical(c6$DiagnosticFlag, c("Above Upper Fit Bound", rep("No flag", 5L)))
  expect_identical(c6$LocationScreenStatus, c("flagged_severe", rep("not_flagged", 5L)))

  # Workflow 4-rater plot renders cleanly without dropping points
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML")
  wf <- step_mfrm_diagnose(mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score", fit = f))
  expect_identical(unique(tidy(wf, "raters")$location_screen), "not_applicable_small_panel")
  expect_identical(unique(tidy(wf, "raters")$screen_flagged), FALSE)
  p <- plot(wf, "raters", draw = FALSE)
  expect_equal(nrow(p$data), 4L)
  expect_no_warning(ggplot2::ggplotGrob(p))

  # Outfit-only anomaly flagged in diagnose_mfrm(), explained separately from step_mfrm_diagnose()
  f_out <- f
  r1 <- which(f_out$facets$Facet == "Rater")[1L]
  f_out$facets$PostInfitMnSq[r1] <- 1.0
  f_out$facets$PostInfitZSTD[r1] <- 0.0
  f_out$facets$PostOutfitMnSq[r1] <- 1.6
  f_out$facets$PostOutfitZSTD[r1] <- 3.0
  dg <- diagnose_mfrm(f_out)
  sm_dg <- summary(dg)
  r1_row <- sm_dg$fit_screen[sm_dg$fit_screen$Facet == "Rater" & sm_dg$fit_screen$Level == f_out$facets$Level[r1], ]
  expect_true(isTRUE(r1_row$Flagged))
  expect_output(print(sm_dg), "Infit OR Outfit MnSq")
  wf_out <- step_mfrm_diagnose(mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score", fit = f_out))
  expect_identical(tidy(wf_out, "raters")$flag[1L], "No fit flag (location N/A)")
  expect_match(render_mfrm_report(wf_out, include_rater_cards = FALSE), "diagnose_mfrm", fixed = TRUE)
})

test_that("P1-3: ExtremeExcluded, report anonymization across formats, and fixed-facet G-study guidance", {
  # ExtremeExcluded under JML xtreme = 0
  d <- load_mfrmr_data("example_core")
  d_ext <- d
  d_ext$Score[d_ext$Person == d_ext$Person[1L]] <- 4L
  f_jml <- fit_mfrm(d_ext, "Person", c("Rater", "Criterion"), "Score", method = "JML",
                    control = list(xtreme = 0))
  wf_ext <- step_mfrm_diagnose(
    mfrm_workflow(d_ext, "Person", c("Rater", "Criterion"), "Score", fit = f_jml),
    cut_scores = 2.5
  )
  dec <- wf_ext$diagnostics$decisions
  expect_identical(dec$ExtremeResolved, 1L)
  expect_identical(dec$ExtremeExcluded, 0L)
  expect_equal(dec$DecisionEligible, nrow(f_jml$person))
  expect_equal(dec$PassAvailable, nrow(f_jml$person))
  expect_equal(dec$FiniteMeasureCount, nrow(f_jml$person) - 1L)
  expect_match(render_mfrm_report(wf_ext, include_rater_cards = FALSE), "facets_compat|0.3")

  # Anonymization across Markdown, HTML, DOCX, and rater card with sentinel IDs
  d_sec <- d
  p_lv <- sort(unique(d_sec$Person))
  r_lv <- sort(unique(d_sec$Rater))
  p_map <- setNames(sprintf("SECRET_PERSON_%02d", seq_along(p_lv)), p_lv)
  r_map <- setNames(c("SECRET_RATER_A", "SECRET_RATER_B", "SECRET_RATER_C", "SECRET_RATER_Z"), r_lv)
  d_sec$Person <- unname(p_map[d_sec$Person])
  d_sec$Rater <- unname(r_map[d_sec$Rater])
  # Make SECRET_PERSON_01 a bridge-like setup + include contrasts & DFF
  f_sec <- fit_mfrm(d_sec, "Person", c("Rater", "Criterion"), "Score", method = "MML")
  wf_sec <- step_mfrm_diagnose(
    mfrm_workflow(d_sec, "Person", c("Rater", "Criterion"), "Score", fit = f_sec),
    dff_group = "Group", dff_method = "raju_welch", dff_min_obs = 10L
  )
  ct_sec <- list(pair_diff = c(SECRET_RATER_A = 1, SECRET_RATER_Z = -1))
  md_anon <- render_mfrm_report(wf_sec, format = "markdown", anonymize = TRUE,
                                facet_contrasts = ct_sec, contrast_facet = "Rater")
  md_leaks <- grep("SECRET_PERSON_|SECRET_RATER_", strsplit(md_anon, "\n", fixed = TRUE)[[1L]], value = TRUE)
  expect_identical(utils::head(md_leaks, 20L), character(0))
  expect_match(md_anon, "Person_01")
  expect_match(md_anon, "Rater_01")

  html_anon <- render_mfrm_report(wf_sec, format = "html", anonymize = TRUE,
                                  facet_contrasts = ct_sec, contrast_facet = "Rater")
  expect_false(grepl("SECRET_PERSON_|SECRET_RATER_", html_anon))

  card_anon <- render_mfrm_report(wf_sec, format = "markdown", rater = "SECRET_RATER_Z", anonymize = TRUE)
  expect_false(grepl("SECRET_PERSON_|SECRET_RATER_", card_anon))
  expect_match(card_anon, "Rater_04")

  expect_error(render_mfrm_report(wf_sec, anonymize = "yes"), "TRUE or FALSE")

  if (identical(Sys.getenv("NOT_CRAN"), "true") && requireNamespace("officer", quietly = TRUE)) {
    tmp_docx <- tempfile(fileext = ".docx")
    on.exit(unlink(tmp_docx), add = TRUE)
    render_mfrm_report(wf_sec, format = "docx", file = tmp_docx, anonymize = TRUE,
                       facet_contrasts = ct_sec, contrast_facet = "Rater")
    doc_txt <- paste(officer::docx_summary(officer::read_docx(tmp_docx))$text, collapse = " ")
    expect_false(grepl("SECRET_PERSON_|SECRET_RATER_", doc_txt))
    expect_match(doc_txt, "Rater_01")
  }

  # Scoring batch anonymization
  bundle <- mfrm_calibration_bundle(f_sec, version = "0.4.8-test")
  scored <- score_mfrm_bundle(bundle, d_sec[d_sec$Person %in% c("SECRET_PERSON_01", "SECRET_PERSON_02"), ])
  sb_anon <- render_mfrm_report(scored, anonymize = TRUE)
  expect_false(grepl("SECRET_PERSON_", sb_anon))
  expect_match(sb_anon, "Person_01")

  # Fixed-facet G-study error guidance
  d_unbal <- d[-1L, ]
  expect_error(
    mfrm_g_study(d_unbal, scores = "Score", person = "Person", facets = c("Rater", "Criterion"),
                 facet_roles = c(Rater = "random", Criterion = "fixed")),
    "Alternatives:.*urgenova.*fit_mfrm"
  )
  d_na <- d
  d_na$Score[1L] <- NA
  expect_error(
    mfrm_g_study(d_na, scores = "Score", person = "Person", facets = c("Rater", "Criterion"),
                 facet_roles = c(Rater = "random", Criterion = "fixed")),
    "Alternatives:.*urgenova.*fit_mfrm"
  )
})

test_that("P1-4: mfrm_testlet and mfrm_drift S3 parity", {
  d <- load_mfrmr_data("example_core")
  f_mml <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = "RSM", method = "MML")
  q_ord <- tail(f_mml$quadrature_check$orders, 1L)
  t_zero <- fit_mfrm_testlet(
    d, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", model = "RSM", fixed_testlet_variance = 0,
    quad_points = q_ord, verify_quadrature = TRUE
  )
  # Self-verification invariant: fixed_testlet_variance = 0 matches fitted.mfrm_fit()
  fit_t <- fitted(t_zero, type = "response")
  fit_m <- fitted(f_mml, type = "response")
  expect_equal(fit_t, fit_m, tolerance = 1e-5)
  res_t <- residuals(t_zero, type = "pearson")
  expect_equal(res_t, residuals(f_mml, type = "pearson"), tolerance = 1e-5)
  probs_t <- fitted(t_zero, type = "probs")
  expect_true(is.matrix(probs_t) && nrow(probs_t) == nrow(d))
  expect_equal(rowSums(probs_t), rep(1, nrow(d)), tolerance = 1e-10)

  # tidy() & glance() on mfrm_testlet (ready + anchored)
  anc <- data.frame(Facet = "Rater", Level = "R01", Anchor = 0)
  t_anc <- fit_mfrm_testlet(
    d, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", model = "RSM", anchors = anc, fixed_testlet_variance = 0,
    quad_points = 15L, inner_quad_points = 9L, verify_quadrature = TRUE
  )
  tf <- tidy(t_anc, "facets")
  expect_identical(tf$inference_status[tf$term == "R01"], "fixed_by_design")
  expect_true(is.na(tf$std.error[tf$term == "R01"]))
  expect_s3_class(tidy(t_zero, "variance"), "tbl_df")
  expect_s3_class(tidy(t_zero, "steps"), "tbl_df")
  expect_s3_class(tidy(t_zero, "persons"), "tbl_df")
  gt <- glance(t_zero)
  expect_equal(nrow(gt), 1L)
  expect_true(isTRUE(gt$inference_ready))

  # predict.mfrm_testlet deprecated ci_level alias
  expect_warning(
    p_old <- predict(t_zero, type = "person", ci_level = 0.90),
    class = "mfrm_deprecated_arg"
  )
  expect_equal(p_old, predict(t_zero, type = "person", level = 0.90))

  # review_required testlet returns NA fitted/residuals safely
  t_unver <- t_zero
  t_unver$readiness$ready <- FALSE
  t_unver$readiness$status <- "review_required"
  expect_true(all(is.na(fitted(t_unver))))
  expect_true(all(is.na(residuals(t_unver))))

  # mfrm_drift S3 methods: nobs, logLik, AIC, BIC, tidy, glance
  d_w <- d
  d_w$Wave <- ifelse(as.integer(factor(d_w$Person)) <= 24L, "Day1", "Day2")
  dr1 <- fit_mfrm_drift(d_w, "Person", "Rater", "Wave", "Score", facets = "Criterion",
                        model = "RSM", drift_mode = "static", quad_points = 81L)
  dr2 <- fit_mfrm_drift(d_w, "Person", "Rater", "Wave", "Score", facets = "Criterion",
                        model = "RSM", drift_mode = "markov_homo", quad_points = 81L)
  expect_identical(nobs(dr1), as.integer(dr1$model_summary$NObs))
  ll1 <- logLik(dr1)
  expect_s3_class(ll1, "logLik")
  expect_identical(attr(ll1, "df_type"), "effective")
  expect_equal(AIC(dr1), dr1$model_summary$EffectiveAIC, tolerance = 1e-8)
  expect_true(is.finite(BIC(dr1)))
  cmp_ic <- AIC(dr1, dr2)
  expect_equal(nrow(cmp_ic), 2L)
  expect_true(all(c("df", "AIC") %in% names(cmp_ic)))
  expect_s3_class(BIC(dr1, dr2), "data.frame")

  expect_s3_class(tidy(dr2, "severity"), "tbl_df")
  expect_s3_class(tidy(dr2, "rater_drift"), "tbl_df")
  expect_s3_class(tidy(dr2, "steps"), "tbl_df")
  expect_s3_class(tidy(dr2, "facets"), "tbl_df")
  expect_s3_class(tidy(dr2, "persons"), "tbl_df")
  gd <- glance(dr2)
  expect_equal(nrow(gd), 1L)

  # Unready drift warns on logLik, stops on multi-model AIC, and matches tidy/glance readiness
  dr_bad <- dr1
  dr_bad$checks$QuadratureStable <- FALSE
  expect_warning(logLik(dr_bad), "stability was not established")
  expect_error(AIC(dr1, dr_bad), "comparison unavailable")
  expect_false(glance(dr_bad)$inference_ready)
  expect_identical(glance(dr_bad)$inference_status, "review_required")
  expect_true(all(tidy(dr_bad, "severity")$inference_status == "review_required"))
  expect_true(all(grepl("quadrature_not_stable", tidy(dr_bad, "severity")$inference_reason)))
  # Mismatched data stops on multi-model AIC
  d_sub <- d_w[d_w$Person != d_w$Person[1L], ]
  dr_sub <- fit_mfrm_drift(d_sub, "Person", "Rater", "Wave", "Score", facets = "Criterion",
                           model = "RSM", drift_mode = "static", quad_points = 81L)
  expect_error(AIC(dr1, dr_sub), "same ratings")
})
