test_that("refits preserve the interaction objective and the recorded policy", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  for (policy in c("regularized", "observed_cells")) {
    f <- fit_mfrm(d, "Person", score = "Score", formula = ~ Rater + Criterion + Rater:Criterion,
                  spec = list(interaction_policy = policy))
    u <- update(unserialize(serialize(f, NULL)))
    expect_identical(u$control$interaction_policy, policy)
    expect_equal(u$control$interaction_l2_pen, if (policy == "regularized") .25 else 0)
    expect_identical(u$provenance, f$provenance)
    expect_identical(u$interactions, f$interactions)
    expect_identical(u$person, f$person)
  }
  sparse <- subset(d, !(Rater == "R01" & Criterion == "Accuracy" & Person != "P001"))
  f <- fit_mfrm(sparse, "Person", fs, "Score", facet_interactions = list(fs),
                spec = list(interaction_policy = "regularized"))
  u <- update(unserialize(serialize(f, NULL)))
  expect_true(f$readiness$ready)
  expect_equal(u$control$interaction_l2_pen, .25)
  expect_identical(u$readiness, f$readiness)
  expect_identical(u$person, f$person)
  expect_identical(vcov(u), vcov(f))
  sp <- list(method = "JML", facet_interactions = list(fs), interaction_policy = "regularized")
  wf <- step_mfrm_measure(mfrm_workflow(d, "Person", fs, "Score"), spec = sp,
                          control = list(interaction_prior_sd = .5))
  ref <- fit_mfrm(d, "Person", fs, "Score", spec = sp,
                  control = list(interaction_prior_sd = .5, maxit = 500L))
  call <- update(wf, control = list(maxit = 500L), evaluate = FALSE)
  u <- eval(call)$fit
  expect_equal(u$control$interaction_l2_pen, 4)
  expect_identical(u$control, ref$control)
  expect_identical(u$xi, ref$xi)
  expect_identical(u$provenance, ref$provenance)
})

test_that("an older refit with a lost interaction penalty cannot be reused", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  old <- fit_mfrm(d, "Person", fs, "Score", facet_interactions = list(fs),
                  spec = list(interaction_policy = "regularized"))
  # An old update() signed the changed controls along with the original design.
  old$control$interaction_policy <- "strict"
  old$control$interaction_l2_pen <- 0
  old$provenance$effective_control <- old$control
  old$refit_signature <- mfrmr:::.mfrm_refit_signature(old)
  expect_error(update(old), "interaction policy", class = "mfrm_refit_unavailable")
  expect_error(summary(old), "interaction policy", class = "mfrm_refit_unavailable")
})

test_that("population and discrimination options require a compatible estimator and model", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  verify <- function(opts, pattern) {
    expect_error(fit_mfrm(d, "Person", fs, "Score", spec = opts), pattern)
    expect_error(do.call(mfrm_batch_fit, c(list(list(d), "Person", fs, "Score"), opts)), pattern)
    expect_error(do.call(mfrm_batch_fit, c(list(d, "Person", fs, "Score",
      score_matrix = matrix(d$Score, ncol = 1L), on_error = "record"), opts)), pattern)
  }
  for (opt in list(list(population_sd = .3), list(population_formula = ~ 1),
                   list(person_id = "Person"), list(person_data = unique(d["Person"])))) {
    for (m in c("JML", "JML_jeffreys", "CML")) verify(c(list(method = m), opt), "MML")
  }
  for (opt in list(list(slope_facet = "Rater"), list(slope_reference = "Rater"),
                   list(slope_type = "ability_only"))) {
    verify(opt, "GPCM")
    verify(c(list(model = "PCM", step_facet = "Criterion"), opt), "GPCM")
  }
  expect_error(fit_mfrm(d, "Person", fs, "Score", method = "CML", population_sd = .3), "MML")
  expect_error(step_mfrm_measure(mfrm_workflow(d, "Person", fs, "Score"),
                                 spec = list(slope_facet = "Typo")), "GPCM")
})
