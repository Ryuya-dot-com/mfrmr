# Read the syntax directly. Expanding terms() would accept products, transforms
# and repeated terms that have no agreed meaning for threshold ownership.
.mfrm_step_terms <- function(step_formula, facets, step_facet = NULL) {
  if (!is.null(step_facet)) {
    stop("Specify only one of 'step_formula' and 'step_facet'.", call. = FALSE)
  }
  rhs <- if (inherits(step_formula, "formula") && length(step_formula) == 2L) step_formula[[2L]]
  if (!is.call(rhs) || length(rhs) != 3L ||
      !(identical(rhs[[1L]], as.name("+")) || identical(rhs[[1L]], as.name(":"))) ||
      !is.symbol(rhs[[2L]]) || !is.symbol(rhs[[3L]])) {
    stop("Use 'step_formula = ~ Rater + Criterion' or '~ Rater:Criterion' with two facet names.",
         call. = FALSE)
  }
  terms <- c(as.character(rhs[[2L]]), as.character(rhs[[3L]]))
  if (anyDuplicated(terms) || "." %in% terms || !all(terms %in% facets)) {
    stop("'step_formula' requires two distinct names from 'facets'.", call. = FALSE)
  }
  list(type = if (identical(rhs[[1L]], as.name("+"))) "additive" else "pair",
       facets = facets[facets %in% terms])
}

.mfrm_step_design <- function(enc, step_formula, step_facet = NULL) {
  terms <- .mfrm_step_terms(step_formula, enc$base_facets, step_facet)
  idx <- match(terms$facets, enc$facets)
  x <- enc$facet_mat0[, idx[1L]] + 1L
  y <- enc$facet_mat0[, idx[2L]] + 1L
  ord <- order(x, y, method = "radix")
  start <- c(TRUE, diff(x[ord]) != 0L | diff(y[ord]) != 0L)
  group0 <- integer(length(ord))
  group0[ord] <- cumsum(start) - 1L
  i <- x[ord[start]]
  j <- y[ord[start]]
  labels <- enc$facet_levels[idx]
  sizes <- unname(lengths(labels))
  # The observed incidence matrix has one redundant column per component.
  edges <- data.frame(Person = i, Level = j)
  components <- mfrm_bipartite_components(edges, "Level", "observed")$summary$Components
  rank <- sum(sizes) - components
  q <- enc$n_cat - 2L
  cells <- data.frame(first = labels[[1L]][i], second = labels[[2L]][j],
                      stringsAsFactors = FALSE)
  names(cells) <- terms$facets
  list(type = terms$type, cells = cells, group0 = group0, i = i, j = j, sizes = sizes,
       components = components, additive_df = rank * q, pair_df = length(i) * q)
}

# Internal PCM/MML path for a common declared category range. Only observed
# cells receive an index. The ordinary PCM engine centers each pair separately.
.mfrm_encode_step_pcm <- function(data, person, facets, score, step_formula,
                                  rating_min, rating_max, step_facet = NULL) {
  # MML rejects disconnected, unanchored locations before assigning steps.
  enc <- .mfrm_encode_dataset(data, person, facets, score, model = "PCM", method_in = "MML",
                              rating_min = rating_min, rating_max = rating_max)
  .mfrm_apply_step_design(enc, step_formula, step_facet)
}

