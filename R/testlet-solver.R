# Hierarchical testlet parameter layout, MML solver, profile CIs, and output formatting.

.testlet_param_layout <- function(prep) {
  nb <- ncol(prep$design_X)
  ns_free_per_g <- ncol(prep$step_basis)
  ns_free <- prep$n_step_groups * ns_free_per_g
  ng <- if (!is.null(prep$design_slope_X)) ncol(prep$design_slope_X) else 0L
  idx_beta <- seq_len(nb)
  idx_psi <- if (ns_free > 0L) nb + seq_len(ns_free) else integer(0)
  idx_gamma <- if (ng > 0L) nb + ns_free + seq_len(ng) else integer(0)
  idx_mu <- nb + ns_free + ng + 1L
  idx_v1 <- idx_mu + 1L
  idx_v2 <- if (prep$has_t2) idx_v1 + 1L else integer(0)
  idx_vth <- (if (prep$has_t2) idx_v2 else idx_v1) + 1L
  list(
    nb = nb,
    ns_free_per_g = ns_free_per_g,
    ns_free = ns_free,
    ng = ng,
    idx_beta = idx_beta,
    idx_psi = idx_psi,
    idx_gamma = idx_gamma,
    idx_mu = idx_mu,
    idx_v1 = idx_v1,
    idx_v2 = idx_v2,
    idx_vth = idx_vth,
    n_par = idx_vth
  )
}

.testlet_eval_objective <- function(prep, lay, par, rules, gradient = TRUE, scores = TRUE) {
  value <- .testlet_kernel(prep, lay, par, rules, gradient)
  if (!gradient) return(value$raw)
  .testlet_project(prep, lay, value, scores)
}

.testlet_kernel <- function(prep, lay, par, rules, gradient) {
  beta <- if (lay$nb > 0L) par[lay$idx_beta] else numeric(0)
  if (lay$ns_free_per_g > 0L) {
    psi_mat <- matrix(par[lay$idx_psi], nrow = lay$ns_free_per_g, ncol = prep$n_step_groups)
    step_mat <- t(prep$step_basis %*% psi_mat)
  } else {
    step_mat <- matrix(0.0, nrow = prep$n_step_groups, ncol = prep$K)
  }
  gamma <- if (lay$ng > 0L) par[lay$idx_gamma] else numeric(0)
  slope_X <- if (!is.null(prep$design_slope_X)) prep$design_slope_X else matrix(0.0, nrow = nrow(prep$design_X), ncol = 0L)
  ability_only <- identical(prep$slope_type, "ability_only")
  mu <- par[lay$idx_mu]
  v1 <- max(0.0, par[lay$idx_v1])
  v2 <- if (prep$has_t2) max(0.0, par[lay$idx_v2]) else 0.0
  vth <- max(0.0, par[lay$idx_vth])

  q0 <- rules$q0
  q1 <- rules$q1
  q2 <- rules$q2
  raw <- mfrm_cpp_hier_testlet_eval(
    prep$design_X, prep$design_offset, prep$design_step_group, step_mat,
    beta, slope_X, gamma, ability_only, mu, vth, v1, v2, prep$has_t2,
    q0$nodes, q0$weights,
    q1$nodes, q1$weights,
    q2$nodes, q2$weights,
    prep$person_t1_ptr, prep$t1_t2_ptr, prep$csr$t2_entry_ptr,
    prep$csr$entry_design, prep$csr$entry_cat, prep$csr$entry_weight,
    gradient
  )
  list(raw = raw, step_mat = step_mat)
}

.testlet_project <- function(prep, lay, value, scores) {
  raw <- value$raw

  # Map raw step gradients (n_sg * K) onto free centered step basis (n_sg * (K - 1))
  P <- length(prep$persons)
  ps_raw <- raw$person_scores
  g_raw <- raw$gradient
  if (scores) ps_free <- matrix(0.0, nrow = P, ncol = lay$n_par)
  g_free <- numeric(lay$n_par)

  if (lay$nb > 0L) {
    if (scores) ps_free[, lay$idx_beta] <- ps_raw[, seq_len(lay$nb), drop = FALSE]
    g_free[lay$idx_beta] <- g_raw[seq_len(lay$nb)]
  }
  if (lay$ns_free_per_g > 0L) {
    SB <- prep$step_basis
    for (g in seq_len(prep$n_step_groups)) {
      raw_cols <- lay$nb + (g - 1L) * prep$K + seq_len(prep$K)
      free_cols <- lay$nb + (g - 1L) * lay$ns_free_per_g + seq_len(lay$ns_free_per_g)
      if (scores) ps_free[, free_cols] <- ps_raw[, raw_cols, drop = FALSE] %*% SB
      g_free[free_cols] <- as.double(crossprod(SB, g_raw[raw_cols]))
    }
  }
  if (lay$ng > 0L) {
    raw_sl_cols <- lay$nb + prep$n_step_groups * prep$K + seq_len(lay$ng)
    if (scores) ps_free[, lay$idx_gamma] <- ps_raw[, raw_sl_cols, drop = FALSE]
    g_free[lay$idx_gamma] <- g_raw[raw_sl_cols]
  }
  tail_raw_start <- lay$nb + prep$n_step_groups * prep$K + lay$ng + 1L
  tail_len <- if (prep$has_t2) 4L else 3L
  tail_raw_cols <- seq.int(tail_raw_start, length.out = tail_len)
  tail_free_cols <- c(lay$idx_mu, lay$idx_v1, lay$idx_v2, lay$idx_vth)
  if (scores) ps_free[, tail_free_cols] <- ps_raw[, tail_raw_cols, drop = FALSE]
  g_free[tail_free_cols] <- g_raw[tail_raw_cols]

  raw$gradient_free <- g_free
  if (!scores) return(raw[c("loglik", "gradient_free", "person_eap", "person_psd")])
  raw$person_scores_free <- ps_free
  raw$step_mat <- value$step_mat
  raw
}

# A final optimization point can recur during verification. A check on one
# axis may then start refinement on that same grid. Retain at most four grids
# at the current point, within one fit. Project person scores only on demand.
.testlet_grid_evaluator <- function(prep, lay) {
  force(prep)
  force(lay)
  point <- NULL
  grids <- values <- list()
  function(par, rules, scores = TRUE) {
    if (!identical(point, par, num.eq = FALSE)) {
      point <<- par
      grids <<- values <<- list()
    } else {
      for (i in seq_along(grids))
        if (identical(grids[[i]], rules, num.eq = FALSE))
          return(.testlet_project(prep, lay, values[[i]], scores))
    }
    value <- .testlet_kernel(prep, lay, par, rules, TRUE)
    i <- length(grids) + 1L
    # Limit retained score matrices to 400,000 doubles in total.
    if (i <= 4L && length(value$raw$person_scores) <= 1e5) {
      grids[[i]] <<- rules
      values[[i]] <<- value
    }
    .testlet_project(prep, lay, value, scores)
  }
}

# Validate shared controls outside the batch error handler. A bad constraint
# is an error in the entire design, not an unsuccessful replicate.

