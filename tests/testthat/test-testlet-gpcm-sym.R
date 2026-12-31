# Independent pure-R Gauss-Hermite likelihood for 1- and 2-stage GPCM testlets.
.pure_r_gh <- function(n = 15L) {
  off <- sqrt(seq_len(n - 1L))
  J <- matrix(0, n, n)
  J[cbind(seq_len(n - 1L), seq_len(n - 1L) + 1L)] <- off
  J[cbind(seq_len(n - 1L) + 1L, seq_len(n - 1L))] <- off
  x <- eigen(J, symmetric = TRUE, only.values = TRUE)$values
  x <- (rev(x) - x) / 2
  p <- 1; c0 <- x
  for (k in seq_len(n - 2L)) {
    nxt <- (x * c0 - off[k] * p) / off[k + 1L]
    p <- c0; c0 <- nxt
  }
  w <- 1 / (n * c0^2)
  list(nodes = x, weights = w / sum(w))
}

.pure_r_testlet_ll <- function(prep, lay, par, q0, q1, q2) {
  beta <- if (lay$nb > 0L) par[lay$idx_beta] else numeric(0)
  shift_d <- prep$design_offset + if (lay$nb > 0L) as.double(prep$design_X %*% beta) else 0.0
  alpha_d <- if (lay$ng > 0L) exp(as.double(prep$design_slope_X %*% par[lay$idx_gamma])) else rep(1.0, nrow(prep$design_X))
  if (lay$ns_free_per_g > 0L) {
    psi_mat <- matrix(par[lay$idx_psi], nrow = lay$ns_free_per_g, ncol = prep$n_step_groups)
    step_mat <- t(prep$step_basis %*% psi_mat)
  } else {
    step_mat <- matrix(0.0, nrow = prep$n_step_groups, ncol = prep$K)
  }
  cum_mat <- cbind(0.0, t(apply(step_mat, 1L, cumsum)))
  if (prep$K == 1L) cum_mat <- cbind(0.0, step_mat[, 1L])
  mu <- par[lay$idx_mu]
  v1 <- max(0.0, par[lay$idx_v1])
  v2 <- if (prep$has_t2) max(0.0, par[lay$idx_v2]) else 0.0
  vth <- max(0.0, par[lay$idx_vth])
  ability_only <- identical(prep$slope_type, "ability_only")

  th_nodes <- if (vth > 0) mu + sqrt(vth) * q0$nodes else mu
  th_w <- if (vth > 0) q0$weights else 1.0
  u1_nodes <- if (v1 > 0) sqrt(v1) * q1$nodes else 0.0
  u1_w <- if (v1 > 0) q1$weights else 1.0
  u2_nodes <- if (prep$has_t2 && v2 > 0) sqrt(v2) * q2$nodes else 0.0
  u2_w <- if (prep$has_t2 && v2 > 0) q2$weights else 1.0

  logp_cell <- function(lat, d1, y0) {
    sh <- shift_d[d1]
    ad <- alpha_d[d1]
    cs <- cum_mat[prep$design_step_group[d1] + 1L, ]
    kk <- 0:prep$K
    lw <- if (ability_only) (ad * lat - sh) * kk - cs else ad * ((lat - sh) * kk - cs)
    mx <- max(lw)
    (lw[y0 + 1L] - mx) - log(sum(exp(lw - mx)))
  }

  csr <- prep$csr
  p_ll <- numeric(length(prep$persons))
  for (p in seq_along(p_ll)) {
    lp_q <- numeric(length(th_nodes))
    for (qi in seq_along(th_nodes)) {
      ll_p <- 0.0
      for (t in seq.int(prep$person_t1_ptr[p] + 1L, prep$person_t1_ptr[p + 1L])) {
        lt1 <- numeric(length(u1_nodes))
        for (m in seq_along(u1_nodes)) {
          s_b <- 0.0
          for (b in seq.int(prep$t1_t2_ptr[t] + 1L, prep$t1_t2_ptr[t + 1L])) {
            lt2 <- numeric(length(u2_nodes))
            for (r in seq_along(u2_nodes)) {
              lat <- th_nodes[qi] + u1_nodes[m] + u2_nodes[r]
              eb <- 0.0
              for (e in seq.int(csr$t2_entry_ptr[b] + 1L, csr$t2_entry_ptr[b + 1L])) {
                eb <- eb + csr$entry_weight[e] * logp_cell(lat, csr$entry_design[e] + 1L, csr$entry_cat[e])
              }
              lt2[r] <- eb
            }
            mx2 <- max(lt2)
            s_b <- s_b + mx2 + log(sum(u2_w * exp(lt2 - mx2)))
          }
          lt1[m] <- s_b
        }
        mx1 <- max(lt1)
        ll_p <- ll_p + mx1 + log(sum(u1_w * exp(lt1 - mx1)))
      }
      lp_q[qi] <- ll_p
    }
    mx0 <- max(lp_q)
    p_ll[p] <- mx0 + log(sum(th_w * exp(lp_q - mx0)))
  }
  list(loglik = sum(p_ll), person_loglik = p_ll)
}

