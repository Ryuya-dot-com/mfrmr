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

.mfrm_check_step_spec <- function(x) {
  .mfrm_step_terms(x$step_formula, x$facets, x$step_facet)
  if (!identical(x$method, "MML") || !x$model %in% c("PCM", "GPCM") ||
      length(x$facets) != 2L || anyDuplicated(x$facets) || any(x$person %in% x$facets)) {
    stop("Use 'step_formula' with MML, PCM or GMFRM and two distinct non-person facets.", call. = FALSE)
  }
  incompatible <- c("step_constraints", "category_support", "group_anchors", "dummy_facets",
                    "facet_formulas", "population_formula", "slope_prior_sd", "facet_prior_sd")
  bad <- incompatible[!vapply(x[incompatible], is.null, logical(1))]
  if (!identical(x$facet_shrinkage, "none")) bad <- c(bad, "facet_shrinkage")
  if (!identical(x$noncenter_facet, "Person")) bad <- c(bad, "noncenter_facet")
  if (length(bad))
    stop("Unsupported with 'step_formula': ", paste(bad, collapse = ", "), ".", call. = FALSE)
  if (x$model == "GPCM" &&
      (!identical(x$slope_type, "full_predictor") || length(x$slope_facet) != 2L ||
       !setequal(x$facets, x$slope_facet) || identical(x$gpcm_mml_identification, "unconstrained_slopes"))) {
    stop("GMFRM 'step_formula' requires both facets in 'slope_facet' and full-predictor slopes.",
         call. = FALSE)
  }
}

.mfrm_step_label <- function(enc) {
  if (!is.null(enc$step_design)) return(deparse1(enc$step_formula[[2L]], backtick = TRUE))
  enc$step_facet %||% "Common"
}

.mfrm_step_design <- function(enc, step_formula, step_facet = NULL) {
  terms <- .mfrm_step_terms(step_formula, enc$base_facets, step_facet)
  idx <- match(terms$facets, enc$facets)
  x <- enc$facet_mat0[, idx[1L]] + 1L
  y <- enc$facet_mat0[, idx[2L]] + 1L
  ord <- .mfrm_order_radix(x, y)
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
                              rating_min = rating_min, rating_max = rating_max,
                              step_formula = step_formula)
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
    facet_interactions = if (location_interaction) list(facets),
    step_formula = step_formula)
  .mfrm_apply_step_design(enc, step_formula, step_facet)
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
  # With two unanchored facets each extra component confounds locations,
  # even if all raters see every person. The PCM population check does
  # not run for the fixed-standard-normal GMFRM.
  if (design$components > 1L) {
    stop("The facet location design is rank-deficient. Connect the two facets through observed pairs.",
         call. = FALSE)
  }
  if (enc$model == "GPCM" && any(design$sizes < 2L))
    stop("Each slope facet needs at least two levels.", call. = FALSE)
  if (length(enc$interaction_meta) && nrow(design$cells) != prod(design$sizes))
    stop("A free location interaction requires all facet pairs to be observed.", call. = FALSE)
  enc$step_formula <- stats::as.formula(call("~", step_formula[[2L]]), env = baseenv())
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

# Keep cell and marginal support separately. Only positive-weight rows enter
# these counts. No person IDs or individual rating rows are saved.
.mfrm_step_counts <- function(enc) {
  d <- enc$step_design
  pos <- which(is.finite(enc$weight) & enc$weight > 0)
  g <- enc$step_group0[pos] + 1L
  score <- enc$score0[pos]
  categories <- as.character(.mfrm_rating_values(enc))
  counts <- function(index, labels) {
    n <- length(labels)
    matrix(tabulate(index + n * score, nbins = n * enc$n_cat), nrow = n,
           dimnames = list(labels, categories))
  }
  unique_pair <- !duplicated(cbind(g, enc$person0[pos]))
  levels <- enc$facet_levels[names(d$cells)]
  marginal <- list(counts(d$i[g], levels[[1L]]), counts(d$j[g], levels[[2L]]))
  names(marginal) <- names(d$cells)
  list(persons = tabulate(g[unique_pair], nbins = nrow(d$cells)),
       counts = counts(g, enc$step_owners), by_facet = marginal)
}

