test_that("known-parameter simulation assigns rubric labels after one draw per row", {
  draw <- simulate_mfrm_ratings
  grades <- c(.25, .5, 1, 2.25)
  u <- c(a = 0, b = .25, c = .5, d = .75, e = 1)
  withr::local_seed(54122416L)
  before <- .Random.seed
  expect_error(draw(0, 0, rating_levels = grades), "one more grade")
  expect_error(draw(0, 0, rating_levels = c(1, .5)), "increasing")
  expect_error(draw(0, 0, rating_min = 0, rating_levels = c(1, 2)), "rating_min")
  expect_identical(draw(rep(0, 5), rep(0, 3), uniforms = u, rating_levels = grades),
                   setNames(grades[c(1, 2, 3, 4, 4)], names(u)))
  expect_identical(draw(numeric(), matrix(numeric(), 0, 3), rating_levels = grades), numeric())
  expect_identical(.Random.seed, before)
  eta <- seq(-2, 2, length.out = 120L)
  steps <- outer(rep(c(.5, 1), 60L), -1:1)
  marks <- draw(eta, steps, rating_levels = grades)
  after <- .Random.seed
  set.seed(54122416L)
  codes <- draw(eta, steps)
  expect_identical(marks, grades[codes + 1L])
  expect_identical(.Random.seed, after)
})

test_that("drift separates ordered category indices from the original grade scale", {
  d <- load_mfrmr_data("example_core")
  d$Wave <- 1L + (as.integer(factor(d$Person)) + as.integer(factor(d$Criterion))) %% 3L
  grades <- c(0.25, 0.5, 1, 2.25)
  x <- transform(d, Score = grades[Score])
  fit <- function(data, ...) fit_mfrm_drift(data, "Person", "Rater", "Wave", "Score",
    facets = "Criterion", model = "RSM", drift_mode = "independent", ...)
  a <- fit(d, score_levels = 1:4)
  b <- fit(x, rating_levels = grades)
  expect_equal(a$severity_table, b$severity_table)
  expect_equal(a$person_table$ThetaEAP, b$person_table$ThetaEAP)
  expect_equal(b$person_table$MeanScore,
               as.numeric(tapply(x$Score, x$Person, mean)[b$person_table$Person]))
  expect_equal(b$step_table$FromCategory, grades[-4L])
  p <- predict(b, x[1:8, ], type = "probabilities")
  expect_identical(colnames(p), as.character(grades))
  expect_equal(unname(p), unname(predict(a, d[1:8, ], type = "probabilities")))
  expect_equal(predict(b, x[1:8, ])$ExpectedScore, as.numeric(p %*% grades))
  expect_equal(predict(b)$FairM, b$person_table$FairM_Wave1)
  expect_output(print(b), "0.25..2.25", fixed = TRUE)
  expect_error(fit(x, rating_levels = grades, score_levels = 1:4), "only one")
  expect_error(fit(transform(x, Score = replace(Score, 1L, 1.25)), rating_levels = grades), "row 1")
  expect_error(AIC(a, b), "same ratings")
  b$input$score_levels <- 0:3
  expect_error(predict(b), "rating_levels")
})

test_that("a testlet rubric governs prediction, frozen scoring and every batch column", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  grades <- c(0.25, 0.5, 1, 2.25)
  x <- transform(d, Score = grades[Score])
  fit <- function(data, ...) fit_mfrm_testlet(data, testlet = "Rater",
    facets = fs, fixed_testlet_variance = 0, ...)
  a <- fit(d)
  b <- fit(x, rating_levels = grades)
  expect_equal(b$prep$retained_data$Score, d$Score - 1L)
  expect_equal(b$prep$rating_levels, grades)
  expect_identical(b$rating_levels, b$prep$rating_levels)
  expect_equal(b$loglik, a$loglik)
  expect_equal(b$person$Estimate, a$person$Estimate)
  expect_equal(b$steps$ToCategory, grades[-1L])
  p <- fitted(b, "probs")
  expect_equal(unname(p), unname(fitted(a, "probs")))
  expect_identical(colnames(p), as.character(grades))
  expect_equal(fitted(b), as.numeric(p %*% grades))
  expect_equal(residuals(b), x$Score - fitted(b))
  expect_equal(predict(b)$Estimate, b$person$FairM)
  expect_output(print(b), "0.25..2.25", fixed = TRUE)
  i <- 1:32
  new <- x[i, ]
  expect_equal(predict(b, new, type = "person"), predict(a, d[i, ], type = "person"))
  expect_equal(predict(b, new, type = "log_predictive"), predict(a, d[i, ], type = "log_predictive"))
  expect_equal(predict(b, new, type = "decision", cut_scores = 0),
               predict(a, d[i, ], type = "decision", cut_scores = 0))
  bundle <- mfrm_calibration_bundle(b, "declared-grades")
  expect_identical(bundle$format_version, 3L)
  expect_equal(score_mfrm_bundle(bundle, new)$scores,
               score_mfrm_bundle(mfrm_calibration_bundle(a, "integer"), d[i, ])$scores)
  expect_error(predict(b, transform(new, Score = 1.25), type = "person"), "rating_levels")
  expect_error(fit(x, rating_min = 0, rating_levels = grades), "rating_min")
  expect_error(anova(a, b), "same retained")
  regular <- fit_mfrm(x, "Person", fs, "Score", rating_levels = grades)
  expect_equal(anova(regular, b)$LogLik, c(regular$loglik, b$loglik))
  expect_identical(check_mfrm_testlet_design(x, testlet = "Rater", facets = fs,
    rating_levels = grades)$rows, check_mfrm_testlet_design(d, testlet = "Rater", facets = fs)$rows)

  bad <- replace(x$Score, 1L, 1.25)
  batch <- mfrm_testlet_batch_fit(x, cbind(bad = bad, ok = x$Score), testlet = "Rater",
    facets = fs, rating_levels = grades, fixed_testlet_variance = 0, on_error = "record")
  expect_identical(attr(batch, "status")$FailedStage, c("input", NA))
  expect_equal(batch$ok$person, b$person)
  expect_equal(batch$ok$prep$rating_levels, grades)
  b$prep$rating_levels <- NULL
  expect_error(predict(b), "rating_levels")
})
