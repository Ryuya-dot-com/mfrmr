# For a two-group latent regression the model matrix, not coefficient
# position or treatment coding, defines the comparison on the logit scale.

mfrm_group_contrasts <- function(fit, group, covariate, at, reference,
                                 standardize = NULL, rater_facet = "Rater",
                                 anchor_levels = NULL, anchor_reason = NULL,
                                 level = 0.95, se_type = c("model", "sandwich"),
                                 support_radius = NULL, primary = NULL,
                                 adjust = c("none", "bonferroni")) {
  if (inherits(fit, "tidymfrm"))
    stop("Use the fitted model (workflow$fit) or summary(workflow, group_contrasts = ...).", call. = FALSE)
  .mfrm_validate_fit(fit)
  .mfrm_validate_interval_level(level)
  se_type <- match.arg(se_type)
  adjust <- match.arg(adjust)
  e <- fit$encoding
  if (missing(rater_facet)) rater_facet <- .mfrm_contrast_rater(fit)
  if (!identical(fit$method, "MML") || !identical(fit$model, "RSM") ||
      .mfrm_is_penalized(fit) || any(e$facet_is_interaction != 0L) ||
      any(is.finite(e$person_anchor)) || any(e$weight != 1))
    stop("Group contrasts require an unpenalized, unit-weight additive RSM MML fit without fixed persons.", call. = FALSE)
  label <- function(x) is.character(x) && length(x) == 1L && is.null(dim(x)) &&
    !is.na(x) && nzchar(trimws(x))
  if (!label(group) || !label(covariate) || group == covariate ||
      !label(rater_facet) || !rater_facet %in% e$base_facets)
    stop("Specify distinct group and covariate names and a fitted rater_facet.", call. = FALSE)
  if (!is.null(anchor_reason) && !label(anchor_reason))
    stop("Supply one nonempty anchor_reason.", call. = FALSE)
  p <- e[["pop_predictors"]]
  terms <- e$pop_terms
  if (!is.data.frame(p) || !setequal(names(p), c(group, covariate)) ||
      nrow(p) != e$n_person || attr(terms, "intercept", exact = TRUE) != 1L ||
      sum(attr(terms, "order", exact = TRUE) == 1L) != 2L)
    stop("Refit with population_formula = ~ X + Group or ~ X * Group using two plain columns.", call. = FALSE)
  x <- p[[covariate]]
  g <- p[[group]]
  numeric_vector <- function(v) is.numeric(v) && !is.object(v) && is.null(dim(v)) &&
    length(v) > 0L && all(is.finite(v))
  if (!numeric_vector(x) || !numeric_vector(at) || anyDuplicated(at))
    stop("Use a numeric covariate and distinct, finite numeric values for at.", call. = FALSE)
  if (!is.null(support_radius) && (!numeric_vector(support_radius) ||
      length(support_radius) != 1L || support_radius < 0))
    stop("support_radius must be a finite nonnegative number in covariate units.", call. = FALSE)
  groups <- unique(as.character(g))
  if (!is.null(dim(g)) || length(groups) != 2L || missing(reference) ||
      !is.atomic(reference) || length(reference) != 1L || is.na(reference) ||
      !as.character(reference) %in% groups)
    stop("Supply reference as one of the two observed group labels.", call. = FALSE)
  reference <- as.character(reference)
  focal <- setdiff(groups, reference)
  ref <- as.character(g) == reference
  if (!is.null(standardize)) {
    if (!numeric_vector(standardize) || length(standardize) != length(at) ||
        any(standardize < 0) || !is.finite(sum(standardize)) || sum(standardize) <= 0)
      stop("standardize must give finite nonnegative weights in at order with a positive sum.", call. = FALSE)
    standardize <- standardize / sum(standardize)
  }
  targets <- c(rep("same_x", length(at)), if (!is.null(standardize)) "standardized", "group_means")
  main <- if (is.null(primary)) 0L else if (numeric_vector(primary) && length(primary) == 1L) {
    match(primary, at)
  } else if (label(primary) && primary %in% c("standardized", "group_means")) {
    match(primary, targets)
  } else NA_integer_
  if (is.na(main))
    stop("Select one primary comparison: a value in at, 'standardized' with weights, or 'group_means'.",
         call. = FALSE)
  # Count people once per rater, even when several criteria are scored.
  r <- match(rater_facet, e$base_facets)
  raters <- e$facet_levels[[r]]
  pairs <- unique(data.frame(person = e$person0 + 1L, rater = e$facet_mat0[, r] + 1L))
  left <- ref[pairs$person]
  by_rater <- function(keep) data.frame(Rater = raters,
    ReferenceN = tabulate(pairs$rater[keep & left], length(raters)),
    FocalN = tabulate(pairs$rater[keep & !left], length(raters)))
  support <- by_rater(TRUE)
  shared <- raters[support$ReferenceN > 0 & support$FocalN > 0]
  if (!is.null(anchor_levels)) {
    if (!is.character(anchor_levels) || !length(anchor_levels) || anyNA(anchor_levels) ||
        anyDuplicated(anchor_levels) || any(!anchor_levels %in% shared))
      stop("anchor_levels must name distinct raters observed in both groups.", call. = FALSE)
    if (is.null(anchor_reason))
      stop("Record the pre-specified basis for invariance in anchor_reason.", call. = FALSE)
  }
  anchors <- anchor_levels %||% shared
  support$Invariant <- raters %in% anchors
  linked <- unique(pairs$person[support$Invariant[pairs$rater]])
  linked_n <- c(sum(ref[linked]), sum(!ref[linked]))
  split <- setdiff(shared, anchors)
  ready <- .mfrm_test_readiness(fit)
  refitted <- length(split) > 0L && ready$ready && min(linked_n) >= 2L
  if (refitted) {
    common_fit <- fit
    fit <- .mfrm_group_split_fit(fit, rater_facet, split, ref)
    ready <- .mfrm_readiness(fit)
  }

  M <- e$pop_X_mat
  b <- fit$population$coefficients
  # model.frame(xlev = ...) resets a factor's contrasts. model.matrix
  # already uses the exact contrast specification saved in the fit.
  if (is.factor(g)) attr(p[[group]], "contrasts") <- NULL
  if (!identical(names(b), colnames(M)) ||
      !isTRUE(all.equal(M, fit$encoding$pop_X_mat, check.attributes = FALSE)) ||
      !isTRUE(all.equal(unname(M), unname(.mfrm_population_matrix(e, p)), check.attributes = FALSE)))
    stop("The saved population design cannot be reproduced. Refit before comparing groups.", call. = FALSE)
  limits <- rbind(range(x[ref]), range(x[!ref]))
  # Allow for roundoff when an endpoint is supplied in decimal notation.
  tol <- function(z) 8 * .Machine$double.eps * abs(z)
  outside <- .mfrm_outside_overlap(at, limits[, 1L], limits[, 2L])
  design <- function(index) {
    d <- p[rep(which(index)[1L], length(at)), , drop = FALSE]
    d[[covariate]] <- replace(at, outside, 0)
    .mfrm_population_matrix(e, d)
  }
  L <- design(!ref) - design(ref)
  if (!is.null(standardize)) {
    L <- rbind(L, crossprod(standardize, L))
    outside <- c(outside, any(outside & standardize > 0))
  }
  # Each group's own empirical distribution stays inside its own support.
  L <- rbind(L, colMeans(M[!ref, , drop = FALSE]) - colMeans(M[ref, , drop = FALSE]))
  status <- ifelse(c(outside, FALSE), "extrapolation", "provided")
  depends <- logical(nrow(L))
  if (!length(anchors)) status[] <- "no_shared_rater"
  else if (!ready$ready) status[] <- paste(ready$reason_codes, collapse = "/")
  else if (min(linked_n) < 2L) status[] <- "single_person_link"
  else {
    depends <- .mfrm_single_person_contrast(fit$encoding, L) & status == "provided"
    if (se_type == "sandwich") status[depends] <- "single_person_regression"
  }
  estimate <- se <- rep(NA_real_, nrow(L))
  use <- which(status == "provided")
  if (length(use)) {
    # A supported linear combination can cancel a shift that affects its
    # individual coefficients. Use the original covariance only after the
    # requested rows have passed their own support test above.
    V <- stats::vcov(fit, component = "population", se_type = se_type)
    if (se_type == "sandwich" && length(.mfrm_check_facet_sandwich(fit)[["single_person_population"]]))
      V <- fit$xi_covariance_sandwich
    keys <- paste0("Pop:", names(b))
    if (anyDuplicated(keys) || anyDuplicated(rownames(V)) || anyDuplicated(colnames(V)) ||
        !all(keys %in% rownames(V)) || !all(keys %in% colnames(V))) {
      status[use] <- "covariance_unavailable"
    } else {
      A <- L[use, , drop = FALSE]
      v <- rowSums((A %*% V[keys, keys, drop = FALSE]) * A)
      est <- drop(A %*% b)
      ok <- is.finite(v) & v > 0 & is.finite(est)
      status[use[!ok]] <- "covariance_unavailable"
      estimate[use[ok]] <- est[ok]
      se[use[ok]] <- sqrt(v[ok])
    }
  }
  # Fix the family before any withholding. Never tighten a surviving interval
  # just because another member was unsupported.
  family <- if (adjust == "bonferroni") length(targets) else 1L
  margin <- stats::qnorm((1 - level) / (2 * family), lower.tail = FALSE) * se
  result <- data.frame(Target = targets,
    X = c(at, if (!is.null(standardize)) sum(at * standardize), NA_real_),
    Reference = reference, Focal = focal, Estimate = estimate, SE = se,
    Lower = estimate - margin, Upper = estimate + margin, Status = status,
    Level = level, SEType = se_type, Primary = seq_along(targets) == main,
    Adjustment = adjust, stringsAsFactors = FALSE)
  attr(result, "support") <- data.frame(Group = c(reference, focal),
    Persons = c(sum(ref), sum(!ref)), LinkedPersons = linked_n,
    Minimum = limits[, 1L], Maximum = limits[, 2L],
    Mean = c(mean(x[ref]), mean(x[!ref])))
  attr(result, "raters") <- support
  attr(result, "single_person") <- depends
  near <- function(z, radius = 0) abs(x - z) <= radius + tol(pmax(abs(x), abs(z), radius))
  counts <- function(index, radius = 0)
    vapply(at, function(z) sum(index & near(z, radius)), integer(1))
  points <- data.frame(X = at, ReferenceN = counts(ref), FocalN = counts(!ref),
    Weight = standardize %||% NA_real_)
  if (!is.null(support_radius)) {
    points$Radius <- support_radius
    points$ReferenceNear <- counts(ref, support_radius)
    points$FocalNear <- counts(!ref, support_radius)
    attr(result, "local_raters") <- do.call(rbind, lapply(at, function(z)
      data.frame(X = z, Radius = support_radius, by_rater(near(z, support_radius)[pairs$person]))))
  }
  attr(result, "points") <- points
  attr(result, "basis") <- data.frame(Group = group, Covariate = covariate, RaterFacet = rater_facet,
    Panel = "Fixed observed raters", Adjustment = adjust, FamilySize = family,
    Refitted = refitted, Assumption = anchor_reason %||%
      "All shared raters are assumed invariant. Check for group-specific severity.")
  if (refitted) {
    attr(result, "refit_manifest") <- fit$provenance$manifest
    # Compare against the original calibration without another fit. Each
    # specification retains its own support and covariance checks.
    base <- mfrm_group_contrasts(common_fit, group, covariate, at, reference,
      standardize, rater_facet, level = level, se_type = se_type, adjust = adjust)
    attr(result, "sensitivity") <- data.frame(
      Target = targets, X = result$X, AllShared = base$Estimate, Specified = estimate,
      Difference = estimate - base$Estimate, AllSharedStatus = base$Status, SpecifiedStatus = status,
      AllSharedSinglePerson = attr(base, "single_person", exact = TRUE), SpecifiedSinglePerson = depends)
  }
  result
}

