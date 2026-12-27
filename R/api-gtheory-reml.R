# ==============================================================================
# Unified Sparse-Matrix REML G-Study, Fixed-Facet Incomplete/Nested Engine,
# Profile-Likelihood Boundary CIs, PSD Multivariate Components, & Plan D-Study
# ==============================================================================

.mfrm_reml_make_cell_id <- function(fac_int, fac_n_levels, idx_vec) {
  if (length(idx_vec) == 1L) return(fac_int[[idx_vec[1L]]])
  id <- as.double(fac_int[[idx_vec[1L]]] - 1L)
  for (k in idx_vec[-1L]) {
    id <- id * as.double(fac_n_levels[k]) + as.double(fac_int[[k]] - 1L)
  }
  match(id, unique(id))
}

.mfrm_reml_build_design <- function(data, person, facets, nesting, facet_roles, fixed_weights) {
  all_factors <- c(person, facets)
  d <- length(all_factors)
  nest_child_idx <- integer(0)
  nest_parent_idx <- integer(0)
  if (!is.null(nesting) && length(nesting) > 0L) {
    nest_child_idx <- match(names(nesting), all_factors)
    nest_parent_idx <- match(unname(as.character(nesting)), all_factors)
  }
  if (is.null(facet_roles)) {
    roles <- stats::setNames(rep("random", length(facets)), facets)
  } else {
    roles <- facet_roles[facets]
  }
  random_facets <- facets[roles == "random"]
  fixed_facets <- facets[roles == "fixed"]
  fixed_idx <- match(fixed_facets, all_factors)
  rand_idx <- match(random_facets, all_factors)

  fac_int <- lapply(all_factors, function(col) as.integer(factor(data[[col]])))
  names(fac_int) <- all_factors
  fac_levels <- lapply(all_factors, function(col) levels(factor(data[[col]])))
  names(fac_levels) <- all_factors
  fac_n_levels <- vapply(fac_int, max, integer(1))
  N <- nrow(data)

  # Validate or initialize fixed_weights over observed levels of each fixed facet
  fw_resolved <- list()
  if (length(fixed_facets) > 0L) {
    if (!is.null(fixed_weights) && (!is.list(fixed_weights) || is.data.frame(fixed_weights) ||
        is.null(names(fixed_weights)) || anyDuplicated(names(fixed_weights)) ||
        !all(names(fixed_weights) %in% fixed_facets))) {
      stop("Name each entry in `fixed_weights` by a fixed facet column.", call. = FALSE)
    }
    for (f in fixed_facets) {
      labs <- as.character(fac_levels[[f]])
      if (!is.null(fixed_weights) && f %in% names(fixed_weights)) {
        a <- fixed_weights[[f]]
      } else {
        a <- stats::setNames(rep(1 / length(labs), length(labs)), labs)
      }
      if (!is.numeric(a) || is.object(a) || !is.null(dim(a)) || any(!is.finite(a)) ||
          any(a < 0) || abs(sum(a) - 1) > 1e-10 || anyDuplicated(labs) ||
          anyDuplicated(names(a)) || !setequal(names(a), labs)) {
        stop("For fixed facet '", f, "', name every observed level once and use finite nonnegative weights summing to one.",
             call. = FALSE)
      }
      fw_resolved[[f]] <- a[labs]
    }
  } else if (!is.null(fixed_weights)) {
    stop("`fixed_weights` requires a fixed facet.", call. = FALSE)
  }

  # Admissible subsets respect the nesting DAG
  all_subsets <- .mfrm_henderson_admissible_subsets(d, nest_child_idx, nest_parent_idx)
  is_fixed_only <- vapply(all_subsets, function(v) length(fixed_idx) > 0L && all(v %in% fixed_idx), logical(1))
  fixed_subsets <- all_subsets[is_fixed_only]
  rand_subsets <- all_subsets[!is_fixed_only]

  # Build dense fixed-effect model matrix X (intercept + all fixed-only admissible effects)
  if (length(fixed_subsets) == 0L) {
    X <- matrix(1.0, nrow = N, ncol = 1L)
    colnames(X) <- "(Intercept)"
  } else {
    f_df <- as.data.frame(lapply(fixed_facets, function(col) factor(data[[col]], levels = fac_levels[[col]])),
                          stringsAsFactors = FALSE)
    names(f_df) <- fixed_facets
    labels <- vapply(all_factors, function(nm) deparse(as.name(nm), backtick = TRUE), character(1))
    term_strs <- vapply(fixed_subsets, function(v) paste(labels[v], collapse = ":"), character(1))
    fml <- stats::as.formula(paste("~", paste(term_strs, collapse = " + ")))
    X_raw <- stats::model.matrix(fml, data = f_df)
    qr_x <- qr(X_raw)
    keep_cols <- sort(qr_x$pivot[seq_len(qr_x$rank)])
    X <- X_raw[, keep_cols, drop = FALSE]
  }

  # Determine cell-level replication across ALL factors
  full_cell_id <- .mfrm_reml_make_cell_id(fac_int, fac_n_levels, seq_len(d))
  has_replicates <- max(full_cell_id) < N

  M_rand <- length(rand_subsets)
  if (M_rand < 1L) {
    stop(errorCondition("At least one random effect is required for G-Study.", class = "mfrm_gstudy_unavailable"))
  }

  # Build sparse indicator matrices for random subsets
  cell_ids <- lapply(rand_subsets, function(v) .mfrm_reml_make_cell_id(fac_int, fac_n_levels, v))
  if (!has_replicates) {
    # Highest-order random subset (last admissible) acts as the residual variance component
    res_idx <- M_rand
    z_indices <- seq_len(M_rand - 1L)
    sub_labels <- vapply(rand_subsets, function(v) paste(all_factors[v], collapse = ":"), character(1))
    comp_names <- sub_labels
    comp_names[res_idx] <- paste0(comp_names[res_idx], ",e")
    eff_subsets <- rand_subsets
    eff_cell_ids <- cell_ids
  } else {
    z_indices <- seq_len(M_rand)
    sub_labels <- vapply(rand_subsets, function(v) paste(all_factors[v], collapse = ":"), character(1))
    resid_label <- if ("Residual" %in% sub_labels) {
      utils::tail(make.unique(c(sub_labels, "Residual")), 1L)
    } else {
      "Residual"
    }
    comp_names <- c(sub_labels, resid_label)
    eff_subsets <- c(rand_subsets, list(seq_len(d + 1L)))
    eff_cell_ids <- c(cell_ids, list(seq_len(N)))
  }

  Z_list <- lapply(z_indices, function(j) {
    cid <- cell_ids[[j]]
    Matrix::sparseMatrix(i = seq_len(N), j = cid, x = 1.0, dims = c(N, max(cid)))
  })
  names(Z_list) <- comp_names[z_indices]

  # Component roles, fixed-weight multipliers, and random-facet membership
  M_tot <- length(comp_names)
  comp_roles <- character(M_tot)
  fixed_mult <- rep(1.0, M_tot)
  rand_members <- vector("list", M_tot)
  fixed_members <- vector("list", M_tot)
  for (j in seq_len(M_tot)) {
    v <- eff_subsets[[j]]
    is_rep_resid <- has_replicates && j == M_tot
    if (is_rep_resid) {
      comp_roles[j] <- "relative_and_absolute"
      rand_members[[j]] <- seq_along(random_facets)
      fixed_members[[j]] <- fixed_facets
    } else {
      has_p <- 1L %in% v
      has_r <- any(v %in% rand_idx)
      comp_roles[j] <- if (has_p && !has_r) {
        "universe"
      } else if (has_p && has_r) {
        "relative_and_absolute"
      } else {
        "absolute_only"
      }
      rand_members[[j]] <- match(all_factors[v[v %in% rand_idx]], random_facets)
      fixed_members[[j]] <- all_factors[v[v %in% fixed_idx]]
    }
    if (length(fixed_members[[j]]) > 0L) {
      mult <- 1.0
      for (ff in fixed_members[[j]]) mult <- mult * sum(fw_resolved[[ff]]^2)
      fixed_mult[j] <- mult
    }
  }
  contains_person <- comp_roles %in% c("universe", "relative_and_absolute")

  # Harmonic counts per random facet (nested relative to ancestors)
  ancestors_of <- function(idx) {
    anc <- integer(0)
    frontier <- idx
    while (length(frontier) > 0L) {
      pars <- nest_parent_idx[nest_child_idx %in% frontier]
      pars <- setdiff(pars, anc)
      anc <- c(anc, pars)
      frontier <- pars
    }
    anc
  }
  obs_n_per_rand <- vapply(seq_along(random_facets), function(f) {
    f_idx <- rand_idx[f]
    anc <- ancestors_of(f_idx)
    base_cols <- sort(unique(c(1L, anc)))
    parent_cid <- .mfrm_reml_make_cell_id(fac_int, fac_n_levels, base_cols)
    joint_cid <- .mfrm_reml_make_cell_id(fac_int, fac_n_levels, sort(unique(c(base_cols, f_idx))))
    ub <- unique(cbind(parent_cid, joint_cid))
    cnt_p <- tabulate(ub[, 1L], nbins = max(parent_cid))
    cnt_p <- cnt_p[cnt_p > 0L]
    length(cnt_p) / sum(1 / cnt_p)
  }, numeric(1))
  names(obs_n_per_rand) <- random_facets

  # Exact observed variance multipliers using per-person fixed-weight normalized rows
  p_id <- fac_int[[1L]]
  P_n <- fac_n_levels[1L]
  missing_fixed <- 0L
  if (length(fixed_facets) > 0L) {
    fc_id <- .mfrm_reml_make_cell_id(fac_int, fac_n_levels, c(1L, fixed_idx))
    fc_cnt <- tabulate(fc_id, nbins = max(fc_id))
    w_target <- rep(1.0, N)
    for (ff in fixed_facets) {
      w_target <- w_target * unname(fw_resolved[[ff]][as.character(data[[ff]])])
    }
    # Renormalizing the remaining positive levels changes the score definition.
    required <- prod(vapply(fw_resolved, function(w) sum(w > 0), integer(1)))
    covered <- tabulate(p_id[!duplicated(fc_id) & w_target > 0], nbins = P_n)
    missing_fixed <- sum(covered < required)
    w_row <- w_target / fc_cnt[fc_id]
  } else {
    w_row <- rep(1.0, N)
  }
  rs_w <- rowsum(w_row, p_id, reorder = TRUE)
  w_sum_p <- numeric(P_n)
  w_sum_p[as.integer(rownames(rs_w))] <- rs_w[, 1L]
  w_norm <- ifelse(w_sum_p[p_id] > 0, w_row / w_sum_p[p_id], 0.0)
  p_active <- w_sum_p > 0

  obs_scales <- numeric(M_tot)
  for (j in seq_len(M_tot)) {
    cid_j <- eff_cell_ids[[j]]
    max_cj <- as.double(max(cid_j))
    pc_key <- (as.double(p_id) - 1.0) * max_cj + as.double(cid_j)
    u_pc <- match(pc_key, unique(pc_key))
    rs_pc <- rowsum(w_norm, u_pc, reorder = TRUE)
    w_pc <- rs_pc[, 1L]
    p_of_pc <- p_id[match(as.integer(rownames(rs_pc)), u_pc)]
    rs_ss <- rowsum(w_pc * w_pc, p_of_pc, reorder = TRUE)
    ss_p <- numeric(P_n)
    ss_p[as.integer(rownames(rs_ss))] <- rs_ss[, 1L]
    obs_scales[j] <- mean(ss_p[p_active])
  }
  if (missing_fixed > 0L) obs_scales[] <- NA_real_
  names(obs_scales) <- comp_names
  N_p <- as.double(tabulate(p_id, nbins = P_n))
  obs_n_total_per_person <- sum(N_p > 0) / sum(1.0 / N_p[N_p > 0])

  fixed_cell_count <- if (length(fixed_facets) > 0L) prod(fac_n_levels[fixed_idx]) else 1L

  list(
    N = N,
    all_factors = all_factors,
    facets = facets,
    random_facets = random_facets,
    fixed_facets = fixed_facets,
    roles = roles,
    fixed_weights = fw_resolved,
    fixed_cell_count = fixed_cell_count,
    missing_fixed = missing_fixed,
    fac_n_levels = fac_n_levels,
    fac_levels = fac_levels,
    X = X,
    Z_list = Z_list,
    comp_names = comp_names,
    comp_roles = comp_roles,
    contains_person = contains_person,
    fixed_mult = fixed_mult,
    rand_members = rand_members,
    fixed_members = fixed_members,
    has_replicates = has_replicates,
    obs_n_per_rand = obs_n_per_rand,
    obs_n_total_per_person = obs_n_total_per_person,
    obs_scales = obs_scales,
    obs_denoms = ifelse(obs_scales > 0, 1.0 / obs_scales, Inf),
    non_person_subsets = rand_members,
    nest_child_idx = nest_child_idx,
    nest_parent_idx = nest_parent_idx
  )
}

