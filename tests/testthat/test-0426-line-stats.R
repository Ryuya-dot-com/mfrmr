test_that("ability correction follows each person through saved mixed JML diagnostics", {
  d <- load_mfrmr_data("example_core")
  ids <- unique(as.character(d$Person))[1:30]
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "JML",
                anchors = data.frame(Facet = "Person", Level = ids, Anchor = 0))
  p <- compute_person_fit_indices(f)
  fixed <- p$Person %in% ids
  expect_true(all(p$lz_star_status[fixed] == "not_applicable_fixed_anchor"))
  expect_true(all(is.na(p$lz_star[fixed]) & is.na(p$lz_star_variance[fixed])))
  expect_true(all(p$ReportIndex[fixed] == "lz") && all(p$ReportIndex[!fixed] == "lz_star"))
  expect_identical(p$ReportFlag[fixed], p$lz_flag_5pct[fixed])
  expect_identical(p$ReportFlag[match(c("P006", "P008", "P024"), p$Person)], c(TRUE, TRUE, FALSE))
  expect_equal(summary(p)$overview$SnijdersRows, 18)
  old <- diagnose_mfrm(f)
  old$person_fit$lz_star_status[fixed] <- "computed_jml_conditional_calibration"
  old$person_fit$lz_star[fixed] <- 9
  old$person_fit$ReportFlag[fixed] <- TRUE
  old <- unserialize(serialize(old, NULL))
  expect_identical(compute_person_fit_indices(old), p)
  expect_equal(summary(old)$person_fit$overview, summary(p)$overview)
})

test_that("method and metric names cannot change D-study estimands", {
  d <- expand.grid(Person = 1:24, Rater = letters[1:4])
  set.seed(3)
  d$Score <- rnorm(24)[d$Person] + rnorm(nrow(d)) + 2 * as.integer(d$Rater)
  g <- mfrm_g_study(d, "Score", facets = "Rater")
  ds <- mfrm_d_study(g, data.frame(Rater = 2:3))
  interval <- function(p, m) as.data.frame(confint(ds, parm = p, score = "Score",
                                                   method = m, assumption = "normal"))
  for (m in c("delta", "spectral_f", "residual_contrast", "mls", "auto")) {
    p <- switch(m, residual_contrast = "RelativeSEM", mls = "AbsoluteSEM", "G")
    z <- interval(p, m)
    expect_true(all(z$Metric == p))
    expect_equal(interval(c(param = p), c(method = m)), z)
  }
  expect_equal(interval(structure("AbsoluteSEM", comment = "label"), structure("mls", comment = "label")),
               interval("AbsoluteSEM", "mls"))
  expect_error(interval(matrix("G"), "mls"), "Select")
  expect_error(interval("G", matrix("delta")), "method")
  # Component indices must be the same integer coordinates for REML profiling.
  select <- mfrmr:::.mfrm_mvgt_component_selection
  for (i in list(1, 1L, c(component = 1), "Person"))
    expect_identical(select(i, names(g$components)), 1L)
})

test_that("sparse high-cardinality cells remain distinct in either facet order", {
  d <- expand.grid(Person = 1:2, a = 1:2, b = 1:2, c = 1:2, d = 1:2)
  z <- 3:1800
  d <- rbind(d, data.frame(Person = z, a = z, b = z, c = z, d = z),
             data.frame(Person = 1800, a = 1800, b = 1800, c = 1800, d = 1799))
  set.seed(1)
  d$Score <- sample(1:5, nrow(d), TRUE)
  d$Score[(nrow(d)-1L):nrow(d)] <- c(1, 5)
  grid <- data.frame(a = 2, b = 2, c = 2, d = 2)
  # Omitting the quadratic-form sampling covariance keeps this design check cheap.
  study <- function(f) mfrmr:::.mfrm_gstudy_henderson(d, "Person", f, scores = "Score",
                                                      d_study_grid = grid, include_vcov = FALSE)
  a <- study(letters[1:4])
  b <- study(rev(letters[1:4]))
  expect_false(a$has_replicates || b$has_replicates)
  fields <- c("UniverseVar", "RelErrorVar", "AbsErrorVar", "G", "Phi")
  expect_equal(a$d_study[fields], b$d_study[fields], tolerance = 1e-7)
  codes <- lapply(d[1:5], as.integer)
  ids <- mfrmr:::.mfrm_gstudy_cell_id(lapply(codes, function(v) c(v, v[1])), rep(1800, 5), 1:5)
  expect_equal(length(unique(ids)), nrow(d))
  expect_equal(tail(ids, 1), ids[1])
})

