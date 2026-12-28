step_pcm <- function(d, formula, min_score = 0L, max_score = 3L, ...) {
  .mfrm_encode_step_pcm(d, "Person", c("Rater", "Criterion"), "Score",
                        formula, min_score, max_score, ...)
}

test_that("step formulas accept only two distinct facet names and an explicit operator", {
  facets <- c("Rater", "Criterion")
  for (f in list(NULL, "Rater", ~ Rater, Score ~ Rater + Criterion, ~ Rater * Criterion,
                 ~ Rater + Criterion + Person, ~ Rater + log(Criterion), ~ Rater + Rater,
                 ~ Person:Criterion, ~ Rater:Missing, ~ Rater + .)) {
    expect_error(.mfrm_step_terms(f, facets), "step_formula")
  }
  expect_error(.mfrm_step_terms(~ Rater:Criterion, facets, "Rater"), "step_facet")
  expect_identical(.mfrm_step_terms(~ Criterion + Rater, facets)$facets, facets)
})

test_that("only observed pairs enter the step design and disconnected locations are withheld", {
  d <- expand.grid(Person = 1:4, Rater = 1:3, Criterion = 1:4)
  d$Score <- d$Person - 1L
  sets <- list(d, subset(d, Rater != 3 | Criterion != 4), subset(d, Rater == 1 | Criterion == 1),
               subset(d, (Rater == 3) == (Criterion == 4)))
  for (k in seq_along(sets)) {
    z <- sets[[k]]
    # Inspect the graph without running the MML location check or fitting a model.
    enc <- .mfrm_encode_dataset(z, "Person", c("Rater", "Criterion"), "Score",
                                model = "PCM", method_in = "JML", rating_min = 0, rating_max = 3,
                                step_formula = ~ Rater + Criterion)
    a <- .mfrm_step_design(enc, ~ Rater + Criterion)
    expect_equal(c(a$additive_df, a$pair_df), c(c(12, 12, 12, 10)[k], c(24, 22, 12, 14)[k]))
    expect_equal(a$components, if (k == 4L) 2L else 1L)
    if (k == 4L) {
      expect_error(step_pcm(z, ~ Rater + Criterion), "location design is rank-deficient")
      expect_error(step_pcm(z, ~ Rater:Criterion), "location design is rank-deficient")
    } else {
      add <- step_pcm(z, ~ Rater + Criterion)
      pair <- step_pcm(z, ~ Rater:Criterion)
      expect_equal(qr(add$custom_step_B)$rank, a$additive_df)
      expect_equal(.mfrm_compute_xi_layout(pair)$step_len, a$pair_df)
      restrictions <- .mfrm_step_restrictions(add)
      expect_identical(restrictions, .mfrm_step_restrictions(pair))
      expect_equal(restrictions$difference, c(12, 10, 0)[k])
      expect_identical(restrictions$status, if (k == 3L) "no_cycle" else "positive_rank_difference")
      expect_length(pair$custom_step_B, 0L)
      expect_identical(pair$step_group0, add$step_group0)
    }
  }
})

test_that("cell indexing preserves labels, single levels and binary categories", {
  d <- expand.grid(Person = 1:4, Rater = c("A:B", "A", "\u8a55\u4fa1\u8005"),
                   Criterion = c("C", "B:C", "\u5185\u5bb9"), stringsAsFactors = FALSE)
  d$Score <- d$Person - 1L
  a <- step_pcm(d, ~ Rater + Criterion)
  expect_equal(a$n_step_groups, 9L)
  z <- d[rev(seq_len(nrow(d))), c("Criterion", "Score", "Rater", "Person")]
  b <- step_pcm(z, ~ Criterion + Rater)
  expect_identical(a$custom_step_B, b$custom_step_B)
  expect_identical(a$step_group0, rev(b$step_group0))
  for (f in c("Rater", "Criterion")) {
    expect_identical(b$step_design$cells[[f]][b$step_group0 + 1L], z[[f]])
  }
  one <- step_pcm(subset(d, Rater == "A"), ~ Rater + Criterion)
  expect_equal(qr(one$custom_step_B)$rank, 6L)
  d$Score <- d$Score %% 2L
  for (f in list(~ Rater + Criterion, ~ Criterion:Rater)) {
    two <- step_pcm(d, f, max_score = 1L)
    expect_equal(.mfrm_compute_xi_layout(two)$step_len, 0)
    expect_length(two$custom_step_B, 0L)
  }
})

