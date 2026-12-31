test_that("mfrm_analysis runs the full comparison and bootstrap workflow", {
  skip_on_cran()
  expect_warning(tidymfrm(
    mfrmr::load_mfrmr_data("example_core"),
    person = "Person", facets = c("Rater", "Criterion"), score = "Score"
  ), "deprecated", ignore.case = TRUE)
  utils::data("mfrmr_example_core", package = "mfrmr")

  comparisons <- c("JML", "JML_jeffreys", "CML")
  bootstrap_reps <- 10L
  withr::local_seed(20261126L)

  wf_mml <- mfrm_analysis(
    mfrmr_example_core,
    person = "Person",
    facets = c("Rater", "Criterion"),
    score = "Score",
    model = "RSM",
    method = "MML",
    compare_methods = comparisons,
    dff_group = "Group",
    cut_scores = c(2.5, 3.0),
    bootstrap = bootstrap_reps,
    threads = 1L
  )

  expect_s3_class(wf_mml, "tidymfrm")
  expect_true(wf_mml$connectivity$connected)
  expect_equal(wf_mml$connectivity$n_subsets, 1L)
  expect_true(wf_mml$fit$converged)
  expect_true(glance(wf_mml)$inference_ready)
  expect_identical(summary(wf_mml)$readiness$status, "ready")

  # S3 delegates (predict, coef, vcov, confint) work directly on tidymfrm
  nd <- data.frame(theta = c(-1, 0, 1), Rater = "R01", Criterion = "Content", stringsAsFactors = FALSE)
  pr <- predict(wf_mml, newdata = nd, type = "response")
  expect_length(pr, 3L)
  expect_true(all(pr >= 1 & pr <= 4))
  expect_gt(length(coef(wf_mml)), 0L)
  expect_true(is.matrix(vcov(wf_mml)))
  expect_equal(ncol(confint(wf_mml)), 2L)

  mc <- wf_mml$method_comparison
  expect_equal(nrow(mc), 1L + length(comparisons))
  expect_true(all(mc$Converged))
  expect_true(all(mc$PersonCor > 0.98))

  expect_equal(nrow(wf_mml$bootstrap), nrow(wf_mml$fit$facets))
  expect_true(all(wf_mml$bootstrap$BootstrapRequested == bootstrap_reps))
  expect_true(all(wf_mml$bootstrap$BootstrapAvailable <= bootstrap_reps))

  gs <- wf_mml$gtheory$g_study_summary
  expect_true(is.finite(gs$G))
  expect_true(gs$G >= gs$Phi - 1e-6)

  dff <- wf_mml$diagnostics$dff
  expect_s3_class(dff, "tbl_df")
  expect_true(nrow(dff) >= 2L)
  expect_true(all(is.finite(dff$Contrast)))

  # RajuSA-Welch pairwise bias populated in diagnostics
  expect_gt(nrow(wf_mml$diagnostics$bias$pairwise), 0L)
})

test_that("live estimation, planning and reporting form a complete workflow", {
  wf <- make_core_workflow()
  expect_true(summary(wf)$readiness$ready)
  expect_identical(glance(wf)$n_obs, nrow(wf$data))
  expect_true(all(is.finite(confint(wf))))
  expect_true(all(is.finite(tidy(wf, "raters")$estimate)))
  expect_equal(augment(wf)$Expected, as.numeric(predict(wf, type = "response")))
  expect_true(is.finite(wf$gtheory$g_study_summary$G))
  expect_gte(wf$gtheory$g_study_summary$G, wf$gtheory$g_study_summary$Phi - 1e-6)
  expect_gt(nrow(wf$diagnostics$dff), 0L)
  expect_match(render_mfrm_report(wf), "Inference readiness")
})

