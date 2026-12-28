test_that("typos cannot change the prediction rows, target table or interval basis", {
  f <- make_core_mml()
  wf <- make_core_workflow()
  d <- load_mfrmr_data("example_core")[1:3, ]
  for (obj in list(f, wf)) {
    expect_error(predict(obj, new_data = d), "new_data.*newdata", class = "mfrm_unused_argument")
    expect_error(predict(obj, se_fit = TRUE), "se_fit.*se.fit")
    expect_error(tidy(obj, se_typ = "model"), "se_typ.*se_type")
    expect_length(predict(obj, newdata = d), 3L)
    expect_equal(predict(obj, d, theta = 0), predict(obj, transform(d, theta = 0)))
  }
  expect_error(predict(f, theta = 0), "newdata")
  expect_error(predict(f, type = "probs", se.fit = TRUE), "response")
  expect_error(as.data.frame(f, type = "person"), "type.*component")
  expect_error(as.data.frame(f, "person"), "row.names.*component")
  ids <- f$person$Person
  expect_identical(rownames(as.data.frame(f, row.names = ids, component = "person")), ids)
})

test_that("workflows and plots agree on the scorer and require an unambiguous role", {
  d <- load_mfrmr_data("example_core")
  names(d)[names(d) == "Rater"] <- "Reviewer"
  cols <- c("Criterion", "Reviewer")
  wf <- step_mfrm_measure(mfrm_workflow(d, "Person", cols, "Score"), method = "JML")
  expect_identical(wf$spec$rater_facet, "Reviewer")
  expect_identical(unique(plot(wf$fit, type = "raters")$data$Facet), "Reviewer")
  expect_error(plot(wf, type = "raters", facet = "Criterion"), "rater_facet")
  expect_error(mfrm_workflow(d, "Person", c("Reviewer", "Judge"), "Score"),
               "Several.*rater_facet", class = "mfrm_ambiguous_rater")
  names(d)[match(cols, names(d))] <- c("Rubric", "Staff")
  cols <- c("Rubric", "Staff")
  expect_error(mfrm_analysis(d, "Person", cols, "Score"), "rater_facet.*Rubric.*Staff",
               class = "mfrm_ambiguous_rater")
  f <- fit_mfrm(d, "Person", cols, "Score", method = "JML")
  expect_error(plot(f, type = "raters"), "facet.*Staff", class = "mfrm_ambiguous_rater")
  explicit <- mfrm_workflow(d, "Person", cols, "Score", rater_facet = "Staff", fit = f)
  expect_identical(unique(plot(explicit, type = "raters", draw = FALSE)$data$Facet), "Staff")
})

test_that("the estimator determines integration and supported covariance consistently", {
  d <- load_mfrmr_data("example_core")
  estimate <- function(method, ...) fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                                             method = method, ...)
  ref <- make_core_mml()
  short <- estimate("M")
  expect_identical(short$quadrature_check$selected_order, ref$quadrature_check$selected_order)
  expect_equal(coef(short), coef(ref))
  expect_null(estimate("M", control = list(mml_integration = "fixed"))$quadrature_check)
  for (method in c("JML", "CML")) {
    f <- estimate(method)
    expect_error(vcov(f, se_type = "sandwich"), paste0("MML.*", method), class = "mfrm_unsupported_se")
    expect_error(vcov(f, facet = "Rater", se_type = "sandwich"), class = "mfrm_unsupported_se")
    expect_equal(vcov(f), vcov(f, se_type = "model"))
  }
})

test_that("Fair Average prints the selected reference plan and native intervals", {
  d <- load_mfrmr_data("example_core")
  fits <- list(read_example_bundle("operational-mml")$fit,
    read_example_bundle()$fit,
    fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "JML_jeffreys"))
  for (f in fits) {
    d <- f$encoding$retained_data
    fair <- fair_average_table(f, reference_plan = unique(d[c("Rater", "Criterion")]), fair_se = TRUE)
    output <- paste(capture.output(print(fair)), collapse = "\n")
    expect_match(output, "Common reference plan")
    expect_match(output, "Lower")
    expect_equal(confint(fair), fair$reference_scores)
    expect_identical(fitted(f, type = "prob"), fitted(f, type = "probs"))
    a <- data.frame(theta = 0, Rater = "R01", Criterion = "Content")
    b <- a; names(b)[1L] <- "Theta"
    expect_identical(predict(f, a), predict(f, b))
    b$theta <- 1
    expect_error(predict(f, b), "different abilities")
    expect_equal(confint(f, "facets", .9), confint(f, component = "facets", level = .9))
  }
})