# Independently evaluate the fitted marginal likelihood on the same normal
# quadrature rule, selecting the step vector by both original labels.
step_marginal_loglik <- function(d, r, e, n) {
  J <- matrix(0, n, n)
  J[cbind(seq_len(n - 1L), 2:n)] <- sqrt(seq_len(n - 1L))
  rule <- eigen(J + t(J), symmetric = TRUE)
  theta <- if (e$n_slope_facets == 2L) rule$values else r$pop_beta[1L] + r$pop_sigma * rule$values
  w <- rule$vectors[1L, ]^2
  cells <- e$step_design$cells
  index <- vapply(seq_len(nrow(d)), function(k) {
    which(d$Rater[k] == cells$Rater & d$Criterion[k] == cells$Criterion)
  }, integer(1L))
  # At a given node each cell has one probability vector. Match the two
  # labels independently and still score every observed row in input order.
  rater <- match(cells$Rater, e$facet_levels$Rater)
  criterion <- match(cells$Criterion, e$facet_levels$Criterion)
  b <- r$facet_est[[1L]][rater] + r$facet_est[[2L]][criterion]
  slope <- 1
  if (e$n_slope_facets == 2L) {
    slope <- r$slope_est[[1L]][rater] * r$slope_est[[2L]][criterion]
    if (length(e$interaction_meta)) b <- b + r$facet_est[[3L]]
  }
  p <- vapply(theta, function(node) {
    delta <- slope * (node - b - r$step_est)
    mass <- cbind(1, exp(t(apply(delta, 1L, cumsum))))
    prob <- mass / rowSums(mass)
    observed <- prob[cbind(index, d$Score - e$rating_min + 1L)]
    as.numeric(rowsum(log(observed), d$Person))
  }, numeric(length(unique(d$Person))))
  sum(log(drop(exp(p) %*% w)))
}

test_that("two slope families separate cell locations from step deviations", {
  facets <- c("Rater", "Criterion")
  encode <- function(d, f, joint = FALSE, reference = "Rater", ...) {
    .mfrm_encode_step_gmfrm(d, "Person", facets, "Score", f, 0L, 2L, reference, joint, ...)
  }
  set.seed(20261219)
  theta <- rnorm(150L)
  d <- expand.grid(Person = seq_along(theta), Rater = 1:3, Criterion = 1:3)
  r <- d$Rater
  i <- d$Criterion
  x <- theta[d$Person] - c(-.2, .05, .15)[r] - c(-.3, .1, .35)[i] -
    c(-.25, .05, .2)[r] * c(.8, -1, .2)[i]
  a <- c(.8, 1, 1.25)[r] * c(.85, 1.05, 1.25)[i]
  h <- c(-.2, .05, .15)[r] + c(.65, .8, .9)[i]
  p <- cbind(1, exp(a * (x + h)), exp(2 * a * x))
  u <- runif(nrow(d)) * rowSums(p)
  d$Score <- (u > 1) + (u > 1 + p[, 2L])
  for (joint in c(FALSE, TRUE)) for (f in list(~ Rater + Criterion, ~ Criterion:Rater)) {
    e <- encode(d, f, joint)
    fit <- mfrm_cpp_fast_fit_spec(e, list(method_code = 2L, quad_points = 31L))
    expect_true(fit$converged)
    expect_equal(length(fit$xi_est), 15 + 4 * joint + 4 * (e$step_design$type == "pair"))
    expect_equal(prod(fit$slope_est[[1L]]), 1, tolerance = 1e-10)
    expect_equal(sum(fit$facet_est[[1L]]), 0, tolerance = 1e-10)
    expect_lt(max(abs(rowSums(fit$step_est))), 1e-10)
    expect_lt(abs(step_marginal_loglik(d, fit, e, 31L) - fit$loglik), 1e-8)
    new <- data.frame(Rater = 3L, Criterion = 2L)
    pred <- .mfrm_predict_step_rows(e, fit, new, .35)
    b <- fit$facet_est[[1L]][3L] + fit$facet_est[[2L]][2L]
    if (joint) b <- b + fit$facet_est[[3L]][8L]
    slope <- fit$slope_est[[1L]][3L] * fit$slope_est[[2L]][2L]
    mass <- exp(c(0, cumsum(slope * (.35 - b - fit$step_est[8L, ]))))
    expect_equal(unname(pred$probs[1L, ]), mass / sum(mass), tolerance = 1e-10)
    cal <- .mfrm_step_calibration(e, fit)
    tab <- .mfrm_step_thresholds(cal)$table
    expect_equal(tab$Estimate[15:16], b + fit$step_est[8L, ])
    expect_equal(tab$Discrimination[15:16], rep(slope, 2L))
    ties <- .mfrm_predict_step_calibration(cal, e$step_design$cells[tab$Group, ], tab$Estimate)
    ix <- seq_len(nrow(tab))
    expect_equal(ties$probs[cbind(ix, tab$From + 1L)],
                 ties$probs[cbind(ix, tab$To + 1L)], tolerance = 1e-10)
    expect_true(all(tab$IntervalStatus == "available"))
  }
  alt <- encode(d, ~ Rater + Criterion, reference = "Criterion")
  expect_equal(unname(alt$slope_q), c(3L, 2L))
  disconnected <- subset(d, (Rater == 3) == (Criterion == 3))
  tree <- subset(d, Rater == 1 | Criterion == 1)
  for (ref in facets) for (f in list(~ Rater + Criterion, ~ Rater:Criterion)) {
    expect_error(encode(disconnected, f, reference = ref), "location design is rank-deficient")
    expect_identical(.mfrm_step_restrictions(encode(tree, f, reference = ref))$status, "no_cycle")
  }
  sparse <- subset(d, Rater != 3 | Criterion != 2)
  expect_equal(encode(sparse, ~ Rater:Criterion)$n_step_groups, 8L)
  e <- encode(sparse, ~ Criterion + Rater, reference = "Criterion")
  fit <- mfrm_cpp_fast_fit_spec(e, list(method_code = 2L, quad_points = 31L))
  pred <- .mfrm_predict_step_rows(e, fit, new, .35)
  expect_identical(pred$status, "additive_projection")
  # (3, 2) = (3, 1) + (1, 2) - (1, 1) on the step scale.
  step <- fit$step_est[7L, ] + fit$step_est[2L, ] - fit$step_est[1L, ]
  b <- fit$facet_est[[1L]][3L] + fit$facet_est[[2L]][2L]
  slope <- fit$slope_est[[1L]][3L] * fit$slope_est[[2L]][2L]
  mass <- exp(c(0, cumsum(slope * (.35 - b - step))))
  expect_equal(unname(pred$probs[1L, ]), mass / sum(mass), tolerance = 1e-10)
  expect_error(encode(sparse, ~ Rater + Criterion, TRUE), "all facet pairs")
  expect_error(encode(d, ~ Rater:Criterion, NA), "location_interaction")
  expect_error(encode(d, ~ Rater:Criterion, reference = "Person"), "slope_reference")
  expect_error(encode(d, ~ Rater:Criterion, step_facet = "Rater"), "step_facet")
})

