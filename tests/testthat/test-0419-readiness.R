test_that("local checks count positive ratings against each row's rubric", {
  # The two rubrics span 0:2 and 1:3. R1 always uses the lower endpoint
  # and R3 the upper endpoint. R2's constant score is interior on rubric 1.
  ids <- paste0("R", 1:6)
  criteria <- c("A", "B", "C")
  enc <- list(
    facets = c("Rater", "Criterion"), base_facets = c("Rater", "Criterion"),
    facet_n_levels = c(6L, 3L), facet_levels = list(ids, criteria),
    facet_dummy = integer(2L), facet_noncenter = integer(2L),
    has_custom_facet_map = integer(2L),
    anchor_fixed = list(as.integer(ids == "R4"), integer(3L)),
    facet_mat0 = cbind(c(0,0,0, 1,1, 2,2, 3,3, 4, 5,5),
                       c(0,0,0, 0,1, 0,0, 0,0, 0, 2,2)),
    person0 = c(0,1,0, 1,2, 0,2, 3,3, 0, 4,4),
    score0 = c(0,1,1, 1,1, 2,3, 0,1, 0, 0,3),
    step_group0 = c(0,1,0, 0,1, 0,1, 0,1, 0, 0,1),
    step_cat_min = 0:1, step_cat_max = 2:3,
    weight = c(1,2,0, 1,1, 1,1, 1,1, 0, 1,1)
  )
  fit <- list(encoding = enc, connectivity = list(connected = FALSE, n_subsets = 2L),
              facets = data.frame(Facet = rep(enc$facets, enc$facet_n_levels),
                                  Level = c(ids, criteria), Subset = c(rep(1L, 5), 2L, 1L, 1L, 2L)),
              person = data.frame(Person = paste0("P", 1:5), Subset = c(rep(1L, 4), 2L)))
  check <- function(x) mfrmr:::.mfrm_local_readiness(x, boundary = list(detected = FALSE),
    conditional_rank = list(), step_audit = list(step_rank_deficient = FALSE))
  s <- check(fit)
  expect_identical(s$components, data.frame(
    ComponentId = 1:2, Persons = c(4L, 1L), Ratings = c(8L, 2L),
    SeparatedElements = c(3L, 0L), UnidentifiedElements = c(0L, 0L),
    ComponentReady = c(FALSE, TRUE)))
  expect_identical(s$facets$ElementStatus, c("boundary_separated", "locally_identified",
    "boundary_separated", "fixed_by_design", "unobserved", "within_component_ready",
    "locally_identified", "boundary_separated", "within_component_ready"))
  expect_identical(s$summary$isolated_elements, c("Rater:R1", "Rater:R3", "Criterion:B"))
  # P3 is isolated by criterion B on one rating and by R3 on the other.
  expect_identical(s$persons$PersonStatus, c("exposed_only_to_isolated_elements",
    "locally_identified", "exposed_only_to_isolated_elements",
    "locally_identified", "within_component_ready"))

  # Invalidate the previous flags by giving R1 one interior rating.
  fit$encoding$weight[3L] <- 1
  updated <- check(fit)
  expect_identical(updated$components$Ratings, c(9L, 2L))
  expect_identical(updated$summary$isolated_elements, c("Rater:R3", "Criterion:B"))
  expect_true(updated$persons$LocalReady[1L])
})

test_that("A current MML refit and a replay of the CRAN 0.3.2 defaults remain distinguishable", {
  d <- load_mfrmr_data("example_core")
  refit <- function(...) fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                                  method = "MML", rating_min = 1, rating_max = 4, ...)
  current <- refit()
  expect_warning(replay <- refit(population_formula = NULL, population_sd = 1,
    control = list(mml_integration = "fixed", quad_points = 31L)),
    "Person population fixed at mean 0 and SD 1")
  expect_identical(summary(current)$migration$population, "estimated")
  expect_identical(summary(replay)$migration$population, "fixed")
  # EAP for P001 from the original CRAN 0.3.2 fit of these same 768 ratings.
  score <- function(f) with(tidy(f, "persons"), estimate[term == "P001"])
  expect_equal(score(replay), 0.599790558556243, tolerance = 1e-8)
  expect_gt(abs(score(current) - score(replay)), 0.004)
})

test_that("A planned batch and an individual MML fit agree under the same population assumptions", {
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  fit <- fit_mfrm(d, "Person", facets, "Score", method = "MML",
                  rating_min = 1, rating_max = 4)
  batch <- function(...) mfrm_batch_fit(
    d, person = "Person", facets = facets, score = "Score",
    score_matrix = matrix(d$Score, ncol = 1), method = "MML",
    rating_min = 1, rating_max = 4, return_fits = TRUE, threads = 1L, ...
  )[[1L]]
  estimated <- batch(population_formula = ~ 1)
  expect_warning(fixed <- batch(population_formula = NULL, population_sd = 1),
                 "Person population fixed at mean 0 and SD 1")
  scores <- function(f) with(tidy(f, "persons"), setNames(estimate, term))
  direct <- scores(fit)
  expect_true(fit$converged && estimated$converged && fixed$converged)
  expect_equal(scores(estimated), direct, tolerance = 1e-8)
  expect_identical(names(scores(fixed)), names(direct))
  expect_gt(max(abs(scores(fixed) - direct)), 0.03)
})

test_that("Simulation retains the lower category at an exact cumulative probability", {
  draws <- mfrmr:::.mfrm_sample_categories(
    matrix(c(0.5, 0.5), nrow = 1L), 0L, 0L, 1L, 1L, c(0.49, 0.5, 0.51)
  )
  expect_identical(as.vector(draws), c(1L, 1L, 2L))
})
