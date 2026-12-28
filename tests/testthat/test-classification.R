# Independent enumeration uses the model equation and complete response
# patterns, not the production probability kernel or convolution.
classification_patterns <- function(theta, offsets, cumulative) {
  k <- seq_len(ncol(cumulative)) - 1L
  patterns <- as.matrix(expand.grid(rep(list(k), length(offsets))))
  prob <- apply(patterns, 1, function(y) prod(vapply(seq_along(y), function(j) {
    numerator <- exp(y[j] * (theta + offsets[j]) - cumulative[j, y[j] + 1L])
    numerator / sum(exp(k * (theta + offsets[j]) - cumulative[j, ]))
  }, 0)))
  list(patterns = patterns, probability = prob, sum = rowSums(patterns))
}

classification_fixture <- function() {
  readRDS(test_path("fixtures", "ordinary-score-integration.rds"))$fits
}

test_that("classification identifies default assignments and distinct decision scales", {
  d <- load_mfrmr_data("example_operational")
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score")
  expect_message(a <- classification_table(f, cut_scores = 0, theta = .5),
                 "18 distinct rating cells per person.*5 to 6.*sum cuts.*27")
  expect_message(b <- classification_table(f, cut_scores = 1, theta = .5), "logit")
  expect_identical(a$settings$plan_source, "unique_observed_cells")
  expect_identical(a$settings$score_cut_source, "equal_spacing")
  expect_equal(a$cuts$ScoreCut, b$cuts$ScoreCut)
  expect_equal(b$cuts$OperationalAbilityCut, 1)
  expect_gt(b$cuts$ExpectedSumAtTrueCut, a$cuts$ExpectedSumAtTrueCut)
  expect_no_message(explicit <- classification_table(f, a$rating_plan, list(logit = 0), 27, theta = .5))
  expect_equal(a$probabilities, explicit$probabilities)
  expect_identical(explicit$settings$score_cut_source, "supplied")
  plan <- d[d$Person == "P002", c("Rater", "Criterion")]
  expect_no_message(six <- classification_table(f, plan, list(logit = 1), 9, theta = .5))
  expect_equal(six$settings$ratings_per_person, 6)
  expect_identical(six$settings$plan_source, "supplied")
})

test_that("the public RSM route preserves shared polytomous thresholds", {
  patterns <- expand.grid(A = 0:2, B = 0:2, C = 0:2)
  d <- data.frame(Person = rep(seq_len(nrow(patterns)), each = 3),
    Item = rep(c("A", "B", "C"), nrow(patterns)), Score = as.vector(t(patterns)))
  for (method in c("MML", "JML")) {
    # The equally weighted full factorial has no between-person covariance.
    if (method == "MML") {
      expect_warning(fit <- fit_mfrm(d, "Person", "Item", "Score", method = method, population_sd = 1),
                     class = "mfrm_fixed_population_warning")
    } else {
      fit <- fit_mfrm(d, "Person", "Item", "Score", method = method)
    }
    expect_s3_class(fit, "mfrm_fit")
    # All-low/all-high patterns are excluded by JML calibration. Preserve
    # that source restriction while checking the conditional arithmetic.
    if (method == "JML") expect_error(classification_table(fit,
      data.frame(Item = c("A", "C")), 0, 2, c(-1, 0, 1)),
      "boundary_not_scoring_ready:has_exclusions.*ExtremeFlag.*mfrmr_messages")
    x <- classification_table(fit, data.frame(Item = c("A", "C")), 0, 2, c(-1, 0, 1),
      readiness_policy = if (method == "JML") "review" else "error")
    expect_identical(x$source$ready, method == "MML")
    expect_equal(x$calibration$cumulative_steps,
      matrix(c(0, cumsum(fit$steps$Estimate)), 2, 3, byrow = TRUE))
    for (i in 1:3) {
      ref <- classification_patterns(c(-1, 0, 1)[i], x$calibration$offsets, x$calibration$cumulative_steps)
      expect_equal(subset(x$probabilities, Point == i & Method == "lee_sum" & Category == 2)$Probability,
        sum(ref$probability[ref$sum >= 2]), tolerance = 1e-13)
    }
  }
})

test_that("finite recursion agrees with independently enumerated binary and polytomous patterns", {
  for (k in c(2L, 4L)) for (shared in c(TRUE, FALSE)) for (theta in c(-3, 0, 2)) {
    offsets <- c(-.7, .2, 1)
    steps <- if (shared) matrix(seq(-.8, .8, length.out = k - 1), 3, k - 1, byrow = TRUE) else
      matrix(seq(-1, 1.5, length.out = 3 * (k - 1)), 3, k - 1)
    cumulative <- t(apply(steps, 1, function(s) c(0, cumsum(s))))
    cuts <- c(1, 2 * (k - 1))
    x <- mfrm_classification_point(theta, offsets, cumulative, cuts, c(-.5, .5))
    ref <- classification_patterns(theta, offsets, cumulative)
    expected_pmf <- vapply(0:(3 * (k - 1)), function(s) sum(ref$probability[ref$sum == s]), 0)
    band <- 1L + (ref$sum >= cuts[1]) + (ref$sum >= cuts[2])
    expected_bands <- vapply(1:3, function(h) sum(ref$probability[band == h]), 0)
    expect_equal(x$pmf, expected_pmf, tolerance = 2e-14)
    expect_equal(x$lee, expected_bands, tolerance = 2e-14)
    # Explicit paired patterns verify repeated-administration agreement.
    pair_probability <- outer(ref$probability, ref$probability)
    expect_equal(sum(x$lee^2), sum(pair_probability[outer(band, band, "==")]), tolerance = 2e-14)
    total_mean <- sum(ref$sum * ref$probability)
    total_var <- sum((ref$sum - total_mean)^2 * ref$probability)
    expect_equal(x$expected, total_mean, tolerance = 2e-14)
    expect_equal(x$information, total_var, tolerance = 2e-14)
    expect_equal(x$sem, 1 / sqrt(total_var), tolerance = 2e-14)
  }
})