test_that("PCM fits use both labels and distinguish an empty category from an empty pair", {
  d <- load_mfrmr_data("example_operational")
  for (f in list(~ Rater + Criterion, ~ Rater:Criterion)) {
    e <- step_pcm(d, f, 1L, 4L)
    r <- mfrm_cpp_fast_fit_spec(e, list(method_code = 2L, quad_points = 31L))
    expect_true(r$converged)
    expect_lt(max(abs(rowSums(r$step_est))), 1e-10)
    expect_lt(abs(step_marginal_loglik(d, r, e, 31L) - r$loglik), 1e-10)
    lay <- .mfrm_compute_xi_layout(e)
    audit <- .mfrm_step_support_audit(list(method = "MML", encoding = e, xi_layout = lay))
    expect_equal(sum(lengths(audit$unobserved_by_group)), 3L)
    z <- data.frame(Rater = "R06", Criterion = "Language")
    pred <- .mfrm_predict_step_rows(e, r, z, 0)
    if (e$step_design$type == "additive") {
      expect_identical(pred$status, "observed")
      expect_equal(lay$step_len, 16L)
      expect_false(any(audit$unidentified_step))
      cols <- lay$step_start + seq_len(lay$step_len)
      expect_equal(as.vector(t(r$step_est)), drop(e$custom_step_B %*% r$xi_est[cols]),
                   tolerance = 1e-10)
    } else {
      expect_equal(lay$step_len, 36L)
      # R06 never used score 3 for Language. The adjacent transitions can
      # diverge in opposite directions even when the numerical fit converges.
      held <- which(audit$unidentified_step)
      cell <- with(e$step_design$cells, which(Rater == "R06" & Criterion == "Language"))
      expect_equal(held, (cell - 1L) * 3L + 2:3)
      expect_identical(pred$status, "calibration_not_identified")
      expect_true(all(is.na(pred$probs)))
      report <- .mfrm_step_thresholds(.mfrm_step_calibration(e, r), z)
      held <- report$table
      expect_true(all(is.na(held$Estimate) & is.na(held$SE)))
      expect_identical(report$audit_reason, "unidentified_steps")
      expect_identical(held$StepUnidentified, c(FALSE, TRUE, TRUE))
      expect_equal(held$ToCount[2L], 0)
      expect_gt(report$by_facet$Rater["R06", "3"], 0)
      expect_gt(report$by_facet$Criterion["Language", "3"], 0)
    }
  }
})

