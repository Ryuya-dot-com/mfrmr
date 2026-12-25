test_that("failed optimizations withhold interaction inference across extractors", {
  d <- load_mfrmr_data("example_core")
  pair <- c("Rater", "Criterion")
  cols <- c("ModelSE", "SandwichSE", "z", "pValue")
  for (method in c("JML", "MML", "CML")) {
    fit <- suppressWarnings(fit_mfrm(d, "Person", pair, "Score", method = method,
      facet_interactions = pair, control = list(maxit = 1L)))
    expect_true("optimizer_not_converged" %in% fit$readiness$reason_codes)
    expect_equal(nrow(fit$interactions), 16L)
    expect_true(all(is.finite(fit$interactions$Estimate)))
    expect_true(all(is.na(fit$interactions[cols])))
    # A previously saved fit can still contain the old unguarded table.
    fit$interactions[cols] <- 1
    expect_true(all(is.na(summary(fit)$interactions[cols])))
    expect_true(all(is.na(tidy(fit, component = "interactions")$std.error)))
    metric <- mfrmr:::.mfrm_convert_metric(fit, preserve = "slopes")
    expect_true(all(is.na(metric$interactions[cols])))
  }
})

test_that("convergence alone does not qualify a disconnected interaction for testing", {
  d <- load_mfrmr_data("example_core")
  pair <- c("Rater", "Criterion")
  keep <- (as.integer(factor(d$Person)) <= 24L) == (d$Rater %in% c("R01", "R02"))
  f <- fit_mfrm(d[keep, ], "Person", pair, "Score", method = "MML",
                facet_interactions = pair, warn_connectivity = FALSE)
  expect_true(f$converged)
  expect_true("population_assumption_linked" %in% f$readiness$reason_codes)
  expect_equal(nrow(f$interactions), 16L)
  expect_true(all(is.na(f$interactions$pValue)))
})

test_that("a failed quadrature check invalidates both inline tests", {
  d <- load_mfrmr_data("example_core")
  pair <- c("Rater", "Criterion")
  f <- fit_mfrm(d, "Person", pair, "Score", method = "MML", facet_interactions = pair,
                bias_facets = pair)
  expect_true(f$readiness$ready)
  expect_true(any(is.finite(f$interactions$pValue)))
  expect_true(any(is.finite(f$local_bias$pValue)))
  coarse <- f
  coarse$xi[1] <- coarse$xi[1] + 1
  checked <- .mfrm_eval_quad_step(coarse, f, 15L, 31L, FALSE)
  expect_false(checked$summary$InferenceReady)
  expect_true(all(is.na(checked$interactions$pValue)))
  expect_true(all(is.na(checked$local_bias[c("BiasSE", "tStat", "pValue", "Lower95", "Upper95")])))
  expect_true(all(grepl("quadrature_sensitivity_not_stable", checked$local_bias$InferenceReason)))
})

test_that("JMLE tests the interaction on the ratings used for calibration", {
  d <- expand.grid(Person = 1:6, Rater = c("A","B"), Criterion = c("C","D"))
  # The diagonal cells always win, with balanced margins for both facets.
  d$Score <- as.integer((d$Rater == "A") == (d$Criterion == "C"))
  d$Score[d$Person == 5] <- 1L
  d$Score[d$Person == 6] <- 0L
  d$Unit <- "constant"
  pair <- c("Rater","Criterion")
  fit <- function(x, model, interaction = pair, slope = "Unit", ...) {
    suppressWarnings(fit_mfrm(x, "Person", if (model == "GPCM") c(pair, "Unit") else pair,
      "Score", model = model, method = "JMLE", step_facet = if (model != "RSM") "Criterion",
      slope_facet = if (model == "GPCM") slope, facet_interactions = interaction, ...))
  }
  # The 16 active ratings have log likelihood -16 log(1 + exp(-t)).
  # Increasing the zero-margin interaction t always improves it.
  mixed <- d
  mixed$Score[d$Person == 4] <- 1L - mixed$Score[d$Person == 4]
  for (model in c("RSM","PCM","GPCM")) {
    additive <- fit(d, model, NULL)
    expect_true(additive$readiness$ready)
    joint <- fit(d, model)
    expect_identical(joint$boundary_audit$status, "no_finite_structural_mle")
    expect_true("structural_likelihood_boundary" %in% summary(joint)$readiness$reason_codes)
    expect_true(all(is.na(joint$interactions[c("ModelSE","SandwichSE","z","pValue")])))
    expect_error(confint(joint, "interactions"), "structural_likelihood_boundary")
    expect_error(vcov(joint), "no_finite_structural_mle")
    refit <- suppressWarnings(estimate_bias(additive, interaction_facets = pair, method = "joint"))
    expect_true(refit$joint_fit$boundary_audit$detected)
    expect_true(all(is.na(refit$table$pValue)))
    regular <- fit(mixed, model)
    expect_true(regular$readiness$ready)
    expect_equal(abs(regular$interactions$Estimate), rep(log(3), 4), tolerance = 1e-5)
    expect_true(all(is.finite(regular$interactions$pValue)))
  }
  for (type in c("full_predictor", "ability_only"))
    expect_true(fit(d, "GPCM", slope = "Rater", slope_type = type)$boundary_audit$detected)
  expect_false(fit(d, "GPCM", xtreme = .3)$boundary_audit$detected)
  # Earlier saved fits used every row and could report a finite Wald test.
  joint$boundary_audit <- list(detected = FALSE, status = "not_detected_sufficient_test", audit_version = 2L)
  joint$readiness <- list(ready = TRUE, status = "ready")
  joint$interactions$ModelSE <- joint$interactions$pValue <- 1
  old <- unserialize(serialize(joint, NULL))
  expect_false(summary(old)$readiness$ready)
  expect_true(all(is.na(summary(old)$interactions$pValue)))
  expect_true(all(is.na(tidy(old, "interactions")$std.error)))
  expect_error(confint(old, "interactions"), "structural_likelihood_boundary")
  old$encoding$score0 <- NULL
  expect_true("structural_boundary_not_checked" %in% summary(old)$readiness$reason_codes)
})

