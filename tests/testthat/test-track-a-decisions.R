test_that("Spec 1B: facets_compat preset configures JML 0.3, flags MeasureState, and keeps LR cut uncertainty", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  d$Score[d$Person == "P001"] <- 1L
  d$Score[d$Person == "P002"] <- 4L

  f0 <- fit_mfrm(d, "Person", fs, "Score", method = "JML")
  fc <- fit_mfrm(d, "Person", fs, "Score", method = "JML",
                 control = list(facets_compat = TRUE))
  f03 <- fit_mfrm(d, "Person", fs, "Score", method = "JML", xtreme = 0.3)

  expect_identical(fc$control$xtreme, 0.3)
  expect_false(fc$control$whexact)
  expect_true(fc$control$facets_compat)
  expect_equal(fc$person, f03$person)
  expect_equal(fc$facets, f03$facets)

  expect_identical(f0$person$MeasureState[f0$person$Person == "P001"], "extreme_min")
  expect_identical(f0$person$MeasureState[f0$person$Person == "P002"], "extreme_max")
  expect_identical(fc$person$MeasureState[fc$person$Person == "P001"], "extreme_min_adjusted")
  expect_identical(fc$person$MeasureState[fc$person$Person == "P002"], "extreme_max_adjusted")
  expect_true(all(fc$person$MeasureState[!fc$person$Person %in% c("P001", "P002")] == "interior"))

  # Cut-score uncertainty uses exact profile LR independent of xtreme = 0 vs 0.3
  dec0 <- .tidymfrm_cut_decisions(f0, c(2.0, 2.5, 3.0))
  decc <- .tidymfrm_cut_decisions(fc, c(2.0, 2.5, 3.0))
  expect_equal(decc$ProbabilityBasis, rep("profile_likelihood_ratio", 3L))
  expect_equal(decc$ClearPass_Model, dec0$ClearPass_Model)
  expect_equal(decc$Borderline90_ModelSE, dec0$Borderline90_ModelSE)
  expect_equal(decc$ClearFail_Model, dec0$ClearFail_Model)
  expect_equal(decc$LowEvidenceExtreme, dec0$LowEvidenceExtreme)

  # Extreme totals have no finite JML score. Only the interior cutoff
  # resolves them by monotone dominance, so the panel needs a range.
  cuts <- c(1, 2.5, 4)
  wf0 <- mfrm_workflow(d, "Person", fs, "Score", fit = f0) |>
    step_mfrm_diagnose(cut_scores = cuts)
  graph <- plot(wf0, type = "cut_sensitivity", draw = FALSE)
  tab <- attr(graph, "cut_table", exact = TRUE)
  at_cuts <- tab[match(cuts, tab$CutFairM), ]
  expect_equal(at_cuts$DecisionEligible, c(46L, 48L, 46L))
  expect_equal(at_cuts$PassRatePct, c(100, 100 * 25 / 48, 0))
  expect_equal(at_cuts$DecisionEligible, summary(wf0)$decisions$DecisionEligible)
  expect_match(levels(graph$data$Panel)[1], "46 to 48 of 48")
  notes <- attr(graph, "mfrm_notes", exact = TRUE)
  expect_true(any(grepl("Eligibility varies by cutoff", notes)))
  expect_false(any(grepl("Keep these decisions pending", notes)))
  expect_match(render_mfrm_report(wf0), "Decision-eligible persons: 46 to 48 of 48")

  # Incompatible usages error clearly
  expect_error(
    fit_mfrm(d, "Person", fs, "Score", method = "MML", control = list(facets_compat = TRUE)),
    "only supported with `method = 'JML'`"
  )
  expect_error(
    fit_mfrm(d, "Person", fs, "Score", method = "JML_jeffreys", control = list(facets_compat = TRUE)),
    "only supported with `method = 'JML'`"
  )
  expect_error(
    fit_mfrm(d, "Person", fs, "Score", method = "JML", model = "GPCM",
             slope_facet = "Rater", control = list(facets_compat = TRUE)),
    "scale origin|xtreme"
  )
  expect_error(
    fit_mfrm(d, "Person", fs, "Score", method = "JML", control = list(facets_compat = NA)),
    "single logical"
  )

  # Explicit override of xtreme/whexact works alongside facets_compat = TRUE
  fc_ovr <- fit_mfrm(d, "Person", fs, "Score", method = "JML",
                     control = list(facets_compat = TRUE, whexact = TRUE))
  expect_true(fc_ovr$control$whexact)
  expect_identical(fc_ovr$control$xtreme, 0.3)

  # Workflow forwarding works
  wf <- mfrm_analysis(d, "Person", fs, "Score", method = "JML",
                      control = list(facets_compat = TRUE), cut_scores = 2.5)
  expect_identical(wf$fit$control$xtreme, 0.3)
  expect_true(wf$fit$control$facets_compat)
})