test_that("predictions distinguish additive projections, uncalibrated pairs and new levels", {
  d <- load_mfrmr_data("example_operational")[c("Person", "Rater", "Criterion", "Score")]
  d <- rbind(d, data.frame(Person = "extra", Rater = c("R01", "R05"),
                             Criterion = c("Content", "Language"), Score = c(1, 4)))
  d <- subset(d, Rater != "R06" | Criterion != "Language")
  new <- data.frame(Rater = factor(c("R06", "R01", "R06", "R01", "R06", "R07", NA, "R01", "R01")),
                    Criterion = c("Language", "Language", "Content", "Content", "Language",
                                  "Content", "Language", "New", "Language"))
  theta <- c(rep(.2, 8L), NA)
  for (f in list(~ Rater + Criterion, ~ Criterion:Rater)) {
    e <- .mfrm_encode_step_pcm(d, "Person", c("Criterion", "Rater"), "Score", f, 1L, 4L)
    r <- mfrm_cpp_fast_fit_spec(e, list(method_code = 2L, quad_points = 31L))
    pred <- .mfrm_predict_step_rows(e, r, new, theta)
    cal <- .mfrm_step_calibration(e, r)
    saved <- unserialize(serialize(cal, NULL))
    expect_null(saved$encoding$step_design$group0)
    expect_false(any(c("person0", "score0", "person_levels") %in% names(saved$encoding)))
    expect_identical(.mfrm_predict_step_calibration(saved, new, theta), pred)
    ans <- .mfrm_step_thresholds(saved, new, covariance = TRUE)
    tab <- ans$table
    expect_identical(tab, .mfrm_step_thresholds(cal, new)$table)
    expect_equal(tab$Ratings[1:3], rep(0, 3L))
    expect_true(all(is.na(tab$Persons[16:24])))
    expect_equal(tab$Persons[4L], length(unique(d$Person[d$Rater == "R01" & d$Criterion == "Language"])))
    expect_true(all(is.na(tab$StepUnidentified[1:3])))
    expect_equal(sum(c(tab$FromCount[4:6], tab$ToCount[6L])), tab$Ratings[4L])
    expect_equal(colSums(ans$by_facet$Criterion), colSums(ans$by_facet$Rater))
    legacy <- cal
    legacy$support <- legacy$audit <- NULL
    expect_equal(.mfrm_step_thresholds(legacy, new)$table$Estimate, tab$Estimate)
    ix <- rep(1:9, 16L)
    repeated <- .mfrm_step_thresholds(cal, new[ix, ])$table
    expect_equal(repeated$SE, rep(tab$SE, 16L))
    expect_equal(tab$From, rep(1:3, nrow(new)))
    expect_equal(tab$To, rep(2:4, nrow(new)))
    expect_equal(tab$SE^2, diag(ans$covariance), tolerance = 1e-10)
    expect_true(all(is.na(tab$Estimate[16:24]) & is.na(tab$SE[16:24])))
    expect_identical(tab$Status[seq(16, 24, by = 3)], pred$status[6:8])
    expect_identical(pred$status[2:4], rep("observed", 3L))
    expect_identical(pred$status[6:9], c("unknown_level", "missing_level", "unknown_level", "nonfinite_theta"))
    expect_true(all(is.na(pred$probs[6:9, ])))
    expect_true(all(is.na(pred$group[c(1L, 5L)])))
    expect_identical(colnames(pred$probs), as.character(1:4))
    expect_equal(pred$expected, drop(pred$probs %*% 1:4))
    if (e$step_design$type == "additive") {
      expect_identical(pred$status[c(1L, 5L)], rep("additive_projection", 2L))
      # At a common theta each adjacent logit is additive, so the missing
      # distribution is the normalized product/ratio of three measured cells.
      mass <- pred$probs[2L, ] * pred$probs[3L, ] / pred$probs[4L, ]
      expect_equal(pred$probs[1L, ], mass / sum(mass), tolerance = 1e-10)
      expect_identical(pred$probs[1L, ], pred$probs[5L, ])
      expect_equal(tab$Step, tab$Common + tab$DeviationA + tab$DeviationB)
      expect_equal(tab$Estimate[1:3], tab$Estimate[4:6] + tab$Estimate[7:9] - tab$Estimate[10:12])
      expect_equal(ans$covariance[1:3, ], ans$covariance[4:6, ] + ans$covariance[7:9, ] -
                     ans$covariance[10:12, ], tolerance = 1e-10)
      expect_true(all(is.finite(tab$SE[1:3])))
    } else {
      expect_identical(pred$status[c(1L, 5L)], rep("uncalibrated_pair", 2L))
      expect_true(all(is.na(pred$probs[c(1L, 5L), ])))
      expect_true(all(is.na(tab$Estimate[1:3]) & is.na(tab$SE[1:3])))
      expect_true(all(is.na(ans$covariance[1:3, ])))
    }
    expect_error(.mfrm_predict_step_rows(e, r, new, 1:2), "theta")
    expect_error(.mfrm_predict_step_rows(e, r, new["Rater"], 1), "base facets")
    r$converged <- FALSE
    expect_identical(.mfrm_predict_step_rows(e, r, new[2L, ], 0)$status, "optimizer_not_converged")
  }
})

test_that("a connected tree supports binary predictions without merging labels", {
  # Two pairs both spell A:B:C when pasted, but only one was observed.
  d <- expand.grid(Person = 1:40, Rater = c("A", "A:B"), Criterion = c("B:C", "C"),
                   stringsAsFactors = FALSE)
  d <- subset(d, Rater == "A" | Criterion == "B:C")
  set.seed(180)
  d$Score <- rbinom(nrow(d), 1, plogis(rnorm(40)[d$Person]))
  e <- step_pcm(d, ~ Rater + Criterion, max_score = 1L)
  r <- mfrm_cpp_fast_fit_spec(e, list(method_code = 2L, quad_points = 21L))
  z <- data.frame(Rater = c("A", "A:B"), Criterion = c("B:C", "C"))
  pred <- .mfrm_predict_step_rows(e, r, z, .1)
  expect_identical(pred$status, c("observed", "additive_projection"))
  b <- r$facet_est[[1L]][match("A:B", e$facet_levels$Rater)] +
       r$facet_est[[2L]][match("C", e$facet_levels$Criterion)]
  expect_equal(pred$expected[2L], plogis(.1 - b), tolerance = 1e-10)
  cal <- .mfrm_step_calibration(e, r)
  tb <- .mfrm_step_thresholds(cal, z)$table
  expect_identical(.mfrm_step_restrictions(e)$status, "binary")
  expect_equal(tb$Step, c(0, 0))
  expect_equal(tb$Estimate[2L], b)
  expect_equal(nrow(.mfrm_step_thresholds(cal, z[FALSE, ])$table), 0L)
  expect_equal(dim(.mfrm_predict_step_rows(e, r, z[FALSE, ], 0)$probs), c(0L, 2L))
  r$step_cum <- r$step_cum[-1L, ]
  expect_error(.mfrm_predict_step_rows(e, r, z, 0), "dimensions")
})

