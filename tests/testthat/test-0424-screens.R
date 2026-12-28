test_that("the same calibration yields the same two fit screens at every entry", {
  d <- load_mfrmr_data("example_operational")
  fs <- c("Rater", "Criterion")
  limits <- c(.85, 1.15)
  w <- mfrm_analysis(d, "Person", fs, "Score", rating_min = 1, rating_max = 4,
                     diagnose = list(mnsq_range = limits))
  one <- diagnose_mfrm(w$fit, mnsq_range = limits)
  s <- summary(one)
  rf <- subset(s$fit_screen, Facet == "Rater")
  rt <- w$diagnostics$raters
  expect_identical(rf$Level, rt$Level)
  expect_identical(rf$Flagged, rt$MnSqFlagged)
  expect_identical(rf$JointFitFlagged, rt$JointFitFlagged)
  expect_setequal(rt$Level[rt$MnSqFlagged], c("R02", "R03", "R05"))
  expect_false(any(rt$JointFitFlagged))
  expect_false(any(rt$ScreenFlagged))
  rules <- subset(s$fit_rules, Facet == "Rater")
  expect_equal(rules$Rule, c("infit_or_outfit", "infit_and_zstd"))
  expect_equal(rules$Flagged, c(3L, 0L))
  expect_equal(rules$Evaluated, c(6L, 6L))
  expect_identical(rules$Total, rules$Evaluated + rules$Withheld)
  rownames(rules) <- NULL
  expect_identical(summary(w)$fit_rules, rules)
  expect_output(print(w), "Infit or Outfit flagged 3/6")
  expect_output(print(s), "flagged 0/6")
  # Reevaluation is independent of the cached flags, the fit basis and rounding.
  w$diagnostics$fit_rules <- NULL
  w$diagnostics$raters$JointFitFlagged <- TRUE
  expect_identical(summary(unserialize(serialize(w, NULL)))$fit_rules, rules)
  z <- step_mfrm_diagnose(w, fit_method = "plugin", mnsq_range = limits, zstd_limit = .8)
  alt <- summary(one, fit_method = "plugin", zstd_limit = .8, digits = 1)
  tab <- subset(alt$fit_screen, Facet == "Rater")
  expect_identical(z$diagnostics$raters$JointFitFlagged, tab$JointFitFlagged)
  expect_identical(z$diagnostics$raters$MnSqFlagged, tab$MnSqFlagged)
})

test_that("either mean square and the joint fit rule retain distinct denominators", {
  rf <- data.frame(Estimate = 0, Facet = "Rater", Level = letters[1:6],
                   InfitMnSq = c(.7, 1.3, .69, 1.31, NA, 1),
                   OutfitMnSq = c(1.31, .7, NA, 1, .1, NA),
                   InfitZSTD = c(2, -2, -2, NA, 0, NA))
  r <- .mfrm_classify_raters(rf, "plugin", c(.7, 1.3), 2)
  expect_identical(r$MnSqFlagged, c(TRUE, FALSE, TRUE, TRUE, TRUE, NA))
  expect_identical(r$JointFitFlagged, c(FALSE, FALSE, TRUE, NA, NA, FALSE))
  expect_equal(r$JointFitReason[4:5], c("Infit ZSTD unavailable", "Infit MnSq unavailable"))
  expect_identical(r$MnSqReason[6], "MnSq unavailable")
  held <- .mfrm_classify_raters(rf, "plugin", c(.7, 1.3), 2, FALSE, "optimizer_not_converged")
  expect_true(all(is.na(held$MnSqFlagged) & is.na(held$JointFitFlagged)))
  expect_true(all(held$MnSqReason == "optimizer_not_converged"))
  counts <- .mfrm_fit_rule_counts(held, "plugin", c(.7, 1.3), 2)
  expect_true(all(is.na(counts$Flagged) & counts$Withheld == 6L))
  location <- transform(rf, Estimate = c(6, rep(0, 5)), InfitMnSq = 1,
                        OutfitMnSq = 1, InfitZSTD = 0)
  loc <- .mfrm_classify_raters(location, "plugin", c(.7, 1.3), 2)
  expect_false(any(loc$JointFitFlagged | loc$MnSqFlagged))
  expect_true(.tidymfrm_rater_flags(loc)[1L])
})

