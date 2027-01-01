test_that("person-fit flags use the adjusted JML statistic at the default cutoff", {
  f <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))$fit
  z <- compute_person_fit_indices(f)
  expect_equal(nrow(z), nrow(f$person))
  expect_true(all(is.finite(z$lz_star)))
  expect_equal(z$ReportValue, z$lz_star)
  expect_equal(z$Flagged, abs(z$lz_star) > qnorm(.975))
})

test_that("Table 7 flags use four separate strict checks with aligned printed values", {
  f <- readRDS(system.file("examples", "bias-jml.rds", package = "mfrmr"))$fit
  # Controlled boundaries, including a case where rounding creates a disagreement.
  f$person$InfitMnSq[1:2] <- c(.499256, .50)
  f$person$OutfitMnSq[1:2] <- c(1.5001, 1.50)
  f$person$InfitZSTD[1:2] <- c(-2.004, -2)
  f$person$OutfitZSTD[1:2] <- c(2.004, 2)
  ref <- data.frame(Facet = "Person", Level = rev(f$person$Person[1:2]),
                    InfitMnSq = .5, OutfitMnSq = c(1.5, 1.51), InfitZSTD = -2, OutfitZSTD = 2)
  diag <- diagnose_mfrm(f, mnsq_range = c(.5, 1.5))
  flags <- summary(diag, reference = ref, digits = 2)
  one <- subset(flags$fit_checks, Facet == "Person" & Level == f$person$Person[1])
  expect_equal(one$Rounded, c(.5, 1.5, -2, 2))
  expect_true(all(one$Flagged & one$RoundingChanged & !one$RoundedFlagged))
  expect_identical(one$Agree, c(FALSE, TRUE, FALSE, FALSE))
  expect_identical(one$AgreeRounded, !one$Agree)
  expect_identical(one$ReferenceAtLimit, !one$Agree)
  two <- subset(flags$fit_checks, Facet == "Person" & Level == f$person$Person[2])
  expect_true(all(!two$Flagged & two$Agree & two$AgreeRounded))
  s <- flags$fit_summary
  expect_equal(sum(s$Compared), 8L)
  expect_equal(sum(s$Disagreements, na.rm = TRUE), 3L)
  expect_equal(sum(s$RoundedDisagreements, na.rm = TRUE), 1L)
  expect_true(all(is.na(s$Disagreements[s$Compared == 0])))
  expect_equal(flags$fit_settings$RelativeTolerance, f$control$reltol)
  custom <- summary(diag, mnsq_range = c(.4, 1.6), zstd_limit = 2.1, include_person = TRUE)
  expect_false(any(subset(custom$fit_checks, Level == f$person$Person[1])$Flagged))
  expect_false("Compared" %in% names(custom$fit_summary))
})

test_that("missing diagnostics, unequal counts and incomplete reference rows stay distinct", {
  f <- readRDS(system.file("examples", "bias-jml.rds", package = "mfrmr"))$fit
  ref <- head(subset(diagnose_mfrm(f)$measures, Facet == "Person"), 3)
  ref$ObsCount[1:2] <- c(NA, ref$ObsCount[2] + 1)
  ref$InfitZSTD[3] <- NA_real_
  f$person$OutfitZSTD[3] <- NA_real_
  diag <- diagnose_mfrm(f, mnsq_range = c(.5, 1.5))
  flags <- summary(diag, reference = ref, digits = 2)
  x <- flags$fit_checks
  expect_equal(sum(flags$fit_summary$Compared), 2L)
  expect_equal(sum(flags$fit_summary$Withheld), 1L)
  expect_equal(sum(x$ComparisonReason == "count_mismatch"), 4L)
  expect_equal(sum(x$ComparisonReason == "count_unavailable"), 4L)
  expect_equal(sum(x$ComparisonReason == "reference_element_missing"), nrow(x) - 12L)
  expect_equal(sum(x$ComparisonReason == "reference_statistic_unavailable"), 1L)
  expect_equal(sum(x$Reason == "statistic_unavailable"), 1L)
  expect_true(all(is.na(x$Agree[nzchar(x$ComparisonReason) | nzchar(x$Reason)])))
  expect_equal(x$ReferenceCount[x$Level == ref$Level[2]], rep(ref$ObsCount[2], 4))
  expect_error(summary(diag, reference = rbind(ref, ref)), "unique")
  expect_error(summary(diag, reference = transform(ref, Facet = "unknown")), "Unknown")
  expect_error(summary(diag, reference = transform(ref, Level = "")), "complete")
  expect_error(summary(diag, reference = transform(ref, ObsCount = -1)), "nonnegative")
  expect_error(summary(diag, reference = transform(ref, InfitZSTD = "2")), "numeric")
  expect_error(summary(diag, reference = data.frame()), "columns")
  expect_error(summary(diag, digits = 1.1), "digits")
  expect_error(diagnose_mfrm(f, zstd_limit = 0), "zstd_limit")
  expect_error(diagnose_mfrm(f, mnsq_range = c(1, .5)), "lower")
})

