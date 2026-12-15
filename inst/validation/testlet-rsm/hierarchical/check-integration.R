# ==============================================================================
# Independent Multi-Dimensional Quadrature, Degeneracy Parity, and
# External Free-Calibration Comparison Against TAM (1-Stage & 2-Stage RSM/PCM)
# ==============================================================================

suppressPackageStartupMessages({
  pkgload::load_all(".", quiet = TRUE)
  library(statmod)
  library(TAM)
})

out_dir <- Sys.getenv("MFRMR_TESTLET_OUTPUT", "validation-results/hierarchical-testlet")
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

cat("=== Part A: Fixed-parameter independent multi-dimensional integration ===\n")

# Unbalanced 2-stage dataset: 2 persons x 2 tasks x 2 raters x 2 criteria (31 rows, 3 categories 0..2)
d_small <- expand.grid(
  Person = c("p1", "p2"),
  Task = c("T1", "T2"),
  Rater = c("R1", "R2"),
  Criterion = c("C1", "C2"),
  KEEP.OUT.ATTRS = FALSE,
  stringsAsFactors = FALSE
)
d_small <- d_small[order(d_small$Person, d_small$Task, d_small$Rater, d_small$Criterion), ]
# Drop one row to exercise unequal sub-block sizes
d_small <- d_small[-nrow(d_small), ]
rownames(d_small) <- NULL
set.seed(20260410)
d_small$Score <- sample(0:2, nrow(d_small), replace = TRUE)

# Pure-R recursive Gauss-Hermite reference evaluator directly from raw rows (no C++ or CSR)
pure_r_person_eval <- function(df_p, mu, v_th, v_t1, v_t2, has_t2,
                               facet_locs, step_mat_named, model, step_facet,
                               q0, q1, q2) {
  nq0 <- if (v_th == 0) 1L else length(q0$nodes)
  ng1 <- if (v_t1 == 0) 1L else length(q1$nodes)
  ng2 <- if (!has_t2 || v_t2 == 0) 1L else length(q2$nodes)

  th_nodes <- if (v_th == 0) mu else mu + sqrt(v_th) * q0$nodes
  th_w     <- if (v_th == 0) 1.0 else q0$weights
  u1_nodes <- if (v_t1 == 0) 0.0 else sqrt(v_t1) * q1$nodes
  u1_w     <- if (v_t1 == 0) 1.0 else q1$weights
  u2_nodes <- if (!has_t2 || v_t2 == 0) 0.0 else sqrt(v_t2) * q2$nodes
  u2_w     <- if (!has_t2 || v_t2 == 0) 1.0 else q2$weights

  K <- ncol(step_mat_named)
  ll_q <- numeric(nq0)

  t1_groups <- split(df_p, df_p$Task_or_T1)
  for (qi in seq_len(nq0)) {
    th <- th_nodes[qi]
    ll_p_q <- 0.0
    for (df_t1 in t1_groups) {
      L_t1 <- 0.0
      t2_groups <- if (has_t2) split(df_t1, df_t1$T2_col) else list(df_t1)
      for (mi in seq_len(ng1)) {
        u1 <- u1_nodes[mi]
        prod_sub <- 1.0
        for (df_sub in t2_groups) {
          sum_r <- 0.0
          for (ri in seq_len(ng2)) {
            u2 <- u2_nodes[ri]
            p_rows <- 1.0
            for (row_i in seq_len(nrow(df_sub))) {
              sh <- 0.0
              for (fnm in names(facet_locs)) {
                sh <- sh + facet_locs[[fnm]][[df_sub[[fnm]][row_i]]]
              }
              sg_nm <- if (model == "PCM") df_sub[[step_facet]][row_i] else "Common"
              cs <- c(0.0, cumsum(step_mat_named[sg_nm, ]))
              eta <- (th + u1 + u2) - sh
              lw <- eta * (0:K) - cs
              pr <- exp(lw - max(lw))
              pr <- pr / sum(pr)
              p_rows <- p_rows * pr[df_sub$Score[row_i] + 1L]
            }
            sum_r <- sum_r + u2_w[ri] * p_rows
          }
          prod_sub <- prod_sub * sum_r
        }
        L_t1 <- L_t1 + u1_w[mi] * prod_sub
      }
      ll_p_q <- ll_p_q + log(L_t1)
    }
    ll_q[qi] <- ll_p_q
  }
  mx <- max(ll_q)
  unnorm <- th_w * exp(ll_q - mx)
  Z <- sum(unnorm)
  ll <- mx + log(Z)
  w_post <- unnorm / Z
  eap <- sum(w_post * th_nodes)
  psd <- sqrt(sum(w_post * (th_nodes - eap)^2))
  c(loglik = ll, eap = eap, psd = psd)
}

numerics_rows <- list()
q_rule0 <- .testlet_gauss_hermite(21L)
q_rule1 <- .testlet_gauss_hermite(15L)
q_rule2 <- .testlet_gauss_hermite(13L)
rules_ref <- list(q0 = q_rule0, q1 = q_rule1, q2 = q_rule2)

