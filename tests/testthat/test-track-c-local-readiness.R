test_that("C-1 isolates a single boundary-separated rater without blanking healthy raters", {
  set.seed(4801)
  persons <- paste0("P", sprintf("%02d", 1:24))
  raters <- paste0("R", 1:8)
  d <- expand.grid(Person = persons, Rater = raters, stringsAsFactors = FALSE)
  theta <- rnorm(length(persons), 0, 1.0)
  sev <- seq(-0.6, 0.6, length.out = length(raters))
  eta <- theta[match(d$Person, persons)] - sev[match(d$Rater, raters)]
  d$Score <- pmin(4L, pmax(1L, as.integer(round(2.5 + 0.8 * eta + rnorm(nrow(d), 0, 0.55)))))
  # Force R1 to give only maximum scores (boundary separation)
  d$Score[d$Rater == "R1"] <- 4L

  for (method in c("MML", "JML")) {
    f <- suppressWarnings(fit_mfrm(d, "Person", "Rater", "Score", model = "RSM", method = method,
                                   rating_min = 1, rating_max = 4))
    sm <- summary(f)
    expect_false(sm$readiness$ready)
    expect_identical(sm$readiness$overall_status, "partial")
    expect_true(all(c("ElementStatus", "ComponentId") %in% names(f$facets)))
    expect_true("ComponentId" %in% names(f$person))
    expect_identical(f$facets$ElementStatus[f$facets$Level == "R1"], "boundary_separated")
    expect_true(all(f$facets$ElementStatus[f$facets$Level != "R1"] == "locally_identified"))
    expect_match(mfrmr:::.mfrm_review_action(sm$readiness$reason_codes, f$interactions, f$local_readiness),
                 "Rater:R1")

    # Strict scope keeps legacy full withholding
    diag_strict <- summary(diagnose_mfrm(f, readiness_scope = "strict"))
    expect_true(all(is.na(diag_strict$fit_screen$Flagged)))

    # Partial scope evaluates R2..R8 and isolates ONLY R1
    diag_part <- summary(diagnose_mfrm(f, readiness_scope = "partial"))
    sc <- diag_part$fit_screen
    expect_true(is.na(sc$Flagged[sc$Level == "R1"]))
    expect_identical(sc$InfitStatus[sc$Level == "R1"], "withheld")
    expect_true(all(sc$InfitStatus[sc$Level != "R1"] != "withheld"))

    # Contrasts involving separated R1 are withheld
    cmp <- mfrm_contrasts(f, list(bad = c(R1 = 1, R2 = -1)), "Rater")$estimates
    expect_identical(cmp$Status[1], "no_finite_contrast_mle")
    expect_true(is.na(cmp$SE[1]))
  }

  # Workflow step_mfrm_diagnose() with readiness_scope = "partial"
  wf <- mfrm_workflow(d, "Person", "Rater", "Score", rating_min = 1, rating_max = 4) |>
    step_mfrm_measure(model = "RSM", method = "MML") |>
    suppressWarnings()
  wf_strict <- step_mfrm_diagnose(wf, readiness_scope = "strict")
  expect_true(all(tidy(wf_strict, "raters")$flag == "Review required"))

  wf_part <- step_mfrm_diagnose(wf, readiness_scope = "partial")
  rt <- tidy(wf_part, "raters")
  expect_true(all(c("component_id", "element_status") %in% names(rt)))
  expect_identical(rt$flag[rt$term == "R1"], "Boundary separated (isolated)")
  expect_identical(rt$location_screen[rt$term == "R1"], "review_required")
  expect_false(any(rt$flag[rt$term != "R1"] == "Review required"))
  expect_false(any(rt$location_screen[rt$term != "R1"] == "review_required"))
})