# Keep the diagnostic range display and the estimability check on the same endpoints.
.mfrm_outside_overlap <- function(at, minimum, maximum) {
  lower <- max(minimum)
  upper <- min(maximum)
  tol <- 8 * .Machine$double.eps
  at < lower - tol * abs(lower) | at > upper + tol * abs(upper)
}

# A direction supported by just one person has no independent score replication.
# L is either a population contrast or a contrast in the free coordinates of
# one facet. The joint design puts population columns before facet locations.
.mfrm_single_person_contrast <- function(enc, L, facet_cols = NULL, alpha = NULL,
                                         exclude_interactions = FALSE) {
  n <- if (is.null(L)) sum(enc$facet_n_levels[seq_along(enc$base_facets)]) else nrow(L)
  person <- enc$person0 + 1L
  population <- if (identical(enc$pop_mode, 1L)) enc$pop_X_mat[person, , drop = FALSE] else
    matrix(0, length(person), 0L)
  if (is.null(L)) n <- n + ncol(population)
  if (ncol(population)) {
    if (length(enc$person_anchor)) population[is.finite(enc$person_anchor[person]), ] <- 0
    # Full-predictor slopes cancel from every row. Ability-only slopes
    # multiply just the population part when slopes are held fixed.
    if (identical(enc$slope_formula, 1L)) population <- alpha * population
  }
  # Repeats within a person disappear together. A row owned by several
  # people survives every single deletion and only needs one copy.
  rows <- which(!duplicated(cbind(person, enc$facet_mat0)))
  keys <- cbind(population, enc$facet_mat0)[rows, , drop = FALSE]
  first <- !duplicated(keys)
  shared <- duplicated(keys, fromLast = TRUE)[first]
  if (all(shared)) return(logical(n))
  rows <- rows[first]
  owner <- person[rows]
  owner[shared] <- 0L

  B <- .mfrm_population_location_design(enc, population, rows, exclude_interactions)
  blocks <- if (is.null(L)) {
    lapply(seq_along(enc$base_facets), function(f) .mfrm_facet_basis(enc, f))
  } else list(L)
  cols <- if (is.null(L)) .mfrm_facet_block_columns(blocks, ncol(population)) else
    list(if (is.null(facet_cols)) seq_len(ncol(L)) else ncol(population) + facet_cols)
  # Check the regression coefficients along with the facet locations in
  # one decomposition. The SD is not a column of the mean design.
  if (is.null(L) && ncol(population)) {
    blocks <- c(blocks, list(diag(ncol(population))))
    cols <- c(cols, list(seq_len(ncol(population))))
  }
  .mfrm_single_person_rank(B, owner, blocks, cols)
}

