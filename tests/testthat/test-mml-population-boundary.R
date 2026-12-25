test_that("linked MML rejects separation with one or both directions of cross-rating", {
  persons <- data.frame(Person = paste0("P", 1:24),
    Pool = factor(rep(c("A", "B"), each = 12)))
  cells <- expand.grid(Id = 1:24, Criterion = c("C1", "C2"),
    stringsAsFactors = FALSE)
  cells$Person <- persons$Person[cells$Id]
  cells$Rater <- as.character(persons$Pool[cells$Id])
  cells$Score <- 1L + (cells$Id + (cells$Criterion == "C2")) %% 4L
  one_way <- cells[cells$Id %in% 1:3, ]
  one_way$Rater <- "B"
  one_way$Score <- 1L
  reverse <- cells[cells$Id %in% 13:15, ]
  reverse$Rater <- "A"
  reverse$Score <- 4L

  fit <- function(link, model = "RSM", home = cells, person_data = persons,
                  formula = ~ 0 + Pool, anchors = NULL, group_anchors = NULL) {
    fit_mfrm(rbind(home, link), "Person", c("Rater", "Criterion"), "Score",
      rating_min = 1, rating_max = 4, method = "MML", model = model,
      step_facet = if (model == "PCM") "Criterion" else NULL,
      population_formula = formula, person_data = person_data, quad_points = 21L,
      anchors = anchors, group_anchors = group_anchors)
  }
  separated <- rbind(one_way, reverse)
  expect_error(fit(one_way), "No finite maximum-likelihood.*Rater")
  expect_error(fit(separated, "PCM"), "No finite maximum-likelihood.*Rater")
  balanced <- separated
  balanced$Score[c(1L, nrow(balanced))] <- c(4L, 1L)
  mixed <- separated
  mixed$Score[c(1L, nrow(mixed))] <- c(2L, 3L)
  result_mixed <- fit(mixed, "PCM")
  fair_mixed <- fair_average_table(result_mixed, facets = "Person")$raw_by_facet$Person
  expect_equal(nrow(fair_mixed), nrow(persons))
  expect_true(all(is.finite(fair_mixed$FairM)))

  # Additional covariates, signs and anchor combinations run in the full suite.
  skip_on_cran()
  persons$X <- rep(c(-1, 1, 1, -1), 6)
  expect_error(fit(one_way, formula = ~ 0 + Pool + X),
    "No finite maximum-likelihood.*Rater")
  flipped <- separated
  flipped$Score <- 5L - flipped$Score
  expect_error(fit(flipped), "No finite maximum-likelihood.*Rater")

  third <- cells[cells$Id %in% 1:12, ]
  third$Person <- paste0("C", third$Person)
  three_home <- rbind(cells, third)
  three_people <- rbind(persons, data.frame(Person = unique(third$Person),
    Pool = factor("C"), X = persons$X[1:12]))
  expect_error(fit(one_way, "PCM", three_home, three_people),
    "No finite maximum-likelihood.*Rater")

  three_people$Trend <- as.integer(three_people$Pool) - 2L
  separate_home <- three_home
  separate_home$Rater[separate_home$Person %in% third$Person] <- "C"
  bridge <- cells[cells$Id %in% 13:15, ]
  bridge$Rater <- "C"
  bridge$Score <- 1L
  links <- rbind(one_way, bridge)
  anchor <- function(level) data.frame(Facet = "Rater", Level = level, Anchor = 0)
  for (formula in list(~ Trend, ~ 0 + Trend)) {
    expect_error(fit(links, "PCM", separate_home, three_people, formula),
      "No finite maximum-likelihood.*Rater")
  }
  expect_error(fit(links, "PCM", separate_home, three_people, anchors = anchor("B")),
    "No finite maximum-likelihood.*Rater")
  group <- data.frame(Facet = "Rater", Level = c("A", "C"), Group = "AC", GroupValue = 0)
  expect_error(fit(links, "PCM", separate_home, three_people, group_anchors = group),
    "No finite maximum-likelihood.*Rater")

  result_bal <- fit(balanced, "PCM")
  fair_bal <- fair_average_table(result_bal, facets = "Person")$raw_by_facet$Person
  expect_equal(nrow(fair_bal), nrow(persons))
  expect_true(all(is.finite(fair_bal$FairM)))

  result <- fit(mixed, "PCM", three_home, three_people)
  fair <- fair_average_table(result, facets = "Person")$raw_by_facet$Person
  expect_equal(nrow(fair), nrow(three_people))
  expect_true(all(is.finite(fair$FairM)))

  three_people$Trend <- as.integer(three_people$Pool) - 2L
  separate_home <- three_home
  separate_home$Rater[separate_home$Person %in% third$Person] <- "C"
  bridge <- cells[cells$Id %in% 13:15, ]
  bridge$Rater <- "C"
  bridge$Score <- 1L
  links <- rbind(one_way, bridge)
  anchor <- function(level) data.frame(Facet = "Rater", Level = level, Anchor = 0)
  finite_fair <- function(result) {
    fair <- fair_average_table(result, facets = "Person")$raw_by_facet$Person
    expect_equal(nrow(fair), nrow(three_people))
    expect_true(all(is.finite(fair$FairM)))
  }
  finite_fair(fit(links, "PCM", separate_home, three_people, anchors = anchor(LETTERS[1:3])))
  links$Score[match(c("B", "C"), links$Rater)] <- 2L
  finite_fair(fit(links, "PCM", separate_home, three_people, ~ Trend))
  mixed_covariate <- fit(mixed, person_data = persons, formula = ~ 0 + Pool + X)
  expect_true(all(is.finite(fair_average_table(mixed_covariate, facets = "Person")$raw_by_facet$Person$FairM)))

  # A single numeric trend cannot freely shift A and C together relative to B.
  three_people$Pool <- as.integer(three_people$Pool)
  expect_s3_class(fit(one_way, "PCM", three_home, three_people, formula = ~ Pool), "mfrm_fit")
  three_people$Pool <- factor(three_people$Pool)
})

