test_that("both batch forms retain the calibration rows and field-level reasons of each replicate", {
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
    method = method, min_obs = 2L)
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
  wf <- step_mfrm_diagnose(wf, dff_group = "Group", dff_method = "raju_welch")
  expect_equal(augment(wf), a)
  expect_equal(as.data.frame(wf$diagnostics$dff), as.data.frame(implicit$table))
  expect_identical(wf$diagnostics$dff_row_usage, implicit$row_usage)
  for (fmt in c("markdown", "html")) {
    out <- render_mfrm_report(wf, fmt, include_rater_cards = FALSE)
    for (label in c("Calibration input row events", "zero_weight", "independent_repeat",
                    "DFF rating selection", "missing_group", "CalibrationRow"))
      expect_match(out, label, fixed = TRUE)
  }
  if (requireNamespace("officer", quietly = TRUE)) {
    file <- tempfile(fileext = ".docx")
    on.exit(unlink(file), add = TRUE)
    render_mfrm_report(wf, "docx", file = file, include_rater_cards = FALSE)
    contents <- officer::docx_summary(officer::read_docx(file))$text
    expect_true(all(c("CalibrationRow", "missing_group", "zero_weight") %in% contents))
    render_mfrm_report(wf, "docx", rater = wf$diagnostics$unexpected$Rater[1L], file = file)
    expect_true("CalibrationRow" %in% officer::docx_summary(officer::read_docx(file))$text)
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
  explicit <- describe_mfrm_data(x, "Student", "Item", "Points", weight = "Weight",
                                missing_codes = 99, include_agreement = FALSE)
  expect_equal(explicit$missing_rate_summary$CodedMissing, c(1, 0, 2, 0))
})

test_that("facet gaps count assignments separately from supplied score fields", {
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
  d <- check(plan)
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
  plain <- check(NULL)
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