.mfrm_fixed_contrast <- function(weights, basis, free_coef) {
  if (!ncol(free_coef)) return(rep(TRUE, nrow(weights)))
  b_row <- rowSums(abs(basis))
  contrib_scale <- apply(abs(weights), 1L, function(w) max(w * b_row, 0))
  apply(abs(free_coef), 1L, max) <= 100 * .Machine$double.eps * contrib_scale
}

.mfrm_facet_block_columns <- function(blocks, start = 0L) {
  width <- vapply(blocks, ncol, integer(1))
  offset <- start + cumsum(width) - width
  Map(function(i, n) i + seq_len(n), offset, width)
}

# Evaluate any number of facet blocks in one pass. Fixed coordinates
# have zero columns. Columns for nuisance parameters stay in the design.
.mfrm_single_person_rank <- function(B, owner, blocks, cols) {
  lost <- logical(sum(vapply(blocks, nrow, integer(1))))
  if (!ncol(B)) return(lost)
  scale <- apply(abs(B), 2L, max)
  scale[scale == 0] <- 1
  B <- sweep(B, 2L, scale, "/")
  # Deleting a person can lose rank only if that block's leverage has
  # an eigenvalue of one, so its trace must be at least one.
  Q <- qr.Q(qr(B, tol = 1e-10))
  trace <- rowsum(rowSums(Q^2), owner, reorder = FALSE)
  candidates <- as.integer(rownames(trace)[trace[, 1L] >= 1 - sqrt(.Machine$double.eps)])
  if (!any(candidates != 0L)) return(lost)
  target <- Map(function(L, j) if (length(j)) sweep(L, 2L, scale[j], "/") else L, blocks, cols)
  for (i in candidates[candidates != 0L]) {
    # Keep both the original facet constraints and the target weights.
    rest <- B[owner != i, , drop = FALSE]
    if (!nrow(rest)) return(unlist(lapply(target, function(t) rowSums(abs(t)) > 0), use.names = FALSE))
    rank <- qr(rest, tol = 1e-10)$rank
    if (rank == ncol(B)) next
    # Use the same rank rule as calibration and an orthonormal null basis.
    null <- svd(rest, nu = 0L, nv = ncol(B))$v[, seq_len(ncol(B)) > rank, drop = FALSE]
    lost <- lost | unlist(Map(function(t, j) {
      rowSums(abs(t %*% null[j, , drop = FALSE])) > 1e-10 * rowSums(abs(t))
    }, target, cols), use.names = FALSE)
  }
  unname(lost)
}

