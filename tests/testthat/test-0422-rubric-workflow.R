test_that("declared grades and original missing codes survive each workflow entry", {
  x <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  plan <- x[c("Person", fs)]
  grades <- seq(1, 2.5, by = .5)
  x$Score[4] <- NA_integer_
  ref <- suppressWarnings(mfrm_analysis(x, "Person", fs, "Score", method = "CML",
                                        rating_min = 1, rating_max = 4, cut_scores = 2.5))
  x$Score <- as.character(grades[x$Score])
  x$Score[4] <- "0.0"
  plan_wf <- suppressWarnings(mfrm_workflow(x, "Person", fs, "Score",
    expected_design = plan, rating_levels = grades, missing_codes = 0))
  first <- suppressWarnings(step_mfrm_gtheory(plan_wf))
  expect_equal(first$gtheory$n_obs, 767)
  expect_equal(first$planned_coverage$MissingExpectedCells, 1)
  staged <- suppressWarnings(step_mfrm_measure(first, method = "CML")) |>
    step_mfrm_diagnose(cut_scores = 1.75)
  via_spec <- suppressWarnings(mfrm_analysis(x, "Person", fs, "Score", method = "CML",
    measure = list(spec = list(rating_levels = grades, missing_codes = 0)),
    expected_design = plan, cut_scores = 1.75))
  attached <- mfrm_workflow(x, "Person", fs, "Score", fit = via_spec$fit,
    expected_design = plan) |> step_mfrm_gtheory() |> step_mfrm_diagnose(cut_scores = 1.75)
  for (w in list(staged, via_spec, unserialize(serialize(attached, NULL)))) {
    expect_identical(w$spec$rating_levels, grades)
    expect_equal(w$fit$encoding$score0, ref$fit$encoding$score0)
    expect_equal(sum(w$fit$encoding$row_events$Reason == "missing_code"), 1)
    expect_equal(w$planned_coverage$MissingExpectedCells, 1)
    expect_equal(w$gtheory$g_study_summary$AbsSEM, ref$gtheory$g_study_summary$AbsSEM / 2)
    expect_equal(w$gtheory$d_study$G, ref$gtheory$d_study$G)
    expect_equal(w$gtheory$d_study$RelSEM, ref$gtheory$d_study$RelSEM / 2)
    expect_equal(w$diagnostics$decisions$CutLogit, ref$diagnostics$decisions$CutLogit)
    expect_equal(w$diagnostics$decisions$PassCount, ref$diagnostics$decisions$PassCount)
    expect_equal(augment(w)$Observed, as.numeric(x$Score[-4]))
  }
  expect_error(step_mfrm_measure(plan_wf, rating_levels = grades + 1), "workflow rubric")
  expect_error(mfrm_workflow(x, "Person", fs, "Score", fit = via_spec$fit,
                              rating_levels = grades + 1), "match the fitted")
  expect_error(mfrm_analysis(x, "Person", fs, "Score", rating_levels = grades,
                              measure = list(spec = list(rating_levels = grades))), "once")
  expect_error(mfrm_workflow(x, "Person", fs, "Score", rating_levels = grades,
                              missing_codes = 1), "overlaps")
})

test_that("uneven grades drive Fair(M), decisions, row summaries, cards and plots", {
  x <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  grade <- c(.5, 1, 1.5, 3.5)
  index <- x$Score
  x$Score <- grade[index]
  w <- mfrm_analysis(x, "Person", fs, "Score", rating_levels = grade, cut_scores = c(1.5, 2.5))
  ev <- function(theta) {
    p <- exp((0:3) * theta - c(0, cumsum(w$fit$steps$Estimate)))
    sum(p * grade) / sum(p)
  }
  expect_equal(vapply(w$fit$person$Estimate, ev, 1.0), w$fit$person$FairM)
  expect_equal(vapply(w$diagnostics$decisions$CutLogit, ev, 1.0), c(1.5, 2.5))
  expect_equal(w$diagnostics$decisions$PassCount,
               vapply(c(1.5, 2.5), function(cut) sum(w$fit$person$FairM >= cut), 1L))
  p <- fitted(w$fit, type = "probs")
  rows <- augment(w)
  expect_equal(rows$Observed, x$Score)
  expect_equal(rows$Expected, drop(p %*% grade))
  expect_equal(rows$ObsProb, p[cbind(seq_len(nrow(p)), index)])
  expect_equal(rows$ModelSD, sqrt(drop(p %*% grade^2) - rows$Expected^2))
  expect_equal(augment(w$fit), rows)
  expect_equal(w$diagnostics$report_statistics$agreement$settings$categories, grade)
  expect_identical(unique(w$diagnostics$category_counts$Category), grade)
  card <- mfrmr:::.mfrm_rater_card(w, "R01", "Criterion", 3L)
  use <- card$tables[["Category usage by criterion"]]
  expect_equal(unname(colSums(use[paste0("Cat_", grade)])), tabulate(index[x$Rater == "R01"], 4L))
  expect_equal(range(use$AllowedMin, use$AllowedMax), range(grade))
  ordered_report <- render_mfrm_report(w)
  expect_match(ordered_report, "ordered grades 0.5, 1, 1.5, 3.5", fixed = TRUE)
  default_report <- render_mfrm_report(w, style = "default")
  expect_match(default_report, "0.5 to 3.5", fixed = TRUE)
  for (context in list(NULL, x[1, fs]))
    expect_equal(levels(plot(w, type = "category_curves", newdata = context, draw = FALSE)$data$Category),
                 as.character(grade))
  cuts <- attr(plot(w, type = "cut_sensitivity", draw = FALSE), "cut_table")$CutFairM
  expect_equal(range(cuts), c(.62, 3.38))
})