.testlet_solve <- function(prep,
                           quad_points = 31L,
                           inner_quad_points = 15L,
                           leaf_quad_points = inner_quad_points,
                           fixed_population_mean = NULL,
                           fixed_person_variance = NULL,
                           fixed_testlet_variance = NULL,
                           verify_quadrature = TRUE,
                           maxit = 300L,
                           reltol = 1e-8,
                           warm_start = NULL,
                           rule = .testlet_rules()) {
  lay <- .testlet_param_layout(prep)
  rules <- list(
    q0 = rule(quad_points),
    q1 = rule(inner_quad_points),
    q2 = rule(if (prep$has_t2) leaf_quad_points else 3L)
  )

  # Resolve optional fixed variance / mean specifications
  fix_mu <- fixed_population_mean
  fix_vp <- fixed_person_variance
  fixed <- if (is.null(fixed_testlet_variance)) rep(NA_real_, 2L) else rep_len(as.double(fixed_testlet_variance), 2L)
  fix_v1 <- if (!is.na(fixed[1L])) fixed[1L]
  fix_v2 <- if (prep$has_t2 && !is.na(fixed[2L])) fixed[2L]

  loc_max <- 20.0
  slope_max <- 5.0
  lower_all <- rep(-loc_max, lay$n_par)
  upper_all <- rep( loc_max, lay$n_par)
  if (lay$ng > 0L) {
    lower_all[lay$idx_gamma] <- -slope_max
    upper_all[lay$idx_gamma] <-  slope_max
  }
  var_indices <- c(lay$idx_v1, lay$idx_v2, lay$idx_vth)
  lower_all[var_indices] <- 0.0
  upper_all[var_indices] <- .testlet_variance_cap

  evaluate <- .testlet_grid_evaluator(prep, lay)
  run_stage <- function(start_par, f_mu = fix_mu, f_v1 = fix_v1, f_v2 = fix_v2, f_vp = fix_vp,
                        grid = rules, log_variance = FALSE) {
    fixed_idx <- integer(0)
    p0 <- start_par
    if (!is.null(f_mu)) { p0[lay$idx_mu] <- f_mu; fixed_idx <- c(fixed_idx, lay$idx_mu) }
    if (!is.null(f_v1)) { p0[lay$idx_v1] <- f_v1; fixed_idx <- c(fixed_idx, lay$idx_v1) }
    if (prep$has_t2 && !is.null(f_v2)) { p0[lay$idx_v2] <- f_v2; fixed_idx <- c(fixed_idx, lay$idx_v2) }
    if (!is.null(f_vp)) { p0[lay$idx_vth] <- f_vp; fixed_idx <- c(fixed_idx, lay$idx_vth) }
    free <- setdiff(seq_len(lay$n_par), fixed_idx)
    if (!length(free)) {
      ev <- evaluate(p0, grid)
      return(list(par = p0, value = -ev$loglik, convergence = 0L, iterations = 0L))
    }
    # Scale broad starts so that large variances can move with the locations.
    scaled <- if (log_variance) which(free %in% var_indices) else integer()
    expand_p <- function(x) {
      if (length(scaled)) x[scaled] <- pmin(.testlet_variance_cap, expm1(x[scaled]))
      z <- p0
      z[free] <- x
      z[var_indices] <- pmax(0.0, z[var_indices])
      z
    }
    last_x <- NULL
    last_ev <- NULL
    eval_cached <- function(x) {
      if (!identical(last_x, x)) {
        last_ev <<- evaluate(expand_p(x), grid, scores = FALSE)
        last_x <<- x + 0.0
      }
      last_ev
    }
    initial <- p0[free]
    upper <- upper_all[free]
    if (length(scaled)) {
      initial[scaled] <- log1p(initial[scaled])
      upper[scaled] <- log1p(upper[scaled])
    }
    opt <- stats::optim(
      initial,
      fn = function(x) -eval_cached(x)$loglik,
      gr = function(x) {
        g <- -eval_cached(x)$gradient_free[free]
        if (length(scaled)) g[scaled] <- g[scaled] * exp(x[scaled])
        g
      },
      method = "L-BFGS-B",
      lower = lower_all[free],
      upper = upper,
      control = list(maxit = as.integer(maxit), factr = 10, pgtol = min(1e-7, as.double(reltol)))
    )
    list(
      par = expand_p(opt$par),
      value = opt$value,
      convergence = opt$convergence,
      iterations = as.integer(opt$counts[[1L]] %||% NA_integer_)
    )
  }

  # Default starting vector
  init_steps <- numeric(lay$ns_free)
  if (lay$ns_free_per_g > 0L) {
    raw0 <- seq(-0.6, 0.6, length.out = prep$K)
    psi0 <- as.double(crossprod(prep$step_basis, raw0))
    init_steps <- rep(psi0, times = prep$n_step_groups)
  }
  base_start <- numeric(lay$n_par)
  if (lay$ns_free > 0L) base_start[lay$idx_psi] <- init_steps
  base_start[lay$idx_mu]  <- if (!is.null(fix_mu)) fix_mu else 0.0
  base_start[lay$idx_v1]  <- if (!is.null(fix_v1)) fix_v1 else 0.0
  if (prep$has_t2) base_start[lay$idx_v2] <- if (!is.null(fix_v2)) fix_v2 else 0.0
  base_start[lay$idx_vth] <- if (!is.null(fix_vp)) fix_vp else 1.0

  # Verified batches use the same starts regardless of replicate order.
  if (isTRUE(verify_quadrature)) warm_start <- NULL
  all_tv_fixed <- !is.null(fix_v1) && (!prep$has_t2 || !is.null(fix_v2))
  if (all_tv_fixed) {
    start_use <- if (!is.null(warm_start) && length(warm_start) == lay$n_par && all(is.finite(warm_start))) warm_start else base_start
    cand_runs <- list(fixed = run_stage(start_use))
  } else if (!is.null(warm_start) && length(warm_start) == lay$n_par && all(is.finite(warm_start))) {
    # Fast path for batch Monte Carlo: warm start + zero-testlet boundary check
    r_warm <- run_stage(warm_start)
    r_zero <- if (is.null(fix_v1) && (!prep$has_t2 || is.null(fix_v2))) {
      run_stage(base_start, f_v1 = 0.0, f_v2 = if (prep$has_t2) 0.0 else NULL)
    } else NULL
    cand_runs <- Filter(Negate(is.null), list(warm = r_warm, zero = r_zero))
  } else {
    # Multi-start boundary + interior search (matching inst/validation/testlet-rsm/fit.R discipline)
    r_zero <- run_stage(base_start,
                        f_v1 = if (is.null(fix_v1)) 0.0 else fix_v1,
                        f_v2 = if (prep$has_t2) (if (is.null(fix_v2)) 0.0 else fix_v2) else NULL)
    pos_start <- r_zero$par
    if (is.null(fix_v1)) pos_start[lay$idx_v1] <- 0.35
    if (prep$has_t2 && is.null(fix_v2)) pos_start[lay$idx_v2] <- 0.35
    if (is.null(fix_vp)) pos_start[lay$idx_vth] <- max(0.5, pos_start[lay$idx_vth])
    r_pos <- run_stage(pos_start)

    hi_start <- r_zero$par
    if (is.null(fix_v1)) hi_start[lay$idx_v1] <- 1.20
    if (prep$has_t2 && is.null(fix_v2)) hi_start[lay$idx_v2] <- 0.80
    if (is.null(fix_vp)) hi_start[lay$idx_vth] <- max(1.5, hi_start[lay$idx_vth])
    r_hi <- run_stage(hi_start)
    cand_runs <- list(zero = r_zero, positive = r_pos, larger = r_hi)
  }

  vals <- vapply(cand_runs, `[[`, numeric(1), "value")
  best_idx <- which.min(vals)
  best <- cand_runs[[best_idx]]
  refine <- function(best, rules, extra = FALSE) {
    par <- best$par

    # Clean near-zero variance boundary snapping (avoids 1e-9 finite-difference cancellation!)
    if (is.null(fix_v1) && par[lay$idx_v1] > 0 && par[lay$idx_v1] < 1e-5) {
      pol <- run_stage(par, grid = rules, f_v1 = 0.0)
      if (pol$value <= best$value + 1e-6) {
        best <- pol; par <- best$par
      }
    }
    if (prep$has_t2 && is.null(fix_v2) && par[lay$idx_v2] > 0 && par[lay$idx_v2] < 1e-5) {
      pol2 <- run_stage(par, grid = rules, f_v2 = 0.0)
      if (pol2$value <= best$value + 1e-6) {
        best <- pol2; par <- best$par
      }
    }
    if (is.null(fix_vp) && par[lay$idx_vth] > 0 && par[lay$idx_vth] < 1e-5) {
      polp <- run_stage(par, grid = rules, f_vp = 0.0)
      if (polp$value <= best$value + 1e-6) {
        best <- polp; par <- best$par
      }
    }

    ev_low <- evaluate(par, rules)
    if (isTRUE(verify_quadrature)) {
      active_grad_idx <- function(p_vec) {
        fx <- c(
          if (!is.null(fix_mu)) lay$idx_mu,
          if (!is.null(fix_v1) || p_vec[lay$idx_v1] == 0.0) lay$idx_v1,
          if (prep$has_t2 && (!is.null(fix_v2) || p_vec[lay$idx_v2] == 0.0)) lay$idx_v2,
          if (!is.null(fix_vp) || p_vec[lay$idx_vth] == 0.0) lay$idx_vth
        )
        setdiff(seq_len(lay$n_par), fx)
      }
      # Releasing a zero variance can activate a new integration axis.
      # Allow at most one fresh refinement budget per free component.
      restarted <- integer()
      ref_step <- 0L
      repeat {
        ref_step <- ref_step + 1L
        n0 <- length(rules$q0$nodes)
        n1 <- length(rules$q1$nodes)
        n2 <- length(rules$q2$nodes)
        # At the cap use the interlaced nodes of the neighbouring even
        # rule for validation only. Never refine backwards or compare an
        # active axis with the same rule.
        check_order <- function(n, active) {
          if (!active) n else if (n == 243L) 242L else min(243L, 2L * n + 1L)
        }
        q0_hi <- check_order(n0, par[lay$idx_vth] > 0)
        q1_hi <- check_order(n1, par[lay$idx_v1] > 0)
        q2_hi <- check_order(n2, prep$has_t2 && par[lay$idx_v2] > 0)
        at_limit <- q0_hi < n0 || q1_hi < n1 || q2_hi < n2

        # After a restart, curvature and SEs need a finer grid.
        grad_tol <- if (length(restarted)) 1e-6 else 1e-4
        ag <- active_grad_idx(par)
        check_axis <- function(r_test) {
          ev_t <- evaluate(par, r_test, scores = FALSE)
          ld <- abs(ev_t$loglik - ev_low$loglik)
          gd <- if (length(ag)) max(abs(ev_t$gradient_free[ag] - ev_low$gradient_free[ag])) else 0.0
          md <- max(abs(ev_t$person_eap - ev_low$person_eap), abs(ev_t$person_psd - ev_low$person_psd))
          list(ll_diff = ld, gr_diff = gd, mm_diff = md,
               needs_refine = !is.finite(ld) || !is.finite(gd) || !is.finite(md) || ld >= 1e-5 || gd >= grad_tol || md >= 5e-4)
        }

        chk0 <- if (q0_hi != n0) check_axis(list(q0 = rule(q0_hi), q1 = rules$q1, q2 = rules$q2)) else NULL
        chk1 <- if (q1_hi != n1) check_axis(list(q0 = rules$q0, q1 = rule(q1_hi), q2 = rules$q2)) else NULL
        chk2 <- if (q2_hi != n2) check_axis(list(q0 = rules$q0, q1 = rules$q1, q2 = rule(q2_hi))) else NULL

        ref0 <- q0_hi > n0 && !is.null(chk0) && chk0$needs_refine
        ref1 <- q1_hi > n1 && !is.null(chk1) && chk1$needs_refine
        ref2 <- q2_hi > n2 && !is.null(chk2) && chk2$needs_refine

        if (ref_step < 4L && (ref0 || ref1 || ref2)) {
          if (ref0) rules$q0 <- rule(q0_hi)
          if (ref1) rules$q1 <- rule(q1_hi)
          if (ref2) rules$q2 <- rule(q2_hi)
          # Trim remote nodes only during optimization of an extra start.
          # Recheck the solution, score and moments with all nodes.
          polish <- if (extra) lapply(rules, function(q) {
            keep <- abs(q$nodes) <= 9
            list(nodes = q$nodes[keep], weights = q$weights[keep])
          }) else rules
          pol_hi <- run_stage(
            par, grid = polish, log_variance = extra,
            f_v1 = if (!is.null(fix_v1)) fix_v1 else if (par[lay$idx_v1] == 0.0) 0.0 else NULL,
            f_v2 = if (prep$has_t2) (if (!is.null(fix_v2)) fix_v2 else if (par[lay$idx_v2] == 0.0) 0.0 else NULL) else NULL,
            f_vp = if (!is.null(fix_vp)) fix_vp else if (par[lay$idx_vth] == 0.0) 0.0 else NULL
          )
          best <- pol_hi
          par <- best$par
          ev_low <- evaluate(par, rules)
        } else {
          # Refinement holds zero variances at the boundary. Reopen a free
          # component if its score on the refined grid fails the same
          # projected-gradient check as the final fit. Recheck all axes.
          boundary <- c(
            if (is.null(fix_v1) && par[lay$idx_v1] == 0) lay$idx_v1,
            if (prep$has_t2 && is.null(fix_v2) && par[lay$idx_v2] == 0) lay$idx_v2
          )
          release <- boundary[ev_low$gradient_free[boundary] >= 5e-4]
          # A testlet can use the remaining steps on this pass. On the last
          # step it needs a new pass, even if the ability grid is at its cap.
          restart <- setdiff(c(
            if (is.null(fix_vp) && par[lay$idx_vth] == 0 &&
                ev_low$gradient_free[lay$idx_vth] >= 5e-4) lay$idx_vth,
            if (ref_step == 4L) release
          ), restarted)
          if (length(restart) || (ref_step < 4L && length(release))) {
            reopened <- run_stage(par, grid = rules)
            if (is.finite(reopened$value) && reopened$value < -ev_low$loglik) {
              if (length(restart)) {
                restarted <- c(restarted, restart)
                ref_step <- 0L
              }
              best <- reopened
              par <- best$par
              ev_low <- evaluate(par, rules)
              next
            }
          }
          rules_hi <- list(
            q0 = if (q0_hi != n0) rule(q0_hi) else rules$q0,
            q1 = if (q1_hi != n1) rule(q1_hi) else rules$q1,
            q2 = if (q2_hi != n2) rule(q2_hi) else rules$q2
          )
          # Axis errors can cancel on the joint grid. Keep the largest
          # discrepancy. With all variances zero there is no integral.
          axes <- Filter(Negate(is.null), list(chk0, chk1, chk2))
          if (length(axes) > 1L) axes$joint <- check_axis(rules_hi)
          worst <- function(field) max(0, vapply(axes, `[[`, numeric(1), field))
          ll_diff <- worst("ll_diff")
          gr_diff <- worst("gr_diff")
          mm_diff <- worst("mm_diff")
          break
        }
      }
      quad_stable <- is.finite(ll_diff) && is.finite(gr_diff) && is.finite(mm_diff) &&
        ll_diff < 1e-4 && gr_diff < 1e-3 && mm_diff < 1e-3
    } else {
      ll_diff <- gr_diff <- mm_diff <- NA_real_
      quad_stable <- NA
      at_limit <- FALSE
    }

    list(best = best, rules = rules, ev = ev_low, stable = quad_stable, at_limit = at_limit,
         ll = ll_diff, gr = gr_diff, mm = mm_diff)
  }

  chosen <- refine(best, rules)
  if (isTRUE(verify_quadrature) && (!all_tv_fixed || is.null(fix_vp))) {
    centre <- chosen$best$par
    # A zero-person solution can win even when the interior score vanishes.
    # Test the separate nested faces as well as the joint zero-testlet start.
    starts <- list()
    if (is.null(fix_vp) && centre[lay$idx_vth] > 0)
      starts$person <- run_stage(centre, f_vp = 0)
    if (prep$has_t2) {
      if (is.null(fix_v1) && centre[lay$idx_v1] > 0)
        starts$outer <- run_stage(centre, f_v1 = 0)
      if (is.null(fix_v2) && centre[lay$idx_v2] > 0)
        starts$inner <- run_stage(centre, f_v2 = 0)
    }
    wide <- pmin(loc_max, pmax(-loc_max, 2 * centre))
    if (lay$ng > 0L) wide[lay$idx_gamma] <- centre[lay$idx_gamma]
    broad <- 0.75 * .testlet_variance_cap
    wide[var_indices] <- pmin(broad, 4 * centre[var_indices])
    wide[if (prep$has_t2) lay$idx_v2 else lay$idx_v1] <- broad
    starts$wide <- run_stage(wide, log_variance = TRUE)

    screen <- lapply(rules, function(q)
      rule(min(243L, 2L * length(q$nodes) + 1L)))
    for (trial in starts) {
      if (!is.finite(trial$value)) next
      # Skip duplicate starts and clear losses only after a second integration.
      ll <- .testlet_eval_objective(prep, lay, trial$par, screen, FALSE)$loglik
      if (is.finite(ll) && ll <= chosen$ev$loglik + 1e-5 &&
          (max(abs(trial$par - chosen$best$par)) < 1e-5 ||
           ll + abs(ll + trial$value) < chosen$ev$loglik - 1e-4)) next
      candidate <- refine(trial, rules, extra = TRUE)
      if (!is.finite(candidate$ev$loglik) || candidate$ev$loglik <= chosen$ev$loglik) next
      # Compare on a shared, higher order grid. Keep the original fit for
      # differences within the quadrature tolerance, including numerical ties.
      common <- Map(function(a, b) rule(
        min(243L, 2L * max(length(a$nodes), length(b$nodes)) + 1L)),
        chosen$rules, candidate$rules)
      score <- function(x) .testlet_eval_objective(prep, lay, x$best$par, common, FALSE)$loglik
      gain <- score(candidate) - score(chosen)
      if (is.finite(gain) && gain > 1e-4) chosen <- candidate
    }
  }
  best <- chosen$best
  par <- best$par
  ev_use <- chosen$ev
  rules <- eval_rules <- chosen$rules
  quad_stable <- chosen$stable
  ll_diff <- chosen$ll
  gr_diff <- chosen$gr
  mm_diff <- chosen$mm

  v1_bound <- is.null(fix_v1) && par[lay$idx_v1] == 0.0
  v2_bound <- prep$has_t2 && is.null(fix_v2) && par[lay$idx_v2] == 0.0
  vp_bound <- is.null(fix_vp) && par[lay$idx_vth] == 0.0

  # Interior free parameters for observed-information Hessian & person-clustered sandwich vcov
  fixed_all <- c(
    if (!is.null(fix_mu)) lay$idx_mu,
    if (!is.null(fix_v1) || v1_bound) lay$idx_v1,
    if (prep$has_t2 && (!is.null(fix_v2) || v2_bound)) lay$idx_v2,
    if (!is.null(fix_vp) || vp_bound) lay$idx_vth
  )
  free_int <- setdiff(seq_len(lay$n_par), fixed_all)

  grad_int <- if (length(free_int)) max(abs(ev_use$gradient_free[free_int])) else 0.0
  proj_grad <- max(
    grad_int,
    if (v1_bound) max(0.0, ev_use$gradient_free[lay$idx_v1]) else 0.0,
    if (v2_bound) max(0.0, ev_use$gradient_free[lay$idx_v2]) else 0.0,
    if (vp_bound) max(0.0, ev_use$gradient_free[lay$idx_vth]) else 0.0
  )
  hit_upper <- any(abs(par[c(lay$idx_beta, lay$idx_psi, if (is.null(fix_mu)) lay$idx_mu)]) >= loc_max - 1e-5) ||
    (lay$ng > 0L && any(abs(par[lay$idx_gamma]) >= slope_max - 1e-5)) ||
    (is.null(fix_v1) && .testlet_at_cap(par[lay$idx_v1])) ||
    (prep$has_t2 && is.null(fix_v2) && .testlet_at_cap(par[lay$idx_v2])) ||
    (is.null(fix_vp) && .testlet_at_cap(par[lay$idx_vth]))

  # Accept tiny L-BFGS-B line-search status codes (e.g. 51/52) when projected gradient is strictly small
  conv_ok <- (best$convergence == 0L || proj_grad < 1e-4) && !hit_upper && proj_grad < 5e-4
  num_ready <- conv_ok && isTRUE(quad_stable)

  vcov_mod <- matrix(NA_real_, lay$n_par, lay$n_par)
  vcov_sw  <- matrix(NA_real_, lay$n_par, lay$n_par)
  info_pos <- FALSE
  min_eig <- NA_real_

  if (num_ready && length(free_int) > 0L) {
    nf <- length(free_int)
    H <- matrix(0.0, nf, nf)
    for (j in seq_len(nf)) {
      idx_j <- free_int[j]
      hj <- 1e-4 * (1 + abs(par[idx_j]))
      if (idx_j %in% var_indices) hj <- min(hj, 0.25 * par[idx_j])
      step_v <- numeric(lay$n_par)
      step_v[idx_j] <- hj
      gp <- .testlet_eval_objective(prep, lay, par + step_v, eval_rules, scores = FALSE)$gradient_free[free_int]
      gm <- .testlet_eval_objective(prep, lay, par - step_v, eval_rules, scores = FALSE)$gradient_free[free_int]
      H[, j] <- -(gp - gm) / (2 * hj)
    }
    H <- 0.5 * (H + t(H))
    eigs <- if (all(is.finite(H))) eigen(H, symmetric = TRUE, only.values = TRUE)$values else NA_real_
    min_eig <- min(eigs)
    info_pos <- all(is.finite(eigs)) && min_eig > 1e-7 && (min_eig / max(eigs)) > 1e-9
    if (info_pos) {
      H_inv <- tryCatch(solve(H), error = function(e) NULL)
      if (is.matrix(H_inv)) {
        vcov_mod[free_int, free_int] <- H_inv
        ps_sub <- ev_use$person_scores_free[, free_int, drop = FALSE]
        meat <- crossprod(ps_sub)
        vcov_sw[free_int, free_int] <- H_inv %*% meat %*% H_inv
      } else {
        info_pos <- FALSE
      }
    }
  } else if (num_ready && length(free_int) == 0L) {
    info_pos <- TRUE
    min_eig <- Inf
  }

  list(
    par = par,
    lay = lay,
    ev = ev_use,
    # Count estimated parameters for nominal model dimension, including
    # free variances estimated at zero. Only interior parameters enter H.
    n_free_par = as.integer(length(free_int) + sum(v1_bound, v2_bound, vp_bound)),
    vcov_model = vcov_mod,
    vcov_sandwich = vcov_sw,
    rules = rules,
    fixed_population_mean = fix_mu,
    fixed_person_variance = fix_vp,
    fixed_testlet1_variance = fix_v1,
    fixed_testlet2_variance = fix_v2,
    checks = list(
      NumericalReady = num_ready && info_pos && !vp_bound,
      ConvergenceCode = best$convergence,
      Iterations = best$iterations,
      QuadratureAuditVersion = 1L,
      QuadratureVerified = isTRUE(verify_quadrature),
      QuadratureStable = quad_stable,
      QuadratureAtLimit = chosen$at_limit,
      OptimizerReady = conv_ok,
      LogLikDifference = ll_diff,
      GradientDifference = gr_diff,
      MomentDifference = mm_diff,
      MaxProjectedGradient = proj_grad,
      SearchBoundary = hit_upper,
      InformationPositive = info_pos,
      MinInformationEigenvalue = min_eig,
      Testlet1VarianceBoundary = v1_bound,
      Testlet2VarianceBoundary = v2_bound,
      PersonVarianceBoundary = vp_bound
    ),
    eval_quadrature = c(
      ability = as.integer(length(eval_rules$q0$nodes)),
      testlet1 = as.integer(length(eval_rules$q1$nodes)),
      testlet2 = if (prep$has_t2) as.integer(length(eval_rules$q2$nodes)) else NA_integer_
    ),
    quadrature = c(
      ability = as.integer(length(rules$q0$nodes)),
      testlet1 = as.integer(length(rules$q1$nodes)),
      testlet2 = if (prep$has_t2) as.integer(length(rules$q2$nodes)) else NA_integer_
    )
  )
}