test_that("workflow recalibration ties the report and saved diagnostics to the current fit", {
  skip_on_cran()
  ratings <- load_mfrmr_data("example_core")
  original <- make_core_workflow()
  refit <- step_mfrm_measure(original, model = "PCM", step_facet = "Criterion")
  expect_null(refit$diagnostics)
  expect_null(summary(refit)$method_comparison)
  expect_identical(refit$gtheory, original$gtheory)
  expect_match(render_mfrm_report(refit), "No rater review is attached")

  diagnosed <- step_mfrm_diagnose(refit)
  expect_identical(augment(refit), augment(diagnosed))
  expect_gt(max(abs(augment(original)$Expected - augment(diagnosed)$Expected)), 0.01)

  legacy <- original
  legacy$diagnostics$fit_basis <- NULL
  expect_identical(augment(legacy), augment(original))
  expect_identical(summary(legacy)$rater_diagnostics, summary(original)$rater_diagnostics)
  legacy$fit <- refit$fit
  path <- tempfile(fileext = ".rds")
  on.exit(unlink(path))
  saveRDS(legacy, path)
  saved <- readRDS(path)
  expect_null(summary(saved)$rater_diagnostics)
  expect_null(summary(saved)$method_comparison)
  expect_identical(augment(saved), augment(diagnosed))
  expect_match(render_mfrm_report(saved, format = "html"), "No rater review is attached")
  expect_error(predict(saved, ratings[1L, ], type = "eap"), "EAP scoring of new ratings is unavailable")
})

test_that("Directional sensitivity, step_constraints, and category_support work through tidymfrm", {
  utils::data("mfrmr_example_core", package = "mfrmr")
  d0 <- mfrmr_example_core
  d1 <- mfrmr_example_core
  idx <- d1$Rater == "R01"
  d1$Score[idx] <- pmax(1L, d1$Score[idx] - 1L)

  measure <- function(d) mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score") |>
    step_mfrm_measure(method = "JML_jeffreys") |> step_mfrm_diagnose()
  wf0 <- measure(d0)
  wf1 <- measure(d1)

  r0 <- tidy(wf0, "raters")
  r1 <- tidy(wf1, "raters")
  # MKL-safe directional comparison
  expect_gt(round(r1$estimate[r1$term == "R01"], 4), round(r0$estimate[r0$term == "R01"], 4))
  expect_lt(round(r1$fair_m[r1$term == "R01"], 4), round(r0$fair_m[r0$term == "R01"], 4))
})

test_that("Workflow plots render and monochrome colors have equal RGB channels", {
  skip_on_cran()
  utils::data("mfrmr_example_core", package = "mfrmr")
  wf <- make_core_workflow()

  tmp_pdf <- tempfile(tmpdir = tempdir(), fileext = ".pdf")
  grDevices::pdf(tmp_pdf, width = 8, height = 6)
  on.exit({
    if (grDevices::dev.cur() > 1L) grDevices::dev.off()
    unlink(tmp_pdf)
  }, add = TRUE)

  palettes <- c("okabe_ito", "viridis", "monochrome")
  for (pal in palettes) {
    for (tp in c("wright", "raters", "steps", "dstudy", "persons")) {
      p <- plot(wf, type = tp, palette = pal, draw = TRUE)
      expect_s3_class(p, "ggplot")
    }
    dash <- plot(wf, type = "dashboard", palette = pal, draw = TRUE)
    expect_s3_class(dash, "tidymfrm_dashboard")
    # Keep scope visible even when optional notes are hidden.
    expect_true(all(vapply(dash[1:3], function(p) is.null(p$labels$caption), logical(1))))
    expect_identical(dash$fourth$labels$caption, "Random Rater, Criterion. Point projections only.")
  }
  noted <- plot(wf, type = "dashboard", draw = FALSE, show_notes = TRUE)
  expect_identical(names(noted), c("wright", "raters", "steps", "fourth"))
  expect_true(all(vapply(noted, function(p) !is.null(p$labels$caption), logical(1))))

  mono_cols <- mfrmr:::.mfrm_cvd_palette(5L, palette = "monochrome")
  rgb_mat <- grDevices::col2rgb(mono_cols)
  expect_equal(rgb_mat["red", ], rgb_mat["green", ])
  expect_equal(rgb_mat["green", ], rgb_mat["blue", ])
})