test_that("missing interaction cells cannot change pass decisions under relabelling", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  omit <- d$Rater == "R01" & d$Criterion == "Content"
  for (method in c("JML", "CML")) for (id in c("R01", "X01")) {
    nd <- d
    nd$Rater[d$Rater == "R01"] <- id
    x <- nd[!omit, ]
    f <- fit_mfrm(x, "Person", fs, "Score", method = method, facet_interactions = fs)
    expect_warning(y <- predict(f, nd, se.fit = TRUE), "48 prediction rows withheld")
    expect_equal(y$fit[!omit], fitted(f), tolerance = 1e-9)
    expect_true(all(is.na(y$fit[omit]) & is.na(y$se.fit[omit])))
    expect_warning(p <- predict(f, nd, type = "probs"),
                   paste0("48 prediction rows withheld.*", id, " / Criterion Content.*newdata.*mfrmr_messages"))
    expect_identical(is.na(p[, 1L]), omit)
    expect_equal(drop(p[!omit, ] %*% 1:4), fitted(f), tolerance = 1e-9)
    expect_warning(fixed <- predict(f, nd, theta = 0), "768 prediction rows withheld")
    expect_true(all(is.na(fixed)))
    expect_true(all(is.na(f$person$FairM)))
    expect_warning(tab <- fair_average_table(f), "48 Fair averages withheld.*pending.*mfrmr_messages")
    expect_error(confint(f), paste0("assignment roster.*", id, " / Criterion Content.*mfrmr_messages"))
    expect_true(all(is.na(tab$raw_by_facet$Person$Measure)))
    wf <- step_mfrm_diagnose(mfrm_workflow(x, "Person", fs, "Score", fit = f), cut_scores = 2.5)
    dec <- wf$diagnostics$decisions
    expect_equal(dec$PassAvailable, 0L)
    expect_true(is.na(dec$PassCount) && is.na(dec$PassRatePct))
    expect_match(dec$InferenceReason, "fair_score_not_verified")
    expect_false(grepl("cut_outside", dec$InferenceReason))
  }
  # A saved workflow may contain the previous, arbitrary point estimates.
  wf$fit$person$FairM <- 3
  wf$diagnostics$decisions$PassCount <- 48L
  expect_true(is.na(summary(wf)$decisions$PassCount))
  expect_true(all(is.na(as.data.frame(wf$fit, component = "person")$Estimate)))
  expect_true(all(is.na(tidy(wf$fit, "persons")$fair_m)))
  expect_warning(v <- predict(wf$fit, type = "fair"), "Fair averages withheld.*X01.*pending")
  expect_true(all(is.na(v)))
  before <- wf$fit$facets
  report <- render_mfrm_report(wf)
  start <- strsplit(report, "## Method", fixed = TRUE)[[1L]][1L]
  expect_match(start, "Pass counts and rates are unavailable", fixed = TRUE)
  expect_match(start, "Do not count missing scores as failures")
  expect_match(start, "X01 / Criterion Content")
  expect_match(start, "refit and recheck")
  expect_false(grepl("Review calibration:|\\*\\*Severity\\*\\*|Finite person measures", report))
  expect_identical(wf$fit$facets, before)
  card <- render_mfrm_report(wf, rater = "R02")
  expect_match(card, "Defer rater judgments")
  expect_false(grepl("X01|SeverityLogit|FairM", card))
  expect_true(all(grepl("assignments", tidy(wf, "raters")$action)))
  expect_output(print(wf$fit), "mfrmr_messages")
  expect_output(print(summary(wf$fit)), "mfrmr_messages")
  expect_output(print(wf), "Pass counts and rates are unavailable")
  expect_error(plot(wf$fit, type = "cut_sensitivity", cut_grid = 2.5), "Pass rates unavailable.*X01.*mfrmr_messages")
  wf$fit$encoding$retained_data <- NULL
  expect_true(all(is.na(predict(wf$fit, type = "wle")$Estimate)))
})

