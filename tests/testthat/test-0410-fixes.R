test_that("unmarked Japanese labels read via read.csv() succeed across core functions", {
  base <- load_mfrmr_data("example_operational")
  # Pure ASCII Unicode escapes keep the test file portable across OS locales:
  # 受験者 (examinee), 評価者 (rater), 観点 (criterion), 群 (group), 課題 (task)
  jp_person <- paste0("\u53d7\u9a13\u8005", base$Person)
  jp_rater <- paste0("\u8a55\u4fa1\u8005", base$Rater)
  jp_crit <- paste0("\u89b3\u70b9", base$Criterion)
  p_levels <- unique(base$Person)
  grp_map <- ifelse(match(base$Person, p_levels) %% 2L == 0L,
                    "\u7fa4A", "\u7fa4B")
  task_map <- paste0("\u8ab2\u984c", ((seq_len(nrow(base)) - 1L) %% 2L) + 1L)
  wave_map <- ((seq_len(nrow(base)) - 1L) %% 2L) + 1L

  df_raw <- data.frame(
    Person = jp_person,
    Rater = jp_rater,
    Criterion = jp_crit,
    Group = grp_map,
    Task = task_map,
    Wave = wave_map,
    Score = base$Score,
    stringsAsFactors = FALSE
  )
  tf <- tempfile(fileext = ".csv")
  on.exit(unlink(tf), add = TRUE)
  utils::write.csv(df_raw, tf, row.names = FALSE, fileEncoding = "UTF-8")

  d <- utils::read.csv(tf, stringsAsFactors = FALSE, fileEncoding = "UTF-8")
  # Enforce unmarked encoding on every platform/locale (reproducing base read.csv() behavior).
  for (col in c("Person", "Rater", "Criterion", "Group", "Task")) {
    Encoding(d[[col]]) <- "unknown"
  }
  expect_true(all(Encoding(d$Rater) == "unknown"))

  con <- check_mfrm_connectivity(d, "Person", c("Rater", "Criterion"), "Score")
  expect_true(isTRUE(con$connected))

  desc <- describe_mfrm_data(d, "Person", c("Rater", "Criterion"), "Score")
  expect_s3_class(desc, "mfrm_data_description")

  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                  rating_min = 1, rating_max = 4)
  expect_s3_class(fit, "mfrm_fit")
  expect_true(isTRUE(fit$converged))
  expect_true(all(is.finite(fit$facets$Estimate)))
  expect_true(all(grepl("^\u8a55\u4fa1\u8005", fit$facets$Level[fit$facets$Facet == "Rater"])))

  dg <- diagnose_mfrm(fit)
  expect_s3_class(dg, "mfrm_diagnostics")

  dff <- analyze_dff(fit, facet = "Rater", group = "Group",
                     data = d, method = "raju_welch")
  expect_s3_class(dff, "mfrm_dff")

  ft <- fit_mfrm_testlet(d, "Person", testlet = "Task",
                         facets = c("Rater", "Criterion"), score = "Score",
                         rating_min = 1, rating_max = 4, quad_points = 11L)
  expect_s3_class(ft, "mfrm_testlet")

  fd <- fit_mfrm_drift(d, person = "Person", rater = "Rater", time = "Wave",
                       score = "Score", facets = "Criterion",
                       score_levels = 1:4, quad_points = 21L, maxit = 10L)
  expect_s3_class(fd, "mfrm_drift")

  gs <- mfrm_g_study(d, person = "Person", facets = c("Rater", "Criterion"),
                     score = "Score", method = "reml")
  expect_s3_class(gs, "mfrm_gtheory")

  wf <- mfrm_analysis(d, "Person", c("Rater", "Criterion"), "Score",
                      rating_min = 1, rating_max = 4)
  expect_s3_class(wf, "tidymfrm")
  expect_s3_class(summary(fit), "summary.mfrm_fit")
})

