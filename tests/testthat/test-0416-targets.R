test_that("G and D studies preserve distinct targets across estimators and plan types", {
  d <- subset(load_mfrmr_data("example_core"), Criterion == "Content")
  grid <- data.frame(Rater = 1:3)
  plan <- expand.grid(Person = 1:3, Rater = 1:2)
  targets <- c(G = .60, Phi = .50)
  for (m in c("urgenova", "reml", "anova", "minque0")) {
    g <- mfrm_g_study(d, "Score", facets = "Rater", method = m, d_study_grid = grid,
                      target_g = targets["G"], target_phi = targets["Phi"])
    expect_identical(g$targets, targets)
    expect_equal(g$recommended_for_g$Rater, 3L)
    expect_equal(g$recommended_for_phi$Rater, 2L)
    expect_identical(summary(g)$targets, targets)
    counts <- mfrm_d_study(g, grid)
    if (inherits(counts, "mfrm_multivariate_d_study")) {
      expect_identical(counts$targets, targets)
      expect_identical(summary(counts), counts$coefficients)
      counts <- counts$coefficients
    }
    allocated <- mfrm_d_study(g, plan = plan)
    expect_equal(allocated$G, counts$G[2])
    expect_equal(allocated$Phi, counts$Phi[2])
    expect_equal(nrow(attr(allocated, "person_sem")), 3L)
    for (tab in list(g$d_study, counts, allocated)) {
      expect_true(all(tab$TargetG == .60 & tab$TargetPhi == .50))
      expect_identical(tab$MeetsTargetG, tab$G >= .60)
      expect_identical(tab$MeetsTargetPhi, tab$Phi >= .50)
      expect_true(all(!tab$MeetsG80 & !tab$MeetsPhi80))
    }
  }
})

test_that("Workflow decisions use unrounded projections and refresh stale flags", {
  d <- load_mfrmr_data("example_core")
  grid <- data.frame(Rater = 1:3, Criterion = 4)
  wf <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score")
  base <- step_mfrm_gtheory(wf, d_study_grid = grid)
  custom <- step_mfrm_gtheory(wf, d_study_grid = grid, target_g = .8043, target_phi = .75)
  g <- custom$gtheory
  expect_identical(g$components, base$gtheory$components)
  expect_identical(g$d_study[c("G", "Phi", "RelSEM", "AbsSEM")],
                   base$gtheory$d_study[c("G", "Phi", "RelSEM", "AbsSEM")])
  expect_true(g$d_study$G[2] < .8043 && round(g$d_study$G[2], 4) == .8043)
  expect_identical(g$d_study$MeetsTargetG, c(FALSE, FALSE, TRUE))
  expect_identical(g$d_study$MeetsTargetPhi, c(FALSE, TRUE, TRUE))
  expect_true(g$d_study$MeetsG80[2] && !g$d_study$MeetsPhi80[2])
  expect_equal(mfrm_d_study(custom)$TargetG, rep(.8043, 3))
  expect_equal(g$recommended_for_g$Rater, 3L)
  expect_equal(g$recommended_for_phi$Rater, 2L)
  stale <- unserialize(serialize(custom, NULL))
  stale$gtheory$d_study$MeetsTargetG <- TRUE
  stale$gtheory$recommended_for_g <- stale$gtheory$d_study[1L, ]
  expect_identical(tidy(stale, "d_study")$MeetsTargetG, g$d_study$MeetsTargetG)
  md <- render_mfrm_report(stale, include_rater_cards = FALSE)
  expect_match(md, "G target of 0.8043", fixed = TRUE)
  expect_match(md, "Phi target of 0.75", fixed = TRUE)
  expect_match(md, "MeetsG80 and MeetsPhi80 always use 0.80", fixed = TRUE)
  expect_match(md, "12 per person (Rater 3 x Criterion 4", fixed = TRUE)
  old <- g
  old$targets <- NULL
  old$d_study <- old$d_study[setdiff(names(old$d_study), c("TargetG", "TargetPhi", "MeetsTargetG", "MeetsTargetPhi"))]
  expect_identical(summary(old)$targets, c(G = .80, Phi = .80))
  expect_equal(summary(old)$recommended_for_g$Rater, 2L)
  expect_equal(summary(old)$recommended_for_phi$Rater, 3L)
  expect_identical(mfrm_d_study(old)$MeetsTargetG, g$d_study$MeetsG80)
})