test_that("four-category testlet scores retain each rating across complete groups and tails", {
  grid <- expand.grid(Criterion = 1:9, Rater = 1:2, Person = 1:3)
  grid$Score <- with(grid, (Criterion + Rater + (Person == 3)) %% 4L)
  grid <- subset(grid, Rater == 1 | Criterion <= 5 - (Person == 3) * 3)
  prep <- .testlet_prepare_data(grid, testlet = "Rater", facets = c("Rater", "Criterion"))
  lay <- .testlet_param_layout(prep)
  rules <- lapply(list(q0 = 5L, q1 = 11L, q2 = 3L), .pure_r_gh)
  par <- sin(seq_len(lay$n_par)) / 5
  par[c(lay$idx_v1, lay$idx_vth)] <- c(.35, .9)
  cpp <- .testlet_eval_objective(prep, lay, par, rules)
  ll <- function(x) .pure_r_testlet_ll(prep, lay, x, rules$q0, rules$q1, rules$q2)$person_loglik
  expect_equal(cpp$person_loglik, ll(par), tolerance = 1e-10)
  direction <- cos(seq_along(par))
  h <- 1e-5
  fd <- (ll(par + h * direction) - ll(par - h * direction)) / (2 * h)
  expect_lt(max(abs(drop(cpp$person_scores_free %*% direction) - fd)), 1e-7)
})