.testlet_near_boundary_elements <- function(prep, facets_df) {
  empty <- data.frame(
    Facet = character(), Level = character(), ObsCount = integer(),
    ExtremeCount = integer(), ExtremeShare = numeric(), Endpoint = character(),
    Estimate = numeric(), ModelSE = numeric(), stringsAsFactors = FALSE
  )
  d <- prep$retained_data
  if (!is.data.frame(d) || !is.data.frame(facets_df) || !nrow(facets_df)) return(empty)
  pos <- which(is.finite(prep$w_vec) & prep$w_vec > 0)
  if (!length(pos)) return(empty)
  sc_pos <- prep$y0[pos]
  max_cat <- as.integer(prep$K)
  hits <- list()
  for (fnm in prep$facets) {
    if (!fnm %in% names(d)) next
    idx_f <- which(facets_df$Facet == fnm)
    if (!length(idx_f)) next
    fixed_lv <- prep$fixed_levels_map[[fnm]] %||% character(0)
    col_pos <- as.character(d[[fnm]][pos])
    for (ii in idx_f) {
      lv <- as.character(facets_df$Level[ii])
      if (lv %in% fixed_lv || isTRUE(facets_df$Anchored[ii])) next
      rr <- which(col_pos == lv)
      n_tot <- length(rr)
      if (n_tot < 10L) next
      n_lo <- sum(sc_pos[rr] == 0L)
      n_hi <- sum(sc_pos[rr] == max_cat)
      endpoint <- if (n_lo >= n_hi) "minimum" else "maximum"
      n_ext <- max(n_lo, n_hi)
      if (n_ext > 0L && n_ext < n_tot &&
          (n_ext / n_tot) >= 0.95 &&
          (n_tot - n_ext) <= max(2L, floor(0.02 * n_tot))) {
        hits[[length(hits) + 1L]] <- data.frame(
          Facet = fnm,
          Level = lv,
          ObsCount = as.integer(n_tot),
          ExtremeCount = as.integer(n_ext),
          ExtremeShare = n_ext / n_tot,
          Endpoint = endpoint,
          Estimate = as.numeric(facets_df$Estimate[ii]),
          ModelSE = as.numeric(facets_df$ModelSE[ii]),
          stringsAsFactors = FALSE
        )
      }
    }
  }
  if (!length(hits)) empty else do.call(rbind, hits)
}

