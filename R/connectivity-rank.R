# Include one effect per free person, even at extreme scores. Known abilities
# are offsets. With a person anchor the first active facet carries the origin.
.mfrm_assignment_rank <- function(enc, subsets, person_subset) {
  active <- which(enc$facet_dummy == 0L)
  fixed <- which(is.finite(enc$person_anchor))
  n_free <- enc$n_person - length(fixed)
  sizes <- c(n_free + as.integer(length(fixed) > 0L), enc$facet_n_levels[active])
  columns <- if (length(active)) 1L + sum(sizes - 1L) else n_free
  result <- function(rank = NA_integer_, reason = NA_character_, cols = columns) {
    list(rank = rank, columns = cols, deficit = cols - rank, full_rank = rank == cols,
         reason = reason, person = enc$person_col, facets = enc$base_facets[active],
         fixed_persons = length(fixed))
  }
  if (!enc$model %in% c("RSM", "PCM"))
    return(result(reason = "Only additive RSM and PCM locations are supported.", cols = NA_integer_))
  if (length(enc$explanatory_meta))
    return(result(reason = "Explanatory facet formulas are present.", cols = NA_integer_))
  if (!length(active)) return(result(n_free))
  anchored <- vapply(enc$anchor_fixed, function(x) any(x != 0L), logical(1)) |
    enc$has_custom_facet_map == 1L
  if (any(anchored)) {
    # Element and group constraints can remove different directions even
    # with the same number of levels. Use the fitted model's free coordinates.
    layout <- .mfrm_compute_xi_layout(enc)
    columns <- n_free + sum(layout$facet_len)
    rank <- .mfrm_anchored_assignment_rank(enc, layout, fixed, n_free)
    d <- if (is.na(rank)) result(reason = "The reduced design exceeds the dense QR size limit.") else
      result(rank)
    d$anchored_facets <- enc$base_facets[anchored]
    return(d)
  }
  # Reparameterize the free-person columns plus the common intercept as
  # indicators for free persons and one reference row type for all fixed
  # persons. This is a rank calculation only. Never merge observed IDs.
  person <- enc$person0
  if (length(fixed)) {
    index <- integer(enc$n_person)
    index[-fixed] <- seq_len(n_free)
    person <- index[person + 1L]
    subsets <- subsets - length(unique(person_subset[fixed])) + 1L
  }
  # For one active facet the two sets of indicator columns have exactly one
  # linear dependence per component. Reference coding removes one of these.
  if (length(active) == 1L) return(result(columns - (subsets - 1L)))

  # Absorb the largest block of indicators (often persons or scripts).
  # The first row of each level supplies an independent pivot. Subtract it
  # from the other rows at that level, then discard repeated differences.
  pivot <- which.max(sizes)
  base_rank <- sizes[pivot]
  if (base_rank == columns || base_rank == enc$n_obs) return(result(base_rank))
  ids <- cbind(person, enc$facet_mat0[, active, drop = FALSE])
  first <- match(ids[, pivot], ids[, pivot])
  other <- which(first != seq_along(first))
  a <- ids[other, -pivot, drop = FALSE]
  b <- ids[first[other], -pivot, drop = FALSE]
  same <- a == b
  a[same] <- b[same] <- 0L
  varies <- rowSums(!same) > 0L
  if (!any(varies)) return(result(base_rank))
  delta <- unique(cbind(a, b)[varies, , drop = FALSE])

  # Level zero is the reference for every remaining block. Omit structural
  # zero columns from the QR, but keep them in the reported column count.
  width <- sizes[-pivot] - 1L
  offset <- rep(cumsum(width) - width, 2L)
  nz <- which(delta != 0L, arr.ind = TRUE)
  j <- delta[nz] + offset[nz[, 2L]]
  used <- unique(j)
  # Bound dense storage before allocating the matrix and its QR work copy.
  if (as.double(nrow(delta)) * length(used) > 8e6)
    return(result(reason = "The reduced design exceeds the dense QR size limit."))
  x <- matrix(0, nrow(delta), length(used))
  x[cbind(nz[, 1L], match(j, used))] <- ifelse(nz[, 2L] <= length(width), 1, -1)
  result(base_rank + qr(x, tol = 1e-10)$rank)
}

