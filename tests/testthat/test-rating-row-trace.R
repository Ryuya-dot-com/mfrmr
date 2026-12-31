test_that("both batch forms retain the calibration rows and field-level reasons of each replicate", {
  skip_on_cran()
  d <- load_mfrmr_data("example_core")
  d <- rbind(d, d[15L, ])
  d$Person <- as.character(d$Person)
  d$Rater <- as.character(d$Rater)
  d$Weight <- 1
  d$Score[2L] <- 99
  d$Person[3L] <- "absent"
  d$Rater[4L] <- NA
  d$Weight[c(5L, 6L, 7L)] <- c(0, NA, 2)
  d$Score[5L] <- 17
  d$Rater[8L] <- paste0(d$Rater[8L], " ")
  d2 <- d
  d2$Score[c(2L, 9L)] <- c(2L, NA)
  f <- c("Rater", "Criterion")
  args <- list(person = "Person", facets = f, score = "Score", weight = "Weight",
               missing_codes = c("99", "absent"), repeated_ratings = "independent")
  fit <- function(fun, ...) suppressWarnings(do.call(fun, c(list(...), args)))
  direct <- lapply(list(d, d2), function(x) fit(fit_mfrm, data = x))
  listed <- fit(mfrm_batch_fit, data = list(d, d2))
  matrix_args <- list(data = d, score_matrix = cbind(d$Score, d2$Score))
  shared <- suppressWarnings(do.call(mfrm_batch_fit, c(matrix_args, args)))
  compact <- suppressWarnings(do.call(mfrm_batch_fit, c(matrix_args, args, return_fits = FALSE)))
  for (i in 1:2) {
    ref <- direct[[i]]
    enc <- ref$encoding
    omitted <- c(if (i == 1) 2L, 3:6, if (i == 2) 9L)
    expect_identical(enc$omitted_rows, omitted)
    expect_equal(ref$rating_max, 4)
    expect_equal(enc$row_events$InputRow[enc$row_events$Reason == "independent_repeat"], nrow(d))
    for (candidate in list(listed[[i]], shared[[i]])) {
      expect_identical(candidate$encoding$retained_rows, enc$retained_rows)
      expect_identical(candidate$encoding$row_events, enc$row_events)
      expect_equal(candidate$loglik, ref$loglik, tolerance = 1e-8)
      expect_identical(summary(candidate)$readiness$reason_codes, summary(ref)$readiness$reason_codes)
    }
    expect_identical(attr(compact, "row_events")[[i]], enc$row_events)
  }
  expect_equal(compact$RetainedRows, rep(nrow(d) - 5, 2))
  expect_equal(compact$OmittedRows, c(5, 5))
  expect_equal(compact$RepeatedRows, c(1, 1))
  desc <- fit(describe_mfrm_data, data = d, include_agreement = FALSE)
  events <- direct[[1]]$encoding$row_events
  expect_identical(desc$row_events, events)
  expect_equal(events$Reason, c("missing_code", "missing_code", "missing_id", "zero_weight",
                                "missing_weight", "nonunit_weight", "trimmed_id", "independent_repeat"))
  expect_equal(events$Column, c("Score", "Person", "Rater", "Weight", "Weight", "Weight", "Rater", NA))
  # Shared native path with one common ID/weight mask and no score omissions.
  clean <- d2
  clean$Score[9] <- 2
  both <- fit(mfrm_batch_fit, data = clean, score_matrix = cbind(clean$Score, clean$Score))
  expect_identical(both[[2L]]$encoding$omitted_rows, 3:6)
  expect_equal(both[[2L]]$rating_max, 4)
  gap <- ifelse(clean$Score == 2, 3L, clean$Score)
  warnings <- character()
  withCallingHandlers(mfrm_batch_fit(d[-(1:9), ], "Person", f, "Score",
    score_matrix = cbind(clean$Score, gap)[-(1:9), ], repeated_ratings = "independent",
    method = "MML", mml_integration = "fixed"), warning = function(w) {
      warnings <<- c(warnings, conditionMessage(w))
      invokeRestart("muffleWarning")
    })
  expect_true(any(grepl("Missing intermediate score categories", warnings, fixed = TRUE)))
})

test_that("group screening, augmentation and reports trace both input tables", {
  d <- load_mfrmr_data("example_core")
  d$Rater <- as.character(d$Rater)
  d$Group <- rep(c("A", "B"), length.out = nrow(d))
  d$Group[c(13L, 14L)] <- c(NA, "C")
  d$Weight <- 1
  d$Score[2L] <- 99
  d$Weight[5L] <- 0
  d$Rater[11L] <- paste0(d$Rater[11L], " ")
  d <- rbind(d, transform(d[17L, ], Group = "B"))
  f <- c("Rater", "Criterion")
  fit <- suppressWarnings(fit_mfrm(d, "Person", f, "Score", missing_codes = TRUE, weight = "Weight",
                                   repeated_ratings = "independent"))
  run <- function(x, method = "raju_welch") analyze_dff(fit, "Rater", "Group", data = x,
    method = method, min_obs = 2L, reference = "A", focal = "B")
  kept <- setdiff(seq_len(nrow(d)), c(2L, 5L))
  filtered <- d[kept, ]
  implicit <- run(NULL)
  perm <- seq_len(nrow(d))
  perm[c(17L, nrow(d))] <- rev(perm[c(17L, nrow(d))])
  for (x in list(d, filtered, d[rev(seq_len(nrow(d))), ], d[perm, ])) {
    actual <- run(x)
    expect_equal(actual$table, implicit$table)
    expect_identical(actual$row_usage, implicit$row_usage)
  }
  expect_identical(implicit$row_usage$CalibrationRow, kept)
  expect_identical(implicit$row_usage$Group, d$Group[kept])
  expect_equal(implicit$row_usage$Usage[match(c(13L, 14L), kept)], c("missing_group", "other_group"))
  x <- d
  x$Weight[15L] <- 3
  expect_error(run(x), "retained calibration ratings and weights")
  fit_no_group <- fit
  fit_no_group$encoding$retained_data$Group <- NULL
  expect_error(analyze_dff(fit_no_group, "Rater", "Group", data = d[rev(seq_len(nrow(d))), ],
                           method = "mh"), "original order")
  # Split likelihood refits must inherit the declared interpretation of repeat occasions.
  for (method in c("mh", "logistic", "mml_lrt")) {
    result <- run(d, method)
    expect_identical(result$row_usage, implicit$row_usage)
    expect_equal(result$table[c("Level", "ObsRef", "ObsFocal")],
                 implicit$table[c("Level", "ObsRef", "ObsFocal")])
  }
  split_test <- run(d, "cml_lrt")
  expect_identical(split_test$row_usage, implicit$row_usage)
  expect_false(any(grepl("repeated_rating|duplicate", split_test$table$InferenceReason)))
  wf <- mfrm_workflow(filtered, "Person", f, "Score", fit = fit)
  a <- augment(wf)
  expect_identical(a$.row_id, seq_len(nrow(filtered)))
  expect_identical(a$.calibration_row, kept)
  expect_equal(a$Observed, d$Score[a$.calibration_row])
  wf <- step_mfrm_diagnose(wf, dff_group = "Group", dff_method = "raju_welch",
                           dff_reference = "A", dff_focal = "B", dff_min_obs = 2L)
  expect_equal(augment(wf), a)
  expect_equal(as.data.frame(wf$diagnostics$dff), as.data.frame(implicit$table))
  expect_identical(wf$diagnostics$dff_row_usage, implicit$row_usage)
  expect_identical(wf$diagnostics$dff_eligibility, implicit$eligibility)
  for (fmt in c("markdown", "html")) {
    out <- render_mfrm_report(wf, fmt, include_rater_cards = FALSE)
    for (label in c("Calibration input row events", "zero_weight", "independent_repeat",
                    "DFF rating selection", "DFF eligibility by rater", "missing_group", "CalibrationRow"))
      expect_match(out, label, fixed = TRUE)
  }
  if (mfrmr_full_regression() && requireNamespace("officer", quietly = TRUE)) {
    file <- tempfile(fileext = ".docx")
    on.exit(unlink(file), add = TRUE)
    word_text <- function(...) {
      render_mfrm_report(wf, "docx", file = file, ...)
      officer::docx_summary(officer::read_docx(file))$text
    }
    contents <- word_text(include_rater_cards = FALSE)
    expect_true(all(c("CalibrationRow", "missing_group", "zero_weight") %in% contents))
    expect_true("CalibrationRow" %in% word_text(rater = wf$diagnostics$unexpected$Rater[1L]))
  }
})


