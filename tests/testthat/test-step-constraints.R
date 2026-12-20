test_that("shared and fixed steps survive inference, serialization and prediction", {
  ratings <- subset(load_mfrmr_data("example_core"), Criterion %in% c("Accuracy", "Content"))
  declaration <- data.frame(Level = c("Accuracy", "Content"), From = 1, To = 2, Group = "first")
  fit <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score", model = "PCM",
    step_facet = "Criterion", step_constraints = declaration)
  expect_identical(fit$steps$ScaleLevel, rep(c("Accuracy", "Content"), each = 3L))
  expect_identical(fit$steps$StepIndex, rep(1:3, 2L))
  expect_equal(fit$steps$SandwichSE, sqrt(pmax(0, diag(fit$step_covariance_sandwich))))
  expect_identical(fit$package_version, as.character(getNamespaceVersion("mfrmr")))
  shared <- fit$steps[fit$steps$StepIndex == 1L, ]
  expect_equal(shared$Estimate[1], shared$Estimate[2], tolerance = 1e-10)
  expect_equal(shared$ModelSE[1], shared$ModelSE[2], tolerance = 1e-10)
  expect_true(all(is.finite(shared$ModelSE)))
  restored <- unserialize(serialize(fit, NULL))
  expect_equal(predict(restored, type = "probs"), predict(fit, type = "probs"))
  expect_equal(confint(restored, component = "steps"), confint(fit, component = "steps"))
  declaration$Value <- c(-.7, NA)
  fixed <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score", model = "PCM",
    step_facet = "Criterion", step_constraints = declaration)
  shared <- fixed$steps[fixed$steps$StepIndex == 1L, ]
  expect_equal(shared$Estimate, rep(-.7, 2), tolerance = 1e-10)
  ci <- confint(fixed, component = "steps")
  expect_true(all(is.na(ci[fixed$steps$StepIndex == 1L, ])))
  free <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score", model = "PCM", step_facet = "Criterion")
  comparison <- anova(fit, free, nested = TRUE)
  expect_true(nrow(comparison$lrt) == 1L)
})

test_that("contradictory step declarations fail before fitting", {
  ratings <- load_mfrmr_data("example_core")
  fixed <- data.frame(Level = "shared", From = 1:3, To = 2:4, Value = c(-1, 0, 2))
  for (method in c("MML", "JML")) expect_error(fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
    method = method, step_constraints = fixed), "sum.to.zero|inconsistent|incompatible")
  expect_error(fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
    step_constraints = fixed[c(1, 1), ]), "once|duplicate")
})

test_that("automatic quadrature checks person posteriors with all calibration parameters fixed", {
  d <- expand.grid(Person = 1:8, Task = c("A", "B"), stringsAsFactors = FALSE)
  d$Rater <- c(rep(c("R1", "R2"), 4), rep(c("R2", "R1"), 4))
  d$Score <- c(0:3, 3:0, 0, 2, 1, 3, 2, 3, 0, 1)
  a <- data.frame(Facet = rep(c("Rater", "Task"), each = 2),
                  Level = c("R1", "R2", "A", "B"), Anchor = c(-.5, .5, -.3, .3))
  s <- data.frame(Level = rep(c("A", "B"), each = 3), From = 0:2, To = 1:3,
                  Value = c(-1, 0, 1, -2, .5, 1.5))
  expect_warning(f <- fit_mfrm(d, "Person", c("Rater", "Task"), "Score", "PCM",
    step_facet = "Task", anchors = a, step_constraints = s, population_sd = 1),
    class = "mfrm_fixed_population_warning")
  expect_length(f$xi, 0L)
  expect_true(f$quadrature_check$stable)
  expect_true(all(is.finite(f$quadrature_check$differences)))
  expect_true(all(is.finite(confint(f, component = "person"))))
  expect_true(all(is.na(confint(f, component = "steps"))))
  batch <- .mfrm_refine_quadrature_batch(list(f, f))
  expect_true(all(vapply(batch, function(b) b$readiness$ready, logical(1))))
  for (field in c("EAP", "PosteriorSD")) {
    shifted <- f
    shifted$person[[field]][1] <- shifted$person[[field]][1] + .01
    check <- .mfrm_eval_quad_step(f, shifted, 31L, 63L, FALSE)
    expect_false(check$quadrature_check$stable)
  }
  broken <- f
  broken$person$PosteriorSD[1] <- NA_real_
  expect_false(.mfrm_eval_quad_step(f, broken, 31L, 63L, FALSE)$quadrature_check$stable)
  broken <- f
  broken$xi_covariance_model <- NULL
  expect_false(.mfrm_eval_quad_step(f, broken, 31L, 63L, FALSE)$quadrature_check$stable)
})