test_that("short and long binary plans agree with the binomial reference", {
  for (n in c(3, 20, 80)) for (theta in c(-8, 0, 8)) {
    cut <- ceiling(n / 2)
    x <- mfrm_classification_point(theta, rep(0, n), matrix(0, n, 2), cut, 0)
    expect_equal(x$pmf, dbinom(0:n, n, plogis(theta)), tolerance = 3e-14)
    expect_equal(x$lee[2], pbinom(cut - 1, n, plogis(theta), lower.tail = FALSE), tolerance = 3e-14)
    expect_equal(x$information, n * plogis(theta) * plogis(-theta), tolerance = 3e-14)
  }
})

test_that("score endpoints and repeated cuts preserve every category", {
  x <- mfrm_classification_point(0, rep(0, 3), matrix(0, 3, 2), c(0, 2, 2, 4), -2:1)
  expect_equal(x$lee, c(0, .5, 0, .5, 0))
  expect_equal(sum(x$pmf), 1)
  y <- mfrm_classification_point(0, rep(0, 3), matrix(0, 3, 2), 3, 0)
  expect_equal(y$lee[2], 1 / 8) # The maximum score belongs to the upper band.
})

test_that("information equals the derivative of the expected sum and preserves tails", {
  offsets <- c(-.5, .8)
  cumulative <- rbind(c(0, -.3, .6), c(0, .2, 1.3))
  t <- .4; h <- 1e-5
  a <- mfrm_classification_response(t, offsets, cumulative)
  derivative <- (mfrm_classification_response(t + h, offsets, cumulative)$expected -
                 mfrm_classification_response(t - h, offsets, cumulative)$expected) / (2 * h)
  expect_equal(a$information, derivative, tolerance = 1e-9)
  tail <- mfrm_classification_response(40, 0, matrix(c(0, 0), 1))
  expect_gt(tail$information, 0)
  expect_equal(tail$information / (plogis(40) * plogis(-40)), 1, tolerance = 1e-14)
  expect_error(mfrm_classification_response(1e308, 1e308, matrix(c(0, 0), 1)), "numerically unresolved")
})

test_that("location changes preserve the scale and severity shifts change decisions in the expected direction", {
  offsets <- c(-.6, .3, .9)
  cumulative <- matrix(c(0, -.4, .3), 3, 3, byrow = TRUE)
  original <- mfrm_classification_point(.2, offsets, cumulative, c(2, 5), c(-.5, .5))
  shifted <- mfrm_classification_point(10.2, offsets - 10, cumulative, c(2, 5), c(9.5, 10.5))
  expect_equal(original, shifted, tolerance = 1e-14)
  severe <- mfrm_classification_point(.2, offsets - 1, cumulative, c(2, 5), c(-.5, .5))
  expect_lt(severe$expected, original$expected)
  expect_lt(severe$lee[3], original$lee[3])
})

test_that("normal comparison uses sampling information and stable upper tails", {
  x <- mfrm_classification_point(0, rep(0, 4), matrix(0, 4, 2), c(2, 3), c(8, 9))
  expect_equal(x$sem, 1)
  expect_equal(x$rudner[2] / (pnorm(8, lower.tail = FALSE) - pnorm(9, lower.tail = FALSE)), 1)
  narrow <- mfrm_classification_point(0, rep(0, 4), matrix(0, 4, 2), c(2, 3), c(-1, 1) * qnorm(.51))
  expect_equal(narrow$rudner, c(.49, .02, .49), tolerance = 1e-14)
  expect_lt(narrow$rudner[2], sum(narrow$rudner^2))
})

