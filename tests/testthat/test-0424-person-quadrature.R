test_that("a converged five-node fit can seriously understate a person's posterior SD", {
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  fit <- fit_mfrm(d, "Person", facets, "Score",
    control = list(mml_integration = "fixed", quad_points = 5L))
  expect_true(fit$converged && fit$readiness$ready)
  expect_null(fit$quadrature_check)
  expect_identical(fit$control$quad_points, 5L)

  # Integrate the RSM posterior directly from the printed calibration.
  # For this complete panel, the total minus the minimum is sufficient.
  rows <- d[d$Person == "P016", ]
  i <- match("P016", fit$person$Person)
  difficulty <- Reduce("+", lapply(facets, function(f) {
    b <- fit$facets[fit$facets$Facet == f, ]
    b$Estimate[match(rows[[f]], b$Level)]
  }))
  step <- c(0, cumsum(fit$steps$Estimate))
  pop <- fit$population$table$Estimate
  log_density <- function(x) {
    y <- outer(x, difficulty, "-")
    den <- 1 + exp(y - step[2]) + exp(2 * y - step[3]) + exp(3 * y - step[4])
    sum(rows$Score - 1) * x - rowSums(log(den)) + dnorm(x, pop[1], pop[2], log = TRUE)
  }
  moment <- function(k) {
    integrate(function(x) x^k * exp(log_density(x) - log_density(0)),
              -15, 15, rel.tol = 1e-10)$value
  }
  mu <- moment(1) / moment(0)
  sd <- sqrt(moment(2) / moment(0) - mu^2)
  expect_lt(fit$person$PosteriorSD[i], sd / 4)
  check <- fit$person_quadrature_check
  expect_equal(check$differences[[i, "eap"]], abs(fit$person$EAP[i] - mu), tolerance = 1e-8)
  expect_equal(check$differences[[i, "posterior_sd"]],
               abs(fit$person$PosteriorSD[i] - sd) / sd, tolerance = 1e-8)
  expect_true(check$blocked[i])
  expect_true(all(is.na(confint(fit, "person")[i, ])))
  expect_true(all(is.finite(confint(fit, "facets"))))

  fine <- fit_mfrm(d, "Person", facets, "Score",
    control = list(mml_integration = "fixed", quad_points = 127L))
  expect_false(any(.mfrm_person_quadrature_blocked(fine)))
  expect_true(all(is.finite(confint(fine, "person"))))
  fine$person_quadrature_check <- NULL
  expect_true(all(.mfrm_person_quadrature_blocked(fine)))
})

test_that("manual quadrature withholds only affected rows in single and batch fits", {
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  fit <- fit_mfrm(d, "Person", facets, "Score",
    control = list(mml_integration = "adaptive", quad_points = 5L))
  pending <- .mfrm_person_quadrature_blocked(fit)
  expect_true(any(pending) && any(!pending))
  expect_identical(is.na(unname(confint(fit, "person")[, 1L])), pending)
  batch <- mfrm_batch_fit(d, "Person", facets, "Score", score_matrix = cbind(d$Score, d$Score),
    threads = 2L, mml_integration = "adaptive", quad_points = 5L)
  for (b in batch) expect_identical(.mfrm_person_quadrature_blocked(b), pending)
  compact <- mfrm_batch_fit(list(d), "Person", facets, "Score", return_fits = FALSE,
    mml_integration = "adaptive", quad_points = 5L)
  expect_identical(compact$QuadratureStatus, "person_quadrature_not_verified")
})

test_that("free calibration and primary WLE cannot mask posterior changes in auto mode", {
  d <- load_mfrmr_data("example_core")
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", person_score = "WLE")
  expect_true(length(fit$xi) > 0L && fit$quadrature_check$stable)
  for (name in c("EAP", "PosteriorSD")) {
    perturbed <- fit
    perturbed$person[[name]][1L] <- fit$person[[name]][1L] + .01
    check <- .mfrm_eval_quad_step(fit, perturbed, 31L, 63L, FALSE)$quadrature_check
    expect_false(check$stable)
    expect_equal(unname(check$differences["parameter"]), 0)
    expect_equal(unname(check$differences["expected_score"]), 0)
  }
})

test_that("person drift withholds unverified or unfinished inference across waves", {
  d <- load_mfrmr_data("example_core")
  facets <- c("Rater", "Criterion")
  base <- fit_mfrm(d, "Person", facets, "Score")
  low <- fit_mfrm(d, "Person", facets, "Score",
    control = list(mml_integration = "adaptive", quad_points = 5L))
  pending <- low$person$Person[.mfrm_person_quadrature_blocked(low)]
  expect_warning(anchors <- make_anchor_table(low, include_person = TRUE), "unverified quadrature")
  expect_true(all(pending %in% anchors$Level[anchors$Facet == "Person"]))
  # Force independence solely to exercise the SE calculation on matched IDs.
  drift <- function(other) detect_anchor_drift(list(base, other), include_person = TRUE,
    alignment = "none", independent_waves = TRUE)$table
  expect_warning(tab <- drift(low), "unverified EAP")
  hold <- tab$Facet == "Person" & tab$Level %in% pending
  expect_true(all(tab$Status[hold] == "person_quadrature_not_verified"))
  expect_true(all(is.na(tab[hold, c("SE", "pValue", "Flagged")])))
  expect_true(all(is.finite(tab$SE[!hold])))
  low$converged <- FALSE
  expect_warning(make_anchor_table(low, include_person = TRUE, readiness_policy = "review"),
                 "optimizer endpoints")
  expect_warning(tab <- drift(low), "did not converge")
  expect_true(all(tab$Status[tab$Facet == "Person"] == "optimizer_not_converged"))
  expect_true(all(is.na(tab$SE)))

  expect_warning(link <- anchor_to_baseline(d, base, "Person", facets, "Score",
    anchor_facets = character(), include_person = TRUE,
    drift_reference = data.frame(Facet = "Person", Level = "P016"),
    control = list(mml_integration = "fixed", quad_points = 5L)), "unverified EAP")
  expect_true(all(is.na(link$drift$Flag)))
  expect_true(all(link$drift$Status[link$drift$Level != "P016"] == "person_quadrature_not_verified"))
})