test_that("near-boundary extreme warnings fire once in mfrm_analysis() and exist in fit_mfrm_drift()", {
  d <- load_mfrmr_data("example_operational")
  idx_r1 <- which(d$Rater == "R01")
  # 46/47 minimum ratings (97.9% extreme, 1 non-extreme rating).
  d$Score[idx_r1[-1L]] <- 1L
  d$Score[idx_r1[1L]] <- 2L
  d$Task <- paste0("T", ((seq_len(nrow(d)) - 1L) %% 2L) + 1L)
  d$Wave <- ((seq_len(nrow(d)) - 1L) %% 2L) + 1L

  collect_nb_warns <- function(expr) {
    warns <- character()
    val <- withCallingHandlers(
      expr,
      warning = function(w) {
        msg <- conditionMessage(w)
        if (grepl("Near-boundary extreme score concentration", msg, fixed = TRUE)) {
          warns <<- c(warns, msg)
        }
        invokeRestart("muffleWarning")
      }
    )
    list(value = val, warns = warns)
  }

  # 1. mfrm_analysis(testlet = ...) must warn exactly once.
  r_tst <- collect_nb_warns(
    mfrm_analysis(d, "Person", c("Rater", "Criterion"), "Score",
                  testlet = "Task", rating_min = 1, rating_max = 4,
                  quad_points = 11L)
  )
  expect_equal(length(r_tst$warns), 1L)

  # 2. Standalone fit_mfrm_testlet() must warn exactly once.
  r_t_only <- collect_nb_warns(
    fit_mfrm_testlet(d, "Person", testlet = "Task",
                     facets = c("Rater", "Criterion"), score = "Score",
                     rating_min = 1, rating_max = 4, quad_points = 11L)
  )
  expect_equal(length(r_t_only$warns), 1L)

  # 3. Standalone fit_mfrm_drift() must warn once and display near_boundary.
  r_d_only <- collect_nb_warns(
    fit_mfrm_drift(d, person = "Person", rater = "Rater", time = "Wave",
                   score = "Score", facets = "Criterion",
                   score_levels = 1:4, quad_points = 21L, maxit = 10L)
  )
  expect_equal(length(r_d_only$warns), 1L)
  expect_true(is.data.frame(r_d_only$value$near_boundary))
  expect_true("R01" %in% r_d_only$value$near_boundary$Level)
  expect_match(paste(capture.output(print(r_d_only$value)), collapse = "\n"),
               "Near-boundary concentration: Rater:R01 \\(46/47 minimum\\)")
  expect_match(paste(capture.output(print(summary(r_d_only$value))), collapse = "\n"),
               "Near-boundary concentration: Rater:R01 \\(46/47 minimum\\)")

  # 4. mfrm_analysis(occasion = ...) must warn exactly once.
  r_occ <- collect_nb_warns(
    mfrm_analysis(d, "Person", c("Rater", "Criterion", "Wave"), "Score",
                  occasion = "Wave", rating_min = 1, rating_max = 4,
                  quad_points = 11L, drift_quad_points = 21L)
  )
  expect_equal(length(r_occ$warns), 1L)
})

test_that("summary(fit) reports every all-maximum and all-minimum rater", {
  base <- load_mfrmr_data("example_operational")

  d_max <- base
  d_max$Score[d_max$Rater %in% c("R01", "R02")] <- 5L
  fit_max <- suppressWarnings(
    fit_mfrm(d_max, "Person", c("Rater", "Criterion"), "Score",
             rating_min = 1, rating_max = 5)
  )
  s_max <- summary(fit_max)
  out_max <- paste(capture.output(print(s_max)), collapse = "\n")
  expect_match(s_max$inference_scope, "Rater R01 has all [0-9]+ retained ratings at the allowed maximum\\.")
  expect_match(s_max$inference_scope, "Rater R02 has all [0-9]+ retained ratings at the allowed maximum\\.")
  expect_match(out_max, "Rater R01 has all [0-9]+ retained ratings at the allowed maximum\\.")
  expect_match(out_max, "Rater R02 has all [0-9]+ retained ratings at the allowed maximum\\.")

  d_min <- base
  d_min$Score[d_min$Rater %in% c("R03", "R04")] <- 1L
  fit_min <- suppressWarnings(
    fit_mfrm(d_min, "Person", c("Rater", "Criterion"), "Score",
             rating_min = 1, rating_max = 5)
  )
  s_min <- summary(fit_min)
  out_min <- paste(capture.output(print(s_min)), collapse = "\n")
  expect_match(s_min$inference_scope, "Rater R03 has all [0-9]+ retained ratings at the allowed minimum\\.")
  expect_match(s_min$inference_scope, "Rater R04 has all [0-9]+ retained ratings at the allowed minimum\\.")
  expect_match(out_min, "Rater R03 has all [0-9]+ retained ratings at the allowed minimum\\.")
  expect_match(out_min, "Rater R04 has all [0-9]+ retained ratings at the allowed minimum\\.")
})

