test_that("A saved G-study never borrows a calibration or reader version", {
  d <- load_mfrmr_data("example_core")
  wf <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score")
  stopifnot(is.null(summary(wf)$g_study_provenance))
  wf <- step_mfrm_gtheory(wf, d_study_grid = data.frame(Rater = 1:3, Criterion = 4),
                          target_g = .8043, target_phi = .75)
  expected <- c(g_study_mfrmr = as.character(getNamespaceVersion("mfrmr")),
                g_study_method = "urgenova")
  expect_identical(summary(wf)$g_study_provenance, expected)
  expect_identical(summary(wf$gtheory)$g_study_provenance, expected)
  md <- render_mfrm_report(wf, include_rater_cards = FALSE)
  expect_match(md, paste("g_study_mfrmr |", expected[1L]), fixed = TRUE)
  expect_match(md, "g_study_method | urgenova", fixed = TRUE)
  expected_table <- summary(wf)$d_study
  wf$gtheory$package_version <- NULL
  wf <- step_mfrm_measure(wf, method = "JML")
  old <- unserialize(serialize(wf, NULL))
  expect_identical(summary(old)$g_study_provenance[["g_study_mfrmr"]], "unknown")
  expect_identical(summary(old)$d_study, expected_table)
  md <- render_mfrm_report(old, include_rater_cards = FALSE)
  expect_match(md, "g_study_mfrmr | unknown", fixed = TRUE)
  expect_match(md, paste("calibration_mfrmr |", expected[1L]), fixed = TRUE)
  old$gtheory$package_version <- "0.4.19"
  old$fit$provenance$manifest["calibration_mfrmr"] <- "0.4.18"
  md <- render_mfrm_report(old, include_rater_cards = FALSE)
  expect_match(md, "g_study_mfrmr | 0.4.19", fixed = TRUE)
  expect_match(md, "calibration_mfrmr | 0.4.18", fixed = TRUE)
})

test_that("Conflicting stored targets cannot reverse a staffing recommendation", {
  d <- load_mfrmr_data("example_core")
  w <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score") |>
    step_mfrm_gtheory(d_study_grid = data.frame(Rater = 1:3, Criterion = 4),
                       target_g = .8043, target_phi = .75)
  g <- w$gtheory
  row <- g$d_study[2L, ]
  expect_true(!row$MeetsTargetG && row$MeetsTargetPhi && row$MeetsG80 && !row$MeetsPhi80)
  w$gtheory$targets <- c(G = .80, Phi = .80)
  bad <- "inconsistent saved targets"
  expect_error(summary(w), bad)
  expect_error(render_mfrm_report(w, include_rater_cards = FALSE), bad)
  expect_error(plot(w$gtheory, view = "G", target_g = .70), bad)
  expect_error(mfrm_d_study(w$gtheory), bad)
  w$gtheory <- g
  w$gtheory$d_study$TargetPhi[2] <- .80
  expect_error(tidy(w, "d_study"), bad)

  # A complete pair survives a missing column. A plot override is local.
  g$d_study$TargetG <- NULL
  expect_identical(summary(g)$targets, c(G = .8043, Phi = .75))
  p <- plot(g, target_phi = .80)
  expect_equal(unique(p$data$Target), c(.8043, .80))
  expect_equal(summary(g)$recommended_for_phi$Rater, 2)
})

test_that("Multivariate projections check the original G-study as well as their own targets", {
  d <- read.csv(system.file("extdata", "mgenova-table12.csv", package = "mfrmr"))
  g <- mfrm_g_study(d, c("V", "W"), rater = NULL, target_g = .72, target_phi = .65)
  z <- mfrm_d_study(g, data.frame(Tasks = c(3, 6)))
  bad <- z
  bad$gstudy$targets["G"] <- .80
  expect_error(summary(bad), "inconsistent saved targets")
  z$targets <- z$gstudy$targets <- NULL
  z$coefficients$TargetG <- z$coefficients$TargetPhi <- NULL
  tab <- summary(z)
  expect_true(all(tab$TargetG == .72 & tab$TargetPhi == .65))
  expect_identical(tab$MeetsTargetG, tab$G >= .72)
  expect_false(any(plot(z)$data$ReferenceOnly))
})

test_that("A criterion-specific severity reversal does not change the raw-score G-study", {
  facets <- c("Rater", "Criterion")
  wf <- mfrm_workflow(load_mfrmr_data("example_core"), "Person", facets, "Score",
                      rating_min = 1, rating_max = 4)
  a <- step_mfrm_measure(wf, method = "MML")
  b <- step_mfrm_measure(wf, method = "MML", facet_interactions = list(facets))
  content <- data.frame(Rater = c("R03", "R04"), Criterion = "Content")
  gap <- function(fit) -diff(predict(fit, content, type = "link", theta = 0))
  expect_true(a$fit$converged && b$fit$converged)
  expect_equal(c(nobs(a$fit), nobs(b$fit)), c(768, 768))
  expect_gt(gap(a$fit), 0)
  expect_lt(gap(b$fit), 0)
  expect_gt(as.numeric(logLik(b$fit)), as.numeric(logLik(a$fit)))
  expect_lt(AIC(a$fit), AIC(b$fit))
  project <- function(w) step_mfrm_gtheory(w, g_method = "urgenova")$gtheory$d_study
  expect_equal(project(a), project(b))
})

test_that("Person interactions distinguish two equally sized crossed plans", {
  grid <- data.frame(Rater = c(2, 4), Criterion = c(4, 2))
  g <- mfrm_g_study(load_mfrmr_data("example_core"), "Score",
                    facets = c("Rater", "Criterion"), method = "reml", d_study_grid = grid)
  x <- g$d_study
  v <- setNames(g$variance_components$Estimate, g$variance_components$Component)
  error <- function(pr, pc) pr / x$Rater + pc / x$Criterion +
    v[["Person:Rater:Criterion,e"]] / (x$Rater * x$Criterion)
  pr <- v[["Person:Rater"]]
  pc <- v[["Person:Criterion"]]
  absolute <- error(pr, pc) + v[["Rater"]] / x$Rater + v[["Criterion"]] / x$Criterion +
    v[["Rater:Criterion"]] / (x$Rater * x$Criterion)
  expect_equal(x$TotalRatingsPerPerson, c(8, 8))
  expect_equal(x$RelErrorVar, error(pr, pc))
  expect_equal(x$G, v[["Person"]] / (v[["Person"]] + error(pr, pc)))
  expect_equal(x$Phi, v[["Person"]] / (v[["Person"]] + absolute))
  expect_lt(diff(x$RelErrorVar), 0)
  expect_equal(diff(error(0, 0)), 0)
  expect_equal(diff(error(pc, pr)), -diff(x$RelErrorVar))
})