test_that("person and facet tables remain distinct when a facet is named Person", {
  d <- load_mfrmr_data("example_core")
  names(d)[match(c("Person", "Rater"), names(d))] <- c("ID", "Person")
  f <- fit_mfrm(d, "ID", c("Person", "Criterion"), "Score", method = "JML")
  tab <- fair_average_table(f)
  expect_equal(nrow(tab$raw_by_facet$ID), 48)
  expect_equal(nrow(tab$raw_by_facet$Person), 4)
  expect_equal(nrow(tab$stacked), 56)
})

test_that("cut inversion tolerates unavailable facet rows and excluded persons", {
  d <- load_mfrmr_data("example_core")
  d$Weight <- ifelse(d$Person == d$Person[1L], 0, 1)
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", weight = "Weight")
  out <- .tidymfrm_cut_decisions(f, 2.5)
  expect_true(is.finite(out$CutLogit))
  expect_equal(out$CutLogit, out$CutLogitMin)
  # Controlled display-state check: one unavailable level must not erase all thresholds.
  f$facets$Estimate[1L] <- NA_real_
  out <- .tidymfrm_cut_decisions(f, 2.5)
  base <- sum(vapply(split(f$facets, f$facets$Facet), function(z)
    z$Sign[1L] * mean(z$Estimate[is.finite(z$Estimate)]), 0))
  expected <- function(theta) {
    logits <- (0:3) * (theta + base) - f$step_cumulative[1L, ]
    prob <- exp(logits - max(logits)); sum((1:4) * prob) / sum(prob)
  }
  expect_equal(expected(out$CutLogit), 2.5, tolerance = 1e-8)
})

test_that("all packaged datasets share the public loader without losing their table roles", {
  catalogue <- load_mfrmr_data("list", details = TRUE)
  expect_equal(nrow(catalogue), 13L)
  expect_identical(catalogue$Key, load_mfrmr_data("list"))
  for (key in catalogue$Key) {
    d <- load_mfrmr_data(key)
    expect_identical(d, getExportedValue("mfrmr", .mfrm_dataset_names[[key]]))
    expect_equal(nrow(d), catalogue$Rows[catalogue$Key == key])
  }
  expect_false("Score" %in% names(load_mfrmr_data("example_operational_design")))
  expect_error(load_mfrmr_data("example_core", details = TRUE), "only available")
  expect_false("read_mfrm_posterior" %in% getNamespaceExports("mfrmr"))
})

test_that("base descriptive statistics and residual principal components retain their definitions", {
  x <- .mfrm_describe_numeric(c(1, 2, 3, NA))
  expect_equal(unname(unlist(x[c("n", "mean", "sd", "median", "min", "max", "range", "skew", "kurtosis", "se")])),
    c(3, 2, 1, 2, 1, 3, 2, 0, -7/3, 1/sqrt(3)))
  expect_true(is.na(.mfrm_describe_numeric(rep(1, 3))$skew))
  C <- matrix(c(1, .4, .4, 1), 2L, dimnames = list(c("A", "B"), c("A", "B")))
  pc <- compute_principal_components(C, 2L)$pca
  expect_equal(pc$values, c(1.4, .6))
  L <- unclass(pc$loadings)
  expect_equal(tcrossprod(L), C)
})

test_that("reports reuse matching reliability and include current bias outputs", {
  d <- load_mfrmr_data("example_core")
  wf <- step_mfrm_diagnose(mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score",
    fit = read_example_bundle()$fit))
  expected <- wf$diagnostics$report_statistics$reliability
  testthat::local_mocked_bindings(diagnose_mfrm = function(...) stop("unexpected recomputation"))
  expect_equal(.mfrm_diagnostic_report_statistics(wf)$reliability, expected)
  out <- paste(capture.output(print(estimate_bias(wf$fit))), collapse = "\n")
  expect_match(out, "Pairwise contrasts")
  expect_match(out, "RajuSA-Welch")
})

test_that("the explicit check-core limit caps workers without changing user options", {
  before <- options()
  withr::local_envvar(c(`_R_CHECK_LIMIT_CORES_` = "true"))
  expect_identical(.mfrm_threads(8L), 2L)
  expect_identical(.mfrm_threads(1L), 1L)
  expect_error(.mfrm_threads(1.5), "positive integer")
  expect_error(.mfrm_threads(NA_real_), "positive integer")
  expect_identical(options(), before)
})


