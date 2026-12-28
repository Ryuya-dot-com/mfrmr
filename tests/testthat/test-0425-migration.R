test_that("a missing repeat policy does not certify duplicate calibration rows", {
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  fit <- function(data, policy = "review") {
    fit_mfrm(data, "Person", facets, "Score", method = "JML", repeated_ratings = policy)
  }
  old <- function(x) {
    x$encoding[c("repeated_ratings", "duplicate_rows")] <- NULL
    x
  }
  plain <- fit(d)
  expect_identical(confint(old(plain), "person"), confint(plain, "person"))
  skip <- d[1, ]
  skip$Score <- NA
  expect_true(glance(old(suppressWarnings(fit(rbind(d, skip)))))$inference_ready)
  both <- rbind(d, d[1, ])
  independent <- fit(both, "independent")
  expect_true(glance(independent)$inference_ready)
  expect_warning(review <- fit(both), "Repeated person-facet")
  expect_false(glance(review)$inference_ready)
  saved <- old(independent)
  for (fun in list(summary, glance, confint, vcov, predict, tidy,
                   function(x) mfrm_contrasts(x, c(R01 = 1, R02 = -1), "Rater")))
    expect_error(fun(saved), class = "mfrm_refit_unavailable")
  saved$encoding$repeated_ratings <- "review"
  expect_error(summary(saved), "Repeated rating cells")
})

test_that("lost diagnostic settings keep recovery instructions, never decisions", {
  w <- mfrm_workflow(load_mfrmr_data("example_core"), "Person",
                     c("Rater", "Criterion"), "Score") |>
    step_mfrm_measure(method = "JML") |>
    step_mfrm_diagnose(cut_scores = list(fair = 2.5))
  old <- w
  old$diagnostics$fit_method <- NULL
  old$diagnostics$raters$FitBasis <- old$diagnostics$measures$FitBasis <- NULL
  old$diagnostics$fit_rules$Basis <- old$diagnostics$fit_settings$Basis <- NULL
  expect_warning(s <- summary(old), "Saved screening")
  expect_null(s$decisions)
  expect_identical(s$migration$action, "rediagnose")
  expect_equal(s$migration$cut_scores, 2.5)
  expect_warning(txt <- render_mfrm_report(old, include_rater_cards = FALSE), "Saved screening")
  expect_match(txt, "step_mfrm_diagnose", fixed = TRUE)
  expect_true(is.na(suppressWarnings(glance(old))$flagged_raters))
  again <- step_mfrm_diagnose(old, cut_scores = list(fair = 2.5))
  expect_identical(summary(again)$decisions, summary(w)$decisions)
  expect_identical(summary(again)$migration$action, "read")
})

test_that("EAP quadrature recovery distinguishes partial and complete holds", {
  f <- fit_mfrm(load_mfrmr_data("example_core"), "Person", c("Rater", "Criterion"), "Score",
                control = list(mml_integration = "adaptive", quad_points = 5L))
  pending <- .mfrm_person_quadrature_blocked(f)
  expect_true(any(pending) && any(!pending))
  expect_identical(glance(f)$person_interval_status, "review")
  expect_match(glance(f)$person_interval_reason, "person_quadrature_not_verified")
  expect_identical(is.na(unname(confint(f, "person")[, 1])), pending)
  expect_true(is.na(f$population$eap_reliability))
  f$person_quadrature_check <- f$person_intervals <- NULL
  f$population$eap_reliability <- .97
  for (x in list(f, mfrm_workflow(load_mfrmr_data("example_core"), "Person", c("Rater", "Criterion"), "Score", fit = f))) {
    g <- glance(x)
    expect_true(g$inference_ready)
    expect_identical(g$person_interval_status, "withheld")
    expect_true(is.na(g$eap_reliability))
    expect_identical(summary(x)$migration$action, "refit")
  }
  expect_true(is.na(summary(f)$population$eap_reliability))
  expect_true(all(is.finite(confint(f, "facets"))))
  f$control$quad_points <- NULL
  expect_identical(summary(f)$migration$action, "recover_specification")
})