test_that("person fit distinguishes a failed calculation from a requested omission", {
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score")
  expect_identical(diagnose_mfrm(f)$person_fit_status, "computed")
  skip <- diagnose_mfrm(f, include_person_fit = FALSE)
  expect_identical(summary(skip)$person_fit_status, "not_requested")
  expect_null(skip$person_fit)
  skip$person_fit_status <- NULL
  expect_identical(summary(skip)$person_fit_status, "unknown")
  local_mocked_bindings(.mfrm_compute_person_fit = function(...) stop("test failure"),
                        .package = "mfrmr")
  fail <- diagnose_mfrm(f)
  expect_null(fail$person_fit)
  expect_identical(summary(fail)$person_fit_status, "failed")
  expect_identical(fail$person_fit_reason, "test failure")
  expect_output(print(fail), "Person fit calculation failed")
  expect_error(compute_person_fit_indices(fail), "test failure")
})

test_that("both fit rules respect the local readiness mask in raters and plots", {
  d <- load_mfrmr_data("example_core")
  d$Score[d$Rater == "R01"] <- 4L
  fs <- c("Rater", "Criterion")
  f <- suppressWarnings(fit_mfrm(d, "Person", fs, "Score", rating_min = 1, rating_max = 4))
  base <- mfrm_workflow(d, "Person", fs, "Score", fit = f)
  strict <- step_mfrm_diagnose(base)
  expect_true(all(is.na(strict$diagnostics$fit_rules$Flagged)))
  part <- step_mfrm_diagnose(base, readiness_scope = "partial")
  rules <- part$diagnostics$fit_rules
  expect_identical(rules$Withheld, c(1L, 1L))
  expect_identical(rules$Evaluated, c(3L, 3L))
  one <- summary(diagnose_mfrm(f, readiness_scope = "partial"))
  a <- subset(one$fit_screen, Facet == "Rater")
  expect_identical(a$JointFitFlagged, part$diagnostics$raters$JointFitFlagged)
  expect_identical(a$MnSqFlagged, part$diagnostics$raters$MnSqFlagged)
  expect_true(nzchar(a$JointFitReason[a$Level == "R01"]))
  p <- plot(part, "raters", draw = FALSE)
  expect_true(any(grepl("1 withheld", attr(p, "mfrm_notes"), fixed = TRUE)))
})

test_that("a facet called Person remains distinct from the actual examinee column", {
  d <- load_mfrmr_data("example_core")
  names(d)[match(c("Person", "Rater"), names(d))] <- c("Student", "Person")
  # Use the same four IDs for raters and examinees to exercise both keys.
  ids <- unique(d$Student)[1:4]
  d$Person <- ids[match(d$Person, unique(d$Person))]
  f <- fit_mfrm(d, "Student", c("Person", "Criterion"), "Score")
  dg <- diagnose_mfrm(f)
  expect_identical(dg$reliability$Facet, c("Student", "Person", "Criterion"))
  sc <- summary(dg)$fit_screen
  expect_setequal(sc$Facet, c("Person", "Criterion"))
  expect_identical(sc$Level[sc$Facet == "Person"], ids)
  expect_true(all(sc$Persons == 48L & sc$RatingRows == 192L))
  s <- summary(dg, reference = dg$measures)
  st <- subset(s$fit_screen, Facet == "Student")
  expect_equal(nrow(st), 48L)
  expect_true(all(st$Persons == 1L & st$RatingRows == 16L))
  expect_true(all(s$fit_checks$Agree))
  p <- plot(dg, facet = "Person")
  expect_setequal(p$data$Level, ids)
  old <- dg
  old$measures$Facet[old$measures$Facet == "Student"] <- "Person"
  expect_error(summary(old), "two roles")
  expect_error(plot(old), "two roles")
})
