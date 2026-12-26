test_that("fit_mfrm_testlet fitted() and residuals() respect positive_facets on interactions", {
  d <- load_mfrmr_data("example_bias")
  f_neg <- fit_mfrm_testlet(
    d, "Person", "Rater", c("Rater", "Criterion"), "Score",
    model = "RSM", fixed_testlet_variance = 0,
    facet_interactions = list(c("Rater", "Criterion")),
    quad_points = 21L, inner_quad_points = 9L, verify_quadrature = TRUE
  )
  f_pos <- fit_mfrm_testlet(
    d, "Person", "Rater", c("Rater", "Criterion"), "Score",
    model = "RSM", fixed_testlet_variance = 0,
    positive_facets = "Rater",
    facet_interactions = list(c("Rater", "Criterion")),
    quad_points = 21L, inner_quad_points = 9L, verify_quadrature = TRUE
  )
  expect_equal(fitted(f_pos), fitted(f_neg), tolerance = 1e-4)
  expect_equal(fitted(f_pos, type = "probs"), fitted(f_neg, type = "probs"), tolerance = 1e-4)
  expect_equal(residuals(f_pos, type = "response"), residuals(f_neg, type = "response"), tolerance = 1e-4)
  expect_equal(residuals(f_pos, type = "pearson"), residuals(f_neg, type = "pearson"), tolerance = 1e-4)

  # High-interaction simulated dataset: mean residual per Rater x Criterion cell should be ~0
  set.seed(20260409L)
  n_p <- 60L
  raters <- c("R1", "R2", "R3", "R4")
  crits <- c("C1", "C2", "C3")
  sim <- expand.grid(Person = sprintf("P%02d", seq_len(n_p)),
                     Rater = raters, Criterion = crits,
                     stringsAsFactors = FALSE)
  theta <- stats::rnorm(n_p, 0, 1)
  names(theta) <- sprintf("P%02d", seq_len(n_p))
  r_eff <- c(R1 = -0.3, R2 = 0.0, R3 = 0.2, R4 = 0.1)
  c_eff <- c(C1 = -0.2, C2 = 0.0, C3 = 0.2)
  int_mat <- matrix(c(
    1.2, -0.6, -0.6,
   -1.0,  0.5,  0.5,
    0.2,  0.8, -1.0,
   -0.4, -0.7,  1.1
  ), nrow = 4, byrow = TRUE, dimnames = list(raters, crits))
  taus <- c(-1.0, 0.0, 1.0)
  eta <- theta[sim$Person] - r_eff[sim$Rater] - c_eff[sim$Criterion] -
    int_mat[cbind(sim$Rater, sim$Criterion)]
  sim$Score <- vapply(eta, function(e) {
    lp <- c(0, cumsum(e - taus))
    pr <- exp(lp - max(lp))
    sample(1:4, 1L, prob = pr / sum(pr))
  }, integer(1))

  f_hi <- fit_mfrm_testlet(
    sim, "Person", "Rater", c("Rater", "Criterion"), "Score",
    model = "RSM", fixed_testlet_variance = 0,
    positive_facets = "Rater",
    facet_interactions = list(c("Rater", "Criterion")),
    quad_points = 21L, inner_quad_points = 9L, verify_quadrature = TRUE
  )
  res <- residuals(f_hi, type = "response")
  cell_means <- tapply(res, paste(sim$Rater, sim$Criterion, sep = ":"), mean)
  expect_lt(max(abs(cell_means)), 0.05)
})

test_that("analyze_dff reference group is locale-invariant for mixed-case labels", {
  skip_if_not_installed("withr")
  d <- load_mfrmr_data("example_bias")
  persons <- unique(d$Person)
  gmap <- stats::setNames(rep(c("native", "Non-native"), length.out = length(persons)), persons)
  d$Group <- unname(gmap[as.character(d$Person)])
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML")
  run_dff <- function() {
    analyze_dff(f, facet = "Rater", group = "Group", data = d, method = "raju_welch", min_obs = 5L)
  }
  r_c <- withr::with_collate("C", run_dff())
  r_en <- withr::with_collate("en_US.UTF-8", run_dff())
  expect_identical(r_c$reference, r_en$reference)
  expect_identical(r_c$focal, r_en$focal)
  expect_identical(r_c$reference, "Non-native")
  expect_identical(r_c$focal, "native")
  expect_equal(r_c$table$Contrast, r_en$table$Contrast, tolerance = 1e-12)
})