test_that("narrow normal bands retain probability before CDF and location cancellation", {
  cases <- list(c(0, 0, 1e-18), c(1, 0, 1e-18),
    c(0, 8, 8 + 1e-10), c(0, -8, -8 + 1e-10), c(0, -1e-18, 1e-18))
  for (value in cases) {
    theta <- value[1L]; cuts <- value[2:3]
    x <- mfrm_classification_point(theta, rep(-theta, 4), matrix(0, 4, 2), c(2, 3), cuts)
    # The midpoint integral has relative error O(width^2) here (width <= 1e-10).
    expected <- dnorm(mean(cuts) - theta) * diff(cuts)
    expect_equal(x$sem, 1)
    expect_gt(x$rudner[2L], 0)
    expect_equal(x$rudner[2L] / expected, 1, tolerance = 1e-12)
    expect_equal(sum(x$rudner), 1, tolerance = 1e-14)
  }
  fit <- classification_fixture()[["PCM-MML-fixed"]]
  plan <- expand.grid(lapply(setNames(fit$encoding$facet_levels, fit$encoding$facets), head, 2), stringsAsFactors = FALSE)
  x <- classification_table(fit, plan, cut_scores = c(0, 1e-18), score_cuts = c(1, 2),
    theta = 0, theta_weights = 1, readiness_policy = "review")
  middle <- subset(x$probabilities, Method == "rudner_normal" & Category == 2)$Probability
  expect_gt(middle, 0)
  expect_equal(subset(x$table, Method == "rudner_normal")$Accuracy, middle)
  expect_equal(subset(x$marginal, Method == "rudner_normal")$Accuracy, middle)
  expect_equal(subset(x$classification_matrix,
    Method == "rudner_normal" & TrueCategory == 2 & ObservedCategory == 2)$Probability, middle)
})

test_that("ordinary ML and sum cuts agree when their actual decision rules match", {
  offsets <- c(-1, .2, .7)
  cumulative <- rbind(c(0, -.5, .2), c(0, .3, .9), c(0, -.2, 0))
  ref <- classification_patterns(0, offsets, cumulative)
  # Maximize the raw pattern log likelihood independently of the production
  # moment function; endpoints use the infinite-ML convention in this check.
  estimates <- apply(ref$patterns, 1, function(y) {
    if (sum(y) == 0) return(-Inf)
    if (sum(y) == 6) return(Inf)
    optimize(function(t) sum(vapply(1:3, function(j) {
      y[j] * (t + offsets[j]) - cumulative[j, y[j] + 1L] -
        log(sum(exp((0:2) * (t + offsets[j]) - cumulative[j, ])))
    }, 0)), c(-20, 20), maximum = TRUE, tol = 1e-10)$maximum
  })
  for (cut in c(-.8, .6)) {
    # Independent expected sum from complete patterns at the ability cut.
    at_cut <- classification_patterns(cut, offsets, cumulative)
    raw_cut <- ceiling(sum(at_cut$sum * at_cut$probability))
    expect_identical(estimates >= cut, ref$sum >= raw_cut)
  }
})

test_that("native MML and JML plans retain their calibration and exact probabilities", {
  for (fit in classification_fixture()) {
    plan <- data.frame(Rater = c("1", "2", "3"), Criterion = c("3", "1", "2"))
    x <- classification_table(fit, plan, c(Low = -.5, High = .5), c(3, 7), c(-1, -.5, 0, .5, 1))
    expect_true(x$source$ready)
    expect_equal(x$table$TrueCategory, rep(c(1L, 2L, 2L, 3L, 3L), each = 2))
    expect_equal(nrow(x$marginal), 0L)
    expect_equal(nrow(x$classification_matrix), 0L)
    expect_true(all(is.na(x$population$Weight)))
    facet_value <- function(facet, ids) {
      z <- fit$facets[fit$facets$Facet == facet, ]
      z$Estimate[match(ids, z$Level)]
    }
    direct_offset <- -facet_value("Rater",plan$Rater) - facet_value("Criterion",plan$Criterion)
    expect_equal(unname(x$calibration$offsets), unname(direct_offset))
    for (i in 1:5) {
      ref <- classification_patterns(x$population$Theta[i], direct_offset, x$calibration$cumulative_steps)
      bands <- 1L + (ref$sum >= 3) + (ref$sum >= 7)
      expected <- vapply(1:3, function(b) sum(ref$probability[bands == b]), 0)
      actual <- subset(x$probabilities, Point == i & Method == "lee_sum")$Probability
      expect_equal(actual, expected, tolerance = 1e-13)
      true <- x$table$TrueCategory[x$table$Point == i][1]
      expect_equal(subset(x$table, Point == i & Method == "lee_sum")$Accuracy, expected[true])
    }
    expect_equal(x$table$Accuracy + x$table$Overclassification + x$table$Underclassification,
                 rep(1, nrow(x$table)), tolerance = 1e-14)
    expect_equal(x$cuts$Cut, c("Low", "High"))
    for (i in 1:2) {
      at <- subset(x$table, Theta == x$cuts$TrueCut[i])
      expect_equal(at$SEM, rep(x$cuts$SEMAtTrueCut[i], 2))
    }
    swapped <- classification_table(fit, plan[3:1, ], c(-.5, .5), c(3, 7), c(-1, -.5, 0, .5, 1))
    expect_equal(x$table, swapped$table, tolerance = 1e-14)
  }
})

