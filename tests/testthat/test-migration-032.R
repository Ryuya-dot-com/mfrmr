test_that("CRAN 0.3.2 explicit-argument reproduction recipes run and match expected contracts", {
  d <- load_mfrmr_data("example_core")

  # 1. Fixed standard-normal MML prior + fixed 31-node quadrature
  f_mml_032 <- fit_mfrm(
    d, "Person", c("Rater", "Criterion"), "Score",
    model = "RSM", method = "MML",
    rating_min = 1, rating_max = 4,
    population_formula = NULL, population_sd = 1,
    control = list(mml_integration = "fixed", quad_points = 31L)
  )
  expect_equal(unname(f_mml_032$population$sigma), 1, tolerance = 1e-12)
  expect_equal(f_mml_032$control$quad_points, 31L)
  expect_false(isTRUE(f_mml_032$control$adaptive_quad))
  expect_null(f_mml_032$quadrature_check)

  # 2. tidy() RealSE opt-in matches se_type = "real"
  t_real_flag <- tidy(f_mml_032, "facets", use_real_se = TRUE)
  t_real_arg <- tidy(f_mml_032, "facets", se_type = "real")
  expect_equal(t_real_flag$std.error, t_real_arg$std.error)
  expect_equal(t_real_flag$conf.low, t_real_arg$conf.low)
  expect_equal(t_real_flag$conf.high, t_real_arg$conf.high)

  # 3. Default tidy() uses ModelSE consistently for std.error and CI
  t_def <- tidy(f_mml_032, "facets")
  t_mod <- tidy(f_mml_032, "facets", se_type = "model")
  expect_equal(t_def$std.error, t_mod$std.error)
  expect_equal(t_def$conf.low, t_mod$conf.low)
  expect_equal(t_def$conf.high, t_mod$conf.high)

  # 4. Workflow with JML xtreme = 0.3, plug-in fit basis, and legacy DFF threshold 2L
  wf_032 <- mfrm_analysis(
    d, person = "Person", facets = c("Rater", "Criterion"), score = "Score",
    model = "RSM", method = "JML",
    rating_min = 1, rating_max = 4,
    xtreme = 0.3,
    fit_method = "plugin",
    dff_min_obs = 2L
  )
  expect_equal(wf_032$fit$control$xtreme, 0.3)
  expect_equal(wf_032$diagnostics$dff_settings$min_obs %||% 2L, 2L)
  expect_true(all(tidy(wf_032, "raters")$fit_basis == "plugin"))

  # 5. RSM + step_facet cannot silently fit PCM thresholds
  expect_error(
    fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
             model = "RSM", step_facet = "Criterion",
             rating_min = 1, rating_max = 4),
    "PCM"
  )
})

test_that("check_mfrm_connectivity() rejects pre-0.4.0 positional facet_formulas", {
  d <- load_mfrmr_data("example_core")
  expect_error(
    check_mfrm_connectivity(
      d, "Person", c("Rater", "Criterion"), "Score",
      "RSM", NULL, 1, 4, NULL, NULL, NULL, NULL,
      ~ Rater
    ),
    "facet_formulas"
  )
  expect_error(
    check_mfrm_connectivity(
      d, "Person", c("Rater", "Criterion"), "Score",
      "RSM", NULL, 1, 4, NULL, NULL, NULL, NULL,
      list(Rater = ~ Group)
    ),
    "facet_formulas"
  )
})

test_that("key public default contracts remain locked", {
  expect_equal(eval(formals(fit_mfrm)$model)[1L], "RSM")
  expect_equal(eval(formals(fit_mfrm)$method)[1L], "MML")
  expect_equal(eval(formals(mfrm_analysis)$model)[1L], "RSM")
  expect_equal(eval(formals(mfrm_analysis)$method)[1L], "MML")
  expect_identical(formals(mfrm_analysis)$xtreme, 0)
  expect_identical(formals(step_mfrm_measure)$xtreme, 0)
  expect_identical(formals(mfrm_analysis)$dff_min_obs, 10L)
  expect_identical(formals(step_mfrm_diagnose)$dff_min_obs, 10L)
  expect_equal(formals(analyze_dff)$min_obs, 10)
  expect_identical(formals(mfrmr:::tidy.mfrm_fit)$use_real_se, FALSE)
  expect_identical(formals(mfrmr:::tidy.tidymfrm)$use_real_se, FALSE)
  expect_identical(formals(mfrmr:::tidy.mfrm_fit)$conf.level, 0.95)
  expect_identical(formals(mfrmr:::tidy.tidymfrm)$conf.level, 0.95)
  expect_equal(eval(formals(fit_mfrm_testlet)$missing)[1L], "omit")
  expect_true("error" %in% eval(formals(fit_mfrm_testlet)$missing))
  expect_equal(eval(formals(fit_mfrm_drift)$missing)[1L], "error")
  expect_equal(eval(formals(mfrm_g_study)$missing)[1L], "error")
  expect_identical(formals(mfrm_g_study)$truncate_negative, TRUE)
  expect_identical(formals(fair_average_table)$level, 0.95)
  expect_identical(formals(render_mfrm_report)$anonymize, FALSE)
  expect_identical(formals(mfrm_analysis)$drift_quad_points, 81L)
  expect_identical(formals(step_mfrm_measure)$drift_quad_points, 81L)
})

