test_that("R compares nested models on the same ratings and checks estimator sensitivity separately", {
  ratings <- load_mfrmr_data("example_core")
  rsm <- function(method) {
    fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
             model = "RSM", method = method, rating_min = 1, rating_max = 4)
  }
  pcm <- function(data) {
    fit_mfrm(data, "Person", c("Rater", "Criterion"), "Score",
             model = "PCM", step_facet = "Criterion", method = "MML",
             rating_min = 1, rating_max = 4)
  }
  fits <- list(MML = rsm("MML"), JML = rsm("JML"), CML = rsm("CML"))
  alternative <- pcm(ratings)
  models <- compare_mfrm(fits$MML, alternative, labels = c("RSM", "PCM"), nested = TRUE)
  expect_true(models$comparison_basis$ic_comparable)
  expect_identical(models$comparison_basis$lrt_status, "computed")
  expect_equal(models$table$N, rep(nrow(ratings), 2L))
  expect_equal(models$table$BIC_N, rep(length(unique(ratings$Person)), 2L))
  expect_equal(models$lrt$df, 6)
  expect_equal(models$lrt$ChiSq, 2 * diff(c(logLik(fits$MML), logLik(alternative))))
  expect_equal(models$table$DeltaAIC[2], 0)
  expect_equal(models$table$DeltaBIC[1], 0)

  # Matching row counts cannot make changed scores or different likelihoods comparable.
  changed <- ratings
  changed$Score[1] <- changed$Score[1] %% 4L + 1L
  for (other in list(pcm(changed), fits$CML)) {
    expect_warning(blocked <- compare_mfrm(fits$MML, other, nested = TRUE), "Nested LRT")
    expect_false(blocked$comparison_basis$ic_comparable)
    expect_true(all(is.na(blocked$table[c("DeltaAIC", "DeltaBIC")])))
    expect_identical(blocked$comparison_basis$lrt_status, "ineligible")
    expect_null(blocked$lrt)
  }

  pair <- list(R04_minus_R01 = c(R04 = 1, R01 = -1))
  gaps <- lapply(fits, mfrm_contrasts, contrasts = pair, facet = "Rater")
  for (m in names(fits)) {
    fit <- fits[[m]]
    expect_identical(glance(fit)$method, m)
    gap <- summary(gaps[[m]])
    beta <- coef(fit, "facets")
    V <- vcov(fit, facet = "Rater")
    expect_identical(gap$Status, "provided")
    expect_equal(gap$Estimate, unname(beta["Rater:R04"] - beta["Rater:R01"]))
    expect_equal(gap$SE^2, V["R04", "R04"] + V["R01", "R01"] - 2 * V["R04", "R01"])
    expect_gt(gap$Lower, 0)
  }
  decisions <- vapply(c(.20, .30, .80), function(tol) {
    summary(gaps$MML, tolerance = tol)$Decision
  }, "")
  expect_identical(decisions, c("review", "hold", "equivalent"))
})

test_that("the downloaded R script supplies the baseline and ratings for follow-up fits", {
  skip_if_not_installed("shiny", minimum_version = "1.7.0")
  shiny::testServer(mfrmr_viewer(run = FALSE)$serverFuncSource(), {
    session$setInputs(source = "sample", example = "core", person = "Person", score = "Score",
                      facets = c("Rater", "Criterion"), lo = 1, hi = 4, model = "RSM", method = "MML")
    session$setInputs(fit_example = 1L)
    saved <- new.env(parent = baseenv())
    invisible(utils::capture.output(sys.source(output$script, saved)))
    expect_equal(tidy(saved$fit), current()$facets)
    pcm <- fit_mfrm(saved$ratings, "Person", c("Rater", "Criterion"), "Score",
                    model = "PCM", step_facet = "Criterion", method = "MML",
                    rating_min = 1, rating_max = 4)
    models <- compare_mfrm(saved$fit, pcm, nested = TRUE)
    expect_identical(models$comparison_basis$lrt_status, "computed")
    cml <- fit_mfrm(saved$ratings, "Person", c("Rater", "Criterion"), "Score",
                    model = "RSM", method = "CML", rating_min = 1, rating_max = 4)
    pair <- list(R04_minus_R01 = c(R04 = 1, R01 = -1))
    gaps <- lapply(list(saved$fit, cml), mfrm_contrasts, contrasts = pair, facet = "Rater")
    expect_true(all(vapply(gaps, function(x) summary(x)$Status == "provided", logical(1))))
  })
})