test_that("ordinary saved calibrations agree with their generation recipes", {
  skip_on_cran()
  recipes <- new.env(parent = baseenv())
  sys.source(system.file("examples", "ordinary-fits.R", package = "mfrmr",
    mustWork = TRUE), envir = recipes)
  expect_warning(regenerated <- recipes$ordinary_fit_examples(), class = "mfrm_fixed_population_warning")
  for (name in names(regenerated)) {
    saved <- read_example_bundle(name)
    current <- regenerated[[name]]
    expect_identical(saved$dataset, current$dataset)
    expect_identical(saved$fit$schema_version, current$fit$schema_version)
    expect_equal(summary(saved$fit)$population$fixed_assumption, current$fit$population$fixed_assumption)
    expect_equal(coef(saved$fit), coef(current$fit), tolerance = 1e-6)
    expect_equal(vcov(saved$fit), vcov(current$fit), tolerance = 1e-6)
    expect_equal(predict(saved$fit, type = "probs"),
      predict(current$fit, type = "probs"), tolerance = 1e-6)
    expect_equal(saved$diagnostics$measures, current$diagnostics$measures,
      tolerance = 1e-6)
    expect_equal(saved$diagnostics$reliability, current$diagnostics$reliability,
      tolerance = 1e-6)
  }
})

test_that("FACETS lookup terms lead to the current output and the documented contrasts", {
  index <- mfrmr:::.mfrm_output_guide()
  expect_identical(index$Table, c(7L, 13L, 14L))
  expect_identical(index$Manual, sprintf("https://www.winsteps.com/facetman64/table%d.htm", index$Table))
  guide <- mfrmr:::.mfrm_output_guide("all")
  expect_identical(mfrmr:::.mfrm_output_guide("Table 13"), mfrmr:::.mfrm_output_guide(13))
  expect_equal(sum(vapply(index$Table, function(i) nrow(mfrmr:::.mfrm_output_guide(i)), integer(1))), nrow(guide))
  expect_error(mfrmr:::.mfrm_output_guide(12), "Choose FACETS table")
  expect_error(mfrmr:::.mfrm_output_guide(c(7, 13)), "Choose FACETS table")

  fit <- read_example_bundle("bias-jml")$fit
  bias <- estimate_bias(fit, interaction_facets = c("Rater", "Criterion"))
  outputs <- list("fit$facets" = fit$facets, "bias$table" = bias$table, "bias$pairwise" = bias$pairwise)
  mapped <- guide[!is.na(guide$Column), ]
  expect_setequal(unique(mapped$Output), names(outputs))
  for (key in names(outputs)) expect_true(all(mapped$Column[mapped$Output == key] %in% names(outputs[[key]])))
  expect_identical(guide$Term[is.na(guide$Column)], "Estim. Discrm")

  # Rounded FACETS 4.5.3 JML output for example_bias, with larger logits meaning greater severity.
  expect_equal(round(subset(fit$facets, Facet == "Rater" & Level == "R04")$Estimate, 4), .6750)
  cell <- subset(bias$table, LevelA == "R04" & LevelB == "Accuracy")
  expect_equal(c(cell$ObsCount, cell$df, round(cell$ObsExpAvg, 2), round(cell$BiasSize, 4),
                 round(cell$pValue, 4)), c(24, 23, -.47, 1.1021, .0031))
  contrast <- subset(bias$pairwise, TargetLevel == "R04" & Context1 == "Accuracy" & Context2 == "Content")
  expect_equal(c(round(contrast$Contrast, 4), round(contrast$ContrastSE, 4),
                 contrast$df, round(contrast$pValue, 4)), c(1.1662, .4442, 45, .0118))
})

