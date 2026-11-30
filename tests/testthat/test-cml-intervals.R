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
