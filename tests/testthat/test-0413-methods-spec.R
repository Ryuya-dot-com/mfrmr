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
  expect_match(ms_fit, "mfrmr \\(version 0\\.4\\.13\\)")
  expect_match(ms_fit, "negatively oriented")
  expect_match(ms_fit, "centered to sum to zero \\(mean = 0 logits\\) across all levels")
  expect_match(ms_fit, "freely estimated mean .* and freely estimated SD")
  expect_match(ms_fit, "Primary person measures used EAP")
  expect_match(ms_fit, "inference status: ready")

  md <- render_mfrm_report(wf, format = "markdown")
  expect_true(grepl("Model Specification and Scale Identification \\(Methods Draft\\)", md))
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