test_that("population weights give auditable joint cells and preserve unavailable points", {
  fit <- classification_fixture()[[2]]
  plan <- data.frame(Rater = "1", Criterion = c("1", "2"))
  x <- classification_table(fit, plan, c(-.5, .5), c(2, 4), c(-1, 0, 1),
    theta_weights = c(1e308, 1e308, 5e307), operational_cuts = c(-.2, .7))
  expect_equal(x$population$NormalizedWeight, c(.4, .4, .2))
  expect_equal(x$cuts$OperationalAbilityCut, c(-.2, .7))
  for (method in c("lee_sum", "rudner_normal")) {
    j <- subset(x$classification_matrix, Method == method)
    m <- subset(x$marginal, Method == method)
    expect_equal(sum(j$Probability), 1)
    expect_equal(sum(j$Probability[j$TrueCategory == j$ObservedCategory]), m$Accuracy)
    expect_equal(sum(j$Probability[j$TrueCategory < j$ObservedCategory]), m$Overclassification)
    expect_equal(sum(j$Probability[j$TrueCategory > j$ObservedCategory]), m$Underclassification)
    expect_equal(m$Consistency, sum(subset(x$table, Method == method)$Consistency * c(.4, .4, .2)))
  }
  extreme <- classification_table(fit, plan, 0, 3, c(0, 1000), theta_weights = c(1, 0))
  expect_equal(extreme$marginal$Status, c("available", "available"))
  expect_equal(extreme$table$Status, c("available", "available", "available", "zero_information"))
  expect_true(is.na(extreme$table$Underclassification[4]))
  expect_true(is.infinite(extreme$table$SEM[4]))
  positive <- classification_table(fit, plan, 0, 3, c(0, 1000), theta_weights = c(1, 1))
  expect_equal(positive$marginal$Status, c("available", "positive_weight_point_unavailable"))
  expect_true(all(is.na(subset(positive$classification_matrix, Method == "rudner_normal")$Probability)))
  tiny_positive <- classification_table(fit, plan, 0, 3, c(0, 1000), theta_weights = c(1e308, 1e-308))
  expect_equal(tiny_positive$marginal$Status[2], "positive_weight_point_unavailable")
})

test_that("classification tables retain source review separately from joint error probabilities", {
  fit <- classification_fixture()[[2]]
  fit$converged <- FALSE
  plan <- data.frame(Rater = "1", Criterion = c("1", "2"))
  local_mocked_bindings(fit_mfrm = function(...) stop("No refitting"), .package = "mfrmr")
  x <- classification_table(fit, plan, 0, 3, c(-1, 1), theta_weights = c(3, 1),
    readiness_policy = "review")
  expect_identical(x$source$status, "review_required")
  for (name in c("table", "probabilities", "scores", "cuts", "marginal", "classification_matrix")) {
    expect_true(all(x[[name]]$SourceStatus == "review_required"), info = name)
    csv <- tempfile(fileext = ".csv")
    write.csv(x[[name]], csv, row.names = FALSE)
    expect_identical(read.csv(csv)$SourceStatus, x[[name]]$SourceStatus)
    unlink(csv)
  }
  expect_true(all(x$probabilities$Status == "available"))
  expect_true(all(x$classification_matrix$Status == "available"))
  expect_match(paste(x$notes, collapse = " "), "joint population probabilities")
  for (method in c("lee_sum", "rudner_normal")) {
    joint <- subset(x$classification_matrix, Method == method)
    expect_equal(sum(joint$Probability[joint$TrueCategory == 1]), .75)
    expect_equal(sum(joint$Probability[joint$TrueCategory == 2]), .25)
    conditional_pass <- subset(x$probabilities, Method == method & Point == 1 & Category == 2)$Probability
    conditional_fail <- subset(x$probabilities, Method == method & Point == 2 & Category == 1)$Probability
    marginal <- subset(x$marginal, Method == method)
    expect_equal(marginal$Overclassification, .75 * conditional_pass)
    expect_equal(marginal$Underclassification, .25 * conditional_fail)
  }
  without_population <- classification_table(fit, plan, 0, 3, 0, readiness_policy = "review")
  for (name in c("marginal", "classification_matrix")) {
    expect_equal(nrow(without_population[[name]]), 0L)
    expect_identical(without_population[[name]]$SourceStatus, character())
  }
})

test_that("plan mapping and score recoding never change model category sums", {
  fit <- classification_fixture()[[2]]
  plan <- data.frame(Rater = c("1", "2"), Criterion = c("1", "2"))
  original <- classification_table(fit, plan, 0, 3, 0)
  names(plan) <- c("Judge", "Task")
  recoded <- classification_table(fit, plan, 0, 3, 0, facets = c(Rater = "Judge", Criterion = "Task"))
  expect_equal(original$table, recoded$table)
  expect_equal(recoded$calibration$score_map$CategoryScore, 0:3)
  expect_equal(recoded$calibration$score_map$ObservedScore, 0:3)
})