test_that("GMFRM JML structural intervals include the estimated person parameters", {
  # Both raters score every person. The cell counts make severity, category
  # steps and the discrimination ratio identifiable without random draws.
  d <- expand.grid(Person = sprintf("P%02d", 1:8), Rater = c("A", "B"), Score = 0:2,
                   stringsAsFactors = FALSE)
  theta <- rep(seq(-1.4, 1.4, length.out = 8), 6)
  side <- ifelse(d$Rater == "A", 1, -1)
  alpha <- exp(.35 * side)
  eta <- theta - .2 * side
  mass <- cbind(1, exp(alpha * (eta + .6)), exp(2 * alpha * eta))
  counts <- round(24 * (mass / rowSums(mass))[cbind(seq_len(nrow(d)), d$Score + 1L)])
  d <- d[rep(seq_len(nrow(d)), counts), ]
  fit <- fit_mfrm(d, "Person", "Rater", "Score", model = "GMFRM", method = "JML",
                  slope_facet = "Rater", step_facet = "Rater", repeated_ratings = "independent")
  expect_true(fit$readiness$ready)
  expect_identical(fit$summary$StructuralCovariance, "joint_observed")
  expect_match(summary(fit)$inference_scope, "jointly estimated abilities")
  b <- coef(fit, type = "free")
  pid <- match(d$Person, fit$person$Person)
  side <- ifelse(d$Rater == "A", 1, -1)
  nll <- function(x) {
    a <- exp(side * x["LogSlope:Rater:A"])
    eta <- x[pid] - side * x["Rater:A"]
    step <- x[paste0(d$Rater, ":Step_1")]
    mass <- cbind(1, exp(a * (eta - step)), exp(2 * a * eta))
    -sum(log(mass[cbind(seq_len(nrow(d)), d$Score + 1L)] / rowSums(mass)))
  }
  par <- c(setNames(fit$person$Estimate, fit$person$Person), b)
  expect_equal(nll(par), -fit$loglik, tolerance = 1e-8)
  H <- optimHess(par, nll)
  V <- solve(H)[names(b), names(b)]
  expect_equal(vcov(fit), V, tolerance = 1e-4)
  expect_gt(V["LogSlope:Rater:A", "LogSlope:Rater:A"],
            solve(H[names(b), names(b)])["LogSlope:Rater:A", "LogSlope:Rater:A"])
  for (component in c("facets", "steps", "slopes")) {
    expect_equal(unname(diag(vcov(fit, component = component))), fit[[component]]$ModelSE^2)
  }
  se <- sqrt(V["LogSlope:Rater:A", "LogSlope:Rater:A"])
  expect_warning(ci <- confint(fit, component = "slopes"), "below-nominal")
  expect_equal(unname(ci[1, ]),
               unname(exp(b["LogSlope:Rater:A"] + c(-1,1) * qnorm(.975) * se)), tolerance = 1e-4)
  old <- fit
  old$summary$StructuralCovariance <- NULL
  expect_match(summary(old)$inference_scope, "predates the covariance label")
})