test_that("Issue 1: MML EAP shrinkage audit flags extreme reversals and WLE stays cohort-independent", {
  # Build a low-mean cohort (all categories 1..4 observed on every rater, ready MML fit)
  # where P_EXT gets all-max (4) on 2 ratings and EAP shrinks below an interior cutoff.
  set.seed(2026)
  raters <- c("R1", "R2", "R3", "R4")
  low_p <- sprintf("L%02d", 1:40)
  d_low <- expand.grid(Person = low_p, Rater = raters, stringsAsFactors = FALSE)
  d_low$Score <- sample(c(1L, 2L, 3L, 4L), nrow(d_low), replace = TRUE,
                        prob = c(0.65, 0.25, 0.06, 0.04))
  for (r_nm in raters) {
    idx_r <- which(d_low$Rater == r_nm)
    d_low$Score[idx_r[1:4]] <- 1:4
  }
  d_ext <- data.frame(Person = "P_EXT", Rater = c("R1", "R2"), Score = c(4L, 4L), stringsAsFactors = FALSE)
  d_all <- rbind(d_low, d_ext)

  f_eap <- fit_mfrm(d_all, "Person", "Rater", "Score", method = "MML",
                    rating_min = 1L, rating_max = 4L, person_score = "EAP")
  f_wle <- fit_mfrm(d_all, "Person", "Rater", "Score", method = "MML",
                    rating_min = 1L, rating_max = 4L, person_score = "WLE")
  expect_true(summary(f_eap)$readiness$ready)

  # Choose an interior cutoff strictly between cohort-pulled EAP and cohort-independent WLE.
  p_idx <- match("P_EXT", f_eap$person$Person)
  expect_lt(f_eap$person$FairM[p_idx], f_wle$person$FairM[p_idx])
  ct_rev <- round(0.5 * (f_eap$person$FairM[p_idx] + f_wle$person$FairM[p_idx]), 2)
  expect_lt(f_eap$person$FairM[p_idx], ct_rev)
  expect_gt(f_wle$person$FairM[p_idx], ct_rev)

  dec <- .tidymfrm_cut_decisions(f_eap, ct_rev)
  expect_identical(dec$ProbabilityBasis, "conditional_posterior")
  expect_gte(dec$ExtremeShrinkageReversal, 1L)
  expect_gte(dec$EAP_WLE_Discordant, 1L)
  expect_match(dec$InferenceReason, "extreme_shrinkage_reversal")

  note <- paste(.tidymfrm_cut_note(dec, f_eap), collapse = " ")
  expect_match(note, "person_score = 'WLE'")

  dec_wle <- .tidymfrm_cut_decisions(f_wle, ct_rev)
  expect_identical(dec_wle$ProbabilityBasis, "profile_likelihood_ratio")
  expect_identical(dec_wle$ExtremeShrinkageReversal, 0L)
})

