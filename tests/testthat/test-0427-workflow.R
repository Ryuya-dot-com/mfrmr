test_that("agreement and contrast overlap use current performance IDs after reload", {
  d <- transform(load_mfrmr_data("example_core"), Recording = Person, Wave = 1L)
  fs <- c("Rater", "Criterion")
  f <- fit_mfrm(d, "Person", fs, "Score", rating_min = 1, rating_max = 4)
  w <- step_mfrm_diagnose(mfrm_workflow(d, "Person", fs, "Score", occasion = "Wave", fit = f))
  observed <- "Observed inter-rater agreement"
  expected <- "Expected agreement and model-based kappa"
  check <- function(x) summary(x, response_id = "Recording",
    facet_contrasts = list(r12 = c(R01 = 1, R02 = -1)))$report_tables
  a <- check(w)
  expect_equal(a[["Main facet contrasts"]]$SharedResponses, 48L)
  expect_equal(c(a[[expected]]$Units, a[[expected]]$Pairs), c(192, 1152))
  expect_equal(unique(a[[observed]]$RatersWithPairs), 4L)
  unit <- "Person + Criterion + Wave + Recording"
  expect_true(all(a[[observed]]$AgreementUnit == unit))
  expect_identical(a[[expected]]$AgreementUnit, unit)

  saved <- unserialize(serialize(w, NULL))
  saved$diagnostics$report_statistics$agreement$summary$RatersWithPairs <- NULL
  expect_equal(unique(summary(saved)$report_tables[[observed]]$RatersWithPairs), 4L)
  saved$data$Recording <- paste(d$Person, d$Rater)
  b <- check(saved)
  expect_equal(b[["Main facet contrasts"]]$SharedResponses, 0L)
  expect_null(b[[observed]])
  expect_null(b[[expected]])
  held <- b[["Agreement availability"]]
  expect_match(held$Reason, "No rating units")
  expect_identical(held$AgreementUnit, unit)
  md <- render_mfrm_report(saved, response_id = "Recording", include_rater_cards = FALSE)
  expect_match(md, "No rating units")
  expect_match(md, unit, fixed = TRUE)
  expect_false(grepl("ExactAgreement|ObservedExact", md))
  expect_error(summary(saved, response_id = "Absent"), "response_id")
  expect_error(summary(saved, response_id = "Rater"), "response_id")

  # Only one rater pair shares the same recording. Check its two rates
  # directly from the observed grades and independent category probabilities.
  i <- which(d$Rater == "R01")
  j <- which(d$Rater == "R02")
  stopifnot(identical(d$Person[i], d$Person[j]), identical(d$Criterion[i], d$Criterion[j]))
  saved$data$Recording[j] <- saved$data$Recording[i]
  p <- predict(f, type = "probs")
  ctab <- summary(saved, response_id = "Recording")$report_tables
  expect_equal(ctab[[expected]]$Pairs, length(i))
  expect_equal(unique(ctab[[observed]]$Raters), 4L)
  expect_equal(unique(ctab[[observed]]$RatersWithPairs), 2L)
  expect_match(render_mfrm_report(saved, response_id = "Recording", include_rater_cards = FALSE), "RatersWithPairs")
  expect_equal(ctab[[observed]]$Estimate[1], mean(d$Score[i] == d$Score[j]))
  expect_equal(ctab[[expected]]$ExpectedExact, mean(rowSums(p[i, ] * p[j, ])))
  default <- summary(saved)$report_tables[[expected]]
  expect_equal(default$Pairs, 1152)
  expect_identical(default$ResponseIdentifier, "unspecified")
  saved$data$Wave[j] <- 2L
  expect_null(check(saved)[[observed]])

  # A single shared unit contributes to exact agreement even when kappa is unavailable.
  one <- data.frame(Person = c(1, 1, 2, 3), Rater = LETTERS[1:4], Score = 1:4)
  tab <- interrater_agreement(one, metric = "exact", categories = 1:4)
  expect_equal(nrow(tab$pairwise), 0L)
  expect_equal(unlist(tab$summary[1, c("Units", "Raters", "RatersWithPairs")], use.names = FALSE), c(1, 4, 2))
})

