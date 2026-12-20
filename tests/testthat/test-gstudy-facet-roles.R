test_that("fixing either facet changes the universe and preserves the rating budget", {
  skip_on_cran()
  d <- load_mfrmr_data("example_gtheory_crossed")
  d$Score <- (d$Content + d$Organization) / 2
  both <- mfrm_g_study(d, score = "Score")
  expect_identical(mfrm_g_study(d, score = "Score",
    facet_roles = c(Task = "random", Rater = "random")), both)
  vc <- with(both$variance_components, setNames(RawEstimate, Component))
  for (fixed in c("Task", "Rater")) {
    random <- setdiff(c("Rater", "Task"), fixed)
    nr <- both$design$counts[[random]]
    nf <- both$design$counts[[fixed]]
    roles <- setNames(c("fixed", "random"), c(fixed, random))
    # Orthogonal balanced ANOVA: the person-by-fixed term enters the
    # universe. Interactions with the random facet still enter error.
    u <- vc[["Person"]] + vc[[paste0("Person:", fixed)]] / nf
    rel <- (vc[[paste0("Person:", random)]] + vc[["Residual"]] / nf) / nr
    abs_err <- rel + (vc[[random]] + vc[["Rater:Task"]] / nf) / nr
    plan <- setNames(data.frame(n = c(2, nr)), random)
    for (m in c("anova", "minque0", "urgenova")) {
      g <- mfrm_g_study(d, score = "Score", method = m, facet_roles = roles,
                        d_study_grid = plan, truncate_negative = FALSE)
      expect_equal(g$variance_components$RawEstimate,
                   c(u, (abs_err - rel) * nr, rel * nr), tolerance = 1e-10)
      expect_equal(g$design$source_rows, nrow(d))
      expect_equal(g$n_obs, 40 * nr)
      expect_equal(g$g_study_summary$Phi, u / (u + abs_err), tolerance = 1e-10)
      expect_identical(summary(g)$design$facet_roles[names(roles)], roles)
      expect_output(print(g), paste("Fixed levels and weights:", fixed))
      expect_equal(unique(g$d_study$TotalRatingsPerPerson), c(2 * nf, 48))
      copy <- unserialize(serialize(g, NULL))
      future <- mfrm_d_study(copy, plan)
      tab <- if (m == "urgenova") future else summary(future)
      expect_equal(tab$G, u / (u + rel * nr / plan[[1L]]), tolerance = 1e-10)
      expect_equal(tab$Phi, u / (u + abs_err * nr / plan[[1L]]), tolerance = 1e-10)
      expect_equal(tab$TotalRatingsPerPerson, c(2 * nf, 48))
      expect_error(mfrm_d_study(copy, data.frame(Rater = 8, Task = 6)), "random facet")
    }
  }
})

test_that("fixed level weights retain mGENOVA Appendix E cross-score covariance", {
  wide <- read.csv(system.file("extdata", "mgenova-table12.csv", package = "mfrmr"))
  long <- rbind(transform(wide, Criterion = "V", Score = V),
                transform(wide, Criterion = "W", Score = W))
  w <- c(W = .25, V = .75)
  g <- mfrm_g_study(long[nrow(long):1, ], score = "Score", facets = c("Criterion", "Task"),
    facet_roles = c(Task = "random", Criterion = "fixed"), fixed_weights = list(Criterion = w))
  # Printed matrices in Brennan (2001), Manual for mGENOVA 2.1, Appendix E.
  expected <- .75^2 * c(.36815, .34444, 1.25222) + .25^2 * c(.36889, .32000, 1.53667) +
    2 * .75 * .25 * c(.31926, .09185, .70481)
  expect_lt(max(abs(g$variance_components$RawEstimate - expected)), 5.1e-6)
  expect_equal(g$design$fixed_weights$Criterion, c(V = .75, W = .25))
  comparison <- mfrm_g_study(wide, c("V", "W"), rater = NULL, weights = w)
  expect_equal(g$variance_components$RawEstimate, comparison$variance_components$RawEstimate)
  d <- mfrm_d_study(g, data.frame(Tasks = c(3, 6)))
  expect_output(print(d), "V=0.75")
  expect_equal(d$coefficients$TotalRatingsPerPerson, c(6, 12))
  ci <- confint(d, parm = "G", assumption = "normal")
  expect_equal(ci$Estimate, d$coefficients$G)
  expect_s3_class(summary(d, intervals = ci), "summary.mfrm_multivariate_d_study")
})