.mfrm_step_audit <- function(enc, raw, lay, fit = NULL) {
  result <- function(status, reason, unidentified = NULL) {
    list(status = status, reason = reason, unidentified = unidentified)
  }
  if (!isTRUE(raw$converged)) return(result("optimizer_not_converged", "optimizer_not_converged"))
  if (!is.matrix(raw$step_cum) || nrow(raw$step_cum) != enc$n_step_groups ||
      ncol(raw$step_cum) != enc$n_cat || length(raw$xi_est) < lay$n_xi ||
      length(raw$facet_est) != length(enc$facets) || length(raw$slope_est) != enc$n_slope_facets) {
    stop("The calibration dimensions do not match the step design.", call. = FALSE)
  }
  if (is.null(fit)) fit <- list(encoding = enc, method = "MML", model = enc$model, xi_layout = lay)
  support <- .mfrm_step_support_audit(fit)
  if (support$all_categories_observed && !isTRUE(fit$boundary_audit$detected)) {
    return(result("ready", "all_categories_observed", support$unidentified_step))
  }
  # A likelihood-increasing direction can involve both locations and steps.
  # Missing categories alone need not put the calibration on a boundary.
  if (support$step_rank_deficient) {
    return(result("calibration_not_identified", "unidentified_steps", support$unidentified_step))
  }
  boundary <- fit$boundary_audit %||% .mfrm_structural_boundary(fit)
  status <- if (isTRUE(boundary$detected)) "calibration_not_identified" else
    if (identical(boundary$status, "solver_unavailable")) "audit_unavailable" else "ready"
  result(status, boundary$status, support$unidentified_step)
}

# Store the fitted scale, excluding the training observations and person scores.
# Audit support once, while the original observations are still available.
.mfrm_step_calibration <- function(enc, raw, keep_covariance = TRUE, fit = NULL) {
  if (is.null(enc$step_design) || enc$slope_formula != 0L) {
    stop("Supply a two-facet step design with full-predictor slopes.", call. = FALSE)
  }
  lay <- fit$xi_layout %||% .mfrm_compute_xi_layout(enc)
  audit <- .mfrm_step_audit(enc, raw, lay, fit)
  spec <- enc[c("model", "base_facets", "facets", "facet_levels", "facet_signs",
                "facet_n_levels", "facet_dummy", "facet_noncenter", "anchor_fixed",
                "has_custom_facet_map", "custom_facet_B", "interaction_meta",
                "slope_facets", "rating_min", "n_cat", "step_design")]
  spec$rating_levels <- enc$rating_levels
  spec$rating_max <- enc$rating_max
  spec$step_design$group0 <- NULL
  cal <- list(version = 1L, encoding = spec, layout = lay, status = audit$status,
              audit = audit, support = .mfrm_step_counts(enc))
  if (!identical(cal$status, "ready")) return(cal)
  cal$parameters <- raw[c("facet_est", "slope_est", "step_cum", "xi_est")]
  if (keep_covariance) {
    # Marginal covariance block of the fitted parameters, with all nuisance
    # parameters already accounted for in the inversion of the information.
    cols <- seq_len(lay$step_start + lay$step_len)
    block <- function(V) {
      if (!is.numeric(V) || !is.matrix(V) || nrow(V) != length(raw$xi_est) ||
          ncol(V) != nrow(V)) return(NULL)
      V[cols, cols, drop = FALSE]
    }
    cal$covariance <- list(model = block(raw$xi_cov_model), sandwich = block(raw$xi_cov_sandwich))
  }
  cal
}

.mfrm_step_pairs <- function(enc, newdata) {
  d <- enc$step_design
  vars <- names(d$cells)
  idx <- lapply(vars, function(f) match(as.character(newdata[[f]]), enc$facet_levels[[f]]))
  names(idx) <- vars
  key <- function(a, b) (a - 1) * d$sizes[2L] + b
  id <- key(idx[[1L]], idx[[2L]])
  list(idx = idx, id = id, group = match(id, key(d$i, d$j)))
}

# Fixed scoring and rating plans use observed pairs only.
.mfrm_observed_step_group <- function(enc, newdata) {
  g <- .mfrm_step_pairs(enc, newdata)$group
  if (anyNA(g))
    stop("Uncalibrated facet pair. Supply observed pairs for fixed scoring and rating plans.", call. = FALSE)
  g
}

# Append only requested projections to a local copy. The fitted groups and
# the covariance coordinates of the additive model stay unchanged.
.mfrm_project_steps <- function(object, newdata, se.fit) {
  enc <- object$encoding
  d <- enc$step_design
  pair <- .mfrm_step_pairs(enc, newdata)
  if (!anyNA(pair$group)) return(object)
  if (anyNA(pair$id)) stop("Unknown or missing facet level in 'newdata'.", call. = FALSE)
  if (d$type != "additive")
    stop("Uncalibrated facet pair. Pair-specific steps require an observed pair.", call. = FALSE)
  ids <- which(is.na(pair$group) & !duplicated(pair$id))
  rows <- .mfrm_step_rows(object$step_calibration, newdata[ids, , drop = FALSE])
  if (!all(rows$status == "additive_projection")) stop("Step projection unavailable.", call. = FALSE)
  K <- enc$n_cat - 1L
  if (isTRUE(se.fit) && K > 1L) {
    X <- .mfrm_additive_cells(rows$i, rows$j, d$sizes)
    enc$custom_step_B <- rbind(enc$custom_step_B, kronecker(X, stats::contr.sum(K)))
  }
  enc$step_design$i <- c(d$i, rows$i)
  enc$step_design$j <- c(d$j, rows$j)
  enc$step_cat_min <- c(enc$step_cat_min, integer(length(ids)))
  enc$step_cat_max <- c(enc$step_cat_max, rep.int(K, length(ids)))
  object$encoding <- enc
  object$step_cumulative <- rows$cumulative
  warning("Using additive step projections for ", length(ids),
          " unobserved facet pair(s). Check mfrm_step_thresholds() for row status.", call. = FALSE)
  object
}