test_that("C++ GPCM testlet kernel matches independent pure-R likelihood, gradients, and boundary derivatives", {
  set.seed(20260931)
  P <- 12L
  grid <- expand.grid(
    Person = sprintf("P%02d", seq_len(P)),
    Task = c("T1", "T2"),
    Rater = c("R1", "R2"),
    Criterion = c("C1", "C2", "C3"),
    KEEP.OUT.ATTRS = FALSE,
    stringsAsFactors = FALSE
  )
  grid$Score <- sample(1:4, nrow(grid), replace = TRUE)
  ga <- data.frame(
    Facet = "Criterion",
    Level = c("C1", "C2"),
    Group = "G1",
    GroupValue = 0.1,
    stringsAsFactors = FALSE
  )
  q0 <- .pure_r_gh(7L)
  q1 <- .pure_r_gh(7L)
  q2 <- .pure_r_gh(7L)
  rules <- list(q0 = q0, q1 = q1, q2 = q2)

  for (stype in c("full_predictor", "ability_only")) {
    for (stage2 in c(FALSE, TRUE)) {
      prep <- mfrmr:::.testlet_prepare_data(
        grid, person = "Person",
        testlet = if (stage2) c("Task", "Rater") else "Rater",
        facets = c("Rater", "Criterion"), score = "Score",
        model = "GPCM", step_facet = "Criterion",
        slope_facet = "Criterion", slope_type = stype,
        group_anchors = ga,
        facet_interactions = list(c("Rater", "Criterion")),
        repeated_ratings = "independent"
      )
      lay <- mfrmr:::.testlet_param_layout(prep)
      par_int <- rnorm(lay$n_par, sd = 0.15)
      par_int[lay$idx_gamma] <- c(0.25, -0.18)
      par_int[lay$idx_v1] <- 0.40
      if (stage2) par_int[lay$idx_v2] <- 0.25
      par_int[lay$idx_vth] <- 0.70

      ev_cpp <- mfrmr:::.testlet_eval_objective(prep, lay, par_int, rules, gradient = TRUE, scores = TRUE)
      ev_r <- .pure_r_testlet_ll(prep, lay, par_int, q0, q1, q2)
      expect_equal(ev_cpp$loglik, ev_r$loglik, tolerance = 1e-10)
      expect_equal(as.double(ev_cpp$person_loglik), ev_r$person_loglik, tolerance = 1e-10)

      h <- 1e-6
      fd_grad <- numeric(lay$n_par)
      fd_ps <- matrix(0.0, nrow = P, ncol = lay$n_par)
      for (j in seq_len(lay$n_par)) {
        dp <- numeric(lay$n_par); dp[j] <- h
        ep <- .pure_r_testlet_ll(prep, lay, par_int + dp, q0, q1, q2)
        em <- .pure_r_testlet_ll(prep, lay, par_int - dp, q0, q1, q2)
        fd_grad[j] <- (ep$loglik - em$loglik) / (2 * h)
        fd_ps[, j] <- (ep$person_loglik - em$person_loglik) / (2 * h)
      }
      expect_lt(max(abs(ev_cpp$gradient_free - fd_grad)), 1e-6)
      expect_lt(max(abs(ev_cpp$person_scores_free - fd_ps)), 1e-6)

      # Boundary right-derivatives at v1 = 0, v2 = 0, vth = 0
      par_bnd <- par_int
      par_bnd[c(lay$idx_v1, lay$idx_v2, lay$idx_vth)] <- 0.0
      ev_b <- mfrmr:::.testlet_eval_objective(prep, lay, par_bnd, rules, gradient = TRUE, scores = FALSE)
      ev_b0 <- .pure_r_testlet_ll(prep, lay, par_bnd, q0, q1, q2)$loglik
      for (vi in c(lay$idx_v1, lay$idx_v2, lay$idx_vth)) {
        h_rd <- 1e-6
        dp1 <- numeric(lay$n_par); dp1[vi] <- h_rd
        dp2 <- numeric(lay$n_par); dp2[vi] <- 2 * h_rd
        ep1 <- .pure_r_testlet_ll(prep, lay, par_bnd + dp1, q0, q1, q2)$loglik
        ep2 <- .pure_r_testlet_ll(prep, lay, par_bnd + dp2, q0, q1, q2)$loglik
        # Second-order forward difference cancels O(h_rd) curvature term cleanly
        rd_fd <- (-3 * ev_b0 + 4 * ep1 - ep2) / (2 * h_rd)
        expect_lt(abs(ev_b$gradient_free[vi] - rd_fd), 1e-4)
      }
    }
  }
})

