test_that("one item facet reproduces Rasch, RSM, PCM, 2PL and GPCM calibrations", {
  cases <- readRDS(test_path("fixtures", "item-only.rds"))$cases
  for (model in names(cases)) {
    cell <- cases[[model]]
    X <- cell$X
    d <- expand.grid(Person = rownames(X), Item = colnames(X), stringsAsFactors = FALSE)
    d$Score <- as.vector(X)
    free <- model %in% c("2PL", "GPCM")
    family <- switch(model, Rasch = "RSM", "2PL" = "GPCM", model)
    for (method in if (free) "MML" else c("CML", "MML")) {
      ref <- cell[[method]]
      f <- fit_mfrm(d, "Person", "Item", "Score", model = family, method = method,
        rating_min = 0, rating_max = if (model %in% c("Rasch", "2PL")) 1 else 3,
        step_facet = if (family != "RSM") "Item", slope_facet = if (free) "Item",
        population_sd = if (free) 1,
        spec = if (free) list(noncenter_facet = "Item", gpcm_mml_identification = "unconstrained_slopes"))
      expect_true(f$readiness$ready)
      expect_identical(f$facets$Level, colnames(X))
      expect_identical(f$person$Person, rownames(X))
      # TAM fixes the mean of the population. Its item origins are free.
      shift <- if (method == "MML" && !free) unname(f$population$coefficients[1]) else 0
      expect_lt(abs(as.numeric(logLik(f)) - ref$ll), 1e-4)
      expect_lt(max(abs(f$facets$Estimate - shift - rowMeans(ref$z))), 1e-4)
      if (free) expect_lt(max(abs(f$slopes$Estimate - ref$a)), 1e-4)
      if (method == "MML") expect_lt(max(abs(f$person$EAP - shift - ref$eap)), 1e-4)

      # Test the public prediction path against the external adjacent logits.
      grid <- expand.grid(Item = colnames(X), theta = c(-1, 0, 1), stringsAsFactors = FALSE)
      prob <- predict(f, transform(grid, theta = theta + shift), type = "probs")
      actual <- log(prob[, -1, drop = FALSE] / prob[, -ncol(prob), drop = FALSE])
      i <- match(grid$Item, colnames(X))
      expected <- grid$theta - ref$z[i, , drop = FALSE]
      if (free) expected <- expected * ref$a[i]
      expect_lt(max(abs(actual - expected)), 5e-4)

      info <- compute_information(f, c(-1, 1) + shift, 3L, by = "Item")
      curve <- info$level_curves
      expect_identical(curve$Level, rep(grid$Item, ncol(prob)))
      expect_equal(curve$Probability, as.vector(prob), tolerance = 1e-12)
      p <- exp(t(apply(cbind(0, expected), 1, cumsum)))
      p <- p / rowSums(p)
      k <- seq_len(ncol(p)) - 1
      a <- if (free) ref$a[i] else 1
      ref_info <- a^2 * as.vector(p %*% (k^2) - (p %*% k)^2)
      expect_lt(max(abs(info$level_information$Information - ref_info)), 1e-3)
      batch <- score_mfrm_bundle(mfrm_calibration_bundle(f, model), d, "Item", cut_scores = 0)
      reduced <- predict(f, d[d$Item != "I1", ], type = "wle")
      change <- subset(batch$influence, Level == "I1")
      expect_equal(change$Estimate, reduced$Estimate)
      expect_equal(change$SE, reduced$SE)
    }
  }
})

test_that("a large MML profile step preserves a supported limit and warns on the other", {
  X <- readRDS(test_path("fixtures", "item-only.rds"))$weak
  d <- expand.grid(Person = rownames(X), Item = colnames(X), stringsAsFactors = FALSE)
  d$Score <- c(X)
  f <- fit_mfrm(d, "Person", "Item", "Score", model = "GPCM", method = "MML",
    step_facet = "Item", slope_facet = "Item", population_sd = 1,
    spec = list(noncenter_facet = "Item", gpcm_mml_identification = "unconstrained_slopes"),
    control = list(reltol = 1e-11, maxit = 2000L, quad_points = 61L))
  expect_true(f$readiness$ready)
  expect_lt(confint(f, parm = "Item:I1")[1,1], -40)
  expect_warning(ci <- confint(f, parm = "Item:I1", se_type = "profile"), "both profile limits for Item:I1")
  expect_true(is.na(ci[1,1]))
  expect_equal(unname(ci[1,2]), -1.64592, tolerance = 1e-4)
  expect_true(is.finite(f$facets$Estimate[1]))
})

test_that("profiling an MML calibration with WLE scoring uses a valid diagnostic vector", {
  X <- readRDS(test_path("fixtures", "item-only.rds"))$cases$Rasch$X
  d <- expand.grid(Person = rownames(X), Item = colnames(X), stringsAsFactors = FALSE)
  d$Score <- c(X)
  fit <- fit_mfrm(d, "Person", "Item", "Score", method = "MML", person_score = "WLE")
  ci <- confint(fit, parm = "Item:I1", se_type = "profile")
  expect_true(all(is.finite(ci)))
  expect_lt(ci[1,1], fit$facets$Estimate[1])
  expect_gt(ci[1,2], fit$facets$Estimate[1])
})
