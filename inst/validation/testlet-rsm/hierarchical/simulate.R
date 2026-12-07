# ==============================================================================
# Gate T3 Finite-Sample Simulation Runner & Summarizer
# Modes:
#   Rscript --vanilla inst/validation/testlet-rsm/hierarchical/simulate.R pilot
#   Rscript --vanilla inst/validation/testlet-rsm/hierarchical/simulate.R full [n_workers]
#   Rscript --vanilla inst/validation/testlet-rsm/hierarchical/summarize.R
# ==============================================================================

args <- commandArgs(trailingOnly = TRUE)
mode <- if (length(args) >= 1L) args[1L] else "pilot"
n_workers_arg <- if (length(args) >= 2L) as.integer(args[2L]) else 8L

suppressPackageStartupMessages({
  pkgload::load_all(".", quiet = TRUE)
  library(parallel)
})

out_dir <- Sys.getenv("MFRMR_TESTLET_OUTPUT", "validation-results/hierarchical-testlet")
ckpt_dir <- file.path(out_dir, Sys.getenv("MFRMR_T3_CHECKPOINTS", "checkpoints"))
dir.create(ckpt_dir, recursive = TRUE, showWarnings = FALSE)

# ------------------------------------------------------------------------------
# 1. Condition Grid Definition (24 total conditions: 16 in Study A, 8 in Study B)
# ------------------------------------------------------------------------------
conds_A <- expand.grid(
  study = "StudyA_1stage",
  model = c("RSM", "PCM"),
  design = c("complete", "weak"),
  true_v1 = c(0.00, 0.06, 0.31, 0.64),
  true_v2 = 0.00,
  KEEP.OUT.ATTRS = FALSE,
  stringsAsFactors = FALSE
)

v_pairs_B <- data.frame(
  true_v1 = c(0.00, 0.30, 0.00, 0.30),
  true_v2 = c(0.00, 0.00, 0.40, 0.40),
  stringsAsFactors = FALSE
)
conds_B_list <- list()
for (m in c("RSM", "PCM")) {
  for (r in seq_len(nrow(v_pairs_B))) {
    conds_B_list[[length(conds_B_list) + 1L]] <- data.frame(
      study = "StudyB_2stage",
      model = m,
      design = "crossed_3task_2rater",
      true_v1 = v_pairs_B$true_v1[r],
      true_v2 = v_pairs_B$true_v2[r],
      stringsAsFactors = FALSE
    )
  }
}
conds_B <- do.call(rbind, conds_B_list)
cond_grid <- rbind(conds_A, conds_B)
cond_grid$cond_idx <- seq_len(nrow(cond_grid))
cond_grid$cond_id <- sprintf(
  "C%02d_%s_%s_%s_v1_%03d_v2_%03d",
  cond_grid$cond_idx,
  ifelse(cond_grid$study == "StudyA_1stage", "1S", "2S"),
  cond_grid$model,
  cond_grid$design,
  as.integer(round(cond_grid$true_v1 * 100)),
  as.integer(round(cond_grid$true_v2 * 100))
)

# True generating parameters (strictly sum-to-zero on every facet and step group)
TRUE_MU <- 0.20
TRUE_VP <- 1.00
BETA_R4 <- c(R1 = 0.40, R2 = -0.40, R3 = 0.15, R4 = -0.15) # R1 - R2 = +0.80
BETA_C4 <- c(C1 = -0.45, C2 = -0.15, C3 = 0.15, C4 = 0.45)
BETA_T3 <- c(T1 = -0.25, T2 = 0.00, T3 = 0.25)
STEPS_RSM <- matrix(c(-1.00, 0.00, 1.00), nrow = 1L, dimnames = list("Common", NULL))
STEPS_PCM <- rbind(
  C1 = c(-1.10,  0.00, 1.10),
  C2 = c(-0.60, -0.10, 0.70),
  C3 = c(-1.30,  0.20, 1.10),
  C4 = c(-0.80,  0.00, 0.80)
)
stopifnot(
  abs(sum(BETA_R4)) < 1e-15,
  abs(sum(BETA_C4)) < 1e-15,
  abs(sum(BETA_T3)) < 1e-15,
  all(abs(rowSums(STEPS_RSM)) < 1e-15),
  all(abs(rowSums(STEPS_PCM)) < 1e-15)
)

