exercise_viewer <- new.env(parent = baseenv())
for (file in c("exercises.R", "identification.R")) {
  sys.source(system.file("viewer", file, package = "mfrmr", mustWork = TRUE), exercise_viewer)
}
exercise_data <- lapply(exercise_viewer$problem_examples, function(ex) eval(ex$source, baseenv()))
exercise_fit <- function(x) {
  fit_mfrm(x, "Person", c("Rater", "Criterion"), "Score", model = "RSM",
           method = "MML", rating_min = 1L, rating_max = 4L)
}

test_that("each exercise reproduces its ratings from its saved expression", {
  for (id in names(exercise_data)) {
    ex <- exercise_viewer$problem_examples[[id]]
    code <- deparse(ex$source, control = c("keepInteger", "niceNames", "digits17"))
    x <- exercise_data[[id]]
    expect_identical(eval(parse(text = code), baseenv()), x)
    expect_identical(names(x), c("Person", "Rater", "Criterion", "Score"))
    expect_setequal(unique(x$Score), 1:4)
    expect_true(is.character(ex$answer) && length(ex$answer) == 1L && nzchar(ex$answer))
  }
})

test_that("a common set of criteria still leaves the between-team contrast unsupported", {
  x <- exercise_data$split
  assignments <- table(x$Person, x$Rater)
  expect_identical(rownames(assignments), sprintf("P%03d", 1:48))
  expect_identical(colnames(assignments), c("R01", "R02", "R03", "R04"))
  expect_identical(x$Person %in% sprintf("P%03d", 1:24), x$Rater %in% c("R01", "R02"))
  expect_true(all(table(x$Person, x$Criterion) == 2L))
  expect_false(any(duplicated(x[c("Person", "Rater", "Criterion")])))
  expect_true(all(table(x$Rater, x$Criterion) == 24L))
  expect_warning(fit <- exercise_fit(x), "no shared persons")
  expect_true(glance(fit)$converged)
  expect_true("population_assumption_linked" %in% summary(fit)$readiness$reason_codes)
  cmp <- summary(mfrm_contrasts(fit, facet = "Rater",
    contrasts = list(Within = c(R02 = 1, R01 = -1), Across = c(R04 = 1, R01 = -1))))
  expect_equal(cmp$SharedPersons, c(24, 0))
  expect_identical(cmp$Status, c("provided", "inference_not_ready/population_assumption_linked"))
  expect_true(all(is.finite(c(cmp$Lower[1], cmp$Upper[1]))))
  expect_true(all(is.na(c(cmp$Lower[2], cmp$Upper[2]))))
})

test_that("confounding and disconnected groups are distinguishable before MML stops", {
  facets <- c("Rater", "Criterion")
  for (id in c("confounded", "disconnected")) {
    x <- exercise_data[[id]]
    links <- check_mfrm_connectivity(x, "Person", facets, "Score", rating_min = 1L,
                                     rating_max = 4L, model = "RSM", design_rank = TRUE)
    rank <- links$design_rank
    design <- stats::model.matrix(~ Person + Rater + Criterion, x)
    expect_equal(rank$rank, qr(design)$rank)
    findings <- exercise_viewer$viewer_identification(x, "Person", facets, rank)
    if (id == "confounded") {
      expect_equal(links$n_subsets, 1)
      expect_true(all(table(x$Person, x$Rater) == 1L))
      expect_identical(findings$Findings, "One-to-one confounding")
      expect_identical(findings$Effects, "Rater + Criterion")
    } else {
      expect_equal(links$n_subsets, 2)
      expect_true(all(findings$Findings == "Disconnected groups"))
      expect_setequal(findings$Effects, c("Person + Rater", "Person + Criterion", "Rater + Criterion"))
    }
    expect_error(exercise_fit(x), "rank-deficient")
  }
})

test_that("copied ratings trigger review even when estimation converges", {
  x <- exercise_data$duplicates
  expect_equal(c(nrow(x), sum(duplicated(x))), c(772, 4))
  expect_identical(which(duplicated(x) | duplicated(x, fromLast = TRUE)), 1:8)
  expect_equal(x[1:4, ], x[5:8, ], ignore_attr = TRUE)
  expect_warning(fit <- exercise_fit(x), "Repeated person-facet cells")
  expect_true(glance(fit)$converged)
  expect_true("repeated_rating_cells_require_review" %in% summary(fit)$readiness$reason_codes)
  expect_identical(glance(fit)$person_interval_status, "withheld")
})

test_that("a score unused by one rater remains on the shared scale", {
  x <- exercise_data$unused
  expect_equal(unname(table(x$Rater, x$Score)[, "4"]), c(39, 38, 30, 0))
  steps <- tidy(exercise_fit(x), component = "steps")
  expect_equal(nrow(steps), 3L)
  expect_true(all(steps$scale == "Common" & is.finite(steps$estimate)))
})

test_that("extreme totals have finite EAP measures with interval review", {
  x <- exercise_data$extreme
  expect_identical(x$Score[x$Person == "P001"], rep(1L, 16L))
  expect_identical(x$Score[x$Person == "P002"], rep(4L, 16L))
  fit <- exercise_fit(x)
  expect_identical(glance(fit)$score_method, "EAP")
  units <- tidy(fit, component = "persons")
  pair <- units[match(c("P001", "P002"), units$term), ]
  expect_equal(pair$extreme_flag, c(-1, 1))
  expect_true(all(is.finite(pair$estimate)) && pair$estimate[1] < pair$estimate[2])
  expect_identical(pair$person_interval_status, c("review", "review"))
})

test_that("the reversed scale stands out on both fit statistics in this example", {
  x <- exercise_data$reversed
  original <- mfrmr_example_core$Score
  changed <- x$Rater == "R04"
  expect_identical(x$Score[!changed], original[!changed])
  expect_true(all(x$Score[changed] + original[changed] == 5L))
  facets <- tidy(exercise_fit(x))
  raters <- facets[facets$facet == "Rater", ]
  expect_identical(raters$term[raters$infit_mnsq > 1 & raters$outfit_mnsq > 1], "R04")
})
