test_that("methods_specification accurately reports MML modes, polarity, centering, GPCM, JML, and CML", {
  d <- load_mfrmr_data("example_core")

  # 1. Default MML RSM + Markdown / HTML / docx report parity
  wf <- mfrm_analysis(d, "Person", c("Rater", "Criterion"), "Score", model = "RSM", method = "MML")
  ms_fit <- summary(wf$fit)$methods_specification
  ms_wf <- summary(wf)$methods_specification
  expect_type(ms_fit, "character")
  expect_identical(ms_fit, ms_wf)
  expect_match(ms_fit, "Rating Scale Model \\(RSM\\)")
  expect_match(ms_fit, "marginal maximum likelihood \\(MML\\)")
  expect_match(ms_fit, sprintf("mfrmr \\(version %s\\)", gsub("\\.", "\\\\.", as.character(utils::packageVersion("mfrmr")))))
  expect_match(ms_fit, "negatively oriented")
  expect_match(ms_fit, "centered to sum to zero \\(mean = 0 logits\\) across all levels")
  expect_match(ms_fit, "freely estimated mean .* and freely estimated SD")
  expect_match(ms_fit, "Primary person measures used EAP")
  expect_match(ms_fit, "inference status: ready")

  md <- render_mfrm_report(wf, format = "markdown")
  expect_true(grepl("Model Specification and Scale Identification", md))
  expect_true(grepl(ms_wf, md, fixed = TRUE))

  tf_html <- tempfile(fileext = ".html")
  on.exit(unlink(tf_html), add = TRUE)
  render_mfrm_report(wf, format = "html", file = tf_html)
  expect_true(grepl("Model Specification and Scale Identification", paste(readLines(tf_html, warn = FALSE), collapse = " ")))

  if (requireNamespace("officer", quietly = TRUE)) {
    tf_docx <- tempfile(fileext = ".docx")
    on.exit(unlink(tf_docx), add = TRUE)
    render_mfrm_report(wf, format = "docx", file = tf_docx)
    doc <- officer::read_docx(tf_docx)
    doc_txt <- paste(officer::docx_summary(doc)$text, collapse = " ")
    expect_true(grepl("Model Specification and Scale Identification", doc_txt, fixed = TRUE))
    expect_true(grepl("freely estimated mean", doc_txt, fixed = TRUE))
  }

  # 2. Fixed N(0,1) MML vs zero-mean estimated-SD MML (~ 0)
  f_fix <- suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                                     model = "RSM", method = "MML",
                                     population_formula = NULL, population_sd = 1))
  ms_fix <- summary(f_fix)$methods_specification
  expect_match(ms_fix, "fixed at N\\(0, 1\\^2\\)")

  f_z0 <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                   model = "RSM", method = "MML", population_formula = ~ 0)
  ms_z0 <- summary(f_z0)$methods_specification
  expect_match(ms_z0, "zero-mean normal N\\(0, SD\\^2\\)")
  expect_match(ms_z0, "freely estimated SD")

  # 3. Latent regression MML
  db <- load_mfrmr_data("example_bias")
  pd <- unique(db[, c("Person", "Group")])
  f_reg <- fit_mfrm(db, "Person", c("Rater", "Criterion"), "Score",
                    method = "MML", population_formula = ~ Group, person_data = pd)
  expect_match(summary(f_reg)$methods_specification, "latent regression on GroupB")

  # 4. Positive orientation + GPCM scale-unit constraint
  f_gpcm <- suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                                      model = "GPCM", slope_facet = "Criterion",
                                      positive_facets = "Rater",
                                      spec = list(gpcm_mml_identification = "fixed_standard_normal")))
  ms_g <- summary(f_gpcm)$methods_specification
  expect_match(ms_g, "Criterion was negatively oriented")
  expect_match(ms_g, "Rater was positively oriented")
  expect_match(ms_g, "greater leniency or easiness")
  expect_match(ms_g, "scale unit identified via a standard-normal N\\(0, 1\\) person distribution")
  expect_match(ms_g, "SD fixed at 1 logit\\)")
  expect_match(ms_g, "Primary person measures used EAP with ")

  # 5. JML noncenter_facet and CML with anchor constraints
  f_nc <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                   model = "RSM", method = "JML", noncenter_facet = "Rater")
  ms_nc <- summary(f_nc)$methods_specification
  expect_match(ms_nc, "Rater was left uncentered")
  expect_match(ms_nc, "jointly with facet locations")

  anc <- data.frame(Facet = "Rater", Level = "R01", Anchor = 0.0, stringsAsFactors = FALSE)
  f_cml <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                    model = "RSM", method = "CML", anchors = anc)
  ms_cml <- summary(f_cml)$methods_specification
  expect_match(ms_cml, "conditioned out via sufficient total scores")
  expect_match(ms_cml, "Rater was left uncentered \\(free origin\\)")
  expect_match(ms_cml, "1 fixed facet element\\(s\\)")
})