test_that("unresolved repeats cannot turn pending decisions into passes", {
  d <- load_mfrmr_data("example_core")
  x <- d[d$Person != "P001" | seq_len(nrow(d)) == 1L, ]
  run <- function(data, ...) mfrm_analysis(data, "Person", c("Rater", "Criterion"), "Score",
    rating_min = 1, rating_max = 4, cut_scores = list(fair = 2.5), ...)
  people <- function(w) attr(plot(w, "persons", draw = FALSE), "person_decisions")
  one <- run(x)
  dup <- rbind(x, x[1, ])
  expect_warning(held <- run(dup), "Repeated person-facet cells")
  held <- unserialize(serialize(held, NULL))
  a <- summary(held)$decisions
  z <- people(held)
  p <- z[z$Person == "P001", ]
  expect_equal(c(p$PositiveRatings, p$DecisionRatings), c(2, 1))
  expect_identical(p$Decision, "Pending")
  expect_identical(p$DecisionReason, "repeated_rating_cells_require_review")
  expect_true(is.na(p$ModelScreenValue) && !p$ModelIntervalAvailable)
  expect_equal(c(a$DecisionEligible, a$PendingCount, a$PassCount), c(47, 1, 25))
  expect_equal(a$DecisionEligible, summary(one)$decisions$DecisionEligible)
  expect_equal(c(a$RepeatedCellPersons, a$InsufficientExposureCount), c(1, 1))
  expect_true(all(z$Decision[z$Person != "P001"] != "Pending"))
  expect_match(render_mfrm_report(held, include_rater_cards = FALSE), "unresolved repeated rating cells")
  low <- step_mfrm_diagnose(held, cut_scores = list(fair = 2.5), min_obs_for_decision = 1L)
  expect_equal(summary(low)$decisions$PendingCount, 1L)

  other <- run(rbind(x, transform(x[1, ], Rater = "R02")))
  verified <- run(dup, measure = list(repeated_ratings = "independent"))
  for (w in list(other, verified)) {
    p <- subset(people(w), Person == "P001")
    expect_equal(p$DecisionRatings, 2L)
    expect_identical(p$Decision, "Pass")
    expect_identical(p$DecisionReason, "")
    expect_equal(summary(w)$decisions$DecisionEligible, 48L)
  }
})

test_that("G-study inclusion checks the original rubric on its own complete rows", {
  d <- transform(load_mfrmr_data("example_core"), Weight = 1, Other = Score * 10)
  d$Weight[1L] <- 0
  d$Score[1L] <- 99L
  fs <- c("Rater", "Criterion")
  run <- function(x, ...) mfrm_analysis(x, "Person", fs, "Score",
    rating_min = 1, rating_max = 4, measure = list(weight = "Weight"), ...)
  expect_warning(expect_warning(w <- run(d), "Omitted 1"), "99 at input row 1.*outside the declared rubric")
  expect_equal(w$fit$n_obs, 767L)
  expect_equal(nrow(augment(w)), 767L)
  expect_null(w$gtheory)
  expect_match(summary(w)$gtheory_reason, "768 complete rows")
  expect_match(render_mfrm_report(w, include_rater_cards = FALSE), "outside the declared rubric")
  expect_error(mfrm_d_study(w), "outside the declared rubric")
  expect_warning(fixed <- step_mfrm_gtheory(w, g_facet_roles = c(Rater = "random", Criterion = "fixed")),
                 "outside the declared rubric")
  expect_null(fixed$gtheory)
  expect_warning(reused <- step_mfrm_gtheory(w, g_data = d), "99 at input row 1")
  expect_null(reused$gtheory)
  # This supplied sample has exactly as many rows as the calibration.
  expect_warning(reordered <- step_mfrm_gtheory(w, g_data = d[767:1, ]), "99 at input row 767")
  expect_null(reordered$gtheory)

  alt <- step_mfrm_gtheory(w, g_scores = "Other")
  expect_equal(alt$gtheory$n_obs, 768L)
  expect_equal(glance(step_mfrm_gtheory(w, g_data = d, g_scores = "Other"))$phi_coef, glance(alt)$phi_coef)
  pilot <- transform(d, Person = paste0("pilot-", Person), Score = Other)
  expect_equal(glance(step_mfrm_gtheory(w, g_data = pilot))$phi_coef, glance(alt)$phi_coef)
  expect_equal(glance(alt)$phi_coef, mfrm_g_study(d, "Other", facets = fs, method = "urgenova")$g_study_summary$Phi)
  coded <- suppressWarnings(run(d, missing_codes = 99L))
  d$Score[1L] <- NA_integer_
  omitted <- suppressWarnings(run(d))
  expect_equal(coded$gtheory$n_obs, 767L)
  expect_equal(coded$gtheory$d_study, omitted$gtheory$d_study)
  expect_equal(fitted(w), fitted(omitted))

  # An earlier workflow may already contain projections from the invalid score.
  d$Score[1L] <- 99L
  stale <- w
  stale$gtheory <- mfrm_g_study(d, "Score", facets = fs, method = "urgenova")
  stale$gtheory$input_source <- "supplied G-Study data"
  stale <- unserialize(serialize(stale, NULL))
  expect_true(is.na(glance(stale)$phi_coef))
  expect_match(summary(stale)$gtheory_reason, "outside the declared rubric")
  stale$gtheory$input_source <- "ratings"
  stale <- unserialize(serialize(stale, NULL))
  expect_true(is.na(glance(stale)$phi_coef))
  expect_match(summary(stale)$gtheory_reason, "outside the declared rubric")
})

