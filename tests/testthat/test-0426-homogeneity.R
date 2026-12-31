test_that("the two-rater omnibus test and the only free contrast agree", {
  counts <- c(14, 6, 10, 10)
  d <- data.frame(Person = rep(1:40, 2), Rater = rep(c("A", "B"), each = 40),
    Score = c(rep(c(1, 0, 1, 0), counts), rep(c(0, 1, 1, 0), counts)))
  for (method in c("CML", "MML", "JML")) {
    f <- fit_mfrm(d, "Person", "Rater", "Score", method = method)
    h <- diagnose_mfrm(f)$reliability
    b <- mfrm_contrasts(f, list(B_A = c(B = 1, A = -1)), "Rater")$estimates
    expect_equal(h$HomogeneityChiSq[2], (b$Estimate / b$SE)^2, tolerance = 1e-8)
    expect_equal(h$df[2], 1L)
    if (method != "JML") {
      expect_equal(h$HomogeneityChiSq[2], log(14/6)^2 / (1/14 + 1/6), tolerance = 1e-6)
      expect_equal(h$pValue[2], .08248538, tolerance = 1e-6)
    }
    expect_true(is.na(h$pValue[1]) && is.finite(h$ModelReliability[1]))
    expect_identical(h$InferenceStatus, c("review_required", "ready"))
  }
})

test_that("equality accounts for fixed group means, order and covariance integrity", {
  d <- load_mfrmr_data("example_core")
  fit <- function(...) fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", ...)
  groups <- data.frame(Facet = "Rater", Level = sprintf("R%02d", 1:4),
                       Group = rep(c("A", "B"), each = 2), GroupValue = 0)
  f <- fit(group_anchors = groups)
  h <- function(x) subset(diagnose_mfrm(x)$reliability, Facet == "Rater")
  diffs <- list(a = c(R01 = 1, R02 = -1), b = c(R03 = 1, R04 = -1))
  b <- mfrm_contrasts(f, diffs, "Rater")
  v <- b$estimates$Estimate
  expect_equal(h(f)$df, 2L)
  expect_equal(h(f)$HomogeneityChiSq, drop(crossprod(v, solve(vcov(b), v))))
  groups$GroupValue <- rep(c(.2, -.2), each = 2)
  imposed <- h(fit(group_anchors = groups))
  expect_identical(imposed$InferenceReason, "equality_conflicts_with_constraints")
  expect_true(is.na(imposed$pValue))
  regular <- fit()
  g <- regular
  g$covariance_model$Rater <- g$covariance_model$Rater[4:1, c(2, 3, 4, 1)]
  expect_equal(h(g), h(regular))
  g$covariance_model$Rater <- NULL
  expect_identical(h(g)$InferenceReason, "covariance_unavailable")
  g <- regular
  z <- g$covariance_model$Rater
  z[row(z) != col(z)] <- 0
  g$covariance_model$Rater <- z
  expect_identical(h(g)$InferenceReason, "covariance_unverified")
  expect_true(is.na(h(fit(facet_shrinkage = "laplace"))$pValue))
  held <- h(fit(rating_records = list(dependence = "halo")))
  expect_true(is.na(held$pValue) && held$InferenceReason == "local_dependence")
})

test_that("saved diagnostics and reports cannot revive diagonal-only p-values", {
  f <- make_core_mml()
  x <- diagnose_mfrm(f)
  expected <- x$reliability
  x$reliability$pValue <- .014
  x$reliability$HomogeneityBasis <- NULL
  expect_identical(summary(x)$reliability, expected)
  w <- mfrm_workflow(load_mfrmr_data("example_core"), "Person", c("Rater", "Criterion"),
                     "Score", fit = f) |> step_mfrm_diagnose()
  w$diagnostics$report_statistics$reliability <- x$reliability
  name <- "Separation, strata, and fixed-effect homogeneity"
  expect_identical(summary(w)$report_tables[[name]], expected)
  expect_match(render_mfrm_report(w, include_rater_cards = FALSE), "joint model covariance")
})

test_that("a shared impression cannot multiply normal-reference person-fit flags", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  single <- fit_mfrm(d, "Person", fs, "Score", method = "JML")
  expect_equal(summary(compute_person_fit_indices(single))$overview$ReportFlaggedRows, 1L)
  x <- do.call(rbind, lapply(1:8, function(j) transform(d, Copy = paste0("C", j))))
  fit <- function(dependence) fit_mfrm(x, "Person", c(fs, "Copy"), "Score", method = "JML",
                                       rating_records = list(dependence = dependence))
  naive <- compute_person_fit_indices(fit("independent"))
  expect_equal(summary(naive)$overview$ReportFlaggedRows, 24L)
  held <- fit("halo")
  z <- diagnose_mfrm(held)
  p <- z$person_fit
  expect_equal(p$N, naive$N)
  expect_equal(p$InfitMnSq, naive$InfitMnSq)
  expect_true(all(is.na(p$lz) & is.na(p$lz_star) & is.na(p$ReportFlag) &
                    is.na(p$lz_flag_5pct) & is.na(p$lz_star_flag_1pct)))
  expect_true(all(p$ReviewStatus == "not_available" & grepl("local_dependence", p$ReviewReason)))
  z$person_fit <- naive
  saved <- unserialize(serialize(z, NULL))
  expect_true(all(is.na(compute_person_fit_indices(saved)$Flagged)))
  ov <- summary(saved)$person_fit
  expect_equal(ov$overview$NotAvailableRows, 48L)
  expect_true(is.na(ov$overview$ReportFlaggedRows) && !nrow(ov$top_review))
  expect_output(print(summary(saved)), "local_dependence")
  expect_match(attr(plot(held, type = "person_fit"), "mfrm_notes"), "local_dependence")
  loss <- fit_mfrm(d[-1L, ], "Person", fs, "Score",
                   rating_records = list(plan = d[c("Person", fs)], missing = "score"))
  q <- compute_person_fit_indices(loss)
  expect_true(all(is.na(q$lz) & is.na(q$ReportFlag) & q$lz_status == "score_dependent_missing"))
})

test_that("bundled diagnostic tables already contain the current covariance-based test", {
  for (name in c("core-jml", "bias-jml", "operational-mml")) {
    x <- read_example_bundle(name)
    expect_equal(x$diagnostics$reliability,
                 diagnose_mfrm(x$fit, include_person_fit = FALSE)$reliability, tolerance = 1e-6)
  }
})