test_that("render_mfrm_report supports APA style, anchor/DFF tables, workflow methods, and include_plots", {
  db <- load_mfrmr_data("example_bias")
  persons <- sort(unique(db$Person))
  g3 <- setNames(rep(c("G1", "G2", "G3"), length.out = length(persons)), persons)
  db$Group3 <- g3[db$Person]
  wf <- mfrm_analysis(
    db, "Person", c("Rater", "Criterion"), "Score",
    model = "RSM", method = "MML", dff_group = "Group3",
    cut_scores = 2.5,
    testlet = "Rater",
    measure = list(quad_points = 15L),
    diagnose = list(dff_method = "cml_lrt", dff_purify = TRUE, dff_min_obs = 10L)
  )

  # Workflow methods_specification includes DFF/purification and companion testlet
  ms_wf <- summary(wf)$methods_specification
  expect_match(ms_wf, "Differential facet functioning \\(DFF\\)")
  expect_match(ms_wf, "3-group omnibus tests")
  expect_match(ms_wf, "stepwise purification")
  expect_match(ms_wf, "random-testlet")

  # APA Markdown
  md_apa <- render_mfrm_report(wf, format = "markdown", style = "apa")
  expect_true(grepl("## Method", md_apa, fixed = TRUE))
  expect_true(grepl("## Results", md_apa, fixed = TRUE))
  expect_true(grepl("**Table 1**", md_apa, fixed = TRUE))
  expect_true(grepl("*Note.*", md_apa, fixed = TRUE))
  expect_true(grepl("Eckes", md_apa, fixed = TRUE))
  expect_true(grepl("Aryadoust", md_apa, fixed = TRUE))
  expect_true(grepl("RULER", md_apa, fixed = TRUE))
  expect_true(grepl("DFF purification and anchors", md_apa, fixed = TRUE))

  # APA HTML with embedded Base64 plots
  tf_html <- tempfile(fileext = ".html")
  on.exit(unlink(tf_html), add = TRUE)
  html_apa <- render_mfrm_report(wf, format = "html", file = tf_html,
                                 style = "apa", include_plots = TRUE)
  expect_true(grepl("border-top:2px solid #000000", html_apa, fixed = TRUE))
  expect_true(grepl("<img src=\"data:image/png;base64,", html_apa, fixed = TRUE))
  expect_true(grepl("<strong>Figure 1</strong>", html_apa, fixed = TRUE))

  # APA Markdown with saved PNG files
  tf_md <- tempfile(fileext = ".md")
  fig_dir <- paste0(tools::file_path_sans_ext(tf_md), "_files")
  on.exit({ unlink(tf_md); unlink(fig_dir, recursive = TRUE) }, add = TRUE)
  md_fig <- render_mfrm_report(wf, format = "markdown", file = tf_md,
                               style = "apa", include_plots = TRUE)
  expect_true(file.exists(file.path(fig_dir, "figure-1.png")))
  expect_true(grepl("figure-1.png", md_fig, fixed = TRUE))

  # APA Word docx with embedded image
  if (requireNamespace("officer", quietly = TRUE)) {
    tf_docx <- tempfile(fileext = ".docx")
    on.exit(unlink(tf_docx), add = TRUE)
    render_mfrm_report(wf, format = "docx", file = tf_docx,
                       style = "apa", include_plots = TRUE)
    z_files <- utils::unzip(tf_docx, list = TRUE)$Name
    expect_true(any(grepl("^word/media/.*\\.png$", z_files)))
    doc_txt <- paste(officer::docx_summary(officer::read_docx(tf_docx))$text, collapse = " ")
    expect_true(grepl("Method", doc_txt, fixed = TRUE))
    expect_true(grepl("Table 1", doc_txt, fixed = TRUE))
    expect_true(grepl("Figure 1", doc_txt, fixed = TRUE))
  }

  # Anchor constraints table appears for anchored fit
  d <- load_mfrmr_data("example_core")
  anc <- data.frame(Facet = "Rater", Level = "R01", Anchor = 0.0, stringsAsFactors = FALSE)
  fa <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "CML", anchors = anc)
  wfa <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score", fit = fa)
  md_anc <- render_mfrm_report(wfa, format = "markdown", style = "apa")
  expect_true(grepl("Anchor constraints", md_anc, fixed = TRUE))
  expect_true(grepl("Fixed element", md_anc, fixed = TRUE))

  # Validation checks
  expect_error(render_mfrm_report(wf, include_plots = NA), "TRUE or FALSE")
  b <- mfrm_calibration_bundle(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score"), "v-apa")
  sb <- score_mfrm_bundle(b, d[d$Person == "P001", ])
  expect_error(render_mfrm_report(sb, include_plots = TRUE), "scoring batch")
})