test_that("a G-study before measurement checks the rubric on rows complete for its facets", {
  d <- load_mfrmr_data("example_core")
  d$Criterion[1L] <- NA
  d$Score[1L] <- 99L
  fs <- c("Rater", "Criterion")
  make <- function(...) suppressWarnings(mfrm_workflow(d, "Person", fs, "Score",
    rating_min = 1, rating_max = 4, ...))
  w <- make()
  expect_equal(step_mfrm_gtheory(w)$gtheory$n_obs, 767L)
  expect_warning(held <- step_mfrm_gtheory(w, g_facets = "Rater"), "99 at input row 1")
  expect_null(held$gtheory)
  expect_warning(held <- step_mfrm_gtheory(w, g_facets = "Rater", g_data = d), "99 at input row 1")
  expect_null(held$gtheory)
  old <- w
  old$gtheory <- mfrm_g_study(d, "Score", facets = "Rater", method = "urgenova")
  old$gtheory$input_source <- "ratings"
  expect_true(is.na(glance(unserialize(serialize(old, NULL)))$phi_coef))
  coded <- step_mfrm_gtheory(make(missing_codes = list(score = 99)), g_facets = "Rater")
  expect_equal(coded$gtheory$n_obs, 767L)
  expect_equal(glance(coded)$phi_coef, mfrm_g_study(d[-1, ], "Score", facets = "Rater",
    method = "urgenova")$g_study_summary$Phi)
})

test_that("extracting a saved workflow leaves decisions to the current reporting or plot rule", {
  d <- load_mfrmr_data("example_core")
  w <- mfrm_analysis(d, "Person", c("Rater", "Criterion"), "Score", cut_scores = list(fair = 2.5))
  w <- unserialize(serialize(w, NULL))
  w$diagnostics$decisions$PassCount <- -1L
  w$diagnostics$min_obs_for_decision <- 99L
  w$diagnostics$report_statistics$reliability$ModelReliability <- -1
  before <- serialize(w, NULL)
  people <- tidy(w, "persons")
  expect_equal(nrow(people), glance(w)$n_person)
  pending <- plot(w, "persons", draw = FALSE)
  expect_true(all(attr(pending, "person_decisions")$Decision == "Pending"))
  override <- plot(w, "persons", draw = FALSE, min_obs_for_decision = 2L)
  expect_equal(attr(override, "person_decisions")$Decision == "Pass", people$fair_m >= 2.5)
  report <- summary(w)
  tab <- report$report_tables[["Separation, strata, and fixed-effect homogeneity"]]
  expect_true(any(is.finite(tab$ModelReliability)) && all(tab$ModelReliability >= 0, na.rm = TRUE))
  expect_true(is.na(report$decisions$PassCount) && report$decisions$DecisionEligible == 0L)
  expect_identical(serialize(w, NULL), before)
  w$diagnostics$min_obs_for_decision <- -1
  expect_error(tidy(w, "persons"), "min_obs_for_decision")
  expect_error(glance(w), "min_obs_for_decision")
})
