test_that("Internal helpers stay private alongside the new group contrast API", {
  exps <- getNamespaceExports("mfrmr")
  expect_false("mfrmr_output_guide" %in% exps)
  expect_false("convert_mfrm_metric" %in% exps)
  expect_true("mfrm_batch_fit" %in% exps)
  expect_true("mfrm_testlet_batch_fit" %in% exps)
  expect_true("mfrm_group_contrasts" %in% exps)
  # Pin the previous public surface by name so a silent replacement also fails.
  previous <- c(
    "analyze_dff", "anchor_to_baseline", "apply_empirical_bayes_shrinkage", "augment",
    "check_mfrm_connectivity", "check_mfrm_testlet_design", "classification_table",
    "compare_mfrm", "compute_information", "compute_person_fit_indices",
    "describe_mfrm_data", "detect_anchor_drift", "diagnose_mfrm", "estimate_bias",
    "export_facets_tables", "fair_average_table", "fit_mfrm", "fit_mfrm_drift",
    "fit_mfrm_testlet", "format_mfrm_table", "glance", "interrater_agreement",
    "load_mfrmr_data", "make_anchor_table", "mfrm_analysis", "mfrm_anchor_sensitivity",
    "mfrm_batch_fit", "mfrm_calibration_bundle", "mfrm_change_design",
    "mfrm_change_estimates", "mfrm_contrasts", "mfrm_d_study", "mfrm_g_study",
    "mfrm_group_contrasts", "mfrm_plan_comparison", "mfrm_step_thresholds",
    "mfrm_testlet_batch_fit", "mfrm_workflow", "render_mfrm_report",
    "score_mfrm_bundle", "step_mfrm_diagnose", "step_mfrm_gtheory", "step_mfrm_measure",
    "tidy", "tidymfrm"
  )
  expect_setequal(exps, c(previous, "simulate_mfrm_ratings", "mfrmr_viewer"))
  expect_length(exps, 47L)
})

test_that("export_facets_tables supports list format and restores Excel widths and decimals", {
  fit <- readRDS(system.file("examples", "bias-jml.rds", package = "mfrmr"))$fit
  lst <- export_facets_tables(fit, format = "list",
                              interaction_facets = c("Rater", "Criterion"))
  expect_type(lst, "list")
  expect_identical(names(lst), c("Table 7 - Measures",
                                 "Table 13 - Local bias",
                                 "Table 14 - Pairwise bias"))
  expect_true(is.data.frame(lst[[1L]]))
  expect_equal(lst[[1L]]$Measure, c(fit$person$Estimate, fit$facets$Estimate))
  expect_true(length(attr(lst, "notes", exact = TRUE)) == 3L)
  expect_true(length(attr(lst, "details", exact = TRUE)) == 3L)
  expect_error(export_facets_tables(fit, format = "pdf"), "xlsx")

  if (requireNamespace("openxlsx", quietly = TRUE)) {
    tmp_xlsx <- tempfile(fileext = ".xlsx")
    on.exit(unlink(tmp_xlsx), add = TRUE)
    export_facets_tables(fit, tmp_xlsx, interaction_facets = c("Rater", "Criterion"))
    wb <- openxlsx::loadWorkbook(tmp_xlsx)
    styles_xml <- paste(wb$styleObjects |> lapply(`[[`, "style") |>
                        vapply(function(s) paste(s$numFmt$formatCode, collapse = ""), character(1)),
                        collapse = "|")
    expect_match(styles_xml, "0\\.000")
    expect_true(length(wb$colWidths[[1L]]) > 0L)
  }
})

test_that("diagnose_mfrm attaches person_fit and states MML vs JML basis accurately", {
  ratings <- load_mfrmr_data("example_core")
  fit_jml <- fit_mfrm(ratings, person = "Person", facets = c("Rater", "Criterion"),
                      score = "Score", method = "JML")
  diag_jml <- diagnose_mfrm(fit_jml)
  expect_s3_class(diag_jml$person_fit, "mfrm_person_fit_indices")
  expect_true(all(c("lz", "lz_star", "ReportIndex", "ReportValue") %in% names(diag_jml$person_fit)))
  expect_identical(compute_person_fit_indices(diag_jml), diag_jml$person_fit)
  expect_equal(diag_jml$person_fit$lz_star, compute_person_fit_indices(fit_jml)$lz_star)
  s_jml <- summary(diag_jml)
  expect_s3_class(s_jml$person_fit, "summary.mfrm_person_fit_indices")
  expect_match(paste(capture.output(print(s_jml)), collapse = "\n"), "Person fit \\(lz\\*\\):")

  fit_mml <- fit_mfrm(ratings, person = "Person", facets = c("Rater", "Criterion"),
                      score = "Score", method = "MML",
                      control = list(mml_integration = "fixed", quad_points = 15L))
  s_mml <- summary(diagnose_mfrm(fit_mml))
  expect_match(paste(capture.output(print(s_mml)), collapse = "\n"),
               "uncorrected lz; lz\\* requires unpenalized JML")

  diag_off <- diagnose_mfrm(fit_jml, include_person_fit = FALSE)
  expect_null(diag_off$person_fit)
  expect_null(summary(diag_off)$person_fit)
})