test_that("calibration readiness gates both raw and rounded flags", {
  d <- transform(load_mfrmr_data("example_bias"), wt = 2)
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "JML", weight = "wt")
  diag <- diagnose_mfrm(f)
  flags <- summary(diag, reference = diag$measures)
  x <- flags$fit_checks
  expect_true(all(grepl("nonunit_observation_weights", x$Reason)))
  expect_true(all(is.na(x$Flagged) & is.na(x$RoundedFlagged) & is.na(x$RoundingChanged)))
  expect_true(all(is.na(x$Agree) & is.na(x$AgreeRounded)))
  s <- flags$fit_summary
  expect_true(all(s$Total == s$Withheld & s$Compared == 0 & is.na(s$Flags)))
})

test_that("CML counts interior shared totals and retains the observed overlap", {
  d <- data.frame(Essay = rep(sprintf("%02d", 1:6), each = 2), Rater = rep(c("A", "B"), 6),
                  Score = c(0,0, 1,1, 1,0, 0,1, 1,0, 0,1))
  f <- fit_mfrm(d, "Essay", "Rater", "Score", method = "CML")
  contrast <- list(gap = c(A = -1, B = 1))
  x <- mfrm_contrasts(f, contrast, "Rater", response_id = "Essay")
  expect_equal(x$estimates$SharedPersons, 6)
  expect_equal(x$estimates$SharedResponses, 6)
  expect_equal(x$estimates$CMLNonExtremeSharedPersons, 4)
  expect_equal(x$overlap$CMLNonExtreme, !x$overlap$Person %in% c("01", "02"))
  expect_equal(x$estimates$Estimate, 0, tolerance = 1e-7)
  # Four discordant binary pairs at equal odds have total information 4/4.
  expect_equal(x$estimates$SE, 1, tolerance = 1e-7)
  expect_true(is.na(x$estimates$JMLInformativeSharedPersons))
  diag <- diagnose_mfrm(f)
  report <- summary(diag, reference = diag$measures)
  expect_true("Essay" %in% report$fit_summary$Facet)
  expect_true(all(report$fit_checks$Agree, na.rm = TRUE))
  ref <- transform(diag$measures, Facet = ifelse(Facet == "Person", "Essay", Facet))
  expect_identical(summary(diag, reference = ref)$fit_checks, report$fit_checks)
  skip_if_not_installed("openxlsx")
  path <- export_facets_tables(diag, criterion_contrasts = contrast, criterion_facet = "Rater",
                               response_id = "Essay")
  on.exit(unlink(path), add = TRUE)
  main <- openxlsx::read.xlsx(path, sheet = "Main facet contrasts", startRow = 3)
  expect_equal(main$CMLNonExtremeSharedPersons, 4)
  expect_false("Reference" %in% names(openxlsx::read.xlsx(path, sheet = "Fit checks", startRow = 3)))
})

test_that("CML can use an indirect link when all directly shared totals are extreme", {
  d <- data.frame(Essay = rep(1:6, each = 2),
                  Rater = c("A","B", "A","B", "A","C", "A","C", "B","C", "B","C"),
                  Score = c(0,0, 1,1, 1,0, 0,1, 0,1, 1,0))
  f <- fit_mfrm(d, "Essay", "Rater", "Score", method = "CML")
  x <- mfrm_contrasts(f, list(gap = c(A = -1, B = 1)), "Rater")
  expect_equal(x$estimates$SharedPersons, 2)
  expect_equal(x$estimates$CMLNonExtremeSharedPersons, 0)
  expect_false(any(x$overlap$CMLNonExtreme))
  expect_identical(x$estimates$LinkBasis, "indirect rating design")
  expect_identical(x$estimates$Status, "provided")
  expect_equal(x$estimates$SE, 2, tolerance = 1e-7)
})

