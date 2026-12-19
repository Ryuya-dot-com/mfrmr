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
    contrast <- function(id, n) {
      if (n == 1L) return(matrix(0, length(id), 0L))
      stats::contr.sum(n)[id, , drop = FALSE]
    }
    cell <- cbind(1, contrast(design$i, design$sizes[1L]),
                     contrast(design$j, design$sizes[2L]))
    enc$has_custom_step_map <- TRUE
    enc$custom_step_q <- design$additive_df
    enc$custom_step_B <- kronecker(cell, stats::contr.sum(K))
    enc$custom_step_d0 <- numeric(G * K)
    enc$custom_step_fixed <- integer(G * K)
  }
  enc
}