.mfrm_check_reml_design <- function(des) {
  if (!is.matrix(des$X) || !is.list(des$Z_list) ||
      length(des$Z_list) + 1L != length(des$comp_names)) {
    stop("Recreate this REML G-study to restore its complete design matrices.", call. = FALSE)
  }
  # X spans the observed fixed cells. Adjacent differences within each
  # cell span the REML error contrasts without a dense residual projector.
  X <- des$X
  n <- nrow(X)
  idx <- seq_len(n)
  pairs <- seq_len(n - 1L)
  if (ncol(X) > 1L) {
    idx <- do.call(order, unname(as.list(as.data.frame(X))))
    pairs <- which(rowSums(X[idx[-1L], , drop = FALSE] != X[idx[-n], , drop = FALSE]) == 0)
  }
  if (!length(pairs) || length(pairs) != n - ncol(X)) {
    stop(errorCondition("Cannot identify REML variance components from the available fixed-cell contrasts.",
                        class = "mfrm_gstudy_unavailable"))
  }
  D <- Matrix::sparseMatrix(i = rep(seq_along(pairs), 2L),
                            j = c(idx[pairs], idx[pairs + 1L]),
                            x = rep(c(1, -1), each = length(pairs)), dims = c(length(pairs), n))
  # For B_i = D Z_i (and B_last = D), the Frobenius product of
  # B_i B_i' and B_j B_j' equals the squared norm of the sparse B_i' B_j.
  Z <- c(lapply(des$Z_list, function(z) Matrix::drop0(D %*% z)), list(D))
  m <- length(Z)
  gram <- matrix(0, m, m)
  for (i in seq_along(Z)) {
    for (j in seq_len(i)) {
      product <- Matrix::crossprod(Z[[i]], Z[[j]])
      gram[i, j] <- gram[j, i] <- sum(product@x^2)
    }
  }
  scales <- sqrt(pmax(1, diag(gram)))
  ev <- eigen(gram / tcrossprod(scales), symmetric = TRUE)
  null <- ev$values <= 64 * m * .Machine$double.eps * max(1, ev$values)
  if (any(null)) {
    involved <- rowSums(ev$vectors[, null, drop = FALSE]^2) > .Machine$double.eps
    stop(errorCondition(paste0(
      "REML cannot identify all variance components after removing fixed effects (rank ",
      sum(!null), " of ", m, "). Confounded components: ",
      paste(des$comp_names[involved], collapse = ", "),
      ". Check the assignment, replication and nesting before projecting a D-Study."),
      class = "mfrm_gstudy_unavailable"))
  }
  invisible(TRUE)
}

.mfrm_reml_cache <- function(X, Z_list) {
  R <- length(Z_list)
  N <- nrow(X)
  p <- ncol(X)
  XtX <- crossprod(X)
  if (R == 0L) {
    return(list(N = N, p = p, R = 0L, q = 0L, XtX = XtX, X = X))
  }
  Z <- do.call(cbind, Z_list)
  q_sizes <- vapply(Z_list, ncol, integer(1))
  q <- sum(q_sizes)
  ZtZ_raw <- Matrix::crossprod(Z)
  ZtZ <- Matrix::forceSymmetric(ZtZ_raw + Matrix::Diagonal(q, 1.0), uplo = "U")
  ZtZ_col <- rep.int(seq_len(q), diff(ZtZ@p))
  ZtZ_row <- ZtZ@i + 1L
  ZtZ_diag <- ZtZ_row == ZtZ_col
  ZtZ_x <- ZtZ@x
  ZtZ_x[ZtZ_diag] <- ZtZ_x[ZtZ_diag] - 1.0
  ZtX <- as.matrix(Matrix::crossprod(Z, X))
  chol0 <- Matrix::Cholesky(ZtZ, LDL = FALSE, perm = TRUE)
  list(N = N, p = p, R = R, q = q, q_sizes = q_sizes, Z = Z, ZtZ = ZtZ,
       ZtZ_x = ZtZ_x, ZtZ_row = ZtZ_row, ZtZ_col = ZtZ_col, ZtZ_diag = ZtZ_diag,
       ZtX = ZtX, XtX = XtX, X = X, chol0 = chol0)
}

.mfrm_reml_eval <- function(cache, Zty, Xty, yty, lambda, sigma2_e = NULL) {
  N <- cache$N
  p <- cache$p
  R <- cache$R
  dof <- N - p
  if (dof <= 0L) return(list(ok = FALSE))
  if (R == 0L) {
    Rx <- tryCatch(chol(cache$XtX), error = function(e) NULL)
    if (is.null(Rx)) return(list(ok = FALSE))
    logdet_Rx2 <- 2.0 * sum(log(diag(Rx)))
    beta <- backsolve(Rx, forwardsolve(t(Rx), Xty))
    r2 <- max(0.0, yty - sum(Xty * beta))
    s2e_hat <- max(r2 / dof, 0.0)
    if (is.null(sigma2_e)) {
      if (s2e_hat <= 0.0) return(list(ok = TRUE, dev = -Inf, loglik = Inf, s2e = 0.0, s2u = numeric(0), beta = beta))
      dev <- dof * log(2 * pi) + logdet_Rx2 + dof * (1.0 + log(s2e_hat))
      return(list(ok = TRUE, dev = dev, loglik = -0.5 * dev, s2e = s2e_hat, s2u = numeric(0), beta = beta))
    }
    if (sigma2_e <= 0.0) return(list(ok = FALSE))
    ll <- -0.5 * (dof * log(2 * pi) + dof * log(sigma2_e) + logdet_Rx2 + r2 / sigma2_e)
    return(list(ok = TRUE, loglik = ll, dev = -2.0 * ll, s2e = sigma2_e, s2u = numeric(0), beta = beta))
  }
  lam <- pmax(0.0, as.numeric(lambda))
  d_vec <- rep.int(lam, cache$q_sizes)
  x_sc <- cache$ZtZ_x * d_vec[cache$ZtZ_row] * d_vec[cache$ZtZ_col]
  x_sc[cache$ZtZ_diag] <- x_sc[cache$ZtZ_diag] + 1.0
  A <- cache$ZtZ
  A@x <- x_sc
  L <- tryCatch(Matrix::update(cache$chol0, A), error = function(e) NULL)
  if (is.null(L)) return(list(ok = FALSE))
  logdet_A <- 2.0 * as.numeric(Matrix::determinant(L, logarithm = TRUE, sqrt = TRUE)$modulus)
  RZX <- as.matrix(Matrix::solve(L, Matrix::solve(L, d_vec * cache$ZtX, system = "P"), system = "L"))
  cu <- as.numeric(Matrix::solve(L, Matrix::solve(L, d_vec * Zty, system = "P"), system = "L"))
  XtVX <- cache$XtX - crossprod(RZX)
  Rx <- tryCatch(chol(XtVX), error = function(e) NULL)
  if (is.null(Rx)) return(list(ok = FALSE))
  logdet_Rx2 <- 2.0 * sum(log(diag(Rx)))
  rhs_b <- Xty - as.numeric(crossprod(RZX, cu))
  beta <- backsolve(Rx, forwardsolve(t(Rx), rhs_b))
  r2 <- yty - sum(cu * cu) - sum(rhs_b * beta)
  if (!is.finite(r2)) return(list(ok = FALSE))
  r2 <- max(r2, 1e-16)
  if (is.null(sigma2_e)) {
    s2e <- r2 / dof
    dev <- dof * log(2 * pi) + logdet_A + logdet_Rx2 + dof * (1.0 + log(s2e))
    return(list(ok = TRUE, dev = dev, loglik = -0.5 * dev, s2e = s2e, s2u = (lam * lam) * s2e, beta = beta))
  }
  if (!is.finite(sigma2_e) || sigma2_e <= 0.0) return(list(ok = FALSE))
  ll <- -0.5 * (dof * log(2 * pi) + dof * log(sigma2_e) + logdet_A + logdet_Rx2 + r2 / sigma2_e)
  list(ok = TRUE, loglik = ll, dev = -2.0 * ll, s2e = sigma2_e, s2u = (lam * lam) * sigma2_e, beta = beta)
}