specs_partA <- list(
  list(name = "1stage_RSM", testlet = "Rater", model = "RSM", step_facet = NULL),
  list(name = "1stage_PCM", testlet = "Rater", model = "PCM", step_facet = "Criterion"),
  list(name = "2stage_RSM", testlet = c("Task", "Rater"), model = "RSM", step_facet = NULL),
  list(name = "2stage_PCM", testlet = c("Task", "Rater"), model = "PCM", step_facet = "Criterion")
)

var_cases_1s <- list(c(1.21, 0.0, 0.0), c(1.21, 0.49, 0.0), c(0.0, 0.49, 0.0))
var_cases_2s <- list(c(1.21, 0.0, 0.0), c(1.21, 0.49, 0.0), c(1.21, 0.0, 0.64),
                     c(1.21, 0.49, 0.64), c(0.0, 0.49, 0.64))

for (sp in specs_partA) {
  prep <- .testlet_prepare_data(
    d_small, person = "Person", testlet = sp$testlet,
    facets = c("Task", "Rater", "Criterion"), score = "Score",
    model = sp$model, step_facet = sp$step_facet
  )
  lay <- .testlet_param_layout(prep)
  vc_list <- if (prep$has_t2) var_cases_2s else var_cases_1s
  rules_sp <- list(
    q0 = q_rule0,
    q1 = q_rule1,
    q2 = if (prep$has_t2) q_rule2 else .testlet_gauss_hermite(3L)
  )

  for (vc in vc_list) {
    par_test <- numeric(lay$n_par)
    par_test[lay$idx_beta] <- seq(-0.35, 0.35, length.out = lay$nb)
    par_test[lay$idx_psi]  <- seq(-0.60, 0.50, length.out = lay$ns_free)
    par_test[lay$idx_mu]   <- 0.25
    par_test[lay$idx_vth]  <- vc[1L]
    par_test[lay$idx_v1]   <- vc[2L]
    if (prep$has_t2) par_test[lay$idx_v2] <- vc[3L]

    ev_cpp <- .testlet_eval_objective(prep, lay, par_test, rules_sp, gradient = TRUE)

    # Reconstruct facet locations and step matrix from par_test
    facet_locs <- list()
    col_at <- 0L
    for (f in prep$facets) {
      Bf <- prep$basis[[f]]
      ix <- col_at + seq_len(ncol(Bf))
      col_at <- col_at + ncol(Bf)
      facet_locs[[f]] <- stats::setNames(as.double(Bf %*% par_test[ix]), rownames(Bf))
    }
    step_mat_named <- ev_cpp$step_mat
    rownames(step_mat_named) <- prep$step_owners

    df_aug <- d_small
    df_aug$Task_or_T1 <- df_aug[[sp$testlet[1L]]]
    if (prep$has_t2) df_aug$T2_col <- df_aug[[sp$testlet[2L]]]

    ref_by_p <- vapply(prep$persons, function(pid) {
      pure_r_person_eval(
        df_aug[df_aug$Person == pid, , drop = FALSE],
        mu = par_test[lay$idx_mu], v_th = vc[1L], v_t1 = vc[2L], v_t2 = vc[3L],
        has_t2 = prep$has_t2, facet_locs = facet_locs, step_mat_named = step_mat_named,
        model = sp$model, step_facet = sp$step_facet,
        q0 = q_rule0, q1 = q_rule1, q2 = q_rule2
      )
    }, numeric(3))

    err_ll  <- max(abs(as.double(ev_cpp$person_loglik) - ref_by_p["loglik", ]))
    err_eap <- max(abs(as.double(ev_cpp$person_eap) - ref_by_p["eap", ]))
    err_psd <- max(abs(as.double(ev_cpp$person_psd) - ref_by_p["psd", ]))

    # Finite-difference gradient check (using 3-point forward difference at 0 variance boundaries)
    ll_fn <- function(z) .testlet_eval_objective(prep, lay, z, rules_sp, gradient = FALSE)$loglik
    var_idx <- c(lay$idx_v1, lay$idx_v2, lay$idx_vth)
    fd_grad <- vapply(seq_len(lay$n_par), function(i) {
      h <- 1e-5
      step_v <- numeric(lay$n_par)
      step_v[i] <- h
      if (i %in% var_idx && par_test[i] == 0.0) {
        (-3 * ll_fn(par_test) + 4 * ll_fn(par_test + step_v) - ll_fn(par_test + 2 * step_v)) / (2 * h)
      } else {
        (ll_fn(par_test + step_v) - ll_fn(par_test - step_v)) / (2 * h)
      }
    }, numeric(1))
    err_grad <- max(abs(ev_cpp$gradient_free - fd_grad))

    # Interior Hessian vs pure log-likelihood second finite differences (when all variances > 0)
    err_hess <- NA_real_
    if (vc[1L] > 0 && vc[2L] > 0 && (!prep$has_t2 || vc[3L] > 0)) {
      nf <- lay$n_par
      H_analytic_grad <- matrix(0.0, nf, nf)
      H_pure_ll <- matrix(0.0, nf, nf)
      h2 <- 1e-4
      f0 <- ll_fn(par_test)
      for (j in seq_len(nf)) {
        ej <- numeric(nf); ej[j] <- h2
        gp <- .testlet_eval_objective(prep, lay, par_test + ej, rules_sp, gradient = TRUE)$gradient_free
        gm <- .testlet_eval_objective(prep, lay, par_test - ej, rules_sp, gradient = TRUE)$gradient_free
        H_analytic_grad[, j] <- -(gp - gm) / (2 * h2)
        for (k in seq_len(j)) {
          ek <- numeric(nf); ek[k] <- h2
          if (j == k) {
            val <- -(ll_fn(par_test + ej) - 2 * f0 + ll_fn(par_test - ej)) / (h2^2)
          } else {
            val <- -(ll_fn(par_test + ej + ek) - ll_fn(par_test + ej - ek) -
                     ll_fn(par_test - ej + ek) + ll_fn(par_test - ej - ek)) / (4 * h2^2)
          }
          H_pure_ll[j, k] <- H_pure_ll[k, j] <- val
        }
      }
      H_analytic_grad <- 0.5 * (H_analytic_grad + t(H_analytic_grad))
      err_hess <- max(abs(H_analytic_grad - H_pure_ll))
    }

    stopifnot(err_ll < 1e-11, err_eap < 1e-11, err_psd < 1e-11, err_grad < 1e-7)
    if (!is.na(err_hess)) stopifnot(err_hess < 1e-4)

    numerics_rows[[length(numerics_rows) + 1L]] <- data.frame(
      Model = sp$name,
      VarTheta = vc[1L],
      VarT1 = vc[2L],
      VarT2 = if (prep$has_t2) vc[3L] else NA_real_,
      MaxPersonLogLikDiff = err_ll,
      MaxEAPDiff = err_eap,
      MaxPSDDiff = err_psd,
      MaxGradientDiff = err_grad,
      MaxHessianDiff = err_hess,
      stringsAsFactors = FALSE
    )
  }
}
numerics_df <- do.call(rbind, numerics_rows)
write.csv(numerics_df, file.path(out_dir, "fixed-integration.csv"), row.names = FALSE)
print(numerics_df, row.names = FALSE, digits = 4)