# The public facet covariance is for the reported locations. A supported
# difference can cancel a common shift that affects both endpoints, so its
# covariance must still be computed from the fitted free coordinates.
.mfrm_check_facet_sandwich <- function(fit, prep = NULL) {
  cached <- !is.null(fit[["single_person_facets"]]) &&
    (!identical(fit$method, "MML") || !is.null(fit[["single_person_population"]]))
  if (!isTRUE(fit$readiness$ready) || cached ||
      !fit$method %in% c("MML", "MML_testlet") || !NROW(fit$facets)) return(fit)
  single <- if (identical(fit$method, "MML_testlet")) {
    .testlet_single_person(fit, prep = prep)
  } else .mfrm_single_person_contrast(fit$encoding, NULL, alpha = fit$alpha_obs,
    exclude_interactions = isTRUE(fit$control$interaction_l2_pen > 0) &&
      !isTRUE(fit$control$facet_l2_pen > 0))
  if (identical(fit$method, "MML")) {
    facets <- seq_len(NROW(fit$facets))
    population <- which(single[-facets])
    fit$single_person_population <- population
    if (length(population)) fit$population$table$SandwichSE[population] <- NA_real_
    single <- single[facets]
  }
  fit$single_person_facets <- which(single)
  if (any(single)) {
    fit$facets$SandwichSE[single] <- NA_real_
    for (f in unique(fit$facets$Facet[single])) {
      V <- fit$covariance_sandwich[[f]]
      if (!length(V)) next
      ids <- fit$facets$Level[single & fit$facets$Facet == f]
      V[ids, ] <- V[, ids] <- NA_real_
      fit$covariance_sandwich[[f]] <- V
    }
  }
  fit
}