test_that("1e-9 score perturbations do not alter logistic DFF or break interrater_agreement(fit)", {
  d <- load_mfrmr_data("example_bias")
  persons <- unique(d$Person)
  d$Group <- ifelse(match(d$Person, persons) %% 2L == 1L, "A", "B")
  f_clean <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML")
  d_eps <- d
  d_eps$Score <- as.double(d_eps$Score) + 1e-9
  f_eps <- fit_mfrm(d_eps, "Person", c("Rater", "Criterion"), "Score", method = "MML")

  dff_clean <- analyze_dff(f_clean, facet = "Rater", group = "Group", data = d,
                           method = "logistic", min_obs = 5L)
  dff_eps <- analyze_dff(f_eps, facet = "Rater", group = "Group", data = d_eps,
                         method = "logistic", min_obs = 5L)
  expect_equal(dff_eps$table$Contrast, dff_clean$table$Contrast, tolerance = 1e-6)

  ag_clean <- interrater_agreement(f_clean)
  ag_eps <- interrater_agreement(f_eps)
  expect_equal(ag_eps$summary$ExactAgreement, ag_clean$summary$ExactAgreement, tolerance = 1e-12)
  expect_equal(ag_eps$summary$AdjacentAgreement, ag_clean$summary$AdjacentAgreement, tolerance = 1e-12)
})

test_that("anchor_to_baseline and detect_anchor_drift avoid slash delimiter collisions", {
  d1 <- load_mfrmr_data("example_core")
  d1$Rater <- ifelse(d1$Rater == "R01", "B/C", as.character(d1$Rater))
  names(d1)[names(d1) == "Rater"] <- "A"
  f1 <- fit_mfrm(d1, "Person", c("A", "Criterion"), "Score", method = "MML")

  d2 <- load_mfrmr_data("example_core")
  names(d2)[names(d2) == "Rater"] <- "A/B"
  d2[["A/B"]] <- ifelse(d2[["A/B"]] == "R01", "C", as.character(d2[["A/B"]]))
  f2 <- fit_mfrm(d2, "Person", c("A/B", "Criterion"), "Score", method = "MML")

  # f1 has ("A", "B/C") and f2 has ("A/B", "C") - these must NOT match!
  dr <- detect_anchor_drift(list(W1 = f1, W2 = f2), alignment = "none")
  matched_ab <- dr$table[dr$table$Facet %in% c("A", "A/B"), , drop = FALSE]
  expect_equal(nrow(matched_ab), 0L)

  # Direct helper check
  x <- data.frame(Facet = c("A", "A/B"), Level = c("B/C", "C"), stringsAsFactors = FALSE)
  lookup <- data.frame(Facet = c("A/B", "A"), Level = c("C", "B/C"), stringsAsFactors = FALSE)
  expect_identical(mfrmr:::.mfrm_match_elements(x, lookup), c(2L, 1L))
})

test_that("Wright map rejects misspelled arguments and dashboard forwards all Wright options", {
  d <- load_mfrmr_data("example_core")
  wf <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score") |>
    step_mfrm_measure(model = "RSM", method = "MML") |>
    step_mfrm_diagnose()

  expect_error(
    plot(wf$fit, type = "wright", highligh_raters = "R01"),
    class = "mfrm_unused_argument"
  )
  expect_error(
    plot(wf, type = "wright", densit_overlay = TRUE, draw = FALSE),
    class = "mfrm_unused_argument"
  )
  expect_error(
    plot(wf, type = "dashboard", highligh_raters = "R01", draw = FALSE),
    class = "mfrm_unused_argument"
  )

  p_direct <- plot(wf, type = "wright", highlight_raters = "R01", rater_display = "infit", draw = FALSE)
  dash <- plot(wf, type = "dashboard", highlight_raters = "R01", rater_display = "infit", draw = FALSE)
  expect_s3_class(dash, "tidymfrm_dashboard")
  expect_identical(dash$wright$labels$x, p_direct$labels$x)
  expect_true(grepl("1 of 4 highlighted", dash$wright$labels$x, fixed = TRUE))
  expect_true(grepl("1 of 4 highlighted", p_direct$labels$x, fixed = TRUE))
  # Verify same number of layers (highlighted context + markers + fit annotations)
  expect_equal(length(dash$wright$layers), length(p_direct$layers))

  grp <- stats::setNames(rep(c("G1", "G2"), length.out = nrow(wf$fit$person)), wf$fit$person$Person)
  dash_g <- plot(wf, type = "dashboard", person_group = grp, group_layout = "columns",
                 density_overlay = TRUE, draw = FALSE)
  expect_s3_class(dash_g$wright, "ggplot")
})