test_that("methods_specification truthfully distinguishes observed vs declared scale, weights, EB, and penalties", {
  d <- load_mfrmr_data("example_core")
  f_obs <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML")
  expect_match(summary(f_obs)$methods_specification, "observed [0-9]+-category scale.*bounds inferred from data")

  f_dec <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                    method = "MML", rating_min = 1, rating_max = 4)
  expect_match(summary(f_dec)$methods_specification, "declared 4-category scale \\(1 to 4\\)")

  dw <- d
  dw$W <- ifelse(seq_len(nrow(dw)) %% 2L == 0L, 1.0, 1.5)
  f_w <- suppressWarnings(fit_mfrm(dw, "Person", c("Rater", "Criterion"), "Score",
                                   weight = "W", method = "MML"))
  expect_match(summary(f_w)$methods_specification, "observation weights from column 'W'")

  f_eb <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                   method = "MML", facet_shrinkage = "empirical_bayes")
  expect_match(summary(f_eb)$methods_specification, "empirical Bayes shrinkage")

  f_pen <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                    method = "MML", facet_shrinkage = "laplace", facet_prior_sd = 2)
  expect_match(summary(f_pen)$methods_specification, "ridge penalties \\(facet L2 = 0\\.25\\)")

  # Standalone testlet and drift methods_specification
  ft <- fit_mfrm_testlet(d, "Person", "Rater", c("Rater", "Criterion"), "Score",
                         model = "RSM", quad_points = 15L, inner_quad_points = 9L)
  ms_t <- summary(ft)$methods_specification
  expect_type(ms_t, "character")
  expect_match(ms_t, "random-testlet RSM model")
  expect_match(ms_t, "Gauss-Hermite quadrature")
  ft$provenance$manifest["calibration_mfrmr"] <- "0.4.15"
  expect_match(summary(ft)$methods_specification, "mfrmr (version 0.4.15)", fixed = TRUE)
  ct <- mfrm_contrasts(ft, list(pair = c(R01 = 1, R02 = -1)), "Rater")
  expect_identical(ct$design$CalibrationVersion, "0.4.15")

  dd <- d
  dd$Wave <- rep(c("W1", "W2"), length.out = nrow(dd))
  fd <- suppressWarnings(fit_mfrm_drift(dd, "Person", "Rater", "Wave", "Score",
                                        facets = "Criterion", model = "RSM",
                                        drift_mode = "static", quad_points = 21L))
  ms_d <- summary(fd)$methods_specification
  expect_type(ms_d, "character")
  expect_match(ms_d, "dynamic Markov rater-severity drift RSM model")
  expect_match(ms_d, "2 wave\\(s\\)")
  expect_match(ms_d, paste0("mfrmr (version ", getNamespaceVersion("mfrmr"), ")"), fixed = TRUE)
  fd$package_version <- NULL
  expect_match(summary(fd)$methods_specification, "mfrmr (version unknown)", fixed = TRUE)
})