test_that("Excel tables keep the FACETS headings, cell tests and contrast direction", {
  skip_if_not_installed("openxlsx")
  fit <- read_example_bundle("bias-jml")$fit
  path <- tempfile(fileext = ".xlsx")
  on.exit(unlink(path), add = TRUE)
  facets <- c("Rater", "Criterion")
  expect_identical(export_facets_tables(fit, path, interaction_facets = facets), path)
  expect_identical(openxlsx::getSheetNames(path),
                   c("Table 7 - Measures", "Table 13 - Local bias", "Table 14 - Pairwise bias"))
  parts <- utils::unzip(path, list = TRUE)$Name
  for (sheet in 1:3) {
    con <- unz(path, sprintf("xl/worksheets/_rels/sheet%d.xml.rels", sheet))
    links <- tryCatch(readLines(con, warn = FALSE), finally = close(con))
    targets <- unlist(regmatches(links, gregexpr('(?<=Target="\\.\\./)[^"]+', links, perl = TRUE)))
    expect_true(all(file.path("xl", targets) %in% parts))
  }
  read_sheet <- function(i) openxlsx::read.xlsx(path, sheet = i, startRow = 3,
                                                check.names = FALSE, sep.names = " ", na.strings = character())
  e <- read_sheet(1)
  expect_equal(e$Measure, c(fit$person$Estimate, fit$facets$Estimate))
  expect_identical(e$Element, c(fit$person$Person, fit$facets$Level))
  b <- estimate_bias(fit, interaction_facets = facets)
  cell <- read_sheet(2)
  pair <- read_sheet(3)
  expect_equal(cell[["Bias Size"]], b$table$BiasSize)
  expect_equal(pair[["Target Contrast"]], b$pairwise$Measure1 - b$pairwise$Measure2)
  expect_identical(pair[["Context 1"]], b$pairwise$Context1)
  expect_identical(pair[["Context 2"]], b$pairwise$Context2)
  for (i in 1:2) {
    actual <- list(cell, pair)[[i]]
    ref <- list(b$table, b$pairwise)[[i]]
    expect_equal(actual[["Prob. (unadjusted)"]], ref$pValue)
    expect_equal(actual[["pAdj (holm)"]], ref$pAdj)
    expect_identical(actual[["Inference status"]], ref$InferenceStatus)
  }
  expect_error(export_facets_tables(fit, path, interaction_facets = c("Rater", "Rater")), "distinct")
  expect_error(export_facets_tables(fit, path, format = "pdf"), "xlsx")
  expect_equal(read_sheet(1), e)
})

