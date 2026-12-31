test_that("person IDs identify the same ratings before and after planning", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  ids <- c("Person", fs)
  padded <- transform(d, Person = ifelse(Rater == "R01", paste0(Person, " "), as.character(Person)))
  v <- 1e15 + as.integer(factor(d$Person))
  numeric_ids <- transform(d, Person = v)
  labels <- transform(d, Person = sprintf("%.0f", v))
  expect_equal(length(unique(v)), 48)
  study <- function(x, method) mfrm_g_study(x, "Score", facets = fs, method = method,
    d_study_grid = data.frame(Rater = c(4, 5), Criterion = 2))
  for (m in c("anova", "minque0", "urgenova", "reml")) {
    expect_error(study(numeric_ids, m), "Unsafe numeric ID.*Person")
    base <- study(d, m)
    expect_warning(z <- study(padded, m), "whitespace.*Person")
    expect_equal(z$d_study$G, base$d_study$G)
    expect_equal(study(labels, m)$d_study$Phi, base$d_study$Phi)
  }
  g <- study(d, "urgenova")
  expect_error(mfrm_d_study(g, plan = numeric_ids[ids]), "Unsafe numeric ID.*Person")
  expect_warning(plan <- mfrm_d_study(g, plan = padded[ids]), "whitespace.*Person")
  expect_equal(c(plan$Persons, plan$MaxRatingsPerPerson), c(48, 16))
  expect_equal(plan$Phi, mfrm_d_study(g, plan = labels[ids])$Phi)
})

test_that("panel information cannot assign an uncalibrated rater a known ID", {
  d <- load_mfrmr_data("example_core")
  d$Rater <- ifelse(d$Rater == "R01", 1e15, as.integer(factor(d$Rater)))
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score")
  plan <- data.frame(Rater = 1e15, Criterion = "Content", Count = 1L)
  info <- function(x) compute_information(fit, rating_plan = x, theta_points = 3L)$test_information
  compare <- function(x) mfrm_plan_comparison(fit, plans = x, theta_points = 3L)$comparison
  for (f in list(info, compare)) {
    expect_error(f(transform(plan, Rater = 1e15 + 1)), "Unsafe numeric ID.*Rater")
    expect_error(f(transform(plan, Rater = "1000000000000001")), "Unknown")
    padded <- transform(plan, Criterion = " Content ")
    expect_warning(actual <- f(padded), "whitespace.*Criterion")
    expect_equal(actual, f(plan))
    expect_error(suppressWarnings(f(rbind(padded, plan))), "Combine repeated")
  }
})

test_that("a restored roster survives fixed-level aggregation and reloading", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  raw <- d
  lost <- abs(d$Score - ave(d$Score, d$Person)) >= 1.5
  raw$Score[lost] <- 99
  rec <- list(plan = d[c("Person", fs)], rater = "Rater", dependence = "independent",
              sharing = "random", missing = "score")
  workflow <- function(...) suppressWarnings(mfrm_workflow(raw, "Person", fs, "Score",
    missing_codes = 99, ...))
  measure <- function(w) suppressWarnings(step_mfrm_measure(w, rating_records = rec))
  held <- measure(workflow(rating_levels = 1:4))
  for (w in list(held, measure(workflow()), measure(workflow(rating_min = 1, rating_max = 4)))) {
    expect_null(step_mfrm_gtheory(w, g_data = raw)$gtheory)
    expect_null(step_mfrm_gtheory(w, g_data = raw[!lost, ])$gtheory)
    expect_equal(unname(step_mfrm_gtheory(w, g_data = d)$gtheory$n_person), 48)
  }
  outside <- transform(d, Score = replace(Score, which(lost)[1L], 5L))
  expect_null(step_mfrm_gtheory(held, g_data = outside)$gtheory)
  pilot <- transform(outside, Person = paste0("pilot-", Person))
  expect_equal(unname(step_mfrm_gtheory(held, g_data = pilot)$gtheory$n_person), 48)
  other <- transform(raw, Alternate = outside$Score)
  expect_equal(unname(step_mfrm_gtheory(held, g_data = other, g_scores = "Alternate")$gtheory$n_person), 48)
  grid <- data.frame(Rater = c(1, 2, 4))
  run <- function(w, data) step_mfrm_gtheory(w, g_data = data,
    g_facet_roles = c(Rater = "random", Criterion = "fixed"), d_study_grid = grid)
  fresh <- run(mfrm_workflow(d, "Person", fs, "Score"), d)
  padded <- transform(d, Person = ifelse(Rater == "R01", paste0(Person, " "), as.character(Person)))
  expect_warning(restored <- run(held, padded), "whitespace.*Person")
  for (z in list(restored, measure(run(workflow(rating_levels = 1:4), d)))) {
    saved <- unserialize(serialize(z, NULL))
    expect_identical(saved$gtheory$method_code, "urgenova")
    expect_equal(nrow(saved$gtheory$data), 192)
    expect_null(summary(saved)$gtheory_reason)
    expect_equal(tidy(saved, "d_study")$Phi, fresh$gtheory$d_study$Phi)
    expect_equal(mfrm_d_study(saved, grid)$Phi, fresh$gtheory$d_study$Phi)
    expect_identical(glance(saved)$person_interval_status, "withheld")
    saved$gtheory$planning_input <- NULL
    expect_null(suppressMessages(tidy(saved, "d_study")))
  }
})