# Every free person's first rating is a pivot. Subtract it from their other
# rows. A fixed person has no pivot, so retain their original facet rows.
.mfrm_anchored_assignment_rank <- function(enc, layout, fixed, n_free) {
  facets <- which(layout$facet_len > 0L)
  if (!length(facets)) return(n_free)
  person <- enc$person0 + 1L
  first <- match(person, person)
  first[person %in% fixed] <- NA_integer_
  keep <- is.na(first) | first != seq_along(first)
  if (!any(keep)) return(n_free)
  a <- enc$facet_mat0[keep, facets, drop = FALSE] + 1L
  b <- enc$facet_mat0[first[keep], facets, drop = FALSE] + 1L
  # Zero represents no contribution, not an observed facet level.
  b[is.na(b)] <- 0L
  same <- a == b
  a[same] <- b[same] <- 0L
  delta <- unique(cbind(a, b)[rowSums(!same) > 0L, , drop = FALSE])
  if (!nrow(delta)) return(n_free)
  width <- sum(layout$facet_len)
  if (as.double(nrow(delta)) * width > 8e6) return(NA_integer_)
  x <- matrix(0, nrow(delta), width)
  for (i in seq_along(facets)) {
    f <- facets[i]
    left <- delta[, i]
    right <- delta[, i + length(facets)]
    levels <- unique(c(left, right))
    levels <- levels[levels > 0L]
    if (!length(levels)) next
    basis <- rbind(0, .mfrm_facet_basis(enc, f, levels))
    cols <- layout$facet_start[f] + seq_len(layout$facet_len[f])
    x[, cols] <- basis[1L + match(left, levels, 0L), , drop = FALSE] -
      basis[1L + match(right, levels, 0L), , drop = FALSE]
  }
  # The group-mean map is computed by QR. Remove cancellation residue.
  x[abs(x) < 1e-12] <- 0
  n_free + qr(x, tol = 1e-10)$rank
}

# The full assignment design is invariant to the pair of columns being plotted.
.mfrm_design_diagnosis <- function(x) {
  d <- x$design_rank
  paths <- .mfrm_path_note(x$rater_links)
  ic <- x$informative_connectivity
  ext_note <- if (isTRUE(ic$extreme_only_bridge)) {
    parts <- character()
    if (isTRUE(ic$n_persons_extreme_excluded > 0L)) {
      parts <- c(parts, sprintf("%d of %d extreme persons", ic$n_persons_extreme_excluded, ic$n_persons_total))
    }
    if (length(ic$extreme_facet_levels)) {
      parts <- c(parts, sprintf("extreme facet level(s) [%s]", paste(ic$extreme_facet_levels, collapse = ", ")))
    }
    sprintf("Only %s link facet subsets; CML cannot link them and MML links rely on population assumptions.",
            paste(parts, collapse = " and "))
  }
  if (is.na(d$full_rank))
    return(paste(c("Design rank not assessed.", d$reason, paths, ext_note), collapse = " "))
  condition <- if (isTRUE(d$fixed_persons > 0L))
    sprintf("Rank computed with %d fixed %s.", d$fixed_persons,
            if (d$fixed_persons == 1L) "ability" else "abilities")
  if (length(d$anchored_facets))
    condition <- c(condition, sprintf("Rank conditional on anchors for %s.",
                                      paste(d$anchored_facets, collapse = ", ")))
  if (d$full_rank)
    return(paste(c(if (d$columns == 0L) "No free location effects." else
      "No rank deficit detected in the full design.", condition, paths, ext_note), collapse = " "))
  # The engine may link subsets through facet anchors. Do not describe those
  # links as observed overlap or attribute the deficit to a specific facet.
  if (length(d$anchored_facets))
    return(paste(c("Some effects cannot be separated.", condition, paths,
                   "Review the anchors and check the intended contrast after fitting."), collapse = " "))
  finding <- if (x$connected)
    "The full graph is connected. Some effects cannot be separated." else
    "The full graph has separate groups. Some effects cannot be separated."
  finding <- paste(c(finding, condition, paths), collapse = " ")
  g <- x$graph
  id <- g$response_id
  if (!is.null(id) && id %in% d$facets && x$n_person > 1L &&
      !anyDuplicated(unique(g$data[c(g$person, id)])[[id]])) {
    return(paste(finding, sprintf("Each %s belongs to one %s.", id, g$person),
                 "If it only labels responses, keep it in response_id and remove it from facets."))
  }
  advice <- .mfrm_path_advice(x$rater_links, d)
  if (length(advice)) return(paste(finding, advice))
  paste(finding, if (x$connected) "Review nested IDs and shared assignments." else
    "Check which assignments could link the groups.")
}

# Fitted models have a different rank check, with method-specific constraints.
# Explain only a finding already made by that check. Never re-fit on print.
.mfrm_fit_links <- function(fit, readiness) {
  if (!isTRUE(fit$connectivity$connected) ||
      !any(readiness$reason_codes %in% c("population_assumption_linked",
                                         "conditional_location_rank_deficient"))) return(NULL)
  enc <- fit$encoding
  if (is.null(enc$person0) || is.null(enc$facet_mat0)) return(NULL)
  rater <- infer_default_rater_facet(enc$base_facets)
  .mfrm_rater_paths(enc, rater)$overview
}

.mfrm_print_fit_linkage <- function(connectivity, readiness, links = NULL) {
  if (!isTRUE(connectivity$connected)) return(invisible(NULL))
  codes <- readiness$reason_codes
  if ("population_assumption_linked" %in% codes)
    cat("  The graph is connected. Some comparisons rely on population assumptions.\n")
  else if ("conditional_location_rank_deficient" %in% codes)
    cat("  The graph is connected. Some effects cannot be separated under this model.\n")
  note <- .mfrm_path_note(links)
  if (length(note)) cat(strwrap(note, prefix = "  "), sep = "\n")
  invisible(NULL)
}
