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
                                model = "PCM", method_in = "JML", rating_min = 0, rating_max = 3)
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
  theta <- r$pop_beta[1L] + r$pop_sigma * rule$values
  w <- rule$vectors[1L, ]^2
  cells <- e$step_design$cells
  index <- vapply(seq_len(nrow(d)), function(k) {
    which(d$Rater[k] == cells$Rater & d$Criterion[k] == cells$Criterion)
  }, integer(1L))
  b <- r$facet_est[[1L]][match(d$Rater, e$facet_levels$Rater)] +
       r$facet_est[[2L]][match(d$Criterion, e$facet_levels$Criterion)]
  p <- vapply(theta, function(node) {
    delta <- node - b - r$step_est[index, , drop = FALSE]
    mass <- cbind(1, exp(t(apply(delta, 1L, cumsum))))
    prob <- mass / rowSums(mass)
    observed <- prob[cbind(seq_len(nrow(d)), d$Score - e$rating_min + 1L)]
    as.numeric(rowsum(log(observed), d$Person))
  }, numeric(length(unique(d$Person))))
  sum(log(drop(exp(p) %*% w)))
}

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
    if (e$step_design$type == "additive") {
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
  }
})
