test_that("unequal panels and partial anchors cannot supply a testlet location link", {
  d <- load_mfrmr_data("example_core")
  d <- d[(d$Person <= "P024") == (d$Rater %in% c("R01", "R02")), ]
  unequal <- d[d$Person != "P001", ]
  fs <- c("Rater", "Criterion")
  anc <- data.frame(Facet = "Rater", Level = c("R01", "R03"), Anchor = 0)
  fit <- function(data, anchors = NULL) fit_mfrm_testlet(data, testlet = "Rater",
    facets = fs, anchors = anchors, fixed_testlet_variance = 0)
  contrast <- function(f) mfrm_contrasts(f, list(cross = c(R02 = 1, R04 = -1)), "Rater")$estimates
  partial <- fit(d, anc[1, ])
  batched <- mfrm_testlet_batch_fit(unequal, cbind(unequal$Score), testlet = "Rater",
    facets = fs, fixed_testlet_variance = 0, anchors = anc[1, ])[[1L]]
  for (f in list(fit(unequal), partial, batched)) {
    expect_true(f$checks$NumericalReady && f$connectivity$connected)
    expect_identical(f$readiness$reason_codes, "population_assumption_linked")
    z <- contrast(f)
    expect_identical(z$Status, "inference_not_ready/population_assumption_linked")
    expect_true(is.na(z$Estimate) && is.na(z$SE))
    expect_error(vcov(f), "shared persons")
    expect_error(predict(f), "population assumptions")
  }
  linked <- fit(unequal, anc)
  expect_true(linked$readiness$ready)
  expect_identical(contrast(linked)$Status, "provided")
  # Simulate the old audit on a stored fit without changing its assignments.
  partial$prep$within_person_rank_checked <- NULL
  partial$readiness <- linked$readiness
  expect_identical(summary(partial)$readiness$reason_codes, "population_assumption_linked")
  expect_true(is.na(contrast(partial)$Estimate))
  expect_true(partial$readiness$ready)
  partial$prep$basis <- NULL
  expect_identical(summary(partial)$readiness$reason_codes, "saved_design_requires_refit")
})

test_that("changing the block definition changes shared pairs within persons", {
  d <- load_mfrmr_data("example_agreement")
  fs <- c("Task", "Rater")
  check <- function(z) check_mfrm_testlet_design(d, testlet = z, facets = fs)
  task <- check("Task")
  rater <- check("Rater")
  nested <- check(fs)
  expect_equal(task$stages$WithinPairs, 32)
  expect_equal(rater$stages$WithinPairs, 16)
  expect_identical(nested$omitted_rows, which(is.na(d$Score)))
  expect_identical(nested$rows$InputRow, which(!is.na(d$Score)))
  expect_equal(nested$stages$Blocks, c(12, 34))
  expect_equal(nested$stages$RepeatedBlocks, c(12, 0))
  expect_true(task$replication_ok && rater$replication_ok)
  expect_false(nested$replication_ok)
  expect_output(print(nested), "0 repeated sub-blocks")
  expect_error(fit_mfrm_testlet(d, testlet = fs, facets = fs), nested$problems, fixed = TRUE)
  single <- check_mfrm_testlet_design(d[d$Rater == "R1", ], testlet = "Rater", facets = fs)
  expect_false(single$replication_ok)
  expect_equal(single$stages$SplitParents, 0)
  expect_true(single$stages$RepeatedBlocks > 1)
})

test_that("each pair is counted once at its deepest shared stage, regardless of row order", {
  x <- expand.grid(Person = c("p:1", "p"), Task = c("A", "1:A"),
                   Rater = c("a", "b"), Criterion = 1:3, stringsAsFactors = FALSE)
  x$Score <- x$Criterion
  x$w <- 1
  x$w[1:2] <- c(0, 2)
  x$Criterion[3] <- NA
  x$Score[4] <- NA
  x$Task[5] <- "  "
  check <- function(d, ...) check_mfrm_testlet_design(d, testlet = c("Task", "Rater"),
    facets = c("Task", "Rater", "Criterion"), weight = "w", ...)
  z <- check(x)
  expect_identical(z$omitted_rows, c(1L, 3L, 4L, 5L))
  expect_true(z$nonunit_weights)
  expect_true(z$replication_ok)
  expect_error(check(x, missing = "error"), "incomplete")
  expect_identical(z$stages, check(x[nrow(x):1, ])$stages)
  ids <- z$rows
  kept <- x[ids$InputRow, ]
  ij <- utils::combn(seq_len(nrow(kept)), 2L)
  shared <- function(v) v[ij[1L, ]] == v[ij[2L, ]]
  outer <- shared(kept$Person) & shared(kept$Task)
  inner <- outer & shared(kept$Rater)
  expect_identical(shared(ids$Block), outer)
  expect_identical(shared(ids$SubBlock), inner)
  expect_equal(z$stages$WithinPairs, c(sum(outer), sum(inner)))
  expect_equal(z$stages$DeepestPairs, c(sum(outer & !inner), sum(inner)))
  expect_equal(sum(z$stages$DeepestPairs), sum(outer))
  expect_warning(repeated <- check(rbind(x, x[2, ])), "Repeated rating cells")
  expect_equal(repeated$duplicate_rows, c(2, nrow(x) + 1L))
  expect_false(check(x[2, ])$replication_ok)
  expect_error(check(x[1, ]), "positive weight")
  expect_error(check(transform(x, w = factor(w))), "numeric vector")
  expect_error(check(transform(x, Score = Inf)), "integer-valued")
})

