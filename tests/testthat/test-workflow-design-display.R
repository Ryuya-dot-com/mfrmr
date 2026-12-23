test_that("anchored calibrations pass through a workflow with their retained rows", {
  d <- mfrmr::load_mfrmr_data("example_core")
  level <- as.character(d$Rater[1L])
  fit <- mfrmr::fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
    anchors = data.frame(Facet = "Rater", Level = level, Anchor = 0.25))
  work <- function(data) mfrm_workflow(data, "Person", c("Rater", "Criterion"), "Score", fit = fit)
  wf <- step_mfrm_diagnose(work(d))
  expect_identical(wf$fit, fit)
  expect_equal(tidy(wf, "raters")$estimate[tidy(wf, "raters")$term == level], 0.25)
  expect_match(render_mfrm_report(wf), "Calibration includes 1 fixed elements", fixed = TRUE)
  expect_error(work(d[nrow(d):1L, ]), "original order")
  display <- plot(wf, type = "pathway", facet = "Rater", fit_statistic = "both", draw = FALSE)
  expect_setequal(display$data$Statistic, c("Infit", "Outfit"))
  expect_equal(display$data$FitMnSq[display$data$Statistic == "Outfit"],
               tidy(wf, "raters")$post_outfit_mnsq)
  wf_plug <- step_mfrm_diagnose(work(d), fit_method = "plugin")
  display_plug <- plot(wf_plug, type = "pathway", facet = "Rater", fit_statistic = "both", draw = FALSE)
  expect_equal(display_plug$data$FitMnSq[display_plug$data$Statistic == "Outfit"],
               tidy(wf_plug, "raters")$outfit_mnsq)
  for (x in list(wf, wf_plug)) {
    p <- plot(x, "raters", fit_statistic = "outfit", draw = FALSE)
    prefix <- if (x$diagnostics$fit_method == "posterior") "post_" else ""
    expect_equal(p$data$FitMnSq, tidy(x, "raters")[[paste0(prefix, "outfit_mnsq")]])
    expect_equal(p$data$FitZSTD, tidy(x, "raters")[[paste0(prefix, "outfit_zstd")]])
    expect_true(is.na(p$data$Low[p$data$Level == level]))
    expect_false("DiagnosticFlag" %in% names(p$data))
  }
  fit$facets$InfitMnSq[fit$facets$Facet == "Rater"] <- NA_real_
  fit$facets$PostInfitMnSq[fit$facets$Facet == "Rater"] <- NA_real_
  both <- plot(step_mfrm_diagnose(work(d)), "raters", fit_statistic = "both",
               fit_method = "both", draw = FALSE)
  expect_equal(as.character(ggplot2::ggplot_build(both)$layout$layout$Statistic), c("Infit", "Outfit"))
  expect_true(all(both$data$Statistic == "Outfit"))
  marks <- ggplot2::ggplot_build(both)$data
  ids <- Filter(function(x) "label" %in% names(x), marks)[[1]]
  last <- tapply(both$data$FitMnSq, both$data$Level, max)
  expect_setequal(ids$label, names(last))
  expect_true(all(ids$x > last[as.character(ids$label)]))
  post <- both$data$FitBasis == "Posterior-integrated"
  expect_equal(both$data$FitZSTD[post], tidy(wf, "raters")$post_outfit_zstd)
  expect_equal(both$data$FitZSTD[!post], tidy(wf, "raters")$outfit_zstd)
  expect_true(any(grepl("Infit .*0 of 4", attr(both, "mfrm_notes"))))
})

test_that("rater plots respect the requested statistic, recorded limits and missing values", {
  f <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))$fit
  r <- f$facets$Facet == "Rater"
  f$facets$InfitMnSq[r] <- c(NA, 1, 1, 1)
  f$facets$OutfitMnSq[r] <- c(.79, 1.20, 1.21, NA)
  f$facets$OutfitZSTD[r] <- c(-1.5, 3, NA, 0)
  f$facets$RealSE[which(r)[1]] <- Inf
  base <- mfrm_workflow(load_mfrmr_data("example_core"), "Person", c("Rater","Criterion"), "Score", fit = f)
  wf <- step_mfrm_diagnose(base, mnsq_range = c(.80, 1.20), zstd_limit = 1.5)
  original <- tidy(wf, "raters")
  expect_identical(original$flag[1], "Infit MnSq unavailable")
  p <- plot(wf, "raters", fit_statistic = "outfit", draw = FALSE)
  expect_equal(p$data$FitMnSq, original$outfit_mnsq[1:3])
  expect_equal(p$data$FitZSTD, original$outfit_zstd[1:3])
  expect_identical(as.character(p$data$FitBand),
                   c("Below Lower Fit Bound", "No flag", "Outside MnSq (ZSTD Unavailable)"))
  expect_true(is.na(p$data$Low[1]) && is.na(p$data$High[1]))
  expect_null(p$labels$caption)
  expect_error(plot(wf, "raters", fit_statistic = "other", draw = FALSE), "arg")
  both <- plot(wf, "raters", fit_statistic = "both", draw = FALSE)
  expect_equal(nrow(both$data), 6L)
  expect_identical(both$data$FitMnSq, plot(base, "raters", fit_statistic = "both", draw = FALSE)$data$FitMnSq)
  dash <- plot(wf, "dashboard", fit_statistic = "both", draw = FALSE)
  expect_identical(dash$raters$data, both$data)
  expect_identical(tidy(wf, "raters"), original)
  if (requireNamespace("plotly", quietly = TRUE)) {
    w <- plot(wf, "raters", fit_statistic = "outfit", interactive = TRUE)
    tips <- unlist(lapply(w$x$data, "[[", "text"), use.names = FALSE)
    expect_true(any(grepl("Statistic: Outfit", tips, fixed = TRUE)))
    expect_true(any(grepl("ZSTD: -1.5", tips, fixed = TRUE)))
    expect_false(any(grepl("Diagnostic Flag: Infit", tips, fixed = TRUE)))
    expect_null(w$append)
  }
})

