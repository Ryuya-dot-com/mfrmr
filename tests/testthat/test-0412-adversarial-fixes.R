test_that("0.4.12 adversarial fix 1: anchored centering_scope='facet' with separated element is not ready", {
  d <- load_mfrmr_data("example_operational")
  d_ext <- d
  d_ext$Score[d_ext$Rater == "R01"] <- min(d_ext$Score)
  anc_r02 <- data.frame(Facet = "Rater", Level = "R02", Value = 0.0)
  fit_anc <- suppressWarnings(fit_mfrm(
    d_ext, "Person", c("Rater", "Criterion"), "Score",
    anchors = anc_r02, centering_scope = "facet"
  ))
  rd <- mfrmr:::.mfrm_readiness(fit_anc)
  expect_false(isTRUE(rd$ready))
  expect_true("structural_likelihood_boundary" %in% rd$reason_codes)
  expect_error(confint(fit_anc, component = "facets"), "structural_likelihood_boundary")
  expect_error(
    classification_table(fit_anc, cut_scores = 0,
                         rating_plan = data.frame(Rater = "R01", Criterion = "Content")),
    "structural_likelihood_boundary"
  )
  b_anc <- suppressWarnings(mfrm_calibration_bundle(fit_anc, version = "v1"))
  expect_false(isTRUE(b_anc$parameters$scale_status$ready))

  # Siblings under facet-wide centering are masked as origin shifted, R02 stays anchored at 0
  s_anc <- summary(fit_anc)
  expect_true(is.na(s_anc$facets$Estimate[s_anc$facets$Level == "R01"]))
  expect_equal(s_anc$facets$Estimate[s_anc$facets$Level == "R02"], 0)
  expect_true(all(is.na(s_anc$facets$Estimate[s_anc$facets$Level %in% c("R03", "R04", "R05", "R06")])))
  expect_true(all(is.na(s_anc$facets$ModelSE[s_anc$facets$Level %in% c("R01", "R03", "R04", "R05", "R06")])))
})

test_that("0.4.12 adversarial fix 2: fit_method='plugin' is preserved across summary(wf) and report", {
  d <- load_mfrmr_data("example_operational")
  wf_plug <- mfrm_analysis(
    d, "Person", c("Rater", "Criterion"), "Score",
    diagnose = list(fit_method = "plugin")
  )
  r05_diag <- wf_plug$diagnostics$raters$InfitMnSq[wf_plug$diagnostics$raters$Level == "R05"]
  s_plug <- summary(wf_plug)
  r05_sum <- s_plug$measurement_facets$InfitMnSq[s_plug$measurement_facets$Level == "R05"]
  expect_equal(r05_sum, r05_diag, tolerance = 1e-12)
  expect_equal(s_plug$fit_basis, "plugin")

  s_fit <- summary(wf_plug$fit)
  expect_equal(s_fit$facets$InfitMnSq[s_fit$facets$Level == "R05"],
               wf_plug$fit$facets$PostInfitMnSq[wf_plug$fit$facets$Level == "R05"],
               tolerance = 1e-12)
  expect_equal(s_fit$facets$PluginInfitMnSq[s_fit$facets$Level == "R05"],
               r05_diag, tolerance = 1e-12)

  txt <- paste(capture.output(print(s_plug)), collapse = "\n")
  expect_true(grepl(sprintf("%.3f", r05_diag), txt, fixed = TRUE))
  expect_false(grepl("posterior-integrated MML fit", txt, fixed = TRUE))

  md <- render_mfrm_report(wf_plug, format = "markdown")
  expect_true(grepl(sprintf("%.3f", r05_diag), md, fixed = TRUE))
})

