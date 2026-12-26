# For a two-group latent regression the model matrix, not coefficient
# position or treatment coding, defines the comparison on the logit scale.
#' @export
mfrm_group_contrasts <- function(fit, group, covariate, at, reference,
                                 standardize = NULL, rater_facet = "Rater",
                                 anchor_levels = NULL, anchor_reason = NULL,
                                 level = 0.95, se_type = c("model", "sandwich"),
                                 support_radius = NULL) {
  .mfrm_validate_fit(fit)
  .mfrm_validate_interval_level(level)
  se_type <- match.arg(se_type)
  e <- fit$encoding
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
  ready <- .mfrm_readiness(fit)
  refitted <- length(split) > 0L && ready$ready && min(linked_n) >= 2L
  if (refitted) {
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
  lower <- max(limits[, 1L])
  upper <- min(limits[, 2L])
  outside <- at < lower - tol(lower) | at > upper + tol(upper)
  design <- function(index) {
    d <- p[rep(which(index)[1L], length(at)), , drop = FALSE]
    d[[covariate]] <- replace(at, outside, 0)
    .mfrm_population_matrix(e, d)
  }
  L <- design(!ref) - design(ref)
  target <- rep("same_x", length(at))
  if (!is.null(standardize)) {
    L <- rbind(L, crossprod(standardize, L))
    target <- c(target, "standardized")
    outside <- c(outside, any(outside & standardize > 0))
  }
  # Each group's own empirical distribution stays inside its own support.
  L <- rbind(L, colMeans(M[!ref, , drop = FALSE]) - colMeans(M[ref, , drop = FALSE]))
  status <- ifelse(c(outside, FALSE), "extrapolation", "provided")
  if (!length(anchors)) status[] <- "no_shared_rater"
  else if (!ready$ready) status[] <- paste(ready$reason_codes, collapse = "/")
  else if (min(linked_n) < 2L) status[] <- "single_person_link"
  else if (se_type == "sandwich") {
    depends <- .mfrm_single_person_contrast(M, L)
    status[status == "provided" & depends] <- "single_person_regression"
  }
  estimate <- se <- rep(NA_real_, nrow(L))
  use <- which(status == "provided")
  if (length(use)) {
    V <- stats::vcov(fit, component = "population", se_type = se_type)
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
  margin <- stats::qnorm((1 - level) / 2, lower.tail = FALSE) * se
  result <- data.frame(Target = c(target, "group_means"),
    X = c(at, if (!is.null(standardize)) sum(at * standardize), NA_real_),
    Reference = reference, Focal = focal, Estimate = estimate, SE = se,
    Lower = estimate - margin, Upper = estimate + margin, Status = status,
    Level = level, SEType = se_type, stringsAsFactors = FALSE)
  attr(result, "support") <- data.frame(Group = c(reference, focal),
    Persons = c(sum(ref), sum(!ref)), LinkedPersons = linked_n,
    Minimum = limits[, 1L], Maximum = limits[, 2L],
    Mean = c(mean(x[ref]), mean(x[!ref])))
  attr(result, "raters") <- support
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
    Refitted = refitted, Assumption = anchor_reason %||%
      "All shared raters are assumed invariant. Check for group-specific severity.")
  result
}

# A unit-leverage person's score cannot measure sampling variation in a
# direction identified only by that person. L M^+ gives the contribution of
# that direction to each requested contrast, including weighted contrasts.
.mfrm_single_person_contrast <- function(M, L) {
  q <- qr(M)
  Q <- qr.Q(q)
  single <- rowSums(Q^2) >= 1 - 64 * .Machine$double.eps
  if (!any(single)) return(rep(FALSE, nrow(L)))
  directions <- backsolve(qr.R(q), t(Q[single, , drop = FALSE]))
  A <- L[, q$pivot, drop = FALSE]
  tolerance <- 64 * .Machine$double.eps * pmax(1, abs(A) %*% abs(directions))
  rowSums(abs(A %*% directions) > tolerance) > 0L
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

.mfrm_requested_groups <- function(fit, request, level, se_type, rater_facet = "Rater") {
  keys <- names(request)
  allowed <- setdiff(names(formals(mfrm_group_contrasts)), c("fit", "level", "se_type"))
  if (!is.list(request) || !all(c("group", "covariate", "at", "reference") %in% keys) ||
      anyDuplicated(keys) || !all(keys %in% allowed))
    stop("group_contrasts must be a named list with group, covariate, at and reference. ",
         "Set the interval level and contrast covariance on the summary or report.", call. = FALSE)
  if (!"rater_facet" %in% keys) request$rater_facet <- rater_facet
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
  tables
}

.mfrm_print_groups <- function(x, digits, max_rows) {
  if (is.null(x)) return(invisible(NULL))
  cat("Latent group contrasts (focal minus reference, logits)\n")
  print(head(x, max_rows), digits = digits, row.names = FALSE)
  info <- attr(x, "basis", exact = TRUE)
  cat(if (info$Refitted) "Rater split refit. " else "", info$Assumption, "\n", sep = "")
}