cat("\n=== Part B: Degeneracy parity (zero-variance -> fit_mfrm MML; 2-stage boundary -> 1-stage) ===\n")

set.seed(20260411)
P_deg <- 48L
d_deg <- expand.grid(
  Person = sprintf("P%02d", seq_len(P_deg)),
  Task = c("T1", "T2"),
  Rater = c("R1", "R2"),
  Criterion = c("C1", "C2", "C3"),
  KEEP.OUT.ATTRS = FALSE,
  stringsAsFactors = FALSE
)
th_d <- stats::setNames(stats::rnorm(P_deg, 0.15, 0.95), sprintf("P%02d", seq_len(P_deg)))
u_t_d <- stats::setNames(stats::rnorm(P_deg * 2L, 0, 0.55),
                         as.vector(outer(names(th_d), c("T1", "T2"), paste, sep = ":")))
u_tr_d <- stats::setNames(stats::rnorm(P_deg * 4L, 0, 0.65),
                          as.vector(outer(names(u_t_d), c("R1", "R2"), paste, sep = ":")))
bt_d <- c(T1 = -0.20, T2 = 0.20)
br_d <- c(R1 = 0.35, R2 = -0.35)
bc_d <- c(C1 = -0.30, C2 = 0.05, C3 = 0.25)
st_d <- list(C1 = c(-0.9, 0.0, 0.9), C2 = c(-0.5, -0.1, 0.6), C3 = c(-1.1, 0.2, 0.9))
eta_d <- th_d[d_deg$Person] + u_t_d[paste(d_deg$Person, d_deg$Task, sep = ":")] +
  u_tr_d[paste(d_deg$Person, d_deg$Task, d_deg$Rater, sep = ":")] -
  bt_d[d_deg$Task] - br_d[d_deg$Rater] - bc_d[d_deg$Criterion]
d_deg$Score <- integer(nrow(d_deg))
for (cr in names(st_d)) {
  ix <- which(d_deg$Criterion == cr)
  cs <- c(0, cumsum(st_d[[cr]]))
  lg <- outer(eta_d[ix], 0:3) - matrix(cs, length(ix), 4L, byrow = TRUE)
  pr <- exp(lg - apply(lg, 1L, max)); pr <- pr / rowSums(pr)
  d_deg$Score[ix] <- rowSums(stats::runif(length(ix)) > t(apply(pr, 1L, cumsum))[, 1:3])
}
d_deg$TaskRater <- paste(d_deg$Task, d_deg$Rater, sep = "_")