test_that("C-2 interaction_policy supports strict, observed_cells, and regularized modes", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  missing <- d$Rater == "R01" & d$Criterion == "Content"
  train <- d[!missing, ]

  # strict (default): MML stops early on rank deficiency; JML withholds FairM
  expect_error(
    suppressWarnings(fit_mfrm(train, "Person", fs, "Score", model = "PCM", method = "MML",
                              step_facet = "Criterion", facet_interactions = fs)),
    "rank-deficient"
  )
  f_strict <- suppressWarnings(fit_mfrm(train, "Person", fs, "Score", model = "PCM", method = "JML",
                                        step_facet = "Criterion", facet_interactions = fs))
  expect_false(summary(f_strict)$readiness$ready)
  expect_true(all(is.na(f_strict$person$FairM)))

  # observed_cells: full rank on observed cells, NA only on missing cell, relabelling invariant
  for (method in c("MML", "JML", "CML")) {
    run_obs <- function(id) {
      x <- d
      x$Rater[x$Rater == "R01"] <- id
      tr <- x[!missing, ]
      f <- fit_mfrm(tr, "Person", fs, "Score", model = "PCM", method = method,
                    step_facet = "Criterion", facet_interactions = fs,
                    spec = list(interaction_policy = "observed_cells"))
      expect_true(summary(f)$readiness$ready)
      expect_true(all(is.finite(f$person$FairM)))
      dec <- mfrmr:::.tidymfrm_cut_decisions(f, 2.5)
      expect_equal(dec$PassAvailable, nrow(f$person))
      unobs_row <- f$interactions$LevelA == id & f$interactions$LevelB == "Content"
      expect_equal(sum(unobs_row), 1L)
      expect_identical(f$interactions$ElementStatus[unobs_row], "unobserved")
      expect_true(is.na(f$interactions$Estimate[unobs_row]))
      expect_true(is.na(f$interactions$ModelSE[unobs_row]))
      expect_true(all(is.finite(f$interactions$Estimate[!unobs_row])))
      expect_true(all(is.finite(f$interactions$ModelSE[!unobs_row])))
      expect_warning(pred <- predict(f, x[c("Person", fs)]), "48 prediction row\\(s\\) hit unobserved interaction cells")
      expect_true(all(is.na(pred[missing])))
      expect_true(all(is.finite(pred[!missing])))
      expect_equal(unname(pred[!missing]), unname(predict(f)), tolerance = 1e-7)
      key <- paste(ifelse(f$interactions$LevelA[!unobs_row] == id, "R01", f$interactions$LevelA[!unobs_row]),
                   f$interactions$LevelB[!unobs_row], sep = ":")
      obs_int <- stats::setNames(f$interactions$Estimate[!unobs_row], key)
      obs_int <- obs_int[order(names(obs_int))]
      list(loglik = f$loglik, pred = unname(pred[!missing]), fair = f$person$FairM,
           obs_int = obs_int)
    }
    a <- run_obs("R01")
    b <- run_obs("X01")
    expect_equal(a$loglik, b$loglik, tolerance = 1e-6)
    expect_equal(a$pred, b$pred, tolerance = 1e-6)
    expect_equal(a$fair, b$fair, tolerance = 1e-6)
    expect_equal(a$obs_int, b$obs_int, tolerance = 1e-6)
  }

  # regularized: interaction-only L2 prior for MML & JML, clear error for CML
  expect_error(
    fit_mfrm(train, "Person", fs, "Score", model = "PCM", method = "CML",
             step_facet = "Criterion", facet_interactions = fs,
             spec = list(interaction_policy = "regularized")),
    "observed_cells"
  )
  expect_error(
    fit_mfrm(train, "Person", fs, "Score", model = "PCM", method = "MML",
             step_facet = "Criterion", facet_interactions = fs,
             spec = list(interaction_policy = "strict"),
             control = list(interaction_prior_sd = 1.5)),
    "regularized"
  )
  for (method in c("MML", "JML")) {
    f_reg <- fit_mfrm(train, "Person", fs, "Score", model = "PCM", method = method,
                      step_facet = "Criterion", facet_interactions = fs,
                      spec = list(interaction_policy = "regularized"),
                      control = list(interaction_prior_sd = 1.5))
    expect_true(summary(f_reg)$readiness$ready)
    expect_true(all(is.finite(f_reg$person$FairM)))
    expect_equal(f_reg$control$facet_l2_pen, 0)
    expect_equal(f_reg$control$interaction_l2_pen, 1 / (1.5^2), tolerance = 1e-12)
    unobs_row <- f_reg$interactions$LevelA == "R01" & f_reg$interactions$LevelB == "Content"
    expect_identical(f_reg$interactions$ElementStatus[unobs_row], "regularized_unobserved")
    expect_true(is.finite(f_reg$interactions$Estimate[unobs_row]))
    expect_true(is.finite(f_reg$interactions$ModelSE[unobs_row]))
  }
})

