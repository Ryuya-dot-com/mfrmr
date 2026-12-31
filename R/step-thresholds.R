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

# Count only the original calibration rows. Requested projections and repeated
# targets in newdata must not change the category-use diagnostics.
.mfrm_unused_step_categories <- function(cal) {
  s <- cal$support
  if (is.null(s)) return(NULL)
  cells <- cal$encoding$step_design$cells
  labels <- names(cells)
  unused <- function(counts, facet = NULL) {
    ij <- which(counts == 0L, arr.ind = TRUE)
    i <- ij[, 1L]
    j <- ij[, 2L]
    pair <- is.null(facet)
    n <- length(i)
    data.frame(Scope = rep(if (pair) "pair" else "facet", n),
      FacetA = rep(if (pair) labels[1L] else facet, n),
      LevelA = if (pair) cells[[1L]][i] else rownames(counts)[i],
      FacetB = rep(if (pair) labels[2L] else NA_character_, n),
      LevelB = if (pair) cells[[2L]][i] else rep(NA_character_, n),
      Category = .mfrm_rating_values(cal$encoding)[j],
      Interior = j > 1L & j < ncol(counts),
      Ratings = unname(rowSums(counts)[i]), stringsAsFactors = FALSE, row.names = NULL)
  }
  rbind(unused(s$by_facet[[1L]], labels[1L]), unused(s$by_facet[[2L]], labels[2L]),
        unused(s$counts))
}

.mfrm_step_precision_note <- function(cal) {
  if (identical(cal$status, "ready") && identical(cal$encoding$model, "GPCM"))
    "Small discriminations can give very wide crossing intervals. Check Discrimination and IntervalWidth in mfrm_step_thresholds(fit)$table."
}

.mfrm_step_use_note <- function(cal, readiness) {
  if (is.null(cal)) return(NULL)
  status <- switch(cal$status,
    ready = if (isTRUE(readiness$ready)) "The step calibration passed its identification check." else
      "The steps passed the identification check. Crossing intervals are withheld pending fit review.",
    optimizer_not_converged = "The optimizer did not converge. Crossings are withheld.",
    calibration_not_identified = "The step calibration is not identified. Crossings are withheld.",
    "The step calibration could not be verified. Inspect the audit reason.")
  if (isTRUE(readiness$ready))
    status <- paste(c(status, .mfrm_step_precision_note(cal)), collapse = " ")
  s <- cal$support
  if (is.null(s)) return(status)
  counts <- c(s$by_facet, list(pairs = s$counts))
  missing <- vapply(counts, function(x) sum(rowSums(x == 0L) > 0L), integer(1))
  if (!any(missing)) return(status)
  totals <- vapply(counts, nrow, integer(1))
  labels <- c(paste(names(s$by_facet), "levels"), "observed pairs")
  paste(status, "Unused categories in",
        paste0(paste(sprintf("%d/%d %s", missing, totals, labels), collapse = ", "), "."),
        "Inspect mfrm_step_thresholds(fit)$unused_categories.")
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
  ready <- .mfrm_test_readiness(fit)
  if (!ready$ready) cal$covariance <- NULL
  if (ready$ready && is.matrix(V) && all(dim(V) >= length(cols)))
    cal$covariance[[se_type]] <- V[cols, cols, drop = FALSE]
  result <- .mfrm_step_thresholds(cal, newdata, level, se_type, covariance)
  if (!ready$ready) {
    missing <- result$table$IntervalStatus == "covariance_unavailable"
    result$table$IntervalStatus[missing] <- "review_required"
  }
  result$readiness <- ready
  result$unused_categories <- .mfrm_unused_step_categories(cal)
  result$precision_note <- .mfrm_step_precision_note(cal)
  if (se_type == "sandwich") result$interval_note <- .mfrm_sandwich_note()
  result$converged <- isTRUE(fit$converged)
  class(result) <- "mfrm_step_thresholds"
  result
}

#' @export
print.mfrm_step_thresholds <- function(x, ...) {
  tab <- x$table
  cat(sprintf("Adjacent-category crossings (%s steps)\n",
              if (x$structure == "pair") "pair-specific" else "additive"))
  cat("  Optimizer converged =", x$converged, "| Fit inference =", x$readiness$status, "\n")
  if (length(x$readiness$reason_codes))
    cat("  Review reasons =", paste(x$readiness$reason_codes, collapse = ", "), "\n")
  if ("structural_likelihood_boundary" %in% x$readiness$reason_codes)
    cat("  A likelihood boundary prevents a finite calibration.\n")
  if (!nrow(tab)) {
    cat("  No crossings requested.\n")
    return(invisible(x))
  }
  counts <- function(status) {
    n <- table(status)
    paste(n, names(n), collapse = ", ")
  }
  cat("  Crossings =", counts(tab$Status), "\n")
  available <- tab$IntervalStatus == "available"
  cat(sprintf("  %g%% intervals (%s) available for %d/%d crossings\n",
              100 * x$level, x$se_type, sum(available), nrow(tab)))
  if (any(!available) && !identical(tab$Status, tab$IntervalStatus))
    cat("  Without intervals =", counts(tab$IntervalStatus[!available]), "\n")
  if (any(tab$IntervalStatus == "review_required"))
    cat("  Treat estimates in $table as diagnostic until the fit passes review.\n")
  if (any(available)) {
    i <- which.max(tab$IntervalWidth)
    a <- tab[i, ]
    cat(sprintf("  Widest interval at table row %d (%s)\n", i, a$Status))
    cat(sprintf("    %s = %s | %s = %s | %s -> %s\n",
                a$FacetA, a$LevelA, a$FacetB, a$LevelB, a$From, a$To))
    if (a$Status == "additive_projection")
      cat("    This pair was unobserved. The estimate assumes additive steps.\n")
    else if (!is.null(a$Persons))
      cat(sprintf("    Persons = %d | Ratings at %s = %d | Ratings at %s = %d\n",
                  a$Persons, a$From, a$FromCount, a$To, a$ToCount))
    cat(sprintf("    Estimate = %.4g [%.4g, %.4g] | Width = %.4g | Discrimination = %.4g\n",
                a$Estimate, a$Lower, a$Upper, a$IntervalWidth, a$Discrimination))
    cat("  Compare the width with meaningful differences on the ability scale.\n")
    if (length(x$interval_note)) cat("  ", x$interval_note, "\n", sep = "")
  }
  cat("  See $table for all requested crossings and $readiness for fit checks.\n")
  invisible(x)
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
                    From = .mfrm_rating_values(enc)[k], To = .mfrm_rating_values(enc)[k + 1L],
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
  tab$Discrimination <- rep(NA_real_, n)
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
    tab$Discrimination[at] <- rep(rows$alpha[ids], each = K)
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
  tab$IntervalWidth <- tab$Upper - tab$Lower
  list(table = tab, covariance = C, level = level, se_type = se_type, structure = d$type,
       by_facet = cal$support$by_facet, audit_reason = cal$audit$reason,
       restrictions = .mfrm_step_restrictions(enc))
}