# The columns of X span fixed cells. Subtract a local origin before
# averaging, so even large fixed offsets never enter a difference of squares.
.mfrm_reml_standardize <- function(y, X) {
  grp <- if (ncol(X) == 1L) rep.int(1L, length(y)) else .mfrm_group_id(as.data.frame(X))
  first <- match(seq_len(ncol(X)), grp)
  origin <- y[first]
  delta <- y - origin[grp]
  avg <- as.numeric(rowsum(delta, grp)) / tabulate(grp)
  centered <- delta - avg[grp]
  offset <- as.numeric(solve(X[first, , drop = FALSE], origin + avg))
  span <- max(abs(centered))
  scale <- if (span > 0) span * sqrt(mean((centered / span)^2)) else 1
  if (!is.finite(scale^2) || scale^2 == 0)
    stop("Rescale scores to represent variances in squared score units.", call. = FALSE)
  list(y = centered / scale, offset = offset, scale = scale)
}

.mfrm_reml_fit_univariate <- function(y, cache, start_lambda = NULL, compute_vcov = TRUE) {
  z <- .mfrm_reml_standardize(as.numeric(y), cache$X)
  fit <- .mfrm_reml_fit_scaled(z$y, cache, start_lambda, compute_vcov)
  fit$vc <- fit$vc * z$scale^2
  fit$se <- fit$se * z$scale^2
  fit$vcov <- fit$vcov * z$scale^2 * z$scale^2
  fit$beta <- z$offset + fit$beta * z$scale
  fit$loglik <- fit$loglik - (cache$N - cache$p) * log(z$scale)
  fit
}

.mfrm_reml_fit_scaled <- function(y, cache, start_lambda, compute_vcov) {
  X <- cache$X
  R <- cache$R
  M_tot <- R + 1L
  Xty <- as.numeric(crossprod(X, y))
  yty <- sum(y * y)
  if (yty == 0) {
    return(list(vc = numeric(M_tot), beta = numeric(cache$p), loglik = NA_real_,
                converged = TRUE, boundary = rep(TRUE, M_tot),
                vcov = matrix(NA_real_, M_tot, M_tot), se = rep(NA_real_, M_tot),
                df = rep(NA_real_, M_tot)))
  }
  Zty <- if (R > 0L) as.numeric(Matrix::crossprod(cache$Z, y)) else numeric(0)
  # In SD coordinates the derivative at zero vanishes even when
  # increasing a variance would improve the likelihood.
  obj <- function(par) {
    if (any(par > log(.Machine$double.xmax))) return(1e30)
    ev <- .mfrm_reml_eval(cache, Zty, Xty, yty, sqrt(expm1(par)))
    if (!isTRUE(ev$ok) || !is.finite(ev$dev)) return(1e30)
    ev$dev
  }
  if (R == 0L) {
    ev <- .mfrm_reml_eval(cache, Zty, Xty, yty, numeric(0))
    vc <- ev$s2e
    dof <- cache$N - cache$p
    V <- matrix(2 * vc^2 / max(1, dof), 1L, 1L)
    return(list(
      vc = vc, beta = ev$beta, loglik = ev$loglik, converged = TRUE,
      boundary = vc <= 0, vcov = V, se = sqrt(diag(V)), df = as.double(dof),
      Zty = Zty, Xty = Xty, yty = yty
    ))
  }

  starts <- list()
  if (!is.null(start_lambda) && length(start_lambda) == R && all(is.finite(start_lambda))) {
    starts[[1L]] <- pmax(0.0, as.numeric(start_lambda))
  }
  starts[[length(starts) + 1L]] <- rep(0.5, R)
  starts[[length(starts) + 1L]] <- rep(0.2, R)

  best <- NULL
  for (st in starts) {
    opt <- stats::nlminb(
      start = log1p(st^2),
      objective = obj,
      lower = rep(0.0, R),
      control = list(rel.tol = 1e-10, x.tol = 1e-10, eval.max = 600L, iter.max = 400L)
    )
    if (!is.finite(opt$objective)) next
    if (is.null(best)) {
      best <- opt
    } else {
      tol_tie <- 1e-8 * max(1.0, abs(best$objective))
      if (opt$convergence == 0L && best$convergence != 0L &&
          opt$objective <= best$objective + tol_tie) {
        best <- opt
      } else if (opt$convergence == best$convergence && opt$objective < best$objective) {
        best <- opt
      } else if (opt$convergence != 0L && best$convergence == 0L &&
                 opt$objective < best$objective - tol_tie) {
        best <- opt
      }
    }
  }
  # Polish from best if needed without over-tightening on boundary-zero gradients
  if (best$convergence != 0L) {
    opt2 <- stats::nlminb(
      start = best$par,
      objective = obj,
      lower = rep(0.0, R),
      control = list(rel.tol = 1e-9, x.tol = 1e-9, eval.max = 1000L, iter.max = 600L)
    )
    if (is.finite(opt2$objective)) {
      tol_tie <- 1e-8 * max(1.0, abs(best$objective))
      if ((opt2$convergence == 0L && opt2$objective <= best$objective + tol_tie) ||
          opt2$objective < best$objective) {
        best <- opt2
      }
    }
  }
  if (best$convergence != 0L) {
    opt3 <- tryCatch(
      stats::optim(
        par = best$par,
        fn = obj,
        method = "L-BFGS-B",
        lower = rep(0.0, R),
        control = list(factr = 1e7, maxit = 500L)
      ),
      error = function(e) NULL
    )
    if (!is.null(opt3) && is.finite(opt3$value)) {
      tol_tie <- 1e-8 * max(1.0, abs(best$objective))
      if (opt3$convergence == 0L && opt3$value <= best$objective + tol_tie) {
        best <- list(par = opt3$par, objective = opt3$value, convergence = 0L)
      }
    }
  }
  ev <- .mfrm_reml_eval(cache, Zty, Xty, yty, sqrt(expm1(best$par)))
  vc <- c(ev$s2u, ev$s2e)
  tot_v <- sum(vc)
  tol_b <- 1e-10 * max(1.0, tot_v)
  boundary <- vc <= tol_b
  vc[boundary] <- 0.0

  V <- matrix(NA_real_, nrow = M_tot, ncol = M_tot)
  se <- rep(NA_real_, M_tot)
  df_satt <- rep(NA_real_, M_tot)
  if (isTRUE(compute_vcov) && best$convergence == 0L) {
    act <- which(!boundary)
    if (length(act) > 0L && isTRUE(ev$s2e > tol_b)) {
      eval_ll_vec <- function(th_full) {
        s2e <- th_full[M_tot]
        if (!is.finite(s2e) || s2e <= 0.0) return(NA_real_)
        lam <- sqrt(pmax(0.0, th_full[seq_len(R)]) / s2e)
        e_i <- .mfrm_reml_eval(cache, Zty, Xty, yty, lam, sigma2_e = s2e)
        if (!isTRUE(e_i$ok) || !is.finite(e_i$loglik)) return(NA_real_)
        e_i$loglik
      }
      k_act <- length(act)
      h <- pmin(1e-4 * pmax(1.0, vc[act]), 0.25 * vc[act])
      f0 <- ev$loglik
      H <- matrix(0.0, k_act, k_act)
      ok_h <- TRUE
      for (i in seq_len(k_act)) {
        tp <- vc; tp[act[i]] <- tp[act[i]] + h[i]
        tm <- vc; tm[act[i]] <- tm[act[i]] - h[i]
        fp <- eval_ll_vec(tp); fm <- eval_ll_vec(tm)
        if (!is.finite(fp) || !is.finite(fm)) { ok_h <- FALSE; break }
        H[i, i] <- -(fp - 2.0 * f0 + fm) / (h[i] * h[i])
        if (i < k_act) {
          for (j in seq.int(i + 1L, k_act)) {
            tpp <- vc; tpp[act[i]] <- tpp[act[i]] + h[i]; tpp[act[j]] <- tpp[act[j]] + h[j]
            tpm <- vc; tpm[act[i]] <- tpm[act[i]] + h[i]; tpm[act[j]] <- tpm[act[j]] - h[j]
            tmp <- vc; tmp[act[i]] <- tmp[act[i]] - h[i]; tmp[act[j]] <- tmp[act[j]] + h[j]
            tmm <- vc; tmm[act[i]] <- tmm[act[i]] - h[i]; tmm[act[j]] <- tmm[act[j]] - h[j]
            fpp <- eval_ll_vec(tpp); fpm <- eval_ll_vec(tpm)
            fmp <- eval_ll_vec(tmp); fmm <- eval_ll_vec(tmm)
            if (!all(is.finite(c(fpp, fpm, fmp, fmm)))) { ok_h <- FALSE; break }
            hij <- -(fpp - fpm - fmp + fmm) / (4.0 * h[i] * h[j])
            H[i, j] <- H[j, i] <- hij
          }
          if (!ok_h) break
        }
      }
      if (ok_h) {
        H <- 0.5 * (H + t(H))
        ev_h <- tryCatch(eigen(H, symmetric = TRUE, only.values = TRUE)$values, error = function(e) NULL)
        if (!is.null(ev_h) && min(ev_h) > 1e-12 * max(1.0, max(ev_h))) {
          V_act <- solve(H)
          V_act <- 0.5 * (V_act + t(V_act))
          V[act, act] <- V_act
          se[act] <- sqrt(pmax(0.0, diag(V_act)))
          df_satt[act] <- ifelse(se[act] > 1e-12, 2.0 * (vc[act]^2) / (se[act]^2), NA_real_)
        }
      }
    }
  }

  list(
    vc = vc,
    beta = ev$beta,
    loglik = ev$loglik,
    converged = best$convergence == 0L,
    boundary = boundary,
    vcov = V,
    se = se,
    df = df_satt,
    Zty = Zty,
    Xty = Xty,
    yty = yty
  )
}