test_that("C-3 supports within-component partial readiness on disconnected panels", {
  set.seed(4803)
  make_panel <- function(p_ids, r_ids, shift = 0) {
    g <- expand.grid(Person = p_ids, Rater = r_ids, stringsAsFactors = FALSE)
    th <- rnorm(length(p_ids), shift, 0.9)
    rv <- seq(-0.4, 0.4, length.out = length(r_ids))
    eta <- th[match(g$Person, p_ids)] - rv[match(g$Rater, r_ids)]
    g$Score <- pmin(4L, pmax(1L, as.integer(round(2.5 + 0.8 * eta + rnorm(nrow(g), 0, 0.6)))))
    g
  }
  d <- rbind(
    make_panel(paste0("A", sprintf("%02d", 1:24)), paste0("R", 1:4), shift = 0.0),
    make_panel(paste0("B", sprintf("%02d", 1:24)), paste0("R", 5:8), shift = 0.2)
  )

  f <- suppressWarnings(fit_mfrm(d, "Person", "Rater", "Score", model = "RSM", method = "MML",
                                 rating_min = 1, rating_max = 4))
  expect_equal(f$connectivity$n_subsets, 2L)
  sm <- summary(f)
  expect_false(sm$readiness$ready)
  expect_identical(sm$readiness$overall_status, "partial")
  expect_equal(nrow(sm$local_readiness$components), 2L)
  expect_true(all(sm$local_readiness$components$ComponentReady))

  c_r1 <- f$facets$ComponentId[f$facets$Level == "R1"]
  c_r5 <- f$facets$ComponentId[f$facets$Level == "R5"]
  expect_false(c_r1 == c_r5)
  expect_true(all(f$facets$ComponentId[f$facets$Level %in% paste0("R", 1:4)] == c_r1))
  expect_true(all(f$facets$ComponentId[f$facets$Level %in% paste0("R", 5:8)] == c_r5))
  expect_true(all(f$facets$ElementStatus == "within_component_ready"))

  # Within-component MML contrast succeeds; cross-component is withheld
  cmp <- mfrm_contrasts(f, list(within1 = c(R1 = 1, R2 = -1), cross = c(R1 = 1, R5 = -1)), "Rater")$estimates
  expect_identical(cmp$Status, c("provided", "cross_subset_link_unverified"))
  expect_true(is.finite(cmp$SE[1]) && cmp$SE[1] > 0)
  expect_true(is.na(cmp$SE[2]))

  # Workflow partial screening applies the <= 5 small-panel rule per component (4 per panel!)
  wf <- suppressWarnings(mfrm_workflow(d, "Person", "Rater", "Score", rating_min = 1, rating_max = 4) |>
    step_mfrm_measure(model = "RSM", method = "MML")) |>
    step_mfrm_diagnose(readiness_scope = "partial")
  rt <- tidy(wf, "raters")
  expect_true(all(rt$location_screen == "not_applicable_small_panel"))
  expect_false(any(rt$flag == "Review required"))
})
