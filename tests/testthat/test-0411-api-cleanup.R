test_that("0.4.11 unexports internal helpers and keeps 44 public functions", {
  exps <- getNamespaceExports("mfrmr")
  expect_false("mfrmr_output_guide" %in% exps)
  expect_false("convert_mfrm_metric" %in% exps)
  expect_true("mfrm_batch_fit" %in% exps)
  expect_true("mfrm_testlet_batch_fit" %in% exps)
  expect_equal(length(exps), 44L)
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
                      score = "Score", method = "MML")
  s_mml <- summary(diagnose_mfrm(fit_mml))
  expect_match(paste(capture.output(print(s_mml)), collapse = "\n"),
               "uncorrected lz; lz\\* requires unpenalized JML")

  diag_off <- diagnose_mfrm(fit_jml, include_person_fit = FALSE)
  expect_null(diag_off$person_fit)
  expect_null(summary(diag_off)$person_fit)
})

test_that("mfrm_analysis preserves positions 1-7, routes stage lists, and rejects unnamed extras", {
  expect_lte(length(formals(mfrm_analysis)), 22L)
  expect_identical(names(formals(mfrm_analysis))[1:8],
                   c("data", "person", "facets", "score", "model", "method", "step_facet", "..."))
  ratings <- load_mfrmr_data("example_core")

  # 7th positional argument maps to step_facet (CRAN 0.3.2 compatibility)
  wf_pos <- mfrm_analysis(ratings, "Person", c("Rater", "Criterion"), "Score",
                          "PCM", "MML", "Rater")
  fit_ref <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                      model = "PCM", method = "MML", step_facet = "Rater")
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
    measure = list(step_facet = "Criterion", quad_points = 21L),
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
    quad_points = 21L,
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
                  measure = list(weight = "W")),
    "unweighted"
  )
})

test_that("deprecated aliases warn while fit_mfrm empirical_bayes stays quiet", {
  ratings <- load_mfrmr_data("example_core")
  expect_warning(
    wf <- tidymfrm(ratings, "Person", c("Rater", "Criterion"), "Score"),
    "deprecated", ignore.case = TRUE
  )
  expect_s3_class(wf, "tidymfrm")

  expect_no_warning(
    fit_eb <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                       facet_shrinkage = "empirical_bayes")
  )
  expect_true("ShrunkEstimate" %in% names(fit_eb$facets))

  fit_base <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score")
  expect_warning(
    fit_sh <- apply_empirical_bayes_shrinkage(fit_base, shrink_person = TRUE),
    "deprecated", ignore.case = TRUE
  )
  expect_equal(fit_sh$facets$ShrunkEstimate, fit_eb$facets$ShrunkEstimate, tolerance = 1e-10)
  expect_true("ShrunkEstimate" %in% names(fit_sh$person))
})

test_that("format_mfrm_table supports data.frame, anonymize is removed, and Word headers stay readable", {
  ratings <- load_mfrmr_data("example_core")
  wf <- mfrm_analysis(ratings, "Person", c("Rater", "Criterion"), "Score")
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
    render_mfrm_report(wf, format = "docx", file = tmp)
    expect_true(file.exists(tmp))
    txt <- paste(officer::docx_summary(officer::read_docx(tmp))$text, collapse = " ")
    expect_match(txt, "Universe Var")
    expect_false(grepl("UniverseV", txt, fixed = TRUE))
  }
})