# Mask the public covariance only. Supported contrasts use the original
# joint covariance after a separate check of their own estimability.
.mfrm_population_sandwich <- function(fit) {
  V <- fit$xi_covariance_sandwich
  single <- .mfrm_check_facet_sandwich(fit)[["single_person_population"]]
  if (length(single) && is.matrix(V)) {
    i <- fit$xi_layout$n_xi + single
    V[i, ] <- V[, i] <- NA_real_
  }
  V
}

.mfrm_contrast_sandwich <- function(fit, facet, basis, cols) {
  V <- fit$covariance_sandwich[[facet]]
  if (!any(fit$facets$Facet[fit[["single_person_facets"]]] == facet)) return(V)
  free <- if (inherits(fit, "mfrm_testlet")) fit$vcov_free_sandwich else fit$xi_covariance_sandwich
  if (!is.matrix(free) || !length(cols) || max(cols) > nrow(free)) return(V)
  basis %*% free[cols, cols, drop = FALSE] %*% t(basis)
}

# Only a deliberate choice of invariant raters can trigger a second calibration.
# Keep all ratings and the original population coding. Split every remaining
# shared rater irrespective of its p-value or a diagnostic reporting threshold.
.mfrm_group_split_fit <- function(fit, facet, split, ref) {
  .mfrm_check_refit_design(fit)
  e <- fit$encoding
  if (any(unlist(e$anchor_fixed) != 0L) || length(e$group_anchors) ||
      any(e$has_custom_facet_map) || length(e$explanatory_meta) ||
      any(e$facet_noncenter != 0L) || any(e$facet_dummy != 0L) ||
      any(e$facet_signs != -1) || isTRUE(e$has_custom_step_map) ||
      !is.null(e$category_support) || length(e$duplicate_rows))
    stop("Splitting raters requires an unconstrained centered RSM with distinct rating cells.", call. = FALSE)
  d <- e$retained_data
  r <- match(facet, e$base_facets)
  levels <- e$facet_levels[[r]]
  id <- levels[e$facet_mat0[, r] + 1L]
  replace <- !ref[e$person0 + 1L] & id %in% split
  extra <- tail(make.unique(c(levels, split)), length(split))
  id[replace] <- extra[match(id[replace], split)]
  d[[facet]] <- id
  p <- e$pop_predictors
  for (key in names(e$pop_contrasts)) {
    if (is.character(p[[key]])) p[[key]] <- factor(p[[key]], levels = e$pop_xlevels[[key]])
    if (is.logical(p[[key]])) p[[key]] <- factor(p[[key]], levels = c(FALSE, TRUE))
    if (is.factor(p[[key]])) attr(p[[key]], "contrasts") <- e$pop_contrasts[[key]]
  }
  pid <- tail(make.unique(c(names(p), ".person")), 1L)
  p[[pid]] <- e$person_levels
  spec <- fit$provenance$specification
  control <- spec[c("quad_points", "mml_integration", "maxit", "reltol")]
  alt <- fit_mfrm(d, e$person_col, e$base_facets, e$score_col, method = "MML", model = "RSM",
    rating_min = fit$rating_min, rating_max = fit$rating_max,
    population_formula = e$pop_formula, person_data = p,
    population_sd = if (isTRUE(e$fix_pop_sd)) e$fixed_sigma,
    spec = list(person_id = pid), control = control)
  if (!identical(e$person_levels, alt$encoding$person_levels) ||
      !identical(e$score0, alt$encoding$score0) || !identical(e$person0, alt$encoding$person0))
    stop("Rater split changed the retained persons or ratings.", call. = FALSE)
  alt
}