test_that("a missing maximum for a pair and for a whole level give different support", {
  d <- expand.grid(Person = 1:8, Rater = 1:2, Criterion = 1:2)
  d$Score <- 1L + (d$Person - 1L) %% 4L
  d <- rbind(d, d[1L, ])
  for (whole in c(FALSE, TRUE)) {
    z <- d
    z$Score[z$Criterion == 2L & (whole | z$Rater == 2L) & z$Score == 4L] <- 3L
    for (f in list(~ Rater + Criterion, ~ Rater:Criterion)) {
      expect_warning(e <- step_pcm(z, f, 1L, 4L), "Repeated person-facet cells")
      support <- .mfrm_step_counts(e)
      expect_equal(support$persons[1L], 8L)
      expect_equal(sum(support$counts[1L, ]), 9L)
      expect_equal(support$counts[4L, 4L], 0L)
      expect_equal(support$by_facet$Criterion["2", "4"], if (whole) 0L else 2L)
      audit <- .mfrm_step_support_audit(list(method = "MML", model = e$model, encoding = e,
                                             xi_layout = .mfrm_compute_xi_layout(e)))
      expect_identical(audit$step_rank_deficient, whole)
      expect_true(all(e$step_cat_max == 3L))
    }
  }
})

test_that("the additive map reduces to common or single-facet steps at fixed values", {
  for (n in 3:5) {
    d <- expand.grid(Person = seq_len(n), Rater = 1:3, Criterion = 1:4)
    d$Score <- d$Person - 1L
    e <- step_pcm(d, ~ Rater + Criterion, max_score = n - 1L)
    cells <- e$step_design$cells
    free <- seq_len(n - 2L) / 10
    steps <- c(free, -sum(free))
    for (rater in c(FALSE, TRUE)) for (criterion in c(FALSE, TRUE)) {
      # One common component, two rater contrasts and three criterion contrasts.
      coefs <- c(1, rater * c(.3, -.1), criterion * c(.2, -.1, .1))
      target <- 1 + rater * c(.3, -.1, -.2)[as.integer(cells$Rater)] +
        criterion * c(.2, -.1, .1, -.2)[as.integer(cells$Criterion)]
      got <- drop(e$custom_step_B %*% as.vector(outer(free, coefs)))
      expect_equal(got, as.vector(t(outer(target, steps))), tolerance = 1e-12)
    }
  }
})

test_that("both step covariance matrices transform the full free covariance", {
  d <- load_mfrmr_data("example_operational")[c("Person", "Rater", "Criterion", "Score")]
  # Synthetic rows give every pair all four categories for this covariance check.
  d <- rbind(d, data.frame(Person = "additional", Rater = c("R01", "R06", "R05"),
                             Criterion = c("Content", "Language", "Language"), Score = c(1, 3, 4)))
  expect_true(all(xtabs(~ Rater + Criterion + Score, d) > 0))
  for (f in list(~ Rater + Criterion, ~ Rater:Criterion)) {
    e <- step_pcm(d, f, 1L, 4L)
    r <- mfrm_cpp_fast_fit_spec(e, list(method_code = 2L, quad_points = 31L))
    expect_true(r$converged)
    expect_lt(abs(step_marginal_loglik(d, r, e, 31L) - r$loglik), 1e-10)
    lay <- .mfrm_compute_xi_layout(e)
    cols <- lay$step_start + seq_len(lay$step_len)
    B <- .mfrm_step_basis(e, lay)
    for (kind in c("model", "sandwich")) {
      V <- r[[paste0("xi_cov_", kind)]][cols, cols]
      reported <- r[[paste0("step_cov_", kind)]]
      expect_lt(max(abs(B %*% V %*% t(B) - reported)), 1e-10)
    }
    expect_lt(max(abs(as.vector(t(r$step_se))^2 - diag(r$step_cov_model))), 1e-10)
    cal <- .mfrm_step_calibration(e, r)
    # The first two facet levels are free in this centered PCM. Include
    # their covariance with each other and with the entire step contrast.
    for (kind in c("model", "sandwich")) {
      ans <- .mfrm_step_thresholds(cal, level = .90, se_type = kind, covariance = TRUE)
      t1 <- ans$table[1L, ]
      V <- r[[paste0("xi_cov_", kind)]]
      g <- numeric(nrow(V))
      g[lay$facet_start + 1L] <- 1
      g[cols] <- B[1L, ]
      se <- sqrt(drop(crossprod(g, V %*% g)))
      expect_equal(t1$SE, se, tolerance = 1e-10)
      expect_equal(c(t1$Lower, t1$Upper), t1$Estimate + c(-1, 1) * qnorm(.95) * se)
      expect_equal(ans$table$SE^2, diag(ans$covariance), tolerance = 1e-10)
    }
    cal$covariance$model[] <- 0
    zero <- .mfrm_step_thresholds(cal)$table
    expect_true(all(is.na(zero$SE) & zero$IntervalStatus == "invalid_variance"))
    cal$covariance$model <- NULL
    no_se <- .mfrm_step_thresholds(cal)$table
    expect_true(all(is.finite(no_se$Estimate) & is.na(no_se$SE) & is.na(no_se$Lower)))
    expect_true(all(no_se$IntervalStatus == "covariance_unavailable"))
    expect_error(.mfrm_step_thresholds(cal, level = 1), "level")
    expect_error(.mfrm_step_thresholds(cal, se_type = "real"), "arg")
  }
})