degen_rows <- list()
for (mod in c("RSM", "PCM")) {
  sf <- if (mod == "PCM") "Criterion" else NULL
  # 1. 2-stage (0, 0) vs fit_mfrm(..., method = "MML") on the verified additive grid
  f_add <- fit_mfrm(
    d_deg, person = "Person", facets = c("Task", "Rater", "Criterion"),
    score = "Score", model = mod, step_facet = sf, method = "MML",
    control = list(quad_points = 31L, mml_integration = "auto")
  )
  f_2s_00 <- fit_mfrm_testlet(
    d_deg, person = "Person", testlet = c("Task", "Rater"),
    facets = c("Task", "Rater", "Criterion"), score = "Score",
    model = mod, step_facet = sf, fixed_testlet_variance = c(0, 0),
    quad_points = tail(f_add$quadrature_check$orders, 1L), inner_quad_points = 11L, leaf_quad_points = 11L,
    verify_quadrature = TRUE
  )
  m_fac <- match(paste(f_2s_00$facets$Facet, f_2s_00$facets$Level),
                 paste(f_add$facets$Facet, f_add$facets$Level))
  m_per <- match(f_2s_00$person$Person, f_add$person$Person)
  degen_rows[[length(degen_rows) + 1L]] <- data.frame(
    Comparison = paste0("2stage_(0,0)_vs_fit_mfrm_MML_", mod),
    LogLikDiff = abs(f_2s_00$loglik - f_add$loglik),
    MaxFacetDiff = max(abs(f_2s_00$facets$Estimate - f_add$facets$Estimate[m_fac])),
    MaxStepDiff = max(abs(f_2s_00$steps$Estimate - f_add$steps$Estimate)),
    MaxModelSEDiff = max(abs(f_2s_00$facets$ModelSE - f_add$facets$ModelSE[m_fac])),
    MaxSandwichSEDiff = max(abs(f_2s_00$facets$SandwichSE - f_add$facets$SandwichSE[m_fac])),
    MaxEAPDiff = max(abs(f_2s_00$person$Estimate - f_add$person$EAP[m_per])),
    VarDiff = abs(f_2s_00$person_variance - f_add$population$variance),
    stringsAsFactors = FALSE
  )

  # 2. 2-stage (NA, 0) vs 1-stage testlet = "Task"
  f_2s_t0 <- fit_mfrm_testlet(
    d_deg, person = "Person", testlet = c("Task", "Rater"),
    facets = c("Task", "Rater", "Criterion"), score = "Score",
    model = mod, step_facet = sf, fixed_testlet_variance = c(NA, 0),
    quad_points = 25L, inner_quad_points = 15L, leaf_quad_points = 11L,
    verify_quadrature = TRUE
  )
  f_1s_t <- fit_mfrm_testlet(
    d_deg, person = "Person", testlet = "Task",
    facets = c("Task", "Rater", "Criterion"), score = "Score",
    model = mod, step_facet = sf,
    quad_points = 25L, inner_quad_points = 15L, verify_quadrature = TRUE
  )
  degen_rows[[length(degen_rows) + 1L]] <- data.frame(
    Comparison = paste0("2stage_(free,0)_vs_1stage_Task_", mod),
    LogLikDiff = abs(f_2s_t0$loglik - f_1s_t$loglik),
    MaxFacetDiff = max(abs(f_2s_t0$facets$Estimate - f_1s_t$facets$Estimate)),
    MaxStepDiff = max(abs(f_2s_t0$steps$Estimate - f_1s_t$steps$Estimate)),
    MaxModelSEDiff = max(abs(f_2s_t0$facets$ModelSE - f_1s_t$facets$ModelSE)),
    MaxSandwichSEDiff = max(abs(f_2s_t0$facets$SandwichSE - f_1s_t$facets$SandwichSE)),
    MaxEAPDiff = max(abs(f_2s_t0$person$Estimate - f_1s_t$person$Estimate)),
    VarDiff = abs(f_2s_t0$testlet_variance[[1L]] - f_1s_t$testlet_variance[[1L]]),
    stringsAsFactors = FALSE
  )

  # 3. 2-stage (0, NA) vs 1-stage compound testlet = "TaskRater"
  f_2s_0r <- fit_mfrm_testlet(
    d_deg, person = "Person", testlet = c("Task", "Rater"),
    facets = c("Task", "Rater", "Criterion"), score = "Score",
    model = mod, step_facet = sf, fixed_testlet_variance = c(0, NA),
    quad_points = 25L, inner_quad_points = 11L, leaf_quad_points = 15L,
    verify_quadrature = TRUE
  )
  f_1s_tr <- fit_mfrm_testlet(
    d_deg, person = "Person", testlet = "TaskRater",
    facets = c("Task", "Rater", "Criterion"), score = "Score",
    model = mod, step_facet = sf,
    quad_points = 25L, inner_quad_points = 15L, verify_quadrature = TRUE
  )
  degen_rows[[length(degen_rows) + 1L]] <- data.frame(
    Comparison = paste0("2stage_(0,free)_vs_1stage_TaskRater_", mod),
    LogLikDiff = abs(f_2s_0r$loglik - f_1s_tr$loglik),
    MaxFacetDiff = max(abs(f_2s_0r$facets$Estimate - f_1s_tr$facets$Estimate)),
    MaxStepDiff = max(abs(f_2s_0r$steps$Estimate - f_1s_tr$steps$Estimate)),
    MaxModelSEDiff = max(abs(f_2s_0r$facets$ModelSE - f_1s_tr$facets$ModelSE)),
    MaxSandwichSEDiff = max(abs(f_2s_0r$facets$SandwichSE - f_1s_tr$facets$SandwichSE)),
    MaxEAPDiff = max(abs(f_2s_0r$person$Estimate - f_1s_tr$person$Estimate)),
    VarDiff = abs(f_2s_0r$testlet_variance[[2L]] - f_1s_tr$testlet_variance[[1L]]),
    stringsAsFactors = FALSE
  )
}
degen_df <- do.call(rbind, degen_rows)
stopifnot(
  max(degen_df$LogLikDiff) < 1e-6,
  max(degen_df$MaxFacetDiff) < 1e-5,
  max(degen_df$MaxStepDiff) < 1e-5,
  max(degen_df$MaxModelSEDiff) < 1e-4,
  max(degen_df$MaxSandwichSEDiff) < 1e-4,
  max(degen_df$MaxEAPDiff) < 1e-5,
  max(degen_df$VarDiff) < 1e-5
)
write.csv(degen_df, file.path(out_dir, "zero-variance-comparisons.csv"), row.names = FALSE)
print(degen_df, row.names = FALSE, digits = 4)