test_that("rater cards, full report, and print(wf) include DFF review explanations", {
  d <- load_mfrmr_data("example_bias")
  persons <- unique(d$Person)
  d$Group <- ifelse(match(d$Person, persons) %% 2L == 1L, "Ref", "Foc")
  wf <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score") |>
    step_mfrm_measure(model = "RSM", method = "MML") |>
    step_mfrm_diagnose(dff_group = "Group", dff_method = "raju_welch", dff_min_obs = 5L)

  pr <- paste(capture.output(print(wf)), collapse = "\n")
  expect_match(pr, "summary\\(wf\\)\\$dff_review")

  full_md <- render_mfrm_report(wf, format = "markdown")
  expect_match(full_md, "DFF review by rater")
  expect_match(full_md, "Rater severity across groups (DFF) -", fixed = TRUE)

  card_md <- render_mfrm_report(wf, rater = "R01", format = "markdown")
  expect_match(card_md, "Fit and severity screen")
  expect_match(card_md, "Group comparison RajuSA-Welch")
})

test_that("readiness reason_codes never contain duplicate population_variance_not_resolved", {
  persons <- sprintf("P%02d", 1:12)
  d <- expand.grid(Person = persons, Rater = c("R1", "R2"), Criterion = c("C1", "C2"),
                   stringsAsFactors = FALSE)
  # Identical balanced score pattern across all persons -> zero person variance
  d$Score <- rep(c(1L, 2L, 3L, 4L), each = 12L)
  f <- suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML"))
  rc <- f$readiness$reason_codes
  expect_identical(rc, unique(rc))
  expect_lte(sum(rc == "population_variance_not_resolved"), 1L)
})

test_that("near-boundary extreme rater emits one warning in mfrm_analysis and appears in summary/print", {
  d <- load_mfrmr_data("example_bias")
  r1 <- unique(d$Rater)[1L]
  idx <- which(d$Rater == r1)
  d$Score[idx] <- min(d$Score)
  d$Score[idx[1L]] <- min(d$Score) + 1L

  warns <- character()
  wf <- withCallingHandlers(
    mfrm_analysis(d, "Person", c("Rater", "Criterion"), "Score",
                  model = "RSM", method = "MML"),
    warning = function(w) {
      warns <<- c(warns, conditionMessage(w))
      invokeRestart("muffleWarning")
    }
  )
  nb_warns <- grep("Near-boundary extreme score concentration", warns, value = TRUE)
  expect_length(nb_warns, 1L)

  sm <- summary(wf)
  expect_s3_class(sm$near_boundary, "data.frame")
  expect_gte(nrow(sm$near_boundary), 1L)

  pr_fit <- paste(capture.output(print(wf$fit)), collapse = "\n")
  expect_match(pr_fit, "Near-boundary concentration")

  pr_wf <- paste(capture.output(print(wf)), collapse = "\n")
  expect_match(pr_wf, "Near-boundary concentration")

  rep_md <- render_mfrm_report(wf, format = "markdown")
  expect_match(rep_md, "Near-boundary concentration")
})

test_that("person_group accepts column name or named vector and rejects unnamed vector", {
  d <- load_mfrmr_data("example_core")
  persons <- unique(d$Person)
  gmap <- stats::setNames(rep(c("G1", "G2"), length.out = length(persons)), persons)
  d$Group <- unname(gmap[as.character(d$Person)])
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML")

  expect_s3_class(plot(f, type = "wright", person_group = "Group"), "ggplot")
  expect_s3_class(plot(f, type = "wright", person_group = gmap), "ggplot")
  expect_error(
    plot(f, type = "wright", person_group = unname(gmap)),
    "retained column name or a vector named by person ID"
  )
})

test_that("dashboard automatically uses viridis on Wright panel when new Wright options are passed", {
  d <- load_mfrmr_data("example_core")
  wf <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score") |>
    step_mfrm_measure(model = "RSM", method = "MML") |>
    step_mfrm_diagnose()

  p_dir <- plot(wf, type = "wright", highlight_raters = "R01", rater_display = "infit", draw = FALSE)
  dash <- plot(wf, type = "dashboard", highlight_raters = "R01", rater_display = "infit", draw = FALSE)
  v_cols <- function(p) {
    unlist(lapply(p$scales$scales, function(s) {
      if (identical(s$aesthetics, "fill") && is.function(s$palette)) s$palette(2L) else NULL
    }))
  }
  expect_identical(v_cols(dash$wright), v_cols(p_dir))
})

