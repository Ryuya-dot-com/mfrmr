test_that("one grade declaration keeps the real minimum when missing is zero", {
  d <- load_mfrmr_data("example_core")
  fc <- c("Rater", "Criterion")
  grades <- seq(1, 2.5, .5)
  orig <- d$Score
  d$Score <- as.character(grades[orig])
  d$Score[1] <- "0.0"
  run <- function(...) suppressWarnings(fit_mfrm(d, "Person", fc, "Score", missing_codes = 0, ...))
  fit <- run(rating_levels = grades)
  via_spec <- run(spec = list(rating_levels = grades))
  expect_equal(fit$encoding$score0, orig[-1] - 1L)
  empty <- d
  empty$Score[1] <- " "
  expect_warning(from_empty <- fit_mfrm(empty, "Person", fc, "Score", rating_levels = grades), "Omitted 1")
  expect_equal(fit$person, from_empty$person)
  expect_equal(sum(fit$encoding$score0 == 0), sum(orig[-1] == 1))
  expect_equal(fit$encoding$row_events$InputRow, 1)
  expect_equal(via_spec$person, fit$person)
  expect_equal(update(fit)$rating_levels, grades)
  expect_equal(update(fit)$person, fit$person)
  expect_error(run(rating_levels = grades, rating_min = 0), "alone")
  expect_error(run(rating_levels = grades, spec = list(rating_levels = grades)), "once")
  expect_error(run(rating_levels = 0:3), "overlap")
  expect_error(run(rating_levels = grades[-2]), "outside")
  expect_error(run(rating_levels = 1e15 + 0:3), "printable")
  alt <- fit
  alt$rating_levels <- grades + 1
  expect_error(update(alt), "disagree")
  audit <- describe_mfrm_data(d, "Person", fc, "Score", missing_codes = 0,
                              spec = list(rating_levels = c(grades, 3)))
  expect_equal(audit$score_distribution$Score, c(grades, 3))
  expect_equal(summary(audit)$score_distribution, as.data.frame(audit$score_distribution))
  expect_equal(audit$score_distribution$RawN, tabulate(orig[-1], 5))
  expect_equal(audit$score_support$unused_score_categories, 3)
  expect_equal(audit$score_support$score_map$OriginalScore, c(grades, 3))
  expect_equal(audit$score_support$score_map$InternalScore, 0:4)
  expect_equal(audit$facet_level_summary$MeanScore[1],
               mean(grades[orig[-1]][d$Rater[-1] == audit$facet_level_summary$Level[1]]))
  mat <- cbind(first = as.numeric(d$Score), second = rev(as.numeric(d$Score)))
  batch <- suppressWarnings(mfrm_batch_fit(d, "Person", fc, "Score", mat,
                                            rating_levels = grades, missing_codes = 0))
  expect_equal(batch[[1]]$person, fit$person)
  expect_identical(batch[[2]]$encoding$score0, as.integer(rev(orig[-1]) - 1L))
  expect_error(mfrm_batch_fit(d, "Person", fc, "Score", mat, rating_levels = grades,
                              rating_max = 4), "alone")
})

