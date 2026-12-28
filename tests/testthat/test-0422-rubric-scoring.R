test_that("frozen and direct scoring apply the original grading rule once", {
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  labels <- seq(1, 2.5, by = .5)
  grades <- transform(d, Score = labels[Score])
  f <- fit_mfrm(grades, "Person", facets, "Score", rating_levels = labels, missing_codes = 0)
  ref <- fit_mfrm(d, "Person", facets, "Score")
  b <- unserialize(serialize(mfrm_calibration_bundle(f, "half"), NULL))
  expect_identical(b$format_version, 3L)
  expect_identical(b$parameters$encoding$rating_levels, labels)
  expect_identical(mfrm_calibration_bundle(ref, "integer")$format_version, 2L)
  expect_equal(score_mfrm_bundle(b, grades)$manifest[["scoring_retained_sha256"]],
               b$manifest[["calibration_retained_sha256"]])
  take <- d$Person %in% c("P001", "P002")
  nd <- grades[take, ]
  nd$Score <- as.character(nd$Score)
  nd$Score[1] <- "0.0"
  expect_true(any(nd$Score == "1"))
  z <- score_mfrm_bundle(b, nd, "Rater", cut_scores = 0)
  expected <- score_mfrm_bundle(mfrm_calibration_bundle(ref, "integer"),
                                d[take, ][-1, ], "Rater", cut_scores = 0)
  expect_equal(z$scores, expected$scores)
  expect_equal(z$influence, expected$influence)
  expect_equal(z$row_events$InputRow, 1L)
  expect_identical(z$row_events$Reason, "missing_code")
  expect_identical(predict(f, nd, type = "wle"), predict(b, nd))
  text_grades <- transform(nd, Score = factor(Score, levels = rev(unique(Score))))
  expect_identical(predict(f, text_grades, type = "wle"), predict(b, text_grades))
  expect_identical(predict(b, text_grades), predict(b, nd))
  pending <- transform(nd[1, ], Person = "pending")
  expect_identical(predict(f, pending, type = "wle")$Status, "no_usable_ratings")
  expect_error(predict(b, transform(nd, Score = 1.51)), "outside")
  bad <- b
  bad$parameters$encoding$rating_levels[1] <- .5
  expect_error(predict(bad, nd), "SHA-256")

  expect_equal(fitted(f), .5 + .5 * fitted(ref))
  expect_equal(residuals(f), .5 * residuals(ref))
  expect_equal(residuals(f, type = "pearson"), residuals(ref, type = "pearson"))
  expect_equal(predict(f, se.fit = TRUE)$se.fit, .5 * predict(ref, se.fit = TRUE)$se.fit)
  for (mode in c("conditional", "population")) {
    s <- simulate(f, nsim = 2, seed = 97, ability = mode)
    control <- simulate(ref, nsim = 2, seed = 97, ability = mode)
    expect_equal(as.matrix(s), .5 + .5 * as.matrix(control))
  }
  a <- unique(d[d$Rater == "R01", facets])
  classify <- function(fit) classification_table(fit, a, theta = c(-1, 0, 1),
      additional_plan = transform(a, Rater = "R04"))
  cmp <- classify(f)
  expect_equal(cmp$calibration$score_map$ObservedScore, labels)
  expect_equal(cmp$additional$initial_decisions$RawSum, seq(4, 10, by = .5))
  expect_equal(cmp$additional$combined_decisions$RawSum, seq(8, 20, by = .5))
  expect_equal(cmp$additional$by_theta, classify(ref)$additional$by_theta)
  # Both types of simulated refit must consume the generated grades once.
  pca <- function(fit) {
    expect_warning(z <- diagnose_mfrm(fit, "overall", pca_reps = 2L, pca_seed = 8L), "at least 2000")
    z$pca_reference$replicates
  }
  pc <- pca(f)
  expect_true(all(is.finite(pc$Eigenvalue)))
  expect_equal(pc, pca(ref))
  boot <- function(fit) {
    expect_warning(z <- classification_table(fit, a, theta = c(-1, 0, 1), theta_weights = c(1, 2, 1),
      additional_plan = transform(a, Rater = "R04"), calibration_reps = 2L, calibration_seed = 8L),
      "4000 usable")
    z$additional$calibration$replicates
  }
  draws <- boot(f)
  expect_true(all(is.finite(draws$ErrorReduction)))
  expect_equal(draws, boot(ref))
})