test_that("summary(wf) and summary(fit) print concise parameter tables", {
  ratings <- load_mfrmr_data("example_core")
  wf <- mfrm_analysis(
    ratings, "Person", c("Rater", "Criterion"), "Score",
    measure = list(control = list(mml_integration = "fixed", quad_points = 15L))
  )
  sw <- summary(wf)
  expect_s3_class(sw, "summary.tidymfrm")
  out_wf <- capture.output(print(sw))
  expect_lt(length(out_wf), 60L)
  txt_wf <- paste(out_wf, collapse = "\n")
  expect_match(txt_wf, "Many-Facet Workflow Summary")
  expect_match(txt_wf, "Facet Estimates \\(posterior-integrated MML fit\\):")
  expect_match(txt_wf, "Category Steps:")
  expect_false(grepl("\\$dff", txt_wf))

  out_fit <- capture.output(print(summary(wf$fit)))
  txt_fit <- paste(out_fit, collapse = "\n")
  expect_match(txt_fit, "LogLik:")
  expect_match(txt_fit, "Facet Estimates \\(posterior-integrated MML fit\\):")
  expect_match(txt_fit, "Category Steps:")
  expect_match(txt_fit, "Person Summary:")
  expect_false(grepl("MeanAbility\\s+[-0-9]*\\.[0-9]{6,}", txt_fit))
})

test_that("multi-facet PCM requires explicit step_facet while single-facet PCM works", {
  ratings <- load_mfrmr_data("example_core")
  expect_error(
    fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score", model = "PCM"),
    "Specify `step_facet`"
  )
  expect_error(
    mfrm_analysis(ratings, "Person", c("Rater", "Criterion"), "Score", model = "PCM"),
    "Specify `step_facet`"
  )
  expect_error(
    fit_mfrm_testlet(ratings, person = "Person", testlet = "Rater",
                     facets = c("Rater", "Criterion"), score = "Score", model = "PCM"),
    "Specify `step_facet`"
  )
  f_one <- fit_mfrm(ratings, "Person", "Criterion", "Score", model = "PCM",
                    control = list(mml_integration = "fixed", quad_points = 15L))
  expect_identical(f_one$encoding$step_facet, "Criterion")
})

test_that("mfrm_analysis preserves positions 1-7, routes stage lists, and rejects unnamed extras", {
  expect_lte(length(formals(mfrm_analysis)), 22L)
  expect_identical(names(formals(mfrm_analysis))[1:8],
                   c("data", "person", "facets", "score", "model", "method", "step_facet", "..."))
  ratings <- load_mfrmr_data("example_core")
  fast_ctrl <- list(mml_integration = "fixed", quad_points = 15L)

  # 7th positional argument maps to step_facet (CRAN 0.3.2 compatibility)
  wf_pos <- mfrm_analysis(ratings, "Person", c("Rater", "Criterion"), "Score",
                          "PCM", "MML", "Rater", control = fast_ctrl)
  fit_ref <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                      model = "PCM", method = "MML", step_facet = "Rater",
                      control = fast_ctrl)
  expect_identical(wf_pos$fit$encoding$step_facet, "Rater")
  expect_equal(as.numeric(logLik(wf_pos$fit)), as.numeric(logLik(fit_ref)), tolerance = 1e-8)

  # 8th positional argument stops with a migration message
  expect_error(
    mfrm_analysis(ratings, "Person", c("Rater", "Criterion"), "Score",
                  "GPCM", "MML", "Common", "Criterion"),
    "Name arguments after 'step_facet'"
  )

  wf_list <- mfrm_analysis(
    ratings,
    person = "Person",
    facets = c("Rater", "Criterion"),
    score = "Score",
    model = "PCM",
    measure = list(step_facet = "Criterion", control = fast_ctrl),
    gtheory = list(target_g = 0.85),
    diagnose = list(mnsq_range = c(0.6, 1.4), fit_method = "plugin")
  )
  wf_dots <- mfrm_analysis(
    ratings,
    person = "Person",
    facets = c("Rater", "Criterion"),
    score = "Score",
    model = "PCM",
    step_facet = "Criterion",
    control = fast_ctrl,
    target_g = 0.85,
    mnsq_range = c(0.6, 1.4),
    fit_method = "plugin"
  )
  expect_equal(coef(wf_list$fit), coef(wf_dots$fit), tolerance = 1e-10)
  expect_equal(wf_list$diagnostics$mnsq_range, c(0.6, 1.4))
  expect_identical(wf_list$diagnostics$fit_method, "plugin")

  expect_error(
    mfrm_analysis(ratings, "Person", c("Rater", "Criterion"), "Score",
                  bogus_arg = 1),
    "Unknown argument"
  )
  expect_error(
    mfrm_analysis(ratings, "Person", c("Rater", "Criterion"), "Score",
                  step_facet = "Criterion",
                  measure = list(step_facet = "Rater")),
    "both at top level"
  )
  expect_error(
    mfrm_analysis(ratings, "Person", c("Rater", "Criterion"), "Score",
                  measure = list(123)),
    "must be named"
  )
  expect_error(
    mfrm_analysis(ratings, "Person", c("Rater", "Criterion"), "Score",
                  measure = list(nonexistent_opt = 1)),
    "Unknown option"
  )

  ratings_w <- ratings
  ratings_w$W <- 1
  expect_warning(
    mfrm_analysis(ratings_w, "Person", c("Rater", "Criterion"), "Score",
                  measure = list(weight = "W", control = fast_ctrl)),
    "unweighted"
  )
})

