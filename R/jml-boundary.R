# In the ordinary block-Schur JML fit, extreme persons contribute no structural
# likelihood. Other persons each have a free intercept, including with anchors.
.mfrm_ordinary_jml <- function(fit) {
  identical(fit$method, "JML") && fit$model %in% c("RSM", "PCM") &&
    !any(c(fit$control$facet_l2_pen, fit$control$slope_l2_pen) > 0)
}

# Rows in one graph component must take the same value. Return the structural
# directions satisfying those equalities, in the fitted facet and step coordinates.
.mfrm_equal_bound_space <- function(bounds, component) {
  q <- ncol(bounds)
  first <- match(component, component)
  rows <- which(first != seq_along(first))
  if (!length(rows) || !q) return(diag(q))
  E <- bounds[rows, , drop = FALSE] - bounds[first[rows], , drop = FALSE]
  scale <- apply(abs(E), 1L, max)
  E <- E[scale > 0, , drop = FALSE] / scale[scale > 0]
  if (!nrow(E)) return(diag(q))
  # A full-rank subset certifies the same null space on large crossed designs.
  if (nrow(E) > 8L * q) {
    sample <- round(seq(1, nrow(E), length.out = 4L * q))
    if (qr(t(E[sample, , drop = FALSE]), tol = 1e-10)$rank == q)
      return(matrix(0, q, 0L))
  }
  decomp <- qr(t(E), tol = 1e-10)
  qr.Q(decomp, complete = TRUE)[, seq_len(q) > decomp$rank, drop = FALSE]
}

.mfrm_bound_components <- function(graph) {
  # With an explicit diagonal this block triangular decomposition is the SCC partition.
  blocks <- Matrix::dmperm(graph, nAns = 4L)
  out <- integer(nrow(graph))
  out[blocks$p] <- rep.int(seq_along(diff(blocks$r)), diff(blocks$r))
  out
}

.mfrm_cone_max <- function(D, objective) {
  scale <- max(abs(objective), 0)
  if (!scale || !nrow(D)) return(list(value = if (scale) scale else 0, ok = TRUE))
  # Split signed free coordinates and bound their total absolute magnitude by one.
  q <- ncol(D)
  triplet <- Matrix::summary(D)
  entries <- rbind(cbind(triplet$i, triplet$j, triplet$x),
                   cbind(triplet$i, triplet$j + q, -triplet$x),
                   cbind(nrow(D) + 1L, seq_len(2L * q), 1))
  sol <- lpSolve::lp("max", c(objective, -objective) / scale, dense.const = entries,
    const.dir = c(rep(">=", nrow(D)), "<="), const.rhs = c(numeric(nrow(D)), 1))
  if (sol$status != 0L || !is.finite(sol$objval)) return(list(ok = FALSE))
  direction <- sol$solution[seq_len(q)] - sol$solution[q + seq_len(q)]
  valid <- all(is.finite(direction)) && sum(abs(direction)) <= 1 + 1e-8 &&
    min(D %*% direction) >= -1e-8 &&
    abs(sum(direction * objective / scale) - sol$objval) <= 1e-8
  list(value = sol$objval * scale, ok = valid)
}