test_that("rating_range_source is surfaced in fit, summary, print, and glance", {
  d <- load_mfrmr_data("example_core")
  f_obs <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                    model = "RSM", method = "JML")
  f_part <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                     model = "RSM", method = "JML", rating_min = 1)
  f_decl <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                     model = "RSM", method = "JML", rating_min = 1, rating_max = 5)

  expect_identical(f_obs$encoding$rating_range_source, "observed")
  expect_identical(f_part$encoding$rating_range_source, "partly_declared")
  expect_identical(f_decl$encoding$rating_range_source, "declared")

  expect_identical(glance(f_obs)$rating_range_source, "observed")
  expect_identical(glance(f_decl)$rating_range_source, "declared")
  expect_identical(summary(f_obs)$overview$RatingRangeSource, "observed")
  expect_identical(summary(f_decl)$overview$RatingRangeSource, "declared")

  expect_match(paste(capture.output(print(f_obs)), collapse = "\n"), "Scale: \\[1, 4\\] \\(observed\\)")
  expect_match(paste(capture.output(print(summary(f_decl))), collapse = "\n"), "Scale: \\[1, 5\\] \\(declared\\)")

  wf_obs <- mfrm_analysis(d, "Person", c("Rater", "Criterion"), "Score",
                          model = "RSM", method = "JML")
  expect_identical(glance(wf_obs)$rating_range_source, "observed")
  expect_match(paste(capture.output(print(wf_obs)), collapse = "\n"), "Scale \\[1, 4\\] \\(observed\\)")
})

test_that("prepare_mfrm_data() emits warnings statelessly without mutating global options", {
  d <- load_mfrmr_data("example_core")[1:40, ]
  # Add a duplicate Person x Rater x Criterion row and a non-consecutive score gap
  d_dup <- rbind(d, d[1, ])
  d_gap <- d
  d_gap$Score[d_gap$Score == 4] <- 5

  old_opts <- options()
  on.exit(options(old_opts), add = TRUE)
  options(
    mfrmr._duplicate_warning_announced = NULL,
    mfrmr._rating_range_announced = NULL,
    mfrmr._score_recode_announced = NULL,
    mfrmr._preparation_messages_announced = NULL
  )

  expect_warning(
    p1 <- mfrmr:::prepare_mfrm_data(d_dup, "Person", c("Rater", "Criterion"), "Score"),
    "Detected 2 row\\(s\\)"
  )
  expect_warning(
    p2 <- mfrmr:::prepare_mfrm_data(d_dup, "Person", c("Rater", "Criterion"), "Score"),
    "Detected 2 row\\(s\\)"
  )
  expect_true("rating_range_inferred" %in% p1$preparation_notes$Condition)
  expect_true("rating_range_inferred" %in% p2$preparation_notes$Condition)

  expect_warning(
    mfrmr:::prepare_mfrm_data(d_gap, "Person", c("Rater", "Criterion"), "Score",
                              keep_original = FALSE),
    "non-consecutive"
  )
  expect_warning(
    mfrmr:::prepare_mfrm_data(d_gap, "Person", c("Rater", "Criterion"), "Score",
                              keep_original = FALSE),
    "non-consecutive"
  )

  expect_null(getOption("mfrmr._duplicate_warning_announced"))
  expect_null(getOption("mfrmr._rating_range_announced"))
  expect_null(getOption("mfrmr._score_recode_announced"))
  expect_null(getOption("mfrmr._preparation_messages_announced"))
})

test_that("print output suggests Next check when inference needs review", {
  d <- load_mfrmr_data("example_core")
  # Disconnect the design into two components
  d$Person <- paste0(ifelse(d$Rater %in% c("R01", "R02"), "A_", "B_"), d$Person)
  d$Criterion <- paste0(ifelse(d$Rater %in% c("R01", "R02"), "A_", "B_"), d$Criterion)

  wf <- suppressWarnings(mfrm_analysis(
    d, "Person", c("Rater", "Criterion"), "Score",
    model = "RSM", method = "JML", rating_min = 1, rating_max = 4
  ))
  expect_false(isTRUE(summary(wf$fit)$readiness$ready))
  wf_txt <- paste(capture.output(print(wf)), collapse = "\n")
  sm_txt <- paste(capture.output(print(summary(wf$fit))), collapse = "\n")
  expect_match(wf_txt, "Next check:")
  expect_match(sm_txt, "Next check:")
})