test_that("nonfinite locations and unready calibration do not generate spurious fit bands", {
  f <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))$fit
  r <- which(f$facets$Facet == "Rater")
  f$facets$Estimate[r[1:3]] <- c(Inf, NA, NA)
  work <- function() mfrm_workflow(load_mfrmr_data("example_core"), "Person", c("Rater","Criterion"),
                                   "Score", fit = f) |> step_mfrm_diagnose()
  p <- plot(work(), "raters", draw = FALSE)
  expect_equal(nrow(p$data), 1L)
  expect_true(any(grepl("measure is unavailable", attr(p, "mfrm_notes"))))
  f$converged <- FALSE
  q <- plot(work(), "raters", fit_statistic = "both", draw = FALSE)
  expect_equal(nrow(q$data), 2L)
  expect_true(all(q$data$FitBand == "Review required"))
  expect_true(all(is.na(q$data$Low) & is.na(q$data$High)))
  expect_no_warning(ggplot2::ggplotGrob(q))
})

test_that("reports count absent and missing ratings against the planned roster", {
  ratings <- mfrmr::load_mfrmr_data("example_core")
  roster <- ratings[c("Person", "Rater", "Criterion")]
  ratings$Score[2L] <- NA
  expect_warning(wf <- mfrm_workflow(ratings[-1L, ], "Person", c("Rater", "Criterion"), "Score",
                      expected_design = roster), "Omitted 1 rating row")
  expect_equal(summary(wf)$planned_coverage$MissingExpectedCells, 2L)
  expect_match(render_mfrm_report(wf), "2 not observed", fixed = TRUE)
  expect_match(render_mfrm_report(wf, "html"), "Assignment gaps by facet level", fixed = TRUE)
  s <- summary(wf)
  gaps <- s$report_tables[["Assignment gaps by facet level"]]
  expect_equal(sum(gaps$AbsentCells[gaps$Facet == "Rater"]), 1L)
  expect_equal(sum(gaps$ExcludedCells[gaps$Facet == "Criterion"]), 1L)
  expect_equal(nrow(s$missing_by_level), 8L)
  wf$missing_by_level <- NULL
  expect_null(summary(wf)$report_tables[["Assignment gaps by facet level"]])
})