test_that("Issue 2: C++ exact MML posterior exceedance matches stats::integrate()", {
  d <- load_mfrmr_data("example_core")
  d$Score[d$Person == "P001"] <- 1L
  d$Score[d$Person == "P002"] <- 4L
  fs <- c("Rater", "Criterion")
  for (mdl in c("RSM", "GPCM")) {
    f <- fit_mfrm(d, "Person", fs, "Score", model = mdl, method = "MML",
                  slope_facet = if (mdl == "GPCM") "Rater" else NULL)
    enc <- f$encoding
    base_eta <- .mfrm_obs_base_eta(f)
    pop_mu <- .mfrm_person_pop_mu(f)
    pop_sig <- f$population$sigma
    bounds <- .mfrm_person_fair_bounds(f, rep(FALSE, enc$n_person))
    cut_th <- bounds$inverse(2.8)
    res <- mfrm_cpp_cut_probabilities(
      n_person = as.integer(enc$n_person),
      n_cat = as.integer(enc$n_cat),
      person0 = as.integer(enc$person0),
      score0 = as.integer(enc$score0),
      weight = as.double(enc$weight),
      base_eta_obs = as.double(base_eta),
      step_cum_mat = as.matrix(f$step_cumulative),
      step_group0 = as.integer(enc$step_group0),
      step_cat_min = as.integer(enc$step_cat_min),
      step_cat_max = as.integer(enc$step_cat_max),
      alpha_obs = if (length(f$alpha_obs) == enc$n_obs) as.double(f$alpha_obs) else double(0),
      slope_formula = as.integer(enc$slope_formula %||% 0L),
      mode = "mml_posterior",
      person_theta = as.double(f$person$Estimate),
      person_extreme_flag = as.integer(f$person$ExtremeFlag),
      person_cut_theta = as.double(cut_th),
      pop_mu = as.double(pop_mu),
      pop_sigma = as.double(pop_sig)
    )
    # Verify extreme min (P001), extreme max (P002), and two interior persons (P003, P010)
    for (pid in c("P001", "P002", "P003", "P010")) {
      p <- match(pid, enc$person_levels)
      rows <- which(enc$person0 == (p - 1L))
      # The rubric and response indices are constant across integration nodes.
      slope_first <- enc$slope_formula == 1L
      terms <- lapply(rows, function(i) {
        sg <- enc$step_group0[i] + 1L
        k <- seq.int(enc$step_cat_min[sg], enc$step_cat_max[sg])
        al <- if (length(f$alpha_obs) == enc$n_obs) f$alpha_obs[i] else 1
        sc <- f$step_cumulative[sg, k + 1L]
        list(alpha = al, eta = base_eta[i], scores = k - min(k), weight = enc$weight[i],
             observed = enc$score0[i] - min(k) + 1L, steps = if (slope_first) sc else al * sc)
      })
      log_post <- function(th) {
        ll <- 0
        for (x in terms) {
          lin <- if (slope_first) x$alpha * th + x$eta else x$alpha * (th + x$eta)
          lp <- x$scores * lin - x$steps
          top <- max(lp)
          lse <- top + log(sum(exp(lp - top)))
          ll <- ll + x$weight * (lp[x$observed] - lse)
        }
        ll - 0.5 * ((th - pop_mu[p]) / pop_sig)^2
      }
      g0 <- log_post(f$person$Estimate[p])
      fn <- Vectorize(function(th) exp(log_post(th) - g0))
      i_lo <- stats::integrate(fn, -Inf, cut_th[p], rel.tol = 1e-10)$value
      i_hi <- stats::integrate(fn, cut_th[p], Inf, rel.tol = 1e-10)$value
      expect_equal(res$prob[p], i_hi / (i_lo + i_hi), tolerance = 1e-6)
    }

    # Strict monotonicity in cut score
    cuts_grid <- c(1.5, 2.2, 2.8, 3.5)
    probs_p3 <- vapply(cuts_grid, function(ct) {
      th_c <- bounds$inverse(ct)
      mfrm_cpp_cut_probabilities(
        as.integer(enc$n_person), as.integer(enc$n_cat),
        as.integer(enc$person0), as.integer(enc$score0), as.double(enc$weight),
        as.double(base_eta), as.matrix(f$step_cumulative),
        as.integer(enc$step_group0), as.integer(enc$step_cat_min), as.integer(enc$step_cat_max),
        if (length(f$alpha_obs) == enc$n_obs) as.double(f$alpha_obs) else double(0),
        as.integer(enc$slope_formula %||% 0L), "mml_posterior",
        as.double(f$person$Estimate), as.integer(f$person$ExtremeFlag),
        as.double(th_c), as.double(pop_mu), as.double(pop_sig)
      )$prob[match("P003", enc$person_levels)]
    }, numeric(1))
    expect_true(all(diff(probs_p3) <= 0))
  }
})