test_that("companion models and bootstrap draw and refit the original grades", {
  x <- load_mfrmr_data("example_core")
  x$Wave <- ifelse(x$Criterion %in% unique(x$Criterion)[1:2], 1, 2)
  fs <- c("Rater", "Criterion")
  grade <- c(.5, 1, 1.5, 3.5)
  x$Score[4] <- 0L
  set.seed(422311)
  ref <- suppressWarnings(mfrm_analysis(x, "Person", fs, "Score", missing_codes = 0,
    rating_min = 1, rating_max = 4, bootstrap = 2L, quad_points = 25L))
  x$Score <- c(0, grade)[1L + x$Score]
  set.seed(422311)
  w <- suppressWarnings(mfrm_analysis(x, "Person", fs, "Score", missing_codes = 0,
    rating_levels = grade, testlet = "Rater", occasion = "Wave", bootstrap = 2L, quad_points = 25L))
  expect_identical(w$testlet$rating_levels, grade)
  expect_identical(w$drift$input$score_levels, grade)
  expect_equal(w$testlet$n_obs, 767L)
  expect_equal(w$drift$model_summary$NObs, 767L)
  expect_true(NROW(w$bootstrap) > 0)
  expect_equal(w$bootstrap, ref$bootstrap)
})

test_that("MH matches index totals and compares means in declared grade units", {
  x <- load_mfrmr_data("example_core")
  x <- x[x$Rater %in% c("R01", "R02") & x$Criterion == "Content", ]
  x$Three <- LETTERS[1L + (match(x$Person, unique(x$Person)) - 1L) %% 3L]
  mh <- function(grades) {
    d <- transform(x, Score = grades[Score])
    f <- fit_mfrm(d, "Person", "Rater", "Score", method = "CML", rating_levels = grades)
    list(two = analyze_dff(f, "Rater", "Group", data = d, method = "mh"),
         three = analyze_dff(f, "Rater", "Three", method = "mh"))
  }
  base <- mh(1:4)
  for (h in c(.5, 1e-9)) {
    dec <- mh(h * (1:4))
    for (field in c("Contrast", "SE")) {
      expect_equal(dec$two$table[[field]] / h, base$two$table[[field]])
      expect_equal(dec$three$pairwise[[field]] / h, base$three$pairwise[[field]])
    }
    expect_equal(dec$three$table$Statistic, base$three$table$Statistic)
    expect_identical(dec$two$strata_counts$MirrorLevel, c("R02", "R01"))
  }

  grades <- c(.5, 1, 1.5, 3.5)
  uneven <- mh(grades)
  expect_true(all(is.na(uneven$two$strata_counts$MirrorLevel)))
  # Independently pool reference-minus-focal grade differences within
  # the common two-rating plan, stratified on the original index sum.
  x$Total <- ave(x$Score, x$Person, FUN = sum)
  ref <- x[x$Rater == "R01", ]
  parts <- lapply(split(ref, ref$Total), function(s) {
    y <- grades[s$Score]
    a <- s$Group == "A"
    if (all(a) || !any(a) || length(unique(y)) == 1L) return(NULL)
    w <- sum(a) * sum(!a) / length(y)
    w * c(1, mean(y[a]) - mean(y[!a]), stats::var(y))
  })
  totals <- rowSums(do.call(cbind, parts))
  expect_equal(uneven$two$table$Contrast[1], totals[2] / totals[1])
  expect_equal(uneven$two$table$SE[1], sqrt(totals[3]) / totals[1])
  expect_equal(uneven$two$table$Statistic[1], totals[2]^2 / totals[3])
  tiny <- mh(grades * 1e-9)
  expect_equal(tiny$three$pairwise$Contrast / 1e-9, uneven$three$pairwise$Contrast)
  expect_equal(tiny$three$pairwise$SE / 1e-9, uneven$three$pairwise$SE)
  expect_equal(tiny$three$table$Statistic, uneven$three$table$Statistic)
})