# Nearest correlation matrix projection (Higham alternating spectral/diagonal)
.mfrm_nearest_psd_cov <- function(Sig, max_iter = 25L) {
  Sig <- 0.5 * (Sig + t(Sig))
  ev <- eigen(Sig, symmetric = TRUE, only.values = TRUE)$values
  if (min(ev) >= -1e-12 * max(1.0, max(abs(ev)))) {
    return(list(mat = Sig, projected = FALSE))
  }
  d <- pmax(0.0, diag(Sig))
  pos <- d > 1e-15
  out <- matrix(0.0, nrow(Sig), ncol(Sig), dimnames = dimnames(Sig))
  if (sum(pos) == 0L) return(list(mat = out, projected = TRUE))
  if (sum(pos) == 1L) {
    out[pos, pos] <- d[pos]
    return(list(mat = out, projected = TRUE))
  }
  sd_pos <- sqrt(d[pos])
  R0 <- Sig[pos, pos, drop = FALSE] / outer(sd_pos, sd_pos)
  R0 <- 0.5 * (R0 + t(R0))
  diag(R0) <- 1.0
  # Clamp extreme initial correlations into [-1, 1] while preserving matrix dims
  R0[] <- pmax(-1.0, pmin(1.0, R0))
  diag(R0) <- 1.0
  Y <- R0
  dS <- matrix(0.0, nrow(Y), ncol(Y))
  for (it in seq_len(max_iter)) {
    R <- Y - dS
    eg <- eigen(0.5 * (R + t(R)), symmetric = TRUE)
    vals <- pmax(0.0, eg$values)
    X <- eg$vectors %*% (vals * t(eg$vectors))
    dS <- X - R
    Y <- 0.5 * (X + t(X))
    diag(Y) <- 1.0
    if (min(eigen(Y, symmetric = TRUE, only.values = TRUE)$values) >= -1e-10) break
  }
  # Tiny ridge shrinkage toward identity if numerical min eigenvalue is still slightly negative
  min_ev <- min(eigen(Y, symmetric = TRUE, only.values = TRUE)$values)
  if (min_ev < 0) {
    lam <- (-min_ev + 1e-12) / (1.0 - min_ev + 1e-12)
    Y <- (1.0 - lam) * Y + lam * diag(nrow(Y))
  }
  out[pos, pos] <- Y * outer(sd_pos, sd_pos)
  out[pos, pos] <- 0.5 * (out[pos, pos] + t(out[pos, pos]))
  list(mat = out, projected = TRUE)
}

.mfrm_reml_grid <- function(design_grid, est_vc, des) {
  n_rows <- nrow(design_grid)
  u_var <- numeric(n_rows)
  rel_var <- numeric(n_rows)
  abs_var <- numeric(n_rows)
  rf <- des$random_facets
  for (r in seq_len(n_rows)) {
    counts <- as.numeric(design_grid[r, rf, drop = TRUE])
    names(counts) <- rf
    sv_u <- 0.0
    sv_rel <- 0.0
    sv_abs <- 0.0
    for (j in seq_along(est_vc)) {
      role <- des$comp_roles[j]
      fm <- des$fixed_mult[j]
      rm <- des$rand_members[[j]]
      denom <- if (length(rm) == 0L) 1.0 else prod(counts[rm])
      contrib <- est_vc[j] * fm / denom
      if (identical(role, "universe")) {
        sv_u <- sv_u + contrib
      } else if (identical(role, "relative_and_absolute")) {
        sv_rel <- sv_rel + contrib
        sv_abs <- sv_abs + contrib
      } else {
        sv_abs <- sv_abs + contrib
      }
    }
    u_var[r] <- sv_u
    rel_var[r] <- sv_rel
    abs_var[r] <- sv_abs
  }
  metrics <- .mfrm_gstudy_metrics(u_var, rel_var, abs_var)
  out <- cbind(design_grid, TotalRatingsPerPerson = as.double(des$fixed_cell_count) * apply(as.matrix(design_grid[rf]), 1L, prod),
               metrics)
  rownames(out) <- NULL
  out
}