test_that("Rasch MML estimates the common population on the centered facet scale", {
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  models <- if (mfrmr_full_regression()) c("RSM", "PCM") else "RSM"
  for (model in models) {
    fit <- function(...) fit_mfrm(d, "Person", facets, "Score", model = model,
                                  step_facet = if (model == "PCM") "Rater", ...)
    default <- fit()
    explicit <- fit(population_formula = ~ 1)
    expect_warning(fixed <- fit(spec = list(population_sd = 1)), "mean 0 and SD 1",
                   class = "mfrm_fixed_population_warning")
    expect_identical(default$population$table$Term, c("(Intercept)", "SD"))
    expect_equal(default$population$table, explicit$population$table)
    expect_equal(default$loglik, explicit$loglik)
    expect_identical(fixed$population$mode, "fixed")
    expect_equal(fixed$population$variance, 1)
    expect_null(default$population$fixed_assumption)
    expect_identical(fixed$population$fixed_assumption$reason_code, "population_variance_fixed")
    ci <- confint(fixed, component = "population")
    expect_identical(dim(ci), c(0L, 2L))
    expect_identical(attr(ci, "reason_code"), "population_variance_fixed")
    expect_true(all(is.finite(confint(fixed, component = "facets"))))
    expect_true(all(is.finite(confint(fixed, component = "steps"))))
    expect_null(attr(confint(default, component = "population"), "reason_code"))
    expect_equal(default$summary$FreeParams - fixed$summary$FreeParams, 2L)
    expect_gte(default$loglik + 1e-8, fixed$loglik)

    # Moving the free origin into the criterion facet gives the same likelihood.
    alternate <- fit(noncenter_facet = "Criterion")
    expect_identical(alternate$population$table$Term, "SD")
    expect_equal(alternate$loglik, default$loglik, tolerance = 1e-8)
    expect_equal(alternate$population$sigma, default$population$sigma, tolerance = 1e-6)
    expect_equal(fitted(alternate), fitted(default), tolerance = 1e-5)
    expect_no_warning(zero_mean <- fit(population_formula = ~ 0))
    expect_identical(zero_mean$population$table$Term, "SD")
    expect_true(all(is.finite(confint(zero_mean, component = "population")["Pop:SD", ])))
    anchored <- fit(noncenter_facet = "Criterion",
      anchors = data.frame(Facet = "Criterion", Level = d$Criterion[1L], Anchor = 0))
    expect_identical(anchored$population$table$Term, c("(Intercept)", "SD"))
    expect_equal(anchored$loglik, default$loglik, tolerance = 1e-8)

    batched <- mfrm_batch_fit(list(d), "Person", facets, "Score", model = model,
                              step_facet = if (model == "PCM") "Rater")[[1L]]
    expect_equal(batched$population$table, default$population$table, tolerance = 1e-6)
    shared <- mfrm_batch_fit(d, "Person", facets, "Score", score_matrix = cbind(d$Score), model = model,
                             step_facet = if (model == "PCM") "Rater")[[1L]]
    expect_equal(shared$population$table, default$population$table, tolerance = 1e-6)
  }
  expect_warning(fixed <- fit_mfrm(d, "Person", facets, "Score", population_sd = 1.3),
                 "mean 0 and SD 1.3", class = "mfrm_fixed_population_warning")
  expect_equal(fixed$population$sigma, 1.3)
  # Saved fits from before the reporting change retain their population specification.
  fixed$population$fixed_assumption <- NULL
  expect_identical(summary(fixed)$population$fixed_assumption$sd, 1.3)
  expect_output(print(fixed), "conditional on these values")
  expect_output(print(summary(fixed)), "mean 0 and SD 1.3")
  expect_identical(attr(confint(fixed, "population"), "reason_code"), "population_variance_fixed")
  workflow <- mfrm_workflow(d, "Person", facets, "Score", fit = fixed)
  expect_match(render_mfrm_report(workflow), "mean 0 and SD 1.3")

  # Multiple replicates share one warning in both batch interfaces.
  expect_no_warning(expect_warning(
    fits <- mfrm_batch_fit(list(d, d), "Person", facets, "Score", population_sd = 1.3),
    class = "mfrm_fixed_population_warning"))
  expect_equal(fits[[2L]]$population$fixed_assumption, summary(fixed)$population$fixed_assumption)
  expect_no_warning(expect_warning(
    compact <- mfrm_batch_fit(d, "Person", facets, "Score", score_matrix = cbind(d$Score, d$Score),
                              population_sd = 1.3, return_fits = FALSE),
    class = "mfrm_fixed_population_warning"))
  expect_equal(attr(compact, "fixed_population"), fits[[1L]]$population$fixed_assumption)
  expect_error(fit_mfrm(d, "Person", facets, "Score", population_sd = 0), "finite positive scalar")
})