cat("\n=== Part C: Free-calibration external checks against TAM 4.3-25 ===\n")

source("inst/validation/rater-inference/rating-generators.R")
tam_rows <- list()

# C1 & C2: 1-stage RSM and 1-stage PCM against deterministic 3D TAM grid (17^3 = 4,913 nodes)
for (mod_1s in c("RSM", "PCM")) {
  d_1s <- halo_ratings(mod_1s, "complete", 0.8, 4200001L)
  cells <- unique(d_1s[c("Rater", "Criterion")])
  cells <- cells[order(cells$Rater, cells$Criterion), ]
  item <- paste(d_1s$Rater, d_1s$Criterion)
  item_names <- paste(cells$Rater, cells$Criterion)
  p_ids <- sort(unique(d_1s$Person))
  y <- matrix(NA_integer_, length(p_ids), nrow(cells), dimnames = list(p_ids, item_names))
  y[cbind(match(d_1s$Person, p_ids), match(item, item_names))] <- d_1s$Score

  r_col <- ifelse(cells$Rater == "R2", 0.5, -0.5)
  cr_mat <- stats::contr.sum(3)[match(cells$Criterion, c("C1", "C2", "C3")), , drop = FALSE]

  if (mod_1s == "RSM") {
    terms <- c("R2_minus_R1", "C1", "C2", "step1", "step2")
    A <- array(0, c(ncol(y), 3L, length(terms)), dimnames = list(item_names, paste0("Cat", 0:2), terms))
    for (k in 1:2) {
      A[, k + 1L, 1:3] <- -k * cbind(r_col, cr_mat)
      A[, k + 1L, 4L]  <- -1
      A[, k + 1L, 5L]  <- -(k == 2L)
    }
  } else {
    # PCM: R2_minus_R1 + C1, C2 locations + centered step contrast (tau_g1 - tau_g2)/2 per criterion + overall -mu
    # Equivalently in TAM: parameterize each criterion's (step1_g - mu + beta_g) and (step1_g + step2_g - 2*mu + 2*beta_g)
    # Using exact sum-to-zero steps: tau_{g,1} = delta_g, tau_{g,2} = -delta_g (since tau_{g,1}+tau_{g,2}=0!), plus grand -mu!
    terms <- c("R2_minus_R1", "C1", "C2", "neg_mu", "delta_C1", "delta_C2", "delta_C3")
    A <- array(0, c(ncol(y), 3L, length(terms)), dimnames = list(item_names, paste0("Cat", 0:2), terms))
    for (k in 1:2) {
      A[, k + 1L, 1:3] <- -k * cbind(r_col, cr_mat)
      A[, k + 1L, 4L]  <- -k  # k * (+mu) when xsi = -mu
    }
    # For k = 1: lw_1 = eta - tau_{g,1} = eta - delta_g => A[, 2, 4+g] = -1
    # For k = 2: lw_2 = 2*eta - (tau_{g,1} + tau_{g,2}) = 2*eta - 0 => A[, 3, 4+g] = 0
    for (g_i in 1:3) {
      cr_nm <- paste0("C", g_i)
      A[cells$Criterion == cr_nm, 2L, 4L + g_i] <- -1.0
    }
  }

  Q <- cbind(ability = 1L, R1 = as.integer(cells$Rater == "R1"), R2 = as.integer(cells$Rater == "R2"))
  common_local_3d <- function(variance) {
    v <- diag(variance)
    diag(c(v[1L], rep(mean(v[2:3]), 2L)))
  }
  tam_1s <- TAM::tam.mml(
    y, A = A, Q = Q, ndim = 3L, userfct.variance = common_local_3d,
    variance.Npars = 2L, verbose = FALSE,
    control = list(nodes = seq(-6.4, 6.4, by = 0.8), snodes = 0L,
                   conv = 1e-7, convD = 1e-8, maxiter = 800L)
  )
  fit_1s <- fit_mfrm_testlet(
    d_1s, person = "Person", testlet = "Rater", facets = c("Rater", "Criterion"),
    score = "Score", model = mod_1s, step_facet = if (mod_1s == "PCM") "Criterion" else NULL,
    rating_min = 0L, rating_max = 2L, quad_points = 61L, inner_quad_points = 31L
  )
  stopifnot(fit_1s$readiness$ready, tam_1s$iter < 800L)

  r_tab <- fit_1s$facets[fit_1s$facets$Facet == "Rater", ]
  c_tab <- fit_1s$facets[fit_1s$facets$Facet == "Criterion", ]
  r2_m_r1 <- r_tab$Estimate[r_tab$Level == "R2"] - r_tab$Estimate[r_tab$Level == "R1"]
  x_tam <- stats::setNames(tam_1s$xsi$xsi, rownames(tam_1s$xsi))

  if (mod_1s == "RSM") {
    mfrm_vals <- c(
      R2_minus_R1 = r2_m_r1,
      C1 = c_tab$Estimate[c_tab$Level == "C1"],
      C2 = c_tab$Estimate[c_tab$Level == "C2"],
      step1_shifted = fit_1s$steps$Estimate[1L] - fit_1s$population_mean,
      step2_shifted = fit_1s$steps$Estimate[2L] - fit_1s$population_mean,
      person_variance = fit_1s$person_variance,
      testlet1_variance = unname(fit_1s$testlet_variance[[1L]]),
      loglik = fit_1s$loglik
    )
    tam_vals <- c(
      x_tam[c("R2_minus_R1", "C1", "C2", "step1", "step2")],
      tam_1s$variance[1, 1],
      tam_1s$variance[2, 2],
      -tam_1s$deviance / 2
    )
  } else {
    st_c1 <- fit_1s$steps$Estimate[fit_1s$steps$ScaleLevel == "C1"][1L]
    st_c2 <- fit_1s$steps$Estimate[fit_1s$steps$ScaleLevel == "C2"][1L]
    st_c3 <- fit_1s$steps$Estimate[fit_1s$steps$ScaleLevel == "C3"][1L]
    mfrm_vals <- c(
      R2_minus_R1 = r2_m_r1,
      C1 = c_tab$Estimate[c_tab$Level == "C1"],
      C2 = c_tab$Estimate[c_tab$Level == "C2"],
      population_mean = fit_1s$population_mean,
      step1_C1 = st_c1,
      step1_C2 = st_c2,
      step1_C3 = st_c3,
      person_variance = fit_1s$person_variance,
      testlet1_variance = unname(fit_1s$testlet_variance[[1L]]),
      loglik = fit_1s$loglik
    )
    tam_vals <- c(
      x_tam["R2_minus_R1"],
      x_tam["C1"],
      x_tam["C2"],
      -x_tam["neg_mu"],
      x_tam["delta_C1"],
      x_tam["delta_C2"],
      x_tam["delta_C3"],
      tam_1s$variance[1, 1],
      tam_1s$variance[2, 2],
      -tam_1s$deviance / 2
    )
  }
  names(tam_vals) <- names(mfrm_vals)
  tam_rows[[length(tam_rows) + 1L]] <- data.frame(
    Model = paste0("1stage_", mod_1s),
    Parameter = names(mfrm_vals),
    mfrmr = unname(mfrm_vals),
    TAM = unname(tam_vals),
    AbsDiff = abs(unname(mfrm_vals - tam_vals)),
    TAMNodes = "17^3 deterministic grid (4913)",
    TAMIter = tam_1s$iter,
    stringsAsFactors = FALSE
  )
}

