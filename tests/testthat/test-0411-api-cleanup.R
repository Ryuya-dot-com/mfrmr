test_that("0.4.11 unexports internal helpers and keeps 44 public functions", {
  exps <- getNamespaceExports("mfrmr")
  expect_false("mfrmr_output_guide" %in% exps)
  expect_false("convert_mfrm_metric" %in% exps)
  expect_true("mfrm_batch_fit" %in% exps)
  expect_true("mfrm_testlet_batch_fit" %in% exps)
  expect_equal(length(exps), 44L)
})

test_that("export_facets_tables supports format = 'list' without openxlsx", {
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
})

test_that("diagnose_mfrm computes person_fit automatically and caches it", {
  ratings <- load_mfrmr_data("example_core")
  fit <- fit_mfrm(ratings, person = "Person", facets = c("Rater", "Criterion"),
                  score = "Score", method = "JML")
  diag <- diagnose_mfrm(fit)
  expect_s3_class(diag$person_fit, "mfrm_person_fit_indices")
  expect_true(all(c("lz", "lz_star", "ReportIndex", "ReportValue") %in% names(diag$person_fit)))
  expect_identical(compute_person_fit_indices(diag), diag$person_fit)
  expect_equal(diag$person_fit$lz_star, compute_person_fit_indices(fit)$lz_star)
  s <- summary(diag)
  expect_s3_class(s$person_fit, "summary.mfrm_person_fit_indices")
  out_txt <- paste(capture.output(print(s)), collapse = "\n")
  expect_match(out_txt, "Person fit \\(lz/lz\\*\\):")

  diag_off <- diagnose_mfrm(fit, include_person_fit = FALSE)
  expect_null(diag_off$person_fit)
  expect_null(summary(diag_off)$person_fit)
})

test_that("mfrm_analysis compresses signature, routes stage lists, and validates conflicts", {
  expect_lte(length(formals(mfrm_analysis)), 22L)
  ratings <- load_mfrmr_data("example_core")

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

test_that("format_mfrm_table supports engine = 'data.frame' and render_mfrm_report stays intact", {
  ratings <- load_mfrmr_data("example_core")
  wf <- mfrm_analysis(ratings, "Person", c("Rater", "Criterion"), "Score")
  df <- format_mfrm_table(wf, component = "raters", engine = "data.frame", digits = 2L)
  expect_s3_class(df, "data.frame")
  df_fit <- format_mfrm_table(wf$fit, component = "raters", engine = "data.frame", digits = 2L)
  expect_true(is.character(attr(df_fit, "caption", exact = TRUE)))

  md <- render_mfrm_report(wf, format = "markdown", anonymize = TRUE)
  expect_match(md, "Person_[0-9]{2}")
  expect_false(grepl("P0[0-9]{2}", md))
  if (requireNamespace("officer", quietly = TRUE)) {
    tmp <- tempfile(fileext = ".docx")
    on.exit(unlink(tmp), add = TRUE)
    render_mfrm_report(wf, format = "docx", file = tmp, anonymize = TRUE)
    expect_true(file.exists(tmp))
    txt <- paste(officer::docx_summary(officer::read_docx(tmp))$text, collapse = " ")
    expect_match(txt, "Rater_[0-9]{2}")
    expect_false(grepl("P0[0-9]{2}", txt))
  }
})