test_that("the optional Excel sheets preserve both decisions and the underlying precision", {
  skip_on_cran()
  skip_if_not_installed("openxlsx")
  f <- readRDS(system.file("examples", "bias-jml.rds", package = "mfrmr"))$fit
  ref <- data.frame(Facet = "Person", Level = "P048", ObsCount = 8, InfitMnSq = .5,
                    OutfitMnSq = NA, InfitZSTD = NA, OutfitZSTD = NA)
  diag <- diagnose_mfrm(f, mnsq_range = c(.5, 1.5), zstd_limit = 2.5)
  path <- export_facets_tables(diag, reference = ref, digits = 2)
  on.exit(unlink(path), add = TRUE)
  expect_equal(tail(openxlsx::getSheetNames(path), 3), c("Fit settings", "Fit summary", "Fit checks"))
  settings <- openxlsx::read.xlsx(path, sheet = "Fit settings", startRow = 3)
  expect_equal(settings$ZSTDLimit, 2.5)
  expect_equal(settings$Digits, 2)
  expect_equal(settings$MnSqLower, .5)
  x <- openxlsx::read.xlsx(path, sheet = "Fit checks", startRow = 3)
  a <- subset(x, Level == "P048" & Statistic == "InfitMnSq")
  expect_equal(a$Value, f$person$InfitMnSq[48], tolerance = 1e-13)
  expect_true(a$Flagged && !a$RoundedFlagged && !a$Agree && a$AgreeRounded)
  s <- openxlsx::read.xlsx(path, sheet = "Fit summary", startRow = 3)
  expect_equal(sum(s$Compared), 1)
})

test_that("the element screen keeps MnSq flags independent of ZSTD and printing", {
  f <- readRDS(system.file("examples", "bias-jml.rds", package = "mfrmr"))$fit
  d <- diagnose_mfrm(f, zstd_limit = 2)
  rows <- which(d$measures$Facet == "Rater")
  d$measures$InfitMnSq[rows] <- c(.7, 1.3, .69, 1.31)
  d$measures$OutfitMnSq[rows] <- 1
  d$measures$InfitZSTD[rows] <- c(-2.004, 2.004, -2, 2)
  d$measures$OutfitZSTD[rows] <- c(NA, 0, 0, 0)
  s <- summary(d, digits = 2)
  x <- subset(s$fit_screen, Facet == "Rater")
  expect_equal(nrow(s$fit_screen), nrow(f$facets))
  expect_identical(x$Flagged, c(FALSE, FALSE, TRUE, TRUE))
  expect_identical(x$InfitZSTDStatus, c("below", "above", "within", "within"))
  expect_identical(x$OutfitZSTDStatus, c("withheld", "within", "within", "within"))
  expect_equal(subset(s$fit_summary, Facet == "Rater" & Statistic == "InfitZSTD")$ChangedByRounding, 2)
  expect_equal(nrow(s$fit_checks), 4 * nrow(s$fit_screen))
  printed <- capture.output(print(s))
  expect_true(any(grepl("2.004*", printed, fixed = TRUE)))
  expect_true(any(grepl("NA?", printed, fixed = TRUE)))
  expect_identical(s$fit_screen, summary(d, digits = 4)$fit_screen)
  expect_identical(s$flagged_elements, summary(d, zstd_limit = 1)$flagged_elements)
  d$zstd_limit <- NULL
  expect_identical(s$fit_screen, summary(unserialize(serialize(d, NULL)))$fit_screen)
  expect_error(summary(d, zstd_limit = Inf), "zstd_limit")
  expect_error(summary(d, include_person = FALSE, reference = d$measures), "Unknown")
})