test_that("a lost linking row and an isolated high score identify the source record", {
  d <- expand.grid(Person = 1:60, Rater = 1:4)
  d <- d[(d$Person <= 30) == (d$Rater <= 2), ]
  set.seed(302)
  d$Score <- sample(0:3, nrow(d), TRUE)
  d <- rbind(d, data.frame(Person = 1, Rater = 4, Score = 99))
  fit <- suppressWarnings(fit_mfrm(d, "Person", "Rater", "Score", method = "JML", missing_codes = TRUE))
  expect_identical(fit$encoding$omitted_rows, 121L)
  expect_equal(fit$connectivity$n_subsets, 2L)
  expect_false(summary(fit)$readiness$ready)
  expect_true("disconnected_design" %in% summary(fit)$readiness$reason_codes)

  d <- load_mfrmr_data("example_core")
  d$Score[c(2L, 17L)] <- c(NA, 9)
  expect_error(suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
    rating_max = 4)), "9 at input row 17")
  messages <- character()
  result <- withCallingHandlers(check_mfrm_connectivity(d, "Person", c("Rater", "Criterion"), "Score"),
    warning = function(w) {
      messages <<- c(messages, conditionMessage(w))
      invokeRestart("muffleWarning")
    })
  expect_true(any(grepl("9 at input row 17", messages, fixed = TRUE)))
  expect_false(result$interior_categories_supported)
})

test_that("a rare score next to a gap retains the original row and the five-point scale", {
  x <- data.frame(Student = 1:8, Judge = rep(c("a", "b"), 4),
                  Score = c(NA, 4, 1, 2, 4, 5, 5, 5), Weight = c(1, 1, 0, rep(1, 5)))
  expect_warning(desc <- describe_mfrm_data(x, "Student", "Judge", "Score",
      weight = "Weight", rating_min = 1, rating_max = 5, include_agreement = FALSE),
      "2 at input row 4")
  expect_equal(desc$score_distribution$Score, 1:5)
  expect_equal(desc$score_distribution$RawN, c(0, 1, 0, 2, 3))
  expect_equal(desc$score_support$unused_score_categories, c(1, 3))
})

test_that("data summaries distinguish original NAs, missing codes and absent assignments", {
  skip_on_cran()
  roster <- expand.grid(Student = 1:10, Item = letters[1:3], stringsAsFactors = FALSE)
  x <- transform(roster[-30, ], Points = seq_len(29) %% 2, Weight = 1)
  x$Points[1:2] <- 99
  check <- function(d) describe_mfrm_data(d, "Student", "Item", "Points", weight = "Weight",
    missing_codes = TRUE, expected_design = roster, include_agreement = FALSE)
  coded <- check(x)
  s <- summary(coded, top_n = 1)
  expect_equal(s$missing$Column, "Points")
  expect_equal(s$missing$Missing, 0L)
  expect_equal(s$missing$CodedMissing, 2L)
  expect_equal(s$missing$TotalMissingRate, 2/29)
  expect_false(any(grepl("No missing values", s$notes)))
  expect_equal(s$structural_missingness$MissingExpectedCells, 3)
  x$Points[3] <- NA
  x$Student[1] <- NA
  x$Weight[4:5] <- c(0, NA)
  review <- check(x)
  m <- review$missing_rate_summary
  expect_equal(m$Missing, c(1, 0, 1, 1))
  expect_equal(m$MissingRate, m$Missing/29)
  expect_equal(m$TotalMissing, c(1, 0, 3, 1))
  expect_equal(m$TotalMissingRate, m$TotalMissing/29)
  expect_equal(summary(review)$structural_missingness$MissingExpectedCells, 6)
  # Descriptions saved before the combined counts still have their row events.
  legacy <- review
  legacy$missing_rate_summary <- m[1:4]
  expect_identical(summary(legacy)$missing, summary(review)$missing)
  x$Student[6] <- 99
  expect_equal(check(x)$missing_rate_summary$CodedMissing, c(0, 0, 2, 0))
  expect_warning(explicit <- describe_mfrm_data(x, "Student", "Item", "Points", weight = "Weight",
                                missing_codes = 99, include_agreement = FALSE), "remove IDs.*Student.*99")
  expect_equal(explicit$missing_rate_summary$CodedMissing, c(1, 0, 2, 0))
})

test_that("facet gaps count assignments separately from supplied score fields", {
  skip_on_cran()
  plan <- expand.grid(ID = 1:4, Judge = c("A","B","C"), stringsAsFactors = FALSE)
  x <- transform(plan[1:8, ], Y = rep(0:1, 4), W = 1)
  x$Y[c(1, 2)] <- c(NA, 99)
  x$W[3] <- 0
  x$Judge[2] <- " A "
  # A1 has a usable repeat. A2 has two missing scores. A3 only has zero weight.
  x <- rbind(x, transform(x[1, ], Y = 0), x[2, ],
    data.frame(ID = c(1, 1), Judge = c("outside", "99"), Y = c(0, 99), W = 1))
  check <- function(roster) describe_mfrm_data(x, "ID", "Judge", "Y", weight = "W",
    missing_codes = 99, expected_design = roster, include_person_facet = TRUE,
    include_agreement = FALSE)
  expect_warning(d <- check(plan), "remove IDs.*Judge.*99")
  m <- subset(d$missing_by_level, Facet == "Judge")
  a <- subset(m, Level == "A")
  expect_equal(a$InputRows, 6)
  expect_equal(a$MissingScores, 3)
  expect_equal(a$MissingScoreRate, 3/6)
  expect_equal(a$ExpectedCells, 4)
  expect_equal(a$ExcludedCells, 2)
  expect_equal(a$AbsentCells, 0)
  expect_equal(a$MissingExpectedRate, 2/4)
  expect_equal(subset(m, Level == "C")$AbsentCells, 4)
  expect_true(is.na(subset(m, Level == "C")$MissingScoreRate))
  expect_equal(subset(m, Level == "outside")$UnexpectedObservedCells, 1)
  expect_true(is.na(subset(m, Level == "outside")$MissingExpectedRate))
  expect_equal(m$MissingScores[is.na(m$Level)], 1)
  for (g in split(d$missing_by_level, d$missing_by_level$Facet)) {
    expect_equal(sum(g$InputRows), nrow(x))
    expect_equal(sum(g$MissingScores), 4)
    expect_equal(sum(g$MissingExpectedCells), d$structural_missingness$summary$MissingExpectedCells)
    expect_equal(g$AbsentCells + g$ExcludedCells, g$MissingExpectedCells)
  }
  s <- summary(unserialize(serialize(d, NULL)), top_n = 1)
  expect_equal(subset(s$missing_by_level, Facet == "Judge")$Level, "C")
  expect_match(paste(capture.output(print(s)), collapse = " "), "assignment gaps by level")
  expect_warning(plain <- check(NULL), "remove IDs.*Judge.*99")
  expect_false("ExpectedCells" %in% names(plain$missing_by_level))
  expect_equal(sum(subset(plain$missing_by_level, Facet == "Judge")$MissingScores), 4)
  plain$missing_by_level <- NULL
  expect_null(summary(plain)$missing_by_level)
})