test_that("REML covariance checks do not depend on score units", {
  d <- expand.grid(Person = 1:14, Rater = letters[1:4])
  set.seed(1)
  d$Score <- sample(1:5, nrow(d), TRUE)
  d$Alt <- sample(1:5, nrow(d), TRUE)
  study <- function(x) mfrm_g_study(x, c("Score", "Alt"), facets = "Rater", method = "reml")
  grid <- data.frame(Rater = c(20, 260))
  project <- function(x) mfrm_d_study(x, grid, weights = c(.8, .2))
  g <- study(d)
  small <- study(transform(d, Score = Score * 1e-8, Alt = Alt * 1e-8))
  expect_true(all(small$component_diagnostics$PositiveSemidefinite))
  expect_identical(g$component_diagnostics$PSDProjected, small$component_diagnostics$PSDProjected)
  expect_equal(project(g)$G, project(small)$G, tolerance = 1e-5)
  expect_identical(project(g)$MeetsTargetPhi, project(small)$MeetsTargetPhi)
  small$component_diagnostics$PositiveSemidefinite[1] <- FALSE
  expect_error(project(small), "positive semidefinite")
  expect_true(all(is.finite(mfrm_d_study(small, grid)$G)))
  # Different score units can make an impossible correlation look negligible.
  a <- mfrmr:::.mfrm_nearest_psd_cov(matrix(c(1, 2e-10, 2e-10, 1e-20), 2))
  expect_true(a$projected)
  expect_equal(a$mat[1, 2] / 1e-10, 1)
})

test_that("tiny residual mean squares retain a nonzero SEM region", {
  d <- expand.grid(Person = 1:20, Rater = letters[1:4], Task = 1:4)
  set.seed(5)
  a <- rnorm(20)[d$Person]
  b <- rnorm(nrow(d))
  study <- function(scale) {
    d$Score <- a * scale + b
    g <- mfrm_g_study(d, "Score", facets = c("Rater","Task"))
    mfrm_d_study(g, data.frame(Rater = 2, Task = 2))
  }
  x <- study(10)
  y <- study(1e5)
  interval <- function(q, metric) confint(q, parm = metric, score = "Score",
                                          method = "mean_square_region", assumption = "normal")
  for (metric in c("RelativeSEM","AbsoluteSEM")) {
    ref <- interval(x, metric)
    z <- interval(y, metric)
    expect_true(z$Available)
    expect_equal(c(z$Lower,z$Upper), c(ref$Lower,ref$Upper), tolerance = 1e-6)
    ms <- attr(z, "mean_squares")
    bounds <- attr(z, "diagnostics")[[1]]$mean_square_bounds * max(ms$normalized) * ms$scale
    # The residual contributes in all such plans (four ratings per person).
    expect_gte(z$Lower, sqrt(bounds["Residual", 1] / 4) * (1 - 1e-7))
    expect_gt(z$Upper, sqrt(mean(bounds["Residual", ]) / 4))
  }
  g <- interval(y, "G")
  expect_true(g$Available && g$Lower < g$Upper && g$Upper <= 1)
})

test_that("task-only designs and non-syntactic plan labels preserve G and Phi", {
  d <- subset(load_mfrmr_data("example_core"), Criterion == "Content")
  for (method in c("urgenova","reml")) {
    x <- mfrm_g_study(d, "Score", rater = NULL, task = "Rater", method = method)
    y <- mfrm_g_study(d, "Score", facets = "Rater", method = method)
    expect_equal(x$g_study_summary, y$g_study_summary)
  }
  d <- load_mfrmr_data("example_core")
  compare <- function(rater) {
    names(d)[names(d) == "Rater"] <- rater
    f <- fit_mfrm(d, "Person", c(rater, "Criterion"), "Score")
    mfrm_plan_comparison(f, cut = 0)$comparison[c("G", "Phi", "DStudyStatus")]
  }
  expect_equal(compare("Rater ID"), compare("Rater"))
})