test_that("adaptive quadrature resolves a steep transition without oscillating", {
  d <- expand.grid(Person = 1:3, Rater = paste0("R", 1:3), Criterion = paste0("C", 1:3))
  d$Score <- (rep(c(2, 2, 2, 2, 1, 1, 0, 1, 1), each = 3) + d$Person - 1L) %% 3L
  e <- .mfrm_encode_step_gmfrm(d, "Person", c("Rater", "Criterion"), "Score",
                               ~ Rater + Criterion, 0L, 2L, "Rater")
  # Hold rounded fixed-grid estimates constant to isolate the mode search.
  start <- c(.063, -.350, -.633, -1.594, .517, -1.388, .232, -.262, .611,
             -.764, -.787, .017, 1.921, -.459, -.828)
  fit <- mfrm_cpp_fast_fit_spec(e, list(method_code = 2L, quad_points = 255L,
                                       adaptive_quad = TRUE, warm_init = start, maxit = 0L))
  expect_true(is.finite(fit$loglik))
  # Direct integration on a uniform grid for the first response pattern.
  theta <- seq(-9, 9, by = .005)
  density <- dnorm(theta)
  for (i in which(d$Person == 1L)) {
    r <- as.integer(d$Rater[i])
    j <- as.integer(d$Criterion[i])
    b <- fit$facet_est[[1L]][r] + fit$facet_est[[2L]][j]
    a <- fit$slope_est[[1L]][r] * fit$slope_est[[2L]][j]
    delta <- a * (theta - b)
    mass <- cbind(1, exp(delta - a * fit$step_est[3L * (r - 1L) + j, 1L]), exp(2 * delta))
    density <- density * mass[, d$Score[i] + 1L] / rowSums(mass)
  }
  m <- weighted.mean(theta, density)
  expect_equal(fit$person_eap[1L], m, tolerance = 1e-6)
  expect_equal(fit$person_psd[1L], sqrt(weighted.mean((theta - m)^2, density)), tolerance = 1e-6)
})