test_that("fixed rubric levels, task weights and score weights have distinct roles", {
  x <- load_mfrmr_data("example_gtheory_crossed")
  long <- rbind(transform(x, Criterion = "Content", Score = Content),
                transform(x, Criterion = "Organization", Score = Organization))
  f <- c("Rater", "Task", "Criterion")
  w <- c(Content = .6, Organization = .4)
  roles <- c(Task = "random", Criterion = "fixed", Rater = "random")
  g <- mfrm_g_study(long, score = "Score", facets = f, facet_roles = roles,
                     fixed_weights = list(Criterion = w))
  ref <- mfrm_g_study(x, scores = names(w), weights = w, facets = f[1:2])
  expect_equal(g$variance_components$RawEstimate, ref$variance_components$RawEstimate)
  plan <- expand.grid(Rater = 1:2, Task = 2:3)
  d <- mfrm_d_study(g, plan)
  expected <- summary(mfrm_d_study(ref, plan))
  expect_equal(d$coefficients$Phi, expected$Phi[expected$Kind == "Composite"])
  expect_equal(d$coefficients$TotalRatingsPerPerson, 2 * plan$Task * plan$Rater)
  roles["Task"] <- "fixed"
  a <- mfrm_g_study(long, score = "Score", facets = f, facet_roles = roles,
                    fixed_weights = list(Criterion = w))
  b <- mfrm_g_study(x, scores = names(w), weights = w,
                    facet_roles = c(Rater = "random", Task = "fixed"))
  expect_equal(a$variance_components$RawEstimate, b$variance_components$RawEstimate)
  expect_equal(summary(mfrm_d_study(a))$TotalRatingsPerPerson, 96)
  expect_equal(unique(b$d_study$TotalRatingsPerPerson), 48)
})

test_that("invalid roles and unsupported assignments cannot silently change the score", {
  d <- load_mfrmr_data("example_core")
  roles <- c(Rater = "random", Criterion = "fixed")
  run <- function(x = d, role = roles, w = NULL, ...)
    mfrm_g_study(x, score = "Score", facets = names(roles), facet_roles = role, fixed_weights = w, ...)
  for (bad in list(unname(roles), roles[1], roles[c(1, 1)], c(roles, Other = "random"),
                   c(Rater = "unknown", Criterion = "fixed"), c(Rater = NA, Criterion = "fixed")))
    expect_error(run(role = bad), "facet_roles")
  expect_error(run(role = c(Rater = "fixed", Criterion = "fixed")), "random facet")
  expect_error(run(nesting = c(Rater = "Criterion")), "nesting")
  expect_error(run(d[-1, ], method = "minque0"), "complete crossed")
  expect_error(run(rbind(d, d[1, ]), method = "urgenova"), "exactly one")
  expect_error(run(d[c(1, 1, 3:nrow(d)), ]), "exactly one")
  d2 <- d
  d2$Score[1] <- NA
  expect_error(run(d2, missing = "omit"), "complete identifiers")
  expect_error(run(w = list(Rater = 1)), "fixed_weights")
  expect_error(run(w = list(Criterion = NULL)), "observed level")
  expect_error(run(d_study_grid = data.frame(Rater = 2, Criterion = 3)), "random facet")
  z <- run(w = list(Criterion = c(Accuracy = 0, Language = 0, Organization = 0, Content = 1)))
  ref <- mfrm_g_study(d[d$Criterion == "Content", ], score = "Score", facets = "Rater")
  expect_equal(z$variance_components, ref$variance_components)
  expect_equal(summary(mfrm_d_study(z, data.frame(Rater = 1)))$TotalRatingsPerPerson, 4)
  for (bad in list(c(.5, .5), c(A = .5, B = .5), c(Content = 1, Content = 0),
                   c(Content = -1, Accuracy = 2, Language = 0, Organization = 0),
                   c(Content = .1, Accuracy = .1, Language = .1, Organization = .1)))
    expect_error(run(w = list(Criterion = bad)), "observed level")
  constant <- run(transform(d, Score = 1))
  expect_true(all(is.na(mfrm_d_study(constant)$coefficients$G)))
})