test_that("group comparisons and contrast counts use the saved rater role", {
  # Only the teachers have different assignments by group. The other facet
  # happens to be named Rater and has three levels shared by everyone.
  d <- transform(mfrmr_example_core, Teacher = Rater, Rater = Criterion)
  d <- d[d$Rater != "Content", ]
  people <- unique(d[c("Person", "Group")])
  people$X <- rep(1:4, length.out = nrow(people))
  calibrate <- function(links) {
    panel <- (d$Group == "A") == (d$Teacher %in% c("R01", "R02"))
    fit_mfrm(d[panel | d$Person %in% links, ], "Person", c("Teacher", "Rater"), "Score",
             rating_records = list(rater = "Teacher"),
             population_formula = ~ X + Group, person_data = people)
  }
  expect_warning(f <- calibrate("P031"), "Person-by-Teacher.*P031")
  f <- unserialize(serialize(f, NULL))
  req <- list(group = "Group", covariate = "X", at = 2, reference = "A")
  gap <- mfrm_group_contrasts(f, "Group", "X", 2, "A")
  expect_identical(attr(gap, "basis", exact = TRUE)$RaterFacet, "Teacher")
  expect_equal(attr(gap, "support", exact = TRUE)$LinkedPersons, c(24, 1))
  expect_identical(gap$Status, rep("single_person_link", 2))
  expect_true(all(is.na(gap[c("Estimate", "SE", "Lower", "Upper")])))
  expect_equal(summary(f, group_contrasts = req)$group_contrasts, gap)
  forest <- plot(f, type = "group_contrasts", group_contrasts = req)$data
  expect_identical(forest$Status, gap$Status)
  expect_true(all(is.na(forest$Estimate)))
  pair <- mfrm_contrasts(f, list(gap = c(R02 = 1, R01 = -1)), facet = "Teacher")
  expect_equal(pair$design$RaterLevels, 4L)

  req$rater_facet <- "Rater"
  explicit <- mfrm_group_contrasts(f, "Group", "X", 2, "A", rater_facet = "Rater")
  expect_identical(attr(explicit, "basis", exact = TRUE)$RaterFacet, "Rater")
  expect_equal(attr(explicit, "support", exact = TRUE)$LinkedPersons, c(24, 24))
  expect_equal(summary(f, group_contrasts = req)$group_contrasts, explicit)
  expect_equal(plot(f, type = "group_contrasts", group_contrasts = req)$data$Estimate, explicit$Estimate)
  ok <- mfrm_group_contrasts(calibrate(c("P031", "P032")), "Group", "X", 2, "A")
  expect_equal(attr(ok, "support", exact = TRUE)$LinkedPersons, c(24, 2))
  expect_true(all(ok$Status == "provided" & is.finite(ok$SE)))
})

test_that("rater contrasts and feedback respect the facet that owns the thresholds", {
  d <- mfrmr_example_core
  facets <- c("Rater", "Criterion")
  pair <- list(gap = c(R04 = 1, R01 = -1))
  for (step in facets) {
    fit <- fit_mfrm(d, "Person", facets, "Score", model = "PCM", method = "MML",
                    step_facet = step, rating_min = 1, rating_max = 4)
    w <- step_mfrm_diagnose(mfrm_workflow(d, "Person", facets, "Score", fit = fit))
    gap <- summary(mfrm_contrasts(fit, pair, "Rater"))
    expect_identical(gap$Status, "provided")
    report <- render_mfrm_report(w, facet_contrasts = pair, contrast_facet = "Rater",
                                 include_rater_cards = TRUE)
    card <- render_mfrm_report(w, rater = "R04")
    if (step == "Rater") {
      expect_match(gap$PositiveLocation, "higher in location")
      expect_match(report, "Thresholds can vary by Rater")
      expect_false(grepl("Higher values indicate stricter ratings|predicted to assign lower ratings", report))
      expect_match(card, "locations alone cannot rank expected ratings")
      expect_false(grepl("RankFromLeastSevere|RankFromHighestExpectedRating", card))
    } else {
      expect_match(gap$PositiveLocation, "more severe")
      expect_match(report, "predicted to assign lower ratings")
      expect_match(card, "RankFromLeastSevere")
    }
  }
})
