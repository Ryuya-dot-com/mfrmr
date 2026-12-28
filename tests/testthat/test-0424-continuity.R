test_that("recalibration distinguishes released groups, requested anchors and applied anchors", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  g <- data.frame(Facet = "Rater", Level = c("R01", "R02"), Group = "Pair", GroupValue = 1)
  w <- step_mfrm_measure(mfrm_workflow(d, "Person", fs, "Score"), group_anchors = g)
  pair <- function(x) mean(subset(x$fit$facets, Facet == "Rater" & Level %in% g$Level)$Estimate)
  expect_equal(pair(w), 1)
  expect_warning(free <- step_mfrm_measure(w), "Previous anchors")
  expect_true(abs(pair(free) - 1) > .5)
  expect_silent(kept <- step_mfrm_measure(w, spec = list(group_anchors = g)))
  expect_equal(pair(kept), pair(w))
  d$W <- as.integer(d$Rater != "R01")
  expect_warning(link <- anchor_to_baseline(d, free$fit, "Person", fs, "Score", "Rater",
    weight = "W", anchor_policy = "silent"), "zero weights: 192")
  s <- summary(link)
  expect_equal(c(s$n_requested, s$n_common, s$n_anchored), c(4, 3, 3))
  expect_setequal(link$drift$Level, c("R02", "R03", "R04"))
})

test_that("dynamic drift cannot discard active weights or covariate adjustments on fit or reload", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  d$Wave <- 1L + (as.integer(factor(d$Person)) + as.integer(factor(d$Criterion))) %% 2L
  d$W <- ifelse(d$Rater == "R01" & d$Wave == 2, 2, 1)
  d$Keep <- as.integer(seq_len(nrow(d)) != 1L)
  wf <- mfrm_workflow(d, "Person", fs, "Score", occasion = "Wave")
  expect_warning(w <- step_mfrm_measure(wf, spec = list(weight = "W")), "non-unit observation weights")
  expect_null(w[["drift"]])
  expect_match(w$drift_reason, "non-unit observation weights")
  expect_equal(w$fit$encoding$weight, d$W)
  expect_warning(z <- step_mfrm_measure(wf, weight = "Keep"), "zero weights: 1")
  expect_equal(z$drift$model_summary$NObs, nrow(d) - 1L)
  expect_warning(p <- step_mfrm_measure(wf, population_formula = ~ Group,
    person_data = unique(d[c("Person", "Group")])), "population covariates")
  expect_null(p[["drift"]])
  old <- w
  old$drift <- z$drift
  old$drift_reason <- NULL
  expect_warning(s <- summary(old), "Saved dynamic drift withheld")
  expect_null(s[["drift"]])
  expect_match(s$drift_reason, "non-unit observation weights")
})

test_that("saved screening settings need evidence and cannot silently reverse the rater flag", {
  d <- load_mfrmr_data("example_core")
  wf <- step_mfrm_measure(mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score"))
  diagnose <- function(x, method) step_mfrm_diagnose(x, fit_method = method,
    mnsq_range = c(.99, 1.01), zstd_limit = 0)
  w <- diagnose(wf, "posterior")
  before <- w$diagnostics$raters
  expect_identical(before$DiagnosticFlag[1], "Above Upper Fit Bound")
  expect_identical(diagnose(wf, "plugin")$diagnostics$raters$DiagnosticFlag[1], "Below Lower Fit Bound")
  old <- w
  old$diagnostics$fit_method <- old$diagnostics$raters$FitBasis <- NULL
  recovered <- summary(unserialize(serialize(old, NULL)))$rater_diagnostics
  expect_identical(recovered$InfitMnSq, before$InfitMnSq)
  expect_identical(recovered$DiagnosticFlag, before$DiagnosticFlag)
  old$diagnostics$mnsq_range <- old$diagnostics$zstd_limit <- NULL
  expect_warning(saved <- summary(old), "Recovered the limits")
  expect_identical(saved$fit_rules, w$diagnostics$fit_rules)
  old$diagnostics$fit_rules <- NULL
  expect_warning(held <- summary(old), "Run step_mfrm_diagnose")
  expect_null(held$rater_diagnostics)
  expect_error(suppressWarnings(plot(old, "raters", draw = FALSE)), "Run step_mfrm_diagnose")
  expect_identical(diagnose(old, "posterior")$diagnostics$fit_rules, w$diagnostics$fit_rules)
  bad <- w
  bad$diagnostics$fit_rules$Basis <- "plugin"
  expect_warning(held <- summary(bad), "inconsistent")
  expect_null(held$rater_diagnostics)

  one <- diagnose_mfrm(w$fit, mnsq_range = c(.99, 1.01))
  original <- summary(one)
  one$fit_method <- NULL
  expect_identical(summary(one)$fit_screen, original$fit_screen)
  expect_match(format_mfrm_table(one, "measures"), "Active fit basis: posterior")
  p <- plot(one, type = "fit_sensitivity")
  expect_identical(unique(attr(p, "sensitivity_table")$FitBasis), "posterior")
  one$measures$FitBasis <- NULL
  expect_error(summary(one), "Run diagnose_mfrm")
  expect_error(plot(one, type = "fit_sensitivity"), "Run diagnose_mfrm")
  expect_error(format_mfrm_table(one, "measures"), "Run diagnose_mfrm")
  expect_identical(summary(one, fit_method = "posterior")$fit_screen, original$fit_screen)
})

test_that("a rater card separates a locally supported screen from overall severity", {
  d <- load_mfrmr_data("example_core")
  d$Score[d$Rater == "R01"] <- 4L
  idx <- d$Rater == "R02"
  d$Score[idx] <- ifelse(d$Score[idx] > 2, 3L, 2L)
  fs <- c("Rater", "Criterion")
  f <- suppressWarnings(fit_mfrm(d, "Person", fs, "Score", rating_min = 1, rating_max = 4))
  base <- mfrm_workflow(d, "Person", fs, "Score", fit = f)
  w <- step_mfrm_diagnose(base, readiness_scope = "partial")
  card <- render_mfrm_report(w, rater = "R02")
  expect_match(card, "Below Lower Fit Bound")
  expect_match(card, "Local screening applies only within component 1")
  expect_match(card, "posterior-integrated Infit")
  expect_false(grepl("Severity and model fit are on hold", card, fixed = TRUE))
  expect_match(render_mfrm_report(w, rater = "R01"), "Severity and model fit are on hold")
  strict <- step_mfrm_diagnose(base, readiness_scope = "strict")
  expect_match(render_mfrm_report(strict, rater = "R02"), "Severity and model fit are on hold")
})
