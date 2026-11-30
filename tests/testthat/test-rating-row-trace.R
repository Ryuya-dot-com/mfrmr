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