test_that("Issue 2: C++ signed profile LR matches base-R deviance for extremes and interior persons", {
  d <- load_mfrmr_data("example_core")
  d$Score[d$Person == "P001"] <- 1L
  d$Score[d$Person == "P002"] <- 4L
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "JML")
  enc <- f$encoding
  base_eta <- .mfrm_obs_base_eta(f)
  bounds <- .mfrm_person_fair_bounds(f, rep(FALSE, enc$n_person))
  cut_th <- bounds$inverse(2.5)
  res <- mfrm_cpp_cut_probabilities(
    as.integer(enc$n_person), as.integer(enc$n_cat),
    as.integer(enc$person0), as.integer(enc$score0), as.double(enc$weight),
    as.double(base_eta), as.matrix(f$step_cumulative),
    as.integer(enc$step_group0), as.integer(enc$step_cat_min), as.integer(enc$step_cat_max),
    double(0), 0L, "profile_lr",
    as.double(f$person$Estimate), as.integer(f$person$ExtremeFlag),
    as.double(cut_th), rep(0, enc$n_person), NA_real_
  )
  ll_fn <- function(p, th) {
    rows <- which(enc$person0 == (p - 1L))
    sum(vapply(rows, function(i) {
      sg <- enc$step_group0[i] + 1L
      k <- seq.int(enc$step_cat_min[sg], enc$step_cat_max[sg])
      lp <- (k - min(k)) * (th + base_eta[i]) - f$step_cumulative[sg, k + 1L]
      lse <- max(lp) + log(sum(exp(lp - max(lp))))
      enc$weight[i] * (lp[enc$score0[i] - min(k) + 1L] - lse)
    }, numeric(1)))
  }
  for (pid in c("P001", "P002", "P003", "P010")) {
    p <- match(pid, enc$person_levels)
    ll_c <- ll_fn(p, cut_th[p])
    ext <- f$person$ExtremeFlag[p]
    if (ext != 0L) {
      p_tail <- exp(ll_c)
      p_ref <- if (ext > 0L) max(0.5, 1 - p_tail) else min(0.5, p_tail)
      r_ref <- max(-8.2, min(8.2, stats::qnorm(p_ref)))
      expect_equal(res$prob[p], p_ref, tolerance = 1e-6)
      expect_equal(res$z[p], r_ref, tolerance = 1e-6)
    } else {
      th_hat <- stats::optimize(function(th) ll_fn(p, th), c(-10, 10), maximum = TRUE, tol = 1e-12)$maximum
      ll_hat <- ll_fn(p, th_hat)
      r_ref <- (if (th_hat >= cut_th[p]) 1 else -1) * sqrt(max(0, 2 * (ll_hat - ll_c)))
      expect_equal(res$z[p], r_ref, tolerance = 1e-6)
      expect_equal(res$prob[p], stats::pnorm(r_ref), tolerance = 1e-6)
    }
  }
})

test_that("Issues 3 & 4: 3-layer denominators, low-evidence extremes, and min_obs_for_decision", {
  d <- load_mfrmr_data("example_core")
  d <- d[, c("Person", "Rater", "Criterion", "Group", "Score")]
  # Add a 1-rating all-max person (low evidence extreme) and a 2-rating all-max person
  d_extra <- rbind(
    d,
    data.frame(Person = "P_ONE", Rater = "R01", Criterion = "Content",
               Group = d$Group[1L], Score = 4L, stringsAsFactors = FALSE),
    data.frame(Person = "P_TWO", Rater = c("R01", "R02"), Criterion = c("Content", "Content"),
               Group = d$Group[1L], Score = c(4L, 4L), stringsAsFactors = FALSE)
  )
  # Ensure P002 has full panel all-max (16 ratings)
  d_extra$Score[d_extra$Person == "P002"] <- 4L

  f_jml <- fit_mfrm(d_extra, "Person", c("Rater", "Criterion"), "Score", method = "JML")
  # Default min_obs_for_decision = 2L holds 1-rating extreme P_ONE pending
  dec_def <- .tidymfrm_cut_decisions(f_jml, 3.2)
  expect_equal(dec_def$TotalPersons, nrow(f_jml$person))
  expect_equal(dec_def$InsufficientExposureCount, 1L)
  expect_equal(dec_def$PendingCount, 1L)
  expect_equal(dec_def$DecisionEligible, nrow(f_jml$person) - 1L)
  expect_equal(dec_def$ExtremeResolved, 2L)
  expect_equal(dec_def$ExtremeExcluded, 1L)
  expect_match(dec_def$InferenceReason, "insufficient_exposure")

  # Explicit min_obs_for_decision = 1L includes P_ONE, evaluated with discrete boundary tail
  dec <- .tidymfrm_cut_decisions(f_jml, 3.2, min_obs_for_decision = 1L)
  expect_equal(dec$TotalPersons, nrow(f_jml$person))
  expect_equal(dec$DecisionEligible, nrow(f_jml$person))
  expect_equal(dec$PassAvailable, dec$DecisionEligible)
  expect_equal(dec$FiniteMeasureCount, nrow(f_jml$person) - 3L)
  expect_equal(dec$ExtremeResolved, 3L)
  expect_equal(dec$ExtremeExcluded, 0L)
  expect_equal(dec$PendingCount, 0L)
  expect_gte(dec$LowEvidenceExtreme, 1L)
  expect_equal(dec$ClearPass_Model + dec$Borderline90_ModelSE + dec$ClearFail_Model, dec$Available_ModelSE)

  # min_obs_for_decision = 3 holds P_ONE and P_TWO pending (even though all-max)
  wf <- step_mfrm_diagnose(
    mfrm_workflow(d_extra, "Person", c("Rater", "Criterion"), "Score", fit = f_jml),
    cut_scores = 3.2,
    min_obs_for_decision = 3L
  )
  dec3 <- wf$diagnostics$decisions
  expect_equal(dec3$InsufficientExposureCount, 2L)
  expect_equal(dec3$PendingCount, 2L)
  expect_equal(dec3$DecisionEligible, nrow(f_jml$person) - 2L)
  expect_equal(dec3$ExtremeExcluded, 2L)
  expect_equal(dec3$ExtremeResolved, 1L)
  expect_match(dec3$InferenceReason, "insufficient_exposure")

  # mfrm_analysis forwards min_obs_for_decision cleanly
  ana <- mfrm_analysis(d_extra, "Person", c("Rater", "Criterion"), "Score",
                       method = "JML", cut_scores = 3.2, min_obs_for_decision = 3L)
  expect_equal(ana$diagnostics$decisions$InsufficientExposureCount, 2L)
})

