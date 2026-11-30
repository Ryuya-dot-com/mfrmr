gmfrm_starts_fixture <- readRDS(test_path("fixtures", "gmfrm-mml-starts.rds"))

# Each run starts afresh on the public fit's encoded data and constraints.
# The optimization interface for prescribing a start is internal.
refit_gmfrm_start <- function(fit, start) {
  control <- fit$control
  control$warm_init <- start
  mfrmr:::mfrm_cpp_fast_fit_spec(fit$encoding, control)
}

fit_anchored_slope <- function(example) {
  fit_mfrm(example$data, "Person", c("Rater", "Item"), "Score", model = "GMFRM", method = "MML",
    anchors = data.frame(Facet = "Item", Level = names(example$difficulty), Anchor = example$difficulty),
    population_sd = 1, slope_facet = "Rater", step_facet = "Common",
    gpcm_mml_identification = "unconstrained_slopes", gpcm_scale_unit = "constraints",
    mml_integration = "fixed", quad_points = 61L)
}

test_that("independent starts recover the reference task and rater slope calibration", {
  ref <- gmfrm_starts_fixture$crossed
  f <- fit_mfrm(ref$data, "Person", c("Task", "Rater"), "Score", model = "GMFRM", method = "MML",
    slope_facet = c("Task", "Rater"), step_facet = "Rater", mml_integration = "fixed", quad_points = 61L)
  expect_true(f$readiness$ready)
  expect_equal(f$slopes$Estimate, ref$slopes, tolerance = 1e-6)
  expect_equal(f$slopes$ModelSE, ref$model_se, tolerance = 1e-5)
  expect_lt(abs(f$loglik - ref$loglik), 1e-8)
  for (start in ref$starts) {
    raw <- refit_gmfrm_start(f, start)
    expect_true(raw$converged)
    expect_equal(unlist(raw$slope_est, use.names = FALSE), ref$slopes, tolerance = 1e-6)
    expect_lt(abs(raw$loglik - ref$loglik), 1e-8)
  }
})

test_that("two genuine local maxima on identical ratings have different likelihoods", {
  ref <- gmfrm_starts_fixture$two_peaks
  expect_warning(f <- fit_anchored_slope(ref), class = "mfrm_fixed_population_warning")
  # Either independently verified peak is a possible outcome of a single start.
  # Do not require the public optimizer to keep choosing the inferior peak.
  selected <- which.min(abs(f$loglik - ref$peaks[, "loglik"]))
  expect_lt(abs(f$loglik - ref$peaks[selected, "loglik"]), 1e-8)
  expect_lt(abs(f$slopes$Estimate - ref$peaks[selected, "slope"]), 1e-5)
  ll <- numeric(length(ref$starts))
  for (j in seq_along(ref$starts)) {
    raw <- refit_gmfrm_start(f, ref$starts[j])
    expect_true(raw$converged)
    expect_lt(abs(raw$slope_est[[1L]] - ref$peaks[j, "slope"]), 1e-5)
    expect_lt(abs(raw$slope_se[[1L]] - ref$peaks[j, "model_se"]), 1e-5)
    ll[j] <- raw$loglik
  }
  expect_lt(max(abs(ll - ref$peaks[, "loglik"])), 1e-8)
  expect_gt(ll[1L] - ll[2L], .05)
})

test_that("a flat marginal likelihood across starts cannot support a slope interval", {
  ref <- gmfrm_starts_fixture$flat
  expect_warning(f <- fit_anchored_slope(ref), class = "mfrm_fixed_population_warning")
  estimates <- vapply(ref$starts, function(start) {
    raw <- refit_gmfrm_start(f, start)
    expect_lt(abs(raw$loglik - ref$loglik), 1e-9)
    as.numeric(raw$slope_est[[1L]])
  }, 0)
  expect_gt(diff(range(estimates)), 1)
  expect_lt(abs(f$loglik - ref$loglik), 1e-9)
  expect_false(f$readiness$ready)
  expect_error(confint(f, component = "slopes"), "not ready for intervals")
})