test_that("uneven labels use probability weighted grades and their derivatives", {
  d <- load_mfrmr_data("example_core")
  labels <- c(.25, 1, 1.25, 3)
  d$Score <- labels[d$Score]
  facets <- c("Rater", "Criterion")
  anchors <- do.call(rbind, lapply(facets, function(nm)
    data.frame(Facet = nm, Level = unique(d[[nm]]), Anchor = 0)))
  f <- fit_mfrm(d, "Person", facets, "Score", anchors = anchors, rating_levels = labels)
  nd <- data.frame(theta = c(-1, 0, 1), Rater = d$Rater[1], Criterion = d$Criterion[1])
  p <- predict(f, nd, type = "probs")
  y <- predict(f, nd, se.fit = TRUE)
  expect_identical(colnames(p), as.character(labels))
  expect_equal(y$fit, as.vector(p %*% labels))
  expect_equal(residuals(f), d$Score - fitted(f))
  # Independent central differences with fixed facets and fixed abilities.
  mean_grade <- function(steps) {
    w <- exp(sweep(outer(nd$theta, 0:3), 2L, c(0, cumsum(steps)), "-"))
    as.vector(w %*% labels) / rowSums(w)
  }
  steps <- f$steps$Estimate
  grad <- vapply(1:3, function(i) {
    h <- diag(3)[, i] * 1e-5
    (mean_grade(steps + h) - mean_grade(steps - h)) / 2e-5
  }, numeric(3))
  V <- vcov(f, component = "steps", se_type = "model")
  expect_equal(y$fit, mean_grade(steps))
  expect_equal(y$se.fit, sqrt(rowSums((grad %*% V) * grad)), tolerance = 1e-8)
  # All calibrated locations are zero. Use the same latent item probabilities
  # for the 16 cells and independently differentiate the expected grade.
  plan <- mfrm_plan_comparison(f, cut = nd$theta, theta_range = c(-1, 1), theta_points = 3L)
  expected <- mean_grade(steps)
  info <- 16 * (as.vector(p %*% (0:3)^2) - as.vector(p %*% (0:3))^2)
  nd$theta <- nd$theta + 1e-5
  plus <- mean_grade(steps)
  nd$theta <- nd$theta - 2e-5
  minus <- mean_grade(steps)
  expect_equal(plan$curves$ExpectedScore, 16 * expected)
  expect_equal(plan$comparison$ExpectedAverage, expected)
  expect_equal(plan$comparison$Information, info)
  expect_equal(plan$comparison$ExpectedAverageSE, (plus - minus) / (2e-5 * sqrt(info)), tolerance = 1e-8)
  g <- mfrm_g_study(d, scores = "Score", person = "Person", facets = facets, method = "urgenova")
  ds <- mfrm_d_study(g, design_grid = data.frame(Rater = 4, Criterion = 4))
  for (metric in c("G", "Phi", "RelSEM", "AbsSEM"))
    expect_equal(plan$comparison[[metric]], rep(ds[[metric]], 3L))
  a <- unique(d[d$Rater == "R01", facets])
  cls <- classification_table(f, a, theta = 0, score_cuts = 5,
      additional_plan = transform(a, Rater = "R04"), combined_score_cuts = 10)
  expect_true(all(is.na(cls$additional$combined_decisions$RawSum)))
  expect_match(paste(cls$notes, collapse = " "), "RawSum")
})

test_that("local bias reports original grades while retaining index corrections", {
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  fit <- function(labels) fit_mfrm(transform(d, Score = labels[Score]), "Person",
      facets, "Score", rating_levels = labels, bias_facets = facets)
  labels <- c(.5, 1, 1.5, 4)
  f <- fit(labels)
  z <- estimate_bias(f)$table
  rows <- d$Rater == "R01" & d$Criterion == "Accuracy"
  cell <- z[z$LevelA == "R01" & z$LevelB == "Accuracy", ]
  expected <- sum(predict(f, type = "probs")[rows, ] %*% labels)
  expect_equal(cell$ObservedIndexSum, 72)
  expect_equal(cell$ObsScore, 80)
  expect_equal(cell$ExpScore, expected)
  expect_equal(cell$ObsExpAvg, (80 - expected) / sum(rows))
  expect_equal(cell$MinPossibleScore, .5 * sum(rows))
  expect_equal(cell$MaxPossibleScore, 4 * sum(rows))
  fields <- c("ObsScore", "ExpScore", "ObsExpAvg", "ObservedIndexSum", "ExpectedIndexSum")
  expect_equal(f$local_bias[fields], z[fields])

  d$Score[rows] <- 1L
  uneven <- estimate_bias(fit(labels))
  even <- estimate_bias(fit(seq(1, 2.5, .5)))
  i <- uneven$table$Endpoint == "minimum"
  expect_equal(uneven$table$IndexAdjustment[i], .3)
  expect_true(is.na(uneven$table$AdjustedScore[i]))
  expect_equal(even$table$ScoreAdjustment[i], .15)
  expect_equal(even$table$AdjustedScore[i], 48.15)
  expect_equal(uneven$table$BiasSize, even$table$BiasSize)
  expect_equal(uneven$table$BiasSE, even$table$BiasSE)
  expect_equal(uneven$pairwise$Contrast, even$pairwise$Contrast)
  expect_equal(uneven$pairwise$IndexAdjustment1, 2 * even$pairwise$ScoreAdjustment1)
})