test_that("concentration uses the declared scale and separates rows from weights", {
  d <- data.frame(Student = 1:8, Judge = rep(c("a","b"), 4),
                  Score = c(NA,1,2,3,4,5,4,5), w = c(1,0,1,1,1,2,1,3))
  x <- describe_mfrm_data(d, "Student", "Judge", "Score", weight = "w",
                          rating_min = 1, rating_max = 5)
  z <- x$score_concentration
  expect_identical(z, summary(x, top_n = 1)$score_concentration)
  expect_equal(z$Band, c("Minimum", "Maximum", "BottomTwo", "TopTwo"))
  expect_equal(z$From, c(1, 5, 1, 4))
  expect_equal(z$To, c(1, 5, 2, 5))
  expect_equal(z$RawN, c(0, 2, 1, 4))
  expect_equal(z$RawPercent, 100 * z$RawN / 6)
  expect_equal(z$WeightedN, c(0, 5, 1, 7))
  expect_equal(z$Percent, 100 * z$WeightedN / 9)
  d$Score <- as.integer(d$Score > 3)
  expect_equal(describe_mfrm_data(d, "Student", "Judge", "Score")$score_concentration$Band,
               c("Minimum", "Maximum"))
})

test_that("missing scores are compared to other raters of the same work only", {
  skip_on_cran()
  plan <- expand.grid(Judge = c("A","B","C"), Item = 1:2, Student = 1:2,
                      stringsAsFactors = FALSE)
  d <- transform(plan, Points = c(1,3,99, 5,5,5, 99,99,99, 2,3,4), W = 1)
  d$W[4] <- 0
  d <- rbind(d[-6,], transform(d[1,], Points = 3), transform(d[1,], Judge = "D", Points = 5))
  run <- function(x, roster) describe_mfrm_data(x, "Student", c("Judge", "Item"), "Points",
      rating_min = 1, rating_max = 5, weight = "W", missing_codes = 99,
      repeated_ratings = "independent", include_agreement = FALSE,
      rater_facet = "Judge", expected_design = roster)
  obj <- run(d, plan)
  z <- obj$missing_by_other_score
  expect_identical(z, summary(obj)$missing_by_other_score)
  expect_equal(sum(z$Cells), 12)
  expect_equal(sum(z$ObservedCells), 6)
  expect_equal(sum(z$MissingScoreCells), 4)
  expect_equal(sum(z$OtherExcludedCells), 1)
  expect_equal(sum(z$AbsentCells), 1)
  expect_equal(z$UnavailableRate, 1 - z$ObservedCells / z$Cells)
  # A has scores 1 and 3, B has 3. D is off the roster.
  expect_equal(z$MissingScoreCells[z$OtherRaters == 2 & z$OtherMean == 2.5], 1)
  expect_equal(sum(z$Cells[is.na(z$OtherMean)]), 4)
  expect_equal(z$MissingScoreCells[is.na(z$OtherMean)], 3)
  expect_equal(z$AbsentCells[z$OtherRaters == 1 & z$OtherMean == 5], 1)
  expect_equal(run(d[nrow(d):1, ], plan)$missing_by_other_score, z)
  raw <- run(d, NULL)$missing_by_other_score
  expect_equal(sum(raw$AbsentCells), 0)
  expect_equal(sum(raw$Cells), 12)
  # An entirely disjoint roster has no reference scores.
  absent <- run(d, transform(plan, Student = Student + 50))$missing_by_other_score
  expect_equal(absent$AbsentCells, 12)
  expect_true(is.na(absent$OtherMean))
})

test_that("DFF separates insufficient overlap from withheld tests across methods", {
  d <- load_mfrmr_data("example_bias")
  hit <- d$Rater == "R01" & d$Group == "B"
  ids <- unique(d$Person[hit])
  d <- d[!hit | d$Person %in% ids[1:2], ]
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML",
                rating_min = 1, rating_max = 4)
  for (method in c("mml_lrt", "cml_lrt", "raju_welch", "mh", "logistic")) {
    z <- analyze_dff(f, "Rater", "Group", data = d, focal = "B", method = method)
    e <- z$eligibility
    expect_identical(e$Level[e$Eligible], as.character(z$table$Level))
    expect_equal(e$ObsFocal[!e$Eligible], 8)
    expect_equal(e$PersonsFocal[!e$Eligible], 2)
    counts <- summary(z)$support
    expect_identical(counts, z$support)
    r1 <- counts[counts$Level == "R01" & counts$Group == "B", ]
    expect_equal(c(r1$Persons, r1$SharedPersons, r1$Ratings), c(2, 2, 8))
    expect_identical(r1$CountStatus, "below_min_obs")
    expect_equal(rowSums(counts[paste0("Score_", 1:4)]), counts$Ratings)
    expect_equal(e$Reason[!e$Eligible], "below_min_obs")
    expect_equal(summary(z)$overview$ElementsExcluded, 1)
    expect_equal(z$table$pAdj, p.adjust(z$table$pValue, "holm"))
  }
  expect_output(print(z), "below_min_obs")
  expect_output(print(summary(z)), "below_min_obs")
  expect_output(print(z, type = "support"), "SharedPersons")
  expect_output(print(summary(z), type = "support"), "Score_4")
  z$support <- NULL
  expect_null(summary(z)$support)
  expect_error(plot(z, type = "support"), "No DFF support")
  expect_error(print(z, type = "support"), "No DFF support")
  z$eligibility <- NULL
  expect_true(is.na(summary(z)$overview$ElementsExcluded))
  expect_silent(invisible(capture.output(print(summary(z)))))
  z <- analyze_dff(f, "Rater", "Group", data = d, method = "mh", min_obs = 8L)
  expect_true(all(z$eligibility$Eligible))
  err <- tryCatch(analyze_dff(f, "Rater", "Group", data = d, min_obs = 10000),
                  mfrm_dff_no_eligible = identity)
  expect_false(any(err$eligibility$Eligible))
  expect_true(all(err$support$CountStatus == "below_min_obs"))
})

test_that("DFF accounts for absent groups and levels outside the selected pair", {
  d <- load_mfrmr_data("example_bias")
  d$Group <- c(R01 = "A", R02 = "B", R03 = "C", R04 = NA_character_)[as.character(d$Rater)]
  d$Group[d$Rater == "R04"] <- rep(c("A", "B"), length.out = sum(d$Rater == "R04"))
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score")
  expect_warning(z <- analyze_dff(f, "Rater", "Group", data = d, focal = "B", method = "mh"),
                 "other groups \\(C\\)")
  expect_identical(z$eligibility$Reason,
                   c("no_focal_ratings", "no_reference_ratings", "no_selected_ratings", ""))
  expect_equal(z$eligibility$PersonsFocal[1:3], c(0, 24, 0))
  expect_equal(z$eligibility$PersonsRef[4], z$eligibility$PersonsFocal[4])
  counts <- z$support
  expect_identical(counts$Group, rep(c("A", "B"), 4L))
  expect_equal(sum(counts$Ratings), sum(d$Group %in% c("A", "B")))
  expect_true(all(counts$CountStatus[counts$Level == "R03"] == "no_ratings"))
  blank <- plot(z, type = "support", level = "R03")
  expect_true(all(blank$data$Count[!is.na(blank$data$Frequency)] == 0))
  expect_silent(invisible(ggplot2::ggplot_build(blank)))
})