test_that("0.4.12 adversarial fix 3: boundary/origin masking consistent across all tables and group_anchors", {
  d <- load_mfrmr_data("example_operational")
  d_ext <- d
  d_ext$Score[d_ext$Rater == "R01"] <- min(d_ext$Score)
  wf_ext <- suppressWarnings(mfrm_analysis(d_ext, "Person", c("Rater", "Criterion"), "Score"))

  # summary(fit)$facets, tidy(), format_mfrm_table(), render_mfrm_report() all mask R01..R06
  s_ext <- summary(wf_ext$fit)
  r_rows <- s_ext$facets$Facet == "Rater"
  expect_true(all(is.na(s_ext$facets$Estimate[r_rows])))
  td <- tidy(wf_ext$fit, "facets")
  expect_true(all(is.na(td$estimate[td$facet == "Rater"])))
  fm <- format_mfrm_table(wf_ext$fit, "raters", engine = "data.frame")
  expect_true(all(is.na(fm$Estimate)))
  expect_true(grepl("Not estimable", fm$Status[fm$Level == "R01"], fixed = TRUE))
  expect_true(all(grepl("Origin shifted", fm$Status[fm$Level != "R01"], fixed = TRUE)))
  md <- render_mfrm_report(wf_ext, format = "markdown")
  expect_false(grepl("31\\.119|-6\\.840|-6\\.206", md))

  # group_anchors containing R01 without any clean group anchor shifts all non-fixed siblings
  ga_only <- data.frame(Facet = "Rater", Level = c("R01", "R02"), Group = "G1", Value = 0.0)
  fit_ga <- suppressWarnings(fit_mfrm(d_ext, "Person", c("Rater", "Criterion"), "Score",
                                      group_anchors = ga_only))
  expect_true("Rater" %in% summary(fit_ga)$origin_shifted_facets)
  expect_true(all(is.na(summary(fit_ga)$facets$Estimate[summary(fit_ga)$facets$Facet == "Rater"])))
  expect_true(all(is.na(tidy(fit_ga, "facets")$estimate[tidy(fit_ga, "facets")$facet == "Rater"])))

  # centering_scope='remainder' with anchored R02 still couples R01 + R03..R06 = 0
  anc_r02 <- data.frame(Facet = "Rater", Level = "R02", Value = 0.0)
  fit_rem <- suppressWarnings(fit_mfrm(
    d_ext, "Person", c("Rater", "Criterion"), "Score",
    anchors = anc_r02, centering_scope = "remainder"
  ))
  s_rem <- summary(fit_rem)
  expect_true(is.na(s_rem$facets$Estimate[s_rem$facets$Level == "R01"]))
  expect_equal(s_rem$facets$Estimate[s_rem$facets$Level == "R02"], 0)
  expect_true(all(is.na(s_rem$facets$Estimate[s_rem$facets$Level %in% c("R03", "R04", "R05", "R06")])))

  # noncenter_facet='Rater' with anchored R02 decouples R03..R06 from separated R01
  fit_nc <- suppressWarnings(fit_mfrm(
    d_ext, "Person", c("Rater", "Criterion"), "Score",
    anchors = anc_r02, noncenter_facet = "Rater"
  ))
  s_nc <- summary(fit_nc)
  expect_true(is.na(s_nc$facets$Estimate[s_nc$facets$Level == "R01"]))
  expect_equal(s_nc$facets$Estimate[s_nc$facets$Level == "R02"], 0)
  expect_true(all(is.finite(s_nc$facets$Estimate[s_nc$facets$Level %in% c("R03", "R04", "R05", "R06")])))

  # Clean group anchor G2 keeps R03..R06 identifiable while masking contaminated R02 in G1
  ga_mixed <- data.frame(
    Facet = "Rater",
    Level = c("R01", "R02", "R03", "R04"),
    Group = c("G1", "G1", "G2", "G2"),
    Value = c(0.0, 0.0, 0.0, 0.0)
  )
  fit_ga_mix <- suppressWarnings(fit_mfrm(
    d_ext, "Person", c("Rater", "Criterion"), "Score",
    group_anchors = ga_mixed, centering_scope = "remainder"
  ))
  s_mix <- summary(fit_ga_mix)
  expect_true(is.na(s_mix$facets$Estimate[s_mix$facets$Level == "R01"]))
  expect_true(is.na(s_mix$facets$Estimate[s_mix$facets$Level == "R02"]))
  expect_true(all(is.finite(s_mix$facets$Estimate[s_mix$facets$Level %in% c("R03", "R04", "R05", "R06")])))
  txt_mix <- paste(capture.output(print(s_mix)), collapse = "\n")
  expect_true(grepl("origin shifted", txt_mix, fixed = TRUE))
  expect_true(grepl("not estimable", txt_mix, fixed = TRUE))
  td_mix <- tidy(fit_ga_mix, "facets")
  expect_true(is.na(td_mix$estimate[td_mix$term == "R02"]))
  expect_true(all(is.finite(td_mix$estimate[td_mix$term %in% c("R03", "R04", "R05", "R06")])))
})