test_that("Multivariate targets keep scores separate and tolerate pre-target saved projections", {
  d <- read.csv(system.file("extdata", "mgenova-table12.csv", package = "mfrmr"))
  w <- cbind(Mix = c(V = .75, W = .25), Second = c(V = .1, W = .9))
  grid <- data.frame(Tasks = c(3, 6, 12))
  g <- mfrm_g_study(d, c("V", "W"), rater = NULL, d_study_grid = grid,
                    weights = w, target_g = 0, target_phi = 1)
  expect_equal(nrow(tidy(g, "d_study")), 12L)
  expect_identical(g$univariate$Score, c("V", "W"))
  expect_equal(g$univariate$Tasks, c(6, 6))
  observed <- subset(g$d_study, Tasks == 6 & Score == "Mix")
  expect_equal(g$g_study_summary$G, observed$G)
  expect_equal(g$g_study_summary$Phi, observed$Phi)
  expect_equal(g$recommended_for_g$Score, "Mix")
  expect_equal(g$recommended_for_g$TotalRatingsPerPerson, 3)
  expect_equal(nrow(g$recommended_for_phi), 0L)
  # Adjusted component replay is available only for a univariate analysis.
  single <- mfrm_g_study(d, "V", rater = NULL)
  z <- mfrm_d_study(single, grid, negative_components = "genova_algorithm")
  original <- z$coefficients
  z$targets <- z$gstudy$targets <- NULL
  z$coefficients <- original[setdiff(names(original), c("TotalRatingsPerPerson", "MeetsG80", "MeetsPhi80",
                                                       "TargetG", "TargetPhi", "MeetsTargetG", "MeetsTargetPhi"))]
  expect_identical(summary(z)$MeetsTargetG, original$MeetsG80)
  expect_identical(summary(z)$Phi, original$Phi)
  z$coefficients$Phi[1] <- .1
  expect_error(summary(z), "do not match")
})

test_that("Changing future counts never changes the observed summary", {
  d <- subset(load_mfrmr_data("example_core"), Criterion == "Content")
  grid <- data.frame(Rater = 1:3)
  for (m in c("anova", "minque0")) {
    g <- mfrm_g_study(d, "Score", facets = "Rater", method = m, d_study_grid = grid)
    # Four raters contributed to each observed score. None of the plans used four.
    v <- g$variance_components$Estimate
    expected_g <- v[1] / (v[1] + v[3] / 4)
    expected_phi <- v[1] / (v[1] + (v[2] + v[3]) / 4)
    expect_equal(g$univariate$Rater, 4)
    expect_equal(g$g_study_summary$G, expected_g)
    expect_equal(g$g_study_summary$Phi, expected_phi)
    old <- g
    old$obs_component_denoms <- NULL
    old$g_study_summary$G <- g$d_study$G[1]
    old$univariate <- subset(g$d_study, Kind == "Score")
    expect_equal(summary(old)$univariate, g$univariate)
    expect_equal(glance(old)$G, expected_g)
  }
  w <- mfrm_workflow(d[-1, ], "Person", "Rater", "Score") |>
    step_mfrm_gtheory(g_method = "minque0", d_study_grid = grid, target_g = .60)
  expect_true(is.na(glance(w)$g_coef))
  expect_match(w$gtheory$univariate$PhiStatus, "incomplete or unbalanced")
  expect_equal(w$gtheory$recommended_for_g$Rater, 3L)
  expect_equal(nrow(tidy(w, "d_study")), 6L)
  expect_output(print(w), "incomplete or unbalanced")
  expect_no_warning(md <- render_mfrm_report(w, include_rater_cards = FALSE))
  expect_match(md, "Observed design is incomplete or unbalanced", fixed = TRUE)
  expect_match(md, "For the G target of 0.60", fixed = TRUE)
})

test_that("A raw facet called G cannot replace the projected coefficient", {
  d <- subset(load_mfrmr_data("example_core"), Criterion == "Content")
  d$G <- d$Rater
  wf <- mfrm_workflow(d, "Person", "G", "Score") |>
    step_mfrm_gtheory(g_method = "anova", g_facets = c(Judge = "G"),
      d_study_grid = data.frame(Judge = 1:3), target_g = .60)
  chosen <- wf$gtheory$recommended_for_g
  expect_equal(chosen$Judge, 3L)
  expect_equal(chosen$G, .6247687, tolerance = 1e-6)
  p <- plot(wf, "dstudy", view = "G", draw = FALSE)
  expect_equal(p$data$PrimaryN, 1:3)
  expect_equal(p$data$Coefficient[3], chosen$G)
  expect_match(render_mfrm_report(wf, include_rater_cards = FALSE), "Judge 3", fixed = TRUE)
  expect_error(mfrm_g_study(d, "Score", facets = "G", method = "urgenova"), "reserved")
})

test_that("Undefined projections remain unavailable and invalid targets are rejected", {
  d <- subset(load_mfrmr_data("example_core"), Criterion == "Content")
  d$Score <- 2
  run <- function(...) mfrm_g_study(d, "Score", facets = "Rater", method = "urgenova", ...)
  g <- run(target_g = 0, target_phi = 0)
  expect_true(all(is.na(g$d_study[c("MeetsG80", "MeetsPhi80", "MeetsTargetG", "MeetsTargetPhi")])))
  expect_equal(nrow(g$recommended_for_g), 0L)
  expect_equal(nrow(g$recommended_for_phi), 0L)
  for (bad in list(-.01, 1.01, NA_real_, NaN, Inf, "0.80", TRUE, matrix(.8), c(.5, .9), NULL)) {
    expect_error(run(target_g = bad), "target_g")
    expect_error(run(target_phi = bad), "target_phi")
  }
})
