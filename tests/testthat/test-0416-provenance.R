test_that("Reading an old workflow preserves the recorded version or its absence", {
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score")
  wf <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score", fit = f)
  wf$fit$provenance$manifest["calibration_mfrmr"] <- wf$fit$package_version <- "0.4.15"
  wf <- unserialize(serialize(wf, NULL))
  current <- as.character(getNamespaceVersion("mfrmr"))
  for (source in c("manifest", "version_only", "neither")) {
    old <- wf
    if (source != "manifest") old$fit$provenance <- NULL
    if (source != "version_only") old$fit$package_version <- NULL
    version <- if (source == "neither") "unknown" else "0.4.15"
    methods <- summary(old)$methods_specification
    expect_identical(methods, summary(old$fit)$methods_specification)
    expect_match(methods, paste0("in mfrmr (version ", version, ")"), fixed = TRUE)
    ct <- mfrm_contrasts(old$fit, list(pair = c(R01 = 1, R02 = -1)), "Rater")
    expect_identical(ct$design$CalibrationVersion, version)
    md <- render_mfrm_report(old, include_rater_cards = FALSE)
    expect_match(md, methods, fixed = TRUE)
    expect_match(md, paste0("calibration_mfrmr | ", version), fixed = TRUE)
    expect_match(md, paste0("report_mfrmr | ", current), fixed = TRUE)
    expect_match(md, paste0("report was generated with mfrmr (version ", current, ")"), fixed = TRUE)
    expect_false(grepl("group_refit_", md, fixed = TRUE))
  }
})

test_that("Group reports identify the requested family, withheld comparisons and separate refit", {
  z <- readRDS(testthat::test_path("fixtures", "latent-group-contrasts.rds"))$base
  z$d$G <- z$p$G[match(z$d$Person, z$p$Person)]
  f <- fit_mfrm(z$d, "Person", c("Rater", "Criterion"), "interaction",
                method = "MML", model = "RSM", rating_min = 0, rating_max = 3,
                person_data = z$p, population_formula = ~ X * G)
  wf <- mfrm_workflow(z$d, "Person", c("Rater", "Criterion"), "interaction", fit = f) |>
    step_mfrm_diagnose(dff_group = "G", dff_method = "raju_welch", dff_min_obs = 5L)
  req <- list(group = "G", covariate = "X", at = c(0, 3), reference = 0, primary = 3)
  md <- render_mfrm_report(wf, group_contrasts = req, include_rater_cards = FALSE)
  opening <- strsplit(md, "## Method", fixed = TRUE)[[1L]][1L]
  expect_match(opening, "Rater severity across groups (DFF)", fixed = TRUE)
  expect_match(opening, "Latent ability difference in logits", fixed = TRUE)
  expect_match(opening, "1 minus 0", fixed = TRUE)
  expect_match(opening, "pointwise intervals", fixed = TRUE)
  expect_match(opening, "2 provided, 1 withheld", fixed = TRUE)
  expect_match(opening, "Primary comparison.*withheld.*extrapolation")
  expect_false(grepl("group_refit_", md, fixed = TRUE))

  req$adjust <- "bonferroni"
  req$anchor_levels <- c("R2", "R3", "R4")
  req$anchor_reason <- "Prespecified anchor sensitivity analysis"
  gaps <- summary(f, group_contrasts = req, se_type = "sandwich")$group_contrasts
  refit <- attr(gaps, "refit_manifest", exact = TRUE)
  expect_identical(refit[["calibration_mfrmr"]], as.character(getNamespaceVersion("mfrmr")))
  expect_false(identical(refit[["parameters_sha256"]], f$provenance$manifest[["parameters_sha256"]]))
  md <- render_mfrm_report(wf, group_contrasts = req, contrast_se_type = "sandwich",
                           include_rater_cards = FALSE)
  opening <- strsplit(md, "## Method", fixed = TRUE)[[1L]][1L]
  expect_match(opening, "Bonferroni intervals across all 3 rows", fixed = TRUE)
  expect_match(opening, "Rater split refit", fixed = TRUE)
  expect_false(grepl("pointwise intervals", md, ignore.case = TRUE))
  expect_match(md, "separate calibration", fixed = TRUE)
  expect_match(md, f$provenance$manifest[["parameters_sha256"]], fixed = TRUE)
  for (key in c("mfrmr", "R", "parameters_sha256")) {
    field <- if (key == "parameters_sha256") key else paste0("calibration_", key)
    expect_match(md, paste0("group_refit_", key, " | ", refit[[field]]), fixed = TRUE)
  }
  expect_identical(wf$fit$provenance, f$provenance)
})