test_that("observed grades and internal steps stay distinct in summaries, support and information", {
  d <- load_mfrmr_data("example_core")
  fc <- c("Rater", "Criterion")
  lev <- c(.25, 1, 1.25, 3)
  z <- transform(d, Score = lev[Score])
  f <- fit_mfrm(z, "Person", fc, "Score", rating_levels = lev)
  ref <- fit_mfrm(d, "Person", fc, "Score", rating_min = 1, rating_max = 4)
  expect_equal(f$steps$FromCategory, head(lev, -1))
  expect_equal(f$steps$ToCategory, tail(lev, -1))
  expect_equal(f$person$ObsAvg, as.vector(tapply(z$Score, z$Person, mean)))
  expect_equal(f$person$ExpAvg, as.vector(tapply(fitted(f), z$Person, mean)))
  expect_equal(f$facets$InfitMnSq, ref$facets$InfitMnSq)
  expect_equal(f$person$OutfitMnSq, ref$person$OutfitMnSq)
  expect_equal(interrater_agreement(f, model_expected = TRUE)$model_expected,
               interrater_agreement(ref, model_expected = TRUE)$model_expected)
  audit <- check_mfrm_connectivity(z, "Person", fc, "Score", rating_levels = lev)
  expect_equal(audit$person_summary$RawScore, as.vector(tapply(z$Score, z$Person, sum)))
  info <- compute_information(f, by = "Rater", theta_points = 5)
  control <- compute_information(ref, by = "Rater", theta_points = 5)
  expect_equal(info$test_information$Information, control$test_information$Information)
  expect_equal(unique(info$category_curves$Category), as.character(lev))
  expect_equal(unique(info$level_curves$Category), as.character(lev))
  support <- data.frame(Level = "Common", Min = .25, Max = 3)
  steps <- data.frame(Level = "Common", From = 1, To = 1.25, Value = 0)
  fixed <- fit_mfrm(z, "Person", fc, "Score", rating_levels = lev,
                    category_support = support, step_constraints = steps)
  expect_equal(fixed$steps$Estimate[2], 0)
  expect_error(fit_mfrm(z, "Person", fc, "Score", rating_levels = lev,
    category_support = transform(support, Max = 1.25)), "[0.25, 1.25]", fixed = TRUE)
  z$Group <- ifelse(as.integer(factor(z$Person)) %% 2L, "A", "B")
  by_group <- analyze_dff(f, "Rater", "Group", data = z, method = "raju_welch")$support
  expect_equal(unname(colSums(by_group[paste0("Score_", lev)])), tabulate(d$Score, 4))
  expect_error(fit_mfrm(z, "Person", fc, "Score", rating_levels = lev,
    category_support = transform(support, Max = 2)), "outside")
  expect_false(mfrmr:::.mfrm_same_likelihood_basis(f, fit_mfrm(
    transform(d, Score = lev[Score]+1), "Person", fc, "Score", rating_levels = lev+1)))
})

test_that("selection uses original first grades and conditions on step totals", {
  x <- expand.grid(Person = 1:4, Rater = c("A","B"), Criterion = 1:2)
  x$Score <- c(3,4,1,2, 2,2,3,1, 2,2,3,5, 4,3,2,1)
  run <- function(lev) {
    d <- transform(x, Score = lev[Score + 1L])
    a <- d[d$Rater=="A", ]
    a$Selected <- a$Person <= 2
    check_mfrm_connectivity(d[d$Rater=="A" | d$Person<=2, ], "Person", c("Rater","Criterion"),
      "Score", rating_levels = lev, selection = list(assignment = "random", sharing = "score",
        ledger = a, probability = as.numeric(0:10 %in% 5:6)))$selection
  }
  z <- run(1 + (0:5)/2)
  expect_identical(z$history, "matched")
  expect_equal(z$records$InitialTotal, 2 + c(5,6,4,7)/2)
  expect_equal(z$path, run(0:5)$path)
  expect_error(run(c(1, 1.5, 2, 2.5, 3, 5)), "equally spaced")
})

test_that("a held conditional contrast names the unused grade on the declared rubric", {
  d <- readRDS(test_path("fixtures", "conditional-bounds.rds"))$unused
  d$Score <- 1 + d$Score / 2
  f <- suppressWarnings(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
    method = "CML", model = "PCM", step_facet = "Criterion", rating_levels = seq(1, 3.5, .5)))
  expect_equal(f$boundary_audit$category_bounds$Category, 1.5)
  gap <- mfrm_contrasts(f, list(gap = c("2" = 1, "1" = -1)), facet = "Rater", tolerance = .2)
  expect_match(gap$calibration_note, "category 1.5", fixed = TRUE)
  expect_equal(gap$estimates$Decision, "hold")
})