.testlet_warn_near_boundary <- function(fit) {
  nb <- fit$near_boundary
  if (is.data.frame(nb) && nrow(nb) > 0L) {
    nb_desc <- .mfrm_near_description(nb)
    warning("Near-boundary extreme score concentration detected for ", nb_desc,
        ". Although not fully separated, extreme estimates can distort the sum-to-zero origin, Fair(M), and pass rates. ",
        "Verify these ratings and consider sensitivity analysis.", call. = FALSE)
  }
  invisible(nb)
}

.testlet_format_output <- function(prep, sol, elapsed_sec = NA_real_, include_fair = FALSE) {
  par <- sol$par
  lay <- sol$lay
  ev <- sol$ev
  Vm <- sol$vcov_model
  Vs <- sol$vcov_sandwich

  weak_scale_id <- FALSE
  if (identical(prep$model, "GPCM") && isTRUE(sol$checks$InformationPositive) && is.matrix(Vm)) {
    g_at <- lay$nb + lay$ns_free
    for (sf in prep$slope_facet) {
      Bs <- prep$slope_basis[[sf]]
      if (ncol(Bs) > 0L) {
        ix_g <- g_at + seq_len(ncol(Bs))
        g_at <- g_at + ncol(Bs)
        C_lg <- Bs %*% Vm[ix_g, ix_g, drop = FALSE] %*% t(Bs)
        if (any(is.finite(diag(C_lg)) & sqrt(pmax(0, diag(C_lg))) > 3.0)) {
          weak_scale_id <- TRUE
        }
      }
    }
    if (is.null(sol$fixed_person_variance) && par[lay$idx_vth] > 0 && is.finite(Vm[lay$idx_vth, lay$idx_vth])) {
      log_sd_se <- sqrt(pmax(0, Vm[lay$idx_vth, lay$idx_vth])) / (2 * par[lay$idx_vth])
      if (is.finite(log_sd_se) && log_sd_se > 3.0) weak_scale_id <- TRUE
    }
  }

  design_reasons <- c(
    if (isTRUE(prep$has_unmatched_anchor)) "unmatched_anchor",
    if (length(prep$duplicate_rows) > 0L && identical(prep$repeated_ratings, "review")) "repeated_rating_cells_require_review",
    if (isTRUE(prep$nonunit_weights)) "nonunit_observation_weights_inference_unvalidated",
    if (isTRUE(prep$population_linked)) "population_assumption_linked",
    if (!isTRUE(prep$connectivity$connected)) "disconnected_design",
    if (isTRUE(prep$unobserved_step_category)) "unobserved_step_category"
  )
  solver_reasons <- c(
    if (!(sol$checks$ConvergenceCode == 0L || sol$checks$MaxProjectedGradient < 1e-4) ||
        sol$checks$MaxProjectedGradient >= 5e-4) "optimizer_not_converged",
    if (!sol$checks$QuadratureVerified) "quadrature_not_verified"
    else if (!isTRUE(sol$checks$QuadratureStable)) {
      if (isTRUE(sol$checks$QuadratureAtLimit)) "quadrature_limit_unresolved"
      else "quadrature_sensitivity_not_stable"
    },
    if (sol$checks$QuadratureVerified && !sol$checks$InformationPositive)
      if (is.finite(sol$checks$MinInformationEigenvalue)) "information_not_positive_definite" else "information_unavailable",
    if (weak_scale_id) "scale_weakly_identified",
    if (sol$checks$PersonVarianceBoundary) "person_variance_at_boundary",
    if (sol$checks$SearchBoundary) "parameter_at_search_box_bound"
  )
  reason_codes <- unique(c(design_reasons, solver_reasons))
  ready <- isTRUE(sol$checks$NumericalReady) && length(reason_codes) == 0L
  show_point_est <- ready || (!isTRUE(prep$has_unmatched_anchor) && isTRUE(prep$connectivity$connected) &&
                              !isTRUE(prep$unobserved_step_category) && !sol$checks$SearchBoundary)
  # When only unobserved outer rubric categories block inference on a converged
  # RSM fit, keep point estimates (person Estimate, FairM, facet Estimate)
  # while withholding all SEs, CIs, and affected step thresholds.
  unobs_only_point <- !ready && identical(prep$model, "RSM") &&
    isTRUE(prep$unobserved_step_category) &&
    !isTRUE(prep$has_unmatched_anchor) && isTRUE(prep$connectivity$connected) &&
    (sol$checks$ConvergenceCode == 0L || sol$checks$MaxProjectedGradient < 1e-4) &&
    length(setdiff(reason_codes, c("unobserved_step_category", "information_not_positive_definite",
                                   "information_unavailable", "parameter_at_search_box_bound"))) == 0L
  if (unobs_only_point) show_point_est <- TRUE

  # 1. Facets table and per-facet covariance matrices (ModelSE & SandwichSE)
  facet_rows <- list()
  cov_mod_list <- list()
  cov_sw_list <- list()
  col_at <- 0L
  for (f in prep$facets) {
    Bf <- prep$basis[[f]]
    lvs <- rownames(Bf)
    d0_f <- if (!is.null(prep$offset_list[[f]])) prep$offset_list[[f]] else {
      out_d0 <- numeric(length(lvs)); names(out_d0) <- lvs
      anc_f0 <- prep$anchor_map[[f]]
      if (!is.null(anc_f0)) {
        a0 <- intersect(names(anc_f0), lvs)
        if (length(a0)) out_d0[a0] <- anc_f0[a0]
      }
      out_d0
    }
    is_fixed_f <- if (!is.null(prep$fixed_levels_map[[f]])) {
      lvs %in% prep$fixed_levels_map[[f]]
    } else {
      anc_f0 <- prep$anchor_map[[f]]
      if (!is.null(anc_f0)) lvs %in% names(anc_f0) else rep(FALSE, length(lvs))
    }
    est_f <- as.double(d0_f[lvs])
    names(est_f) <- lvs
    if (ncol(Bf) > 0L) {
      ix <- col_at + seq_len(ncol(Bf))
      col_at <- col_at + ncol(Bf)
      est_f <- est_f + as.double(Bf %*% par[ix])
      Cf_m <- Bf %*% Vm[ix, ix, drop = FALSE] %*% t(Bf)
      Cf_s <- Bf %*% Vs[ix, ix, drop = FALSE] %*% t(Bf)
    } else {
      Cf_m <- Cf_s <- matrix(0.0, length(lvs), length(lvs))
    }
    dimnames(Cf_m) <- dimnames(Cf_s) <- list(lvs, lvs)
    if (!ready) { Cf_m[] <- NA_real_; Cf_s[] <- NA_real_ }
    cov_mod_list[[f]] <- Cf_m
    cov_sw_list[[f]] <- Cf_s
    mse <- sqrt(pmax(0, diag(Cf_m)))
    sse <- sqrt(pmax(0, diag(Cf_s)))
    if (any(is_fixed_f)) {
      mse[is_fixed_f] <- 0.0
      sse[is_fixed_f] <- 0.0
    }
    sub_ids <- prep$connectivity$facet_subsets[[f]]
    sign_f <- if (!is.null(prep$facet_signs)) as.integer(prep$facet_signs[[f]]) else -1L
    facet_rows[[length(facet_rows) + 1L]] <- data.frame(
      Facet = f,
      Level = lvs,
      Subset = as.integer(sub_ids),
      Sign = sign_f,
      Anchored = is_fixed_f,
      ObsCount = as.numeric(prep$facet_nobs[[f]][lvs]),
      Estimate = if (show_point_est) as.double(est_f) else ifelse(is_fixed_f & !isTRUE(prep$has_unmatched_anchor), as.double(est_f), NA_real_),
      ModelSE = if (ready) mse else rep(NA_real_, length(lvs)),
      SandwichSE = if (ready) sse else rep(NA_real_, length(lvs)),
      stringsAsFactors = FALSE
    )
  }
  facets_df <- if (length(facet_rows)) do.call(rbind, facet_rows) else data.frame(
    Facet = character(), Level = character(), Subset = integer(), Sign = integer(), Anchored = logical(),
    ObsCount = numeric(), Estimate = numeric(), ModelSE = numeric(), SandwichSE = numeric(),
    stringsAsFactors = FALSE
  )
  rownames(facets_df) <- NULL

  # 1b. Interactions table and covariance matrices
  interactions_df <- NULL
  int_cov_mod <- list()
  int_cov_sw <- list()
  if (length(prep$interaction_meta) > 0L) {
    int_rows <- list()
    for (im in prep$interaction_meta) {
      Bi <- im$B
      clvs <- im$cell_levels
      if (ncol(Bi) > 0L) {
        ix_i <- col_at + seq_len(ncol(Bi))
        col_at <- col_at + ncol(Bi)
        est_i <- as.double(Bi %*% par[ix_i])
        Ci_m <- Bi %*% Vm[ix_i, ix_i, drop = FALSE] %*% t(Bi)
        Ci_s <- Bi %*% Vs[ix_i, ix_i, drop = FALSE] %*% t(Bi)
      } else {
        est_i <- numeric(length(clvs))
        Ci_m <- Ci_s <- matrix(0.0, length(clvs), length(clvs))
      }
      dimnames(Ci_m) <- dimnames(Ci_s) <- list(clvs, clvs)
      mse_i <- sqrt(pmax(0, diag(Ci_m)))
      sse_i <- sqrt(pmax(0, diag(Ci_s)))
      unobs_i <- !im$observed_cells
      if (identical(im$policy, "observed_cells") && any(unobs_i)) {
        est_i[unobs_i] <- mse_i[unobs_i] <- sse_i[unobs_i] <- NA_real_
        Ci_m[unobs_i, ] <- Ci_m[, unobs_i] <- NA_real_
        Ci_s[unobs_i, ] <- Ci_s[, unobs_i] <- NA_real_
      }
      if (!ready) {
        Ci_m[] <- Ci_s[] <- NA_real_
        mse_i[] <- sse_i[] <- NA_real_
        if (!show_point_est) est_i[] <- NA_real_
      }
      int_cov_mod[[im$name]] <- Ci_m
      int_cov_sw[[im$name]] <- Ci_s
      z_i <- ifelse(is.finite(mse_i) & mse_i > 0, est_i / mse_i, NA_real_)
      el_st <- ifelse(unobs_i, "unobserved", if (ready) "ready" else "review_required")
      int_rows[[length(int_rows) + 1L]] <- data.frame(
        Interaction = im$name,
        FacetA = im$facet_a,
        LevelA = im$levels_a,
        FacetB = im$facet_b,
        LevelB = im$levels_b,
        Cell = clvs,
        Estimate = est_i,
        ModelSE = mse_i,
        SandwichSE = sse_i,
        ObsCount = as.numeric(im$obs_counts),
        z = z_i,
        pValue = 2 * stats::pnorm(-abs(z_i)),
        ElementStatus = el_st,
        stringsAsFactors = FALSE
      )
    }
    interactions_df <- do.call(rbind, int_rows)
    rownames(interactions_df) <- NULL
  }

  # 2. Steps table
  step_rows <- vector("list", prep$n_step_groups)
  SB <- prep$step_basis
  for (g in seq_len(prep$n_step_groups)) {
    est_s <- as.double(ev$step_mat[g, ])
    unobs_g <- prep$unobserved_categories_by_group[[g]]
    if (length(unobs_g) > 0L) est_s[] <- NA_real_
    if (lay$ns_free_per_g > 0L && ready) {
      ix_s <- lay$nb + (g - 1L) * lay$ns_free_per_g + seq_len(lay$ns_free_per_g)
      Cs_m <- SB %*% Vm[ix_s, ix_s, drop = FALSE] %*% t(SB)
      Cs_s <- SB %*% Vs[ix_s, ix_s, drop = FALSE] %*% t(SB)
      mse_s <- sqrt(pmax(0, diag(Cs_m)))
      sse_s <- sqrt(pmax(0, diag(Cs_s)))
    } else {
      mse_s <- sse_s <- rep(if (lay$ns_free_per_g == 0L && ready) 0.0 else NA_real_, prep$K)
    }
    step_rows[[g]] <- data.frame(
      StepFacet = if (!is.null(prep$step_facet)) prep$step_facet else "Common",
      ScaleLevel = prep$step_owners[g],
      Step = paste0("Step_", seq_len(prep$K)),
      StepIndex = seq_len(prep$K),
      FromCategory = .mfrm_rating_values(prep)[seq_len(prep$K)],
      ToCategory = .mfrm_rating_values(prep)[seq_len(prep$K) + 1L],
      Estimate = est_s,
      ModelSE = mse_s,
      SandwichSE = sse_s,
      stringsAsFactors = FALSE
    )
  }
  steps_df <- do.call(rbind, step_rows)
  rownames(steps_df) <- NULL

  # 2b. GPCM slopes table and covariance matrices
  slopes_df <- NULL
  slope_cov_mod <- list()
  slope_cov_sw <- list()
  if (identical(prep$model, "GPCM") && length(prep$slope_facet) > 0L) {
    sl_rows <- list()
    g_at <- lay$nb + lay$ns_free
    for (sf in prep$slope_facet) {
      Bs <- prep$slope_basis[[sf]]
      lvs_s <- rownames(Bs)
      if (ncol(Bs) > 0L) {
        ix_g <- g_at + seq_len(ncol(Bs))
        g_at <- g_at + ncol(Bs)
        log_a <- as.double(Bs %*% par[ix_g])
        C_lg_m <- Bs %*% Vm[ix_g, ix_g, drop = FALSE] %*% t(Bs)
        C_lg_s <- Bs %*% Vs[ix_g, ix_g, drop = FALSE] %*% t(Bs)
      } else {
        log_a <- numeric(length(lvs_s))
        C_lg_m <- C_lg_s <- matrix(0.0, length(lvs_s), length(lvs_s))
      }
      a_est <- exp(log_a)
      scale_aa <- a_est %o% a_est
      Ca_m <- scale_aa * C_lg_m
      Ca_s <- scale_aa * C_lg_s
      dimnames(Ca_m) <- dimnames(Ca_s) <- list(lvs_s, lvs_s)
      lg_mse <- sqrt(pmax(0, diag(C_lg_m)))
      lg_sse <- sqrt(pmax(0, diag(C_lg_s)))
      a_mse <- a_est * lg_mse
      a_sse <- a_est * lg_sse
      if (!ready) {
        Ca_m[] <- Ca_s[] <- NA_real_
        lg_mse[] <- lg_sse[] <- a_mse[] <- a_sse[] <- NA_real_
        if (!show_point_est) {
          log_a[] <- a_est[] <- NA_real_
        }
      }
      slope_cov_mod[[sf]] <- Ca_m
      slope_cov_sw[[sf]] <- Ca_s
      sl_rows[[length(sl_rows) + 1L]] <- data.frame(
        Facet = sf,
        SlopeFacet = lvs_s,
        Level = lvs_s,
        LogEstimate = log_a,
        Estimate = a_est,
        ModelSE = a_mse,
        SandwichSE = a_sse,
        LogModelSE = lg_mse,
        LogSandwichSE = lg_sse,
        ObsCount = as.numeric(prep$facet_nobs[[sf]][lvs_s]),
        Formula = prep$slope_type,
        stringsAsFactors = FALSE
      )
    }
    slopes_df <- do.call(rbind, sl_rows)
    rownames(slopes_df) <- NULL
  }

  # 3. Variance & population table
  v_idx <- c(lay$idx_mu, lay$idx_vth, lay$idx_v1, lay$idx_v2)
  v_terms <- c(
    "PopulationMean",
    "PersonVariance",
    paste0("TestletVariance:", prep$testlet_cols[1L]),
    if (prep$has_t2) paste0("TestletVariance:", paste(prep$testlet_cols, collapse = ":"))
  )
  v_bounds <- c(
    FALSE,
    sol$checks$PersonVarianceBoundary,
    sol$checks$Testlet1VarianceBoundary,
    if (prep$has_t2) sol$checks$Testlet2VarianceBoundary
  )
  variance_df <- data.frame(
    Component = v_terms,
    Estimate = par[v_idx],
    SD = c(NA_real_, sqrt(pmax(0, par[v_idx[-1L]]))),
    ModelSE = if (ready) sqrt(pmax(0, diag(Vm)[v_idx])) else rep(NA_real_, length(v_idx)),
    SandwichSE = if (ready) sqrt(pmax(0, diag(Vs)[v_idx])) else rep(NA_real_, length(v_idx)),
    AtBoundary = v_bounds,
    stringsAsFactors = FALSE
  )
  variance_df$ModelSE[variance_df$AtBoundary] <- NA_real_
  variance_df$SandwichSE[variance_df$AtBoundary] <- NA_real_

  # 4. Person EAP and posterior SD
  eap_v <- if (ready || unobs_only_point) as.double(ev$person_eap) else rep(NA_real_, length(prep$persons))
  psd_v <- if (ready) as.double(ev$person_psd) else rep(NA_real_, length(prep$persons))
  eap_rel <- if (ready && length(eap_v) > 1L && all(is.finite(eap_v))) {
    ve <- stats::var(eap_v)
    vp <- mean(psd_v^2)
    if (ve + vp > 0) ve / (ve + vp) else NA_real_
  } else NA_real_

  person_df <- data.frame(
    Person = prep$persons,
    ObsCount = prep$person_nobs,
    Estimate = eap_v,
    SD = psd_v,
    Lower = if (ready) eap_v - stats::qnorm(0.975) * psd_v else rep(NA_real_, length(prep$persons)),
    Upper = if (ready) eap_v + stats::qnorm(0.975) * psd_v else rep(NA_real_, length(prep$persons)),
    stringsAsFactors = FALSE
  )

  n_free <- as.integer(sol$n_free_par)
  ll_val <- as.double(ev$loglik)
  n_p <- length(prep$persons)
  aic_val <- -2 * ll_val + 2 * n_free
  bic_val <- -2 * ll_val + log(n_p) * n_free

  out <- structure(
    list(
      model = prep$model,
      method = "MML_testlet",
      step_facet = prep$step_facet,
      slope_facet = prep$slope_facet,
      slope_type = prep$slope_type,
      testlet = prep$testlet_cols,
      block_design = prep$block_design,
      converged = sol$checks$ConvergenceCode == 0L || sol$checks$MaxProjectedGradient < 1e-4,
      iterations = sol$checks$Iterations,
      loglik = ll_val,
      aic = aic_val,
      bic = bic_val,
      n_obs = sum(prep$w_vec > 0),
      n_person = n_p,
      n_free_par = n_free,
      rating_min = prep$rating_min,
      rating_max = prep$rating_max,
      population_mean = par[lay$idx_mu],
      person_variance = par[lay$idx_vth],
      testlet_variance = stats::setNames(
        par[c(lay$idx_v1, lay$idx_v2)],
        c(prep$testlet_cols[1L], if (prep$has_t2) paste(prep$testlet_cols, collapse = ":"))
      ),
      eap_reliability = eap_rel,
      person = person_df,
      facets = facets_df,
      interactions = interactions_df,
      steps = steps_df,
      slopes = slopes_df,
      variance_components = variance_df,
      group_anchors = prep$group_anchors,
      covariance_model = cov_mod_list,
      covariance_sandwich = cov_sw_list,
      interaction_covariance_model = int_cov_mod,
      interaction_covariance_sandwich = int_cov_sw,
      slope_covariance_model = slope_cov_mod,
      slope_covariance_sandwich = slope_cov_sw,
      vcov_free_model = Vm,
      vcov_free_sandwich = Vs,
      parameters_free = par,
      layout = lay,
      checks = sol$checks,
      quadrature = sol$quadrature,
      eval_quadrature = sol$eval_quadrature,
      connectivity = prep$connectivity,
      fixed_spec = list(
        fixed_population_mean = !is.null(sol$fixed_population_mean),
        fixed_person_variance = !is.null(sol$fixed_person_variance),
        fixed_testlet1_variance = !is.null(sol$fixed_testlet1_variance),
        fixed_testlet2_variance = if (prep$has_t2) !is.null(sol$fixed_testlet2_variance) else TRUE
      ),
      readiness = list(
        ready = ready,
        status = if (ready) "ready" else "review_required",
        reason_codes = reason_codes
      ),
      near_boundary = .testlet_near_boundary_elements(prep, facets_df),
      prep = prep[c("input_rows", "retained_data", "kept_rows", "duplicate_rows", "repeated_ratings",
                    "nonunit_weights", "has_unmatched_anchor", "w_vec",
                    "person_col", "testlet_cols", "facets", "score_col", "weight_col",
                    "model", "step_facet", "slope_facet", "slope_type", "step_owners", "score_levels",
                    "rating_min", "rating_max", "K", "step_basis", "persons", "facet_levels",
                    "anchor_map", "facet_signs", "offset_list", "fixed_levels_map", "group_anchors",
                    "group_anchored_levels", "interaction_meta", "interaction_policy",
                    "basis", "has_t2", "within_person_rank_checked",
                    "unobserved_categories_by_group")],
      step_mat = ev$step_mat,
      elapsed_sec = elapsed_sec
    ),
    class = "mfrm_testlet"
  )

  if (!is.null(prep$rating_levels)) out$rating_levels <- out$prep$rating_levels <- prep$rating_levels
  # Preserve the 0.4.3 person table unless the caller opts out.
  if (include_fair && ready) {
    fm <- .testlet_fair_scores(out)
    out$person$FairM <- fm$Estimate
    out$person$FairLower <- fm$Lower
    out$person$FairUpper <- fm$Upper
  } else if (include_fair && unobs_only_point) {
    fm <- .testlet_fair_scores_eval(
      object = out,
      persons = out$prep$persons,
      th_eap = out$person$Estimate,
      th_psd = rep(0.0, nrow(out$person)),
      obs_count = NULL,
      reference_plan = NULL,
      ci_level = 0.95,
      gh_order = 21L,
      allow_point = TRUE
    )
    out$person$FairM <- fm$PlugIn
    out$person$FairLower <- out$person$FairUpper <- NA_real_
  } else if (include_fair) {
    out$person$FairM <- out$person$FairLower <- out$person$FairUpper <- NA_real_
  }
  .mfrm_check_facet_sandwich(out, prep)
}