.mfrm_requested_groups <- function(fit, request, level, se_type, rater_facet = NULL) {
  keys <- names(request)
  allowed <- setdiff(names(formals(mfrm_group_contrasts)), c("fit", "level", "se_type"))
  if (!is.list(request) || !all(c("group", "covariate", "at", "reference") %in% keys) ||
      anyDuplicated(keys) || !all(keys %in% allowed))
    stop("group_contrasts must be a named list with group, covariate, at and reference. ",
         "Set the interval level and contrast covariance on the summary or report.", call. = FALSE)
  if (!"rater_facet" %in% keys && !is.null(rater_facet)) request$rater_facet <- rater_facet
  do.call(mfrm_group_contrasts, c(list(fit = fit, level = level, se_type = se_type), request),
          quote = TRUE)
}

.mfrm_group_tables <- function(x) {
  if (is.null(x)) return(list())
  tables <- list("Latent group contrasts" = x,
       "Group comparison assumptions" = attr(x, "basis", exact = TRUE),
       "Covariate ranges by group" = attr(x, "support", exact = TRUE),
       "Persons at each comparison point" = attr(x, "points", exact = TRUE),
       "Persons by rater and group" = attr(x, "raters", exact = TRUE))
  tables[["Persons near each point by rater"]] <- attr(x, "local_raters", exact = TRUE)
  tables[["Rater anchor sensitivity"]] <- attr(x, "sensitivity", exact = TRUE)
  single <- which(attr(x, "single_person", exact = TRUE) %in% TRUE)
  if (length(single))
    tables[["Contrasts depending on one person"]] <- x[single, c("Target", "X", "Status"), drop = FALSE]
  tables
}