test_that("summary and figure use the blocks supplied to calibration, including older fits", {
  skip_on_cran()
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  before <- check_mfrm_testlet_design(d, testlet = "Rater", facets = fs)
  m <- fit_mfrm_testlet(d, testlet = "Rater", facets = fs, fixed_testlet_variance = 0)
  expect_identical(m$block_design, before$stages)
  expect_equal(m$block_design$WithinPairs, 48 * 4 * choose(4, 2))
  expect_identical(summary(m)$block_design, before$stages)
  printed <- capture.output(print(summary(m)))
  expect_true("Within-person blocks by stage:" %in% printed)
  expect_true("Variance components:" %in% printed)
  axis <- plot(m)$scales$get_scales("y")$labels(c("1", "2"))
  expect_true(endsWith(axis[1], "\n48 persons"))
  expect_true(endsWith(axis[2], "\n192 blocks"))
  expect_equal(plot(m)$data$Blocks[1:2], c(48, 192))
  m$block_design <- NULL
  expect_identical(summary(m)$block_design, before$stages)
  expect_equal(plot(m)$data$Blocks[1:2], c(48, 192))
})

test_that("minimum replication is reported without changing the replication check", {
  d <- expand.grid(Person = 1:4, Task = c("A", "B"), Rater = c("a", "b"))
  d$Criterion <- 1L
  d$Score <- seq_len(nrow(d)) %% 4L
  check <- function(i) check_mfrm_testlet_design(
    rbind(d, transform(d[i, ], Criterion = 2L)), testlet = c("Task", "Rater"),
    facets = c("Task", "Rater", "Criterion"))
  expect_false(check(1)$replication_ok)
  expect_false(any(check(1)$stages$AtMinimum))
  two <- check(1:2)
  expect_true(two$replication_ok)
  expect_identical(two$stages$AtMinimum, c(FALSE, TRUE))
  expect_output(print(two), "two blocks with multiple ratings")
  expect_false(any(check(1:3)$stages$AtMinimum))
  sparse <- check_mfrm_testlet_design(subset(d, Person <= 2 | Task == "A"),
                                      testlet = "Task", facets = "Rater")
  expect_true(sparse$stages$AtMinimum)
  expect_output(print(sparse), "two parents with multiple blocks")
})

test_that("the saved example uses the same ratings and calibration as the live testlet fit", {
  saved <- read_example_bundle("core-testlet")
  incoming <- load_mfrmr_data("example_core")
  incoming$Score <- as.Date(incoming$Score, origin = "1970-01-01")
  expect_error(predict(saved, incoming, type = "log_predictive"), "plain vector")
  live <- make_rater_testlet("example_core")
  expect_identical(saved$prep$retained_data, load_mfrmr_data("example_core"))
  expect_identical(saved$readiness, live$readiness)
  expect_true(saved$readiness$ready && saved$checks$QuadratureStable)
  fields <- c("model", "testlet", "quadrature", "person", "facets", "steps",
              "variance_components", "covariance_model", "covariance_sandwich")
  expect_equal(saved[fields], live[fields], tolerance = 1e-6)
})

test_that("a successful exit can still fail the projected gradient check", {
  m <- make_rater_testlet("example_core")
  m$checks$ConvergenceCode <- 0L
  m$checks$MaxProjectedGradient <- 0.0005
  m$checks$OptimizerReady <- FALSE
  m$readiness <- list(ready = FALSE, status = "review_required",
                      reason_codes = c("optimizer_not_converged", "information_unavailable"))
  saved <- unserialize(serialize(m, NULL))
  s <- summary(saved)
  expect_true(s$overview$Converged)
  expect_false(s$overview$InferenceReady)
  expect_false(any(s$variance_intervals$Interval))
  expect_output(print(saved), "maximum projected gradient.*below 0.0005")
  expect_output(print(s), "Intervals withheld")
  saved$checks$ConvergenceCode <- 1L
  expect_false(any(grepl("optimizer reported success", capture.output(print(saved)))))
})

