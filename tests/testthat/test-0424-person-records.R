test_that("the assignment roster includes people with no retained ratings", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  names(d)[2] <- "ID"
  plan <- d[c("ID", fs)]
  d$Score[d$ID == "P001"] <- NA
  d$Score[2] <- 99
  rec <- list(plan = plan, rater = "Rater", missing = "random",
              dependence = "independent", sharing = "random")
  review <- function(r) describe_mfrm_data(d, "ID", fs, "Score", missing_codes = 99,
                                          rating_records = r)$person_intervals
  z <- review(rec)
  expect_identical(z$status, "conditional")
  expect_equal(nrow(z$missing_cells), 17L)
  expect_equal(z$by_person$Missing[match(c("P001", "P002"), z$by_person$Person)], c(16, 1))
  expect_warning(f <- fit_mfrm(d, "ID", fs, "Score", missing_codes = 99,
                               spec = list(rating_records = rec)), "Omitted 17")
  p <- f$person_intervals$by_person
  expect_equal(nrow(p), 48L)
  expect_equal(p$InferenceReason[p$Person == "P001"], "no_usable_ratings")
  expect_equal(p$Raters[p$Person == "P001"], 0)
  expect_equal(p$RatingsBeyondFirstPerRater[p$Person == "P002"], 11)
  expect_equal(f$person_intervals$missing_cells, z$missing_cells)
  expect_true(all(is.finite(confint(f, component = "person"))))
  rec$missing <- "none"
  expect_true("missing_record_conflict" %in% review(rec)$hold_codes)
  rec$missing <- "unknown"
  expect_identical(review(rec)$status, "review")
  rec$plan <- plan[-3, ]
  expect_equal(nrow(review(rec)$unexpected_cells), 1)
  expect_true("unplanned_ratings" %in% review(rec)$hold_codes)
  rec$plan <- rbind(plan, plan[1, ])
  expect_error(review(rec), "duplicate planned cells")
  expect_error(review(list(missing = "missing")), "missing")
  expect_error(review(list(dependence = "halo", dependence = "unknown")), "named")
})

test_that("the first score is checked on the rubric even with a connected replacement", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  lev <- c(0, .5, 1.5, 2)
  d$Score <- lev[d$Score]
  first <- as.integer(sub("P", "", d$Person)) %% 4L + 1L
  plan <- d[c("Person", fs)]
  plan$Initial <- d$Rater == paste0("R0", first)
  total <- with(d[plan$Initial, ], tapply(Score, Person, sum))
  plan$Selected <- unname(as.vector(total[d$Person] <= 4))
  keep <- plan$Initial | (plan$Selected & d$Rater == paste0("R0", first %% 4L + 1L))
  plan <- plan[keep, ]
  d <- d[keep, ]
  r <- list(plan = plan[rev(seq_len(nrow(plan))), ], rater = "Rater",
            dependence = "independent", sharing = "score", missing = "none", cutoff = 4)
  fit <- function(x, rec) fit_mfrm(x, "Person", fs, "Score", rating_levels = lev, rating_records = rec)
  describe <- function(rec) describe_mfrm_data(d, "Person", fs, "Score",
      rating_levels = lev, rating_records = rec)$person_intervals
  a <- fit(d, r)
  expect_true(a$readiness$ready)
  expect_identical(a$person_intervals$status, "conditional")
  expect_identical(describe(r)$status, "conditional")
  expect_true(all(is.finite(confint(a, component = "person"))))
  lost <- d$Person == d$Person[which(plan$Selected)[1]] & plan$Initial
  b <- fit(d[!lost, ], r)
  expect_false(b$readiness$ready)
  expect_true("initial_ratings_unavailable" %in% b$readiness$reason_codes)
  expect_true("initial_ratings_unavailable" %in% b$person_intervals$hold_codes)
  expect_true(all(is.na(confint(b, component = "person"))))
  expect_equal(nrow(b$person_intervals$missing_cells), 4L)
  r$cutoff <- 0
  expect_true("selection_rule_conflict" %in% describe(r)$hold_codes)
  r$cutoff <- NULL
  expect_true("selection_rule_unverified" %in% describe(r)$reason_codes)
  r$sharing <- "quota"
  expect_identical(describe(r)$status, "review")
  r$plan$Selected[1] <- NA
  expect_true("selection_history_conflict" %in% describe(r)$hold_codes)
  r$plan$Initial <- as.integer(r$plan$Initial)
  expect_error(describe(r), "logical")
  r$plan$Initial <- NULL
  expect_true("selection_history_unverified" %in% describe(r)$hold_codes)
  r$plan <- NULL
  expect_true("selection_history_unverified" %in% describe(r)$hold_codes)
})

test_that("lost first readings do not conceal other people's cutoff violations", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  r <- as.integer(sub("P", "", d$Person)) %% 4L
  first <- d$Rater == sprintf("R%02d", r + 1L)
  extra <- d$Rater == sprintf("R%02d", (r + 1L) %% 4L + 1L)
  total <- tapply(d$Score[first], d$Person[first], sum)[d$Person]
  for (k in 1:2) {
    keep <- first | (total <= 8 & extra & d$Criterion %in% c("Content", "Organization")[seq_len(k)])
    plan <- transform(d[keep, c("Person", fs)], Initial = first[keep], Selected = total[keep] <= 8)
    x <- d[keep & !(first & total <= 6), ]
    rec <- list(plan = plan, rater = "Rater", dependence = "independent",
                sharing = "score", missing = "score", cutoff = 7)
    pre <- describe_mfrm_data(x, "Person", fs, "Score", rating_records = rec)$person_intervals
    fit <- fit_mfrm(x, "Person", fs, "Score", rating_records = rec)
    expect_false(fit$readiness$ready)
    expect_true("score_dependent_missing" %in% fit$readiness$reason_codes)
    # Six complete totals of eight violate the declared cutoff of seven.
    expect_equal(sum(pre$by_person$InitialObserved == 0), 8L)
    expect_true(all(c("initial_ratings_unavailable", "selection_rule_conflict") %in% pre$hold_codes))
    expect_identical(fit$person_intervals$hold_codes, pre$hold_codes)
    expect_true(all(is.na(confint(fit, "person"))))
    rec$cutoff <- 8
    ok <- describe_mfrm_data(x, "Person", fs, "Score", rating_records = rec)$person_intervals
    expect_false("selection_rule_conflict" %in% ok$reason_codes)
  }
})