test_that("the selected MML basis reaches the screen, checks and workbook", {
  skip_on_cran()
  f <- readRDS(system.file("examples", "operational-mml.rds", package = "mfrmr"))$fit
  d <- diagnose_mfrm(f)
  posterior <- summary(d, include_person = TRUE)
  expect_error(summary(d, reference = d$measures, fit_method = "plugin"), "FitBasis")
  ref <- diagnose_mfrm(f, fit_method = "plugin")$measures
  plugin <- summary(d, reference = ref, fit_method = "plugin")
  expect_identical(posterior$fit_settings$Basis, "posterior")
  expect_identical(plugin$fit_settings$Basis, "plugin")
  expect_true(posterior$fit_settings$Whexact)
  expect_false(posterior$fit_settings$PluginWhexact)
  expect_false(plugin$fit_settings$Whexact)
  expect_equal(posterior$fit_screen$InfitZSTD, d$measures$PostInfitZSTD)
  expect_equal(plugin$fit_screen$InfitZSTD, ref$InfitZSTD)
  for (metric in c("InfitMnSq", "OutfitMnSq", "InfitZSTD", "OutfitZSTD")) {
    a <- posterior$fit_checks
    b <- plugin$fit_checks
    expect_value(a$Value[a$Statistic == metric], d$measures[[paste0("Post", metric)]])
    expect_value(d$measures[[metric]], d$measures[[paste0("Post", metric)]])
    expect_value(b$Value[b$Statistic == metric], d$measures[[paste0("Plugin", metric)]])
  }
  expect_true(all(plugin$fit_checks$Agree, na.rm = TRUE))
  legacy <- d
  legacy$measures <- ref
  legacy$measures$FitBasis <- NULL
  expect_identical(summary(legacy, include_person = TRUE)$fit_screen, posterior$fit_screen)
  expect_identical(summary(legacy, fit_method = "plugin", include_person = TRUE)$fit_screen,
                   plugin$fit_screen)
  skip_if_not_installed("openxlsx")
  path <- export_facets_tables(d)
  on.exit(unlink(path), add = TRUE)
  expect_identical(openxlsx::read.xlsx(path, sheet = "Fit settings", startRow = 3)$Basis, "posterior")
  tab <- openxlsx::read.xlsx(path, sheet = "Fit checks", startRow = 3)
  expect_equal(tab$Value, posterior$fit_checks$Value)
})

test_that("MML tables and plots use the same rater statistics as the selected screen", {
  skip_on_cran()
  data <- load_mfrmr_data("example_core")
  f <- fit_mfrm(data, "Person", c("Rater", "Criterion"), "Score", model = "RSM",
                method = "MML", rating_min = 1, rating_max = 4, quad_points = 121L, reltol = 1e-10)
  # TAM 4.3-25 msq.itemfit, grouped by rater. Full 48 x 16 response matrix,
  # scores 0:3, shared steps, 121 nodes on [-9, 9], conv 1e-9, convD 1e-11.
  tam <- rbind(
    R01 = c(1.046095585, 1.046750601,  0.522945960,  0.518935678),
    R02 = c(0.914580076, 0.992510820, -0.918919008, -0.047141949),
    R03 = c(0.973252416, 0.978581892, -0.262223674, -0.197446940),
    R04 = c(1.038114542, 1.027371025,  0.437927953,  0.317346747))
  wf <- mfrm_workflow(data, "Person", c("Rater", "Criterion"), "Score", fit = f)
  post <- step_mfrm_diagnose(wf)
  point <- step_mfrm_diagnose(wf, fit_method = "plugin")
  r <- tidy(post, "raters")
  cols <- c("infit_mnsq", "outfit_mnsq", "infit_zstd", "outfit_zstd")
  expect_setequal(r$term, rownames(tam))
  expect_lt(max(abs(as.matrix(r[cols]) - tam[r$term, ])), 1e-6)
  expect_true(all(r$fit_basis == "posterior"))
  expect_lt(r$plugin_infit_zstd[r$term == "R01"], 0)
  expect_equal(tidy(point, "raters")$infit_zstd, r$plugin_infit_zstd)
  expect_equal(tidy(point, "raters")$real.se, r$real.se)
  expect_equal(tidy(f, fit_method = "plugin")$infit_zstd, f$facets$InfitZSTD)
  expect_error(tidy(f, "steps", fit_method = "plugin"), "facets")
  for (x in list(post, point)) {
    basis <- x$diagnostics$fit_method
    meta <- summary(x)$metadata$calibration
    expect_exact(meta$FitBasis, basis)
    expect_exact(meta$Whexact, basis == "posterior")
    expect_flag(meta$PluginWhexact, FALSE)
    expect_flag(grepl("plugin_infit|post_infit", format_mfrm_table(x, "raters")), FALSE)
    expect_value(summary(x)$measurement_facets$InfitZSTD, tidy(x, "facets")$infit_zstd)
    expect_value(tidy(x, "persons")$infit_zstd, tidy(f, "persons", fit_method = basis)$infit_zstd)
    expect_value(plot(x, "persons", draw = FALSE)$data$InfitMnSq, tidy(x, "persons")$infit_mnsq)
    qc <- plot(x, "qc", draw = FALSE)$data
    expect_value(qc$Y[qc$Panel == "1. Facet Infit MnSq"], tidy(x, "facets")$infit_mnsq)
    expect_match(format_mfrm_table(x, "fit"), basis)
  }
  f$facets$PostInfitZSTD[1L] <- NA_real_
  expect_true(is.na(tidy(f)$infit_zstd[1L]))
  expect_true(is.finite(tidy(f)$plugin_infit_zstd[1L]))
})

