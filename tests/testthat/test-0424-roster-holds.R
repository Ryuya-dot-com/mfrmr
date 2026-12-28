test_that("equivalent assignment plans reconcile by the whole key and keep their flags", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  p <- d[c("Person", fs)]
  q <- p[nrow(p):1L, rev(names(p))]
  q$Rater <- factor(q$Rater)
  q$Person <- paste0(" ", q$Person, " ")
  rec <- list(plan = p, rater = "Rater", sharing = "none", dependence = "independent", missing = "none")
  check <- function(plan, r = rec) describe_mfrm_data(d, "Person", fs, "Score",
                          expected_design = plan, rating_records = r)$person_intervals
  expect_identical(check(q), check(p))
  w <- mfrm_analysis(d, "Person", fs, "Score", expected_design = q,
                     measure = list(rating_records = rec))
  expect_true(all(is.finite(confint(w, component = "person"))))
  expect_identical(glance(w)$person_interval_status, "conditional")
  expect_true(is.na(glance(w)$person_interval_reason))
  wrong <- q
  wrong$Person[1] <- "another"
  expect_error(check(wrong), "single assignment")
  dup <- q
  dup[1, ] <- dup[2, ]
  expect_error(check(dup), "single assignment")
  for (flag in c("Initial", "Selected")) {
    q1 <- q
    q1[[flag]] <- flag == "Initial"
    expect_identical(check(q1)$status, "conditional")
    q1[[flag]][1L] <- !q1[[flag]][1L]
    expect_identical(check(q1)$hold_codes, "selection_history_conflict")
    r <- rec
    r$plan[[flag]] <- rev(q1[[flag]])
    expect_identical(check(q1, r)$hold_codes, "selection_history_conflict")
    expect_identical(check(q, r)$status, "withheld")
    r$plan[[flag]] <- q1[[flag]]
    expect_error(check(q1, r), "single assignment")
    q1[[flag]] <- as.integer(q1[[flag]])
    expect_error(check(q1), "logical columns")
  }
})

test_that("a facet named like a selection flag is an ID, including on saved fits", {
  d <- load_mfrmr_data("example_core")
  names(d)[names(d) == "Criterion"] <- "Selected"
  fs <- c("Rater", "Selected")
  p <- d[c("Person", fs)]
  r <- list(plan = p, rater = "Rater", sharing = "none", missing = "none", dependence = "independent")
  expect_identical(describe_mfrm_data(d, "Person", fs, "Score", rating_records = r)$person_intervals$status,
                   "conditional")
  r$plan$Initial <- TRUE
  r$plan$Initial[1L] <- FALSE
  w <- mfrm_analysis(d, "Person", fs, "Score", measure = list(rating_records = r))
  w <- unserialize(serialize(w, NULL))
  for (x in list(w, w$fit)) {
    z <- glance(x)
    expect_true(z$inference_ready)
    expect_identical(z$person_interval_status, "withheld")
    expect_match(z$person_interval_reason, "selection_history_conflict")
    expect_true(all(is.na(confint(x, component = "person"))))
  }
})
