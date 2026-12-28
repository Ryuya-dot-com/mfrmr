# Simulated PCM scores in A1, B1, A2, B2 order. NA means no second rater.
.partial_pcm <- function(y) {
  ij <- which(!is.na(y), arr.ind = TRUE)
  d <- data.frame(Person = ij[, 1], Rater = 1L + (ij[, 2] - 1L) %% 2L,
                  Criterion = 1L + (ij[, 2] - 1L) %/% 2L, Score = y[ij])
  suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
    model = "PCM", step_facet = "Criterion", method = "CML", rating_min = 0, rating_max = 5))
}

.partial_gap <- function(fit, ...) {
  mfrm_contrasts(fit, list(gap = c("2" = 1, "1" = -1)), "Rater", tolerance = .2, ...)
}

test_that("CML separates a joint count boundary from a finite rater contrast", {
  panels <- readRDS(test_path("fixtures", "partial-pcm.rds"))
  # Independent enumeration on the limiting support, with nine free coordinates.
  reference <- rbind(high886 = c(.0141985022, .1685220791),
                     near886 = c(-.3181308435, .1582505716),
                     high1401 = c(.0127071613, .1594243357))
  for (id in rownames(reference)) {
    y <- panels[[id]]
    expect_equal(tabulate(y[, 1:2] + 1, 6)[1:2], c(1, 2))
    # Each first-criterion mark above 1 consumes at least two points.
    lower <- pmax(0, rowSums(!is.na(y[, 1:2])) - rowSums(y, na.rm = TRUE) %/% 2)
    expect_equal(rowSums(y[, 1:2] <= 1, na.rm = TRUE), lower)
    f <- .partial_pcm(y)
    expect_true("structural_likelihood_boundary" %in% f$readiness$reason_codes)
    expect_false("unobserved_step_category" %in% f$readiness$reason_codes)
    expect_null(f$boundary_audit$category_bounds)
    strict <- .partial_gap(f)$estimates
    expect_identical(strict$Decision, "hold")
    expect_true(is.na(strict$Estimate) && is.na(strict$SE))
    partial <- .partial_gap(f, readiness_scope = "partial")
    expect_identical(partial$estimates$Status, "provided")
    expect_match(partial$design$CovarianceBasis, "partial")
    expect_lt(max(abs(c(partial$estimates$Estimate, partial$estimates$SE) - reference[id, ])), 1e-5)
  }
})

test_that("CML withholds unused step categories even when a rater difference can vary", {
  panels <- readRDS(test_path("fixtures", "partial-pcm.rds"))
  y <- panels$unused
  # Swapping raters within criterion leaves every step count and person total intact.
  diff <- y[, 1] - y[, 2]
  expect_true(any(diff < 0, na.rm = TRUE) && any(diff > 0, na.rm = TRUE))
  f <- .partial_pcm(y)
  expect_true("unobserved_step_category" %in% f$readiness$reason_codes)
  for (scope in c("strict", "partial")) {
    a <- .partial_gap(f, readiness_scope = scope)$estimates
    expect_identical(a$Interpretation, "Unused category")
    expect_true(is.na(a$Estimate) && is.na(a$SE))
  }
  regular <- .partial_pcm(panels$regular)
  for (scope in c("strict", "partial")) {
    a <- .partial_gap(regular, readiness_scope = scope)$estimates
    expect_identical(a$Status, "provided")
    expect_lt(max(abs(c(a$Estimate, a$SE) - c(1.4502900124, .2570634484))), 1e-5)
  }
})

test_that("CML withholds a separated rater contrast even when both raters use every mark", {
  g <- as.matrix(expand.grid(0:5, 0:5))
  y <- rbind(cbind(g[, 1], 0, g[, 2], 0), cbind(5, g[, 1], 5, g[, 2]))
  # Every observed A total is maximal at the given person total.
  expect_equal(y[, 1] + y[, 3], pmin(10, rowSums(y)))
  f <- .partial_pcm(y)
  for (scope in c("strict", "partial")) {
    a <- .partial_gap(f, readiness_scope = scope)
    expect_identical(a$estimates$Status, "no_finite_contrast_mle")
    expect_identical(a$estimates$Decision, "hold")
    expect_true(is.na(a$estimates$Estimate) && is.na(a$estimates$SE) && is.na(vcov(a)[1, 1]))
  }
})