test_that("public inputs and source eligibility fail explicitly", {
  fit <- classification_fixture()[[2]]
  plan <- data.frame(Rater = "1", Criterion = "1")
  run <- function(f = fit, p = plan, cuts = 0, scores = 2, theta = 0, ...) classification_table(f, p, cuts, scores, theta, ...)
  expect_error(run(cuts = NULL), "at least one")
  expect_error(run(cuts = c(1, 0), scores = c(1, 2)), "strictly increasing")
  expect_error(run(operational_cuts = c(0, 1)), "one.*per")
  for (bad in list(NA_real_, numeric(), Inf, "0", matrix(0), factor("0")))
    expect_error(run(theta = bad), "theta")
  for (bad in list(-1, .5, 5, NA_real_, "2", c(1, 2)))
    expect_error(run(scores = bad), "score_cuts")
  for (bad in list(0, -1, NA_real_, c(1, 2), Inf))
    expect_error(run(theta_weights = bad), "theta_weights")
  expect_error(run(p = rbind(plan, plan)), "Duplicate")
  expect_error(run(p = transform(plan, Weight = 1)), "exactly")
  expect_error(run(p = transform(plan, Rater = "unknown")), "Unknown")
  expect_error(run(p = transform(plan, Rater = NA_character_)), "nonmissing")
  expect_error(run(p = transform(plan, Rater = " ")), "nonblank")
  expect_error(run(facets = c(NA_character_, "Criterion")), "missing")
  bad <- fit; bad$model <- "OTHER"
  expect_error(run(f = bad), "ordinary RSM/PCM/GPCM")
  bad <- fit; bad$interactions <- data.frame(Interaction="Rater:Criterion")
  expect_error(run(f = bad), "without interactions")
  bad <- fit; bad$schema_version <- NULL
  expect_error(run(f = bad), "Refit older saved objects")
  bad <- fit; bad$xi[1] <- NA_real_
  expect_false(run(f = bad, readiness_policy = "review")$source$ready)
  review <- fit
  review$converged <- FALSE
  expect_error(run(f = review), "not ready")
  x <- run(f = review, readiness_policy = "review")
  expect_false(x$source$ready)
  expect_equal(x$table$SourceStatus, rep(x$source$status, nrow(x$table)))
  expect_true(length(x$source$reason_codes) > 0)
  expect_equal(x$settings$readiness_policy, "review")
})

test_that("retaining the first ratings matches exhaustive paired classification", {
  f <- classification_fixture()[["PCM-MML-fixed"]]
  a <- data.frame(Rater = c("1", "2"), Criterion = c("3", "1"))
  b <- data.frame(Rater = "3", Criterion = "2")
  th <- c(-1, 0, 1)
  w <- c(2, 5, 3)
  z <- classification_table(f, a, c(0, 1), c(2, 4), th, w,
    additional_plan = b, combined_score_cuts = c(4, 7), readiness_policy = "review")$additional
  ref <- classification_table(f, rbind(a, b), theta = th, readiness_policy = "review")$calibration
  all <- do.call(rbind, lapply(1:3, function(i) {
    pat <- classification_patterns(th[i], ref$offsets, ref$cumulative_steps)
    first <- rowSums(pat$patterns[, 1:2])
    pre <- 1 + (first >= 2) + (first >= 4)
    post <- 1 + (pat$sum >= 4) + (pat$sum >= 7)
    data.frame(first = first, pre = pre, post = post, truth = i, p = pat$probability * w[i]/sum(w))
  }))
  expect_equal(z$marginal$Changed, sum(with(all, p[pre != post])), tolerance = 1e-12)
  expect_equal(z$marginal$Corrected, sum(with(all, p[pre != truth & post == truth])), tolerance = 1e-12)
  expect_equal(z$marginal$Worsened, sum(with(all, p[pre == truth & post != truth])), tolerance = 1e-12)
  expect_equal(z$marginal$ErrorBefore - z$marginal$ErrorAfter, z$marginal$ErrorReduction)
  expect_equal(z$by_theta$TrueCategory, 1:3)
  expect_equal(z$by_score$Probability, as.numeric(tapply(all$p, all$first, sum)))
  expect_equal(z$by_score$ErrorAfter, as.numeric(tapply(all$p * (all$post != all$truth), all$first, sum)) /
      z$by_score$Probability, tolerance = 1e-12)
  expect_equal(z$by_score$Up + z$by_score$Down, z$by_score$Changed)
  expect_equal(sum(z$by_score$Probability * z$by_score$ErrorReduction), z$marginal$ErrorReduction)
})

test_that("additional WLE classifications preserve raw origins and actual score changes", {
  d <- load_mfrmr_data("example_core")
  f <- make_core_mml()
  a <- unique(d[d$Rater == "R01", c("Rater", "Criterion")])
  b <- transform(a, Rater = "R04")
  g <- c(-1, -.25, 0, .25, 1)
  z <- classification_table(f, a, theta = g, additional_plan = b)$additional
  expect_equal(z$by_theta$Changed, c(.04590, .21973, .24248, .21422, .04452), tolerance = 1e-4)
  expect_null(z$by_score)
  expect_null(z$marginal)
  expect_equal(z$initial_decisions$RawSum, 4:16)
  expect_equal(z$combined_decisions$RawSum, 8:32)
  for (r in list("R01", c("R01", "R04"))) {
    rows <- d[d$Rater %in% r, ]
    scores <- predict(f, newdata = rows, type = "wle")
    map <- if (length(r) == 1L) z$initial_decisions else z$combined_decisions
    totals <- tapply(rows$Score, rows$Person, sum)[as.character(scores$Person)]
    expect_equal(map$WLE[match(totals, map$RawSum)], scores$Estimate, tolerance = 1e-8)
  }
  names(a) <- names(b) <- c("Judge", "Task")
  run <- function(extra, ...) classification_table(f, a, facets = c(Rater = "Judge", Criterion = "Task"),
      additional_plan = extra, ...)
  x <- run(b, theta = c(-1000, 1000), theta_weights = c(0, 1))$additional
  expect_equal(sum(x$by_score$Probability), 1)
  expect_true(all(is.na(x$by_score$ErrorBefore[x$by_score$Probability == 0])))
  expect_true(all(x$by_score$Status[x$by_score$Probability == 0] == "zero_probability"))
  expect_error(run(a), "repeat")
  expect_error(run(transform(b, Judge = "new")), "Unknown")
  expect_error(run(b, score_cuts = 2), "both")
  expect_error(run(NULL, combined_score_cuts = 2), "additional_plan")
  expect_error(run(b, score_cuts = 2, combined_score_cuts = 26), "combined_score_cuts")
  expect_error(run(b, score_cuts = 2, combined_score_cuts = NA_real_), "combined_score_cuts")
  expect_null(run(NULL)$additional)
  # Moving the threshold so everyone passes can make a correct lower decision wrong.
  harm <- run(b, theta = -1, theta_weights = 1, score_cuts = 13, combined_score_cuts = 0)$additional
  expect_equal(harm$marginal$ErrorReduction, -1)
  expect_equal(harm$marginal$Worsened, 1)
  tie <- run(b, theta = 0, theta_weights = 1, operational_cuts = z$initial_decisions$WLE[6])$additional
  expect_equal(tie$by_score$WLE, tie$initial_decisions$WLE)
  expect_equal(tie$by_score$Category[6], 2L)
})

