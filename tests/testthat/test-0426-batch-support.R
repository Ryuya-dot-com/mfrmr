test_that("MML support in a shared design follows each column, including old fitted objects", {
  set.seed(41401)
  panel <- function(raters, people) {
    d <- expand.grid(Person = sprintf("P%02d", people), Item = c("I1", "I2"),
                     Rater = paste0("R", raters), stringsAsFactors = FALSE)
    d$Score <- sample(0:3, nrow(d), replace = TRUE)
    d
  }
  # Preserve the draw order in test-0414-improvements.R (the direct-fit control).
  invisible(panel(1:4, 1:24))
  d <- rbind(panel(1:2, 1:15), panel(3:4, 16:30), panel(1:4, 31))
  link <- d$Person == "P31"
  d$Score[link] <- rep(1:2, 4)
  scores <- cbind(mixed = d$Score, maximum = replace(d$Score, link, 3L))
  contrast <- function(f) mfrm_contrasts(f, list(inside = c(R1 = 1, R2 = -1),
    across = c(R1 = 1, R3 = -1)), facet = "Rater")$estimates
  for (model in c("RSM", "PCM")) {
    args <- list(person = "Person", facets = c("Item", "Rater"), score = "Score", method = "MML",
                 model = model, rating_min = 0, rating_max = 3)
    if (model == "PCM") args$step_facet <- "Item"
    batch <- function(mat, ...) do.call(mfrm_batch_fit, c(list(data = d, score_matrix = mat, ...), args))
    z <- batch(scores)
    # Refinement can share the support check only within the same score column.
    for (f in z) {
      checked <- .mfrm_quad_cached_audits(f)$step_support
      f$step_support_audit <- NULL
      expect_identical(checked, .mfrm_refresh_steps(f)$step_support_audit)
    }
    expect_warning(ctrl <- do.call(fit_mfrm, c(list(data = transform(d, Score = scores[, 2])), args)),
                   "loses connectivity.*P31")
    expect_equal(z$maximum$xi, ctrl$xi, tolerance = 1e-9)
    expect_equal(z$maximum$conditional_location_rank, ctrl$conditional_location_rank)
    expect_identical(unname(vapply(z, function(f) f$conditional_location_rank$within_rank, 0L)), c(4L, 3L))
    expect_true(all(contrast(z$mixed)$WithinPersonSupport))
    old <- unserialize(serialize(z$maximum, NULL))
    old$conditional_location_rank <- z$mixed$conditional_location_rank
    old$conditional_location_rank$informative_rows_checked <- NULL
    old$readiness <- z$mixed$readiness
    for (f in list(z$maximum, old)) {
      e <- contrast(f)
      expect_identical(e$WithinPersonSupport, c(TRUE, FALSE))
      expect_identical(e$Status[1], "provided")
      expect_true(is.na(e$Estimate[2]))
      expect_match(e$Status[2], "population_assumption_linked")
      expect_false(summary(f)$readiness$ready)
    }
    compact <- batch(scores[, 2:1], return_fits = FALSE)
    expect_identical(compact$InferenceReady, c(FALSE, TRUE))
  }
})

test_that("informative links are pruned to a fixed point even on a long path", {
  n <- 30L
  idx <- rep(0:(n-1L), each = 2L)
  enc <- list(n_obs = length(idx), n_person = n, n_cat = 2L, score0 = rep(0:1, n),
              step_group0 = integer(length(idx)), person0 = idx, facet_dummy = 0L,
              facet_n_levels = n + 1L, facet_mat0 = matrix(idx + rep(0:1, n)),
              facet_levels = list(as.character(0:n)), base_facets = "Rater")
  expect_false(any(mfrmr:::.mfrm_informative_linking_rows(enc)$keep_rows))
  enc$facet_mat0[2*n, 1] <- 0L
  expect_true(all(mfrmr:::.mfrm_informative_linking_rows(enc)$keep_rows))
})
