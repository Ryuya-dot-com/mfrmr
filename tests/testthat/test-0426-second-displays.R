test_that("labelled contrasts follow facet sign through print, report, and a companion", {
  ratings <- load_mfrmr_data("example_core")
  dir <- list(construct = "Perceived accentedness", low_label = "No perceived accent",
              high_label = "Strong perceived accent", decision = "lower")
  pair <- list(panel = c(R04 = 1, R02 = -1))
  for (pos in c(FALSE, TRUE)) {
    w <- mfrm_analysis(ratings, "Person", c("Rater", "Criterion"), "Score",
      rating_min = 1, rating_max = 4, direction = dir,
      measure = list(positive_facets = if (pos) "Rater"), testlet = if (!pos) "Rater")
    ct <- mfrm_contrasts(w$fit, pair, "Rater")
    effect <- if (pos) "higher expected ratings" else "lower expected ratings"
    endpoint <- if (pos) dir$high_label else dir$low_label
    label <- summary(ct)$PositiveLocation
    expect_match(label, effect)
    expect_match(label, endpoint)
    expect_match(paste(capture.output(print(ct)), collapse = " "), effect)
    txt <- render_mfrm_report(w, facet_contrasts = pair, contrast_facet = "Rater")
    expect_match(txt, label, fixed = TRUE)
    expect_false(grepl("harder / more severe|easier / more lenient", txt))
    if (!pos) {
      base <- summary(ct)$Estimate
      companion <- mfrm_contrasts(w$testlet, pair, "Rater")
      expect_equal(summary(companion)$PositiveLocation, label)
    } else expect_equal(summary(ct)$Estimate, -base, tolerance = 1e-6)
  }
})

test_that("interactive legends, hover text and category curves retain labelled rating effects", {
  skip_if_not_installed("plotly")
  set.seed(123)
  d <- expand.grid(Person = 1:25, Rater = LETTERS[1:9], Criterion = 1:2, stringsAsFactors = FALSE)
  d$Score <- simulate_mfrm_ratings(rnorm(25)[d$Person] - 2 * (d$Rater == "A"),
    c(-1, 0, 1), uniforms = runif(nrow(d)))
  dir <- list(construct = "Perceived accentedness", low_label = "None", high_label = "Strong")
  w <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score",
    rating_min = 0, rating_max = 3, direction = dir)
  w <- step_mfrm_diagnose(step_mfrm_measure(w, method = "JML"))
  q <- plot(w, "raters", draw = FALSE)
  expect_equal(q$data$DiagnosticFlag[q$data$Level == "A"], "Lower expected ratings")
  expect_match(q$labels$y, "Rater location")
  folder <- withr::local_tempdir()
  for (type in c("raters", "category_curves", "steps", "fit_sensitivity")) {
    nd <- if (type == "category_curves") d[1L, c("Rater", "Criterion")]
    widget <- plot(w, type, interactive = TRUE, draw = FALSE, newdata = nd)
    path <- file.path(folder, paste0(type, ".html"))
    htmlwidgets::saveWidget(widget, path, selfcontained = FALSE)
    html <- paste(readLines(path, warn = FALSE), collapse = " ")
    expect_match(html, "Perceived accentedness")
    expect_match(html, "0 = None")
    expect_match(html, "3 = Strong")
    if (type == "raters") {
      expect_match(html, "Lower expected ratings")
      expect_false(grepl("Markedly Severe|Markedly Lenient", html))
    }
    if (type == "category_curves") {
      expect_match(html, "Person measure")
      expect_false(grepl("Person ability", html))
    }
  }
})

test_that("a report or dashboard rechecks its own calibration once", {
  d <- load_mfrmr_data("example_core")
  wf <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score", fit = make_core_mml()) |>
    step_mfrm_diagnose(cut_scores = list(fair = 2.5))
  refresh <- mfrmr:::.tidymfrm_refresh
  n <- 0L
  local_mocked_bindings(
    .tidymfrm_refresh = function(...) {
      n <<- n + 1L
      refresh(...)
    },
    .package = "mfrmr"
  )
  p <- plot(wf, type = "dashboard", draw = FALSE)
  expect_s3_class(p, "tidymfrm_dashboard")
  expect_identical(n, 1L)
  held <- unserialize(serialize(wf, NULL))
  held$fit$converged <- FALSE
  status <- format_mfrm_table(held, "glance", engine = "data.frame")
  expect_false(status$inference_ready)
  expect_identical(n, 2L)
  original <- summary(wf)
  expect_true(original$readiness$ready)
  expect_identical(original$metadata$calibration$InferenceStatus, original$readiness$status)
  expect_identical(n, 3L)
})

test_that("one row calculation preserves both grade means and index residuals", {
  d <- load_mfrmr_data("example_core")
  grades <- c(1, 1.25, 2.5, 4)
  d$Score <- grades[d$Score]
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", rating_levels = grades)
  p <- fitted(fit, type = "probs")
  std <- residuals(fit, type = "pearson")
  rows <- mfrmr:::.mfrm_eval_row_predictions
  n <- 0L
  local_mocked_bindings(
    .mfrm_eval_row_predictions = function(...) {
      n <<- n + 1L
      rows(...)
    },
    .package = "mfrmr"
  )
  obs <- augment(fit)
  expect_identical(n, 1L)
  expect_equal(obs$Expected, drop(p %*% grades), tolerance = 1e-12)
  expect_identical(obs$StdResidual, std)
  expect_identical(obs$ObsProb, p[cbind(seq_len(nrow(p)), match(d$Score, grades))])
})