test_that("render_mfrm_report() and format_mfrm_table() respect Suggests and tempdir()", {
  saved <- read_example_bundle()
  wf <- mfrm_workflow(load_mfrmr_data(saved$dataset), "Person",
    c("Rater", "Criterion"), "Score", fit = saved$fit) |> step_mfrm_diagnose()

  md_tbl <- format_mfrm_table(wf, component = "raters", engine = "markdown", digits = 2L)
  expect_type(md_tbl, "character")
  expect_match(md_tbl, "R01")

  tmp_html <- tempfile(tmpdir = tempdir(), fileext = ".html")
  on.exit(unlink(tmp_html), add = TRUE)
  ht <- render_mfrm_report(wf, format = "html", file = tmp_html, digits = 2L)
  expect_true(file.exists(tmp_html))
  expect_match(ht, "<!DOCTYPE html>")
  expect_match(ht, "Inference readiness")



  # Disconnected islands warn before fitting; the planning failure stays visible.
  disc <- rbind(
    data.frame(Person = paste0("A", 1:6), Rater = "R1", Task = "T1", Score = c(1, 2, 3, 2, 3, 4)),
    data.frame(Person = paste0("B", 1:6), Rater = "R2", Task = "T2", Score = c(2, 3, 4, 1, 2, 3))
  )
  warnings <- character()
  wf_disc <- withCallingHandlers(mfrm_analysis(disc, "Person", c("Rater", "Task"), "Score", population_sd = 1),
    warning = function(w) {
      warnings <<- c(warnings, conditionMessage(w))
      invokeRestart("muffleWarning")
    })
  expect_true(any(grepl("Disconnected rating design", warnings, fixed = TRUE)))
  expect_match(summary(wf_disc)$gtheory_reason, "not identifiable")
})

test_that("a Word design report distinguishes input ratings from a fitted calibration", {
  skip_if_not_installed("officer")
  d <- load_mfrmr_data("example_core")
  d <- d[d$Person %in% head(unique(d$Person), 4L), ]
  workflow <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score")
  file <- tempfile(fileext = ".docx")
  on.exit(unlink(file), add = TRUE)
  render_mfrm_report(workflow, "docx", file = file)
  text <- officer::docx_summary(officer::read_docx(file))$text
  expect_true(any(grepl(paste(nrow(d), "complete ratings across 4 persons"), text, fixed = TRUE)))
  expect_true(any(grepl("No calibration result is attached", text, fixed = TRUE)))
})

test_that("the full Word report writes its tables and rater cards", {
  skip_on_cran()
  skip_if_not_installed("officer")
  wf <- make_core_workflow()
  tmp_docx <- tempfile(tmpdir = tempdir(), fileext = ".docx")
  on.exit(unlink(tmp_docx), add = TRUE)
  render_mfrm_report(wf, format = "docx", file = tmp_docx, digits = 2L)
  expect_true(file.exists(tmp_docx))
  expect_true("word/document.xml" %in% utils::unzip(tmp_docx, list = TRUE)$Name)
  content <- officer::docx_summary(officer::read_docx(tmp_docx))$text
  expect_true(any(grepl("^Table 1", content)))
  expect_true(any(grepl("Suggested focus", content, fixed = TRUE)))
  active <- if (identical(wf$diagnostics$fit_method, "posterior")) "Post. Infit" else "Infit"
  expect_true(active %in% content)
  expect_true(all(c("SE", "Real SE") %in% content) ||
              all(c("Model SE", "Real SE") %in% content) ||
              all(c("ModelSE", "RealSE") %in% content))
  expect_true(any(grepl("RealSE uses plug-in InfitMnSq", content, fixed = TRUE)))
  md_check <- render_mfrm_report(wf, format = "markdown", digits = 2L)
  expect_equal(length(gregexpr("RealSE uses plug-in InfitMnSq", md_check, fixed = TRUE)[[1L]]), 1L)
})