test_that("parallel mfrm_batch_fit with threads = 2L matches sequential output", {
  d <- load_mfrmr_data("example_core")
  smat <- cbind(rep1 = d$Score, rep2 = d$Score)
  b1 <- mfrm_batch_fit(
    d, "Person", c("Rater", "Criterion"), score_matrix = smat,
    model = "RSM", method = "JML", rating_min = 1, rating_max = 4,
    threads = 1L
  )
  b2 <- mfrm_batch_fit(
    d, "Person", c("Rater", "Criterion"), score_matrix = smat,
    model = "RSM", method = "JML", rating_min = 1, rating_max = 4,
    threads = 2L
  )
  expect_length(b2, 2L)
  expect_equal(coef(b1[[1L]], type = "free"), coef(b2[[1L]], type = "free"), tolerance = 1e-10)
  expect_equal(coef(b1[[2L]], type = "free"), coef(b2[[2L]], type = "free"), tolerance = 1e-10)
})

test_that("mfrm_testlet residuals() returns length-n NAs when readiness is not ready", {
  d <- load_mfrmr_data("example_core")
  ft <- fit_mfrm_testlet(
    d, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", model = "RSM", rating_min = 1, rating_max = 4,
    quad_points = 11L, verify_quadrature = FALSE
  )
  ft_bad <- ft
  ft_bad$readiness$ready <- FALSE
  r_resp <- residuals(ft_bad, type = "response")
  r_pear <- residuals(ft_bad, type = "pearson")
  expect_length(r_resp, nrow(ft_bad$prep$retained_data))
  expect_length(r_pear, nrow(ft_bad$prep$retained_data))
  expect_true(all(is.na(r_resp)))
  expect_true(all(is.na(r_pear)))
})

test_that("render_mfrm_report(anonymize = TRUE) anonymizes PCM rater steps and preserves prose with short IDs", {
  d <- load_mfrmr_data("example_core")
  # Remap raters to short/numeric IDs including "1" and "A"
  r_lv <- sort(unique(as.character(d$Rater)))
  r_new <- c("A", "B", "1", "2")
  d$Rater <- r_new[match(as.character(d$Rater), r_lv)]
  p_lv <- sort(unique(as.character(d$Person)))
  d$Person <- as.character(match(as.character(d$Person), p_lv))

  wf <- mfrm_analysis(
    d, person = "Person", facets = c("Rater", "Criterion"), score = "Score",
    model = "PCM", step_facet = "Rater", method = "JML",
    rating_min = 1, rating_max = 4
  )
  md_file <- tempfile(fileext = ".md")
  on.exit(unlink(md_file), add = TRUE)
  render_mfrm_report(wf, format = "markdown", file = md_file, anonymize = TRUE)
  txt <- paste(readLines(md_file, warn = FALSE), collapse = "\n")

  # Headings and ordinary English articles must remain intact
  expect_match(txt, "## 1\\. Rating Design")
  expect_match(txt, "A fit flag requires")
  # PCM step ScaleLevel table must not leak raw short rater labels as table cells
  expect_false(grepl("\\|\\s*A\\s*\\|\\s*Step_", txt))
  expect_false(grepl("\\|\\s*B\\s*\\|\\s*Step_", txt))
  expect_match(txt, "Rater_01")
  expect_match(txt, "Person_[0-9]{2}")
  # Reproducibility manifest must not corrupt package version numbers into pseudonyms
  ver_re <- gsub("\\.", "\\\\.", as.character(utils::packageVersion("mfrmr")))
  expect_match(txt, paste0("calibration_mfrmr\\s*\\|\\s*", ver_re))
})

test_that("mfrm_batch_fit preserves observed vs declared rating_range_source", {
  d <- load_mfrmr_data("example_core")
  smat <- cbind(rep1 = d$Score, rep2 = d$Score)
  b_obs <- mfrm_batch_fit(
    d, "Person", c("Rater", "Criterion"), score_matrix = smat,
    model = "RSM", method = "JML", threads = 1L
  )
  b_decl <- mfrm_batch_fit(
    d, "Person", c("Rater", "Criterion"), score_matrix = smat,
    model = "RSM", method = "JML", rating_min = 1, rating_max = 4, threads = 1L
  )
  expect_identical(b_obs[[1L]]$encoding$rating_range_source, "observed")
  expect_identical(b_obs[[2L]]$encoding$rating_range_source, "observed")
  expect_identical(b_decl[[1L]]$encoding$rating_range_source, "declared")
  expect_identical(b_decl[[2L]]$encoding$rating_range_source, "declared")
})