test_that("deprecated aliases warn while fit_mfrm empirical_bayes stays quiet", {
  ratings <- load_mfrmr_data("example_core")
  fast_ctrl <- list(mml_integration = "fixed", quad_points = 15L)
  expect_warning(
    wf <- tidymfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                   measure = list(control = fast_ctrl)),
    "deprecated", ignore.case = TRUE
  )
  expect_s3_class(wf, "tidymfrm")

  expect_no_warning(
    fit_eb <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                       facet_shrinkage = "empirical_bayes", control = fast_ctrl)
  )
  expect_true("ShrunkEstimate" %in% names(fit_eb$facets))

  fit_base <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                       control = fast_ctrl)
  expect_warning(
    fit_sh <- apply_empirical_bayes_shrinkage(fit_base, shrink_person = TRUE),
    "deprecated", ignore.case = TRUE
  )
  expect_equal(fit_sh$facets$ShrunkEstimate, fit_eb$facets$ShrunkEstimate, tolerance = 1e-10)
  expect_true("ShrunkEstimate" %in% names(fit_sh$person))
})

test_that("format_mfrm_table supports data.frame, anonymize is removed, and Word headers stay readable", {
  ratings <- load_mfrmr_data("example_core")
  wf <- mfrm_analysis(
    ratings, "Person", c("Rater", "Criterion"), "Score",
    measure = list(control = list(mml_integration = "fixed", quad_points = 15L))
  )
  df <- format_mfrm_table(wf, component = "raters", engine = "data.frame", digits = 2L)
  expect_s3_class(df, "data.frame")
  df_fit <- format_mfrm_table(wf$fit, component = "raters", engine = "data.frame", digits = 2L)
  expect_true(is.character(attr(df_fit, "caption", exact = TRUE)))

  expect_false("anonymize" %in% names(formals(render_mfrm_report)))
  md <- render_mfrm_report(wf, format = "markdown")
  expect_match(md, "Many-Facet Measurement")

  if (requireNamespace("officer", quietly = TRUE) &&
      requireNamespace("flextable", quietly = TRUE)) {
    tmp <- tempfile(fileext = ".docx")
    on.exit(unlink(tmp), add = TRUE)
    if (identical(Sys.getenv("NOT_CRAN"), "true")) {
      render_mfrm_report(wf, format = "docx", file = tmp)
    } else {
      writer <- mfrmr:::.mfrm_docx_writer(3L)
      doc <- writer(officer::read_docx(), "Variance",
                    data.frame(Component = "Person", UniverseVar = 0.512, stringsAsFactors = FALSE))
      print(doc, target = tmp)
    }
    expect_true(file.exists(tmp))
    txt <- paste(officer::docx_summary(officer::read_docx(tmp))$text, collapse = " ")
    expect_match(txt, "Universe Var")
    expect_false(grepl("UniverseV", txt, fixed = TRUE))
  }
})
