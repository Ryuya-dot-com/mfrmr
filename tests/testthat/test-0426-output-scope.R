test_that("reorienting facet locations preserves expected ratings and changes their interpretation", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  fit <- function(positive) mfrm_analysis(d, "Person", fs, "Score", measure = list(positive_facets = positive))
  a <- fit(NULL)
  b <- fit("Rater")
  u <- tidy(a, "raters")
  v <- tidy(b, "raters")
  expect_equal(u$estimate, -v$estimate, tolerance = 1e-6)
  expect_equal(u$fair_m, v$fair_m, tolerance = 1e-6)
  expect_identical(unique(u$higher_estimate), "Lower expected ratings")
  expect_identical(unique(v$higher_estimate), "Higher expected ratings")
  expect_identical(format_mfrm_table(b, "raters", engine = "data.frame")$higher_estimate, v$higher_estimate)
  larger <- mfrm_analysis(load_mfrmr_data("example_operational"), "Person", fs, "Score")
  expect_output(print(summary(larger)), "Location screen applied to 6/6")
  w <- tidy(b$fit, "facets")
  expect_true(all(w$higher_estimate[w$facet == "Criterion"] == "Lower expected ratings"))
  expect_output(print(a), "Location screen applied to 0/4")
  expect_output(print(summary(b)), "Location screen applied to 0/4")
  h <- mfrm_analysis(d, "Person", fs, "Score", measure = list(rating_records = list(dependence = "halo")))
  expect_output(print(summary(h)), "Person and reference Fair intervals: withheld")
  expect_output(print(h), "Person intervals: withheld")
  expect_identical(summary(h)$person_intervals$status, "withheld")
  testlet <- fit_mfrm_testlet(d, "Person", "Criterion", "Rater", "Score", positive_facets = "Rater")
  expect_identical(unique(tidy(testlet)$higher_estimate), "Higher expected ratings")
  plan <- unique(d[d$Rater %in% c("R01","R02"), fs])
  for (sums in c(TRUE, FALSE)) {
    extra <- classification_table(a$fit, subset(plan, Rater == "R01"), cut_scores = list(logit=0),
        additional_plan = subset(plan, Rater == "R02"), theta = c(-1, 0, 1), theta_weights = c(1,2,1),
        score_cuts = if(sums) list(category_sum=6), combined_score_cuts = if(sums) list(category_sum=12))$additional
    for (tab in list(extra$by_theta, extra$by_score, extra$marginal))
      expect_identical(unique(tab$Method), if (sums) "lee_sum" else "wle")
  }
})