test_that("simulate.mfrm_fit restores absent .Random.seed when seed is supplied", {
  d <- load_mfrmr_data("example_core")
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                  model = "RSM", method = "JML", rating_min = 1, rating_max = 4)
  had_outer <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  if (had_outer) {
    outer_seed <- get(".Random.seed", envir = .GlobalEnv)
    on.exit(assign(".Random.seed", outer_seed, envir = .GlobalEnv), add = TRUE)
    rm(".Random.seed", envir = .GlobalEnv)
  } else {
    on.exit(if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
      rm(".Random.seed", envir = .GlobalEnv)
    }, add = TRUE)
  }
  expect_false(exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE))
  sim <- simulate(fit, nsim = 1L, seed = 123L)
  expect_equal(ncol(sim), 1L)
  expect_false(exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE))
})

test_that("mfrm_analysis warns when weight is supplied without g_weights", {
  d <- load_mfrmr_data("example_core")
  d$W <- ifelse(d$Rater == "R01", 1.2, 1.0)
  expect_warning(
    wf <- mfrm_analysis(
      d, "Person", c("Rater", "Criterion"), "Score",
      model = "RSM", method = "JML", rating_min = 1, rating_max = 4,
      weight = "W"
    ),
    "companion G-Study ran unweighted"
  )
  expect_false(is.null(wf$gtheory))
})

test_that("print.mfrm_fit displays runnable Next check without ellipsis on disconnected fit", {
  d <- load_mfrmr_data("example_core")
  d$Person <- paste0(ifelse(d$Rater %in% c("R01", "R02"), "A_", "B_"), d$Person)
  d$Criterion <- paste0(ifelse(d$Rater %in% c("R01", "R02"), "A_", "B_"), d$Criterion)
  fit <- suppressWarnings(fit_mfrm(
    d, "Person", c("Rater", "Criterion"), "Score",
    model = "RSM", method = "JML", rating_min = 1, rating_max = 4
  ))
  txt <- paste(capture.output(print(fit)), collapse = "\n")
  expect_match(txt, "Next check: summary\\(fit\\)\\$connectivity")
})

test_that("Wright maps default to Fair average fill with monochrome facet and step markers", {
  d <- load_mfrmr_data("example_operational")
  wf <- mfrm_analysis(d, "Person", c("Rater", "Criterion"), "Score", model = "RSM")
  p_def <- plot(wf, type = "wright", draw = FALSE)
  expect_false(is.null(p_def$scales$get_scales("fill")))
  pt_idx <- which(vapply(p_def$layers, function(l) inherits(l$geom, "GeomPoint"), logical(1)))
  pt_cols <- unique(ggplot2::ggplot_build(p_def)$data[[pt_idx]]$colour)
  expect_identical(pt_cols, "#303030")

  p_const <- plot(wf, type = "wright", person_fill = "constant", draw = FALSE)
  expect_null(p_const$scales$get_scales("fill"))
  pt_idx_c <- which(vapply(p_const$layers, function(l) inherits(l$geom, "GeomPoint"), logical(1)))
  expect_identical(unique(ggplot2::ggplot_build(p_const)$data[[pt_idx_c]]$colour), "#303030")
})

test_that("mfrm_analysis forwards formula, group_anchors, missing_codes, spec, and control", {
  d <- load_mfrmr_data("example_core")
  wf_fml <- mfrm_analysis(
    d, person = "Person", score = "Score",
    formula = ~ Rater + Criterion,
    control = list(mml_integration = "fixed", quad_points = 31L)
  )
  expect_identical(wf_fml$fit$method, "MML")
  expect_equal(wf_fml$fit$control$quad_points, 31L)

  d_mc <- d
  d_mc$Score[1L] <- 99L
  wf_mc <- mfrm_analysis(
    d_mc, person = "Person", facets = c("Rater", "Criterion"), score = "Score",
    rating_min = 1, rating_max = 4,
    missing_codes = 99L
  )
  expect_equal(wf_mc$fit$n_obs, nrow(d) - 1L)

  ga <- data.frame(Facet = "Rater", Level = c("R01", "R02"), Group = "G1", GroupValue = 0)
  wf_ga <- mfrm_analysis(
    d, person = "Person", facets = c("Rater", "Criterion"), score = "Score",
    group_anchors = ga
  )
  expect_equal(mean(wf_ga$fit$facets$Estimate[wf_ga$fit$facets$Level %in% c("R01", "R02")]),
               0, tolerance = 1e-6)
  expect_error(
    mfrm_analysis(d, person = "Person", facets = c("Rater", "Criterion"), score = "Score",
                  formula = ~ Rater + Criterion),
    "once"
  )
  expect_error(
    mfrm_analysis(d, person = "Person", facets = c("Rater", "Criterion"), score = "Score",
                  quad_points = 31L, control = list(quad_points = 41L)),
    "conflict"
  )
})