.mfrm_jml_boundary <- function(fit) {
  enc <- fit$encoding
  lay <- fit$xi_layout
  result <- list(detected = FALSE, status = "finite_identified", audit_version = 3L)
  required <- c("facet_mat0", "person0", "score0", "step_group0", "step_cat_min", "step_cat_max", "weight")
  if (is.null(lay$n_xi) || !all(required %in% names(enc)) ||
      length(fit$person$ExtremeFlag) != enc$n_person || length(enc$score0) != nrow(enc$facet_mat0)) {
    result$status <- "information_unavailable"
    return(result)
  }
  if (!lay$n_xi) return(result)
  rows <- which(enc$weight > 0 & fit$person$ExtremeFlag[enc$person0 + 1L] == 0L)
  if (!length(rows)) {
    result$status <- "no_identifying_ratings"
    result$flat <- diag(lay$n_xi)
    return(result)
  }
  cell_key <- do.call(paste, c(as.list(as.data.frame(enc$facet_mat0[rows, , drop = FALSE])),
                               list(enc$step_group0[rows])))
  first <- which(!duplicated(cell_key))
  cell <- match(cell_key, cell_key[first])
  first <- rows[first]
  ncell <- length(first)
  group <- enc$step_group0[first] + 1L
  location <- do.call(cbind, lapply(seq_along(enc$facets), function(f)
    enc$facet_signs[f] * .mfrm_facet_basis(enc, f)[enc$facet_mat0[first, f] + 1L, , drop = FALSE]))
  y <- enc$score0[rows]
  person <- match(enc$person0[rows], unique(enc$person0[rows]))
  np <- max(person)
  K <- enc$n_cat - 1L

  steps <- .mfrm_step_basis(enc, lay)
  # A leading zero per ladder also handles restricted category ranges.
  cumulative <- do.call(rbind, lapply(seq_len(enc$n_step_groups), function(g) {
    a <- steps[(g - 1L) * K + seq_len(K), , drop = FALSE]
    if (ncol(a)) a <- matrix(apply(a, 2L, cumsum), K, ncol(a))
    rbind(numeric(ncol(a)), a)
  }))
  min_k <- enc$step_cat_min[group[cell]]
  max_k <- enc$step_cat_max[group[cell]]
  compare <- function(i, k) {
    key <- cell[i] + as.double(ncell) * (pmin(y[i], k) + (K + 1) * pmax(y[i], k))
    cbind(key = key, person = person[i], lower = y[i] > k)
  }
  # An observed-versus-alternative logit bounds the person's direction above
  # or below the intervening mean step minus the signed facet location.
  # Full rank even on adjacent comparisons proves that all structural directions
  # vanish. Anything less requires all admissible categories.
  passes <- if (K > 1L) c(TRUE, FALSE) else FALSE
  for (adjacent in passes) {
    if (adjacent) {
      down <- which(y > min_k)
      up <- which(y < max_k)
      edges <- rbind(compare(down, y[down] - 1L), compare(up, y[up] + 1L))
    } else {
      edges <- do.call(rbind, lapply(0:K, function(k)
        compare(which(y != k & k >= min_k & k <= max_k), k)))
    }
    edges <- unique(edges)
    keys <- unique(edges[, "key"])
    cidx <- as.integer((keys - 1) %% ncell + 1)
    pair <- (keys - cidx) / ncell
    lo <- as.integer(pair %% (K + 1))
    hi <- as.integer(pair %/% (K + 1))
    base <- (group[cidx] - 1L) * (K + 1L) + 1L
    bounds <- cbind(-location[cidx, , drop = FALSE],
                    (cumulative[base + hi, , drop = FALSE] - cumulative[base + lo, , drop = FALSE]) / (hi - lo))
    units <- apply(abs(bounds), 2L, max)
    units[units == 0] <- 1
    bounds <- sweep(bounds, 2L, units, "/")
    node <- np + match(edges[, "key"], keys)
    lower <- edges[, "lower"] == 1L
    from <- ifelse(lower, node, edges[, "person"])
    to <- ifelse(lower, edges[, "person"], node)
    nodes <- seq_len(np + length(keys))
    graph <- Matrix::sparseMatrix(i = c(nodes, from), j = c(nodes, to))
    component <- .mfrm_bound_components(graph)
    bc <- component[np + seq_along(keys)]
    space <- .mfrm_equal_bound_space(bounds, bc)
    if (!ncol(space)) return(result)
  }

  # On cycles every inequality is an equality. Keep one value per component.
  # A component containing only a person still needs one free ability direction.
  nc <- max(component)
  ref <- match(seq_len(nc), bc)
  free <- which(is.na(ref))
  values <- matrix(0, nc, ncol(space))
  values[!is.na(ref), ] <- bounds[stats::na.omit(ref), , drop = FALSE] %*% space
  values <- cbind(Matrix::Matrix(values, sparse = TRUE),
    Matrix::sparseMatrix(i = free, j = seq_along(free), dims = c(nc, length(free))))
  cross <- unique(cbind(component[from], component[to]))
  cross <- cross[cross[, 1L] != cross[, 2L], , drop = FALSE]
  D <- methods::as(Matrix::drop0(values[cross[, 2L], , drop = FALSE] -
                                   values[cross[, 1L], , drop = FALSE], tol = 1e-12), "dgCMatrix")
  D <- D[Matrix::rowSums(abs(D)) > 0, , drop = FALSE]
  # Equality on every edge gives precisely the directions of constant likelihood.
  weak <- .mfrm_bound_components(graph | Matrix::t(graph))
  flat <- .mfrm_equal_bound_space(bounds, weak[np + seq_along(keys)])
  gain <- .mfrm_cone_max(D, Matrix::colSums(D))
  if (!gain$ok) {
    result$status <- "solver_unavailable"
    return(result)
  }
  result$units <- units
  result$detected <- gain$value > 1e-8
  result$status <- if (result$detected) "no_finite_structural_mle" else
    if (ncol(flat)) "structural_nonidentification" else "finite_identified"
  if (ncol(flat)) result$flat <- flat
  if (result$detected) {
    result$space <- space
    result$inequalities <- D
  }
  result
}