test_that("DFF names the chosen pair and makes implicit exclusions visible", {
  d <- load_mfrmr_data("example_operational")
  d$Cohort <- factor(rep(c("C", "B", "A"), 16)[as.integer(factor(d$Person))],
                     levels = c("C", "B", "A"))
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score")
  run <- function(...) analyze_dff(f, "Rater", "Cohort", method = "raju_welch", ...)
  expect_warning(automatic <- run(focal = "B"), "Excluded 94 ratings from 16 persons")
  expect_equal(c(automatic$reference, automatic$focal), c("A", "B"))
  expect_no_warning(mg <- run())
  expect_identical(mg$design, "multigroup")
  expect_identical(mg$groups, c("A", "B", "C"))
  expect_identical(unique(mg$row_usage$Usage), "included")
  expect_error(run(focal = c("B", "C")), "one group label")
  expect_error(run(reference = NA), "one group label")
  expect_error(run(reference = "B", focal = "B"), "different")
  expect_error(run(reference = "D"), "not found")
  expect_no_warning(pair <- run(reference = "B", focal = "C"))
  expect_identical(unique(pair$row_usage$Group[pair$row_usage$Usage == "other_group"]), "A")
  w <- mfrm_analysis(d, "Person", c("Rater", "Criterion"), "Score", dff_group = "Cohort",
                     dff_method = "raju_welch", dff_reference = "B", dff_focal = "C")
  expect_output(print(w), "B vs C.*Minimum 10 ratings per group")
  expect_output(print(pair), "Minimum 10 ratings per group")
  expect_equal(as.data.frame(summary(w)$dff), pair$table)
})

test_that("DFF plots and summaries identify the actual adjustment", {
  skip_on_cran()
  saved <- readRDS(system.file("examples", "bias-jml.rds", package = "mfrmr"))
  run <- function(adj) analyze_dff(saved$fit, "Criterion", "Group", load_mfrmr_data(saved$dataset),
                                   method = "raju_welch", p_adjust = adj)
  raw <- run("none")
  p <- plot(raw)
  expect_equal(sum(p$data$Status == "Flagged DFF (p < .05)"), 2L)
  for (a in c("colour", "shape", "linetype"))
    expect_identical(p$scales$get_scales(a)$breaks, levels(p$data$Status)[1:2])
  expect_output(print(summary(raw)), "Flagged DFF (p < .05)", fixed = TRUE)
  expect_null(p$labels$title)
  expect_null(p$labels$subtitle)
  expect_identical(ggplot2::ggplot_build(p)$data[[3]]$colour,
                   ggplot2::ggplot_build(plot(raw, palette = "viridis"))$data[[3]]$colour)
  holm_status <- levels(plot(run("holm"))$data$Status)[2]
  expect_match(holm_status, "Holm p")
  bh_status <- levels(plot(run("BH"))$data$Status)[2]
  expect_match(bh_status, "BH p")
})

test_that("support counts persons once within group and preserves the fitted score scale", {
  skip_on_cran()
  d <- load_mfrmr_data("example_bias")
  d$Score <- d$Score - 1L
  # Keep one person at only one rater, and retain a declared empty score cell.
  id <- d$Person[1L]
  d <- d[d$Person != id | d$Rater == "R01", ]
  d$Score[d$Rater == "R02" & d$Score == 3L] <- 2L
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", rating_min = 0, rating_max = 3)
  z <- analyze_dff(f, "Rater", "Group", d, method = "raju_welch", focal = "A")
  s <- summary(z)$support
  expect_identical(s$Group, rep(c("B", "A"), 4L))
  for (i in seq_len(nrow(s))) {
    g <- d[d$Group == s$Group[i], ]
    here <- g$Rater == s$Level[i]
    ids <- unique(g$Person[here])
    expect_equal(s$GroupPersons[i], length(unique(g$Person)))
    expect_equal(s$Persons[i], length(ids))
    expect_equal(s$SharedPersons[i], sum(ids %in% g$Person[!here]))
    expect_equal(as.integer(s[i, paste0("Score_", 0:3)]),
                 tabulate(g$Score[here] + 1L, nbins = 4L))
  }
  expect_equal(sum(s$Persons - s$SharedPersons), 1)
  expect_equal(s$Score_3[s$Level == "R02"], c(0, 0))
  expect_equal(plot(z, 2L, "viridis", 10)$data,
               plot(z, type = "contrast", top_n = 2L, palette = "viridis", base_size = 10)$data)
  p <- plot(z, type = "support", level = c("R02", "R01"), top_n = 1L)
  expect_identical(unique(p$data$Level), "R02")
  expect_match(paste(attr(p, "mfrm_notes"), collapse = " "), "first 1 of 2")
  expect_equal(ggplot2::ggplot_build(p)$data[[1]]$fill,
               ggplot2::ggplot_build(plot(z, type = "support", level = "R02",
                                           palette = "viridis"))$data[[1]]$fill)
  expect_error(plot(z, type = "support", level = "absent"), "level")
  expect_error(plot(z, type = "support", top_n = 0), "top_n")
  expect_equal(nrow(plot(z, level = "R01")$data), 1L)
})