.mfrm_gstudy_reml <- function(data, person, facets, scores = NULL, score = NULL, nesting = NULL,
                              weights = NULL, d_study_grid = NULL, missing = c("error", "omit"),
                              facet_roles = NULL, fixed_weights = NULL, include_vcov = TRUE) {
  t0 <- proc.time()[[3L]]
  missing <- match.arg(missing)
  if (!is.data.frame(data) || nrow(data) == 0L) {
    stop("`data` must be a non-empty data.frame.", call. = FALSE)
  }
  score_cols <- as.character(scores %||% score)
  if (length(score_cols) < 1L || anyNA(score_cols) || any(!nzchar(score_cols))) {
    stop("Supply at least one score column name in `score` or `scores`.", call. = FALSE)
  }
  facets <- unname(as.character(facets))
  if (!is.character(facets) || length(facets) < 1L || anyNA(facets) || any(!nzchar(trimws(facets))) ||
      anyDuplicated(facets) || person %in% facets || any(score_cols %in% c(person, facets))) {
    stop("`facets` must name distinct non-person columns disjoint from `person` and `scores`.", call. = FALSE)
  }
  req <- unique(c(person, facets, score_cols))
  miss <- setdiff(req, names(data))
  if (length(miss) > 0L) {
    stop("Missing column(s) in `data`: ", paste(miss, collapse = ", "),
         " (available columns: ", paste(names(data), collapse = ", "),
         "). Specify your column names via `person = ...`, `facets = c(...)`, and `score = ...`.",
         call. = FALSE)
  }
  if (anyDuplicated(score_cols) || anyDuplicated(names(data)[names(data) %in% req]))
    stop("Each selected G-study column name must be unique.", call. = FALSE)
  if (length(facets) > 4L) {
    stop(errorCondition("The G-Study supports up to four non-person facets. Supply a subset with `g_facets` in mfrm_analysis(), or with `facets` in mfrm_g_study().",
                        class = "mfrm_gstudy_unavailable"))
  }
  all_factors <- c(person, facets)
  if (!is.null(nesting) && length(nesting) > 0L) {
    if (!is.character(nesting) || is.null(names(nesting)) || anyNA(names(nesting)) ||
        any(!nzchar(names(nesting))) || anyNA(nesting)) {
      stop("`nesting` must be a named character vector `c(Child = 'Parent')`.", call. = FALSE)
    }
    ch_nms <- names(nesting)
    pa_nms <- unname(as.character(nesting))
    if (anyDuplicated(ch_nms)) stop("`nesting` cannot declare multiple parents for the same facet.", call. = FALSE)
    if (any(!ch_nms %in% facets) || any(!pa_nms %in% all_factors) || any(ch_nms == pa_nms)) {
      stop("`nesting` children must be in `facets` and parents in `c(person, facets)`.", call. = FALSE)
    }
    parent_map <- stats::setNames(pa_nms, ch_nms)
    for (ch in ch_nms) {
      seen <- ch
      cur <- parent_map[[ch]]
      while (!is.null(cur) && cur %in% names(parent_map)) {
        if (cur %in% seen) stop("`nesting` must form an acyclic hierarchy (cycle detected).", call. = FALSE)
        seen <- c(seen, cur)
        cur <- parent_map[[cur]]
      }
    }
  }
  if (!is.null(facet_roles)) {
    if (!is.character(facet_roles) || !is.null(dim(facet_roles)) || anyDuplicated(names(facet_roles)) ||
        !setequal(names(facet_roles), facets) || !all(facet_roles %in% c("random", "fixed"))) {
      stop("Name every non-person facet column once in `facet_roles`, using 'random' or 'fixed'.", call. = FALSE)
    }
    if (!any(facet_roles == "random")) {
      stop("At least one random facet is required. With all facets fixed, these cells cannot identify repeat-measurement error.",
           call. = FALSE)
    }
  }
  for (id_col in all_factors) {
    x <- data[[id_col]]
    if (!is.null(dim(x)) || !(is.factor(x) || (!is.object(x) && (is.character(x) || is.logical(x) ||
        (is.numeric(x) && !is.complex(x))))) ||
        (is.numeric(x) && any(!is.na(x) & !is.finite(x))) ||
        any(!is.na(x) & !nzchar(trimws(as.character(x))))) {
      stop("Factor identifiers must be finite, nonmissing, nonblank labels.", call. = FALSE)
    }
  }
  for (sc_col in score_cols) {
    x <- data[[sc_col]]
    if (!is.numeric(x) || is.object(x) || is.complex(x) || !is.null(dim(x)) ||
        any(!is.na(x) & !is.finite(x))) {
      stop("All selected scores must be finite numeric values or NA; correct invalid scores explicitly.", call. = FALSE)
    }
  }
  P_sc <- length(score_cols)
  if (is.null(weights)) {
    w_vec <- rep(1 / P_sc, P_sc)
  } else {
    if (!is.numeric(weights) || is.complex(weights)) stop("`weights` must be numeric.", call. = FALSE)
    if (!is.null(names(weights))) {
      if (anyDuplicated(names(weights)) || !setequal(names(weights), score_cols)) {
        stop("Named `weights` must match `scores` exactly.", call. = FALSE)
      }
      weights <- weights[score_cols]
    }
    w_vec <- as.numeric(weights)
    if (length(w_vec) != P_sc || any(!is.finite(w_vec)) || any(w_vec < 0) || sum(w_vec) <= 0) {
      stop("`weights` must be a nonnegative numeric vector matching `scores` with positive sum.", call. = FALSE)
    }
  }
  names(w_vec) <- score_cols

  Y_raw <- as.matrix(data[, score_cols, drop = FALSE])
  storage.mode(Y_raw) <- "double"
  keep <- rowSums(!is.finite(Y_raw)) == 0L & !is.na(data[[person]])
  for (fc in facets) keep <- keep & !is.na(data[[fc]])
  n_input <- nrow(data)
  if (!all(keep)) {
    if (identical(missing, "error")) {
      stop("Missing values are not allowed with missing = 'error'.", call. = FALSE)
    }
    data <- data[keep, , drop = FALSE]
    Y_raw <- Y_raw[keep, , drop = FALSE]
  }
  N <- nrow(Y_raw)
  if (N < 2L) {
    stop(errorCondition("At least 2 complete observations are required for G-Study.", class = "mfrm_gstudy_unavailable"))
  }

  des <- .mfrm_reml_build_design(data, person, facets, nesting, facet_roles, fixed_weights)
  des$identified <- .mfrm_check_reml_design(des)
  cache <- .mfrm_reml_cache(des$X, des$Z_list)
  M_tot <- length(des$comp_names)

  y_comp <- as.numeric(Y_raw %*% w_vec)
  fit_comp <- .mfrm_reml_fit_univariate(y_comp, cache, compute_vcov = isTRUE(include_vcov))
  est_vc <- fit_comp$vc
  tot_vc <- sum(est_vc)

  vc_vcov <- fit_comp$vcov
  dimnames(vc_vcov) <- list(des$comp_names, des$comp_names)
  vc_df <- data.frame(
    Component = des$comp_names,
    Estimate = est_vc,
    RawEstimate = est_vc,
    SE = fit_comp$se,
    df = fit_comp$df,
    PercentVariance = if (tot_vc > 0) 100 * est_vc / tot_vc else rep(NA_real_, M_tot),
    ContainsPerson = des$contains_person,
    Role = des$comp_roles,
    FixedMultiplier = des$fixed_mult,
    Boundary = fit_comp$boundary,
    Truncated = FALSE,
    stringsAsFactors = FALSE
  )

  # Fixed effects summary table
  fix_df <- data.frame(Term = colnames(des$X), Estimate = unname(fit_comp$beta), stringsAsFactors = FALSE)

  # Observed G / Phi metrics using exact per-person fixed-weight normalized multipliers
  eval_obs_metrics <- function(v_vec) {
    sp <- sum(v_vec[des$comp_roles == "universe"] * des$obs_scales[des$comp_roles == "universe"])
    s_rel <- sum(v_vec[des$comp_roles == "relative_and_absolute"] * des$obs_scales[des$comp_roles == "relative_and_absolute"])
    s_abs <- sum(v_vec[des$comp_roles %in% c("relative_and_absolute", "absolute_only")] *
                 des$obs_scales[des$comp_roles %in% c("relative_and_absolute", "absolute_only")])
    result <- .mfrm_gstudy_metrics(sp, s_rel, s_abs)
    if (des$missing_fixed > 0L) {
      result$GStatus <- result$PhiStatus <- sprintf(
        "Missing positive-weight fixed cells for %d person(s)", des$missing_fixed)
    }
    result
  }
  g_obs_metrics <- eval_obs_metrics(est_vc)
  g_summary <- as.data.frame(
    c(as.list(stats::setNames(des$obs_n_per_rand, paste0("Harmonic_", des$random_facets))), as.list(g_obs_metrics)),
    stringsAsFactors = FALSE
  )

  # D-Study grid on random facets
  if (is.null(d_study_grid)) {
    grids <- lapply(seq_along(des$random_facets), function(f) {
      n0 <- max(1L, as.integer(round(des$obs_n_per_rand[f])))
      sort(unique(c(1L, 2L, 3L, 4L, 6L, 8L, n0, 2L * n0)))
    })
    names(grids) <- des$random_facets
    d_study_grid <- do.call(expand.grid, c(grids, list(KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)))
  } else {
    miss_g <- setdiff(des$random_facets, names(d_study_grid))
    if (length(miss_g) > 0L) {
      stop("`d_study_grid` must contain column(s): ", paste(miss_g, collapse = ", "), ".", call. = FALSE)
    }
  }
  d_study_grid <- .mfrm_design_grid(d_study_grid, des$random_facets)
  d_df <- .mfrm_reml_grid(d_study_grid, est_vc, des)

  # Multivariate PSD component matrices via exact polarization (reusing sparse Cholesky cache)
  vcov_components <- NULL
  univar_df <- NULL
  psd_projected <- FALSE
  if (P_sc > 1L) {
    diag_mat <- matrix(0.0, nrow = M_tot, ncol = P_sc)
    u_rows <- vector("list", P_sc)
    for (p_i in seq_len(P_sc)) {
      fit_i <- .mfrm_reml_fit_univariate(Y_raw[, p_i], cache, compute_vcov = FALSE)
      diag_mat[, p_i] <- fit_i$vc
      u_rows[[p_i]] <- cbind(data.frame(Score = score_cols[p_i], Weight = unname(w_vec[p_i]), stringsAsFactors = FALSE),
                             eval_obs_metrics(fit_i$vc))
    }
    univar_df <- do.call(rbind, u_rows)
    rownames(univar_df) <- NULL
    comp_arr <- array(0.0, dim = c(P_sc, P_sc, M_tot))
    for (p_i in seq_len(P_sc)) comp_arr[p_i, p_i, ] <- diag_mat[, p_i]
    for (p_i in seq_len(P_sc - 1L)) {
      for (p_j in seq.int(p_i + 1L, P_sc)) {
        f_plus <- .mfrm_reml_fit_univariate(Y_raw[, p_i] + Y_raw[, p_j], cache, compute_vcov = FALSE)
        f_minus <- .mfrm_reml_fit_univariate(Y_raw[, p_i] - Y_raw[, p_j], cache, compute_vcov = FALSE)
        cov_ij <- 0.25 * (f_plus$vc - f_minus$vc)
        comp_arr[p_i, p_j, ] <- comp_arr[p_j, p_i, ] <- cov_ij
      }
    }
    vcov_components <- stats::setNames(vector("list", M_tot), des$comp_names)
    for (u in seq_len(M_tot)) {
      Sig_u <- matrix(comp_arr[, , u], nrow = P_sc, ncol = P_sc, dimnames = list(score_cols, score_cols))
      proj <- .mfrm_nearest_psd_cov(Sig_u)
      if (isTRUE(proj$projected)) psd_projected <- TRUE
      vcov_components[[u]] <- proj$mat
    }
  } else {
    vcov_components <- stats::setNames(lapply(est_vc, function(v) {
      matrix(v, 1L, 1L, dimnames = list(score_cols, score_cols))
    }), des$comp_names)
  }

  role_desc <- if (length(des$fixed_facets) > 0L) {
    fw_str <- vapply(des$fixed_facets, function(ff) {
      a <- des$fixed_weights[[ff]]
      paste0(ff, " (", paste(names(a), format(a, digits = 6, trim = TRUE), sep = "=", collapse = ", "), ")")
    }, character(1))
    paste0("Random facets: ", paste(des$random_facets, collapse = ", "),
           ". Fixed facets (weighted in REML model): ", paste(fw_str, collapse = ", "), ".")
  } else {
    paste0("All random facets: ", paste(des$random_facets, collapse = ", "), ".")
  }

  score_scale <- apply(Y_raw, 2L, stats::sd)
  names(score_scale) <- score_cols
  comp_diag <- .mfrm_mvgt_diagnostics(vcov_components, score_scale)
  if (!is.null(comp_diag)) comp_diag$PSDProjected <- psd_projected

  obj <- structure(list(
    person = person,
    facets = des$random_facets,
    all_facets = facets,
    score = if (P_sc == 1L) score_cols[1L] else score_cols,
    scores = score_cols,
    weights = w_vec,
    nesting = nesting,
    n_obs = N,
    n_person = unname(des$fac_n_levels[1L]),
    facet_levels = unname(des$fac_n_levels[match(des$random_facets, des$all_factors)]),
    obs_n_per_facet = des$obs_n_per_rand,
    obs_n_total_per_person = des$obs_n_total_per_person,
    obs_component_scales = des$obs_scales,
    obs_component_denoms = des$obs_denoms,
    obs_scale_version = 2L,
    has_replicates = des$has_replicates,
    non_person_subsets = des$non_person_subsets,
    method = "Sparse REML (LMM)",
    truncate_negative = FALSE,
    variance_components = vc_df,
    vc_vcov = vc_vcov,
    covariance_basis = "Observed REML Fisher information inverse (interior components; boundary-zero components withheld)",
    vcov_components = if (P_sc > 1L) vcov_components else NULL,
    components = vcov_components,
    component_diagnostics = comp_diag,
    univariate = univar_df,
    g_study_summary = g_summary,
    d_study = d_df,
    fixed_effects = fix_df,
    reml_loglik = fit_comp$loglik,
    converged = isTRUE(fit_comp$converged),
    reml_design = des,
    data_usage = list(source = "data", missing = missing,
                      counts = c(InputRows = n_input, UsedRows = N, ExcludedRows = n_input - N)),
    design = list(
      person = person,
      facets = stats::setNames(facets, facets),
      random_facets = des$random_facets,
      fixed_facets = des$fixed_facets,
      facet_roles = if (!is.null(facet_roles)) des$roles else NULL,
      fixed_weights = if (length(des$fixed_facets) > 0L) des$fixed_weights else NULL,
      fixed_cell_count = des$fixed_cell_count,
      scores = score_cols,
      counts = c(Person = unname(des$fac_n_levels[1L]),
                 stats::setNames(unname(des$fac_n_levels[-1L]), facets)),
      nesting = nesting,
      method = "Sparse REML (LMM)",
      rows = N,
      source_rows = n_input,
      score_convention = role_desc
    ),
    elapsed_sec = proc.time()[[3L]] - t0
  ), class = "mfrm_gtheory")
  .mfrm_new_gstudy(obj, "reml", data)
}

# Average equal replicates and apply fixed weights first. Recover strata
# from ratings, since REML estimates discard information at zero variance.
.mfrm_reml_phi_mls <- function(object, level) {
  d <- object$data
  des <- object$reml_design
  random <- des$random_facets
  if (!is.data.frame(d) || !length(random) || length(random) > 2L ||
      length(des$nest_child_idx) || !all(c(des$all_factors, object$scores) %in% names(d)) ||
      !isTRUE(nrow(d) == des$N)) return(NULL)
  counts <- des$fac_n_levels
  reps <- nrow(d) / prod(counts)
  if (!is.finite(reps) || reps < 1 || reps != floor(reps)) return(NULL)
  ids <- lapply(des$all_factors, function(f) as.integer(factor(d[[f]])))
  if (anyNA(unlist(ids)) || !all(vapply(ids, max, 0L) == counts)) return(NULL)
  cells <- .mfrm_reml_make_cell_id(ids, counts, seq_along(ids))
  if (!all(tabulate(cells) == reps)) return(NULL)

  keep <- c(1L, match(random, des$all_factors))
  n <- stats::setNames(unname(counts[keep]), c("Person", paste0("Facet", seq_along(random))))
  if (any(n < 2L)) return(NULL)
  map <- .mfrm_mvgt_anova_interval_design(list(counts = n))
  # Squared MLS corrections require chi-square limits on the proper sides.
  if (any(stats::pchisq(map$df, map$df, lower.tail = FALSE) <= (1 - level) / 2)) return(NULL)
  y <- as.numeric(as.matrix(d[, object$scores, drop = FALSE]) %*% object$weights)
  y <- y - y[1L]
  groups <- ids[keep]
  if (reps > 1 || length(des$fixed_facets)) {
    for (f in des$fixed_facets)
      y <- y * unname(des$fixed_weights[[f]][as.character(d[[f]])])
    id <- .mfrm_mvgt_group(groups)
    y <- as.numeric(rowsum(y, id)) / reps
    groups <- lapply(groups, function(x) x[match(seq_along(y), id)])
  }
  y <- y - mean(y)
  scale <- max(abs(y))
  if (!is.finite(scale) || scale == 0) return(list(available = FALSE, status = "No score variation"))
  subsets <- .mfrm_mvgt_subsets(names(n))
  index <- lapply(subsets, function(s) .mfrm_mvgt_group(groups[s]))
  products <- .mfrm_mvgt_mean_products(matrix(y / scale), subsets, index, map$df)
  ms <- vapply(products, as.numeric, 0)
  # Absolute error includes every term except Person, divided by
  # the number of independent random levels averaged in that term.
  error <- vapply(subsets, function(s) 1 / prod(n[setdiff(s, 1L)]), 0)
  error[1L] <- 0
  .mfrm_mvgt_mls_interval(ms, map, error, level)
}