.testlet_fair_scores_eval <- function(object,
                                      persons,
                                      th_eap,
                                      th_psd,
                                      obs_count = NULL,
                                      reference_plan = NULL,
                                      ci_level = 0.95,
                                      gh_order = 21L,
                                      allow_point = FALSE) {
  .mfrm_validate_interval_level(ci_level)
  pr <- object$prep
  if (!isTRUE(object$readiness$ready) && !isTRUE(allow_point)) {
    out <- data.frame(
      Person = persons,
      Estimate = rep(NA_real_, length(persons)),
      PlugIn = rep(NA_real_, length(persons)),
      Lower = rep(NA_real_, length(persons)),
      Upper = rep(NA_real_, length(persons)),
      stringsAsFactors = FALSE
    )
    if (!is.null(obs_count)) {
      out <- cbind(out["Person"], ObsCount = as.numeric(obs_count), out[setdiff(names(out), "Person")])
    }
    return(out)
  }
  # Expected rubric score on a common reference context,
  # marginalized over new testlet realization u + h ~ N(0, v1 + v2)
  v_tot_testlet <- sum(pmax(0, object$testlet_variance))
  gh <- .testlet_gauss_hermite(gh_order)
  K <- pr$K
  k_seq <- as.double(0:K)
  s_vals <- .mfrm_rating_values(pr)
  n_sg <- nrow(object$step_mat)

  if (is.null(reference_plan)) {
    # Neutralize the mean of each facet (and interaction), matching .mfrm_person_fair_curve().
    base_shift <- 0.0
    for (f in pr$facets) {
      vals <- object$facets$Estimate[object$facets$Facet == f]
      vals <- vals[is.finite(vals)]
      if (length(vals)) {
        sf_dir <- if (!is.null(pr$facet_signs)) -as.double(pr$facet_signs[[f]]) else 1.0
        base_shift <- base_shift + sf_dir * mean(vals)
      }
    }
    if (length(pr$interaction_meta) > 0L && is.data.frame(object$interactions)) {
      for (im in pr$interaction_meta) {
        vals <- object$interactions$Estimate[object$interactions$Interaction == im$name]
        vals <- vals[is.finite(vals)]
        if (length(vals)) {
          dir_int <- if (!is.null(pr$facet_signs)) -as.double(pr$facet_signs[[im$facet_a]]) else 1.0
          base_shift <- base_shift + dir_int * mean(vals)
        }
      }
    }
    ref_shifts <- rep(base_shift, n_sg)
    ref_sg <- seq_len(n_sg)
    ref_alpha <- rep(1.0, n_sg)
    ref_w <- rep(1 / n_sg, n_sg)
  } else {
    plan <- .mfrm_validate_reference_plan(reference_plan, pr$facets, pr$facet_levels)
    cells <- .testlet_cell_parameters(object, plan, "`reference_plan`")
    ref_w <- plan$NormalizedWeight
    ref_shifts <- cells$row_off
    ref_sg <- cells$row_sg0 + 1L
    ref_alpha <- exp(cells$row_log_a)
  }

  cum_list <- lapply(seq_len(n_sg), function(g) c(0.0, cumsum(object$step_mat[g, ])))
  ability_only <- identical(pr$slope_type, "ability_only")

  n <- length(th_eap)
  eval_curve <- function(theta_vec) {
    n_t <- length(theta_vec)
    acc <- numeric(n_t)
    sd_u <- sqrt(v_tot_testlet)
    q_use <- if (v_tot_testlet > 0) seq_along(gh$nodes) else 1L
    w_use <- if (v_tot_testlet > 0) gh$weights else 1.0
    for (j in seq_along(ref_w)) {
      cs <- cum_list[[ref_sg[j]]]
      sh <- ref_shifts[j]
      aj <- ref_alpha[j]
      cs_mat <- matrix(cs, nrow = n_t, ncol = K + 1L, byrow = TRUE)
      cell_acc <- numeric(n_t)
      for (qi in q_use) {
        u_off <- if (v_tot_testlet > 0) sd_u * gh$nodes[qi] else 0.0
        if (ability_only) {
          eta <- aj * (theta_vec + u_off) - sh
          logits <- tcrossprod(eta, k_seq) - cs_mat
        } else {
          eta <- (theta_vec + u_off) - sh
          logits <- aj * (tcrossprod(eta, k_seq) - cs_mat)
        }
        mx <- row_max_fast(logits)
        ex <- exp(logits - mx)
        p <- ex / rowSums(ex)
        # Preserve the size and row order of each per-node BLAS product.
        if (n_t == n) {
          e <- as.double(p %*% s_vals)
        } else {
          e <- numeric(n_t)
          for (start in seq.int(1L, n_t, by = n)) {
            rows <- start:(start + n - 1L)
            e[rows] <- p[rows, , drop = FALSE] %*% s_vals
          }
        }
        cell_acc <- cell_acc + w_use[qi] * e
      }
      acc <- acc + ref_w[j] * cell_acc
    }
    acc
  }

  z_lv <- stats::qnorm((1 + ci_level) / 2)
  plugin_f <- eval_curve(th_eap)
  post_f <- numeric(n)
  # Integrate independent ability nodes in columns. Limit extra storage
  # for large rosters, keeping the same accumulation order within each row.
  nodes <- gh$nodes
  batch <- if (n) max(1L, floor(32768 / ((K + 1) * n))) else 1L
  for (first in seq.int(1L, length(nodes), by = batch)) {
    idx <- first:min(length(nodes), first + batch - 1L)
    theta <- th_eap + tcrossprod(th_psd, nodes[idx])
    scores <- matrix(eval_curve(as.double(theta)), nrow = n, ncol = length(idx))
    for (j in seq_along(idx)) post_f <- post_f + gh$weights[idx[j]] * scores[, j]
  }
  lo_f <- eval_curve(th_eap - z_lv * th_psd)
  hi_f <- eval_curve(th_eap + z_lv * th_psd)

  out <- data.frame(
    Person = persons,
    Estimate = post_f,
    PlugIn = plugin_f,
    Lower = pmin(lo_f, hi_f),
    Upper = pmax(lo_f, hi_f),
    stringsAsFactors = FALSE
  )
  hold <- object$readiness$person_record_hold
  if (!is.null(hold)) {
    out$Lower <- out$Upper <- NA_real_
    out$InferenceReason <- hold
  }
  if (!is.null(obs_count)) {
    out <- cbind(out["Person"], ObsCount = as.numeric(obs_count), out[setdiff(names(out), "Person")])
  }
  out
}

