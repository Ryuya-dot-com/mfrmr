test_that("D-study views share targets, unrounded projections and a common scale", {
  d <- load_mfrmr_data("example_core")
  f <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))$fit
  wf <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score", fit = f) |>
    step_mfrm_gtheory(target_phi = .85, d_study_grid = expand.grid(Rater = 1:5, Criterion = 2:4))
  g <- wf$gtheory
  before <- tidy(wf, "d_study")
  row <- which(before$Rater == 4 & before$Criterion == 3)
  expect_equal(before$Phi[row], .8313667, tolerance = 1e-6)
  expect_true(before$MeetsPhi80[row] && !before$MeetsTargetPhi[row])
  for (view in c("split", "G", "Phi", "overlay")) {
    keys <- if (view %in% c("G", "Phi")) view else c("G", "Phi")
    p <- plot(wf, "dstudy", view = view, draw = FALSE)
    direct <- plot(g, type = "dstudy", view = view)
    expect_equal(direct$data, p$data)
    expect_equal(unique(p$data$Key), keys)
    b <- ggplot2::ggplot_build(p)
    expect_equal(nrow(b$layout$layout), if (view == "split") 2L else 1L)
    expect_equal(p$scales$get_scales("y")$limits, c(0, 1))
    expect_equal(unlist(lapply(b$data, `[[`, "yintercept")), unname(g$targets[keys]))
    expect_identical(p$data$Met, p$data$Coefficient >= p$data$Target)
    for (k in keys) {
      ix <- p$data$Key == k
      expect_equal(p$data$Coefficient[ix], before[[k]])
      expect_equal(p$data$SEM[ix], before[[if (k == "G") "RelSEM" else "AbsSEM"]])
      expect_identical(p$data$Met[ix], before[[paste0("MeetsTarget", k)]])
    }
  }
  expect_equal(nrow(ggplot2::ggplot_build(plot(g))$layout$layout), 2L)
  phi <- plot(wf, "dashboard", view = "Phi", target_phi = .80, draw = FALSE)$fourth
  expect_equal(unique(phi$data$Key), "Phi")
  expect_true(phi$data$Met[row])
  q <- plot(wf, "dstudy_frontier", view = "Phi", target_phi = .80, draw = FALSE)
  expect_identical(q$data$Met, phi$data$Met)
  expect_equal(min(q$data$Ratings[q$data$Met]), min(before$TotalRatingsPerPerson[before$MeetsPhi80]))
  expect_identical(tidy(wf, "d_study"), before)
  expect_identical(wf$gtheory, g)
})

test_that("D-study target labels handle legacy results, endpoints and close targets", {
  d <- subset(load_mfrmr_data("example_core"), Criterion == "Content")
  g <- mfrm_g_study(d, "Score", facets = "Rater", method = "urgenova")
  expect_identical(g$targets, c(G = .80, Phi = .80))
  g$targets <- NULL
  layers <- function(...) ggplot2::ggplot_build(plot(g, view = "overlay", ...))$data
  values <- function(x, column) unlist(lapply(x, `[[`, column))
  default <- layers()
  expect_equal(values(default, "yintercept"), .80)
  expect_equal(values(default, "label"), "Target 0.80")
  expect_equal(values(layers(target_g = 0, target_phi = 1), "yintercept"), c(0, 1))
  expect_equal(values(layers(target_phi = .805), "label"), c("G target 0.80", "Phi target 0.805"))
  expect_error(plot(g, view = "P"), "view")
  expect_error(plot(g, view = c("G", "Phi")), "view")
  expect_error(plot(g, type = "variance", target_phi = .7), "dstudy")
  expect_error(plot(g, target_g = 1.01), "target_g")
  expect_error(plot(g, target_phi = NA_real_), "target_phi")
  expect_error(plot(g, targt_phi = .7), "targt_phi")
})

test_that("multivariate plots keep each scenario, score and its own available metrics", {
  d <- read.csv(system.file("extdata", "mgenova-table12.csv", package = "mfrmr"))
  grid <- data.frame(Tasks = c(3, 6, 12))
  g <- mfrm_g_study(d, c("V", "W"), rater = NULL, d_study_grid = grid, target_phi = .825)
  z <- mfrm_d_study(g, grid, weights = g$weights)
  p <- plot(g, view = "Phi")
  expect_equal(p$data$Coefficient, g$d_study$Phi)
  expect_equal(unique(p$data$Target), .825)
  expect_equal(nlevels(p$data$Scenario), 3L)
  q <- plot(z, target_g = .6)
  expect_equal(q$data$Coefficient, c(z$coefficients$G, z$coefficients$Phi))
  expect_equal(unique(q$data$Target), c(.6, .825))
  expect_equal(nrow(ggplot2::ggplot_build(q)$layout$layout), 2L * length(unique(z$coefficients$Score)))
  expect_equal(nrow(ggplot2::ggplot_build(plot(z, view = "overlay"))$layout$layout),
               length(unique(z$coefficients$Score)))
})

test_that("observed points are distinct from projected multivariate plans", {
  d <- read.csv(system.file("extdata", "mgenova-table12.csv", package = "mfrmr"))
  wf <- mfrm_workflow(d, "Person", "Task", "V") |>
    step_mfrm_gtheory(g_scores = c("V", "W"), g_method = "anova",
                      d_study_grid = data.frame(Tasks = c(3, 6, 12)), target_phi = .85)
  expect_silent(projected <- plot(wf, "dstudy", draw = FALSE))
  expect_silent(observed <- plot(wf, "gstudy", draw = FALSE))
  expect_equal(nrow(observed$data), 6L)
  expect_equal(projected$data$PrimaryN, rep(c(3, 6, 12), 2))
  expect_equal(observed$data$Coefficient[1], projected$data$Coefficient[2])
  expect_equal(observed$data$Coefficient[4], projected$data$Coefficient[5])
  expect_equal(projected$data$Target, rep(c(.80, .85), each = 3L))
})