test_that("DFF workflows expose the same primary tests as a matched direct analysis", {
  d <- load_mfrmr_data("example_bias")
  select <- d$Rater == "R01" & d$Group == "B"
  d <- d[!select | d$Person %in% unique(d$Person[select])[1:2], ]
  facets <- c("Rater", "Criterion")
  fit <- fit_mfrm(d, "Person", facets, "Score", method = "MML", rating_min = 1, rating_max = 4)
  wf <- mfrm_workflow(d, "Person", facets, "Score", fit = fit)
  run <- function(...) step_mfrm_diagnose(wf, dff_group = "Group", ...)
  # Exercise split refits and matched strata here. Direct eligibility and
  # repeated-rating guards still cover all five methods in both suites.
  methods <- if (mfrmr_full_regression()) {
    c("mml_lrt", "cml_lrt", "raju_welch", "mh", "logistic")
  } else c("mml_lrt", "mh")
  reversed <- d[rev(seq_len(nrow(d))), ]
  for (m in methods) {
    direct <- analyze_dff(fit, "Rater", "Group", reversed, method = m)
    expected <- summary(direct)
    via <- summary(run(dff_method = m, dff_min_obs = 10L))
    expect_equal(as.data.frame(via$dff), direct$table)
    expect_identical(via$dff_eligibility, direct$eligibility)
    expect_identical(via$dff_support, expected$support)
    expect_identical(via$dff_overview, expected$overview)
    expect_identical(via$dff_screening, expected$screening)
    expect_identical(via$dff_mh_persons, expected$mh_persons)
    if (m == "mh") {
      expect_equal(via$dff_mh_persons$Persons[1:2], c(12, 2))
      expect_true(all(is.na(via$dff_mh_persons$MatchedPersons[1:2])))
      expect_true(all(is.na(via$dff_mh_persons$UsablePersons[1:2])))
    } else expect_null(via$dff_mh_persons)
    expect_equal(via$dff_screening$Status[1L], "excluded")
    expect_equal(via$dff_overview$AdjustmentN, sum(is.finite(direct$table$pValue)))
    expect_identical(via$dff_screening$InAdjustment, c(FALSE, is.finite(direct$table$pValue)))
  }
  if (mfrmr_full_regression()) {
    expect_equal(summary(run())$dff_overview$MinObs, 10)
    normal <- run(dff_min_obs = 2L)
    overview <- summary(normal)$dff_overview
    expect_equal(overview$MinObs, 2)
    expect_equal(overview$ElementsTested, 4)
    mh <- run(dff_method = "mh", dff_min_obs = 2L)
    file <- tempfile(fileext = ".rds")
    on.exit(unlink(file), add = TRUE)
    saveRDS(mh, file)
    mh <- readRDS(file)
    s <- summary(mh)
    off <- withVisible(plot(mh, type = "dff_support", per_page = 3, draw = FALSE))
    expect_false(off$visible)
    expect_s3_class(off$value, "mfrm_plot_pages")
    expect_length(off$value, 2L)
    expect_equal(unique(off$value[[2]]$data$Level), "R04")
    expect_identical(off$value[[2]]$data, plot(mh, type = "dff_support", draw = FALSE,
                                              per_page = 3, page = 2)$data)
    p <- plot(mh, type = "dff_support", draw = FALSE, level = "R01")
    expect_equal(p$data$Count[p$data$Metric == "Ratings"], c(48, 8))
    expect_equal(s$dff_overview$ContrastUnit, "score points")
    expect_equal(s$dff_overview$ElementsUnavailable, 1)
    expect_equal(s$dff_overview$AdjustmentN, 3)
    expect_equal(s$dff_screening$SharedStrata[1L], 0)
    expect_equal(s$dff_mh_persons$MatchedPersons[1:2], c(0, 0))
    expect_equal(s$dff_mh_persons$UsablePersons[1:2], c(0, 0))
    expect_equal(s$dff_screening$Reason[1L], "no_common_strata")
    expect_equal(s$dff_screening$Status, c("unavailable", rep("not_flagged", 3)))
    expect_equal(s$dff$pAdj[-1L], p.adjust(s$dff$pValue[-1L], "holm"))
    for (fmt in c("markdown", "html")) {
      report <- render_mfrm_report(mh, fmt, include_rater_cards = FALSE)
      for (label in c("DFF primary tests", "AdjustmentN", "PersonsFocal", "score points",
                      "MH persons by group", "MatchedPersons", "UsablePersons",
                      "InAdjustment", "no_common_strata"))
        expect_match(report, label, fixed = TRUE)
    }

    alt <- summary(run(dff_method = "mh", dff_focal = "A", dff_p_adjust = "none", dff_min_obs = 2L))
    expect_equal(alt$dff_overview$Focal, "A")
    expect_equal(alt$dff_overview$AdjustmentN, 0)
    expect_false(any(alt$dff_screening$InAdjustment))
    expect_equal(alt$dff$pAdj, alt$dff$pValue)
    expect_equal(alt$dff$Contrast, -s$dff$Contrast)
    expect_error(run(dff_min_obs = 0), "min_obs")
    expect_error(run(dff_p_adjust = "invalid"), "arg")
    expect_warning(none <- run(dff_method = "mh", dff_min_obs = 10000), "No elements")
    p <- summary(none)$dff_mh_persons
    expect_equal(p$Persons, s$dff_support$Persons)
    expect_true(all(is.na(p$MatchedPersons) & is.na(p$UsablePersons)))
    expect_warning(empty <- run(dff_min_obs = 10000), "No elements")
    es <- summary(empty)
    expect_null(es$dff)
    expect_true(all(es$dff_support$CountStatus == "below_min_obs"))
    expect_s3_class(plot(empty, type = "dff_support", draw = FALSE), "ggplot")
    expect_length(plot(empty, type = "dff_support", per_page = 2, draw = FALSE), 2L)
    normal$diagnostics$dff_support <- NULL
    expect_error(plot(normal, type = "dff_support", draw = FALSE), "No DFF support")
    expect_equal(es$dff_overview$ElementsExcluded, 4)
    expect_equal(es$dff_overview$ElementsTested, 0)
    expect_true(is.na(es$dff_overview$Flagged))
    expect_true(all(es$dff_screening$Status == "excluded"))
    empty_report <- render_mfrm_report(empty, "markdown", include_rater_cards = FALSE)
    expect_match(empty_report, "below_min_obs")

    normal$diagnostics[c("dff_settings", "dff_eligibility", "split_dff_audited")] <- NULL
    old <- summary(normal)
    expect_true(is.na(old$dff_overview$ElementsExcluded))
    expect_true(is.na(old$dff_overview$MinObs))
    expect_true(is.na(old$dff_overview$AdjustmentN))
    expect_equal(old$dff_overview$ElementsTested, 0)
    expect_true(all(old$dff_screening$Status == "unavailable"))
    expect_true(all(old$dff_screening$Reason == "saved_split_refits_need_review"))
    expect_true(all(is.na(old$dff_screening$InAdjustment)))
    old_report <- render_mfrm_report(normal, "markdown", include_rater_cards = FALSE)
    expect_match(old_report, "saved_split_refits_need_review", fixed = TRUE)
  }

})

test_that("MH matches the full rating plan and is invariant to score origin", {
  set.seed(44601L, "Mersenne-Twister", "Inversion", "Rejection")
  id <- rep(1:192, each = 4)
  r <- rep(1:4, 192)
  eta <- rnorm(192)[id] - c(-.45, -.15, .15, .45)[r]
  p <- cbind(1, exp(eta + 1), exp(2 * eta + 1), exp(3 * eta))
  u <- runif(length(id)) * rowSums(p)
  d <- data.frame(Person = id, Rater = paste0("R", r), Group = ifelse(id > 96, "B", "A"),
                  Score = (u > 1) + (u > 1 + p[, 2]) + (u > 1 + p[, 2] + p[, 3]))
  run <- function(data, shift = 0L) {
    data$Score <- data$Score + shift
    f <- fit_mfrm(data, "Person", "Rater", "Score", rating_min = shift, rating_max = 3 + shift)
    analyze_dff(f, "Rater", "Group", method = "mh")
  }
  full <- run(d)
  expect_lt(abs(full$table$pAdj[1] - .17128), 1e-5)
  expect_identical(full$table, run(d, 1L)$table)
  for (keep in list(id > 96 | r != 1L + (id - 1L) %% 4L,
                    ifelse(id > 96, r != 3L, r != 4L))) {
    x <- run(d[keep, ])
    expect_identical(x$table, run(d[keep, ], 1L)$table)
    expect_true(all(is.na(x$table$pValue) & is.na(x$table$Contrast)))
    expect_true(all(x$table$InferenceReason == "no_common_rating_plan"))
    expect_equal(summary(x)$mh_persons$MatchedPersons,
                 ifelse(rep(x$eligibility$Eligible, each = 2L), 0L, NA_integer_))
    expect_equal(summary(x)$overview$AdjustmentN, 0)
  }
  # Each design occurs in both groups. Remove a different rating for
  # even and odd IDs and keep some complete panels as a third design.
  mixed <- d[r != 3L + id %% 2L | id %% 3L == 0L, ]
  z <- run(mixed)
  expect_identical(z$table, run(mixed, 1L)$table)
  expect_equal(z$table$Statistic, run(mixed[rev(seq_len(nrow(mixed))), ])$table$Statistic)
  sc <- summary(z)$screening
  expect_equal(sc$SharedPlans, c(3, 3, 2, 2))
  expect_true(all(sc$UsableRef + sc$UsableFocal <= z$table$ObsRef + z$table$ObsFocal))
  # Independent conditional expectation and variance for R1.
  target <- subset(mixed, Rater == "R1")
  key <- paste(ifelse(target$Person %% 3L == 0, "full", target$Person %% 2L),
               rowsum(mixed$Score, mixed$Person)[as.character(target$Person), 1])
  terms <- vapply(split(target, key), function(a) {
    n <- nrow(a)
    b <- a$Group == "B"
    if (!any(b) || all(b)) return(c(0, 0))
    c(sum(a$Score[b]) - sum(b) * mean(a$Score), sum(b) * sum(!b) * var(a$Score) / n)
  }, numeric(2))
  expect_equal(z$table$Statistic[1], sum(terms[1, ])^2 / sum(terms[2, ]))
  old <- z
  old$mh_matching <- NULL
  expect_true(all(is.na(summary(old)$table$pValue)))
  expect_error(plot(old), "Rerun analyze_dff")
  saved <- summary(z)
  saved$mh_matching <- NULL
  expect_output(print(saved), "saved_mh_needs_refit")
})