# C3 & C4: 2-stage hierarchical RSM and 2-stage hierarchical PCM against 7D QMC TAM (240 persons, 2 tasks x 2 raters x 3 criteria, 0..2)
set.seed(20260412)
P_2s <- 240L
p_2s <- sprintf("P%03d", seq_len(P_2s))
d_2s <- expand.grid(
  Person = p_2s,
  Task = c("T1", "T2"),
  Rater = c("R1", "R2"),
  Criterion = c("C1", "C2", "C3"),
  KEEP.OUT.ATTRS = FALSE,
  stringsAsFactors = FALSE
)
th_2 <- stats::setNames(stats::rnorm(P_2s, 0.20, 1.05), p_2s)
ut_2 <- stats::setNames(stats::rnorm(P_2s * 2L, 0, 0.65),
                        as.vector(outer(p_2s, c("T1", "T2"), paste, sep = ":")))
utr_2 <- stats::setNames(stats::rnorm(P_2s * 4L, 0, 0.75),
                         as.vector(outer(names(ut_2), c("R1", "R2"), paste, sep = ":")))
bt_2 <- c(T1 = -0.25, T2 = 0.25)
br_2 <- c(R1 = -0.40, R2 = 0.40)
bc_2 <- c(C1 = -0.35, C2 = 0.05, C3 = 0.30)
st_2 <- list(C1 = c(-0.85, 0.85), C2 = c(-0.35, 0.35), C3 = c(-1.15, 1.15))

