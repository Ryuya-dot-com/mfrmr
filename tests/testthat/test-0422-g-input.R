test_that("omission cannot silently remove a fixed criterion from the score", {
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  roles <- c(Rater = "random", Criterion = "fixed")
  study <- function(x, ...) mfrm_g_study(x, "Score", facets = facets, facet_roles = roles,
                                       method = "reml", missing = "omit", ...)
  idx <- which(d$Criterion == "Content")
  d$Score[idx[-1L]] <- NA
  partial <- study(d)
  expect_equal(partial$reml_design$missing_fixed, 47L)
  expect_true(is.na(partial$g_study_summary$G))
  expect_true(all(is.finite(partial$d_study$Phi)))
  d$Score[idx] <- NA
  expect_error(study(d), "Content", class = "mfrm_gstudy_unavailable")
  w <- setNames(rep(.25, 4L), unique(d$Criterion))
  expect_error(study(d, fixed_weights = list(Criterion = w)), "Content",
               class = "mfrm_gstudy_unavailable")
  expect_warning(
    expect_warning(wf <- mfrm_analysis(d, "Person", facets, "Score", g_facet_roles = roles),
                   "Omitted 192"),
    "positive-weight fixed level")
  expect_null(wf$gtheory)
  expect_match(summary(wf)$gtheory_reason, "Content")

  # Explicit zero weights retain the four-level workload and the three-level score.
  w[] <- 1/3
  w["Content"] <- 0
  zero <- study(d, fixed_weights = list(Criterion = w))
  three <- study(d[-idx, ])
  expect_equal(zero$design$fixed_weights$Criterion["Content"], c(Content = 0))
  expect_equal(zero$g_study_summary, three$g_study_summary)
  expect_equal(zero$d_study$TotalRatingsPerPerson, 4 * zero$d_study$Rater)
  expect_equal(three$d_study$TotalRatingsPerPerson, 3 * three$d_study$Rater)
  plan <- expand.grid(Person = 1:3, Rater = 1:2, Criterion = names(w))
  expect_equal(mfrm_d_study(zero, plan = plan)$G, mfrm_d_study(zero, data.frame(Rater = 2))$G)
})

test_that("score weights follow matrix row names in estimation and projection", {
  d <- load_mfrmr_data("example_core")
  wide <- reshape(d[c("Person", "Rater", "Criterion", "Score")], idvar = c("Person", "Rater"),
                  timevar = "Criterion", direction = "wide")
  names(wide) <- sub("^Score[.]", "", names(wide))
  cols <- c("Organization", "Language")
  wide$Average <- .8 * wide$Organization + .2 * wide$Language
  w <- matrix(c(.2, .8), 2L, dimnames = list(rev(cols), "Overall"))
  grid <- data.frame(Rater = 4)
  plan <- expand.grid(Person = 1:3, Rater = 1:4)
  fields <- c("G", "Phi", "MeetsTargetG", "MeetsTargetPhi", "RelSEM", "AbsSEM")
  for (method in c("urgenova", "reml")) {
    study <- function(weights) mfrm_g_study(wide, cols, facets = "Rater", method = method, weights = weights)
    g <- study(w)
    direct <- mfrm_g_study(wide, "Average", facets = "Rater", method = method)
    expected <- mfrm_d_study(direct, grid)[fields]
    expect_equal(g$weights, c(Organization = .8, Language = .2))
    expect_equal(mfrm_d_study(g, grid)[fields], expected, tolerance = 1e-6)
    expect_equal(mfrm_d_study(g, grid, weights = w)[fields], expected, tolerance = 1e-6)
    expect_equal(mfrm_d_study(g, plan = plan, weights = w)[fields], expected, tolerance = 1e-6)
    expect_equal(study(w[, 1])$g_study_summary, g$g_study_summary)
    expect_error(study(unname(w)), "weights")
    expect_error(study(cbind(w, w)), "weights")
    expect_error(study(matrix(c(.1, .9), dimnames = list(c("A", "B"), NULL))), "weights")
    bad <- wide
    names(bad)[names(bad) == "Average"] <- "Organization"
    expect_error(mfrm_g_study(bad, cols, facets = "Rater", method = method), "unique")
  }
})

test_that("the fitted REML composite retains its own boundary solution", {
  set.seed(78)
  d <- expand.grid(Person = 1:10, Rater = 1:3)
  ability <- rnorm(10)[d$Person]
  d$A <- as.integer(ability + rnorm(30) > 0)
  d$B <- as.integer(ability + rnorm(30) > 0)
  d$Average <- (d$A + d$B)/2
  w <- c(A = .5, B = .5)
  g <- mfrm_g_study(d, c("A", "B"), facets = "Rater", method = "reml", weights = w)
  direct <- mfrm_g_study(d, "Average", facets = "Rater", method = "reml")
  grid <- data.frame(Rater = 8)
  plan <- expand.grid(Person = 1:4, Rater = 1:8)
  expected <- mfrm_d_study(direct, grid)
  expect_true(expected$MeetsTargetG && expected$MeetsTargetPhi)
  expect_true(any(g$component_diagnostics$PSDProjected))
  expect_equal(mfrm_d_study(g, grid, weights = w), expected)
  expect_equal(mfrm_d_study(g, plan = plan, weights = w), mfrm_d_study(direct, plan = plan))
  several <- mfrm_d_study(g, grid, weights = cbind(Sum = 2*w, Other = c(1, 0)))
  expect_equal(several$ScoreBasis, c("fitted_composite", "covariance_projection"))
  expect_equal(several$G[1], expected$G)
  expect_equal(several$AbsSEM[1], 2 * expected$AbsSEM)
  expect_equal(mfrm_d_study(g, plan = plan, weights = c(1, 0))$ScoreBasis, "covariance_projection")
  g$component_converged <- FALSE
  expect_equal(mfrm_d_study(g, grid, weights = w), expected)
  expect_error(mfrm_d_study(g, grid, weights = c(.8, .2)), "component fits")
})

test_that("a single score's weight enters the variance only once", {
  d <- subset(load_mfrmr_data("example_core"), Criterion == "Content")
  grid <- data.frame(Rater = 2)
  plan <- expand.grid(Person = 1:3, Rater = 1:2)
  for (method in c("reml", "urgenova")) {
    unit <- mfrm_g_study(d, "Score", facets = "Rater", method = method)
    g <- mfrm_g_study(d, "Score", facets = "Rater", method = method, weights = 2)
    expect_equal(g$components, unit$components, tolerance = 1e-6)
    expect_equal(mfrm_d_study(g, grid, weights = 2), mfrm_d_study(g, grid))
    expect_equal(mfrm_d_study(g, plan = plan, weights = 2), mfrm_d_study(g, plan = plan))
    expect_equal(mfrm_d_study(g, grid, weights = 1), mfrm_d_study(unit, grid), tolerance = 1e-6)
    expect_equal(mfrm_d_study(g, grid)$AbsSEM, 2 * mfrm_d_study(unit, grid)$AbsSEM, tolerance = 1e-6)
  }
})