test_that("MH identifies two views of the same comparison from the shared plan", {
  # All four raters see 48 persons in each group. Only 13 and 24 are
  # assigned in both groups, so a fixed sum determines the other rating.
  pair <- rep(c("12", "34", "13", "24", "13", "24", "14", "23"),
              c(36, 36, 12, 12, 12, 12, 36, 36))
  id <- rep(seq_along(pair), each = 2)
  r <- as.integer(unlist(strsplit(pair, "")))
  set.seed(447200049, "Mersenne-Twister", "Inversion", "Rejection")
  theta <- rnorm(384)
  i <- id + 96L * (id > 96L)
  eta <- theta[i] - c(-.45, -.15, .15, .45)[r] - (id > 96L & r == 1L)
  u <- matrix(runif(384 * 4), ncol = 4L)[cbind(i, r)] *
    (1 + exp(eta + 1) + exp(2 * eta + 1) + exp(3 * eta))
  d <- data.frame(Person = id, Rater = paste0("R", r), Group = ifelse(id > 96L, "B", "A"),
                  Score = (u > 1) + (u > 1 + exp(eta + 1)) + (u > 1 + exp(eta + 1) + exp(2 * eta + 1)))
  f <- fit_mfrm(d, "Person", "Rater", "Score", rating_min = 0, rating_max = 3)
  a <- analyze_dff(f, "Rater", "Group", method = "mh")
  s <- summary(a)
  expect_identical(s$screening$MirrorLevel, c("R3", "R4", "R1", "R2"))
  expect_equal(s$overview$MirrorPairs, 2L)
  expect_equal(s$overview$AdjustmentN, 4L)
  expect_equal(a$table$Contrast[1:2], -a$table$Contrast[3:4])
  expect_equal(a$table$pAdj[c(1, 3)], rep(.04224927, 2), tolerance = 1e-6)
  expect_identical(a$table$Flagged, c(TRUE, FALSE, TRUE, FALSE))
  expect_output(print(a), "pair alone cannot identify")
  expect_match(format_mfrm_table(a), "pair alone cannot identify")
  w <- step_mfrm_diagnose(mfrm_workflow(d, "Person", "Rater", "Score", fit = f),
                           dff_group = "Group", dff_method = "mh", dff_min_obs = 10)
  expect_identical(summary(w)$dff_screening, s$screening)
  report <- render_mfrm_report(w, "markdown", include_rater_cards = FALSE)
  expect_match(report, "pair alone cannot identify")
  a$strata_counts$MirrorLevel <- NULL
  expect_null(summary(a)$overview$MirrorPairs)
  expect_identical(summary(a)$table, s$table)
  expect_output(print(a), "including the target")
})

test_that("MH does not infer a mirror from numeric coincidences or mixed memberships", {
  tb <- data.frame(Level = c("A", "B", "C", "D"), OnlyPlan = c(1L, 1L, 2L, NA_integer_))
  identify <- function(person, group) mfrmr:::.mfrm_mh_mirrors(
    tb, c(rep(1L, length(person)-2L), 2L, 2L), person, group)
  expect_true(all(is.na(identify(c(1,1,2,2,3,3), c("A","B","B","B","A","A")))))
  expect_true(all(is.na(identify(c(rep(1:2, each = 3L), 3, 3), rep("A", 8L)))))
  expect_identical(identify(c(1,2,2,1,3,3), c("A","B","B","A","A","A")),
                   c("B","A", NA_character_, NA_character_))
})

test_that("MH matches exact totals at and above 25 distinct scores", {
  for (n in 25:26) {
    id <- rep(seq_len(n), each = 10)
    fixture <- list(person0 = id - 1L, facet_mat0 = matrix(rep(0:9, n), ncol = 1L),
                    score0 = (id - 1L) %/% 10L + (rep(0:9, n) < (id - 1L) %% 10L))
    s <- mfrmr:::.mfrm_mh_strata(fixture, seq_along(id))
    expect_equal(length(unique(s$plan)), 1L)
    expect_equal(length(unique(s$stratum)), n)
    # Repeated contexts are counted and a swap of criterion by rater
    # changes the assignment even with identical marginal counts.
    fixture$facet_mat0 <- cbind(rep(rep(0:1, each = 5), n), rep(0:4, 2 * n))
    fixture$facet_mat0[c(6, 7), 2] <- c(0, 0)
    fixture$facet_mat0[c(11, 17), 2] <- c(1, 0)
    s <- mfrmr:::.mfrm_mh_strata(fixture, seq_along(id))
    expect_equal(length(unique(s$plan)), 3L)
  }
})

test_that("MH distinguishes common strata with constant ratings from absent strata", {
  d <- load_mfrmr_data("example_bias")
  d$Score[d$Rater == "R01"] <- 2
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML",
                rating_min = 1, rating_max = 4)
  z <- analyze_dff(f, "Rater", "Group", d, method = "mh")
  mh_summary <- summary(z)
  s <- mh_summary$screening
  expect_gt(s$SharedStrata[1L], 0L)
  expect_true(all(mh_summary$mh_persons$MatchedPersons[1:2] > 0))
  expect_equal(mh_summary$mh_persons$UsablePersons[1:2], c(0, 0))
  expect_equal(s$UsableStrata[1L], 0L)
  expect_equal(s$Reason[1L], "no_within_stratum_variation")
  expect_false(s$InAdjustment[1L])
  axis_label <- plot(z)$labels$x
  expect_match(axis_label, "A - B", fixed = TRUE)
  expect_match(format_mfrm_table(z), "holm (n = 3)", fixed = TRUE)
  w <- step_mfrm_diagnose(mfrm_workflow(d, "Person", c("Rater", "Criterion"),
                                        "Score", fit = f),
                          dff_group = "Group", dff_method = "mh")
  w$diagnostics$dff_settings$mh_matching <- NULL
  legacy <- summary(w)
  expect_true(all(is.na(legacy$dff$Contrast)))
  expect_true(all(grepl("saved_mh_needs_refit", legacy$dff_screening$Reason)))
  expect_equal(legacy$dff_overview$AdjustmentN, 0)
})