test_that("fit_mfrm keeps step and location formulas distinct", {
  d <- load_mfrmr_data("example_operational")
  facets <- c("Rater", "Criterion")
  fit <- function(...) fit_mfrm(d, "Person", facets, "Score", "PCM",
                                rating_min = 1, rating_max = 4, ...)
  f <- ~ Rater + Criterion
  expect_error(fit(step_formula = f, step_facet = "Rater"), "only one")
  expect_error(fit(step_formula = f, spec = list(step_formula = f)), "once")
  expect_error(fit(step_formula = f, method = "CML"), "MML")
  expect_error(fit(step_formula = f, step_constraints = data.frame()), "step_constraints")
  expect_error(fit(step_formula = f, category_support = data.frame()), "category_support")
  expect_error(fit(step_formula = ~ Person + Criterion), "step_formula")
  expect_error(fit(step_formula = ~ Rater * Criterion), "step_formula")
  expect_error(fit_mfrm(d, "Person", facets, "Score", "GMFRM", slope_facet = "Rater",
                        step_formula = f), "both facets")
  expect_error(fit_mfrm(d, "Person", facets, "Score", step_formula = f), "PCM or GMFRM")
  held <- suppressWarnings(fit(spec = list(step_formula = ~ Rater:Criterion),
                               control = list(mml_integration = "fixed")))
  out <- mfrm_step_thresholds(held, data.frame(Rater = "R06", Criterion = "Language"))
  tab <- out$table
  gaps <- out$unused_categories
  missing <- subset(gaps, Scope == "pair" & LevelA == "R06" & LevelB == "Language")
  expect_identical(missing$Category, 3L)
  expect_true(missing$Interior)
  expect_equal(missing$Ratings, sum(d$Rater == "R06" & d$Criterion == "Language"))
  expect_identical(gaps, mfrm_step_thresholds(held)$unused_categories)
  expect_match(summary(held)$inference_scope, "observed pairs")
  legacy <- held
  legacy$step_calibration$support <- NULL
  expect_null(mfrm_step_thresholds(legacy)$unused_categories)
  expect_identical(tab$StepUnidentified, c(FALSE, TRUE, TRUE))
  expect_true(all(is.na(tab$Discrimination) & is.na(tab$IntervalWidth)))
  expect_true(all(is.na(tab$Estimate) & tab$Status == "calibration_not_identified"))
  printed <- capture.output(print(out))
  expect_identical(out$converged, isTRUE(held$converged))
  expect_true(any(grepl("available for 0/3 crossings", printed, fixed = TRUE)))
  expect_true(any(grepl("3 calibration_not_identified", printed, fixed = TRUE)))
  expect_false(any(grepl("Widest interval", printed, fixed = TRUE)))
  expect_error(predict(held), "calibration_not_identified")
  expect_error(predict(held, d), "calibration_not_identified")
  for (type in c("response", "pearson", "standardized"))
    expect_error(residuals(held, type), "calibration_not_identified")

  # Solving the person equation does not establish a usable calibration.
  expect_identical(unique(held$person$StepCalibrationStatus), "calibration_not_identified")
  expect_true(any(held$person$WLEStatus == "converged" & is.finite(held$person$WLE)))
  old <- held
  old$person$StepCalibrationStatus <- NULL
  recovered <- as.data.frame(old, component = "person")
  expect_identical(recovered$StepCalibrationStatus, held$person$StepCalibrationStatus)
  expect_identical(recovered, as.data.frame(held, component = "person"))
  metric <- mfrmr:::.mfrm_convert_metric(old, preserve = "slopes")
  expect_identical(metric$person$StepCalibrationStatus, held$person$StepCalibrationStatus)
  for (type in c("person", "persons")) {
    expect_warning(raw <- coef(held, type), "calibration_not_identified")
    expect_equal(unname(raw), held$person$Estimate)
  }
  bundle <- unserialize(serialize(mfrm_calibration_bundle(held, "review"), NULL))
  for (w in list(predict(held, type = "wle"), predict(held, d, type = "wle"), predict(bundle, d))) {
    expect_true(all(is.na(w$Estimate) & is.na(w$SE)))
    expect_true(all(grepl("calibration_not_ready", w$Status)))
  }

  # The default integration check must return the same audit as fixed MML.
  auto <- suppressWarnings(fit(step_formula = ~ Rater:Criterion))
  expect_true(auto$converged)
  expect_false(auto$readiness$ready)
  expect_identical(auto$quadrature_check$status, "step_calibration_unavailable")
  expect_false(auto$quadrature_check$stable)
  expect_identical(mfrm_step_thresholds(auto)$table, mfrm_step_thresholds(held)$table)
  expect_error(fitted(auto), "calibration_not_identified")
  expect_error(resid(unserialize(serialize(auto, NULL))), "calibration_not_identified")
  expect_error(predict(auto, type = "fair"), "calibration_not_identified")
  expect_error(plot(auto, type = "residual_qq"), "calibration_not_identified")
  expect_error(plot(auto, type = "cut_sensitivity", cut_grid = 2.5), "calibration_not_identified")
  batch <- .mfrm_refine_quadrature_batch(list(held, held))
  expect_identical(batch[[1L]]$quadrature_check, auto$quadrature_check)
  expect_false(batch[[2L]]$summary$InferenceReady)
  comparison <- .mfrm_eval_quad_step(held, held, 31L, 63L, FALSE)
  expect_false(comparison$quadrature_check$stable)
  expect_equal(unname(comparison$quadrature_check$differences["expected_score"]), Inf)
})