test_that("0.4.12 adversarial fix 4: non-ready testlet bundle validates inputs and blocks pv=0", {
  d <- load_mfrmr_data("example_operational")
  d_ext <- d
  d_ext$Score[d_ext$Rater == "R01"] <- min(d_ext$Score)
  fit_t_ext <- suppressWarnings(fit_mfrm_testlet(
    d_ext, "Person", c("Rater", "Criterion"), "Score", testlet = "Rater", model = "RSM"
  ))
  b_t_ext <- suppressWarnings(mfrm_calibration_bundle(fit_t_ext, version = "v1"))
  expect_false(isTRUE(b_t_ext$parameters$readiness$ready))

  bad_rater <- data.frame(Person = "NEW1", Rater = "FAKE_RATER", Criterion = "Content", Score = 2L)
  bad_score <- data.frame(Person = "NEW1", Rater = "R02", Criterion = "Content", Score = 999L)
  expect_error(score_mfrm_bundle(b_t_ext, bad_rater), "uncalibrated level")
  expect_error(score_mfrm_bundle(b_t_ext, bad_score), "outside the calibrated category bounds")

  # Valid input on non-ready bundle still returns calibration_not_ready status
  valid_new <- d[d$Person == unique(d$Person)[1L], ]
  sc_nr <- score_mfrm_bundle(b_t_ext, valid_new)
  expect_true(startsWith(sc_nr$scores$Status, "calibration_not_ready/"))
  expect_true(is.na(sc_nr$scores$Estimate))

  # Zero person variance blocked for EAP bundle scoring and predict(..., type = 'decision')
  fit_t_v0 <- fit_mfrm_testlet(
    d, "Person", c("Rater", "Criterion"), "Score",
    testlet = "Rater", fixed_person_variance = 0
  )
  b_v0 <- mfrm_calibration_bundle(fit_t_v0, version = "v1")
  expect_false(isTRUE(b_v0$parameters$readiness$ready))
  expect_true("person_variance_zero_for_eap_scoring" %in% b_v0$parameters$readiness$reason_codes)
  sc_v0 <- score_mfrm_bundle(b_v0, d[d$Person %in% unique(d$Person)[1:2], ], cut_scores = 0)
  expect_true(all(is.na(sc_v0$scores$Estimate)))
  expect_true(all(is.na(sc_v0$scores$SE)))
  expect_true(all(is.na(sc_v0$scores$Category)))
  expect_true(all(grepl("person_variance_zero_for_eap_scoring", sc_v0$scores$Status, fixed = TRUE)))
  expect_error(predict(fit_t_v0, type = "decision", cut_scores = 0), "person variance")
})