test_that("additional calibration uncertainty holds both original scoring rules fixed", {
  skip_on_cran()
  d <- load_mfrmr_data("example_core")
  fit <- make_core_mml()
  a <- unique(d[d$Rater == "R01", c("Rater", "Criterion")])
  b <- transform(a, Rater = "R04")
  g <- c(-1, -.25, .25, 1)
  run <- function(f, ...) classification_table(f, a, additional_plan = b,
      theta = g, theta_weights = dnorm(g), ...)$additional
  base <- run(fit)
  expect_null(base$calibration)
  set.seed(91)
  state <- .Random.seed
  expect_warning(z <- run(fit, calibration_reps = 4, calibration_seed = 2), "4000 usable")
  expect_identical(.Random.seed, state)
  u <- z$calibration
  z$calibration <- NULL
  expect_identical(z, base)
  expect_equal(u$summary$Usable, 4)
  expect_true(is.na(u$summary$Lower95))
  expect_equal(u$summary$BootstrapSE, sd(u$replicates$ErrorReduction))
  expect_identical(colnames(u$by_score), as.character(base$by_score$RawSum))
  expect_identical(unserialize(serialize(u, NULL)), u)

  # Reproduce a draw via the public fitter and the original WLE-implied sum cuts.
  d$Score <- simulate(fit, nsim = 1, ability = "population", seed = 2)[[1]]
  refit <- fit_mfrm(d, "Person", c("Rater","Criterion"), "Score", method = "MML",
                    rating_min = 1, rating_max = 4)
  cut <- function(x) min(x$SumScore[x$Category == 2])
  expected <- run(refit, score_cuts = cut(base$initial_decisions),
                  combined_score_cuts = cut(base$combined_decisions))
  expect_equal(u$replicates$ErrorReduction[1], expected$marginal$ErrorReduction)
  expect_equal(unname(u$by_score[1, ]), expected$by_score$ErrorReduction)
  # The fitted pilot weights and the assumed dependence stay fixed in refits.
  expect_warning(s <- classification_table(fit, a, additional_plan = b, theta = g,
      theta_weights = "fitted", shared_fraction = .6, severity_shift = c(initial = -.6, additional = .2),
      calibration_reps = 2, calibration_seed = 2),
      "4000 usable")
  paired <- classification_table(refit, a, additional_plan = b, theta = g,
      theta_weights = s$population$Weight, shared_fraction = .6, severity_shift = c(initial = -.6, additional = .2),
      score_cuts = cut(base$initial_decisions), combined_score_cuts = cut(base$combined_decisions))
  expect_equal(s$additional$calibration$replicates$ErrorReduction[1],
               paired$additional$marginal$ErrorReduction)
  expect_error(run(fit, calibration_reps = -1), "calibration_reps")
  expect_error(run(fit, calibration_seed = 0.5), "calibration_seed")
  expect_error(classification_table(fit, a, additional_plan = b, calibration_reps = 5),
               "theta_weights")
  expect_error(classification_table(fit, a, calibration_reps = 5), "additional_plan")
})

test_that("unsupported bootstrap pilots retain the ordinary forecast", {
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "JML")
  a <- unique(d[d$Rater == "R01", c("Rater", "Criterion")])
  expect_warning(z <- classification_table(f, a, additional_plan = transform(a, Rater = "R04"),
      theta = c(-1, 1), theta_weights = c(1, 1), score_cuts = 6, combined_score_cuts = 12,
      calibration_reps = 40, readiness_policy = "review")$additional, "ready MML")
  expect_true(is.finite(z$marginal$ErrorReduction))
  expect_equal(z$calibration$summary$Attempted, 0L)
  expect_true(is.na(z$calibration$summary$Lower95))
})