test_that("the workflow reports original rating rows and keeps calibration separate", {
  x <- load_mfrmr_data("example_core")
  roles <- c(Rater = "random", Criterion = "fixed")
  wf <- mfrm_analysis(x, "Person", names(roles), "Score", g_facet_roles = roles,
    g_fixed_weights = list(Criterion = c(Accuracy = .1, Content = .4, Language = .2, Organization = .3)),
    d_study_grid = data.frame(Rater = 1:3), dff_group = "Group", dff_min_obs = 10L,
    dff_focal = "A", dff_p_adjust = "bonferroni")
  path <- tempfile(fileext = ".rds")
  on.exit(unlink(path), add = TRUE)
  saveRDS(wf, path)
  restored <- readRDS(path)
  expect_identical(restored$gtheory$design, wf$gtheory$design)
  expect_identical(summary(restored)$dff_screening, summary(wf)$dff_screening)
  wf <- restored
  expect_equal(summary(wf)$dff_overview$MinObs, 10L)
  expect_equal(summary(wf)$dff_overview$Focal, "A")
  expect_equal(summary(wf)$dff_overview$Adjustment, "bonferroni")
  expect_equal(wf$gtheory$d_study$TotalRatingsPerPerson, c(4, 8, 12))
  expect_equal(wf$fit$n_obs, nrow(x))
  expect_equal(wf$gtheory$n_obs, nrow(x) / 4)
  expect_output(print(wf), "Random facets: Rater")
  for (fmt in c("markdown", "html")) {
    report <- render_mfrm_report(wf, fmt, include_rater_cards = FALSE)
    expect_match(report, "768 of 768 input rows", fixed = TRUE)
    expect_match(report, "Fixed levels and weights: Criterion", fixed = TRUE)
    expect_match(report, "Content=0.4", fixed = TRUE)
  }
})

test_that("Henderson projections keep errors and availability separate for each plan", {
  d <- expand.grid(Person = 1:4, Rater = 1:2, Task = 1:2)
  d$Content <- (d$Person + d$Task * d$Rater) %% 4
  plan <- data.frame(Rater = c(4, 1, 2, 4), Task = c(1, 2, 2, 1))
  g <- mfrm_g_study(d, score = "Content", method = "urgenova", d_study_grid = plan)
  expect_identical(mfrm_d_study(g, plan), g$d_study)

  # Relative error = 1 / Rater - 2 / (Rater * Task) + 1 / Task.
  vc <- g$variance_components
  vc$Estimate[] <- 0
  vc$Estimate[match(c("Person", "Person:Rater", "Person:Task", "Person:Rater:Task,e", "Rater"),
                    vc$Component)] <- c(2, 1, 1, -2, 1)
  g$variance_components <- vc
  ds <- mfrm_d_study(g, plan)
  expect_equal(ds$RelErrorVar, c(.75, .5, .5, .75))
  expect_equal(ds$AbsErrorVar, c(1, 1.5, 1, 1))
  expect_equal(ds$TotalRatingsPerPerson, c(4, 2, 4, 4))
  g$variance_components$Estimate[vc$Component == "Person:Task"] <- 0
  ds <- mfrm_d_study(g, plan)
  negative <- "Negative projected error variance"
  expect_identical(ds$GStatus, c(negative, "Available", "Available", negative))
  expect_equal(ds$G, c(NA, 1, 1, NA))
  expect_equal(ds$Phi, c(1, 2/3, .8, 1))
})
