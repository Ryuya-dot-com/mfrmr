# Synthetic 96-person panels. Two raters, two criteria, six declared marks.
# PCM random additions 42221486, 42221677. RSM ordered assignments 42222369,
# 42220061, ranked 42220040 and random 42220001, in fixture order.
.boundary_panel <- function(name, method, model = "RSM", ...) {
  d <- readRDS(test_path("fixtures", "conditional-bounds.rds"))[[name]]
  suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
    method = method, model = model, rating_min = 0, rating_max = 5,
    step_facet = if (model == "PCM") "Criterion", ...))
}

.boundary_gap <- function(fit) {
  mfrm_contrasts(fit, list(gap = c("2" = 1, "1" = -1)), facet = "Rater", tolerance = .2)
}

test_that("CML checks conditional limits even after an unsuccessful optimizer stop", {
  for (i in 1:2) {
    f <- .boundary_panel(c("all_categories", "unused")[i], "CML", "PCM")
    bounds <- f$boundary_audit$category_bounds
    expect_true("structural_likelihood_boundary" %in% f$readiness$reason_codes)
    expect_identical("unobserved_step_category" %in% f$readiness$reason_codes, i == 2L)
    expect_equal(bounds, data.frame(StepGroup = "1", Category = i - 1L,
      Observed = 2L - i, Minimum = 2L - i, Maximum = c(24L, 44L)[i]))
    expect_lt(abs(f$boundary_audit$support_gap), 1e-7)
    expect_gt(f$boundary_audit$gain, 0)
    check <- .boundary_gap(f)
    expect_identical(check$estimates$Decision, "hold")
    expect_true(is.na(check$estimates$Estimate))
    expect_match(check$calibration_note, "attainable count")
    expect_identical(check$estimates$Interpretation, c("Fit at boundary", "Unused category")[i])

    old <- unserialize(serialize(f, NULL))
    old$converged <- FALSE
    old$boundary_audit <- list(detected = FALSE, status = "not_converged")
    old$readiness$category_bounds <- NULL
    fresh <- summary(old)$readiness
    expect_identical(fresh$category_bounds, bounds)
    expect_true("optimizer_not_converged" %in% fresh$reason_codes)
    expect_false(any(fresh$local$facets$LocalReady))
    expect_identical(.boundary_gap(old)$calibration_note, check$calibration_note)
  }
  stopped <- .boundary_panel("random", "CML", control = list(maxit = 1L))
  expect_false(stopped$converged)
  expect_false(stopped$boundary_audit$detected)
  expect_identical(.boundary_gap(stopped)$estimates$Interpretation, "Fit did not converge")
})

test_that("MML distinguishes a variance limit, weak precision and simultaneous holds", {
  combined <- .boundary_panel("combined", "MML")
  expect_true(all(c("structural_likelihood_boundary", "unobserved_step_category",
                    "population_variance_not_resolved") %in% combined$readiness$reason_codes))
  expect_identical(.boundary_gap(combined)$estimates$Decision, "hold")
  near <- .boundary_panel("near_zero", "MML")
  expect_true("population_variance_not_resolved" %in% near$readiness$reason_codes)
  # Independent integration with a one-sided difference at zero variance.
  expect_lt(abs(near$population$score_at_zero + .0276721), 1e-4)
  expect_true(near$readiness$variance_check$status %in% c("no_gain_over_zero", "near_zero_negative_score"))
  expect_identical(.boundary_gap(near)$estimates$Interpretation, "Variance unresolved")
  old <- near
  old$population$score_at_zero <- old$readiness$variance_check <- NULL
  expect_identical(summary(old)$readiness$variance_check, near$readiness$variance_check)
  weak <- .boundary_panel("weak", "MML")
  expect_gt(weak$loglik, weak$population$zero_sd_loglik)
  expect_identical(weak$readiness$variance_check$status, "weak_log_sd")
  expect_lt(abs(weak$readiness$variance_check$log_sd_se - 8.710595), .01)
  expect_match(summary(weak)$inference_scope, "standard error of log SD")
  expect_false(grepl("does not improve", summary(weak)$inference_scope))
  expect_true(is.na(.boundary_gap(weak)$estimates$SE))
  random <- .boundary_panel("random", "MML")
  expect_null(random$readiness$variance_check)
  expect_identical(.boundary_gap(random)$estimates$Status, "provided")
  expect_lt(abs(.boundary_gap(random)$estimates$Estimate - 1.1652294), 1e-5)
})

test_that("attainable counts match enumeration with shifted and heterogeneous supports", {
  for (width in 2:4) for (other in 0:1) {
    p <- as.matrix(expand.grid(c(rep(list(0:width), 3L), if (other) list(1:2))))
    e <- list(person0 = rep(0L, ncol(p)), step_group0 = c(0L, 0L, 0L, if (other) 1L),
      step_cat_min = c(0L, 1L), step_cat_max = c(width, 2L),
      step_owners = c("a", "b"), rating_min = 1L)
    counts <- sapply(0:width, function(k) rowSums(p[, 1:3] == k))
    by_total <- split(seq_len(nrow(p)), rowSums(p))
    ok <- vapply(by_total, function(j) {
      lo <- apply(counts[j, , drop = FALSE], 2L, min)
      hi <- apply(counts[j, , drop = FALSE], 2L, max)
      all(vapply(j, function(r) {
        e$score0 <- p[r, ]
        b <- .mfrm_cml_category_bounds(e)
        at <- which(lo < hi & (counts[r, ] == lo | counts[r, ] == hi))
        if (!NROW(b)) return(!length(at))
        b <- b[b$StepGroup == "a", ]
        nrow(b) == length(at) &&
          all(c(b$Category, b$Minimum, b$Maximum) == c(at, lo[at], hi[at]))
      }, logical(1)))
    }, logical(1))
    expect_true(all(ok))
  }
})
