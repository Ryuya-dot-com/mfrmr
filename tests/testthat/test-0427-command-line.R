test_that("R compares nested models on the same ratings and checks estimator sensitivity separately", {
  ratings <- load_mfrmr_data("example_core")
  rsm <- function(method) {
    fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
             model = "RSM", method = method, rating_min = 1, rating_max = 4)
  }
  pcm <- function(data) {
    fit_mfrm(data, "Person", c("Rater", "Criterion"), "Score",
             model = "PCM", step_facet = "Criterion", method = "MML",
             rating_min = 1, rating_max = 4)
  }
  fits <- list(MML = rsm("MML"), JML = rsm("JML"), CML = rsm("CML"))
  alternative <- pcm(ratings)
  models <- compare_mfrm(fits$MML, alternative, labels = c("RSM", "PCM"), nested = TRUE)
  expect_true(models$comparison_basis$ic_comparable)
  expect_identical(models$comparison_basis$lrt_status, "computed")
  expect_equal(models$table$N, rep(nrow(ratings), 2L))
  expect_equal(models$table$BIC_N, rep(length(unique(ratings$Person)), 2L))
  expect_equal(models$lrt$df, 6)
  expect_equal(models$lrt$ChiSq, 2 * diff(c(logLik(fits$MML), logLik(alternative))))
  expect_equal(models$table$DeltaAIC[2], 0)
  expect_equal(models$table$DeltaBIC[1], 0)

  # Matching row counts cannot make changed scores or different likelihoods comparable.
  changed <- ratings
  changed$Score[1] <- changed$Score[1] %% 4L + 1L
  for (other in list(pcm(changed), fits$CML)) {
    expect_warning(blocked <- compare_mfrm(fits$MML, other, nested = TRUE), "Nested LRT")
    expect_false(blocked$comparison_basis$ic_comparable)
    expect_true(all(is.na(blocked$table[c("DeltaAIC", "DeltaBIC")])))
    expect_identical(blocked$comparison_basis$lrt_status, "ineligible")
    expect_null(blocked$lrt)
  }

  pair <- list(R04_minus_R01 = c(R04 = 1, R01 = -1))
  gaps <- lapply(fits, mfrm_contrasts, contrasts = pair, facet = "Rater")
  for (m in names(fits)) {
    fit <- fits[[m]]
    expect_identical(glance(fit)$method, m)
    gap <- summary(gaps[[m]])
    beta <- coef(fit, "facets")
    V <- vcov(fit, facet = "Rater")
    expect_identical(gap$Status, "provided")
    expect_equal(gap$Estimate, unname(beta["Rater:R04"] - beta["Rater:R01"]))
    expect_equal(gap$SE^2, V["R04", "R04"] + V["R01", "R01"] - 2 * V["R04", "R01"])
    expect_gt(gap$Lower, 0)
  }
  decisions <- vapply(c(.20, .30, .80), function(tol) {
    summary(gaps$MML, tolerance = tol)$Decision
  }, "")
  expect_identical(decisions, c("review", "hold", "equivalent"))
})

test_that("the downloaded R script supplies the baseline and ratings for follow-up fits", {
  skip_if_not_installed("shiny", minimum_version = "1.7.0")
  shiny::testServer(mfrmr_viewer(run = FALSE)$serverFuncSource(), {
    session$setInputs(source = "sample", example = "core", person = "Person", score = "Score",
                      facets = c("Rater", "Criterion"), lo = 1, hi = 4, model = "RSM", method = "MML")
    session$setInputs(fit_example = 1L)
    saved <- new.env(parent = baseenv())
    invisible(utils::capture.output(sys.source(output$script, saved)))
    expect_equal(tidy(saved$fit), current()$facets)
    pcm <- fit_mfrm(saved$ratings, "Person", c("Rater", "Criterion"), "Score",
                    model = "PCM", step_facet = "Criterion", method = "MML",
                    rating_min = 1, rating_max = 4)
    models <- compare_mfrm(saved$fit, pcm, nested = TRUE)
    expect_identical(models$comparison_basis$lrt_status, "computed")
    cml <- fit_mfrm(saved$ratings, "Person", c("Rater", "Criterion"), "Score",
                    model = "RSM", method = "CML", rating_min = 1, rating_max = 4)
    pair <- list(R04_minus_R01 = c(R04 = 1, R01 = -1))
    gaps <- lapply(list(saved$fit, cml), mfrm_contrasts, contrasts = pair, facet = "Rater")
    expect_true(all(vapply(gaps, function(x) summary(x)$Status == "provided", logical(1))))
  })
})