test_that("MH counts distinct persons with unequal criterion counts and missing cells", {
  skip_on_cran()
  set.seed(450161)
  a <- expand.grid(Criterion = paste0("C", 1:4), Rater = paste0("R", 1:3),
                   Person = 1:48, stringsAsFactors = FALSE)
  a <- a[a$Person > 24 | a$Criterion %in% c("C1", "C2"), ]
  a$Score <- rbinom(nrow(a), 3, plogis(rnorm(48)[a$Person]))
  a$Score[a$Rater == "R1" & a$Criterion == "C1"] <- 1L
  a$Score[a$Rater == "R1" & a$Criterion == "C2"] <- 2L
  b <- transform(a, Person = Person + 48L, Group = "B")
  # Every full plan and score total is paired across groups except ID 49.
  b$Score[1] <- NA_integer_
  d <- rbind(transform(a, Group = "A"), b)
  d$Mixed <- ifelse(d$Rater == "R1" & d$Criterion == "C1", "B", d$Group)
  run <- function(d, group = "Group", repeated = "screen") {
    expect_warning(fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                                   method = "MML", rating_min = 0, rating_max = 3),
                   "Omitted 1 rating row")
    expect_true(fit$readiness$ready)
    analyze_dff(fit, "Rater", group, method = "mh", reference = "A", focal = "B",
                repeated = repeated)
  }
  x <- run(d)
  s <- summary(x)
  p <- s$mh_persons
  expect_identical(p$Level, s$support$Level)
  expect_identical(p$Group, s$support$Group)
  expect_equal(p$Persons, rep(48, 6))
  expect_equal(p$MatchedPersons[2], 47)
  expect_equal(p$UsablePersons[1:2], p$MatchedPersons[1:2])
  expect_equal(s$screening$UsableFocal[1], 142)
  expect_identical(summary(run(d[rev(seq_len(nrow(d))), ]))$mh_persons, p)
  mixed <- summary(run(d, "Mixed", "withhold"))
  expect_equal(mixed$mh_persons$Persons[1:2], c(48, 96))
  expect_equal(mixed$mh_persons$UsablePersons[1:2], c(48, 95))
  expect_true(all(is.na(mixed$table$pValue)))
  expect_output(print(s), "MH persons by group")
  x$mh_persons <- NULL
  expect_null(summary(x)$mh_persons)
  expect_identical(summary(x)$table, s$table)
})

test_that("support pages preserve two-group rows and the full colour scale", {
  skip_on_cran()
  saved <- readRDS(system.file("examples", "bias-jml.rds", package = "mfrmr"))
  z <- analyze_dff(saved$fit, "Rater", "Group", load_mfrmr_data(saved$dataset), method = "raju_welch")
  # Expand just the display fixture, keeping a different count range on each page.
  pair <- z$support[1:2, ]
  ids <- sprintf("L%02d", 1:60)
  z$support <- do.call(rbind, lapply(seq_along(ids), function(i)
    transform(pair, Level = ids[i], Score_1 = i, Ratings = Ratings - Score_1 + i)))
  view <- function(...) plot(z, type = "support", ...)
  expect_null(view()$labels$subtitle)
  expect_match(view()$labels$caption, "25 of 60")
  for (n in c(1, 10, 11, 25, 26, 60)) {
    out <- view(level = ids[seq_len(n)], per_page = 10L)
    if (n <= 10L) {
      expect_s3_class(out, "ggplot")
      out <- list(out)
    }
    expect_length(out, ceiling(n / 10))
    first <- lapply(out, function(p) p$data$Level[p$data$Metric == "Ratings"])
    expect_identical(unlist(first), rep(ids[seq_len(n)], each = 2L))
  }
  cut <- view(top_n = 25, per_page = 10)
  expect_length(cut, 3)
  expect_match(cut[[3]]$labels$caption, "21-25 of 25 selected \\(60 total")
  expect_match(view(per_page = 10, page = 2, show_notes = TRUE)$labels$caption, "Page 2 of 6")
  target <- view(level = rev(ids), per_page = 10, page = 6)
  expect_identical(unique(target$data$Level), rev(ids[1:10]))
  pages <- view(per_page = 10, ask = FALSE)
  expect_identical(sort(target$data$Ink), sort(pages[[1]]$data$Ink))
  fill <- function(p) ggplot2::ggplot_build(p)$data[[1L]]$fill
  expect_identical(fill(pages[[6]]), fill(view(per_page = 10, page = 6)))
  expect_identical(fill(pages[[1]]), fill(view(top_n = 60))[view(top_n = 60)$data$Level %in% ids[1:10]])
  expect_error(view(page = 1), "per_page")
  expect_error(view(per_page = 0), "per_page")
  expect_error(view(per_page = 2.5), "per_page")
  expect_error(view(per_page = 10, page = 7), "page")
  expect_error(view(per_page = 10, page = 0), "page")
  expect_error(view(per_page = 10, ask = NA), "ask")
})

test_that("paging preserves ranked contrasts, unavailable rows and the device setting", {
  skip_on_cran()
  saved <- readRDS(system.file("examples", "bias-jml.rds", package = "mfrmr"))
  z <- analyze_dff(saved$fit, "Rater", "Group", load_mfrmr_data(saved$dataset), method = "raju_welch")
  z$table$Contrast <- c(-1, 1, NA, 2)
  z$table$Flagged[3] <- NA
  z$table$InferenceReason <- c("", "", "held", "")
  single <- plot(z)
  expect_true(any(grepl("[no estimate]", single$data$Elem, fixed = TRUE)))
  expect_true("Unavailable" %in% single$scales$get_scales("colour")$breaks)
  a <- plot(z, per_page = 2, ask = FALSE)
  expect_equal(a[[1]]$data$Level, z$table$Level[c(4, 1)])
  expect_equal(a[[2]]$data$Level, z$table$Level[c(2, 3)])
  expect_equal(a[[2]]$data$pAdj, z$table$pAdj[c(2, 3)])
  expect_true("held" %in% attr(a[[2]], "mfrm_notes"))
  axis <- function(p) ggplot2::ggplot_build(p)$layout$panel_params[[1L]]$x.range
  expect_equal(axis(a[[1]]), axis(a[[2]]))
  expect_equal(a[[2]]$data, plot(z, per_page = 2, page = 2)$data)
  grDevices::pdf(NULL)
  on.exit(grDevices::dev.off(), add = TRUE)
  grDevices::devAskNewPage(TRUE)
  expect_silent(invisible(print(a)))
  expect_true(grDevices::devAskNewPage())
  a[[2]] <- a[[1]] + ggplot2::geom_point(ggplot2::aes(x = .data$absent))
  expect_error(print(a))
  expect_true(grDevices::devAskNewPage())
})

test_that("DFF distinguishes repeated ratings, guarded results and single observations", {
  d <- load_mfrmr_data("example_bias")
  facets <- c("Rater", "Criterion")
  fit <- fit_mfrm(d, "Person", facets, "Score", method = "MML")
  raw <- analyze_dff(fit, "Rater", "Group", data = d)
  expect_true(all(summary(raw)$screening$RepeatedWithinPerson))
  expect_output(print(raw), "local dependence")
  expect_true(any(is.finite(raw$table$pValue)))
  for (m in c("mml_lrt", "cml_lrt", "raju_welch", "mh", "logistic")) {
    guarded <- analyze_dff(fit, "Rater", "Group", data = d, method = m, repeated = "withhold")
    tab <- guarded$table
    expect_true(all(is.na(tab$pValue) & is.na(tab$pAdj) & is.na(tab$Flagged)))
    expect_true(all(is.na(tab$SE)) && all(is.na(tab$NonUniformP)))
    expect_true(all(grepl("repeated_person_level", tab$InferenceReason)))
    review <- summary(guarded)
    expect_equal(review$overview$AdjustmentN, 0)
    expect_true(all(review$screening$Status == "unavailable"))
    if (m == "mml_lrt") expect_equal(tab$Contrast, raw$table$Contrast)
  }
  wf <- mfrm_workflow(d, "Person", facets, "Score", fit = fit)
  wf <- step_mfrm_diagnose(wf, dff_group = "Group", dff_repeated = "withhold")
  workflow_summary <- summary(wf)
  expect_true(all(is.na(workflow_summary$dff$pAdj)))
  expect_equal(workflow_summary$dff_overview$RepeatedLevels, 4L)
  html <- render_mfrm_report(wf, format = "html")
  expect_match(html, "local dependence")
  once <- d[d$Criterion == d$Criterion[1], ]
  f <- fit_mfrm(once, "Person", "Rater", "Score", method = "MML")
  single <- analyze_dff(f, "Rater", "Group", data = once, repeated = "withhold")
  expect_false(any(summary(single)$screening$RepeatedWithinPerson))
  expect_equal(single$table, analyze_dff(f, "Rater", "Group", data = once)$table)
})