test_that("zero-variance testlet matches fit_mfrm MML for GPCM, group_anchors, and facet_interactions", {
  d <- load_mfrmr_data("example_core")

  # 1. GPCM full_predictor (with step_facet) + GMFRM alias + compare_mfrm
  f_gpcm <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                     model = "GPCM", step_facet = "Criterion",
                     slope_facet = "Criterion", slope_type = "full_predictor", method = "MML")
  q_g <- tail(f_gpcm$quadrature_check$orders, 1L)
  t_gpcm <- fit_mfrm_testlet(
    d, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", model = "GMFRM", step_facet = "Criterion",
    slope_facet = "Criterion", slope_type = "full_predictor",
    fixed_testlet_variance = 0, quad_points = q_g, verify_quadrature = TRUE
  )
  expect_identical(t_gpcm$model, "GPCM")
  expect_true(t_gpcm$readiness$ready)
  expect_equal(as.numeric(logLik(t_gpcm)), as.numeric(logLik(f_gpcm)), tolerance = 1e-6)
  expect_equal(t_gpcm$facets$Estimate, f_gpcm$facets$Estimate, tolerance = 1e-4)
  expect_equal(t_gpcm$slopes$Estimate, f_gpcm$slopes$Estimate, tolerance = 1e-4)
  expect_equal(t_gpcm$steps$Estimate, f_gpcm$steps$Estimate, tolerance = 1e-4)
  cmp <- compare_mfrm(f_gpcm, t_gpcm)
  expect_lt(cmp$score_summary$MaxAbsChange, 1e-4)

  # 2. GPCM ability_only with step_facet
  f_ao <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                   model = "GPCM", step_facet = "Criterion",
                   slope_facet = "Criterion", slope_type = "ability_only", method = "MML")
  q_ao <- tail(f_ao$quadrature_check$orders, 1L)
  t_ao <- fit_mfrm_testlet(
    d, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", model = "GPCM", step_facet = "Criterion",
    slope_facet = "Criterion", slope_type = "ability_only",
    fixed_testlet_variance = 0, quad_points = q_ao, verify_quadrature = TRUE
  )
  expect_true(t_ao$readiness$ready)
  expect_equal(as.numeric(logLik(t_ao)), as.numeric(logLik(f_ao)), tolerance = 1e-6)
  expect_equal(t_ao$slopes$Estimate, f_ao$slopes$Estimate, tolerance = 1e-4)
  c_ao <- mfrm_contrasts(t_ao, list(r12 = c(R01 = 1, R02 = -1)), facet = "Rater")
  expect_identical(c_ao$estimates$Unit, "response logit")

  # 3. 2 slope facets (with step_facet = "Criterion")
  f_2sl <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                    model = "GPCM", step_facet = "Criterion",
                    slope_facet = c("Rater", "Criterion"),
                    population_formula = ~ 1, method = "MML")
  q_2sl <- tail(f_2sl$quadrature_check$orders, 1L)
  t_2sl <- fit_mfrm_testlet(
    d, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", model = "GPCM", step_facet = "Criterion",
    slope_facet = c("Rater", "Criterion"),
    fixed_testlet_variance = 0, quad_points = q_2sl, verify_quadrature = TRUE
  )
  expect_true(t_2sl$readiness$ready)
  expect_equal(as.numeric(logLik(t_2sl)), as.numeric(logLik(f_2sl)), tolerance = 1e-5)
  expect_equal(t_2sl$slopes$Estimate, f_2sl$slopes$Estimate, tolerance = 1e-3)

  # 4. group_anchors parity + fixed_by_design group-mean contrast + validation errors
  ga <- data.frame(
    Facet = "Rater",
    Level = c("R01", "R02"),
    Group = "PairA",
    GroupValue = 0.25,
    stringsAsFactors = FALSE
  )
  f_ga <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                   model = "RSM", method = "MML", group_anchors = ga)
  q_ga <- tail(f_ga$quadrature_check$orders, 1L)
  t_ga <- fit_mfrm_testlet(
    d, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", model = "RSM", group_anchors = ga,
    fixed_testlet_variance = 0, quad_points = q_ga, verify_quadrature = TRUE
  )
  expect_true(t_ga$readiness$ready)
  expect_equal(as.numeric(logLik(t_ga)), as.numeric(logLik(f_ga)), tolerance = 1e-6)
  r_est <- subset(t_ga$facets, Facet == "Rater")
  expect_equal(mean(r_est$Estimate[r_est$Level %in% c("R01", "R02")]), 0.25, tolerance = 1e-12)
  expect_false(any(r_est$Anchored[r_est$Level %in% c("R01", "R02")]))
  c_ga <- mfrm_contrasts(
    t_ga,
    list(group_mean_vs_anchor = c(R01 = 0.5, R02 = 0.5, R03 = -0.5, R04 = -0.5),
         within_group = c(R01 = 1, R02 = -1)),
    facet = "Rater"
  )
  expect_identical(c_ga$estimates$Status[2L], "provided")
  expect_equal(c_ga$design$GroupAnchorRows, 2L)
  # Exact fixed group-mean contrast across two anchored groups
  ga2 <- data.frame(
    Facet = "Rater",
    Level = c("R01", "R02", "R03", "R04"),
    Group = c("G1", "G1", "G2", "G2"),
    GroupValue = c(0.2, 0.2, -0.2, -0.2),
    stringsAsFactors = FALSE
  )
  t_ga2 <- fit_mfrm_testlet(
    d, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", model = "RSM", group_anchors = ga2,
    fixed_testlet_variance = 0, quad_points = 21L, verify_quadrature = TRUE
  )
  c_ga2 <- mfrm_contrasts(
    t_ga2,
    list(between_groups = c(R01 = 0.5, R02 = 0.5, R03 = -0.5, R04 = -0.5),
         within_g1 = c(R01 = 1, R02 = -1)),
    facet = "Rater"
  )
  expect_identical(c_ga2$estimates$Status, c("fixed_by_design", "provided"))
  expect_equal(c_ga2$estimates$Estimate[1L], 0.4, tolerance = 1e-12)
  expect_true(is.na(c_ga2$estimates$SE[1L]) && is.finite(c_ga2$estimates$SE[2L]))
  expect_error(compare_mfrm(f_ga, t_gpcm), "same unpenalized")
  expect_error(compare_mfrm(fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "MML"), t_ga),
               "group anchors")

  # Conflicting individual + group anchor error
  anc_bad <- data.frame(Facet = "Rater", Level = c("R01", "R02"), Anchor = c(0.0, 0.0), stringsAsFactors = FALSE)
  expect_error(
    fit_mfrm_testlet(d, "Person", "Rater", c("Rater", "Criterion"), "Score",
                     anchors = anc_bad, group_anchors = ga),
    "Conflicting"
  )
  # Unmatched group anchor error vs warn
  ga_unm <- rbind(ga, data.frame(Facet = "Rater", Level = "R99", Group = "G9", GroupValue = 0.0))
  expect_error(
    fit_mfrm_testlet(d, "Person", "Rater", c("Rater", "Criterion"), "Score",
                     group_anchors = ga_unm, on_unmatched_anchor = "error"),
    "Unmatched group anchor"
  )
  expect_warning(
    t_unm <- fit_mfrm_testlet(d, "Person", "Rater", c("Rater", "Criterion"), "Score",
                              group_anchors = ga_unm, on_unmatched_anchor = "warn",
                              fixed_testlet_variance = 0, verify_quadrature = FALSE),
    "Unmatched group anchor"
  )
  expect_true("unmatched_anchor" %in% t_unm$readiness$reason_codes)

  # 5. facet_interactions strict & observed_cells parity + LRT
  f_int <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                    model = "RSM", method = "MML",
                    facet_interactions = list(c("Rater", "Criterion")))
  q_i <- tail(f_int$quadrature_check$orders, 1L)
  t_int <- fit_mfrm_testlet(
    d, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", model = "RSM", fixed_testlet_variance = 0,
    facet_interactions = list(c("Rater", "Criterion")),
    quad_points = q_i, verify_quadrature = TRUE
  )
  expect_true(t_int$readiness$ready)
  expect_equal(as.numeric(logLik(t_int)), as.numeric(logLik(f_int)), tolerance = 1e-6)
  expect_equal(t_int$interactions$Estimate, f_int$interactions$Estimate, tolerance = 1e-4)
  expect_error(compare_mfrm(f_int, t_int), "interactions")

  # Empty interaction cell: error under strict, orthogonal residual basis under observed_cells
  d_miss <- d[!(d$Rater == "R01" & d$Criterion == unique(d$Criterion)[1L]), ]
  expect_error(
    fit_mfrm_testlet(d_miss, "Person", "Rater", c("Rater", "Criterion"), "Score",
                     facet_interactions = c("Rater", "Criterion"), interaction_policy = "strict"),
    "Unobserved interaction cell"
  )
  t_obs <- fit_mfrm_testlet(
    d_miss, "Person", "Rater", c("Rater", "Criterion"), "Score",
    facet_interactions = c("Rater", "Criterion"), interaction_policy = "observed_cells",
    fixed_testlet_variance = 0, quad_points = 21L, verify_quadrature = TRUE
  )
  expect_true(t_obs$readiness$ready)
  unobs_row <- t_obs$interactions$ElementStatus == "unobserved"
  expect_equal(sum(unobs_row), 1L)
  expect_true(is.na(t_obs$interactions$Estimate[unobs_row]))
  held_unobs <- d[d$Rater == "R01" & d$Criterion == unique(d$Criterion)[1L], ][1L, ]
  expect_error(predict(t_obs, newdata = held_unobs, type = "person"), "unobserved interaction")
})

