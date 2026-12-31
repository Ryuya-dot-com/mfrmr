test_that("four rows cannot buy two full readings of four mandatory criteria", {
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  sampled <- mfrm_g_study(d, "Score", facets = facets, method = "urgenova", target_phi = .75)
  four <- mfrm_d_study(sampled, data.frame(Rater = c(2, 1), Criterion = c(2, 4)))
  expect_equal(four$TotalRatingsPerPerson, c(4, 4))
  expect_equal(four$AbsSEM, c(.4263602, .4457691), tolerance = 1e-6)
  choice <- sampled$recommended_for_phi
  expect_equal(c(choice$Rater, choice$Criterion, choice$TotalRatingsPerPerson), c(4, 2, 8))
  expect_identical(choice$FacetSampling, "Random Rater, Criterion")
  expect_identical(choice$SelectionRule, "Fewest rows by point Phi")
  expect_true(choice$MeetsTargetPhi && !choice$MeetsPhi80)

  w <- c(Content = .4, Organization = .3, Language = .2, Accuracy = .1)
  fixed <- mfrm_g_study(d, "Score", facets = facets, method = "anova",
    facet_roles = c(Rater = "random", Criterion = "fixed"),
    fixed_weights = list(Criterion = w), target_phi = .75, d_study_grid = data.frame(Rater = 1:3))
  z <- fixed$recommended_for_phi
  expect_equal(c(z$Rater, z$TotalRatingsPerPerson), c(2, 8))
  expect_identical(z$FacetSampling, "Random Rater / fixed Criterion x 4")
  expect_equal(fixed$d_study$TotalRatingsPerPerson[fixed$d_study$Kind == "Composite"], c(4, 8, 12))
  expect_error(mfrm_d_study(fixed, data.frame(Rater = 2, Criterion = 2)), "random facet")
  # Independent crossed ANOVA on each rater's weighted score.
  y <- tapply(d$Score * w[as.character(d$Criterion)], d[c("Person", "Rater")], sum)
  n <- nrow(y)
  k <- ncol(y)
  e <- y - rowMeans(y) - rep(colMeans(y), each = n) + mean(y)
  mse <- sum(e^2) / ((n - 1) * (k - 1))
  vp <- var(rowMeans(y)) - mse / k
  vr <- var(colMeans(y)) - mse / n
  expect_equal(z$Phi, vp / (vp + (vr + mse) / 2))
  expect_equal(z$Phi, .7612318, tolerance = 1e-6)
  old <- mfrm_d_study(fixed, data.frame(Rater = 1:3), negative_components = "genova_algorithm")
  old$coefficients$FacetSampling <- NULL
  expect_identical(unique(summary(old)$FacetSampling), z$FacetSampling)
})

test_that("a point recommendation keeps its interval evidence and sampling assumptions", {
  d <- load_mfrmr_data("example_core")
  wf <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score") |>
    step_mfrm_gtheory(g_method = "reml", d_interval = "mls",
                      d_study_grid = data.frame(Rater = c(2, 4), Criterion = 4))
  z <- wf$gtheory$recommended_for_phi
  expect_equal(z$TotalRatingsPerPerson, 16)
  expect_true(z$MeetsTargetPhi && z$PhiLower < z$TargetPhi && z$PhiUpper > z$TargetPhi)
  expect_identical(z$PhiDecision, "Uncertain")
  expect_identical(unique(tidy(wf, "d_study")$FacetSampling), z$FacetSampling)
  # Count the actual profiles while keeping the live interval calculation.
  profiles <- 0L
  interval <- .mfrm_gstudy_confint_reml
  local_mocked_bindings(.mfrm_gstudy_confint_reml = function(...) {
    profiles <<- profiles + 1L
    interval(...)
  }, .package = "mfrmr")
  report <- render_mfrm_report(wf, include_rater_cards = FALSE)
  expect_match(report, "mandatory levels")
  expect_identical(profiles, 1L)
  p <- plot(wf, "dstudy_frontier", view = "Phi", draw = FALSE)
  expect_equal(p$data$TotalRatingsPerPerson, c(8, 16))
  expect_match(p$labels$caption, "Random Rater, Criterion")
  expect_identical(p$data$Decision, c("Uncertain", "Uncertain"))
  # A user-supplied count column keeps its meaning under the new label.
  names(d)[names(d) == "Rater"] <- "FacetSampling"
  g <- mfrm_g_study(subset(d, Criterion == "Content"), "Score", facets = "FacetSampling",
                    method = "urgenova", d_study_grid = data.frame(FacetSampling = 1:2))
  expect_equal(g$d_study$FacetSampling, 1:2)
  expect_identical(unique(g$d_study$FacetSampling.1), "Random FacetSampling")
})

test_that("a split panel has the same burden but different coverage and cannot clear a hold", {
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  fit <- function(dep) fit_mfrm(d, "Person", facets, "Score", rating_records = list(dependence = dep))
  f <- fit("independent")
  crossed <- expand.grid(Rater = c("R01", "R02"), Criterion = unique(d$Criterion)[1:2])
  split <- data.frame(Rater = rep(c("R01", "R02"), each = 2), Criterion = unique(d$Criterion))
  z <- mfrm_plan_comparison(f, list(crossed = crossed, split = split))$comparison
  expect_equal(z$TotalRatingsPerPerson, c(4, 4))
  expect_equal(z$NamedLevels, c("Rater=2, Criterion=2", "Rater=2, Criterion=4"))
  expect_identical(unique(z$DStudySampling), "Random Rater, Criterion")
  expect_equal(z$DStudyStatus, c("available", "incomplete_plan_allocation"))
  expect_true(is.na(z$Phi[2]) && all(is.finite(z$LatentSE)))
  grid <- data.frame(Rater = 2, Criterion = 2)
  expect_equal(mfrm_d_study(f, grid)$Phi, z$Phi[1])
  h <- fit("halo")
  expect_error(mfrm_d_study(h, grid), "local_dependence")
  expect_identical(mfrm_plan_comparison(h, crossed)$comparison$DStudyStatus, "local_dependence")
})