.mfrm_gstudy_confint_reml <- function(object, parm = NULL, level = 0.95,
                                      component = c("all", "variance_components", "coefficients"),
                                      phi_method = c("auto", "mls", "logit_delta"), ...) {
  if (!is.null(parm) && is.character(parm) && length(parm) == 1L &&
      parm %in% c("all", "variance_components", "coefficients")) {
    component <- parm
    parm <- NULL
  }
  rlang::check_dots_empty()
  if (!is.numeric(level) || is.complex(level) || length(level) != 1L || !is.finite(level) || level <= 0 || level >= 1) {
    stop("`level` must be one finite number strictly between zero and one.", call. = FALSE)
  }
  phi_method <- match.arg(phi_method)
  component <- match.arg(component)
  alpha <- 1.0 - level
  pct_lbls <- paste0(format(100 * c(alpha / 2, 1 - alpha / 2), trim = TRUE), "%")
  vc <- object$variance_components
  V <- object$vc_vcov
  M_tot <- nrow(vc)
  R <- M_tot - 1L
  vc_ci <- matrix(NA_real_, nrow = M_tot, ncol = 2L, dimnames = list(vc$Component, pct_lbls))
  vc_status <- rep("unavailable", M_tot)

  converged <- isTRUE(object$converged)
  can_profile <- converged && component != "coefficients" && is.data.frame(object$data) && !is.null(object$reml_design) &&
    is.finite(object$reml_loglik) && all(object$scores %in% names(object$data))
  if (can_profile) {
    des <- object$reml_design
    cache <- .mfrm_reml_cache(des$X, des$Z_list)
    Y_raw <- as.matrix(object$data[, object$scores, drop = FALSE])
    storage.mode(Y_raw) <- "double"
    y_comp <- as.numeric(Y_raw %*% object$weights)
    zscore <- .mfrm_reml_standardize(y_comp, des$X)
    y_comp <- zscore$y
    Xty <- as.numeric(crossprod(des$X, y_comp))
    yty <- sum(y_comp * y_comp)
    Zty <- if (R > 0L) as.numeric(Matrix::crossprod(cache$Z, y_comp)) else numeric(0)
    ll_max <- object$reml_loglik + (cache$N - cache$p) * log(zscore$scale)
    cutoff <- 0.5 * stats::qchisq(level, df = 1)
    vc_hat <- vc$Estimate / zscore$scale^2
    tot_v <- max(sum(vc_hat), 1e-8)

    profile_opt <- function(start, fn, lower, ws) {
      opt <- stats::nlminb(start, fn, lower = lower,
                           control = list(rel.tol = 1e-8, x.tol = 1e-8, eval.max = 240L, iter.max = 160L))
      if (opt$convergence != 0L) {
        retry <- stats::optim(opt$par, fn, lower = lower, method = "L-BFGS-B",
                              control = list(parscale = pmax(0.01, opt$par), pgtol = 1e-5,
                                             ndeps = rep(1e-5, length(start)), maxit = 250L))
        if (retry$convergence != 0L || retry$value > opt$objective + 1e-6)
          stop("REML profile did not converge.", call. = FALSE)
        opt <- list(par = retry$par, objective = retry$value)
      }
      if (!is.finite(opt$objective) || opt$objective >= 1e30 || any(!is.finite(opt$par)))
        stop("Invalid REML profile.", call. = FALSE)
      ws$par <- opt$par
      -opt$objective
    }

    prof_ll_at <- function(idx, val, env_ws) {
      if (idx == M_tot) {
        if (val <= 0) return(-Inf)
        if (R == 0L) {
          ev <- .mfrm_reml_eval(cache, Zty, Xty, yty, numeric(0), sigma2_e = val)
          return(if (isTRUE(ev$ok)) ev$loglik else -Inf)
        }
        start_u <- if (!is.null(env_ws$par)) env_ws$par else pmax(0.0, vc_hat[seq_len(R)])
        obj_u <- function(s2u) {
          lam <- sqrt(pmax(0.0, s2u) / val)
          ev <- .mfrm_reml_eval(cache, Zty, Xty, yty, lam, sigma2_e = val)
          if (!isTRUE(ev$ok) || !is.finite(ev$loglik)) return(1e30)
          -ev$loglik
        }
        return(profile_opt(start_u, obj_u, rep(0.0, R), env_ws))
      }
      # Fix random component idx at val >= 0; optimize other random components and residual s2e > 0
      other_r <- setdiff(seq_len(R), idx)
      s2e_min <- max(1e-10 * tot_v, 1e-12)
      start_p <- if (!is.null(env_ws$par)) env_ws$par else c(pmax(0.0, vc_hat[other_r]), max(vc_hat[M_tot], s2e_min))
      obj_p <- function(par) {
        s2e <- par[length(par)]
        if (!is.finite(s2e) || s2e <= 0) return(1e30)
        s2u <- numeric(R)
        s2u[idx] <- val
        if (length(other_r) > 0L) s2u[other_r] <- pmax(0.0, par[seq_along(other_r)])
        lam <- sqrt(pmax(0.0, s2u) / s2e)
        ev <- .mfrm_reml_eval(cache, Zty, Xty, yty, lam, sigma2_e = s2e)
        if (!isTRUE(ev$ok) || !is.finite(ev$loglik)) return(1e30)
        -ev$loglik
      }
      profile_opt(start_p, obj_p, c(rep(0.0, length(other_r)), s2e_min), env_ws)
    }

    u_tol <- 1e-8 * tot_v
    for (u in seq_len(M_tot)) {
      ws_lo <- new.env(parent = emptyenv()); ws_lo$par <- NULL
      ws_hi <- new.env(parent = emptyenv()); ws_hi$par <- NULL
      target_lo <- function(v) (prof_ll_at(u, v, ws_lo) - ll_max) + cutoff
      target_hi <- function(v) (prof_ll_at(u, v, ws_hi) - ll_max) + cutoff
      is_bnd <- isTRUE(vc$Boundary[u])
      if (is_bnd) {
        lo <- 0.0
      } else {
        # For the residual, approach zero from above. Evaluating at an
        # arbitrary tiny variance can make the normal equations singular.
        lo_min <- if (u == M_tot) vc_hat[u] / 2 else 0
        repeat {
          t0 <- tryCatch(target_lo(lo_min), error = function(e) NA_real_)
          if (!is.finite(t0) || t0 <= 0 || lo_min <= u_tol) break
          lo_min <- lo_min / 2
        }
        if (!is.finite(t0) || (t0 > 0 && lo_min > 0)) {
          lo <- NA_real_
        } else if (t0 >= 0) {
          lo <- 0.0
          is_bnd <- TRUE
        } else {
          lo <- tryCatch(stats::uniroot(target_lo, c(lo_min, vc_hat[u]), f.lower = t0,
                                        f.upper = cutoff, tol = u_tol)$root,
                         error = function(e) NA_real_)
        }
      }
      se_u <- vc$SE[u] / zscore$scale^2
      hi_step <- max(if (is.finite(se_u) && se_u > 0) 2.5 * se_u else 0.0, 0.25 * tot_v, 1e-3)
      hi <- vc_hat[u] + hi_step
      found_hi <- FALSE
      for (k in seq_len(14L)) {
        tv <- tryCatch(target_hi(hi), error = function(e) NA_real_)
        if (is.finite(tv) && tv < 0) { found_hi <- TRUE; break }
        hi_step <- hi_step * 2.0
        hi <- vc_hat[u] + hi_step
        if (hi > 1e4 * max(1.0, tot_v)) break
      }
      if (found_hi) {
        hi_root <- tryCatch(stats::uniroot(target_hi, c(vc_hat[u], hi), f.lower = cutoff, f.upper = tv, tol = u_tol)$root,
                            error = function(e) NA_real_)
      } else {
        hi_root <- NA_real_
      }
      vc_ci[u, ] <- c(lo, hi_root) * zscore$scale^2
      vc_status[u] <- if (!is.finite(lo)) {
        "unavailable_profile_lower"
      } else if (!is.finite(hi_root)) {
        "unavailable_profile_upper"
      } else if (is_bnd) {
        "reml_profile_boundary"
      } else {
        "reml_profile_likelihood"
      }
    }
  } else if (converged && component != "coefficients") {
    z <- stats::qnorm(1 - alpha / 2)
    for (u in seq_len(M_tot)) {
      if (is.finite(vc$Estimate[u]) && is.finite(vc$SE[u])) {
        vc_ci[u, ] <- pmax(0.0, vc$Estimate[u] + c(-1, 1) * z * vc$SE[u])
        vc_status[u] <- "approximate_truncated_wald"
      }
    }
  }

  # Logit-delta CIs on observed G and Phi
  scales <- object$obs_component_scales
  roles <- vc$Role
  w_univ <- ifelse(roles == "universe", scales, 0.0)
  w_rel <- ifelse(roles == "relative_and_absolute", scales, 0.0)
  w_abs <- ifelse(roles %in% c("relative_and_absolute", "absolute_only"), scales, 0.0)
  z <- stats::qnorm(1 - alpha / 2)
  logit_ci <- function(sp, s_err, w_u, w_e) {
    if (!converged || !is.finite(sp) || sp <= 0 || !is.finite(s_err) || s_err <= 0 ||
        !is.matrix(V) || !all(dim(V) == M_tot)) return(c(NA_real_, NA_real_))
    grad <- w_u / sp - w_e / s_err
    # The approximation conditions on boundary components fixed at zero.
    # A missing covariance between contributing interior terms is unknown.
    use <- grad != 0 & !(vc$Boundary & vc$Estimate == 0)
    if (anyNA(use) || !any(use)) return(c(NA_real_, NA_real_))
    block <- V[use, use, drop = FALSE]
    if (any(!is.finite(block))) return(c(NA_real_, NA_real_))
    v_logit <- as.numeric(crossprod(grad[use], block %*% grad[use]))
    if (!is.finite(v_logit) || v_logit <= 0) return(c(NA_real_, NA_real_))
    eta <- log(sp / s_err)
    stats::plogis(eta + c(-1, 1) * z * sqrt(v_logit))
  }
  coef_ci <- rbind(
    G = logit_ci(object$g_study_summary$UniverseVar, object$g_study_summary$RelErrorVar, w_univ, w_rel),
    Phi = logit_ci(object$g_study_summary$UniverseVar, object$g_study_summary$AbsErrorVar, w_univ, w_abs)
  )
  colnames(coef_ci) <- pct_lbls
  coef_status <- ifelse(rowSums(is.finite(coef_ci)) == 2L, "reml_logit_delta", "unavailable")

  phi_index <- if (component == "all") M_tot + 2L else 2L
  wants_phi <- component != "variance_components" && (is.null(parm) ||
    if (is.character(parm)) "Phi" %in% parm else phi_index %in% as.integer(parm))
  phi_note <- NULL
  if (wants_phi && converged && phi_method != "logit_delta") {
    mls <- .mfrm_reml_phi_mls(object, level)
    if (is.null(mls)) {
      if (phi_method == "mls")
        stop("Phi MLS requires retained scores, a complete balanced crossing with one or two random facets and a supported confidence level.", call. = FALSE)
      phi_note <- "Phi uses the logit delta approximation. Balanced mean-square inference is unavailable for this design, data or level."
    } else if (!isTRUE(mls$available) || !is.finite(object$g_study_summary$Phi)) {
      coef_ci["Phi", ] <- NA_real_
      coef_status["Phi"] <- "unavailable_phi_mls"
      phi_note <- paste("Phi interval unavailable.", mls$status)
    } else {
      coef_ci["Phi", ] <- mls$bounds
      coef_status["Phi"] <- if (mls$formula_complete) "phi_mls" else "phi_mls_enclosure"
      if (!mls$formula_complete) phi_note <- mls$status
    }
  }

  out <- switch(
    component,
    variance_components = vc_ci,
    coefficients = coef_ci,
    all = rbind(vc_ci, coef_ci)
  )
  status <- stats::setNames(c(vc_status, coef_status), c(vc$Component, rownames(coef_ci)))
  if (!is.null(parm)) {
    sel <- if (is.character(parm)) match(parm, rownames(out)) else as.integer(parm)
    out <- out[sel[!is.na(sel)], , drop = FALSE]
  }
  attr(out, "status") <- status[rownames(out)]
  if ("Phi" %in% rownames(out)) {
    if (isTRUE(any(object$facet_levels == 2L)) && all(is.finite(out["Phi", ]))) {
      phi_note <- c(phi_note, "Only two levels of a random facet were observed.",
                    if (coef_status["Phi"] == "reml_logit_delta")
                      "The logit delta interval can be too narrow or miss on the high side."
                    else "One contrast gives little information about variation across levels. The approximate Phi interval can be very wide.")
    }
    if (length(phi_note)) attr(out, "caution") <- paste(phi_note, collapse = " ")
  }
  out
}