test_that("only complete, unambiguous initial totals can contradict selection", {
  d <- data.frame(Person = c("A", "A", "A", "B", "B", "C", "C"),
                  Rater = c(1, 1, 2, 1, 1, 2, 2), Criterion = c(1, 2, 1, 1, 2, 1, 2),
                  Score = c(1, 1, 2, 2, 2, 2, 2))
  p <- transform(d[1:3], Initial = seq_len(nrow(d)) != 3L, Selected = d$Person == "A")
  check <- function(x, plan) {
    rec <- list(plan = plan, rater = "Rater", sharing = "score", cutoff = 2, missing = "random")
    audit <- function(y) describe_mfrm_data(y, "Person", c("Rater", "Criterion"), "Score",
        repeated_ratings = "independent", rating_records = rec)$person_intervals$hold_codes
    expect_false("selection_rule_conflict" %in% audit(x))
    x$Score[x$Person == "C"] <- 1
    expect_true("selection_rule_conflict" %in% audit(x))
  }
  check(d[-4L, ], p) # B's remaining grade alone would trigger selection.
  duplicate <- transform(d[1L, ], Score = 2)
  check(rbind(duplicate, d), p)
  check(rbind(d, duplicate), p)
  check(d, transform(p, Initial = replace(Initial, 4L, NA)))
  check(d, transform(p, Selected = replace(Selected, Person == "A", NA)))
  check(d, transform(p, Selected = replace(Selected, 4L, TRUE)))
  # B's two first ratings came from different raters.
  b <- transform(d, Rater = replace(Rater, 4L, 2), Score = replace(Score, Person == "B", 1))
  check(b, transform(p, Rater = b$Rater))
})

test_that("calibration readiness alone cannot authorize ability or reference intervals", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  ref <- unique(d[fs])
  for (m in c("EAP", "WLE")) {
    base <- fit_mfrm(d, "Person", fs, "Score", person_score = m)
    expect_identical(base$person_intervals$status, "review")
    expect_true("roster_unknown" %in% base$person_intervals$reason_codes)
    expect_true(all(is.finite(confint(base, component = "person"))))
    rec <- list(plan = d, rater = "Rater", dependence = "halo", missing = "score", sharing = "random")
    f <- fit_mfrm(d, "Person", fs, "Score", rating_records = rec, person_score = m)
    z <- f$person_intervals
    expect_true(f$readiness$ready)
    expect_identical(z$status, "withheld")
    expect_identical(z$identification$observation_process, "not_established")
    expect_setequal(z$hold_codes, c("local_dependence", "score_dependent_missing"))
    expect_false("Score" %in% names(f$encoding$rating_records$plan))
    expect_identical(summary(f)$person_intervals, z)
    expect_identical(diagnose_mfrm(f)$person_intervals, z)
    expect_identical(update(f)$person_intervals, z)
    expect_identical(f$person$Estimate, base$person$Estimate)
    expect_true(all(is.na(confint(f))))
    independent <- fit_mfrm(d, "Person", fs, "Score", rating_records = utils::modifyList(rec,
      list(dependence = "independent")), person_score = m)
    expect_identical(confint(independent), confint(base))
    expect_true(all(is.na(f$person$ModelSE)))
    ci <- confint(f, component = "person", parm = 1:3)
    expect_true(all(is.na(ci)))
    expect_named(attr(ci, "reason_code"), rownames(ci))
    expect_true(all(grepl("local_dependence", attr(ci, "reason_code"))))
    score <- function(x) fair_average_table(x, reference_plan = ref, fair_se = TRUE)
    y <- score(f)
    expect_identical(y$reference_scores$Estimate, score(base)$reference_scores$Estimate)
    expect_true(all(is.na(y$reference_scores[c("Lower", "Upper")])))
    expect_true(all(grepl("score_dependent_missing", y$reference_scores$InferenceReason)))
    expect_true(all(is.na(y$raw_by_facet$Person$SE)))
    expect_output(print(y), "local_dependence")
    f$person_intervals <- NULL
    expect_true(all(is.na(confint(f, component = "person"))))
    expect_true(all(is.na(predict(f, type = "wle")$SE)))
  }
})

test_that("workflow remeasurement preserves the record audit and accepts reordered columns", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  plan <- tibble::as_tibble(d[c("Criterion", "Person", "Rater", "Study")])
  w <- mfrm_analysis(d, "Person", fs, "Score", expected_design = plan,
                     measure = list(rating_records = list(dependence = "halo")))
  expect_true("local_dependence" %in% w$fit$person_intervals$hold_codes)
  expect_identical(step_mfrm_measure(w)$fit$person_intervals, w$fit$person_intervals)
  expect_error(step_mfrm_measure(w, rating_records = list(plan = plan[-1, ])), "single assignment")
})