test_that("pre-estimation category-span guard blocks undeclared 99/88 missing codes quickly", {
  base <- load_mfrmr_data("example_operational")
  d99 <- base
  d99$Score[1:4] <- 99L
  d99$Task <- paste0("T", ((seq_len(nrow(d99)) - 1L) %% 2L) + 1L)
  d99$Wave <- ((seq_len(nrow(d99)) - 1L) %% 2L) + 1L

  t0 <- proc.time()[[3L]]
  expect_error(
    fit_mfrm(d99, "Person", c("Rater", "Criterion"), "Score"),
    "missing_codes.*99|99.*missing_codes"
  )
  expect_lt(proc.time()[[3L]] - t0, 2.0)

  expect_error(
    fit_mfrm_testlet(d99, "Person", testlet = "Task",
                     facets = c("Rater", "Criterion"), score = "Score"),
    "missing_codes.*99|99.*missing_codes"
  )
  expect_error(
    fit_mfrm_drift(d99, person = "Person", rater = "Rater", time = "Wave",
                   score = "Score", facets = "Criterion"),
    "missing_codes.*99|99.*missing_codes"
  )
  expect_error(
    mfrm_analysis(d99, "Person", c("Rater", "Criterion"), "Score"),
    "missing_codes.*99|99.*missing_codes"
  )
  # Explicit rating_max still rejects 99 as out of range immediately.
  expect_error(
    fit_mfrm(d99, "Person", c("Rater", "Criterion"), "Score", rating_max = 4),
    "outside"
  )
  # Exploratory describe_mfrm_data() warns instead of stopping.
  expect_warning(
    desc99 <- describe_mfrm_data(d99, "Person", c("Rater", "Criterion"), "Score"),
    "missing_codes"
  )
  expect_s3_class(desc99, "mfrm_data_description")
  # Declaring missing_codes allows normal estimation.
  fit_ok <- suppressWarnings(
    fit_mfrm(d99, "Person", c("Rater", "Criterion"), "Score", missing_codes = TRUE)
  )
  expect_equal(fit_ok$n_obs, nrow(d99) - 4L)
  expect_equal(fit_ok$rating_max, 4L)

  # Non-standard isolated code (88) creating >25 sparse categories also stops quickly.
  d88 <- base
  d88$Score[1:4] <- 88L
  expect_error(
    fit_mfrm(d88, "Person", c("Rater", "Criterion"), "Score"),
    "halted before estimation"
  )

  # Legitimate contiguous scale including -1 succeeds with no sentinel stop.
  d_neg <- base
  d_neg$Score <- d_neg$Score - 2L  # -1..2
  fit_neg <- fit_mfrm(d_neg, "Person", c("Rater", "Criterion"), "Score")
  expect_equal(fit_neg$rating_min, -1L)
  expect_equal(fit_neg$rating_max, 2L)

  # Small gap {1, 3, 4} warns and succeeds.
  d_gap <- base
  d_gap$Score[d_gap$Score == 2L] <- 3L
  expect_warning(
    fit_gap <- fit_mfrm(d_gap, "Person", c("Rater", "Criterion"), "Score"),
    "Missing intermediate"
  )
  expect_equal(fit_gap$rating_min, 1L)
  expect_equal(fit_gap$rating_max, 4L)
})

test_that("describe_mfrm_data(), check_mfrm_connectivity(), and fit_mfrm() share identical core prep", {
  base <- load_mfrmr_data("example_operational")
  d <- base
  d$Weight <- 1
  d$Score <- as.numeric(d$Score)
  d$Score[1L] <- 99
  d$Weight[2L] <- 0
  d$Score[3L] <- d$Score[3L] + 1e-9
  d$Rater[4L] <- paste0(" ", d$Rater[4L], " ")
  d$Person <- paste0("\u53d7\u9a13\u8005", d$Person)
  d$Rater <- paste0("\u8a55\u4fa1\u8005", d$Rater)
  d$Criterion <- paste0("\u89b3\u70b9", d$Criterion)
  for (col in c("Person", "Rater", "Criterion")) Encoding(d[[col]]) <- "unknown"

  desc <- suppressWarnings(
    describe_mfrm_data(d, "Person", c("Rater", "Criterion"), "Score",
                       weight = "Weight", missing_codes = TRUE)
  )
  fit <- suppressWarnings(
    fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
             weight = "Weight", missing_codes = TRUE)
  )
  expect_equal(desc$overview$Observations, nrow(d) - 2L)
  expect_equal(fit$n_obs, nrow(d) - 2L)
  expect_equal(fit$encoding$omitted_rows, c(1L, 2L))
  expect_equal(desc$overview$RatingMin, fit$rating_min)
  expect_equal(desc$overview$RatingMax, fit$rating_max)
  expect_identical(desc$overview$RatingRangeSource, fit$encoding$rating_range_source)
  expect_identical(fit$encoding$rating_range_source, "observed")

  # Connectivity check shares the exact same core on NA/roundoff/trimmed Japanese input.
  d_con <- d
  d_con$Score[1L] <- NA_real_
  d_con <- d_con[-2L, , drop = FALSE]
  con <- suppressWarnings(
    check_mfrm_connectivity(d_con, "Person", c("Rater", "Criterion"), "Score")
  )
  fit_con <- suppressWarnings(
    fit_mfrm(d_con, "Person", c("Rater", "Criterion"), "Score")
  )
  expect_equal(con$n_obs, fit_con$n_obs)
  expect_equal(con$n_person, fit_con$n_person)
  expect_equal(con$n_obs, nrow(d_con) - 1L)
})