# Two slope families on a standard-normal ability scale. A full cell location
# needs observations in every cell, even when the step deviations are additive.
.mfrm_encode_step_gmfrm <- function(data, person, facets, score, step_formula,
                                    rating_min, rating_max, slope_reference,
                                    location_interaction = FALSE, step_facet = NULL) {
  if (length(facets) != 2L || anyDuplicated(facets) ||
      !is.character(slope_reference) || length(slope_reference) != 1L ||
      !slope_reference %in% facets) {
    stop("Supply two distinct facets and name one as 'slope_reference'.", call. = FALSE)
  }
  if (!is.logical(location_interaction) || length(location_interaction) != 1L ||
      is.na(location_interaction)) {
    stop("'location_interaction' must be TRUE or FALSE.", call. = FALSE)
  }
  enc <- .mfrm_encode_dataset(
    data, person, facets, score, model = "GPCM", method_in = "MML",
    rating_min = rating_min, rating_max = rating_max, slope_facet = facets,
    slope_reference = slope_reference, slope_type = "full_predictor",
    gpcm_mml_identification = "fixed_standard_normal",
    facet_interactions = if (location_interaction) list(facets))
  enc <- .mfrm_apply_step_design(enc, step_formula, step_facet)
  sizes <- enc$step_design$sizes
  if (any(sizes < 2L)) {
    stop("Each slope facet needs at least two levels.", call. = FALSE)
  }
  if (location_interaction && nrow(enc$step_design$cells) != prod(sizes)) {
    stop("A free location interaction requires all facet pairs to be observed.", call. = FALSE)
  }
  enc
}

.mfrm_additive_cells <- function(i, j, sizes) {
  contrast <- function(id, n) {
    if (n == 1L) return(matrix(0, length(id), 0L))
    stats::contr.sum(n)[id, , drop = FALSE]
  }
  cbind(1, contrast(i, sizes[1L]), contrast(j, sizes[2L]))
}

.mfrm_apply_step_design <- function(enc, step_formula, step_facet) {
  design <- .mfrm_step_design(enc, step_formula, step_facet)
  enc$step_design <- design
  enc["step_facet"] <- list(NULL)
  enc$step_facet_idx <- -1L
  enc$step_group0 <- design$group0
  G <- nrow(design$cells)
  K <- enc$n_cat - 1L
  enc$n_step_groups <- G
  enc$step_owners <- paste0("Pair", seq_len(G))
  enc$step_cat_min <- integer(G)
  enc$step_cat_max <- rep.int(K, G)
  if (design$type == "additive" && K > 1L) {
    cell <- .mfrm_additive_cells(design$i, design$j, design$sizes)
    enc$has_custom_step_map <- TRUE
    enc$custom_step_q <- design$additive_df
    enc$custom_step_B <- kronecker(cell, stats::contr.sum(K))
    enc$custom_step_d0 <- numeric(G * K)
    enc$custom_step_fixed <- integer(G * K)
  }
  enc
}

.mfrm_step_prediction_status <- function(enc, raw, lay) {
  if (!isTRUE(raw$converged)) return("optimizer_not_converged")
  if (!is.matrix(raw$step_cum) || nrow(raw$step_cum) != enc$n_step_groups ||
      ncol(raw$step_cum) != enc$n_cat || length(raw$xi_est) < lay$n_xi ||
      length(raw$facet_est) != length(enc$facets) || length(raw$slope_est) != enc$n_slope_facets) {
    stop("The calibration dimensions do not match the step design.", call. = FALSE)
  }
  fit <- list(encoding = enc, method = "MML", model = enc$model, xi_layout = lay)
  support <- .mfrm_step_support_audit(fit)
  if (support$all_categories_observed) return("ready")
  # A likelihood-increasing direction can involve both locations and steps.
  # Missing categories alone need not put the calibration on a boundary.
  if (support$step_rank_deficient) return("calibration_not_identified")
  boundary <- .mfrm_structural_boundary(fit)
  if (isTRUE(boundary$detected)) return("calibration_not_identified")
  if (identical(boundary$status, "solver_unavailable")) return("audit_unavailable")
  "ready"
}