test_that("simulation checks duplicate IDs and ability columns before extracting rows", {
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score")
  copy <- function(name) {
    x <- d
    x$theta <- 0
    x$Duplicate <- rev(x[[name]])
    names(x)[ncol(x)] <- name
    simulate(f, newdata = x, seed = 42)
  }
  for (nm in c("Person", "Rater", "theta")) expect_error(copy(nm), "duplicate names")
  expect_equal(simulate(f, newdata = d, seed = 42), simulate(f, newdata = rev(d), seed = 42))
})

test_that("last-wave changes use the selected conditional or total SE", {
  set.seed(6200101)
  for (nw in 2:3) {
    d <- expand.grid(Person = 1:96, Rater = c("R1","R2"), Wave = seq_len(nw))
    first <- with(d, (Rater == "R1") == (Wave == 1))
    d$Task <- ifelse(xor(first, d$Person %% 2 == 0), "A", "B")
    ability <- rnorm(96)[d$Person]
    severity <- ifelse(first, -.75, .75)
    d$Score <- simulate_mfrm_ratings(ability - severity, c(-1,0,1),
                                     rating_min = 1, uniforms = runif(nrow(d)))
    estimate <- function(d) fit_mfrm_drift(d, "Person", "Rater", "Wave", "Score", facets = "Task",
                        model = "RSM", score_levels = 1:4, drift_mode = "markov_hetero")
    f <- estimate(d)
    d$Task <- ifelse(first, "B", "A")
    expect_warning(aliased <- estimate(d), "confound location effects")
    for (type in c("total", "conditional")) {
      x <- tidy(f, "rater_drift", se_type = type)
      y <- confint(f, "contrasts", se_type = type)
      y <- y[y$Time == nw, , drop = FALSE]
      expect_true(all(is.finite(x$net_drift_se)))
      expect_true(all(is.na(tidy(aliased, "rater_drift", se_type = type)$net_drift_se)))
      expect_equal(x$net_drift_se, y$SE[match(x$rater, y$Rater)])
    }
  }
  expect_error(predict(f, ability = 1), "newdata")
  expect_error(predict(f, d[1, ], ref_time = 1), "ref_time")
  expect_error(predict(f, d[1, ], ref_raters = "R1"), "ref_raters")
  expect_gt(predict(f, d[1, ], ability = 1)$ExpectedScore, predict(f, d[1, ], ability = -1)$ExpectedScore)
})

test_that("independent drift estimates deviations around nonzero anchors", {
  d <- expand.grid(Person = 1:10, Rater = c("A", "B"), Time = 1:2)
  d$Score <- d$Person %% 2
  d$Person <- d$Person + 10 * (d$Time - 1)
  fit <- function(v) {
    x <- fit_mfrm_drift(d, "Person", "Rater", "Time", "Score", model = "RSM",
                         score_levels = 0:1, drift_mode = "independent", person_sd = 1, person_mean = 0,
                         anchors = data.frame(Facet = "Rater", Level = "A", Anchor = v))
    with(x$severity_table, Estimate[Rater == "A"])
  }
  pos <- fit(2)
  expect_equal(pos[1], 2)
  expect_true(pos[2] > 0 && pos[2] < 2)
  expect_equal(fit(-2), -pos, tolerance = 1e-6)
})

test_that("final Laplace failure cannot be hidden by EM convergence", {
  status <- mfrmr:::.drift_outer_status
  expect_true(status(TRUE)$outer_converged)
  expect_false(status(TRUE, list(convergence = 1L, value = 2))$outer_converged)
  expect_false(status(TRUE, list(convergence = 0L, value = Inf))$outer_converged)
  expect_true(status(FALSE, list(convergence = 0L, value = 2))$outer_converged)
})