.testlet_fair_scores <- function(object, reference_plan = NULL, ci_level = 0.95, gh_order = 21L) {
  sd <- object$person$SD
  if (isTRUE(object$readiness$ready) && !is.null(object$readiness$person_record_hold)) {
    pr <- object$prep
    sd <- .testlet_eval_frozen_df(object, pr$retained_data, pr$w_vec, pr$persons)$person_psd
  }
  .testlet_fair_scores_eval(
    object = object,
    persons = object$prep$persons,
    th_eap = object$person$Estimate,
    th_psd = sd,
    obs_count = NULL,
    reference_plan = reference_plan,
    ci_level = ci_level,
    gh_order = gh_order
  )
}

# Numerical profile-likelihood confidence intervals for population mean and variance components.
.testlet_profile_variance_ci <- function(object, level = 0.95) {
  tb <- object$variance_components
  n_rows <- nrow(tb)
  fields <- c("fixed_population_mean", "fixed_person_variance",
              "fixed_testlet1_variance", "fixed_testlet2_variance")
  fixed <- vapply(fields[seq_len(n_rows)], function(k) isTRUE(object$fixed_spec[[k]]),
                  logical(1), USE.NAMES = FALSE)
  variance <- tb$Component != "PopulationMean"
  upper_cap <- variance & !fixed & is.finite(tb$Estimate) & .testlet_at_cap(tb$Estimate)
  non_bnd_reasons <- setdiff(object$readiness$reason_codes %||% character(0), "person_variance_at_boundary")
  withheld <- length(non_bnd_reasons) > 0L

  lo <- rep(NA_real_, n_rows)
  hi <- rep(NA_real_, n_rows)
  status <- rep(if (withheld) "Inference withheld" else "Profile unavailable", n_rows)
  status[fixed] <- "Fixed by constraint"
  if (withheld) {
    return(data.frame(
      Component = tb$Component, Estimate = tb$Estimate, SE = rep(NA_real_, n_rows),
      Lower = lo, Upper = hi,
      AtBoundary = tb$AtBoundary, ConfidenceLevel = level, SEType = "profile",
      Fixed = fixed, AtUpperBound = upper_cap, Interval = rep(FALSE, n_rows), Status = status,
      stringsAsFactors = FALSE
    ))
  }

  prep <- .testlet_rebuild_prep(object)
  lay <- object$layout %||% .testlet_param_layout(prep)
  par_hat <- as.double(object$parameters_free)
  rule <- .testlet_rules()
  eq <- object$eval_quadrature %||% object$quadrature
  eval_rules <- list(
    q0 = rule(unname(eq["ability"])),
    q1 = rule(unname(eq["testlet1"])),
    q2 = rule(if (prep$has_t2) unname(eq["testlet2"]) else 3L)
  )
  ll_hat <- .testlet_eval_objective(prep, lay, par_hat, eval_rules, gradient = FALSE)$loglik
  ll_target <- ll_hat - 0.5 * stats::qchisq(level, df = 1)

  loc_max <- 20.0
  slope_max <- 5.0
  lower_all <- rep(-loc_max, lay$n_par)
  upper_all <- rep( loc_max, lay$n_par)
  if (lay$ng > 0L) {
    lower_all[lay$idx_gamma] <- -slope_max
    upper_all[lay$idx_gamma] <-  slope_max
  }
  var_indices <- c(lay$idx_v1, lay$idx_v2, lay$idx_vth)
  lower_all[var_indices] <- 0.0
  upper_all[var_indices] <- .testlet_variance_cap

  row_idx <- c(lay$idx_mu, lay$idx_vth, lay$idx_v1, lay$idx_v2)
  fixed_base <- row_idx[fixed]

  axis_idx <- c(lay$idx_vth, lay$idx_v1, lay$idx_v2)
  make_prof_fn <- function(idx_k) {
    free_idx <- setdiff(seq_len(lay$n_par), unique(c(fixed_base, idx_k)))
    last_par <- par_hat
    grid <- eval_rules
    center <- ll_hat
    last_value <- ll_hat
    # A constrained point may have a positive variance on an axis which
    # collapsed at the MLE. Check each active axis after optimization.
    solve_point <- function(p0) {
      evaluate <- function(z, rules) {
        .testlet_eval_objective(prep, lay, z, rules, gradient = length(free_idx) > 0L, scores = FALSE)
      }
      best <- p0
      interior <- FALSE
      if (length(free_idx)) {
        # Use the same tail trimming as extra-start optimization. Always
        # check the constrained solution and its gradient with all nodes.
        work <- lapply(grid, function(q) {
          keep <- abs(q$nodes) <= 9
          list(nodes = q$nodes[keep], weights = q$weights[keep])
        })
        last_x <- NULL
        last_ev <- NULL
        eval_c <- function(x) {
          if (!identical(last_x, x)) {
            z <- p0
            z[free_idx] <- x
            last_ev <<- evaluate(z, work)
            last_x <<- x + 0.0
          }
          last_ev
        }
        opt <- tryCatch(
          stats::optim(
            p0[free_idx],
            fn = function(x) -eval_c(x)$loglik,
            gr = function(x) -eval_c(x)$gradient_free[free_idx],
            method = "L-BFGS-B",
            lower = lower_all[free_idx],
            upper = upper_all[free_idx],
            control = list(maxit = 120L, factr = 10, pgtol = 1e-6)
          ),
          error = function(e) NULL
        )
        if (is.null(opt) || !is.finite(opt$value)) return(NULL)
        best[free_idx] <- opt$par
        fit <- evaluate(best, grid)
        # Variance zero is admissible. A location or variance at its
        # artificial search limit cannot certify the profile likelihood.
        bounds <- opt$par >= upper_all[free_idx] - 1e-5 |
          (opt$par <= lower_all[free_idx] + 1e-5 & !free_idx %in% var_indices)
        g <- fit$gradient_free[free_idx]
        at_zero <- opt$par == 0 & free_idx %in% var_indices
        g[at_zero] <- pmax(0, g[at_zero])
        pg <- max(abs(g))
        if (any(bounds) || !is.finite(pg) || pg >= 5e-4 ||
            (opt$convergence != 0L && pg >= 1e-4)) return(NULL)
        interior <- opt$convergence == 0L && pg <= 1e-6 &&
          all(best[var_indices] > 1e-5 & !.testlet_at_cap(best[var_indices]))
      } else {
        fit <- evaluate(best, grid)
      }
      if (!is.finite(fit$loglik)) return(NULL)
      next_grid <- grid
      unresolved <- FALSE
      for (j in which(best[axis_idx] > 0)) {
        n <- length(grid[[j]]$nodes)
        check <- grid
        check[[j]] <- rule(if (n == 243L) 242L else min(243L, 2L * n + 1L))
        trial <- evaluate(best, check)
        delta <- abs(trial$loglik - fit$loglik)
        grad <- if (length(free_idx)) max(abs(trial$gradient_free[free_idx] -
                                              fit$gradient_free[free_idx])) else 0
        if (!is.finite(delta) || delta >= 1e-5 || !is.finite(grad) || grad >= 1e-4) {
          if (n < 243L) next_grid[[j]] <- check[[j]] else unresolved <- TRUE
        }
      }
      list(par = best, ll = fit$loglik, grid = next_grid,
           unresolved = unresolved, interior = interior)
    }
    function(val) {
      if (val == par_hat[idx_k]) return(ll_hat)
      if (val == last_par[idx_k]) return(last_value)
      p0 <- last_par
      p0[idx_k] <- val
      repeat {
        point <- solve_point(p0)
        if (is.null(point)) {
          failure <<- "Profile optimization failed"
          return(NA_real_)
        }
        if (identical(grid, point$grid)) break
        grid <<- point$grid
        center <<- .testlet_eval_objective(prep, lay, par_hat, grid, gradient = FALSE)$loglik
        p0 <- point$par
      }
      if (point$unresolved || !is.finite(center) || abs(center - ll_hat) >= 1e-4) {
        failure <<- "Profile quadrature unresolved"
        return(NA_real_)
      }
      verified_grid <<- if (point$interior) grid
      last_par <<- point$par
      # Compare the two log likelihoods on the same refined grid.
      last_value <<- (point$ll - center) + ll_hat
      last_value
    }
  }

  for (k in seq_len(n_rows)) {
    if (fixed[k]) next
    idx_k <- row_idx[k]
    est_k <- tb$Estimate[k]
    if (!is.finite(est_k)) next
    se_k <- tb$ModelSE[k]
    failure <- verified_grid <- NULL
    prof_ll <- make_prof_fn(idx_k)
    f_root <- function(v) if (is.null(failure)) prof_ll(v) - ll_target else NA_real_

    if (variance[k]) {
      # Lower bound (clamped cleanly at 0 when boundary is within the profile set)
      if (est_k <= 0.0) {
        lo[k] <- 0.0
      } else {
        f0 <- f_root(0.0)
        if (is.finite(f0) && f0 >= 0.0) {
          lo[k] <- 0.0
        } else if (is.finite(f0)) {
          ur_lo <- tryCatch(stats::uniroot(f_root, c(0.0, est_k), tol = 1e-4, maxiter = 60L), error = function(e) NULL)
          if (!is.null(ur_lo)) lo[k] <- max(0.0, ur_lo$root)
        }
      }
      # Upper bound (step up to .testlet_variance_cap)
      step_init <- max(0.3, 2 * max(se_k, 0.15, na.rm = TRUE))
      prev_grid <- prev_f <- NULL
      prev_v <- est_k
      hi_try <- min(.testlet_variance_cap, est_k + step_init)
      found_hi <- FALSE
      for (iter in seq_len(8L)) {
        if (hi_try <= prev_v) break
        fh <- f_root(hi_try)
        if (is.finite(fh) && fh < 0.0) {
          # uniroot otherwise optimizes both endpoints again from a different
          # starting point. Reuse only fully converged interior solutions on
          # the same verified grid, away from the likelihood tolerance.
          ur_hi <- tryCatch({
            if (isTRUE(object$readiness$ready) && !isTRUE(tb$AtBoundary[k]) &&
                !is.null(prev_grid) && identical(verified_grid, prev_grid) &&
                prev_f > 1e-4 && fh < -1e-4) {
              stats::uniroot(f_root, c(prev_v, hi_try), f.lower = prev_f, f.upper = fh,
                             tol = 1e-4, maxiter = 60L)
            } else {
              stats::uniroot(f_root, c(prev_v, hi_try), tol = 1e-4, maxiter = 60L)
            }
          }, error = function(e) NULL)
          if (!is.null(ur_hi)) {
            hi[k] <- ur_hi$root
            found_hi <- TRUE
          }
          break
        }
        if (hi_try >= .testlet_variance_cap) break
        prev_grid <- if (is.finite(fh)) verified_grid
        prev_f <- fh
        prev_v <- hi_try
        hi_try <- min(.testlet_variance_cap, est_k + 2.0 * (hi_try - est_k))
      }
      if (is.finite(lo[k]) && is.finite(hi[k])) {
        status[k] <- if (isTRUE(tb$AtBoundary[k]) || lo[k] == 0.0 && est_k == 0.0) "Profile boundary" else "Profile estimated"
      } else if (!found_hi && hi_try >= .testlet_variance_cap) {
        status[k] <- "Profile upper bound at search cap"
      } else if (upper_cap[k]) {
        status[k] <- "Search upper bound"
      }
    } else {
      # PopulationMean (two-sided unbounded logit scale)
      step_init <- max(0.25, 2 * max(se_k, 0.15, na.rm = TRUE))
      prev_l <- est_k; lo_try <- max(-loc_max, est_k - step_init)
      for (iter in seq_len(8L)) {
        if (lo_try >= prev_l) break
        fl <- f_root(lo_try)
        if (is.finite(fl) && fl < 0.0) {
          ur_l <- tryCatch(stats::uniroot(f_root, c(lo_try, prev_l), tol = 1e-4, maxiter = 60L), error = function(e) NULL)
          if (!is.null(ur_l)) lo[k] <- ur_l$root
          break
        }
        if (lo_try <= -loc_max) break
        prev_l <- lo_try; lo_try <- max(-loc_max, est_k - 2.0 * (est_k - lo_try))
      }
      prev_h <- est_k; hi_try <- min(loc_max, est_k + step_init)
      for (iter in seq_len(8L)) {
        if (hi_try <= prev_h) break
        fh <- f_root(hi_try)
        if (is.finite(fh) && fh < 0.0) {
          ur_h <- tryCatch(stats::uniroot(f_root, c(prev_h, hi_try), tol = 1e-4, maxiter = 60L), error = function(e) NULL)
          if (!is.null(ur_h)) hi[k] <- ur_h$root
          break
        }
        if (hi_try >= loc_max) break
        prev_h <- hi_try; hi_try <- min(loc_max, est_k + 2.0 * (hi_try - est_k))
      }
      if (is.finite(lo[k]) && is.finite(hi[k])) status[k] <- "Profile estimated"
    }
    if (!is.null(failure)) status[k] <- failure
  }
  available <- status %in% c("Profile estimated", "Profile boundary")
  lo[!available] <- NA_real_
  hi[!available] <- NA_real_
  data.frame(
    Component = tb$Component, Estimate = tb$Estimate, SE = rep(NA_real_, n_rows),
    Lower = lo, Upper = hi,
    AtBoundary = tb$AtBoundary, ConfidenceLevel = level, SEType = "profile",
    Fixed = fixed, AtUpperBound = upper_cap, Interval = available, Status = status,
    stringsAsFactors = FALSE
  )
}