# Conditional predictions for the internal two-facet step encoders. A missing
# pair never acquires a calibration index, even if its steps can be projected.
.mfrm_predict_step_rows <- function(enc, raw, newdata, theta) {
  d <- enc$step_design
  if (is.null(d) || !is.data.frame(newdata) || !all(enc$base_facets %in% names(newdata))) {
    stop("Supply a step design and a data frame with all base facets.", call. = FALSE)
  }
  n <- nrow(newdata)
  if (!is.numeric(theta) || !is.null(dim(theta)) || !length(theta) %in% c(1L, n)) {
    stop("Supply one numeric theta or one per row.", call. = FALSE)
  }
  theta <- rep_len(theta, n)
  idx <- lapply(enc$base_facets, function(f) {
    match(as.character(newdata[[f]]), enc$facet_levels[[f]])
  })
  names(idx) <- enc$base_facets
  i <- idx[[names(d$cells)[1L]]]
  j <- idx[[names(d$cells)[2L]]]
  # Numeric indices avoid collisions such as ("A:B", "C") and ("A", "B:C").
  key <- function(a, b) (a - 1) * d$sizes[2L] + b
  id <- key(i, j)
  group <- match(id, key(d$i, d$j))
  status <- rep("observed", n)
  status[is.na(group)] <- if (d$type == "pair") "uncalibrated_pair" else "additive_projection"
  status[!is.finite(theta)] <- "nonfinite_theta"
  status[Reduce(`|`, lapply(idx, is.na))] <- "unknown_level"
  status[Reduce(`|`, lapply(enc$base_facets, function(f) is.na(newdata[[f]])))] <- "missing_level"
  probs <- matrix(NA_real_, n, enc$n_cat,
                  dimnames = list(NULL, as.character(enc$rating_min + seq_len(enc$n_cat) - 1L)))
  expected <- rep(NA_real_, n)
  result <- function() list(status = status, group = group, probs = probs, expected = expected)
  use <- which(status %in% c("observed", "additive_projection"))
  if (!length(use)) return(result())
  lay <- .mfrm_compute_xi_layout(enc)
  check <- .mfrm_step_prediction_status(enc, raw, lay)
  if (check != "ready") {
    status[use] <- check
    return(result())
  }
  eta <- theta
  for (f in seq_along(idx)) {
    eta <- eta + enc$facet_signs[f] * raw$facet_est[[f]][idx[[f]]]
  }
  for (im in enc$interaction_meta) {
    f <- im$facet_idx
    cell <- (idx[[im$facet_a]] - 1) * length(enc$facet_levels[[im$facet_b]]) + idx[[im$facet_b]]
    eta <- eta + enc$facet_signs[f] * raw$facet_est[[f]][cell]
  }
  alpha <- rep(1, n)
  for (f in seq_along(enc$slope_facets)) {
    alpha <- alpha * raw$slope_est[[f]][idx[[enc$slope_facets[f]]]]
  }
  # Append each requested projection once, without building the full grid.
  cumulative <- raw$step_cum
  lookup <- group
  project <- which(status == "additive_projection")
  K <- enc$n_cat - 1L
  if (length(project)) {
    rows <- project[!duplicated(id[project])]
    lookup[project] <- nrow(cumulative) + match(id[project], id[rows])
    extra <- matrix(0, length(rows), enc$n_cat)
    if (K > 1L) {
      X <- .mfrm_additive_cells(i[rows], j[rows], d$sizes)
      beta <- matrix(raw$xi_est[lay$step_start + seq_len(lay$step_len)], ncol = K - 1L, byrow = TRUE)
      delta <- X %*% beta
      for (k in seq_len(K - 1L)) extra[, k + 1L] <- extra[, k] + delta[, k]
    }
    cumulative <- rbind(cumulative, extra)
  }
  ev <- .mfrm_eval_row_predictions(eta[use], cumulative, lookup[use] - 1L,
                                   integer(nrow(cumulative)), rep.int(K, nrow(cumulative)),
                                   enc$rating_min, alpha[use])
  ok <- is.finite(eta[use]) & is.finite(ev$expected) &
    rowSums(!is.finite(cumulative[lookup[use], , drop = FALSE])) == 0L
  status[use[!ok]] <- "nonfinite_calibration"
  probs[use[ok], ] <- ev$probs[ok, , drop = FALSE]
  expected[use[ok]] <- ev$expected[ok]
  result()
}