# Resolve the same cell, location, discrimination and cumulative steps for
# predictions and threshold inference. Projections do not acquire a group ID.
.mfrm_step_rows <- function(cal, newdata) {
  enc <- cal$encoding
  d <- enc$step_design
  if (!identical(cal$version, 1L) || is.null(d) || !is.data.frame(newdata) ||
      !all(enc$base_facets %in% names(newdata)) || anyDuplicated(names(newdata))) {
    stop("Supply a current step calibration and a data frame with all base facets.", call. = FALSE)
  }
  n <- nrow(newdata)
  pairs <- .mfrm_step_pairs(enc, newdata)
  idx <- pairs$idx
  i <- idx[[names(d$cells)[1L]]]
  j <- idx[[names(d$cells)[2L]]]
  id <- pairs$id
  group <- pairs$group
  status <- rep("observed", n)
  status[is.na(group)] <- if (d$type == "pair") "uncalibrated_pair" else "additive_projection"
  status[Reduce(`|`, lapply(idx, is.na))] <- "unknown_level"
  status[Reduce(`|`, lapply(enc$base_facets, function(f) is.na(newdata[[f]])))] <- "missing_level"
  use <- which(status %in% c("observed", "additive_projection"))
  if (cal$status != "ready" || !length(use)) {
    status[use] <- cal$status
    return(list(status = status, group = group, use = integer(), i = i, j = j))
  }
  raw <- cal$parameters
  for (im in enc$interaction_meta) {
    idx[[im$facet_idx]] <- (idx[[im$facet_a]] - 1) * length(enc$facet_levels[[im$facet_b]]) +
        idx[[im$facet_b]]
  }
  location <- numeric(n)
  for (f in seq_along(idx)) {
    location <- location - enc$facet_signs[f] * raw$facet_est[[f]][idx[[f]]]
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
      lay <- cal$layout
      beta <- matrix(raw$xi_est[lay$step_start + seq_len(lay$step_len)], ncol = K - 1L, byrow = TRUE)
      delta <- X %*% beta
      for (k in seq_len(K - 1L)) extra[, k + 1L] <- extra[, k] + delta[, k]
    }
    cumulative <- rbind(cumulative, extra)
  }
  ok <- is.finite(location[use]) & is.finite(alpha[use]) & alpha[use] > 0 &
    rowSums(!is.finite(cumulative[lookup[use], , drop = FALSE])) == 0L
  status[use[!ok]] <- "nonfinite_calibration"
  list(status = status, group = group, use = use[ok], idx = idx, i = i, j = j,
       location = location, alpha = alpha, cumulative = cumulative, lookup = lookup)
}

.mfrm_predict_step_calibration <- function(cal, newdata, theta) {
  rows <- .mfrm_step_rows(cal, newdata)
  enc <- cal$encoding
  n <- nrow(newdata)
  if (!is.numeric(theta) || !is.null(dim(theta)) || !length(theta) %in% c(1L, n)) {
    stop("Supply one numeric theta or one per row.", call. = FALSE)
  }
  theta <- rep_len(theta, n)
  use <- rows$use
  rows$status[use[!is.finite(theta[use])]] <- "nonfinite_theta"
  use <- use[is.finite(theta[use])]
  probs <- matrix(NA_real_, n, enc$n_cat,
                  dimnames = list(NULL, as.character(.mfrm_rating_values(enc))))
  expected <- rep(NA_real_, n)
  if (length(use)) {
    G <- nrow(rows$cumulative)
    eta <- theta[use] - rows$location[use]
    ev <- .mfrm_eval_row_predictions(eta, rows$cumulative, rows$lookup[use] - 1L,
                                     integer(G), rep.int(enc$n_cat - 1L, G),
                                     enc$rating_min, rows$alpha[use])
    ok <- is.finite(eta) & is.finite(ev$expected)
    rows$status[use[!ok]] <- "nonfinite_calibration"
    probs[use[ok], ] <- ev$probs[ok, , drop = FALSE]
    expected[use[ok]] <- if (is.null(enc$rating_levels)) ev$expected[ok] else
      drop(ev$probs[ok, , drop = FALSE] %*% enc$rating_levels)
  }
  list(status = rows$status, group = rows$group, probs = probs, expected = expected)
}

.mfrm_predict_step_rows <- function(enc, raw, newdata, theta) {
  .mfrm_predict_step_calibration(.mfrm_step_calibration(enc, raw, FALSE), newdata, theta)
}