test_that("RSM and PCM reproduce TAM on the same population scale", {
  for (model in c("RSM", "PCM")) {
    ref <- readRDS(test_path("fixtures", paste0("tam-population-", model, ".rds")))
    for (setting in c("estimated", "fixed")) {
      args <- list(data = ref$ratings, person = "Person", facets = c("Rater", "Criterion"),
                   score = "Score", model = model, method = "MML", rating_min = 0, rating_max = 3)
      if (identical(model, "PCM")) args$step_facet <- "Criterion"
      if (setting == "fixed") args$population_sd <- 1
      if (setting == "fixed") {
        expect_warning(fit <- do.call(fit_mfrm, args), class = "mfrm_fixed_population_warning")
      } else {
        fit <- do.call(fit_mfrm, args)
      }
      expect_true(fit$summary$InferenceReady)
      expect_identical(fit$population$mode, setting)
      mu <- if (setting == "fixed") 0 else unname(fit$population$coefficients["(Intercept)"])
      target <- ref$targets[[setting]]

      # TAM fixes its person origin at zero. At that origin the negative
      # adjacent log odds are the cell thresholds on TAM's scale.
      prob <- predict(fit, newdata = transform(ref$cells, theta = mu), type = "probs")
      threshold <- -log(prob[, -1L] / prob[, -ncol(prob)])
      eap <- fit$person$EAP[match(ref$person, fit$person$Person)] - mu
      expect_lt(abs(mu - target$mu), 1e-4)
      expect_lt(abs(fit$population$variance - target$variance), 1e-4)
      expect_lt(abs(fit$loglik - target$loglik), 1e-4)
      expect_lt(max(abs(threshold - target$threshold)), 1e-4)
      expect_lt(max(abs(eap - target$eap)), 1e-4)
    }
  }
})