test_that("1-stage and 2-stage GPCM testlet S3 methods, anova, predict, batch fit, and RDS round-trip work", {
  set.seed(20260932)
  P <- 120L
  persons <- sprintf("P%03d", seq_len(P))
  tasks <- c("T1", "T2")
  raters <- c("R1", "R2", "R3")
  criteria <- c("C1", "C2", "C3")
  theta_p <- stats::setNames(stats::rnorm(P, 0.0, 0.9), persons)
  beta_t <- c(T1 = -0.2, T2 = 0.2)
  beta_r <- c(R1 = 0.35, R2 = 0.0, R3 = -0.35)
  beta_c <- c(C1 = -0.25, C2 = 0.0, C3 = 0.25)
  alpha_c <- c(C1 = 0.65, C2 = 1.0, C3 = 1.54)
  alpha_c <- alpha_c / exp(mean(log(alpha_c)))
  cum_s <- c(0, -1.0, -1.0, 0.0)

  grid <- expand.grid(Person = persons, Task = tasks, Rater = raters, Criterion = criteria,
                      KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
  u1_key <- paste(grid$Person, grid$Task, sep = ":")
  u1 <- stats::setNames(stats::rnorm(length(unique(u1_key)), 0, 0.5), unique(u1_key))
  u2_key <- paste(grid$Person, grid$Task, grid$Rater, sep = ":")
  u2 <- stats::setNames(stats::rnorm(length(unique(u2_key)), 0, 0.45), unique(u2_key))

  eta <- theta_p[grid$Person] + u1[u1_key] + u2[u2_key] - beta_t[grid$Task] - beta_r[grid$Rater] - beta_c[grid$Criterion]
  logits <- alpha_c[grid$Criterion] * (outer(eta, 0:3) - matrix(cum_s, nrow(grid), 4L, byrow = TRUE))
  probs <- exp(logits - apply(logits, 1L, max))
  probs <- probs / rowSums(probs)
  grid$Score <- 1L + rowSums(stats::runif(nrow(grid)) > t(apply(probs, 1L, cumsum))[, 1:3])

  # 1-stage RSM vs GPCM + interaction LRT
  fit_rsm <- fit_mfrm_testlet(grid, "Person", "Task", c("Task", "Rater", "Criterion"), "Score",
                              model = "RSM", quad_points = 21L, inner_quad_points = 11L)
  fit_gpcm <- fit_mfrm_testlet(grid, "Person", "Task", c("Task", "Rater", "Criterion"), "Score",
                               model = "GPCM", slope_facet = "Criterion",
                               facet_interactions = list(c("Rater", "Criterion")),
                               quad_points = 21L, inner_quad_points = 11L)
  expect_true(fit_gpcm$readiness$ready)
  av <- anova(fit_rsm, fit_gpcm)
  expect_identical(av$LRTBasis[2L], "interior_chi_square")
  expect_true(is.finite(av$PValue[2L]) && av$PValue[2L] < 0.05)

  # S3 methods on GPCM + interaction fit
  expect_match(paste(capture.output(print(fit_gpcm)), collapse = "\n"), "Slopes: Criterion")
  sm <- summary(fit_gpcm, se_type = "sandwich")
  expect_match(paste(capture.output(print(sm)), collapse = "\n"), "Discrimination slopes:")
  expect_match(paste(capture.output(print(sm)), collapse = "\n"), "Facet interactions:")
  expect_equal(length(coef(fit_gpcm, type = "slopes")), 3L)
  expect_equal(length(coef(fit_gpcm, type = "interactions")), 9L)
  ci_sl <- confint(fit_gpcm, parm = "slopes", se_type = "sandwich")
  expect_true(all(ci_sl$Lower > 0 & ci_sl$Lower < ci_sl$Estimate & ci_sl$Estimate < ci_sl$Upper))
  expect_equal(nrow(confint(fit_gpcm, parm = "interactions")), 9L)
  expect_equal(nrow(as.data.frame(fit_gpcm, component = "slopes")), 3L)
  expect_equal(nrow(as.data.frame(fit_gpcm, component = "interactions")), 9L)
  expect_equal(nrow(tidy(fit_gpcm, component = "slopes")), 3L)
  expect_equal(nrow(tidy(fit_gpcm, component = "interactions")), 9L)
  expect_equal(glance(fit_gpcm)$model, "GPCM")
  expect_equal(length(fitted(fit_gpcm)), nrow(grid))
  expect_equal(dim(fitted(fit_gpcm, type = "probs")), c(nrow(grid), 4L))
  expect_equal(rowSums(fitted(fit_gpcm, type = "probs")), rep(1, nrow(grid)), tolerance = 1e-10)
  expect_equal(length(residuals(fit_gpcm, type = "pearson")), nrow(grid))
  expect_s3_class(plot(fit_gpcm), "ggplot")

  # Predictive probabilities sum to 1 for both known and unseen persons
  row_u <- grid[1L, ]
  for (id in c(grid$Person[1L], "PNEW")) {
    row_u$Person <- id
    prs <- vapply(1:4, function(y) {
      exp(predict(fit_gpcm, newdata = transform(row_u, Score = y), type = "log_predictive")$LogPredictive)
    }, numeric(1))
    expect_equal(sum(prs), 1, tolerance = 1e-7)
  }

  # Save / load round-trip & downgrade blanks slopes/interactions SEs
  tf <- tempfile(fileext = ".rds")
  on.exit(unlink(tf), add = TRUE)
  saveRDS(fit_gpcm, tf)
  reloaded <- readRDS(tf)
  expect_equal(coef(reloaded, "slopes"), coef(fit_gpcm, "slopes"))
  downgraded <- reloaded
  downgraded$checks$QuadratureVerified <- FALSE
  rev_d <- mfrmr:::.testlet_review_saved(downgraded)
  expect_false(rev_d$readiness$ready)
  expect_true(all(is.na(rev_d$slopes$ModelSE)))
  expect_true(all(is.na(rev_d$interactions$ModelSE)))

  # 2-stage GPCM testlet + batch fit
  sub_g <- grid[grid$Person %in% persons[1:40], ]
  fit_2s <- fit_mfrm_testlet(sub_g, "Person", c("Task", "Rater"), c("Task", "Rater", "Criterion"),
                             "Score", model = "GPCM", slope_facet = "Criterion",
                             quad_points = 15L, inner_quad_points = 9L, leaf_quad_points = 9L)
  expect_identical(fit_2s$model, "GPCM")
  expect_equal(length(fit_2s$testlet_variance), 2L)
  expect_true(all(is.finite(fit_2s$slopes$Estimate)))

  bf <- mfrm_testlet_batch_fit(
    sub_g, score_matrix = cbind(sub_g$Score, sub_g$Score),
    person = "Person", testlet = "Task", facets = c("Task", "Rater", "Criterion"),
    model = "GPCM", slope_facet = "Criterion",
    quad_points = 15L, inner_quad_points = 9L, include_fair = FALSE,
    verify_quadrature = FALSE
  )
  expect_equal(length(bf), 2L)
  expect_identical(bf[[1L]]$model, "GPCM")
})

test_that("Monte Carlo recovery and interval coverage for 1-stage GPCM testlet (NOT_CRAN)", {
  skip_on_cran()
  set.seed(20260933)
  R_rep <- 16L
  P <- 100L
  persons <- sprintf("P%03d", seq_len(P))
  tasks <- c("T1", "T2", "T3")
  criteria <- c("C1", "C2", "C3")
  true_vth <- 0.80
  true_v1 <- 0.45
  true_alpha <- c(C1 = 0.70, C2 = 1.00, C3 = 1.43)
  true_alpha <- true_alpha / exp(mean(log(true_alpha)))
  beta_t <- c(T1 = -0.2, T2 = 0.0, T3 = 0.2)
  beta_c <- c(C1 = -0.2, C2 = 0.0, C3 = 0.2)
  cum_s <- c(0, -1.0, -1.0, 0.0)

  grid <- expand.grid(Person = persons, Task = tasks, Criterion = criteria,
                      KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
  u_key <- paste(grid$Person, grid$Task, sep = ":")
  u_ids <- unique(u_key)

  res_list <- vector("list", R_rep)
  for (r in seq_len(R_rep)) {
    th <- stats::setNames(stats::rnorm(P, 0, sqrt(true_vth)), persons)
    u1 <- stats::setNames(stats::rnorm(length(u_ids), 0, sqrt(true_v1)), u_ids)
    eta <- th[grid$Person] + u1[u_key] - beta_t[grid$Task] - beta_c[grid$Criterion]
    logits <- true_alpha[grid$Criterion] * (outer(eta, 0:3) - matrix(cum_s, nrow(grid), 4L, byrow = TRUE))
    probs <- exp(logits - apply(logits, 1L, max))
    probs <- probs / rowSums(probs)
    grid$Score <- 1L + rowSums(stats::runif(nrow(grid)) > t(apply(probs, 1L, cumsum))[, 1:3])
    fit_r <- fit_mfrm_testlet(
      grid, person = "Person", testlet = "Task", facets = c("Task", "Criterion"),
      score = "Score", model = "GPCM", slope_facet = "Criterion",
      quad_points = 21L, inner_quad_points = 11L,
      verify_quadrature = TRUE, include_fair = FALSE
    )
    ci_v <- confint(fit_r, parm = "variance")
    ci_s <- confint(fit_r, parm = "slopes")
    res_list[[r]] <- list(
      converged = isTRUE(fit_r$converged),
      ready = isTRUE(fit_r$readiness$ready),
      v1_est = fit_r$testlet_variance[[1L]],
      v1_ok = isTRUE(ci_v$Interval[ci_v$Component == "TestletVariance:Task"]),
      v1_cov = isTRUE(ci_v$Lower[ci_v$Component == "TestletVariance:Task"] <= true_v1 &&
                        true_v1 <= ci_v$Upper[ci_v$Component == "TestletVariance:Task"]),
      a3_est = ci_s$Estimate[ci_s$Level == "C3"],
      a3_ok = all(is.finite(c(ci_s$Lower[ci_s$Level == "C3"], ci_s$Upper[ci_s$Level == "C3"]))),
      a3_cov = isTRUE(ci_s$Lower[ci_s$Level == "C3"] <= true_alpha[["C3"]] &&
                        true_alpha[["C3"]] <= ci_s$Upper[ci_s$Level == "C3"])
    )
  }
  conv_n <- sum(vapply(res_list, `[[`, logical(1), "converged"))
  ready_n <- sum(vapply(res_list, `[[`, logical(1), "ready"))
  v1_ok_n <- sum(vapply(res_list, `[[`, logical(1), "v1_ok"))
  v1_cov_n <- sum(vapply(res_list, `[[`, logical(1), "v1_cov"))
  a3_ok_n <- sum(vapply(res_list, `[[`, logical(1), "a3_ok"))
  a3_cov_n <- sum(vapply(res_list, `[[`, logical(1), "a3_cov"))
  v1_ests <- vapply(res_list, `[[`, numeric(1), "v1_est")
  a3_ests <- vapply(res_list, `[[`, numeric(1), "a3_est")

  expect_gte(conv_n, R_rep - 1L)
  expect_gte(ready_n, R_rep - 2L)
  expect_lt(abs(mean(v1_ests) - true_v1), 0.15)
  expect_lt(abs(mean(a3_ests) - true_alpha[["C3"]]), 0.15)
  expect_gte(v1_cov_n / max(1L, v1_ok_n), 0.70)
  expect_gte(a3_cov_n / max(1L, a3_ok_n), 0.70)
})