test_that("fitted weights integrate the pilot covariate distribution at true cuts", {
  skip_on_cran()
  d <- load_mfrmr_data("example_core")
  people <- data.frame(Person = unique(d$Person),
      Group = rep(c("A","B","B"), length.out = length(unique(d$Person))))
  f <- fit_mfrm(d, "Person", c("Rater","Criterion"), "Score", method = "MML",
                population_formula = ~ Group, person_data = people,
                control = list(mml_integration = "fixed"))
  a <- unique(d[d$Rater == "R01", c("Rater", "Criterion")])
  cuts <- c(-.4, .65)
  run <- function(...) classification_table(f, a, cut_scores = cuts,
                                             theta_weights = "fitted", ...)
  means <- drop(model.matrix(~ Group, people) %*% f$population$coefficients)
  cdf <- function(t) mean(pnorm(t, means, f$population$sigma))
  target <- diff(c(0, cdf(cuts[1]), cdf(cuts[2]), 1))
  z <- run()
  p <- z$population
  expect_equal(z$settings$theta_weights, "fitted")
  expect_equal(as.numeric(rowsum(p$NormalizedWeight, findInterval(p$Theta, cuts))), target)
  x <- run(theta = c(-.5, -.4, .4, 1))
  expect_equal(x$population$Weight, diff(c(0, cdf(-.4), cdf(0), cdf(.65), 1)))
  expect_equal(x$marginal, classification_table(f, a, cut_scores = cuts,
      theta = x$population$Theta, theta_weights = x$population$Weight)$marginal)
  far <- max(means) + 9 * f$population$sigma
  pop <- classification_table(f, a, cut_scores = far, theta_weights = "fitted")$population
  rare <- mean(pnorm(far, means, f$population$sigma, lower.tail = FALSE))
  expect_equal(sum(pop$NormalizedWeight[pop$Theta >= far]) / rare, 1)
  expect_error(run(theta = c(-1, 1)), "each true category")
  expect_error(run(theta = c(-1, 0, 0, 1)), "strictly increasing")
  f$population$sigma <- 0
  expect_error(run(), "positive SD")
  f <- fit_mfrm(d, "Person", c("Rater","Criterion"), "Score", method = "JML")
  expect_error(run(), "MML")
})

test_that("shared quantiles preserve each block and correctly mix paired decisions", {
  skip_on_cran()
  d <- load_mfrmr_data("example_core")
  f <- make_core_mml()
  a <- unique(d[d$Rater == "R01", c("Rater", "Criterion")])
  b <- transform(a[1:2, ], Rater = "R04")
  g <- c(-.5, .25)
  run <- function(...) classification_table(f, a, additional_plan = b, theta = g,
                                              theta_weights = c(1, 2), ...)
  independent <- run()
  expect_identical(run(shared_fraction = 0), independent)
  same <- run(shared_fraction = 1)
  part <- run(shared_fraction = .3)
  expect_identical(same$population, independent$population)
  expect_identical(same$scores, independent$scores)
  expect_identical(same$additional$by_score$Probability, independent$additional$by_score$Probability)
  extra <- classification_table(f, b, theta = g)$scores
  z <- same$additional
  for (i in seq_along(g)) {
    p <- same$scores$Probability[same$scores$Point == i]
    q <- extra$Probability[extra$Point == i]
    # Partition a uniform variable at every jump of either quantile function.
    ends <- sort(unique(c(0, 1, cumsum(p)[-length(p)], cumsum(q)[-length(q)])))
    u <- head(ends, -1) + diff(ends) / 2
    old <- findInterval(u, cumsum(p))
    added <- findInterval(u, cumsum(q))
    truth <- 1L + (g[i] >= 0)
    before <- z$initial_decisions$Category[old + 1] != truth
    after <- z$combined_decisions$Category[old + added + 1] != truth
    expect_equal(z$by_theta$ErrorReduction[i], sum(diff(ends) * (before - after)), tolerance = 1e-12)
    joint <- .mfrm_shared_totals(p, q)
    expect_equal(rowSums(joint), p, tolerance = 1e-12)
    expect_equal(colSums(joint), q, tolerance = 1e-12)
  }
  expect_equal(.mfrm_shared_totals(c(1, 1e-40), c(.5, .5))[2, 2] / 1e-40, 1)
  for (name in c("by_theta", "by_score", "marginal")) {
    expect_equal(part$additional[[name]]$ErrorReduction,
      .7 * independent$additional[[name]]$ErrorReduction + .3 * z[[name]]$ErrorReduction)
    expect_equal(z[[name]]$ErrorBefore, independent$additional[[name]]$ErrorBefore)
  }
  expect_equal(sum(z$by_score$Probability * z$by_score$ErrorReduction), z$marginal$ErrorReduction)
  for (value in list(-.1, 1.1, NA, c(0, 1), "0.5"))
    expect_error(run(shared_fraction = value), "shared_fraction")
  expect_error(classification_table(f, a, shared_fraction = 1), "additional_plan")
})