test_that("workflow connectivity uses the fitted category support", {
  set.seed(261126L)
  facets <- c("Rater", "Criterion")
  d <- expand.grid(Person = sprintf("P%02d", 1:30), Rater = paste0("R", 1:4),
                   Criterion = LETTERS[1:3], stringsAsFactors = FALSE)
  support <- data.frame(Level = LETTERS[1:3], Min = c(1, 3, 1), Max = c(4, 5, 4))
  owner <- match(d$Criterion, support$Level)
  d$Score <- mapply(function(lo, hi) sample(seq.int(lo, hi), 1L),
                    support$Min[owner], support$Max[owner])
  d$Score[d$Person == "P01"] <- support$Max[owner[d$Person == "P01"]]
  original <- mfrm_workflow(d, "Person", facets, "Score", rating_min = 1, rating_max = 5)
  wf <- step_mfrm_measure(original, model = "PCM", step_facet = "Criterion",
                          category_support = support)
  direct <- check_mfrm_connectivity(d, "Person", facets, "Score", model = "PCM",
    step_facet = "Criterion", category_support = support, rating_min = 1, rating_max = 5)
  extreme <- function(w) {
    persons <- summary(w)$connectivity$person_summary
    unlist(persons[persons$Person == "P01", c("RawScore", "MaxScore", "ExtremeFlag")])
  }
  expect_equal(extreme(wf), c(RawScore = 52, MaxScore = 52, ExtremeFlag = 1))
  expect_equal(summary(wf)$connectivity$person_summary, direct$person_summary)
  expect_identical(wf$connectivity$rater_linkage, original$connectivity$rater_linkage)
  attached <- mfrm_workflow(d, "Person", facets, "Score", fit = wf$fit)
  expect_equal(extreme(attached), extreme(wf))
  diagnosed <- step_mfrm_diagnose(wf)
  r <- tidy(diagnosed, "raters")
  low <- d$Score == support$Min[owner]
  high <- d$Score == support$Max[owner]
  count <- function(mask) tabulate(match(d$Rater[mask], r$term), nbins = nrow(r))
  expect_equal(r$at_minimum, count(low))
  expect_equal(r$at_maximum, count(high))
  expect_equal(r$observed_sd, as.numeric(tapply(d$Score, d$Rater, sd)[r$term]))
  diagnosed$diagnostics$raters$SDScore <- NULL
  diagnosed$diagnostics$raters$AtMaximum <- 0L
  expect_equal(tidy(diagnosed, "raters")$at_maximum, count(high))
  patterns <- summary(diagnose_mfrm(wf$fit), rater_facet = "Rater",
    criterion_facet = "Criterion")$rating_patterns$by_criterion
  expect_equal(sum(patterns$AtMinimum), sum(low))
  expect_equal(sum(patterns$AtMaximum), sum(high))
  expect_equal(sum(patterns$RatingRows), nrow(d))
  expect_equal(sum(patterns$RowsWith3Plus), nrow(d))
  expect_equal(sum(patterns$TopTwo), sum(d$Score >= support$Max[owner] - 1))
  expect_equal(sum(patterns$BottomTwo), sum(d$Score <= support$Min[owner] + 1))
  expect_equal(patterns$TopTwoPercent, 100 * patterns$TopTwo / patterns$RatingRows)
  legacy <- wf
  legacy$connectivity <- original$connectivity
  legacy$connectivity_calibrated <- NULL
  expect_equal(extreme(unserialize(serialize(legacy, NULL))), extreme(wf))
  expect_equal(extreme(step_mfrm_measure(wf)), c(RawScore = 52, MaxScore = 60, ExtremeFlag = 0))
})

test_that("explicit over-limit G-Study retains the measurement workflow", {
  set.seed(6517L)
  d <- expand.grid(Person = 1:16, Rater = 1:2, Criterion = 1:2, Task = 1:2,
                   Site = 1:2, Mode = 1:2)
  d$Score <- sample(1:4, nrow(d), replace = TRUE)
  facets <- setdiff(names(d), c("Person", "Score"))
  expect_warning(
    wf <- mfrm_analysis(d, "Person", facets, "Score", g_facets = facets),
    "supports up to four non-person facets")
  expect_s3_class(wf$fit, "mfrm_fit")
  expect_equal(nrow(augment(wf)), nrow(d))
  expect_match(summary(wf)$gtheory_reason, "four non-person facets")
  expect_match(render_mfrm_report(wf, format = "html"), "G-Study unavailable", fixed = TRUE)
  expect_null(step_mfrm_gtheory(wf, g_facets = "Rater")$gtheory_reason)
  expect_error(step_mfrm_gtheory(wf, g_facets = c(facets, "Typo")), "Missing column.*Typo")
})

test_that("calibration and prediction reject ambiguous covariate IDs", {
  d <- mfrmr::load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  persons <- unique(as.character(d$Person))
  raters <- unique(as.character(d$Rater))
  pd <- data.frame(Person = persons, Prior = seq_along(persons) / length(persons))
  rd <- data.frame(Rater = raters, Tenure = seq_along(raters))
  estimate <- function(pd, rd) fit_mfrm(d, "Person", facets, "Score",
    population_formula = ~ Prior, person_data = pd,
    facet_formulas = list(Rater = ~ Tenure), facet_data = list(Rater = rd))
  bad_p <- rbind(pd, transform(pd[1L, ], Prior = 9))
  bad_r <- rbind(rd, transform(rd[1L, ], Tenure = 9))
  expect_error(estimate(bad_p, rd), "person_data.*Duplicate ID")
  expect_error(estimate(pd, bad_r[nrow(bad_r):1L, ]), "facet_data.*Duplicate ID")
  fit <- estimate(pd[nrow(pd):1L, ], rd[nrow(rd):1L, ])
  expect_equal(fitted(fit), fitted(estimate(pd, rd)))
  new <- d[1L, c("Person", facets)]
  new$Person <- "unseen"
  new$Rater <- "new"
  np <- data.frame(Person = "unseen", Prior = 0.5)
  nr <- data.frame(Rater = "new", Tenure = 2)
  expect_true(is.finite(predict(fit, new, person_data = np, facet_data = nr)))
  expect_error(predict(fit, new, person_data = rbind(np, transform(np, Prior = 1)),
                       facet_data = nr), "person_data.*Duplicate ID")
  expect_error(predict(fit, new, person_data = np,
                       facet_data = rbind(nr, transform(nr, Tenure = 3))),
               "facet_data.*Duplicate ID")
})