test_that("0.4.12 adversarial fix 5: ordinary MML EAP eap_normal, notes, and ability_only severity_shift", {
  d <- load_mfrmr_data("example_operational")
  fit_mml <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", model = "RSM", method = "MML")
  plan6 <- data.frame(
    Rater = rep(c("R01", "R02"), each = 3),
    Criterion = rep(c("Content", "Language", "Organization"), 2)
  )
  ct_mml <- classification_table(fit_mml, rating_plan = plan6, cut_scores = 1.0,
                                 score_cuts = 10, theta_weights = "fitted")
  expect_false(is.null(ct_mml$eap_normal))
  expect_equal(ct_mml$eap_normal$marginal$Method, "eap_normal")
  # Above mean cut, EAP shrinkage lowers false passes and raises false fails vs Rudner
  rud_m <- ct_mml$marginal[ct_mml$marginal$Method == "rudner_normal", ]
  eap_m <- ct_mml$eap_normal$marginal
  expect_lt(eap_m$Overclassification, rud_m$Overclassification)
  expect_gt(eap_m$Underclassification, rud_m$Underclassification)
  expect_true(any(grepl("EAP posterior shrinkage", ct_mml$notes, fixed = TRUE)))
  expect_true(any(grepl("local independence", ct_mml$notes, fixed = TRUE)))

  # Testlet note must not claim conditional local independence
  fit_t <- fit_mfrm_testlet(d, "Person", c("Rater", "Criterion"), "Score",
                            testlet = "Rater", model = "RSM",
                            quad_points = 15L, inner_quad_points = 9L)
  ct_t <- classification_table(fit_t, rating_plan = plan6, cut_scores = 1.0,
                               score_cuts = 10, theta_weights = "fitted")
  expect_false(any(grepl("local independence", ct_t$notes, fixed = TRUE)))
  expect_true(any(grepl("testlet random-effect integration", ct_t$notes, fixed = TRUE)))

  # Penalized GPCM note
  fit_pen <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                      model = "GPCM", step_facet = "Criterion", slope_facet = "Criterion",
                      control = list(slope_prior_sd = 1.0))
  ct_pen <- classification_table(fit_pen, rating_plan = plan6, cut_scores = 0, score_cuts = 9)
  expect_true(any(grepl("regularization or prior shrinkage", ct_pen$notes, fixed = TRUE)))

  # GPCM ability_only severity_shift shifts offset (NOT theta)
  fit_ao <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                     model = "GPCM", step_facet = "Criterion", slope_facet = "Criterion",
                     slope_type = "ability_only")
  p_init <- data.frame(Rater = "R01", Criterion = "Content")
  p_add <- data.frame(Rater = "R02", Criterion = "Language")
  ct_ao <- classification_table(
    fit_ao, rating_plan = p_init, cut_scores = 0, score_cuts = 2,
    additional_plan = p_add, combined_score_cuts = 4,
    severity_shift = c(initial = 0, additional = 1.0),
    theta = c(0), theta_weights = NULL
  )
  pars_add <- mfrmr:::.mfrm_newdata_parameters(fit_ao, p_add)
  exp_pmf <- mfrmr:::.mfrm_classification_pmf(
    mfrmr:::mfrm_classification_response(
      0, pars_add$offset - 1.0, fit_ao$step_cumulative,
      pars_add$group, fit_ao$encoding$step_cat_min, fit_ao$encoding$step_cat_max,
      alpha = pars_add$alpha, slope_formula = fit_ao$encoding$slope_formula
    )$probs
  )
  # Check exact agreement on ErrorAfter (with initial score=2 pass, combined cut=4 -> need add>=2)
  # At theta=0 (TrueCategory=2, pass), ErrorAfter is UnderAfter = P(init<2) + P(init>=2)*P(add<2 | shifted)
  # Even simpler: verify exact PMF shift with initial=0, additional=1 using ErrorAfter when init=1 item with cut=2
  pars_init <- mfrmr:::.mfrm_newdata_parameters(fit_ao, p_init)
  p0 <- mfrmr:::.mfrm_classification_pmf(
    mfrmr:::mfrm_classification_response(
      0, pars_init$offset, fit_ao$step_cumulative,
      pars_init$group, fit_ao$encoding$step_cat_min, fit_ao$encoding$step_cat_max,
      alpha = pars_init$alpha, slope_formula = fit_ao$encoding$slope_formula
    )$probs
  )
  # Combined score >= 4 => pass (cat 2, matching TrueCategory=2 at theta=0)
  wrong_after <- outer(0:3, 0:3, "+") < 4
  expected_err_after <- sum(p0 * as.vector(wrong_after %*% exp_pmf))
  expect_equal(ct_ao$additional$by_theta$ErrorAfter[1L], expected_err_after, tolerance = 1e-12)
})