test_that("the workflow reports GMFRM discrimination and Markov rater drift", {
  skip_on_cran()
  utils::data("mfrmr_example_core", package = "mfrmr")
  d <- mfrmr_example_core
  d$Wave <- ifelse(as.integer(factor(d$Person)) <= 24L, "T1", "T2")

  expect_warning(
    wf <- mfrm_analysis(
      d,
      person = "Person",
      facets = c("Rater", "Criterion"),
      score = "Score",
      model = "GMFRM",
      step_facet = "Criterion",
      slope_facet = "Criterion",
      occasion = "Wave",
      quad_points = 21L,
      drift_quad_points = 31L
    ),
    "Dynamic drift:.*Companion Markov drift audit"
  )
  expect_s3_class(wf, "tidymfrm")
  expect_equal(wf[["drift"]]$checks$QuadraturePoints, 31L)
  expect_equal(wf[["drift"]]$settings$quad_points, 31L)
  printed <- capture.output(print(wf))
  expect_equal(sum(grepl("^\\* Dynamic drift \\|", printed)), 1L)
  expect_match(paste(printed, collapse = "\n"),
               "Dynamic drift \\| fitted \\(quad_points = 31")
  expect_match(paste(printed, collapse = "\n"),
               "Companion Markov drift audit")
  legacy_drift <- wf
  legacy_drift[["drift"]]$checks$QuadraturePoints <- NULL
  legacy_drift[["drift"]]$settings$quad_points <- NULL
  legacy_drift$spec$drift_quad_points <- NULL
  expect_match(paste(capture.output(print(legacy_drift)), collapse = "\n"),
               "Dynamic drift \\| fitted")
  expect_equal(nrow(tidy(wf, component = "slopes")), 4L)
  expect_gt(nrow(tidy(wf, component = "drift")), 0L)

  for (tp in c("category_curves", "person_fit", "residual_qq", "slopes", "drift", "qc")) {
    expect_s3_class(plot(wf, type = tp, palette = "monochrome", draw = FALSE), "ggplot")
  }

  tmp_md <- tempfile(tmpdir = tempdir(), fileext = ".md")
  on.exit(unlink(tmp_md), add = TRUE)
  md_txt <- render_mfrm_report(wf, format = "markdown", file = tmp_md, digits = 2L)
  expect_true(file.exists(tmp_md))
  expect_match(md_txt, "GMFRM Discrimination Parameters", fixed = TRUE)
  label <- "Generalized Many-Facet Rasch Model (GMFRM), discrimination by Criterion"
  expect_match(md_txt, label, fixed = TRUE)
  expect_identical(summary(wf$fit)$model_label, label)
  expect_identical(summary(wf)$model_label, label)
  expect_match(capture.output(print(wf$fit))[1L], label, fixed = TRUE)
  expect_identical(glance(wf)$model_label, label)
  expect_identical(glance(wf)$model, "GPCM")
  expect_match(md_txt, "Dynamic Markov Rater Drift Summary", fixed = TRUE)
})

test_that("mfrm_analysis forwards anchors identically to step_mfrm_measure", {
  skip_on_cran()
  utils::data("mfrmr_example_core", package = "mfrmr")
  d <- mfrmr_example_core
  anc <- data.frame(Facet = "Rater", Level = "R01", Anchor = 0.25, stringsAsFactors = FALSE)
  wf_one <- mfrm_analysis(d, "Person", c("Rater", "Criterion"), "Score",
                          model = "RSM", method = "MML", anchors = anc)
  wf_pipe <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score") |>
    step_mfrm_measure(model = "RSM", method = "MML", anchors = anc) |>
    step_mfrm_gtheory() |>
    step_mfrm_diagnose()
  expect_equal(tidy(wf_one, "facets")$estimate, tidy(wf_pipe, "facets")$estimate, tolerance = 1e-10)
  expect_equal(tidy(wf_one, "persons")$estimate, tidy(wf_pipe, "persons")$estimate, tolerance = 1e-10)
  expect_identical(tidy(wf_one, "raters")$inference_status, tidy(wf_pipe, "raters")$inference_status)
})

test_that("step_mfrm_measure and mfrm_analysis preserve weights and validate drift_quad_points early", {
  skip_on_cran()
  utils::data("mfrmr_example_core", package = "mfrmr")
  d <- mfrmr_example_core
  d$W <- ifelse(d$Rater == "R01", 0.5, 1.0)
  f_w <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", weight = "W")
  wf_one <- mfrm_analysis(d, "Person", c("Rater", "Criterion"), "Score", weight = "W")
  wf_old <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score", fit = f_w)
  wf_refit <- step_mfrm_measure(wf_old, weight = "W")
  expect_equal(wf_one$fit$facets$Estimate, f_w$facets$Estimate, tolerance = 1e-10)
  expect_equal(wf_refit$fit$facets$Estimate, f_w$facets$Estimate, tolerance = 1e-10)
  expect_identical(wf_refit$fit$encoding$weight_col, "W")
  expect_error(step_mfrm_measure(mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score"),
                                 drift_quad_points = 5L), "21 and 201")
  expect_warning(step_mfrm_measure(mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score"),
                                   drift_quad_points = 51L), "occasion")
})


test_that("optional table renderers format rater summaries", {
  skip_on_cran()
  wf <- make_core_workflow()
  if (requireNamespace("kableExtra", quietly = TRUE) && requireNamespace("knitr", quietly = TRUE)) {
    kb <- format_mfrm_table(wf, component = "raters", engine = "kableExtra", digits = 2L)
    expect_true(!is.null(kb))
  }
  if (requireNamespace("flextable", quietly = TRUE)) {
    ft <- format_mfrm_table(wf, component = "raters", engine = "flextable", digits = 2L)
    expect_s3_class(ft, "flextable")
  }

})