test_that("variance intervals distinguish design constraints, zero, and the search limit", {
  m <- make_rater_testlet("example_core")
  sm <- summary(m, level = .90, se_type = "sandwich")
  ci <- confint(m, "variance", level = .90, se_type = "sandwich")
  expect_identical(sm$variance_intervals, ci[-1L, ])
  expect_true(all(sm$variance_intervals$Interval))
  expect_true(sm$overview$Converged && sm$overview$InferenceReady)
  expect_identical(sm$readiness, m$readiness)
  expect_output(print(sm), "90% sandwich intervals")
  # A positive estimate with a lower limit of zero is still an interval.
  expect_equal(ci$Lower[3], 0)
  expect_false(ci$AtBoundary[3])
  zero <- make_rater_testlet("example_operational")
  z <- summary(zero)$variance_intervals
  expect_equal(z$Status[2], "Variance boundary")
  expect_true(z$AtBoundary[2] && !z$Interval[2] && !z$Fixed[2])
  fixed <- fit_mfrm_testlet(load_mfrmr_data("example_core"), testlet = "Rater",
    facets = c("Rater", "Criterion"), rating_min = 1, rating_max = 4,
    fixed_population_mean = 0, fixed_testlet_variance = 0)
  fx <- confint(fixed, "variance")
  expect_identical(fx$Fixed, c(TRUE, FALSE, TRUE))
  expect_false(any(fx$AtBoundary | fx$AtUpperBound | (fx$Fixed & fx$Interval)))
  # Reproduce the state of a saved fit at the search limit without a long optimization.
  m$readiness <- list(ready = FALSE, reason_codes = "parameter_at_search_box_bound")
  m$checks$SearchBoundary <- TRUE
  m$variance_components$Estimate[3] <- 16
  m$block_design$AtMinimum <- NULL
  m$block_design$RepeatedBlocks[1] <- 2L
  held <- summary(m)
  expect_true(held$overview$Converged && !held$overview$InferenceReady)
  expect_true(held$block_design$AtMinimum)
  expect_identical(held$variance_intervals$Status, c("Inference withheld", "Search upper bound"))
  expect_true(held$variance_intervals$AtUpperBound[2])
  expect_true(all(is.na(held$variance_intervals[c("SE","Lower","Upper")])))
  expect_output(print(held), "parameter_at_search_box_bound")
  expect_output(print(m), "Search upper bound")
  p <- plot(m)
  expect_false(any(p$data$Interval))
  expect_identical(p$data$Status[1:2], held$variance_intervals$Status)
  expect_match(p$scales$get_scales("y")$labels("2"), "2/192 repeated")
  m$variance_components$Estimate[3] <- 16 - 2e-5
  expect_false(any(confint(m, "variance")$AtUpperBound))
  m$fixed_spec$fixed_testlet1_variance <- TRUE
  m$variance_components$Estimate[3] <- 16
  expect_identical(confint(m, "variance")$Status[3], "Fixed by constraint")
})

test_that("invalid batch scores cannot be truncated into ready fits", {
  d <- load_mfrmr_data("example_core")
  batch <- function(y) mfrm_testlet_batch_fit(d, y, testlet = "Rater",
    facets = c("Rater", "Criterion"), rating_min = 1, rating_max = 4,
    fixed_testlet_variance = 0)
  y <- matrix(d$Score, nrow(d), 7L)
  y[1, ] <- c(3, 2.8, Inf, NA, 5, 2^32, 3 - 1e-9)
  expect_error(batch(y[, 2L, drop = FALSE]), "integer-valued")
  expect_error(batch(matrix(as.character(d$Score))), "integer/numeric")
  b <- batch(y)
  expect_identical(b[[7L]]$prep$retained_data$Score, b[[1L]]$prep$retained_data$Score)
  expect_equal(b[[7L]]$loglik, b[[1L]]$loglik, tolerance = 1e-6)
  expect_true(all(vapply(b[2:6], function(x) identical(x$readiness$reason_codes,
                                                       "invalid_replicate_score"), logical(1))))
  failed <- summary(b[[2L]])
  expect_false(failed$overview$Converged || failed$overview$InferenceReady)
  expect_null(failed$variance_intervals)
  expect_output(print(failed), "Invalid or out-of-range")
  expect_error(confint(b[[2L]], "variance"), "Invalid or out-of-range")
})
