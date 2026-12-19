# An adjacent-category crossing is location + centered step on the ability
# scale. A positive multiplier on the full predictor cancels at the crossing.
# Restrict the map to the requested cells and omit slope/population columns.
.mfrm_threshold_map <- function(cal, rows, use) {
  enc <- cal$encoding
  d <- enc$step_design
  lay <- cal$layout
  K <- enc$n_cat - 1L
  L <- matrix(0, length(use) * K, lay$step_start + lay$step_len)
  for (f in which(lay$facet_len > 0L)) {
    cols <- lay$facet_start[f] + seq_len(lay$facet_len[f])
    ids <- rep(rows$idx[[f]][use], each = K)
    L[, cols] <- -enc$facet_signs[f] * .mfrm_facet_basis(enc, f, ids)
  }
  if (K == 1L) return(L)
  if (d$type == "additive") {
    X <- .mfrm_additive_cells(rows$i[use], rows$j[use], d$sizes)
    L[, lay$step_start + seq_len(lay$step_len)] <- kronecker(X, stats::contr.sum(K))
  } else {
    # Each observed cell owns K - 1 free steps. The last is minus their sum.
    base <- lay$step_start + (rows$group[use] - 1L) * (K - 1L)
    last <- seq_along(use) * K
    for (k in seq_len(K - 1L)) {
      L[cbind(last - K + k, base + k)] <- 1
      L[cbind(last, base + k)] <- -1
    }
  }
  L
}

.mfrm_threshold_components <- function(cal, rows, use) {
  d <- cal$encoding$step_design
  K <- cal$encoding$n_cat - 1L
  if (K == 1L) return(matrix(0, length(use), 3L))
  lay <- cal$layout
  free <- cal$parameters$xi_est[lay$step_start + seq_len(lay$step_len)]
  beta <- matrix(free, ncol = K - 1L, byrow = TRUE)
  beta <- cbind(beta, -rowSums(beta))
  X <- .mfrm_additive_cells(rows$i[use], rows$j[use], d$sizes)
  A <- 1L + seq_len(d$sizes[1L] - 1L)
  B <- d$sizes[1L] + seq_len(d$sizes[2L] - 1L)
  part <- function(cols) as.vector(t(X[, cols, drop = FALSE] %*% beta[cols, , drop = FALSE]))
  cbind(part(1L), part(A), part(B))
}

# Incidence rank describes the observed assignment only. A positive difference
# is necessary, but does not by itself authorize a likelihood-ratio test.
.mfrm_step_restrictions <- function(enc) {
  d <- enc$step_design
  df <- d$pair_df - d$additive_df
  status <- if (enc$n_cat == 2L) "binary" else if (!df) "no_cycle" else "positive_rank_difference"
  list(additive = d$additive_df, pair = d$pair_df, difference = df, status = status)
}

#' @export
mfrm_step_thresholds <- function(fit, newdata = NULL, level = 0.95,
                                 se_type = c("model", "sandwich"), covariance = FALSE) {
  .mfrm_validate_fit(fit)
  cal <- fit$step_calibration
  if (is.null(cal)) stop("Supply a fit made with 'step_formula'.", call. = FALSE)
  se_type <- match.arg(se_type)
  if (is.null(newdata)) newdata <- cal$encoding$step_design$cells
  if (is.data.frame(newdata) && !is.null(fit$encoding$trimmed_ids))
    newdata <- .mfrm_normalize_ids(newdata, intersect(fit$encoding$base_facets, names(newdata)))$data
  V <- fit[[paste0("xi_covariance_", se_type)]]
  cols <- seq_len(cal$layout$step_start + cal$layout$step_len)
  ready <- .mfrm_readiness(fit)
  if (ready$ready && is.matrix(V) && all(dim(V) >= length(cols)))
    cal$covariance[[se_type]] <- V[cols, cols, drop = FALSE]
  result <- .mfrm_step_thresholds(cal, newdata, level, se_type, covariance)
  if (!ready$ready) {
    missing <- result$table$IntervalStatus == "covariance_unavailable"
    result$table$IntervalStatus[missing] <- "review_required"
  }
  result$readiness <- ready
  result
}

