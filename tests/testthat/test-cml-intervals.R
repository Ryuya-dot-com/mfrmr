test_that("faceted CML reproduces eRm conditional log likelihoods, contrasts and intervals", {
  for (model in c("RSM", "PCM")) {
    for (panel in c("complete", "linked")) {
      fixture <- readRDS(test_path("fixtures", sprintf("erm-cml-%s-%s.rds", model, panel)))
      ref <- fixture$reference
      expect_identical(ref$status, c("available", "available"))
      expect_identical(ref$target, c("R2_minus_R1", "second_step_C1"))
      fit <- fit_mfrm(fixture$data, "Person", c("Rater", "Criterion"), "Score", model = model,
                      method = "CML", step_facet = if (model == "PCM") "Criterion",
                      rating_min = 0L, rating_max = 2L)
      expect_true(fit$readiness$ready)
      expect_lt(abs(as.numeric(logLik(fit)) - ref$loglik[1L]), 1e-4)
      contrast <- c(R1 = -1, R2 = 1)
      b <- coef(fit, type = "facets")[paste0("Rater:", names(contrast))]
      V <- vcov(fit, facet = "Rater")[names(contrast), names(contrast)]
      estimate <- sum(contrast * b)
      se <- sqrt(drop(contrast %*% V %*% contrast))
      key <- if (model == "RSM") "Common:Step_2" else "C1:Step_2"
      expect_lt(max(abs(c(estimate, coef(fit, "steps")[key]) - ref$estimate)), 1e-4)
      expect_lt(max(abs(c(se, sqrt(vcov(fit, component = "steps")[key, key])) - ref$se)), 1e-4)
      intervals <- rbind(estimate + c(-1, 1) * qnorm(.975) * se,
                         confint(fit, component = "steps")[key, ])
      expect_lt(max(abs(intervals - as.matrix(ref[c("lower", "upper")]))), 1e-4)
    }
  }
})

test_that("CML rater-by-group inference needs informative within-person links", {
  d <- load_mfrmr_data("example_bias")
  target <- d$Rater == "R01" & d$Group == "B"
  last <- sort(unique(d$Person[target]))[1L]
  fit_panel <- function(dat) {
    fit_mfrm(dat, "Person", c("Rater", "Criterion", "Group"), "Score", method = "CML",
             dummy_facets = "Group", facet_interactions = list(c("Rater", "Group")),
             rating_min = 1, rating_max = 4)
  }
  empty <- fit_panel(d[!target, ])
  expect_equal(empty$conditional_location_rank$rank, 8L)
  expect_equal(empty$conditional_location_rank$columns, 9L)
  expect_error(confint(empty, component = "interactions"), "conditional_location_rank_deficient")

  legacy <- empty
  legacy$conditional_location_rank <- list(rank = 9L, columns = 9L)
  expect_error(confint(legacy, component = "interactions"), "conditional_location_rank_deficient")

  link <- d[!target | d$Person == last, ]
  expect_equal(fit_panel(link)$conditional_location_rank$rank, 9L)
  link$Score[link$Person == last] <- 1L
  expect_equal(fit_panel(link)$conditional_location_rank$rank, 8L)
})