.mfrm_jml_contrast_status <- function(audit, target) {
  if (audit$status %in% c("information_unavailable", "solver_unavailable")) return("boundary_check_unavailable")
  if (length(audit$units)) target <- target / audit$units
  size <- max(abs(target), 0)
  if (!size) return("fixed_by_design")
  target <- target / size
  if (length(audit$flat) && max(abs(crossprod(audit$flat, target))) > 1e-8)
    return("unidentified_contrast")
  if (isTRUE(audit$detected)) {
    D <- audit$inequalities
    w <- c(drop(crossprod(audit$space, target)), numeric(ncol(D) - ncol(audit$space)))
    if (max(abs(w)) > 1e-8) for (sign in c(1, -1)) {
      check <- .mfrm_cone_max(D, sign * w)
      if (!check$ok) return("boundary_check_unavailable")
      if (check$value > 1e-8) return("no_finite_contrast_mle")
    }
  }
  ""
}

# All retained non-extreme ratings contribute to the same shared or PCM steps.
# For a pure location alias, profile out person intercepts and invert information
# only on the identified space. Verify the score there before using the endpoint.
.mfrm_jml_identified_vcov <- function(fit, audit) {
  enc <- fit$encoding
  lay <- fit$xi_layout
  flat <- audit$flat
  if (length(audit$units)) flat <- flat / audit$units
  Z <- qr.Q(qr(flat), complete = TRUE)[, seq_len(lay$n_xi) > ncol(flat), drop = FALSE]
  if (!ncol(Z)) return(NULL)
  rows <- which(enc$weight > 0 & fit$person$ExtremeFlag[enc$person0 + 1L] == 0L)
  p <- stats::predict(fit, type = "probs")[rows, , drop = FALSE]
  if (any(!is.finite(p)) || any(abs(rowSums(p) - 1) > 1e-8)) return(NULL)
  person <- enc$person0[rows]
  group <- enc$step_group0[rows] + 1L
  y <- enc$score0[rows]
  K <- ncol(p) - 1L
  location <- do.call(cbind, lapply(seq_along(enc$facets), function(f)
    enc$facet_signs[f] * .mfrm_facet_basis(enc, f)[enc$facet_mat0[rows, f] + 1L, , drop = FALSE]))
  location <- location %*% Z[seq_len(lay$step_start), , drop = FALSE]
  step <- .mfrm_step_basis(enc, lay) %*% Z[lay$step_start + seq_len(lay$step_len), , drop = FALSE]
  delta <- location * 0
  mean_x <- observed <- cross <- delta
  second <- matrix(0, ncol(Z), ncol(Z))
  mean_y <- drop(p %*% (0:K))
  for (k in seq_len(K)) {
    delta <- delta + location - step[(group - 1L) * K + k, , drop = FALSE]
    mean_x <- mean_x + p[, k + 1L] * delta
    second <- second + crossprod(delta, p[, k + 1L] * delta)
    cross <- cross + (p[, k + 1L] * (k - mean_y)) * delta
    observed[y == k, ] <- delta[y == k, , drop = FALSE]
  }
  U <- rowsum(cross, person)
  Ipp <- rowsum(drop(p %*% (0:K)^2) - mean_y^2, person)[, 1L]
  if (any(!is.finite(Ipp) | Ipp <= 0)) return(NULL)
  H <- second - crossprod(mean_x) - crossprod(U, U / Ipp)
  R <- tryCatch(chol((H + t(H)) / 2), error = function(e) NULL)
  if (is.null(R)) return(NULL)
  gp <- rowsum(y - mean_y, person)[, 1L]
  gx <- colSums(observed - mean_x) - drop(crossprod(U, gp / Ipp))
  V <- chol2inv(R)
  decrement <- sum(gp^2 / Ipp) + drop(crossprod(gx, V %*% gx))
  if (!is.finite(decrement) || decrement > 1e-6) return(NULL)
  Z %*% V %*% t(Z)
}