test_that("a conditional slope SE cannot replace a singular joint information matrix", {
  # The shared person has ability zero for either slope. Each other person's
  # free ability can absorb any change in the slope of their sole rater.
  counts <- c(4L, 4L, 6L, 2L)
  d <- data.frame(Person = rep(c("link", "link", "one", "two"), each = 8),
                  Rater = rep(c("A", "B", "A", "B"), each = 8),
                  Score = unlist(lapply(counts, function(n) rep(1:0, c(n, 8L-n)))))
  expect_warning(f <- fit_mfrm(d, "Person", "Rater", "Score", model = "GMFRM", method = "JML",
                slope_facet = "Rater", step_facet = "Common", repeated_ratings = "independent",
                anchors = data.frame(Facet = "Rater", Level = c("A","B"), Anchor = 0),
                warn_connectivity = FALSE), "could not be inverted")
  expect_true(f$converged)
  expect_false(f$readiness$ready)
  expect_true("structural_information_unavailable" %in% f$readiness$reason_codes)
  expect_true(all(is.na(vcov(f))))
  expect_true(all(is.na(f$slopes$ModelSE)))
  expect_warning(ci <- confint(f, component = "slopes"), "could not be inverted")
  expect_true(all(is.na(ci)))
  expect_identical(rownames(ci), c("Rater:A","Rater:B"))
  expect_identical(attr(ci,"reason_code"), "structural_information_unavailable")
  expect_true(all(is.finite(tidy(f, "slopes")$estimate)))
  expect_error(confint(f, component = "slopes", parm = "absent"), "Unknown parameter")
})

test_that("weak finite joint Wald limits stay visible without enabling automated decisions", {
  d <- expand.grid(Item = c("A","B"), Person = 1:100)
  d$Rater <- "R"
  d$Score <- as.integer((d$Item == "A") == (d$Person <= 51L))
  expect_warning(f <- fit_mfrm(d, "Person", c("Rater","Item"), "Score",
      model = "GMFRM", method = "JML", slope_facet = "Rater", step_facet = "Common",
      anchors = data.frame(Facet = "Item", Level = c("A","B"), Anchor = c(-1,1)),
      reltol = 1e-12), class = "mfrm_interval_warning")
  expect_false(f$readiness$ready)
  expect_match(summary(f)$inference_scope, "review only")
  expect_warning(ci <- confint(f, "slopes"), "weakly identified")
  expect_identical(attr(ci, "reason_code"), "scale_weakly_identified")
  # At the profiled optimum theta = 0 and p = .51 for the easier item.
  a <- qlogis(.51)
  se <- 1 / sqrt(200 * .51 * .49)
  expect_equal(as.numeric(ci), exp(log(a) + c(-1,1)*qnorm(.975)*se/a), tolerance = 1e-5)
  expect_warning(tab <- tidy(f, "slopes"), "review only")
  expect_identical(tab$inference_status, "review_required")
  expect_equal(c(tab$conf.low,tab$conf.high), as.numeric(ci))
  expect_error(confint(f, "slopes", se_type = "profile"), "not ready")
  expect_error(confint(f, "person"), "not ready")
  bias <- estimate_bias(f, "Rater", "Item")$table
  expect_true(all(bias$InferenceStatus == "review_required"))
  expect_true(all(is.na(bias$pAdj)) && all(bias$NTested == 0))
  f$converged <- FALSE
  expect_warning(ci <- confint(f, "slopes"), "did not converge")
  expect_true(all(is.na(ci)))
  expect_true("optimizer_not_converged" %in% attr(ci, "reason_code"))
})

test_that("a weak scale leaves a finite contrast visible and all decisions on hold", {
  d <- expand.grid(Item = c("A","B"), Person = 1:200, Judge = c("J","K"))
  d$Rater <- "R"
  d$Score <- as.integer((d$Item == "A") == (d$Person <= 101L))
  expect_warning(f <- fit_mfrm(d, "Person", c("Rater","Item","Judge"), "Score",
      model = "GMFRM", method = "JML", slope_facet = "Rater", step_facet = "Common",
      anchors = data.frame(Facet = "Item", Level = c("A","B"), Anchor = c(-1,1)),
      reltol = 1e-12), "weakly identified")
  expect_warning(x <- mfrm_contrasts(f, list(J_K = c(J=1,K=-1)), facet="Judge",
                                     tolerance=100), "review only")
  tab <- summary(x)
  expect_equal(tab$Estimate, 0, tolerance=1e-6)
  v <- vcov(f, facet="Judge")
  expect_equal(tab$SE, sqrt(v["J","J"] + v["K","K"] - 2*v["J","K"]))
  expect_true(is.finite(tab$Lower) && tab$Lower > -100 && tab$Upper < 100)
  expect_identical(tab$Decision, "hold")
  expect_identical(tab$Status, "scale_weakly_identified")
  expect_warning(ci <- confint(x), "review only")
  expect_equal(as.numeric(ci), c(tab$Lower,tab$Upper))
  expect_identical(unname(attr(ci, "reason_code")), tab$Status)
  expect_identical(summary(x, tolerance=200)$Decision, "hold")
  expect_match(tab$Note, "review only")
})