test_that("MML batch fits preserve valid replicates when one replicate hits a population boundary", {
  d <- load_mfrmr_data("example_core")
  persons <- sort(unique(as.character(d$Person)))
  pd <- data.frame(Person = persons, Group = rep(c("A", "B"), each = length(persons) / 2L))
  d_mid <- d
  d_mid$Score[d_mid$Person %in% pd$Person[pd$Group == "A"]] <- 4L
  ref <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML",
                  population_formula = ~ Group, person_data = pd, mml_integration = "fixed")
  smat <- cbind(d$Score, d_mid$Score, d$Score)

  expect_warning(
    bf_mat <- mfrm_batch_fit(d, "Person", c("Rater", "Criterion"), "Score",
                             score_matrix = smat, method = "MML", population_formula = ~ Group,
                             person_data = pd, mml_integration = "fixed"),
    "replicate 2.*No finite maximum-likelihood"
  )
  expect_warning(
    bf_lst <- mfrm_batch_fit(list(d, d_mid, d), "Person", c("Rater", "Criterion"), "Score",
                             method = "MML", population_formula = ~ Group,
                             person_data = pd, mml_integration = "fixed"),
    "replicate 2.*No finite maximum-likelihood"
  )
  for (bf in list(bf_mat, bf_lst)) {
    expect_identical(vapply(bf, function(z) z$converged, logical(1)), c(TRUE, FALSE, TRUE))
    expect_equal(bf[[1L]]$xi, ref$xi, tolerance = 1e-10)
    expect_equal(bf[[3L]]$xi, ref$xi, tolerance = 1e-10)
    expect_identical(attr(bf, "errors")$Replicate, 2L)
    expect_match(attr(bf, "errors")$Error, "No finite maximum-likelihood")
  }
  expect_warning(
    bf_cmp <- mfrm_batch_fit(d, "Person", c("Rater", "Criterion"), "Score",
                             score_matrix = smat, method = "MML", population_formula = ~ Group,
                             person_data = pd, mml_integration = "fixed", return_fits = FALSE),
    "replicate 2.*No finite maximum-likelihood"
  )
  expect_identical(nrow(bf_cmp), 3L)
  expect_identical(bf_cmp$Converged, c(TRUE, FALSE, TRUE))
  expect_match(bf_cmp$Error[2L], "No finite maximum-likelihood")
})

test_that("a balanced independent panel cannot release a population interval by reordering people", {
  d <- expand.grid(Rater = c("R1", "R2"), Person = 1:320)
  for (pat in list(rep(0:3, 80), rep(0:3, each = 80))) {
    d$Score <- c(rbind(pat %/% 2, pat %% 2))
    f <- suppressWarnings(fit_mfrm(d, "Person", "Rater", "Score", method = "MML"))
    expect_equal(f$population$zero_sd_loglik, 320 * log(.25), tolerance = 1e-10)
    expect_false(f$readiness$ready)
    expect_true("population_variance_not_resolved" %in% f$readiness$reason_codes)
    expect_error(confint(f, "population"), "population_variance_not_resolved")
    # Saved fits predate the diagnostic and may contain optimistic readiness.
    f$population$zero_sd_loglik <- NULL
    f$readiness <- list(ready = TRUE, status = "ready", reason_codes = character())
    expect_error(confint(f, "population"), "population_variance_not_resolved")
  }
  # 25 random permutations must ALL withhold inference.
  set.seed(2026049L)
  pat0 <- rep(0:3, 80)
  for (k in seq_len(25L)) {
    perm <- sample.int(320L)
    d$Score <- c(rbind(pat0[perm] %/% 2, pat0[perm] %% 2))
    fk <- suppressWarnings(fit_mfrm(d, "Person", "Rater", "Score", method = "MML"))
    expect_false(fk$readiness$ready)
    expect_true("population_variance_not_resolved" %in% fk$readiness$reason_codes)
  }
  pat <- rep(0:3, c(90, 70, 70, 90))
  d$Score <- c(rbind(pat %/% 2, pat %% 2))
  positive <- fit_mfrm(d, "Person", "Rater", "Score", method = "MML")
  expect_true(positive$readiness$ready)
  expect_gt(positive$loglik, positive$population$zero_sd_loglik)
  expect_true(all(is.finite(confint(positive, "population"))))
  fixed <- suppressWarnings(fit_mfrm(d, "Person", "Rater", "Score", method = "MML", population_sd = 1))
  expect_true(is.na(fixed$population$zero_sd_loglik))
  expect_false("population_variance_not_resolved" %in% fixed$readiness$reason_codes)
})

test_that("weakly identified Pop:log_sd SEs withhold RSM/PCM population SD intervals", {
  d <- load_mfrmr_data("example_core")
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML")
  idx <- match("Pop:log_sd", rownames(f$xi_covariance_model))
  expect_false(is.na(idx))
  f$xi_covariance_model[idx, idx] <- 25^2
  rd <- mfrmr:::.mfrm_readiness(f)
  expect_false(rd$ready)
  expect_true("population_variance_not_resolved" %in% rd$reason_codes)
  expect_error(confint(f, "population"), "population_variance_not_resolved")
})