test_that("fit_mfrm_testlet detects and warns once for near-boundary extreme raters", {
  d <- load_mfrmr_data("example_bias")
  r1 <- unique(d$Rater)[1L]
  idx <- which(d$Rater == r1)
  d$Score[idx] <- min(d$Score)
  d$Score[idx[1L]] <- min(d$Score) + 1L

  warns <- character()
  ft <- withCallingHandlers(
    fit_mfrm_testlet(d, "Person", "Rater", c("Rater", "Criterion"), "Score",
                     model = "RSM", fixed_testlet_variance = 0,
                     quad_points = 21L, inner_quad_points = 9L, verify_quadrature = TRUE),
    warning = function(w) {
      warns <<- c(warns, conditionMessage(w))
      invokeRestart("muffleWarning")
    }
  )
  expect_length(grep("Near-boundary extreme score concentration", warns), 1L)
  expect_s3_class(ft$near_boundary, "data.frame")
  expect_gte(nrow(ft$near_boundary), 1L)
  expect_identical(ft$near_boundary$Level[1L], as.character(r1))
  expect_identical(summary(ft)$near_boundary, ft$near_boundary)
  expect_match(paste(capture.output(print(ft)), collapse = "\n"), "Near-boundary concentration")
  expect_match(paste(capture.output(print(summary(ft))), collapse = "\n"), "Near-boundary concentration")
})

test_that("interactive grouped Wright map includes Group in bar hover text", {
  skip_if_not_installed("plotly")
  d <- load_mfrmr_data("example_core")
  persons <- unique(d$Person)
  gmap <- stats::setNames(rep(c("Alpha", "Beta"), length.out = length(persons)), persons)
  d$Group <- unname(gmap[as.character(d$Person)])
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML")
  w <- plot(f, type = "wright", person_group = "Group", interactive = TRUE)
  tips <- unlist(lapply(w$x$data, function(tr) c(tr$hovertext, tr$text)), use.names = FALSE)
  expect_true(any(grepl("Group: Alpha", tips, fixed = TRUE)))
  expect_true(any(grepl("Group: Beta", tips, fixed = TRUE)))
})

test_that("plot.mfrm_fit and plot.tidymfrm reject misspelled ... arguments across plot types", {
  d <- load_mfrmr_data("example_core")
  wf <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score") |>
    step_mfrm_measure(model = "RSM", method = "MML") |>
    step_mfrm_gtheory() |>
    step_mfrm_diagnose()

  expect_error(plot(wf$fit, type = "raters", bogus = 1), class = "mfrm_unused_argument")
  expect_error(plot(wf$fit, type = "steps", bogus = 1), class = "mfrm_unused_argument")
  expect_error(plot(wf$fit, type = "persons", bogus = 1), class = "mfrm_unused_argument")
  expect_error(plot(wf, type = "raters", bogus = 1, draw = FALSE), class = "mfrm_unused_argument")
  expect_error(plot(wf, type = "steps", bogus = 1, draw = FALSE), class = "mfrm_unused_argument")
  expect_error(plot(wf, type = "dstudy", bogus = 1, draw = FALSE), class = "mfrm_unused_argument")
})

test_that("all-maximum rater explains observed ratings in inference_scope, reports, and rater cards", {
  d <- load_mfrmr_data("example_bias")
  d$Score[d$Rater == "R01"] <- 4L
  wf <- suppressWarnings(
    mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score",
                  rating_min = 1, rating_max = 4) |>
      step_mfrm_measure(method = "MML", model = "RSM") |>
      step_mfrm_diagnose()
  )
  n_r1 <- sum(d$Rater == "R01")
  expect_false(summary(wf)$readiness$ready)
  expect_match(summary(wf$fit)$inference_scope,
               sprintf("Rater R01 has all %d retained ratings at the allowed maximum", n_r1))
  rep_md <- render_mfrm_report(wf, format = "markdown")
  expect_match(rep_md, "observed average = 4.00", fixed = TRUE)
  card_md <- render_mfrm_report(wf, rater = "R01", format = "markdown")
  expect_match(card_md, "All ratings at maximum")
  expect_match(card_md, "Severity and model fit are on hold")
})

test_that("wide Word tables preserve columns and repeat unique keys across split parts", {
  skip_if_not_installed("officer")
  writer <- mfrmr:::.mfrm_docx_writer(3L)
  dat <- data.frame(Level = c("R1", "R2"), matrix(1:20, nrow = 2))
  doc <- writer(officer::read_docx(), "Wide", dat)
  dat2 <- data.frame(Level = c("R1", "R1"), Criterion = c("C1", "C2"), matrix(1:20, nrow = 2))
  doc <- writer(doc, "Criterion key", dat2)
  path <- tempfile(fileext = ".docx")
  on.exit(unlink(path), add = TRUE)
  print(doc, target = path)
  text <- officer::docx_summary(officer::read_docx(path))$text
  expect_true(all(names(dat) %in% text))
  expect_gte(sum(text == "R2", na.rm = TRUE), 2L)
  expect_gte(sum(text == "C2", na.rm = TRUE), 2L)
})