.mfrm_group_overview <- function(x, digits = 3L) {
  if (is.null(x)) return(character())
  info <- attr(x, "basis", exact = TRUE)
  primary <- which(x$Primary %in% TRUE)
  withheld <- table(x$Status[x$Status != "provided"])
  total <- sum(withheld)
  fmt <- function(z) format(z, digits = max(1L, digits), trim = TRUE)
  method <- if (identical(info$Adjustment, "bonferroni"))
    paste0("Bonferroni intervals across all ", info$FamilySize, " rows including withheld rows")
  else "pointwise intervals, no simultaneous coverage claim"
  out <- c(paste0("Latent ability difference in logits (", x$Focal[1L], " minus ", x$Reference[1L],
                  "). Fixed observed raters only. ", 100 * x$Level[1L], "% ", method, "."),
           paste0(nrow(x), " comparisons, ", nrow(x) - total, " provided, ", total, " withheld",
                  if (total) paste0(" (", paste(names(withheld), withheld, sep = "=", collapse = ", "), ")"), "."))
  if (length(primary)) {
    i <- primary[1L]
    target <- switch(x$Target[i], same_x = paste(info$Covariate, "=", x$X[i]),
                     standardized = "standardized (common weights)",
                     group_means = "group means (includes composition)")
    result <- if (x$Status[i] != "provided") paste("withheld", x$Status[i]) else
      paste0(fmt(x$Estimate[i]), " [", fmt(x$Lower[i]), ", ", fmt(x$Upper[i]), "]")
    out <- c(out, paste0("Primary comparison at ", target, " is ", result, "."))
  } else out <- c(out, "No primary comparison specified.")
  single <- which(attr(x, "single_person", exact = TRUE) %in% TRUE)
  if (length(single)) {
    affected <- ifelse(x$Target[single] == "same_x", paste(info$Covariate, "=", x$X[single]), x$Target[single])
    out <- c(out, paste0("Contrasts depending on a single person (", paste(affected, collapse = ", "),
                         "). Model intervals require model assumptions. Sandwich inference is withheld for these rows."))
  }
  sens <- attr(x, "sensitivity", exact = TRUE)
  if (!is.null(sens)) {
    r <- attr(x, "raters", exact = TRUE)
    d <- sens$Difference
    change <- if (length(primary)) {
      paste("Change in primary estimate", if (is.finite(d[primary])) fmt(d[primary]) else "unavailable")
    } else if (any(is.finite(d))) {
      paste("Largest absolute change", fmt(max(abs(d), na.rm = TRUE)))
    } else "No comparable estimates"
    out <- c(out, paste0("Rater split refit with invariant raters ", paste(r$Rater[r$Invariant], collapse = ", "),
                         ". ", change, " (specified minus all shared, descriptive only)."))
  }
  c(out, info$Assumption)
}

.mfrm_print_groups <- function(x, digits, max_rows) {
  if (is.null(x)) return(invisible(NULL))
  cat("Latent group contrasts (focal minus reference, logits)\n")
  cat(.mfrm_group_overview(x, digits), sep = "\n")
  rows <- seq_len(nrow(x))
  if (length(rows) > max_rows) {
    priority <- unique(c(which(x$Primary %in% TRUE), which(x$Status != "provided"),
                         which(x$Target != "same_x"), rows))
    rows <- sort(head(priority, max_rows))
    n <- nrow(x) - length(rows)
    cat(n, if (n == 1L) "row" else "rows", "omitted. Use max_rows = Inf to show all comparisons.\n")
  }
  print(x[rows, , drop = FALSE], digits = digits, row.names = FALSE)
}