eta_2 <- th_2[d_2s$Person] + ut_2[paste(d_2s$Person, d_2s$Task, sep = ":")] +
  utr_2[paste(d_2s$Person, d_2s$Task, d_2s$Rater, sep = ":")] -
  bt_2[d_2s$Task] - br_2[d_2s$Rater] - bc_2[d_2s$Criterion]
d_2s$Score <- integer(nrow(d_2s))
for (cr in names(st_2)) {
  ix <- which(d_2s$Criterion == cr)
  cs <- c(0, cumsum(st_2[[cr]]))
  lg <- outer(eta_2[ix], 0:2) - matrix(cs, length(ix), 3L, byrow = TRUE)
  pr <- exp(lg - apply(lg, 1L, max)); pr <- pr / rowSums(pr)
  d_2s$Score[ix] <- rowSums(stats::runif(length(ix)) > t(apply(pr, 1L, cumsum))[, 1:2])
}

cells2 <- unique(d_2s[c("Task", "Rater", "Criterion")])
cells2 <- cells2[order(cells2$Task, cells2$Rater, cells2$Criterion), ]
item2 <- paste(d_2s$Task, d_2s$Rater, d_2s$Criterion, sep = "_")
item2_names <- paste(cells2$Task, cells2$Rater, cells2$Criterion, sep = "_")
y2 <- matrix(NA_integer_, P_2s, nrow(cells2), dimnames = list(p_2s, item2_names))
y2[cbind(match(d_2s$Person, p_2s), match(item2, item2_names))] <- d_2s$Score

t_col2 <- ifelse(cells2$Task == "T2", 0.5, -0.5)
r_col2 <- ifelse(cells2$Rater == "R2", 0.5, -0.5)
cr_mat2 <- stats::contr.sum(3)[match(cells2$Criterion, c("C1", "C2", "C3")), , drop = FALSE]

Q2 <- cbind(
  ability = 1L,
  T1 = as.integer(cells2$Task == "T1"),
  T2 = as.integer(cells2$Task == "T2"),
  T1_R1 = as.integer(cells2$Task == "T1" & cells2$Rater == "R1"),
  T1_R2 = as.integer(cells2$Task == "T1" & cells2$Rater == "R2"),
  T2_R1 = as.integer(cells2$Task == "T2" & cells2$Rater == "R1"),
  T2_R2 = as.integer(cells2$Task == "T2" & cells2$Rater == "R2")
)
common_hier_7d <- function(variance) {
  v <- diag(variance)
  diag(c(v[1L], rep(mean(v[2:3]), 2L), rep(mean(v[4:7]), 4L)))
}