# Internal pointwise Wald intervals. The optional covariance follows the table
# row order, including repeated targets. Withheld rows remain missing.
.mfrm_step_thresholds <- function(cal, newdata = cal$encoding$step_design$cells,
                                  level = 0.95, se_type = c("model", "sandwich"),
                                  covariance = FALSE) {
  .mfrm_validate_interval_level(level)
  se_type <- match.arg(se_type)
  if (!is.logical(covariance) || length(covariance) != 1L || is.na(covariance)) {
    stop("'covariance' must be TRUE or FALSE.", call. = FALSE)
  }
  rows <- .mfrm_step_rows(cal, newdata)
  enc <- cal$encoding
  d <- enc$step_design
  K <- enc$n_cat - 1L
  cell <- rep(seq_len(nrow(newdata)), each = K)
  k <- rep(seq_len(K), nrow(newdata))
  n <- length(cell)
  labels <- names(d$cells)
  tab <- data.frame(Row = cell, Group = rows$group[cell],
                    FacetA = rep(labels[1L], n), LevelA = as.character(newdata[[labels[1L]]])[cell],
                    FacetB = rep(labels[2L], n), LevelB = as.character(newdata[[labels[2L]]])[cell],
                    From = enc$rating_min + k - 1L, To = enc$rating_min + k,
                    Status = rows$status[cell], IntervalStatus = rows$status[cell],
                    stringsAsFactors = FALSE)
  # A known pair outside the calibration has zero observations. Unknown
  # levels and older calibrations without saved counts have missing counts.
  if (!is.null(cal$support)) {
    s <- cal$support
    g <- tab$Group
    absent <- is.na(g) & !is.na(rows$i[cell]) & !is.na(rows$j[cell])
    tab$Persons <- s$persons[g]
    tab$Ratings <- unname(rowSums(s$counts)[g])
    tab$FromCount <- s$counts[cbind(g, k)]
    tab$ToCount <- s$counts[cbind(g, k + 1L)]
    for (name in c("Persons", "Ratings", "FromCount", "ToCount")) tab[[name]][absent] <- 0L
    # The audit concerns the centered step, not the entire crossing.
    bad <- cal$audit$unidentified
    tab$StepUnidentified <- if (is.null(bad)) rep(NA, n) else bad[(g - 1L) * K + k]
  }
  for (name in c("Location", "Step", "Estimate", "SE", "Lower", "Upper")) tab[[name]] <- rep(NA_real_, n)
  if (d$type == "additive") {
    for (name in c("Common", "DeviationA", "DeviationB")) tab[[name]] <- rep(NA_real_, n)
  }
  V <- cal$covariance[[se_type]]
  have_V <- is.matrix(V) && all(is.finite(V)) && isSymmetric(unname(V), tol = 1e-8)
  C <- if (covariance) matrix(NA_real_, n, n)
  z <- stats::qnorm((1 - level) / 2, lower.tail = FALSE)
  # Only a request for cross-cell covariance needs all target rows at once.
  use <- rows$use
  blocks <- if (covariance) list(use) else split(use, ceiling(seq_along(use) / 128L))
  for (ids in blocks) {
    if (!length(ids)) next
    at <- rep((ids - 1L) * K, each = K) + seq_len(K)
    cum <- rows$cumulative[rows$lookup[ids], , drop = FALSE]
    tab$Location[at] <- rep(rows$location[ids], each = K)
    tab$Step[at] <- as.vector(t(cum[, -1L, drop = FALSE] - cum[, -(K + 1L), drop = FALSE]))
    tab$Estimate[at] <- tab$Location[at] + tab$Step[at]
    if (d$type == "additive") {
      tab[at, c("Common", "DeviationA", "DeviationB")] <- .mfrm_threshold_components(cal, rows, ids)
    }
    tab$IntervalStatus[at] <- "covariance_unavailable"
    if (!have_V) next
    L <- .mfrm_threshold_map(cal, rows, ids)
    LV <- L %*% V
    variance <- rowSums(LV * L)
    fixed <- rowSums(abs(L)) == 0
    ok <- !fixed & is.finite(variance) & variance > 0
    tab$IntervalStatus[at[fixed]] <- "fixed"
    tab$IntervalStatus[at[!fixed & !ok]] <- "invalid_variance"
    target <- at[ok]
    tab$IntervalStatus[target] <- "available"
    tab$SE[target] <- sqrt(variance[ok])
    tab$Lower[target] <- tab$Estimate[target] - z * tab$SE[target]
    tab$Upper[target] <- tab$Estimate[target] + z * tab$SE[target]
    if (covariance && any(ok)) {
      C[target, target] <- tcrossprod(LV[ok, , drop = FALSE], L[ok, , drop = FALSE])
    }
  }
  list(table = tab, covariance = C, level = level, se_type = se_type, structure = d$type,
       by_facet = cal$support$by_facet, audit_reason = cal$audit$reason,
       restrictions = .mfrm_step_restrictions(enc))
}
