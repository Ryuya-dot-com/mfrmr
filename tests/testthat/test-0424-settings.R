test_that("nested measurement settings survive both workflow entries and refitting", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  d$w <- as.integer(seq_len(nrow(d)) > 12L)
  a <- data.frame(Facet = "Rater", Level = "R01", Anchor = .5)
  sp <- list(method = "CML", model = "PCM", step_facet = "Criterion", weight = "w",
             anchors = a, rating_min = 1, rating_max = 4)
  opts <- list(spec = sp, control = list(warn_connectivity = FALSE))
  ref <- suppressWarnings(fit_mfrm(d, "Person", fs, "Score", "PCM", "CML", "Criterion",
                                    weight = "w", rating_min = 1, rating_max = 4,
                                    anchors = a, warn_connectivity = FALSE))
  wf <- mfrm_workflow(d, "Person", fs, "Score")
  staged <- suppressWarnings(do.call(step_mfrm_measure, c(list(wf), opts)))
  notes <- character()
  full <- withCallingHandlers(mfrm_analysis(d, "Person", fs, "Score", measure = opts),
    warning = function(w) {
      notes <<- c(notes, conditionMessage(w))
      invokeRestart("muffleWarning")
    })
  expect_true(any(grepl("companion G-Study ran unweighted", notes)))
  expect_identical(staged$spec$rating_min, 1)
  expect_equal(staged$spec$rating_max, 4)
  for (w in list(staged, full, update(unserialize(serialize(full, NULL))))) {
    expect_identical(w$spec$method, "CML")
    expect_identical(w$spec$model, "PCM")
    expect_identical(w$spec$step_facet, "Criterion")
    expect_identical(w$fit$encoding$retained_rows, which(d$w > 0))
    expect_false(w$fit$provenance$specification$warn_connectivity)
    expect_equal(w$fit$facets, ref$facets)
    expect_equal(w$fit$steps, ref$steps)
    expect_equal(w$fit$loglik, ref$loglik)
    expect_equal(w$fit$person, ref$person)
  }
})

test_that("person scoring, estimator-specific controls and benchmark settings are resolved before use", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  wf <- mfrm_workflow(d, "Person", fs, "Score")
  ref <- fit_mfrm(d, "Person", fs, "Score", person_score = "WLE")
  for (w in list(step_mfrm_measure(wf, control = list(person_score = "WLE")),
                 mfrm_analysis(d, "Person", fs, "Score", measure = list(control = list(person_score = "WLE"))))) {
    expect_identical(w$fit$score_method, "WLE")
    expect_equal(w$fit$person, ref$person)
  }
  mixed <- suppressWarnings(step_mfrm_measure(wf, spec = list(method = "CML", population_sd = .8),
    control = list(quad_points = 21L, mml_integration = "fixed"), compare_methods = "MML"))
  expect_identical(mixed$method_comparison$Method, c("CML", "MML"))
  expect_equal(mixed$method_comparison$FixedSD, c(NA_real_, .8))
  expect_equal(mixed$method_comparison$Quadrature[2], 21)
  preset <- step_mfrm_measure(wf, spec = list(method = "JMLE"), control = list(facets_compat = TRUE))
  expect_equal(preset$fit$control$xtreme, .3)
  penalized <- step_mfrm_measure(wf, method = "JML", control = list(jml_penalty = "jeffreys"))
  expect_identical(penalized$spec$method, "JML_jeffreys")
  pair <- step_mfrm_measure(wf, spec = list(method = "JML"), control = list(jml_penalty = "jeffreys"),
                            compare_methods = "JML")$method_comparison
  expect_identical(pair$Method, c("JML_jeffreys", "JML"))
  expect_gt(pair$PersonMAD[2], 0)
  expect_error(step_mfrm_measure(wf, method = "CML", control = list(person_score = "EAP")), "no ability prior")
  expect_error(fit_mfrm(d, "Person", fs, "Score", method = "JML", person_score = "WLE"), "joint estimates")
  expect_error(fit_mfrm(d, "Person", fs, "Score", control = list(jml_penalty = "jeffreys")), "only available")
  expect_error(mfrm_batch_fit(d, "Person", fs, "Score", score_matrix = matrix(d$Score, ncol = 1),
                              method = "CML", person_score = "EAP"), "no ability prior")
  mixed <- step_mfrm_measure(wf, method = "CML", control = list(person_score = "EAP"),
                             compare_methods = "MML")
  expect_identical(mixed$method_comparison$ScoreMethod, c("WLE", "EAP"))
})

test_that("contradictory or repeated declarations stop before calibration", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  wf <- mfrm_workflow(d, "Person", fs, "Score", rating_min = 1)
  expect_error(mfrm_analysis(d, "Person", fs, "Score", cut_scores = NULL,
                             diagnose = list(cut_scores = list(fair = 2.5))), "both.*cut_scores")
  expect_error(mfrm_analysis(d, "Person", fs, "Score", dff_group = NULL,
                             diagnose = list(dff_group = "Group")), "both.*dff_group")
  expect_error(fit_mfrm(d, method = "CML", spec = list(method = "MML")), "once.*method")
  expect_error(fit_mfrm(d, person_score = "WLE", control = list(person_score = "WLE")), "once.*person_score")
  expect_error(step_mfrm_measure(wf, spec = list(rating_min = 0)), "once.*rating_min")
  expect_error(step_mfrm_measure(wf, spec = list(score = "Other")), "once.*score")
  expect_error(mfrm_analysis(d, "Person", fs, "Score", step_facet = NULL,
    measure = list(spec = list(step_facet = "Rater"))), "once.*step_facet")
  expect_error(mfrm_analysis(d, "Person", fs, "Score", measure = list(
    control = list(person_score = "WLE"), person_score = "EAP")), "once.*person_score")
  expect_error(describe_mfrm_data(d, "Person", fs, "Score", weight = NULL, spec = list(weight = "W")),
               "once.*weight")
  expect_error(describe_mfrm_data(d, "Person", fs, "Score", keep_original = TRUE,
    spec = list(category_policy = "collapse")), "conflict")
})