test_that("a single-facet export preserves missing, zero, infinite and identifier cells", {
  skip_on_cran()
  skip_if_not_installed("openxlsx")
  d <- expand.grid(Student = sprintf("S%d", 1:6), Task = c("01", "=1+1", "NA"))
  d$Score <- rep(c(0L, 1L, 2L, 1L, 2L, 0L), 3)
  fit <- fit_mfrm(d, "Student", "Task", "Score", method = "JML")
  fit$person$Estimate[1] <- -Inf
  fit$facets$InfitZSTD[1:3] <- c(0, NA_real_, NaN)
  path <- tempfile(fileext = ".xlsx")
  on.exit(unlink(path), add = TRUE)
  export_facets_tables(fit, path)
  e <- openxlsx::read.xlsx(path, startRow = 3, check.names = FALSE, sep.names = " ", na.strings = character())
  task <- e[e$Facet == "Task", ]
  expect_identical(task$Element, fit$facets$Level)
  expect_equal(task[["Infit Zstd"]], c(0, NA, NA))
  expect_identical(as.character(e$Measure[1]), "-Inf")
  for (i in 2:3) {
    empty <- openxlsx::read.xlsx(path, sheet = i, startRow = 3, check.names = FALSE, sep.names = " ")
    expect_equal(nrow(empty), 0L)
    expect_true(all(c("Prob. (unadjusted)", "pAdj (holm)") %in% names(empty)))
  }

  # Separated JML calibration (r106): Table 7 withholds Measure and SEs with status/reason matching contrasts.
  x106 <- readRDS(test_path("fixtures", "jml-one-shared-essay.rds"))
  d106 <- data.frame(x106[1:3], Score = x106$r106)
  f106 <- suppressWarnings(fit_mfrm(d106, "Person", c("Rater", "Criterion"), "Score",
    method = "JML", model = "RSM", category_policy = "preserve", rating_min = 1, rating_max = 5))
  w_panel <- stats::setNames(rep(c(-1, 1), each = 3) / 3, paste0("R", 1:6))
  path106 <- tempfile(fileext = ".xlsx")
  on.exit(unlink(path106), add = TRUE)
  export_facets_tables(f106, path106, criterion_contrasts = list(D = w_panel),
                       criterion_facet = "Rater", response_id = "Person")
  t7_106 <- openxlsx::read.xlsx(path106, sheet = "Table 7 - Measures", startRow = 3,
                                check.names = FALSE, sep.names = " ")
  raters_106 <- subset(t7_106, Facet == "Rater")
  expect_true(all(is.na(raters_106$Measure)))
  expect_true(all(is.na(raters_106[["Model S.E."]])))
  expect_true(all(is.na(raters_106[["Real S.E."]])))
  expect_identical(raters_106[["Inference status"]], rep("review_required", 6L))
  expect_match(raters_106$Reason[1L], "no_finite_location_mle")
  expect_match(raters_106$Reason[1L], "structural_likelihood_boundary")
  mc_106 <- openxlsx::read.xlsx(path106, sheet = "Main facet contrasts", startRow = 3,
                                check.names = FALSE, sep.names = " ")
  expect_identical(mc_106$Status, "no_finite_contrast_mle")

  # Locally identified anchored panel with non-unit weights: Measure stays finite on Panel A, SEs are withheld.
  d001 <- data.frame(x106[1:3], Score = x106$r001)
  d_wt_disc <- subset(d001, !(Person == "P30" & Rater %in% c("R4", "R5", "R6")))
  d_wt_disc$Weight <- 4
  f_wt_disc <- suppressWarnings(fit_mfrm(d_wt_disc, "Person", c("Rater", "Criterion"), "Score",
    method = "JML", weight = "Weight", category_policy = "preserve", rating_min = 1, rating_max = 5,
    anchors = data.frame(Facet = "Rater", Level = "R1", Anchor = 0)))
  path_wt <- tempfile(fileext = ".xlsx")
  on.exit(unlink(path_wt), add = TRUE)
  export_facets_tables(f_wt_disc, path_wt, criterion_contrasts = list(r21 = c(R2 = 1, R1 = -1)),
                       criterion_facet = "Rater")
  t7_wt <- openxlsx::read.xlsx(path_wt, sheet = "Table 7 - Measures", startRow = 3,
                               check.names = FALSE, sep.names = " ")
  r_wt <- subset(t7_wt, Facet == "Rater")
  expect_true(all(is.finite(r_wt$Measure[1:3])) && all(is.na(r_wt$Measure[4:6])))
  expect_true(all(is.na(r_wt[["Model S.E."]])) && all(is.na(r_wt[["Real S.E."]])))
  expect_identical(r_wt[["Inference status"]], rep("review_required", 6L))
  expect_match(r_wt$Reason[2L], "nonunit_observation_weights_inference_unvalidated", fixed = TRUE)
})

test_that("batch MML quadrature refinement and base-R PCA matrix match single-fit references", {
  skip_on_cran()
  d <- expand.grid(Person = sprintf("p%02d", 1:24), Rater = c("r1", "r2", "r3"), Criterion = c("Person", "TaskB"),
                   KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
  set.seed(4041)
  smat <- cbind(sample(0:3, nrow(d), replace = TRUE), sample(0:3, nrow(d), replace = TRUE))
  bf <- mfrm_batch_fit(d, person = "Person", facets = c("Rater", "Criterion"),
                       score = "Score", score_matrix = smat, model = "RSM",
                       method = "MML", population_formula = ~ 1, threads = 2L, return_fits = TRUE)
  for (j in 1:2) {
    dj <- d
    dj$Score <- smat[, j]
    fj <- fit_mfrm(dj, person = "Person", facets = c("Rater", "Criterion"),
                   score = "Score", model = "RSM", method = "MML", population_formula = ~ 1)
    expect_equal(bf[[j]]$xi, fj$xi, tolerance = 1e-12)
    expect_equal(bf[[j]]$xi_covariance_model, fj$xi_covariance_model, tolerance = 1e-12)
    expect_identical(bf[[j]]$quadrature_check$orders, fj$quadrature_check$orders)
    expect_identical(bf[[j]]$quadrature_check$stable, fj$quadrature_check$stable)
    expect_identical(bf[[j]]$readiness$ready, fj$readiness$ready)
    expect_identical(bf[[j]]$boundary_audit$status, fj$boundary_audit$status)
  }
  diag1 <- diagnose_mfrm(bf[[1]], residual_pca = "both")
  expect_true("Person" %in% colnames(diag1$residual_pca_by_facet$Criterion$residual_matrix))
})