test_that("separated logistic DFF is withheld even without repeated ratings", {
  d <- subset(load_mfrmr_data("example_core"), Criterion == "Content")
  hit <- d$Rater == "R01"
  for (focal in c("A", "B")) {
    d$Score[hit] <- ifelse(d$Group[hit] == "A", 1, 4)
    f <- suppressWarnings(fit_mfrm(d, "Person", "Rater", "Score", method = "MML", population_sd = 1))
    x <- analyze_dff(f, "Rater", "Group", data = d, method = "logistic",
                     focal = focal, repeated = "withhold")
    z <- x$table[x$table$Level == "R01", ]
    expect_false(any(x$eligibility$RepeatedWithinPerson))
    expect_identical(z$InferenceStatus, "review_required")
    expect_match(z$InferenceReason, "logistic_separation")
    expect_true(all(is.na(z[c("Contrast","SE","Statistic","pValue","pAdj","Flagged","NonUniformP")])))
    screening <- summary(x)$screening
    expect_identical(screening$Status[1], "unavailable")
    expect_false(screening$InAdjustment[1])
    caption <- plot(x, show_notes = TRUE)$labels$caption
    expect_match(caption, "logistic_separation")
    expect_true(any(is.finite(x$table$pValue)))
    expect_equal(x$table$pAdj, p.adjust(x$table$pValue, "holm"))
  }
})

test_that("cumulative logit checks distinguish separation, aliasing and overlap", {
  check <- mfrmr:::.mfrm_logit_boundary
  g <- rep(0:1, each = 6)
  x <- rep(c(-1, 0, 1), 4)
  X <- cbind(x, g)
  expect_identical(check(X, rep(1:3, each = 4), 2L), "logistic_separation")
  expect_identical(check(X, rep(1:2, each = 6), 1L), "logistic_separation")
  expect_identical(check(X, rep(1:2, 6), 1L), "")
  expect_identical(check(cbind(g, g), rep(1:2, 6), 1L), "logistic_rank_deficient")
  # Only the interaction model separates. The primary LRT remains defined.
  x <- rep(c(-2,-1,1,2), 2)
  g <- rep(0:1, each = 4)
  y <- 1L + as.integer((x > 0) != (g == 1))
  expect_identical(check(cbind(x,g), y, 1L), "")
  expect_identical(check(cbind(x,g,x*g), y, 1L), "logistic_separation")
})

test_that("split refit checks survive reuse of results, summaries and workflows", {
  d <- load_mfrmr_data("example_operational")
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score")
  methods <- if (mfrmr_full_regression()) c("mml_lrt", "cml_lrt") else "mml_lrt"
  for (method in methods) {
    x <- analyze_dff(f, "Rater", "Group", method = method)
    w <- step_mfrm_diagnose(mfrm_workflow(d, "Person", c("Rater", "Criterion"),
                                          "Score", fit = f),
                            dff_group = "Group", dff_method = method, dff_min_obs = 10L)
    expect_true(any(is.finite(x$table$pValue)))
    expect_identical(summary(x)$table, x$table)
    expect_equal(as.data.frame(summary(w)$dff), x$table)
    s <- summary(x)
    invisible(capture.output(printed <- print(s)))
    expect_identical(printed$table, x$table)
    # Older standalone results had base_readiness but no refit order field.
    x$quadrature_orders <- NULL
    s$split_dff_audited <- w$diagnostics$split_dff_audited <- NULL
    reason <- "saved_split_refits_need_review"
    expect_output(print(x), reason)
    expect_output(printed <- print(s), reason)
    expect_identical(printed$summary, printed$overview)
    expect_identical(printed$dif_table, printed$table)
    expect_equal(nrow(printed$flagged), 0L)
    screening <- summary(w)$dff_screening
    for (z in list(printed, summary(x))) {
      expect_identical(z$table$Contrast, x$table$Contrast)
      expect_true(all(is.na(z$table[c("pValue", "pAdj", "Flagged", "SE", "SandwichSE",
                                       "WaldZ", "Statistic")])))
      expect_equal(z$overview$ElementsTested, 0L)
      expect_equal(z$overview$AdjustmentN, 0L)
      expect_identical(z$screening, screening)
      expect_identical(z$support, x$support)
    }
    expect_match(format_mfrm_table(x), reason)
    expect_true(all(as.character(plot(x)$data$Status) == "Unavailable"))
    expect_true(all(is.na(generics::tidy(w, component = "dff")$pValue)))
    report <- render_mfrm_report(w, "markdown", include_rater_cards = FALSE)
    expect_match(report, reason)
    if (method == "mml_lrt") {
      x$quadrature_orders <- c(31L, 31L)
      expect_equal(summary(x)$overview$ElementsTested, 0L)
    }
  }
})

test_that("old logistic screens cannot revive unchecked estimates in reports", {
  d <- subset(load_mfrmr_data("example_core"), Criterion == "Content")
  f <- fit_mfrm(d, "Person", "Rater", "Score", method = "MML")
  x <- analyze_dff(f, "Rater", "Group", data = d, method = "logistic")
  w <- step_mfrm_diagnose(mfrm_workflow(d, "Person", "Rater", "Score", fit = f),
                          dff_group = "Group", dff_method = "logistic")
  expect_true(all(is.finite(summary(w)$dff$pValue)))
  expect_identical(summary(x)$table, x$table)
  old_summary <- summary(x)
  old_summary$logistic_audit <- x$logistic_audit <- NULL
  w$diagnostics$dff_settings$logistic_audit <- NULL
  reason <- "saved_logistic_needs_refit"
  s <- summary(x)
  expect_identical(s$support, x$support)
  expect_true(all(is.na(s$table$Contrast) & is.na(s$table$pAdj) & is.na(s$table$Flagged)))
  expect_equal(s$overview$AdjustmentN, 0)
  expect_equal(s$overview$ElementsTested, 0)
  expect_equal(nrow(s$flagged), 0)
  expect_true(all(s$screening$Reason == reason))
  expect_output(print(x), reason)
  expect_output(print(old_summary), reason)
  expect_match(format_mfrm_table(x), reason)
  expect_error(plot(x), "Rerun analyze_dff")
  expect_s3_class(plot(x, type = "support"), "ggplot")
  expect_true(all(is.na(summary(w)$dff$Contrast)))
  expect_true(all(is.na(generics::tidy(w, component = "dff")$pValue)))
  report <- render_mfrm_report(w, "markdown", include_rater_cards = FALSE)
  expect_match(report, reason)
  w$diagnostics$dff_settings <- NULL
  expect_true(all(summary(w)$dff_screening$Reason == reason))
  expect_true(all(is.finite(x$table$Contrast)))
})