test_that("the public step fits replay predictions, crossings and frozen scoring", {
  set.seed(4519103)
  d <- expand.grid(Person = 1:150, Criterion = c("A:B", "B", "C"), Rater = c("A", "A:B", "R"),
                   stringsAsFactors = FALSE)
  x <- rnorm(150)[d$Person] - c(-.4, .1, .3)[match(d$Rater, c("A", "A:B", "R"))]
  p <- cbind(1, exp(x + .8), exp(2 * x))
  u <- runif(nrow(d)) * rowSums(p)
  d$Score <- 1L + (u > 1) + (u > 1 + p[, 2L])
  d <- subset(d, Rater != "R" | Criterion != "C")
  fac <- c("Rater", "Criterion")
  keys <- data.frame(Rater = c("R", "A", "R", "unknown"), Criterion = c("C", "B", "C", "C"))
  for (gm in c(FALSE, TRUE)) for (pair in c(FALSE, TRUE)) {
    f <- if (pair) ~ Criterion:Rater else ~ Criterion + Rater
    a <- fit_mfrm(d, person = "Person", score = "Score", formula = ~ Rater + Criterion,
                  model = if (gm) "GMFRM" else "PCM", rating_min = 1L, rating_max = 3L,
                  slope_facet = if (gm) fac, spec = list(step_formula = f),
                  control = list(mml_integration = "fixed"))
    expect_true(a$readiness$ready)
    expect_identical(unique(a$person$StepCalibrationStatus), "ready")
    expect_equal(unname(coef(a, "persons")), a$person$Estimate)
    p <- predict(a, type = "probs")
    mu <- drop(p %*% 1:3)
    variance <- drop(p %*% (1:3)^2) - mu^2
    expect_equal(residuals(a), d$Score - mu, tolerance = 1e-10)
    for (type in c("pearson", "standardized"))
      expect_equal(residuals(a, type), (d$Score - mu) / sqrt(variance), tolerance = 1e-10)
    review <- a
    review$quadrature_check <- list(stable = FALSE)
    expect_false(.mfrm_readiness(review)$ready)
    if (gm && !pair) {
      report <- mfrm_step_thresholds(review)
      expect_true(report$converged)
      expect_output(print(report), "quadrature_sensitivity_not_stable")
      expect_output(print(report), "diagnostic until the fit passes review")
      expect_match(summary(review)$inference_scope, "intervals are withheld")
      expect_output(print(mfrm_step_thresholds(a, keys[FALSE, ])), "No crossings requested")
      expect_output(print(mfrm_step_thresholds(a, keys[1, ])), "This pair was unobserved")
      expect_output(print(mfrm_step_thresholds(a, keys[2, ])), "Persons = 150")
      legacy <- a
      legacy$step_calibration$support <- NULL
      old <- mfrm_step_thresholds(legacy, keys[2, ])
      expect_false(any(grepl("Persons =", capture.output(print(old)), fixed = TRUE)))
    }
    expect_equal(residuals(review), residuals(a))
    expect_identical(environment(a$step_formula), baseenv())
    expect_null(a$step_facet)
    expect_equal(nrow(a$steps), 16L)
    expect_equal(predict(a, type = "probs"), predict(a, d, type = "probs"), tolerance = 1e-10)
    expect_equal(unname(predict(a, type = "fair")), a$person$FairM)
    if (!gm && !pair) {
      p_cut <- plot(a, type = "cut_sensitivity", cut_grid = 2)
      expect_equal(attr(p_cut, "cut_table")$PassCount, sum(a$person$FairM >= 2))
    }
    b <- unserialize(serialize(mfrm_calibration_bundle(a, "test"), NULL))
    expect_null(b$parameters$encoding$step_design$group0)
    expect_identical(predict(b, d), predict(a, d, type = "wle"))
    expect_error(predict(a, transform(keys[1, ], Person = "X", Score = 1L), type = "wle"),
                 "Uncalibrated facet pair")
    info <- compute_information(a, theta_points = 3L)
    cr <- info$category_curves
    got <- cr[cr$Category == "2" & cr$Theta == 0, ]
    actual <- predict(a, data.frame(Rater = got$LevelA, Criterion = got$LevelB), type = "probs")
    expect_equal(got$Probability, unname(actual[, "2"]), tolerance = 1e-10)
    out <- mfrm_step_thresholds(a, keys, se_type = "sandwich", covariance = TRUE)
    expect_s3_class(out, "mfrm_step_thresholds")
    printed <- capture.output(returned <- withVisible(print(out)))
    expect_false(returned$visible)
    expect_identical(returned$value, out)
    expect_true(any(grepl(if (pair) "2/8 crossings" else "6/8 crossings", printed, fixed = TRUE)))
    expect_true(any(grepl(paste("Widest interval at table row", which.max(out$table$IntervalWidth)),
                          printed, fixed = TRUE)))
    expect_true(any(grepl(if (pair) "uncalibrated_pair" else "additive_projection", printed, fixed = TRUE)))
    expect_true(any(grepl("few independent persons", printed, fixed = TRUE)))
    expect_match(out$interval_note, "few independent persons")
    expect_identical(nrow(out$unused_categories), 0L)
    expect_equal(out$restrictions$difference, 3L)
    t <- out$table
    expect_equal(t$Persons[c(1, 3, 5, 7)], c(0L, 150L, 0L, NA_integer_))
    expect_equal(t$IntervalWidth, t$Upper - t$Lower)
    expect_identical(is.null(out$precision_note), !gm)
    slope <- if (gm) with(a$slopes, Estimate[Facet == "Rater" & Level == "A"] *
                            Estimate[Facet == "Criterion" & Level == "B"]) else 1
    expect_equal(t$Discrimination[3L], slope)
    expect_true(is.na(t$Discrimination[7L]))
    expect_equal(t$SE^2, diag(out$covariance), tolerance = 1e-10)
    expect_identical(t$Status[7L], "unknown_level")
    if (pair) {
      expect_identical(t$Status[1L], "uncalibrated_pair")
      expect_true(is.na(t$Discrimination[1L]))
      expect_true(is.na(t$Estimate[1L]))
      expect_error(predict(a, keys[1:2, ]), "Uncalibrated facet pair")
    } else {
      expect_identical(t$Status[1L], "additive_projection")
      expect_true(is.finite(t$Discrimination[1L]))
      expect_equal(t$Estimate[1L], t$Estimate[5L])
      expect_equal(t$Estimate[1L], t$Location[1L] + t$Common[1L] + t$DeviationA[1L] + t$DeviationB[1L])
      nd <- keys[1:3, ]
      expect_warning(pr <- predict(a, nd, theta = t$Estimate[c(1, 3, 5)], type = "probs"), "projections")
      expect_equal(pr[, 1L], pr[, 2L], tolerance = 1e-10)
      expect_warning(pred <- predict(a, nd, se.fit = TRUE), "projections")
      expect_true(all(is.finite(pred$se.fit) & pred$se.fit > 0))
      expect_equal(pred$se.fit[1L], pred$se.fit[3L])
      expect_identical(nrow(a$step_cumulative), 8L)
    }
    if (gm) {
      linked <- anchor_to_baseline(d, a, "Person", fac, "Score", anchor_facets = "Rater",
                                   mml_integration = "fixed")$fit
      expect_identical(linked$step_formula, a$step_formula)
      expect_identical(linked$encoding$step_design$type, a$encoding$step_design$type)
    }
  }
})