.mfrm_d_study_reml <- function(x, design_grid = NULL, weights = NULL, ...) {
  rlang::check_dots_empty()
  des <- x$reml_design
  if (is.null(des)) stop("REML design metadata missing; rerun mfrm_g_study(..., method = 'reml').", call. = FALSE)
  if (is.null(design_grid)) design_grid <- x$d_study[des$random_facets]
  design_grid <- .mfrm_design_grid(design_grid, des$random_facets)
  vc <- x$variance_components
  if (is.null(weights)) {
    return(.mfrm_reml_grid(design_grid, vc$Estimate, des))
  }
  scores <- x$scores
  if (is.matrix(weights)) {
    w_mat <- .mfrm_validate_moments_weights(weights, scores)
    if (any(w_mat < 0)) {
      stop("REML D-Study composite `weights` must be nonnegative with positive column sums.", call. = FALSE)
    }
    res <- lapply(seq_len(ncol(w_mat)), function(k) {
      wk <- w_mat[, k]
      est_vc <- pmax(0.0, vapply(x$components, function(Sig) as.numeric(crossprod(wk, Sig %*% wk)), numeric(1)))
      cbind(data.frame(Composite = colnames(w_mat)[k], stringsAsFactors = FALSE),
            .mfrm_reml_grid(design_grid, est_vc, des))
    })
    out <- do.call(rbind, res)
    rownames(out) <- NULL
    return(out)
  }
  if (!is.numeric(weights) || is.object(weights) || !is.null(dim(weights)) || is.complex(weights))
    stop("Composite `weights` must be numeric.", call. = FALSE)
  if (!is.null(names(weights))) {
    if (anyNA(names(weights)) || anyDuplicated(names(weights)) || !setequal(names(weights), scores)) {
      stop("Named `weights` must match `scores` (", paste(scores, collapse = ", "), ") exactly.", call. = FALSE)
    }
    weights <- weights[scores]
  }
  w_vec <- as.numeric(weights)
  if (length(w_vec) != length(scores) || any(!is.finite(w_vec)) || any(w_vec < 0) || sum(w_vec) <= 0) {
    stop("`weights` must be a nonnegative numeric vector matching `scores` with positive sum.", call. = FALSE)
  }
  est_vc <- pmax(0.0, vapply(x$components, function(Sig) as.numeric(crossprod(w_vec, Sig %*% w_vec)), numeric(1)))
  .mfrm_reml_grid(design_grid, est_vc, des)
}