test_that("operational severity changes the paired probabilities but keeps scoring rules fixed", {
  skip_on_cran()
  f <- classification_fixture()[["PCM-MML-fixed"]]
  a <- data.frame(Rater = c("1","2"), Criterion = c("3","1"))
  b <- data.frame(Rater = "3", Criterion = "2")
  g <- c(-1, 0, 1)
  w <- c(2, 5, 3)
  run <- function(...) classification_table(f, a, c(0, 1), c(2, 4), g, w, additional_plan = b,
      combined_score_cuts = c(4, 7), readiness_policy = "review", ...)
  original <- run()
  expect_identical(run(severity_shift = 0), original)
  expect_identical(run(severity_shift = -.8), run(severity_shift = c(initial = -.8, additional = -.8)))
  z <- run(severity_shift = c(additional = .3, initial = -.8))
  expect_equal(z$additional$severity_shift, c(initial = -.8, additional = .3))
  expect_identical(z$scores, original$scores)
  expect_identical(z$additional$initial_decisions, original$additional$initial_decisions)
  expect_identical(z$additional$combined_decisions, original$additional$combined_decisions)
  ref <- classification_table(f, rbind(a, b), theta = g, readiness_policy = "review")$calibration
  for (i in seq_along(g)) {
    pat <- classification_patterns(g[i], ref$offsets + c(.8,.8,-.3), ref$cumulative_steps)
    raw <- rowSums(pat$patterns[, 1:2])
    old <- findInterval(raw, c(2,4)) + 1L
    new <- findInterval(pat$sum, c(4,7)) + 1L
    expected <- c(OverBefore = sum(pat$probability[old > i]),
                  UnderBefore = sum(pat$probability[old < i]),
                  OverAfter = sum(pat$probability[new > i]),
                  UnderAfter = sum(pat$probability[new < i]))
    expect_equal(unlist(z$additional$by_theta[i,names(expected)]), expected, tolerance = 1e-12)
  }
  extra <- run(severity_shift = c(additional = .8), shared_fraction = .5)$additional
  expect_equal(extra$by_score$Probability, original$additional$by_score$Probability)
  expect_equal(extra$marginal$ErrorBefore, original$additional$marginal$ErrorBefore)
  for (x in extra[c("by_score","by_theta","marginal")]) {
    expect_equal(x$OverBefore + x$UnderBefore, x$ErrorBefore)
    expect_equal(x$OverAfter + x$UnderAfter, x$ErrorAfter)
  }
  expect_equal(sum(extra$by_score$Probability * extra$by_score$OverAfter), extra$marginal$OverAfter)
  for (bad in list(c(1, 2), c(initial=1, initial=2), c(initial=0, extra=1),
                   c(other=.3), Inf, NA, TRUE, matrix(1), NULL))
    expect_error(run(severity_shift = bad), "severity_shift")
  expect_error(classification_table(f, a, severity_shift = .1), "additional_plan")
})

test_that("batched plan totals respect support, slope convention and grid order", {
  # Two items allow scores 1:2 and 0:2 respectively, with different slopes.
  # Enumerate the six response patterns without the prediction or PMF helpers.
  offsets <- c(.2, -.6)
  alpha <- c(.7, 1.4)
  steps <- rbind(c(0, 0, .3), c(0, -.4, .7))
  grid <- c(.8, -1.1, .8, 0)
  for (slope in 0:1) {
    expected <- vapply(grid, function(th) {
      eta <- if (slope == 1L) alpha * th + offsets else alpha * (th + offsets)
      scale <- if (slope == 1L) c(1, 1) else alpha
      a <- exp(c(0, eta[1] - scale[1] * .3))
      b <- exp(c(0, eta[2] + scale[2] * .4, 2 * eta[2] - scale[2] * .7))
      joint <- outer(a / sum(a), b / sum(b))
      vapply(1:4, function(k) sum(joint[outer(1:2, 0:2, "+") == k]), 0)
    }, numeric(4))
    p <- .mfrm_plan_grid_pmf(grid, offsets, steps, 0:1, c(1L, 0L), c(2L, 2L), alpha, slope, 1:4)
    expect_equal(p, expected, tolerance = 2e-14)
  }
  # The last block is a single point. Its column must not be dropped.
  th <- seq(-2, 2, length.out = 16385L)
  p <- .mfrm_plan_grid_pmf(th, c(0, 0), matrix(0, 1, 2), c(0L, 0L), 0L, 1L, NULL, 0L, 0:2)
  expect_equal(p, rbind(dbinom(0, 2, plogis(th)), dbinom(1, 2, plogis(th)),
                        dbinom(2, 2, plogis(th))), tolerance = 2e-14)
})

test_that("permuting the decision grid retains every row, weight and EAP probability", {
  f <- make_core_mml()
  cells <- expand.grid(Rater = c("R01", "R02"),
                       Criterion = c("Content", "Organization", "Language", "Accuracy"))
  grid <- c(upper = 2, lower = -2, repeat_upper = 2, center = 0)
  run <- function(i) classification_table(f, cells, cut_scores = c(-1, 1), score_cuts = c(8, 16),
                                         theta = grid[i], theta_weights = c(.2, .5, 0, .3)[i])
  a <- run(1:4)
  b <- run(c(2, 4, 3, 1))
  expect_identical(a$table$Theta, rep(unname(grid), each = 2L))
  expect_identical(a$eap_normal$table$Theta, unname(grid))
  expect_equal(a$marginal, b$marginal, tolerance = 1e-14)
  expect_equal(a$eap_normal$marginal, b$eap_normal$marginal, tolerance = 1e-14)
  for (x in list(a$probabilities, a$eap_normal$probabilities, a$scores)) {
    expect_equal(x$Probability[x$Point == 1L], x$Probability[x$Point == 3L], tolerance = 1e-14)
  }
})
