# For a common complete RSM panel, reflecting grades and negating logits
# preserves the likelihood when its sufficient counts are mirror images.
# Then the middle total has zero location and a symmetric reference curve.
# Two centred binary levels are already opposites without paired counts
# (unless the EAP population location is estimated).
.mfrm_fair_midpoint <- function(fit) {
  e <- fit$encoding
  if (!identical(e$model, "RSM") || length(e$facets) != 1L ||
      any(e$weight != 1) || !is.null(e$person_anchor) ||
      any(unlist(e$anchor_fixed) != 0) || any(e$facet_noncenter != 0) ||
      isTRUE(e$has_custom_facet_map) || isTRUE(e$has_custom_step_map) ||
      !is.null(e$category_support) || isTRUE(e$center_jml_persons) ||
      length(setdiff(e$pop_col_names, "(Intercept)"))) return(NULL)
  n <- e$n_person
  j <- e$facet_n_levels[1L]
  k <- e$n_cat - 1L
  if (length(e$score0) != n * as.double(j) || (j * k) %% 2L ||
      anyDuplicated(e$person0 + as.double(n) * e$facet_mat0[, 1L])) return(NULL)
  levels <- .mfrm_rating_values(e)
  middle <- levels[1L] / 2 + levels[k + 1L] / 2
  if (any(levels / 2 + rev(levels) / 2 != middle)) return(NULL)
  totals <- rowsum(e$score0, e$person0)[, 1L]
  if (j != 2L || k != 1L ||
      (identical(fit$method, "MML") && !identical(fit$population$mode, "fixed"))) {
    symmetric <- function(x, limit) {
      x <- sort(x)
      all(x + rev(x) == limit)
    }
    counts <- tabulate(e$score0 + 1L, k + 1L)
    if (!symmetric(totals, j * k) || any(counts != rev(counts)) ||
        !symmetric(rowsum(e$score0, e$facet_mat0[, 1L])[, 1L], n * k)) return(NULL)
  }
  list(tie = 2 * totals == j * k, value = middle, span = diff(range(levels)))
}

.mfrm_restore_midpoint <- function(x, midpoint) {
  if (!is.null(midpoint)) {
    near <- abs(x - midpoint$value) <= midpoint$span * .Machine$double.eps^(2/3)
    x[is.finite(x) & midpoint$tie & near] <- midpoint$value
  }
  x
}

# A representable equality is inclusive. Withhold an unresolved nonzero
# discrepancy instead of rounding it into a pass. The guard is numerical,
# distinct from the uncertainty of a latent score or calibration.
.mfrm_cut_pass <- function(x, cut, span = 1, exact = FALSE, lower = FALSE) {
  guard <- pmax(.Machine$double.eps^0.75 * span,
                8 * .Machine$double.eps * pmax(abs(x), abs(cut)))
  pass <- if (lower) x <= cut else x >= cut
  pass[!is.finite(x) | (!exact & x != cut & abs(x - cut) <= guard)] <- NA
  pass
}

.mfrm_point_category <- function(x, cuts, lower = FALSE) {
  bin <- findInterval(x, cuts, left.open = lower)
  for (neighbor in list(bin, bin + 1L)) {
    use <- which(neighbor > 0L & neighbor <= length(cuts))
    bin[use[is.na(.mfrm_cut_pass(x[use], cuts[neighbor[use]]))]] <- NA_integer_
  }
  bin[!is.finite(x)] <- NA_integer_
  bin + 1L
}