# Compute exact true testlet-marginalized expected rubric score at mean facet origin (= 0)
true_fair_curve <- function(theta_vec, model, v_tot_true) {
  gh <- .testlet_gauss_hermite(31L)
  smat <- if (model == "RSM") STEPS_RSM else STEPS_PCM
  n_sg <- nrow(smat)
  K <- ncol(smat)
  s_vals <- 0:K
  sd_u <- sqrt(max(0.0, v_tot_true))
  q_idx <- if (sd_u > 0) seq_along(gh$nodes) else 1L
  w_use <- if (sd_u > 0) gh$weights else 1.0
  acc <- numeric(length(theta_vec))
  for (g in seq_len(n_sg)) {
    cs <- c(0.0, cumsum(smat[g, ]))
    g_acc <- numeric(length(theta_vec))
    for (qi in q_idx) {
      u_off <- if (sd_u > 0) sd_u * gh$nodes[qi] else 0.0
      eta <- theta_vec + u_off
      lg <- outer(eta, 0:K) - matrix(cs, length(theta_vec), K + 1L, byrow = TRUE)
      mx <- do.call(pmax, as.data.frame(lg))
      ex <- exp(lg - mx)
      g_acc <- g_acc + w_use[qi] * as.double((ex / rowSums(ex)) %*% s_vals)
    }
    acc <- acc + (1.0 / n_sg) * g_acc
  }
  acc
}

sample_polytomous <- function(eta, crit_vec, model) {
  smat <- if (model == "RSM") STEPS_RSM else STEPS_PCM
  K <- ncol(smat)
  y <- integer(length(eta))
  if (model == "RSM") {
    cs <- c(0.0, cumsum(smat[1L, ]))
    lg <- outer(eta, 0:K) - matrix(cs, length(eta), K + 1L, byrow = TRUE)
    pr <- exp(lg - apply(lg, 1L, max)); pr <- pr / rowSums(pr)
    y <- rowSums(stats::runif(length(eta)) > t(apply(pr, 1L, cumsum))[, seq_len(K)])
  } else {
    for (cr in rownames(smat)) {
      ix <- which(crit_vec == cr)
      cs <- c(0.0, cumsum(smat[cr, ]))
      lg <- outer(eta[ix], 0:K) - matrix(cs, length(ix), K + 1L, byrow = TRUE)
      pr <- exp(lg - apply(lg, 1L, max)); pr <- pr / rowSums(pr)
      y[ix] <- rowSums(stats::runif(length(ix)) > t(apply(pr, 1L, cumsum))[, seq_len(K)])
    }
  }
  as.integer(y)
}