test_that("APA style formats rater cards, scoring batches, splits Table S1, embeds multi-group DFF forest plot, and fixes separation note", {
  db <- load_mfrmr_data("example_bias")
  persons <- sort(unique(db$Person))
  g3 <- setNames(rep(c("G1", "G2", "G3"), length.out = length(persons)), persons)
  db$Group3 <- g3[db$Person]
  wf <- mfrm_analysis(
    db, "Person", c("Rater", "Criterion"), "Score",
    model = "RSM", method = "MML", dff_group = "Group3",
    measure = list(quad_points = 15L),
    diagnose = list(dff_method = "raju_welch", dff_min_obs = 10L)
  )

  # Core vs supplementary separation and APA renamed columns
  md_apa <- render_mfrm_report(wf, format = "markdown", style = "apa")
  expect_true(grepl("## Appendix: Supplementary Audit Tables", md_apa, fixed = TRUE))
  expect_true(grepl("**Table S1**", md_apa, fixed = TRUE))
  expect_true(grepl("| Fair(M) |", md_apa, fixed = TRUE))
  expect_true(grepl("| Logit |", md_apa, fixed = TRUE))
  expect_true(grepl("| Infit |", md_apa, fixed = TRUE))

  # Word APA uses Table S1 and splits wide tables via .mfrm_docx_writer
  if (requireNamespace("officer", quietly = TRUE)) {
    tf_docx <- tempfile(fileext = ".docx")
    on.exit(unlink(tf_docx), add = TRUE)
    render_mfrm_report(wf, format = "docx", file = tf_docx, style = "apa", include_plots = TRUE)
    doc_txt <- paste(officer::docx_summary(officer::read_docx(tf_docx))$text, collapse = " ")
    expect_true(grepl("Table 1", doc_txt, fixed = TRUE))
    expect_true(grepl("Table S1", doc_txt, fixed = TRUE))
    expect_true(grepl("Multi-Group DFF Pairwise Contrast Forest Plot", doc_txt, fixed = TRUE))
  }

  # Rater card and scoring batch respect style = "apa"
  rc_def <- render_mfrm_report(wf, rater = "R01", format = "html", style = "default")
  rc_apa <- render_mfrm_report(wf, rater = "R01", format = "html", style = "apa")
  expect_false(identical(rc_def, rc_apa))
  expect_true(grepl("border-top:2px solid #000000", rc_apa, fixed = TRUE))
  expect_true(grepl("<strong>Table 1</strong>", rc_apa, fixed = TRUE))

  b <- mfrm_calibration_bundle(wf$fit, "v-apa-batch")
  sb <- score_mfrm_bundle(b, db[db$Person == persons[1L], ])
  sb_def <- render_mfrm_report(sb, format = "html", style = "default")
  sb_apa <- render_mfrm_report(sb, format = "html", style = "apa")
  expect_false(identical(sb_def, sb_apa))
  expect_true(grepl("border-top:2px solid #000000", sb_apa, fixed = TRUE))
  expect_true(grepl("<strong>Table 1</strong>", sb_apa, fixed = TRUE))

  # Non-contradictory origin-shifted guidance under isolated boundary separation
  d <- load_mfrmr_data("example_core")
  d_sep <- d
  d_sep$Score[d_sep$Rater == "R01"] <- min(d_sep$Score)
  f_sep <- suppressWarnings(fit_mfrm(d_sep, "Person", c("Rater", "Criterion"), "Score",
                                     model = "RSM", method = "MML"))
  out_sep <- paste(capture.output(print(summary(f_sep))), collapse = "\n")
  expect_false(grepl("use mfrm_contrasts() for pairwise differences", out_sep, fixed = TRUE))
  expect_match(out_sep, "anchor a non-extreme element to inspect healthy locations")

  # Default style is APA; explicit style = "default" keeps legacy diagnostic layout
  md_auto <- render_mfrm_report(wf, format = "markdown")
  expect_true(grepl("## Executive Summary", md_auto, fixed = TRUE))
  expect_true(grepl("## Method", md_auto, fixed = TRUE))
  expect_true(grepl("## Results", md_auto, fixed = TRUE))
  expect_true(grepl("**Table 1**", md_auto, fixed = TRUE))
  expect_true(grepl("**Table S1**", md_auto, fixed = TRUE))
  html_auto <- render_mfrm_report(wf, format = "html")
  expect_true(grepl("border-top:2px solid #000000", html_auto, fixed = TRUE))

  md_legacy <- render_mfrm_report(wf, format = "markdown", style = "default")
  expect_true(grepl("## Start here", md_legacy, fixed = TRUE))
  expect_true(grepl("## 1. Rating Design", md_legacy, fixed = TRUE))
})
