test_that("the viewer distinguishes record checks from individual interval exceptions", {
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  records <- list(plan = d[c("Person", facets)], missing = "random",
                  sharing = "random", dependence = "independent")
  fit <- function(x, r = records) fit_mfrm(x, "Person", facets, "Score", rating_records = r)
  ready <- .mfrm_viewer_readiness(fit(d))
  expect_identical(names(ready), c("Scope", "Code", "Meaning", "Action", "Section"))
  expect_identical(nrow(ready), 0L)

  s <- summary(fit(d, NULL))
  review <- .mfrm_viewer_readiness(s)
  expect_true(s$readiness$ready)
  expect_true(all(review$Scope == "Person intervals"))
  expect_identical(review$Code, s$person_intervals$checks$Reason)
  expect_identical(review$Action, s$person_intervals$checks$Action)
  expect_true(all(startsWith(review$Meaning, "Review needed.")))

  missing <- d[!d$Person %in% c("P001", "P002"), ]
  local <- .mfrm_viewer_readiness(fit(missing))
  expect_identical(local$Code, "no_usable_ratings")
  expect_identical(local$Section, "Data audit")
  expect_false(any(grepl("P001|P002", unlist(local))))
  records$missing <- "score"
  complete <- .mfrm_viewer_readiness(fit(d))
  expect_identical(complete$Scope, "Person intervals")
  expect_identical(complete$Code, "score_dependent_missing")
  expect_match(complete$Meaning, "withheld")
  held <- .mfrm_viewer_readiness(fit(missing))
  expect_identical(held$Scope, c("Calibration", "Person intervals"))
  expect_identical(held$Code, rep("score_dependent_missing", 2))
  expect_match(held$Meaning[2], "withheld")
})

test_that("replaying the population warning does not implicate a particular facet", {
  d <- load_mfrmr_data("example_core")
  d$Pool <- ifelse(d$Person %in% unique(d$Person)[1:24], "A", "B")
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion", "Pool"), "Score", method = "MML")
  replay <- eval(parse(text = deparse(.mfrm_viewer_readiness)), envir = baseenv())
  x <- replay(summary(fit))
  expect_identical(x, .mfrm_viewer_readiness(fit))
  link <- x[x$Code == "population_assumption_linked", ]
  expect_identical(link$Scope, c("Calibration", "Person intervals"))
  expect_true(all(link$Section == "Design"))
  expect_true(all(grepl("population", link$Meaning)))
  expect_false(any(grepl("rater|criterion|pool", c(link$Meaning, link$Action), ignore.case = TRUE)))
})

test_that("unfamiliar reasons remain visible alongside known checks in each scope", {
  s <- list(readiness = list(reason_codes = c("unobserved_step_category", "future_code")),
            person_intervals = list(
              checks = data.frame(Reason = "new_record_check", Status = "review",
                                  Action = "Read the original assignment log."),
              by_person = data.frame(InferenceReason = c("new_record_check; fixed_by_design",
                                                         "fixed_by_design", NA, ""))))
  x <- .mfrm_viewer_readiness(s)
  expect_identical(x$Code, c("unobserved_step_category", "future_code",
                             "new_record_check", "fixed_by_design"))
  expect_identical(x$Section, c("Category curves", "Methods", "Methods", "Measures"))
  expect_identical(x$Action[3], s$person_intervals$checks$Action)
  expect_false(anyNA(x))
  expect_true(all(nzchar(unlist(x))))
})