generate_dataset <- function(cond_row, seed) {
  set.seed(seed)
  mod <- cond_row$model
  v1 <- cond_row$true_v1
  v2 <- cond_row$true_v2

  if (cond_row$study == "StudyA_1stage") {
    N_cal <- 120L
    N_new <- 120L
    p_cal <- sprintf("C%03d", seq_len(N_cal))
    p_new <- sprintf("N%03d", seq_len(N_new))
    th_cal <- stats::setNames(stats::rnorm(N_cal, TRUE_MU, sqrt(TRUE_VP)), p_cal)
    th_new <- stats::setNames(stats::rnorm(N_new, TRUE_MU, sqrt(TRUE_VP)), p_new)

    if (cond_row$design == "complete") {
      cal_roster <- expand.grid(Person = p_cal, Rater = names(BETA_R4), Criterion = names(BETA_C4),
                                KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
      new_full <- expand.grid(Person = p_new, Rater = names(BETA_R4), Criterion = names(BETA_C4),
                              KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
      held_rater <- "R4"
    } else {
      # Weak panel link: 18 shared examinees rated by all 4 raters; 51 only Panel A (R1,R2); 51 only Panel B (R3,R4)
      p_link <- p_cal[1:18]
      p_panA <- p_cal[19:69]
      p_panB <- p_cal[70:120]
      cal_roster <- rbind(
        expand.grid(Person = p_link, Rater = names(BETA_R4), Criterion = names(BETA_C4), KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE),
        expand.grid(Person = p_panA, Rater = c("R1", "R2"), Criterion = names(BETA_C4), KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE),
        expand.grid(Person = p_panB, Rater = c("R3", "R4"), Criterion = names(BETA_C4), KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
      )
      new_full <- expand.grid(Person = p_new, Rater = c("R1", "R2", "R3"), Criterion = names(BETA_C4),
                              KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
      held_rater <- "R3"
    }

    sim_1s <- function(roster, th_map) {
      pr_k <- paste(roster$Person, roster$Rater, sep = ":")
      uk <- unique(pr_k)
      u1 <- if (v1 > 0) stats::setNames(stats::rnorm(length(uk), 0, sqrt(v1)), uk) else stats::setNames(numeric(length(uk)), uk)
      eta <- th_map[roster$Person] + u1[pr_k] - BETA_R4[roster$Rater] - BETA_C4[roster$Criterion]
      roster$Score <- sample_polytomous(eta, roster$Criterion, mod)
      roster
    }
    cal_df <- sim_1s(cal_roster, th_cal)
    new_all_df <- sim_1s(new_full, th_new)
    new_obs_df <- new_all_df[new_all_df$Rater != held_rater, , drop = FALSE]
    new_held_df <- new_all_df[new_all_df$Rater == held_rater, , drop = FALSE]
  } else {
    # Study B: 2-stage Person -> Task -> Rater
    # 90 examinees, 3 tasks (T1, T2, T3), balanced 2-rater rotation per task across 4 raters:
    # T1 -> (R1, R2), T2 -> (R2, R3), T3 -> (R3, R4) plus second half T1 -> (R3, R4), T2 -> (R4, R1), T3 -> (R1, R2)
    N_cal <- 90L
    N_new <- 90L
    p_cal <- sprintf("C%03d", seq_len(N_cal))
    p_new <- sprintf("N%03d", seq_len(N_new))
    th_cal <- stats::setNames(stats::rnorm(N_cal, TRUE_MU, sqrt(TRUE_VP)), p_cal)
    th_new <- stats::setNames(stats::rnorm(N_new, TRUE_MU, sqrt(TRUE_VP)), p_new)

    make_2s_roster <- function(p_vec) {
      half <- length(p_vec) %/% 2L
      p_a <- p_vec[seq_len(half)]
      p_b <- p_vec[(half + 1L):length(p_vec)]
      blocks <- rbind(
        data.frame(Task = "T1", Rater = c("R1", "R2"), Set = "A", stringsAsFactors = FALSE),
        data.frame(Task = "T2", Rater = c("R2", "R3"), Set = "A", stringsAsFactors = FALSE),
        data.frame(Task = "T3", Rater = c("R3", "R4"), Set = "A", stringsAsFactors = FALSE),
        data.frame(Task = "T1", Rater = c("R3", "R4"), Set = "B", stringsAsFactors = FALSE),
        data.frame(Task = "T2", Rater = c("R4", "R1"), Set = "B", stringsAsFactors = FALSE),
        data.frame(Task = "T3", Rater = c("R1", "R2"), Set = "B", stringsAsFactors = FALSE)
      )
      ra <- merge(data.frame(Person = p_a, stringsAsFactors = FALSE), subset(blocks, Set == "A")[, c("Task", "Rater")])
      rb <- merge(data.frame(Person = p_b, stringsAsFactors = FALSE), subset(blocks, Set == "B")[, c("Task", "Rater")])
      r_tr <- rbind(ra, rb)
      out <- merge(r_tr, data.frame(Criterion = names(BETA_C4), stringsAsFactors = FALSE))
      out[order(out$Person, out$Task, out$Rater, out$Criterion), c("Person", "Task", "Rater", "Criterion")]
    }

    sim_2s <- function(roster, th_map) {
      pt_k <- paste(roster$Person, roster$Task, sep = ":")
      ptr_k <- paste(roster$Person, roster$Task, roster$Rater, sep = ":")
      upt <- unique(pt_k); uptr <- unique(ptr_k)
      u1 <- if (v1 > 0) stats::setNames(stats::rnorm(length(upt), 0, sqrt(v1)), upt) else stats::setNames(numeric(length(upt)), upt)
      u2 <- if (v2 > 0) stats::setNames(stats::rnorm(length(uptr), 0, sqrt(v2)), uptr) else stats::setNames(numeric(length(uptr)), uptr)
      eta <- th_map[roster$Person] + u1[pt_k] + u2[ptr_k] -
        BETA_T3[roster$Task] - BETA_R4[roster$Rater] - BETA_C4[roster$Criterion]
      roster$Score <- sample_polytomous(eta, roster$Criterion, mod)
      roster
    }
    cal_df <- sim_2s(make_2s_roster(p_cal), th_cal)
    new_all_df <- sim_2s(make_2s_roster(p_new), th_new)
    new_obs_df <- new_all_df[new_all_df$Task %in% c("T1", "T2"), , drop = FALSE]
    new_held_df <- new_all_df[new_all_df$Task == "T3", , drop = FALSE]
  }

  list(
    cal_df = cal_df,
    new_obs_df = new_obs_df,
    new_all_df = rbind(new_obs_df, new_held_df),
    th_cal = th_cal,
    th_new = th_new,
    fair_new_true = stats::setNames(true_fair_curve(unname(th_new), mod, v1 + v2), names(th_new))
  )
}

evaluate_one_fit <- function(fit, est_label, dat, cond_row, rep_id, seed, check_additive_parity = FALSE) {
  n_cal <- length(dat$th_cal)
  n_new <- length(dat$th_new)
  rdy <- isTRUE(fit$readiness$ready)
  reasons <- if (length(fit$readiness$reason_codes)) paste(fit$readiness$reason_codes, collapse = ";") else ""

  # Optional parity check on first replicate: additive_MML via fixed_testlet_variance = 0 vs fit_mfrm(..., method = "MML")
  parity_max_diff <- NA_real_
  if (check_additive_parity && rdy) {
    facs <- if (cond_row$study == "StudyA_1stage") c("Rater", "Criterion") else c("Task", "Rater", "Criterion")
    sf <- if (cond_row$model == "PCM") "Criterion" else NULL
    q_ord <- fit$eval_quadrature[["ability"]]
    f_ref <- fit_mfrm(dat$cal_df, person = "Person", facets = facs, score = "Score",
                      model = cond_row$model, step_facet = sf, method = "MML",
                      rating_min = 0L, rating_max = 3L,
                      control = list(quad_points = q_ord, mml_integration = "fixed"))
    c_ref_m <- mfrm_contrasts(f_ref, list(r12 = c(R1 = 1, R2 = -1)), facet = "Rater", se_type = "model")$estimates
    c_tst_m <- mfrm_contrasts(fit, list(r12 = c(R1 = 1, R2 = -1)), facet = "Rater", se_type = "model")$estimates
    parity_max_diff <- max(abs(c(fit$loglik - f_ref$loglik,
                                 c_tst_m$Estimate - c_ref_m$Estimate,
                                 c_tst_m$SE - c_ref_m$SE)))
    if (!is.finite(parity_max_diff) || parity_max_diff > 1e-4) {
      stop(sprintf("Additive parity check failed on %s: diff = %g", cond_row$cond_id, parity_max_diff))
    }
  }

  # 1. Rater contrast R1 - R2 (true = +0.80)
  cm <- mfrm_contrasts(fit, list(r12 = c(R1 = 1, R2 = -1)), facet = "Rater", se_type = "model")$estimates
  cs <- mfrm_contrasts(fit, list(r12 = c(R1 = 1, R2 = -1)), facet = "Rater", se_type = "sandwich")$estimates
  c_m_prov <- identical(cm$Status, "provided") && is.finite(cm$Lower) && is.finite(cm$Upper)
  c_s_prov <- identical(cs$Status, "provided") && is.finite(cs$Lower) && is.finite(cs$Upper)
  c_m_cov  <- if (c_m_prov) (cm$Lower <= 0.80 && 0.80 <= cm$Upper) else FALSE
  c_s_cov  <- if (c_s_prov) (cs$Lower <= 0.80 && 0.80 <= cs$Upper) else FALSE

  # 2. Calibration examinee ability intervals
  cal_prov <- 0L; cal_cov <- 0L; cal_w <- NA_real_; cal_rmse <- NA_real_
  if (rdy && is.data.frame(fit$person)) {
    p_df <- fit$person
    tr_c <- dat$th_cal[p_df$Person]
    ok_c <- is.finite(p_df$Lower) & is.finite(p_df$Upper) & is.finite(p_df$Estimate)
    cal_prov <- sum(ok_c)
    if (cal_prov > 0L) {
      cal_cov  <- sum(p_df$Lower[ok_c] <= tr_c[ok_c] & tr_c[ok_c] <= p_df$Upper[ok_c])
      cal_w    <- mean(p_df$Upper[ok_c] - p_df$Lower[ok_c])
      cal_rmse <- sqrt(mean((p_df$Estimate[ok_c] - tr_c[ok_c])^2))
    }
  }

  # 3. Newly scored examinees (theta intervals, fair_score intervals, and held-out block log-predictive score)
  new_th_prov <- 0L; new_th_cov <- 0L; new_th_w <- NA_real_; new_th_rmse <- NA_real_; new_th_bias <- NA_real_
  new_fr_prov <- 0L; new_fr_cov <- 0L; new_fr_w <- NA_real_; new_fr_rmse <- NA_real_
  mean_held_lp <- NA_real_

  if (rdy) {
    p_new <- predict(fit, newdata = dat$new_obs_df, type = "person")
    tr_n <- dat$th_new[p_new$Person]
    ok_n <- is.finite(p_new$Lower) & is.finite(p_new$Upper) & is.finite(p_new$Estimate)
    new_th_prov <- sum(ok_n)
    if (new_th_prov > 0L) {
      new_th_cov  <- sum(p_new$Lower[ok_n] <= tr_n[ok_n] & tr_n[ok_n] <= p_new$Upper[ok_n])
      new_th_w    <- mean(p_new$Upper[ok_n] - p_new$Lower[ok_n])
      new_th_rmse <- sqrt(mean((p_new$Estimate[ok_n] - tr_n[ok_n])^2))
      new_th_bias <- mean(p_new$Estimate[ok_n] - tr_n[ok_n])
    }

    f_new <- predict(fit, newdata = dat$new_obs_df, type = "fair_score")
    tr_f <- dat$fair_new_true[f_new$Person]
    ok_f <- is.finite(f_new$Lower) & is.finite(f_new$Upper) & is.finite(f_new$Estimate)
    new_fr_prov <- sum(ok_f)
    if (new_fr_prov > 0L) {
      new_fr_cov  <- sum(f_new$Lower[ok_f] <= tr_f[ok_f] & tr_f[ok_f] <= f_new$Upper[ok_f])
      new_fr_w    <- mean(f_new$Upper[ok_f] - f_new$Lower[ok_f])
      new_fr_rmse <- sqrt(mean((f_new$Estimate[ok_f] - tr_f[ok_f])^2))
    }

    # Exact conditional marginal log-predictive score on held-out block for unseen examinees:
    # log p(y_obs, y_held | psi_hat) - log p(y_obs | psi_hat)
    u_new_ids <- names(dat$th_new)
    lp_obs <- predict(fit, newdata = dat$new_obs_df, type = "log_predictive")
    lp_all <- predict(fit, newdata = dat$new_all_df, type = "log_predictive")
    m_o <- match(u_new_ids, lp_obs$Person)
    m_a <- match(u_new_ids, lp_all$Person)
    mean_held_lp <- mean(lp_all$LogPredictive[m_a] - lp_obs$LogPredictive[m_o])
  }

  # 4. Variance components & boundary tracking
  vc_tab <- fit$variance_components
  ci_vm <- if (rdy) confint(fit, parm = "variance", se_type = "model") else NULL
  ci_vs <- if (rdy) confint(fit, parm = "variance", se_type = "sandwich") else NULL

  get_vc_metrics <- function(comp_idx, true_val, is_fixed_design) {
    if (is.na(comp_idx) || comp_idx > nrow(vc_tab)) {
      return(list(est = NA_real_, bound = NA, m_prov = NA, m_cov = NA, s_prov = NA, s_cov = NA))
    }
    est_v <- vc_tab$Estimate[comp_idx]
    bnd_v <- isTRUE(vc_tab$AtBoundary[comp_idx])
    if (is_fixed_design) {
      return(list(est = est_v, bound = FALSE, m_prov = NA, m_cov = NA, s_prov = NA, s_cov = NA))
    }
    m_pr <- rdy && !bnd_v && !is.null(ci_vm) && is.finite(ci_vm$Lower[comp_idx]) && is.finite(ci_vm$Upper[comp_idx])
    s_pr <- rdy && !bnd_v && !is.null(ci_vs) && is.finite(ci_vs$Lower[comp_idx]) && is.finite(ci_vs$Upper[comp_idx])
    m_cv <- if (m_pr) (ci_vm$Lower[comp_idx] <= true_val && true_val <= ci_vm$Upper[comp_idx]) else FALSE
    s_cv <- if (s_pr) (ci_vs$Lower[comp_idx] <= true_val && true_val <= ci_vs$Upper[comp_idx]) else FALSE
    list(est = est_v, bound = bnd_v, m_prov = m_pr, m_cov = m_cv, s_prov = s_pr, s_cov = s_cv)
  }

  vp_m <- get_vc_metrics(2L, TRUE_VP, FALSE)
  v1_m <- get_vc_metrics(3L, cond_row$true_v1, isTRUE(fit$fixed_spec$fixed_testlet1_variance))
  v2_m <- get_vc_metrics(if (isTRUE(fit$prep$has_t2)) 4L else NA_integer_,
                         cond_row$true_v2, isTRUE(fit$fixed_spec$fixed_testlet2_variance))

  data.frame(
    cond_id = cond_row$cond_id,
    study = cond_row$study,
    model = cond_row$model,
    design = cond_row$design,
    true_v1 = cond_row$true_v1,
    true_v2 = cond_row$true_v2,
    rep = as.integer(rep_id),
    seed = as.integer(seed),
    estimator = est_label,
    converged = isTRUE(fit$converged),
    ready = rdy,
    reason_codes = reasons,
    loglik = if (is.finite(fit$loglik)) fit$loglik else NA_real_,
    aic = if (is.finite(fit$aic)) fit$aic else NA_real_,
    bic = if (is.finite(fit$bic)) fit$bic else NA_real_,
    elapsed_sec = fit$elapsed_sec %||% NA_real_,
    parity_max_diff = parity_max_diff,

    contrast_est = cm$Estimate,
    contrast_m_se = cm$SE,
    contrast_m_status = cm$Status,
    contrast_m_width = if (c_m_prov) (cm$Upper - cm$Lower) else NA_real_,
    contrast_m_prov = c_m_prov,
    contrast_m_cov = c_m_cov,
    contrast_s_se = cs$SE,
    contrast_s_status = cs$Status,
    contrast_s_width = if (c_s_prov) (cs$Upper - cs$Lower) else NA_real_,
    contrast_s_prov = c_s_prov,
    contrast_s_cov = c_s_cov,

    cal_n_sched = n_cal,
    cal_th_prov = cal_prov,
    cal_th_cov = cal_cov,
    cal_th_width = cal_w,
    cal_th_rmse = cal_rmse,

    new_n_sched = n_new,
    new_th_prov = new_th_prov,
    new_th_cov = new_th_cov,
    new_th_width = new_th_w,
    new_th_rmse = new_th_rmse,
    new_th_bias = new_th_bias,

    new_fr_prov = new_fr_prov,
    new_fr_cov = new_fr_cov,
    new_fr_width = new_fr_w,
    new_fr_rmse = new_fr_rmse,

    mean_held_lp = mean_held_lp,

    vp_est = vp_m$est, vp_bound = vp_m$bound, vp_m_prov = vp_m$m_prov, vp_m_cov = vp_m$m_cov, vp_s_prov = vp_m$s_prov, vp_s_cov = vp_m$s_cov,
    v1_est = v1_m$est, v1_bound = v1_m$bound, v1_m_prov = v1_m$m_prov, v1_m_cov = v1_m$m_cov, v1_s_prov = v1_m$s_prov, v1_s_cov = v1_m$s_cov,
    v2_est = v2_m$est, v2_bound = v2_m$bound, v2_m_prov = v2_m$m_prov, v2_m_cov = v2_m$m_cov, v2_s_prov = v2_m$s_prov, v2_s_cov = v2_m$s_cov,
    stringsAsFactors = FALSE
  )
}

run_chunk_reps <- function(cond_row, rep_vec) {
  n_chunk <- length(rep_vec)
  seeds <- 74100000L + cond_row$cond_idx * 10000L + as.integer(rep_vec)
  dats <- lapply(seeds, function(s) generate_dataset(cond_row, s))
  sf <- if (cond_row$model == "PCM") "Criterion" else NULL
  base_cal <- dats[[1L]]$cal_df
  id_cols <- setdiff(names(base_cal), "Score")
  for (k in seq_len(n_chunk)[-1L]) {
    if (!identical(dats[[k]]$cal_df[, id_cols, drop = FALSE], base_cal[, id_cols, drop = FALSE])) {
      stop("Roster mismatch across replicates in batch chunk.")
    }
  }
  smat <- do.call(cbind, lapply(dats, function(d) d$cal_df$Score))

  out_rows <- vector("list", n_chunk)
  if (cond_row$study == "StudyA_1stage") {
    bf_add <- mfrm_testlet_batch_fit(
      base_cal, score_matrix = smat, person = "Person", testlet = "Rater",
      facets = c("Rater", "Criterion"), score = "Score",
      model = cond_row$model, step_facet = sf,
      rating_min = 0L, rating_max = 3L, fixed_testlet_variance = 0,
      quad_points = 63L, inner_quad_points = 7L, verify_quadrature = TRUE
    )
    bf_1s <- mfrm_testlet_batch_fit(
      base_cal, score_matrix = smat, person = "Person", testlet = "Rater",
      facets = c("Rater", "Criterion"), score = "Score",
      model = cond_row$model, step_facet = sf,
      rating_min = 0L, rating_max = 3L,
      quad_points = 31L, inner_quad_points = 15L, verify_quadrature = TRUE
    )
    for (k in seq_len(n_chunk)) {
      r_id <- rep_vec[k]
      out_rows[[k]] <- rbind(
        evaluate_one_fit(bf_add[[k]], "additive_MML",   dats[[k]], cond_row, r_id, seeds[k], check_additive_parity = (r_id == 1L)),
        evaluate_one_fit(bf_1s[[k]],  "testlet_1stage", dats[[k]], cond_row, r_id, seeds[k], check_additive_parity = FALSE)
      )
    }
  } else {
    bf_add <- mfrm_testlet_batch_fit(
      base_cal, score_matrix = smat, person = "Person", testlet = c("Task", "Rater"),
      facets = c("Task", "Rater", "Criterion"), score = "Score",
      model = cond_row$model, step_facet = sf,
      rating_min = 0L, rating_max = 3L, fixed_testlet_variance = c(0, 0),
      quad_points = 63L, inner_quad_points = 7L, leaf_quad_points = 7L, verify_quadrature = TRUE
    )
    bf_1s <- mfrm_testlet_batch_fit(
      base_cal, score_matrix = smat, person = "Person", testlet = c("Task", "Rater"),
      facets = c("Task", "Rater", "Criterion"), score = "Score",
      model = cond_row$model, step_facet = sf,
      rating_min = 0L, rating_max = 3L, fixed_testlet_variance = c(NA, 0),
      quad_points = 31L, inner_quad_points = 15L, leaf_quad_points = 7L, verify_quadrature = TRUE
    )
    bf_2s <- mfrm_testlet_batch_fit(
      base_cal, score_matrix = smat, person = "Person", testlet = c("Task", "Rater"),
      facets = c("Task", "Rater", "Criterion"), score = "Score",
      model = cond_row$model, step_facet = sf,
      rating_min = 0L, rating_max = 3L,
      quad_points = 25L, inner_quad_points = 13L, leaf_quad_points = 11L,
      verify_quadrature = (cond_row$true_v1 == 0 || cond_row$true_v2 == 0)
    )
    for (k in seq_len(n_chunk)) {
      r_id <- rep_vec[k]
      out_rows[[k]] <- rbind(
        evaluate_one_fit(bf_add[[k]], "additive_MML",             dats[[k]], cond_row, r_id, seeds[k], check_additive_parity = (r_id == 1L)),
        evaluate_one_fit(bf_1s[[k]],  "testlet_1stage_Task",      dats[[k]], cond_row, r_id, seeds[k], check_additive_parity = FALSE),
        evaluate_one_fit(bf_2s[[k]],  "testlet_2stage_TaskRater", dats[[k]], cond_row, r_id, seeds[k], check_additive_parity = FALSE)
      )
    }
  }
  do.call(rbind, out_rows)
}

run_condition <- function(cond_row, target_reps, n_workers) {
  f_rds <- file.path(ckpt_dir, paste0(cond_row$cond_id, ".rds"))
  existing <- if (file.exists(f_rds)) readRDS(f_rds) else NULL
  done_reps <- if (!is.null(existing)) unique(existing$rep) else integer(0)
  todo_reps <- setdiff(seq_len(target_reps), done_reps)
  if (length(todo_reps) == 0L) {
    return(existing[existing$rep <= target_reps, , drop = FALSE])
  }
  stopifnot(length(n_workers) == 1L, is.finite(n_workers), n_workers >= 1L)
  nw <- min(as.integer(n_workers), length(todo_reps))
  combined <- existing
  expected <- if (cond_row$study == "StudyA_1stage") 2L else 3L

  save_results <- function(results) {
    ids <- as.integer(names(results))
    ok <- vapply(results, is.data.frame, logical(1))
    if (any(ok)) {
      batch <- do.call(rbind, results[ok])
      stopifnot(setequal(batch$rep, ids[ok]), all(table(batch$rep) == expected),
                !anyDuplicated(batch[c("rep", "estimator")]),
                !any(batch$rep %in% combined$rep))
      combined <<- rbind(combined, batch)
      combined <<- combined[order(combined$rep, combined$estimator), , drop = FALSE]
      tmp <- tempfile(tmpdir = ckpt_dir)
      saveRDS(combined, tmp)
      stopifnot(file.rename(tmp, f_rds))
      cat(sprintf("[%s] saved %d/%d independent replicates (rep %s)\n",
                  cond_row$cond_id, length(unique(combined$rep)), target_reps,
                  paste(ids[ok], collapse = ", ")))
      flush.console()
    }
    if (any(!ok)) {
      stop(sprintf("Worker failed in %s, replicate(s) %s: %s", cond_row$cond_id,
                   paste(ids[!ok], collapse = ", "), paste(results[!ok], collapse = "; ")))
    }
  }
  if (nw == 1L || .Platform$OS.type == "windows") {
    for (id in todo_reps) {
      save_results(stats::setNames(list(run_chunk_reps(cond_row, id)), id))
    }
  } else {
    # Slow fits must not prevent other independent seeds from starting.
    jobs <- list()
    on.exit({
      for (job in jobs) tools::pskill(job$pid)
      if (length(jobs)) parallel::mccollect(jobs)
    }, add = TRUE)
    cursor <- 1L
    while (cursor <= length(todo_reps) || length(jobs)) {
      while (cursor <= length(todo_reps) && length(jobs) < nw) {
        id <- todo_reps[cursor]
        jobs[[as.character(id)]] <- parallel::mcparallel(run_chunk_reps(cond_row, id),
                                                        name = as.character(id))
        cursor <- cursor + 1L
      }
      finished <- parallel::mccollect(jobs, wait = FALSE, timeout = 1)
      if (length(finished)) {
        jobs[names(finished)] <- NULL
        save_results(finished)
      }
    }
  }
  combined[combined$rep <= target_reps, , drop = FALSE]
}

if (mode == "pilot") {
  cat("=== Running Gate T3 2-replicate pilot across representative conditions ===\n")
  pilot_idx <- c(1L, 8L, 15L, 16L, 17L, 20L, 24L)
  t_start <- proc.time()[[3L]]
  pilot_dfs <- lapply(pilot_idx, function(ci) run_condition(cond_grid[ci, ], target_reps = 2L, n_workers = 2L))
  cat(sprintf("Pilot wall time for %d conditions x 2 reps: %.2fs\n",
              length(pilot_idx), proc.time()[[3L]] - t_start))
  p_all <- do.call(rbind, pilot_dfs)
  cat("Max additive parity diff against fit_mfrm(..., method = 'MML'):",
      max(p_all$parity_max_diff, na.rm = TRUE), "\n")
} else if (mode == "full") {
  target_R <- 200L
  cat(sprintf("=== Running Gate T3 full simulation: %d conditions x %d reps (%d workers) ===\n",
              nrow(cond_grid), target_R, n_workers_arg))
  t_start <- proc.time()[[3L]]
  for (ci in seq_len(nrow(cond_grid))) {
    run_condition(cond_grid[ci, ], target_reps = target_R, n_workers = n_workers_arg)
  }
  cat(sprintf("Full simulation completed in %.2fs!\n", proc.time()[[3L]] - t_start))
  cat("Completed checkpoints in", ckpt_dir, "\n")
} else {
  stop("Choose pilot or full. To summarize completed conditions run summarize.R.")
}