for (mod_2s in c("RSM", "PCM")) {
  if (mod_2s == "RSM") {
    terms2 <- c("T2_minus_T1", "R2_minus_R1", "C1", "C2", "neg_mu", "delta_common")
    A2 <- array(0, c(ncol(y2), 3L, length(terms2)), dimnames = list(item2_names, paste0("Cat", 0:2), terms2))
    for (k in 1:2) {
      A2[, k + 1L, 1:4] <- -k * cbind(t_col2, r_col2, cr_mat2)
      A2[, k + 1L, 5L]  <- -k
    }
    A2[, 2L, 6L] <- -1.0
  } else {
    terms2 <- c("T2_minus_T1", "R2_minus_R1", "C1", "C2", "neg_mu", "delta_C1", "delta_C2", "delta_C3")
    A2 <- array(0, c(ncol(y2), 3L, length(terms2)), dimnames = list(item2_names, paste0("Cat", 0:2), terms2))
    for (k in 1:2) {
      A2[, k + 1L, 1:4] <- -k * cbind(t_col2, r_col2, cr_mat2)
      A2[, k + 1L, 5L]  <- -k
    }
    for (g_i in 1:3) {
      A2[cells2$Criterion == paste0("C", g_i), 2L, 5L + g_i] <- -1.0
    }
  }

  tam_2s <- TAM::tam.mml(
    y2, A = A2, Q = Q2, ndim = 7L, userfct.variance = common_hier_7d,
    variance.Npars = 3L, verbose = FALSE,
    control = list(snodes = 5000L, QMC = TRUE, conv = 1e-6, convD = 1e-6, maxiter = 600L)
  )
  fit_2s <- fit_mfrm_testlet(
    d_2s, person = "Person", testlet = c("Task", "Rater"),
    facets = c("Task", "Rater", "Criterion"), score = "Score",
    model = mod_2s, step_facet = if (mod_2s == "PCM") "Criterion" else NULL,
    rating_min = 0L, rating_max = 2L,
    quad_points = 41L, inner_quad_points = 25L, leaf_quad_points = 25L
  )
  stopifnot(fit_2s$readiness$ready)

  t_tab <- fit_2s$facets[fit_2s$facets$Facet == "Task", ]
  r_tab <- fit_2s$facets[fit_2s$facets$Facet == "Rater", ]
  c_tab <- fit_2s$facets[fit_2s$facets$Facet == "Criterion", ]
  x2 <- stats::setNames(tam_2s$xsi$xsi, rownames(tam_2s$xsi))

  if (mod_2s == "RSM") {
    m_v <- c(
      T2_minus_T1 = t_tab$Estimate[t_tab$Level == "T2"] - t_tab$Estimate[t_tab$Level == "T1"],
      R2_minus_R1 = r_tab$Estimate[r_tab$Level == "R2"] - r_tab$Estimate[r_tab$Level == "R1"],
      C1 = c_tab$Estimate[c_tab$Level == "C1"],
      C2 = c_tab$Estimate[c_tab$Level == "C2"],
      population_mean = fit_2s$population_mean,
      step1 = fit_2s$steps$Estimate[1L],
      person_variance = fit_2s$person_variance,
      task_variance = unname(fit_2s$testlet_variance[["Task"]]),
      task_rater_variance = unname(fit_2s$testlet_variance[["Task:Rater"]]),
      loglik = fit_2s$loglik
    )
    t_v <- c(
      x2["T2_minus_T1"], x2["R2_minus_R1"], x2["C1"], x2["C2"],
      -x2["neg_mu"], x2["delta_common"],
      tam_2s$variance[1, 1], tam_2s$variance[2, 2], tam_2s$variance[4, 4],
      -tam_2s$deviance / 2
    )
  } else {
    m_v <- c(
      T2_minus_T1 = t_tab$Estimate[t_tab$Level == "T2"] - t_tab$Estimate[t_tab$Level == "T1"],
      R2_minus_R1 = r_tab$Estimate[r_tab$Level == "R2"] - r_tab$Estimate[r_tab$Level == "R1"],
      C1 = c_tab$Estimate[c_tab$Level == "C1"],
      C2 = c_tab$Estimate[c_tab$Level == "C2"],
      population_mean = fit_2s$population_mean,
      step1_C1 = fit_2s$steps$Estimate[fit_2s$steps$ScaleLevel == "C1"][1L],
      step1_C2 = fit_2s$steps$Estimate[fit_2s$steps$ScaleLevel == "C2"][1L],
      step1_C3 = fit_2s$steps$Estimate[fit_2s$steps$ScaleLevel == "C3"][1L],
      person_variance = fit_2s$person_variance,
      task_variance = unname(fit_2s$testlet_variance[["Task"]]),
      task_rater_variance = unname(fit_2s$testlet_variance[["Task:Rater"]]),
      loglik = fit_2s$loglik
    )
    t_v <- c(
      x2["T2_minus_T1"], x2["R2_minus_R1"], x2["C1"], x2["C2"],
      -x2["neg_mu"], x2["delta_C1"], x2["delta_C2"], x2["delta_C3"],
      tam_2s$variance[1, 1], tam_2s$variance[2, 2], tam_2s$variance[4, 4],
      -tam_2s$deviance / 2
    )
  }
  names(t_v) <- names(m_v)
  tam_rows[[length(tam_rows) + 1L]] <- data.frame(
    Model = paste0("2stage_", mod_2s),
    Parameter = names(m_v),
    mfrmr = unname(m_v),
    TAM = unname(t_v),
    AbsDiff = abs(unname(m_v - t_v)),
    TAMNodes = "5000 QMC nodes (7D)",
    TAMIter = tam_2s$iter,
    stringsAsFactors = FALSE
  )
}

tam_df <- do.call(rbind, tam_rows)
write.csv(tam_df, file.path(out_dir, "tam-comparisons.csv"), row.names = FALSE)
print(tam_df, row.names = FALSE, digits = 6)

# Tight assertions: deterministic 3D TAM agrees within 0.002; 7D QMC TAM agrees within QMC integration tolerance
stopifnot(
  max(subset(tam_df, grepl("^1stage_", Model))$AbsDiff) < 0.002,
  max(subset(tam_df, grepl("^2stage_", Model) & Parameter != "loglik")$AbsDiff) < 0.03
)

cat("\nNumerical and TAM comparisons passed.\n")