test_that("Cut sensitivity keeps the diagnosed decision denominator unless overridden", {
  saved <- readRDS(system.file("examples", "operational-mml.rds", package = "mfrmr"))
  ratings <- load_mfrmr_data(saved$dataset)
  cuts <- c(2.5, 3)
  base <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score", fit = saved$fit)
  wf <- step_mfrm_diagnose(base, cut_scores = cuts, min_obs_for_decision = 6L)
  expected <- as.data.frame(summary(wf)$decisions)
  expect_equal(expected$DecisionEligible, rep(sum(table(ratings$Person) >= 6L), 2))
  expect_equal(expected$PendingCount, c(6L, 6L))
  p <- plot(wf, type = "cut_sensitivity", cut_grid = cuts, draw = FALSE)
  expect_equal(attr(p, "cut_table", exact = TRUE), expected)
  expect_equal(p$data$Value[seq_along(cuts)], 100 * expected$PassCount / 42)
  expect_true(any(grepl("Decision-eligible persons: 42 of 48", attr(p, "mfrm_notes", exact = TRUE))))
  if (mfrmr_full_regression()) {
    md <- render_mfrm_report(wf, include_plots = TRUE, include_rater_cards = FALSE)
    expect_match(md, "positive-weight ratings per person for a decision: 6.*Decision-eligible persons: 42 of 48")
  }
  direct <- plot(wf$fit, type = "cut_sensitivity", cut_grid = cuts, min_obs_for_decision = 6L)
  expect_equal(attr(direct, "cut_table", exact = TRUE), expected)
  override <- plot(wf, type = "cut_sensitivity", cut_grid = cuts,
                   min_obs_for_decision = 2L, draw = FALSE)
  default <- plot(wf$fit, type = "cut_sensitivity", cut_grid = cuts)
  expect_equal(attr(override, "cut_table", exact = TRUE), attr(default, "cut_table", exact = TRUE))
  expect_equal(attr(override, "cut_table", exact = TRUE)$DecisionEligible, c(48L, 48L))
  expect_equal(as.data.frame(summary(wf)$decisions), expected)
  expect_error(plot(wf, type = "cut_sensitivity", min_obs_for_decision = 1.5, draw = FALSE),
               "min_obs_for_decision")
  held <- step_mfrm_diagnose(base, cut_scores = cuts, min_obs_for_decision = 7L)
  expect_true(all(is.na(summary(held)$decisions$PassRatePct)))
  expect_error(plot(held, type = "cut_sensitivity", draw = FALSE), "Pass rates unavailable")
})