# Arbitrary allocation-plan D-Study (works across reml, urgenova, anova, minque0)
.mfrm_d_study_plan <- function(x, plan, weights = NULL) {
  single <- is.data.frame(plan)
  if (single) {
    plan_list <- list(Plan_1 = plan)
  } else if (is.list(plan) && length(plan) >= 1L && all(vapply(plan, is.data.frame, logical(1)))) {
    nms <- names(plan)
    if (is.null(nms) || anyNA(nms) || any(!nzchar(nms))) nms <- paste0("Plan_", seq_along(plan))
    plan_list <- stats::setNames(plan, nms)
  } else {
    stop("`plan` must be a data.frame or a non-empty list of data.frames.", call. = FALSE)
  }
  person_col <- x$design$person %||% x$person
  all_facets <- unname(x$design$facets %||% x$facets)
  vc <- x$variance_components
  est_vc <- vc$Estimate
  if (!is.null(weights)) {
    scores <- x$scores
    if (!is.numeric(weights) || is.object(weights) || !is.null(dim(weights)) || is.complex(weights))
      stop("Plan `weights` must be one numeric vector of score weights.", call. = FALSE)
    if (!is.null(names(weights))) {
      if (anyDuplicated(names(weights)) || !setequal(names(weights), scores)) {
        stop("Named `weights` must match `scores` exactly.", call. = FALSE)
      }
      weights <- weights[scores]
    }
    w_vec <- as.numeric(weights)
    if (length(w_vec) != length(scores) || any(!is.finite(w_vec)) || any(w_vec < 0) || sum(w_vec) <= 0) {
      stop("`weights` must be a nonnegative numeric vector matching `scores` with positive sum.", call. = FALSE)
    }
    est_vc <- vapply(x$components, function(Sig) as.numeric(crossprod(w_vec, Sig %*% w_vec)), numeric(1))
    if (isTRUE(x$truncate_negative) || identical(x$method_code, "reml")) est_vc <- pmax(0.0, est_vc)
  }

  # Use the indices that defined the covariance kernels, never the
  # presentation labels (which may be aliases or simply "Residual").
  if (identical(x$method_code, "reml")) {
    des <- x$reml_design
    comp_roles <- des$comp_roles
    comp_facets <- Map(function(r, f) c(des$random_facets[r], f),
                       des$rand_members, des$fixed_members)
    rep_residual <- isTRUE(des$has_replicates)
  } else {
    if (identical(x$method_code, "urgenova")) {
      contains <- vc$ContainsPerson
      comp_facets <- lapply(x$non_person_subsets, function(v) all_facets[v])
      rep_residual <- .mfrm_henderson_has_replicates(x)
    } else {
      subsets <- .mfrm_mvgt_subsets(names(x$design$counts), x$design$nesting)
      contains <- vapply(subsets, function(v) 1L %in% v, logical(1))
      comp_facets <- lapply(subsets, function(v) all_facets[v[v != 1L] - 1L])
      rep_residual <- FALSE
    }
    comp_roles <- ifelse(seq_len(nrow(vc)) == 1L, "universe",
                         ifelse(contains, "relative_and_absolute", "absolute_only"))
  }
  if (length(comp_facets) != nrow(vc) || length(comp_roles) != nrow(vc) ||
      !all(unlist(comp_facets) %in% all_facets) || !any(comp_roles == "universe"))
    stop("Recreate this G-study to recover component membership for the plan.", call. = FALSE)

  eval_one <- function(p_df, p_name) {
    req <- c(person_col, all_facets)
    if (anyDuplicated(names(p_df)) || "Weight" %in% c(req, names(x$design$fixed_weights)))
      stop("Plan columns must be unique. Weight is reserved for numeric row weights.", call. = FALSE)
    miss <- setdiff(req, names(p_df))
    if (length(miss) > 0L) {
      stop("Plan '", p_name, "' is missing column(s): ", paste(miss, collapse = ", "), ".", call. = FALSE)
    }
    if (nrow(p_df) == 0L) stop("Plan '", p_name, "' must have at least one row.", call. = FALSE)
    if (anyNA(p_df[, req, drop = FALSE])) {
      stop("Plan '", p_name, "' cannot contain NA identifiers.", call. = FALSE)
    }
    for (col in req) {
      id <- p_df[[col]]
      if (!is.null(dim(id)) || !is.atomic(id) || any(!nzchar(trimws(as.character(id)))) ||
          (is.numeric(id) && any(!is.finite(id))))
        stop("Plan identifiers must be finite, nonblank labels.", call. = FALSE)
    }
    w_row <- if ("Weight" %in% names(p_df)) {
      ww <- p_df[["Weight"]]
      if (!is.numeric(ww) || is.object(ww) || !is.null(dim(ww)) ||
          is.complex(ww) || any(!is.finite(ww)) || any(ww <= 0))
        stop("Plan '", p_name, "' Weight must be a finite positive numeric vector.", call. = FALSE)
      as.double(ww)
    } else {
      rep(1.0, nrow(p_df))
    }
    p_fac <- factor(p_df[[person_col]])
    p_id <- as.integer(p_fac)
    P_n <- nlevels(p_fac)
    w_eff <- w_row
    fixed_facets_x <- x$design$fixed_facets
    fw_x <- x$design$fixed_weights
    ratings_per_row <- 1L
    if (length(fw_x) && !identical(x$method_code, "reml")) {
      # Moment estimates already describe complete fixed-level composites.
      # A raw plan must reproduce that score in every random cell.
      fixed <- names(fw_x)
      if (!any(fixed %in% names(p_df))) {
        ratings_per_row <- x$design$ratings_per_cell
      } else {
        cell <- .mfrm_group_id(p_df, req)
        if (!all(fixed %in% names(p_df)) ||
            any(vapply(fixed, function(f) !all(as.character(p_df[[f]]) %in% names(fw_x[[f]])), logical(1))) ||
            anyDuplicated(p_df[c(req, fixed)]) || any(tabulate(cell) != x$design$ratings_per_cell))
          stop("Supply each fixed-level combination once per planned cell, or omit all fixed columns for composite rows.", call. = FALSE)
        if (any(w_row != w_row[match(cell, cell)]))
          stop("Weight must be constant within each fixed-level composite. Use fixed_weights to define the score.", call. = FALSE)
      }
    }
    if (identical(x$method_code, "reml") && length(fixed_facets_x) > 0L && !is.null(fw_x)) {
      target_w <- rep(1.0, nrow(p_df))
      pos_lv <- lapply(fixed_facets_x, function(ff) {
        fw_f <- fw_x[[ff]]
        vals_f <- as.character(p_df[[ff]])
        bad_lv <- unique(vals_f[!vals_f %in% names(fw_f)])
        if (length(bad_lv) > 0L) {
          stop("Plan '", p_name, "' contains unknown level(s) for fixed facet '", ff, "': ",
               paste(bad_lv, collapse = ", "), ".", call. = FALSE)
        }
        target_w <<- target_w * unname(fw_f[vals_f])
        names(fw_f)[fw_f > 0]
      })
      names(pos_lv) <- fixed_facets_x
      fc_id <- .mfrm_group_id(p_df, c(person_col, fixed_facets_x))
      rs_fc <- rowsum(w_row, fc_id, reorder = TRUE)
      fc_sum <- numeric(max(fc_id))
      fc_sum[as.integer(rownames(rs_fc))] <- rs_fc[, 1L]
      if (any(!is.finite(fc_sum))) stop("Rescale Weight to avoid overflow.", call. = FALSE)
      w_eff <- (w_row / fc_sum[fc_id]) * target_w
      rs_w <- rowsum(w_eff, p_id, reorder = TRUE)
      w_sum_p <- numeric(P_n)
      w_sum_p[as.integer(rownames(rs_w))] <- rs_w[, 1L]
      if (any(w_sum_p <= 0)) {
        bad_p <- levels(p_fac)[w_sum_p <= 0]
        stop("Plan '", p_name, "' assigns only zero-weight fixed-facet level(s) to ",
             length(bad_p), " person(s) (e.g., ", paste(utils::head(bad_p, 5L), collapse = ", "),
             "). Every person in a fixed-facet D-study plan must cover all positive-weight fixed-facet levels.",
             call. = FALSE)
      }
      req_grid <- expand.grid(pos_lv, stringsAsFactors = FALSE)
      keys <- .mfrm_composite_key(list(req_grid, p_df), fixed_facets_x)
      req_keys <- keys[[1L]]
      req_lbls <- do.call(paste, c(lapply(fixed_facets_x, function(ff) paste0(ff, "=", req_grid[[ff]])), list(sep = ", ")))
      row_fkey <- keys[[2L]]
      miss_p <- integer(0)
      miss_keys_all <- character(0)
      for (pi in seq_len(P_n)) {
        mk <- setdiff(req_keys, unique(row_fkey[p_id == pi]))
        if (length(mk) > 0L) {
          miss_p <- c(miss_p, pi)
          miss_keys_all <- c(miss_keys_all, mk)
        }
      }
      if (length(miss_p) > 0L) {
        bad_p <- levels(p_fac)[miss_p]
        miss_lbls <- req_lbls[match(unique(miss_keys_all), req_keys)]
        stop("Plan '", p_name, "' is missing required positive-weight fixed-facet level(s) for ",
             length(bad_p), " person(s) (e.g., ", paste(utils::head(bad_p, 5L), collapse = ", "),
             "; missing: ", paste(utils::head(miss_lbls, 6L), collapse = "; "),
             "). Every person in a fixed-facet D-study plan must cover all positive-weight fixed-facet levels.",
             call. = FALSE)
      }
    } else {
      rs_w <- rowsum(w_eff, p_id, reorder = TRUE)
      w_sum_p <- numeric(P_n)
      w_sum_p[as.integer(rownames(rs_w))] <- rs_w[, 1L]
    }
    if (any(w_sum_p <= 0)) {
      stop("Plan '", p_name, "' has person(s) with zero total effective weight.", call. = FALSE)
    }
    if (any(!is.finite(w_sum_p))) stop("Rescale Weight to avoid overflow.", call. = FALSE)
    w_norm <- w_eff / w_sum_p[p_id]
    n_rat_p <- tabulate(p_id, nbins = P_n) * ratings_per_row

    M_tot <- nrow(vc)
    mult_mat <- matrix(0.0, nrow = P_n, ncol = M_tot)
    pair_extra <- numeric(M_tot)
    for (j in seq_len(M_tot)) {
      cols_j <- comp_facets[[j]]
      if (rep_residual && j == M_tot) {
        # Independent row noise, unlike an unresolved cell interaction.
        rs <- rowsum(w_norm^2, p_id, reorder = TRUE)
        mult_mat[as.integer(rownames(rs)), j] <- rs[, 1L]
        next
      }
      if (!length(cols_j)) {
        mult_mat[, j] <- 1
        next
      }
      cid <- .mfrm_group_id(p_df, c(person_col, cols_j))
      w_pc <- rowsum(w_norm, cid, reorder = TRUE)[, 1L]
      first <- match(seq_along(w_pc), cid)
      rs <- rowsum(w_pc^2, p_id[first], reorder = TRUE)
      mult_mat[as.integer(rownames(rs)), j] <- rs[, 1L]
      if (P_n > 1L && comp_roles[j] == "absolute_only") {
        # Mean half squared distance between two people's level weights
        # equals the sum of sample variances over levels. Include implicit
        # zeros without enumerating all person pairs or a dense matrix.
        level <- .mfrm_group_id(p_df[first, , drop = FALSE], cols_j)
        avg <- rowsum(w_pc, level, reorder = TRUE)[, 1L] / P_n
        ss <- sum((w_pc - avg[level])^2) + sum((P_n - tabulate(level)) * avg^2)
        pair_extra[j] <- ss / (P_n - 1L)
      }
    }

    u_p <- drop(mult_mat[, comp_roles == "universe", drop = FALSE] %*% est_vc[comp_roles == "universe"])
    rel_p <- drop(mult_mat[, comp_roles == "relative_and_absolute", drop = FALSE] %*%
                    est_vc[comp_roles == "relative_and_absolute"])
    abs_p <- drop(mult_mat[, comp_roles %in% c("relative_and_absolute", "absolute_only"), drop = FALSE] %*%
                    est_vc[comp_roles %in% c("relative_and_absolute", "absolute_only")])
    u_bar <- mean(u_p)
    rel_bar <- mean(rel_p)
    abs_bar <- mean(abs_p)
    met <- .mfrm_gstudy_metrics(u_bar, rel_bar, abs_bar)
    pair_var <- if (P_n > 1L) rel_bar + sum(pair_extra * est_vc) else NA_real_
    pair <- .mfrm_gstudy_metrics(u_bar, pair_var, abs_bar)
    met$PairErrorVar <- pair_var
    met$PairG <- pair$G
    met$PairGStatus <- if (P_n > 1L) pair$GStatus else "At least two people required"
    rel_sem_p <- ifelse(is.finite(rel_p) & rel_p >= 0, sqrt(rel_p), NA_real_)
    abs_sem_p <- ifelse(is.finite(abs_p) & abs_p >= 0, sqrt(abs_p), NA_real_)
    p_tbl <- data.frame(
      Plan = p_name,
      Person = levels(p_fac),
      Ratings = n_rat_p,
      UniverseVar = u_p,
      RelErrorVar = rel_p,
      AbsErrorVar = abs_p,
      RelSEM = rel_sem_p,
      AbsSEM = abs_sem_p,
      stringsAsFactors = FALSE
    )
    row <- cbind(
      data.frame(
        Plan = p_name,
        Persons = P_n,
        TotalRatings = sum(n_rat_p),
        MeanRatingsPerPerson = mean(n_rat_p),
        MinRatingsPerPerson = min(n_rat_p),
        MaxRatingsPerPerson = max(n_rat_p),
        MinRelSEM = if (any(is.finite(rel_sem_p))) min(rel_sem_p, na.rm = TRUE) else NA_real_,
        MaxRelSEM = if (any(is.finite(rel_sem_p))) max(rel_sem_p, na.rm = TRUE) else NA_real_,
        MinAbsSEM = if (any(is.finite(abs_sem_p))) min(abs_sem_p, na.rm = TRUE) else NA_real_,
        MaxAbsSEM = if (any(is.finite(abs_sem_p))) max(abs_sem_p, na.rm = TRUE) else NA_real_,
        stringsAsFactors = FALSE
      ),
      met
    )
    list(row = row, person = p_tbl)
  }

  results <- Map(eval_one, plan_list, names(plan_list))
  out <- do.call(rbind, lapply(results, `[[`, "row"))
  rownames(out) <- NULL
  person_sem <- do.call(rbind, lapply(results, `[[`, "person"))
  rownames(person_sem) <- NULL
  attr(out, "person_sem") <- person_sem
  out
}

.mfrm_gstudy_print_reml <- function(x, ...) {
  cat(sprintf(
    "Generalizability (G-Study) / Decision (D-Study) [%s | N = %d ratings, %d persons | REML logLik = %s | %.4f s]\n",
    x$method, x$n_obs, x$n_person,
    if (is.finite(x$reml_loglik)) sprintf("%.2f", x$reml_loglik) else "NA",
    x$elapsed_sec %||% NA_real_
  ))
  if (!is.null(x$nesting) && length(x$nesting) > 0L) {
    cat("  Nesting:", paste(paste0(names(x$nesting), " : ", unname(x$nesting)), collapse = ", "), "\n")
  }
  if (!is.null(x$design$fixed_facets) && length(x$design$fixed_facets) > 0L) {
    cat(" ", x$design$score_convention, "\n")
  }
  if (length(x$scores) > 1L) {
    cat("  Composite Scores:", paste(sprintf("%s (w=%.2f)", x$scores, x$weights), collapse = ", "), "\n")
  }
  cat("\nVariance Components:\n")
  vc_disp <- x$variance_components[, c("Component", "Estimate", "SE", "PercentVariance", "Role", "Boundary")]
  vc_disp$Estimate <- round(vc_disp$Estimate, 4)
  vc_disp$SE <- round(vc_disp$SE, 4)
  vc_disp$PercentVariance <- round(vc_disp$PercentVariance, 2)
  print(vc_disp, row.names = FALSE)
  cat(sprintf(
    "\nObserved Design: G = %.4f (RelSEM = %.4f), Phi = %.4f (AbsSEM = %.4f)\n",
    x$g_study_summary$G, x$g_study_summary$RelSEM,
    x$g_study_summary$Phi, x$g_study_summary$AbsSEM
  ))
  cat("  G:", x$g_study_summary$GStatus, "| Phi:", x$g_study_summary$PhiStatus, "\n")
  invisible(x)
}