test_that("the plug-in correction is explicit and leaves calibration and mean squares unchanged", {
  data <- load_mfrmr_data("example_core")
  wf <- mfrm_workflow(data, "Person", c("Rater", "Criterion"), "Score")
  a <- step_mfrm_measure(wf, method = "JML")$fit
  b <- mfrm_analysis(data, "Person", c("Rater", "Criterion"), "Score", method = "JML",
                     whexact = TRUE)$fit
  expect_false(summary(diagnose_mfrm(a))$fit_settings$Whexact)
  expect_true(summary(diagnose_mfrm(b))$fit_settings$Whexact)
  expect_equal(coef(a), coef(b))
  expect_equal(a$facets$InfitMnSq, b$facets$InfitMnSq)
  expect_true(all(b$facets$InfitZSTD > a$facets$InfitZSTD))
  expect_true(all(b$facets$OutfitZSTD > a$facets$OutfitZSTD))
  batch <- mfrm_batch_fit(list(data), "Person", c("Rater", "Criterion"), "Score",
                          method = "JML", whexact = TRUE)[[1L]]
  expect_equal(batch$facets$InfitZSTD, b$facets$InfitZSTD)
  expect_error(mfrm_batch_fit(list(data), "Person", c("Rater", "Criterion"), "Score",
                              whexact = NA), "whexact")
  wf$fit <- a
  cached <- step_mfrm_diagnose(wf)
  cached$fit <- b
  expect_null(summary(cached)$rater_diagnostics)
  expect_error(tidy(cached, "raters"), "step_mfrm_diagnose")
  fresh <- step_mfrm_diagnose(cached)
  expect_equal(tidy(fresh, "raters")$infit_zstd, b$facets$InfitZSTD[b$facets$Facet == "Rater"])
  expect_error(step_mfrm_measure(wf, method = "JML", whexact = "TRUE"), "whexact")
})

test_that("rater and criterion summaries reproduce the individual feedback and raw scores", {
  skip_on_cran()
  fit <- readRDS(system.file("examples", "operational-mml.rds", package = "mfrmr"))$fit
  data <- fit$encoding$retained_data
  diag <- diagnose_mfrm(fit)
  patterns <- function(x) summary(x, rater_facet = "Rater",
    criterion_facet = "Criterion")$rating_patterns$by_criterion
  x <- patterns(diag)
  expected <- as.numeric(fitted(fit, type = "response"))
  for (i in seq_len(nrow(x))) {
    use <- data$Rater == x$Level[i] & data$Criterion == x$Criterion[i]
    expect_value(x$SDScore[i], sd(data$Score[use]))
    expect_value(x$ResidualExpectedCorrelation[i], cor(data$Score[use] - expected[use], expected[use]))
  }
  wf <- step_mfrm_diagnose(mfrm_workflow(data, "Person", c("Rater", "Criterion"), "Score", fit = fit))
  feedback <- .mfrm_rater_card(wf, "R01", "Criterion", 3)$tables[["Central tendency screen"]]
  rows <- subset(x, Level == "R01")
  expect_equal(rows$ResidualExpectedCorrelation[match(feedback$Criterion, rows$Criterion)],
               feedback$ResidualExpectedCorrelation)
  diag$fit$converged <- FALSE
  held <- patterns(diag)
  expect_true(all(is.na(held$ResidualExpectedCorrelation) & held$Status == "review_required"))
  expect_identical(held$SDScore, x$SDScore)
  expect_equal(sum(held$RatingRows), nrow(data))
  expect_true(is.na(.mfrm_score_spread(1:3, c(2, 1, 3), c(1, 1, 2), TRUE)$ResidualExpectedCorrelation))
})

test_that("rater concentration counts do not treat binary rows as top two", {
  d <- load_mfrmr_data("example_core")
  d$Score <- as.integer(d$Score > 2)
  f <- fit_mfrm(d, "Person", c("Rater","Criterion"), "Score", method = "MML")
  pat <- diagnose_mfrm(f, rater_facet = "Rater", criterion_facet = "Criterion")$rating_patterns
  for (x in pat[c("by_rater", "by_criterion")]) {
    expect_value(sum(x$RatingRows), nrow(d))
    expect_value(sum(x$AtMaximum), sum(d$Score))
    expect_value(sum(x$RowsWith3Plus), 0)
    expect_flag(all(is.na(x$TopTwoPercent) & is.na(x$BottomTwoPercent)))
  }
})
