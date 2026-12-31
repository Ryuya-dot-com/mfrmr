#' Model dependence among ratings of the same performance
#'
#' Do scores on different criteria tend to move together when one judge
#' rates the same performance? Supply one row per rating and define the
#' shared block with `testlet`. Use `summary(fit)$overview` to check
#' convergence and readiness. A successful optimizer exit can still fail
#' the projected gradient check. Inspect `checks$MaxProjectedGradient` and
#' `checks$OptimizerReady` in the summary before using `variance_intervals` to see how much
#' variation the block shares, in squared logits.
#'
#' @details The estimator uses marginal maximum likelihood with recursive
#'   Gauss-Hermite quadrature in C++ for one or two nested stages.
#'   Choose common steps (`"RSM"`), partial credit (`"PCM"`) or generalized
#'   partial credit (`"GPCM"`, alias `"GMFRM"`). The model supports individual
#'   `anchors`, `group_anchors` and zero-margin `facet_interactions`.
#'   See Cai (2010) and Cai, Yang and Hansen (2011) for related methods.
#'
#'   If one person's ratings are essential to identify a facet location,
#'   the person-clustered sandwich interval is withheld with reason
#'   `single_person_facet`. This check keeps the fitted mean and
#'   facet constraints. Use [mfrm_contrasts()] to check specific
#'   differences, which may still have independent support.
#'
#'   For `predict(fit, type = "decision", cut_scores = list(logit = 0))`,
#'   `Decision` compares the unrounded EAP estimate to the logit cut.
#'   Companion fits inherit the workflow decision rule. The default for
#'   standalone fits is at or above. A lower rule includes equality in
#'   the lower category, and a no-decision rule rejects classification.
#'   `PassProb` uses the chosen tail of the normal posterior approximation
#'   conditional on the fitted calibration.
#'   `level` controls only the `Certainty` screen. `ClearPass` requires
#'   `PassProb >= (1 + level) / 2`, `ClearFail` requires
#'   `PassProb <= (1 - level) / 2`, and values between them are `Borderline`.
#'   See `attr(out, "summary")` for the decision and certainty denominators
#'   at each cut, including when either is unavailable.
#' @param data Data frame of ordinal ratings.
#' @param person Column name of examinee identifiers (default `"Person"`).
#' @seealso [check_mfrm_testlet_design()] for the observed replication at each stage.
#' @param testlet Character vector of length 1 (single block within person, e.g.
#'   `"Rater"` for within-performance halo or `"Task"` for essay dependence) or
#'   length 2 (nested two-stage hierarchy within person, e.g. `c("Task", "Rater")`).
#'   Columns named in `testlet` may also appear in `facets` as fixed main effects.
#' @param facets Optional character vector of fixed-effect facet column names.
#'   With no fixed facets, summaries and facet interval tables have zero facet rows.
#' @param score Column name of rubric scores (default `"Score"`).
#' @param model `"RSM"` (shared step thresholds), `"PCM"` (step thresholds
#'   varying across `step_facet`), or `"GPCM"` (alias `"GMFRM"`; adds
#'   geometric-mean-one discrimination slopes across `slope_facet`).
#' @param step_facet Facet column owning step thresholds when `model = "PCM"`
#'   (or optionally when `model = "GPCM"`).
#' @param slope_facet Character vector of one or more columns in `facets` whose
#'   levels receive geometric-mean-one discrimination slopes when `model = "GPCM"`.
#' @param slope_type `"full_predictor"` (default; scales the entire predictor
#'   and step thresholds) or `"ability_only"` (scales latent person and testlet
#'   abilities only).
#' @param rating_min,rating_max Optional integer lower and upper rubric bounds.
#' @param rating_levels All distinct numeric rubric labels in increasing order,
#'   including unused grades. Omit `rating_min` and `rating_max` when supplied.
#' @param anchors Optional `data.frame(Facet, Level, Anchor)` fixing facet levels.
#' @param positive_facets Optional character vector of facets oriented
#'   positively (higher estimate = easier / more lenient).
#' @param group_anchors Optional `data.frame(Facet, Level, Group, GroupValue)`
#'   imposing group-mean anchor constraints on fixed facets.
#' @param facet_interactions Optional length-2 character vector or list of
#'   length-2 character vectors naming fixed facet pairs for zero-margin
#'   interaction terms.
#' @param interaction_policy `"strict"` (default; requires every interaction cell
#'   to be observed) or `"observed_cells"` (constructs an orthogonal residual
#'   interaction basis on observed cells only).
#' @param weight Optional column name of nonnegative observation weights.
#' @param fixed_population_mean Optional fixed examinee ability mean.
#' @param fixed_person_variance Optional fixed examinee ability variance (`>= 0`).
#' @param fixed_testlet_variance Optional fixed testlet variance (scalar or
#'   length-2 vector for 2-stage testlets; `0` recovers ordinary MML).
#' @param quad_points Integer Gauss-Hermite order for person ability (default `31L`).
#' @param inner_quad_points Integer Gauss-Hermite order for Level-1 testlet
#'   integration (default `15L`).
#' @param leaf_quad_points Integer Gauss-Hermite order for Level-2 nested
#'   sub-testlet integration when `length(testlet) == 2L` (default `inner_quad_points`).
#' @param verify_quadrature Logical; when `TRUE` (default), re-evaluates the
#'   solution at different orders on active axes (242 at the 243-node limit).
#'   A positive likelihood gradient outside tolerance at zero can trigger
#'   re-estimation of a free person or testlet variance. Fixed values are retained.
#'   Also compares starts at zero and at larger variances on a common
#'   higher-order grid. This does not guarantee a global maximum.
#'   Both fit functions withhold inference and predictions if verification is off.
#' @param maxit Maximum `L-BFGS-B` iterations per start (default `300L`).
#' @param reltol Relative convergence tolerance (default `1e-8`).
#' @param missing `"omit"` (default) drops incomplete rows; `"error"` raises an
#'   error (`"fail"` is accepted as a deprecated alias).
#' @param on_unmatched_anchor `"error"` (default) rejects anchors for levels not
#'   observed in retained ratings; `"warn"` emits a warning and withholds inference.
#' @param repeated_ratings `"review"` (default) flags duplicate rating cells
#'   across `(person, testlet, facets)` for review; `"independent"` declares them
#'   independent repeat occasions. The policy also applies within incoming
#'   batches and withholds predictions only for affected people. Conditional
#'   log predictions flag cells shared with calibration for separate review.
#' @param include_fair The default keeps the FairM columns in
#'   the person table. Set to `FALSE` to defer scoring to `predict()`.
#' @return An S3 object of class `"mfrm_testlet"`. The summary distinguishes
#'   `Converged` from `InferenceReady` and reports `variance_intervals` for
#'   the requested confidence level and standard errors. See `readiness` for
#'   fit-level review reasons and `block_design` for observed replication.
#'   Profile intervals recheck quadrature at constrained estimates, including
#'   variances that move away from zero. Check the interval status for failed
#'   optimization or unresolved quadrature.
#' @export
fit_mfrm_testlet <- function(data,
                             person = "Person",
                             testlet = NULL,
                             facets = NULL,
                             score = "Score",
                             model = c("RSM", "PCM", "GPCM"),
                             step_facet = NULL,
                             rating_min = NULL,
                             rating_max = NULL,
                             anchors = NULL,
                             weight = NULL,
                             fixed_population_mean = NULL,
                             fixed_person_variance = NULL,
                             fixed_testlet_variance = NULL,
                             quad_points = 31L,
                             inner_quad_points = 15L,
                             leaf_quad_points = inner_quad_points,
                             verify_quadrature = TRUE,
                             maxit = 300L,
                             reltol = 1e-8,
                             missing = c("omit", "error"),
                             on_unmatched_anchor = c("error", "warn"),
                             repeated_ratings = c("review", "independent"),
                             include_fair = TRUE,
                             slope_facet = NULL,
                             slope_type = c("full_predictor", "ability_only"),
                             group_anchors = NULL,
                             facet_interactions = NULL,
                             interaction_policy = c("strict", "observed_cells"),
                             positive_facets = NULL,
                             rating_levels = NULL) {
  .testlet_validate_controls(testlet, fixed_population_mean, fixed_person_variance,
                             fixed_testlet_variance, quad_points, inner_quad_points,
                             leaf_quad_points, verify_quadrature, maxit, reltol, include_fair)
  t0 <- proc.time()[[3L]]
  missing <- .mfrm_match_missing(missing, c("omit", "error"))
  on_unmatched_anchor <- match.arg(on_unmatched_anchor)
  repeated_ratings <- match.arg(repeated_ratings)
  prep <- .testlet_prepare_data(
    data = data, person = person, testlet = testlet, facets = facets,
    score = score, model = model, step_facet = step_facet,
    slope_facet = slope_facet, slope_type = slope_type,
    rating_min = rating_min, rating_max = rating_max, rating_levels = rating_levels,
    anchors = anchors, group_anchors = group_anchors,
    facet_interactions = facet_interactions,
    interaction_policy = interaction_policy,
    positive_facets = positive_facets,
    weight = weight, missing = missing,
    on_unmatched_anchor = on_unmatched_anchor,
    repeated_ratings = repeated_ratings
  )
  sol <- .testlet_solve(
    prep = prep,
    quad_points = quad_points,
    inner_quad_points = inner_quad_points,
    leaf_quad_points = leaf_quad_points,
    fixed_population_mean = fixed_population_mean,
    fixed_person_variance = fixed_person_variance,
    fixed_testlet_variance = fixed_testlet_variance,
    verify_quadrature = verify_quadrature,
    maxit = maxit,
    reltol = reltol
  )
  out <- .testlet_format_output(prep, sol, elapsed_sec = proc.time()[[3L]] - t0, include_fair = include_fair)
  scale_spec <- if (is.null(prep$rating_levels)) {
    list(rating_min = prep$rating_min, rating_max = prep$rating_max)
  } else list(rating_levels = prep$rating_levels)
  out$provenance <- .testlet_calibration_provenance(
    out, data,
    c(list(
      person = person, testlet = testlet, facets = facets, score = score,
      model = prep$model, step_facet = prep$step_facet, slope_facet = prep$slope_facet,
      slope_type = prep$slope_type), scale_spec, list(
      anchors = anchors, group_anchors = group_anchors,
      facet_interactions = facet_interactions, interaction_policy = prep$interaction_policy,
      positive_facets = positive_facets, weight = weight,
      fixed_population_mean = fixed_population_mean,
      fixed_person_variance = fixed_person_variance,
      fixed_testlet_variance = fixed_testlet_variance,
      quad_points = as.integer(quad_points),
      inner_quad_points = as.integer(inner_quad_points),
      leaf_quad_points = as.integer(leaf_quad_points),
      verify_quadrature = isTRUE(verify_quadrature),
      maxit = as.integer(maxit), reltol = as.double(reltol),
      missing = missing, on_unmatched_anchor = on_unmatched_anchor,
      repeated_ratings = repeated_ratings
    ))
  )
  .testlet_warn_near_boundary(out)
  out
}

#' @rdname fit_mfrm_testlet
#' @description Use `mfrm_testlet_batch_fit()` to fit several score columns
#'   on the same assignment. With `return_fits = FALSE` and no callback,
#'   check `InferenceReady` and `Reason` for each replicate.
#'
#' Reuses the encoded assignment across columns. With verification off, the
#' previous fit can supply starting values. Verified fits start independently.
#'
#' @param score_matrix Integer or numeric matrix with `nrow(data)` rows and one column per
#'   replicate dataset.
#' @param FUN Optional function applied to each fit, including failures.
#' @param return_fits Keep fits by default. Choose `FALSE` without `FUN`
#'   for a compact summary by replicate.
#' @param replicate_id Unique replicate IDs in column order.
#' @param on_error Choose `"record"` to retain all-invalid batches or callback
#'   errors with one status entry per replicate.
#' @return A list of fits or function results, or a compact data frame.
#' @export
mfrm_testlet_batch_fit <- function(data,
                                   score_matrix,
                                   person = "Person",
                                   testlet = NULL,
                                   facets = NULL,
                                   score = "Score",
                                   model = c("RSM", "PCM", "GPCM"),
                                   step_facet = NULL,
                                   rating_min = NULL,
                                   rating_max = NULL,
                                   anchors = NULL,
                                   fixed_population_mean = NULL,
                                   fixed_person_variance = NULL,
                                   fixed_testlet_variance = NULL,
                                   quad_points = 31L,
                                   inner_quad_points = 15L,
                                   leaf_quad_points = inner_quad_points,
                                   verify_quadrature = TRUE,
                                   maxit = 300L,
                                   reltol = 1e-8,
                                   on_unmatched_anchor = c("error", "warn"),
                                   repeated_ratings = c("review", "independent"),
                                   include_fair = TRUE,
                                   FUN = NULL, return_fits = TRUE,
                                   replicate_id = NULL, on_error = c("stop", "record"),
                                   slope_facet = NULL,
                                   slope_type = c("full_predictor", "ability_only"),
                                   group_anchors = NULL,
                                   facet_interactions = NULL,
                                   interaction_policy = c("strict", "observed_cells"),
                                   positive_facets = NULL,
                                   rating_levels = NULL) {
  .testlet_validate_controls(testlet, fixed_population_mean, fixed_person_variance,
                             fixed_testlet_variance, quad_points, inner_quad_points,
                             leaf_quad_points, verify_quadrature, maxit, reltol, include_fair)
  record <- match.arg(on_error) == "record"
  on_unmatched_anchor <- match.arg(on_unmatched_anchor)
  repeated_ratings <- match.arg(repeated_ratings)
  if (!is.matrix(score_matrix) || is.object(score_matrix) || !is.numeric(score_matrix) ||
      nrow(score_matrix) != nrow(data) || ncol(score_matrix) < 1L) {
    stop("`score_matrix` must be an integer/numeric matrix with `nrow(data)` rows and >= 1 column.",
         call. = FALSE)
  }
  n_rep <- ncol(score_matrix)
  if (!is.null(rating_levels)) {
    rating_levels <- .mfrm_rating_scale(rating_levels, rating_min, rating_max)
    # Unmatched entries become NA so a bad column fails independently.
    score_matrix[] <- .mfrm_grade_index(as.double(score_matrix), rating_levels) - 1L
    rating_min <- 0L
    rating_max <- length(rating_levels) - 1L
  }
  .mfrm_batch_design(data, score_matrix, rating_min, rating_max)
  if (length(setdiff(c(person, facets, testlet), names(data))))
    stop("Missing testlet design column(s): ", paste(setdiff(c(person, facets, testlet), names(data)), collapse = ", "), call. = FALSE)
  keys <- .mfrm_batch_keys(n_rep, colnames(score_matrix), replicate_id, FUN, return_fits)
  # Screen each column using the bounds supplied by the caller. An inferred
  # bound must never count as a declaration or come from a rejected replicate.
  errors <- vapply(seq_len(n_rep), function(i) {
    y <- score_matrix[, i]
    if (!.testlet_valid_scores(y) || (!is.null(rating_min) && any(round(y) < rating_min)) ||
        (!is.null(rating_max) && any(round(y) > rating_max)))
      return("Invalid or out-of-range replicate score.")
    tryCatch({
      .mfrm_check_category_span(
        y, rating_min %||% min(round(y)), rating_max %||% max(round(y)),
        rmin_declared = !is.null(rating_min), rmax_declared = !is.null(rating_max),
        input_rows = seq_along(y), caller = "mfrm_testlet_batch_fit()"
      )
      NA_character_
    }, error = conditionMessage)
  }, character(1))
  valid <- is.na(errors)
  if (!any(valid) && !record)
    stop("No replicate has complete ", if (is.null(rating_levels)) "integer-valued ",
         "scores inside the rubric. ", errors[1L],
         " Use `on_error = 'record'` to retain failures.", call. = FALSE)
  d0 <- as.data.frame(data, stringsAsFactors = FALSE)
  if (any(valid)) {
    d0[[score]] <- score_matrix[, which(valid)[1L]]
    if (is.null(rating_min)) rating_min <- min(round(score_matrix[, valid, drop = FALSE]))
    if (is.null(rating_max)) rating_max <- max(round(score_matrix[, valid, drop = FALSE]))
  }
  prep_base <- if (any(valid)) .testlet_prepare_data(
    data = d0, person = person, testlet = testlet, facets = facets,
    score = score, model = model, step_facet = step_facet,
    slope_facet = slope_facet, slope_type = slope_type,
    rating_min = rating_min, rating_max = rating_max,
    anchors = anchors, group_anchors = group_anchors,
    facet_interactions = facet_interactions,
    interaction_policy = interaction_policy,
    positive_facets = positive_facets,
    missing = "error",
    on_unmatched_anchor = on_unmatched_anchor,
    repeated_ratings = repeated_ratings
  )

  if (!is.null(prep_base)) prep_base$rating_levels <- rating_levels
  fits <- vector("list", n_rep)
  warm_par <- NULL
  rule <- .testlet_rules()
  reduce <- function(f, i) .mfrm_batch_reduce(f, i, keys$id[i], FUN, return_fits, record)

  for (b in seq_len(n_rep)) {
    t0 <- proc.time()[[3L]]
    if (!valid[b]) {
      fit <- structure(
        list(converged = FALSE, error = errors[b],
             readiness = list(ready = FALSE, status = "review_required", reason_codes = "invalid_replicate_score")),
        class = "mfrm_testlet"
      )
      fits[[b]] <- reduce(fit, b)
      next
    }
    yb <- as.integer(round(score_matrix[prep_base$kept_rows, b]))
    prep_b <- prep_base
    prep_b$y0 <- yb - prep_base$rating_min
    prep_b$retained_data[[score]] <- yb
    prep_b$csr <- prep_base$pack_entries(prep_b$y0)
    unobs_b <- lapply(seq_len(prep_base$n_step_groups), function(g) {
      setdiff(0:prep_base$K, unique(prep_b$y0[prep_base$row_sg0 == (g - 1L)]))
    })
    names(unobs_b) <- prep_base$step_owners
    prep_b$unobserved_categories_by_group <- unobs_b
    prep_b$unobserved_step_category <- any(lengths(unobs_b) > 0L)

    sol_b <- tryCatch(
      .testlet_solve(
        prep = prep_b,
        quad_points = quad_points,
        inner_quad_points = inner_quad_points,
        leaf_quad_points = leaf_quad_points,
        fixed_population_mean = fixed_population_mean,
        fixed_person_variance = fixed_person_variance,
        fixed_testlet_variance = fixed_testlet_variance,
        verify_quadrature = verify_quadrature,
        maxit = maxit,
        reltol = reltol,
        warm_start = warm_par, rule = rule
      ),
      error = identity
    )
    if (inherits(sol_b, "error")) {
      fit <- structure(
        list(converged = FALSE, error = conditionMessage(sol_b),
             readiness = list(ready = FALSE, status = "review_required", reason_codes = "solver_error")),
        class = "mfrm_testlet"
      )
    } else {
      if (!verify_quadrature && isTRUE(sol_b$checks$OptimizerReady) &&
          !sol_b$checks$PersonVarianceBoundary) warm_par <- sol_b$par
      fit <- .testlet_format_output(prep_b, sol_b, elapsed_sec = proc.time()[[3L]] - t0,
                                    include_fair = include_fair)
    }
    fits[[b]] <- reduce(fit, b)
  }
  .mfrm_batch_collect(fits, keys$id, return_fits)
}

# Delete all of one person's blocks together. The fitted testlet design
# includes group constraints and interactions. A fixed mean contributes
# no free column. Random blocks have mean zero under the fitted model.
.testlet_single_person <- function(fit, prep = NULL, facet = NULL, L = NULL) {
  if (is.null(prep)) prep <- .testlet_rebuild_prep(fit)
  d <- prep$retained_data
  person <- match(d[[prep$person_col]], prep$persons)
  cell <- prep$row_d0 + 1L
  rows <- which(prep$w_vec > 0)
  rows <- rows[!duplicated(cbind(person[rows], cell[rows]))]
  first <- !duplicated(cell[rows])
  shared <- duplicated(cell[rows], fromLast = TRUE)[first]
  if (all(shared)) return(logical(if (is.null(L)) nrow(fit$facets) else nrow(L)))
  rows <- rows[first]
  owner <- person[rows]
  owner[shared] <- 0L
  B <- prep$design_X[cell[rows], , drop = FALSE]
  if (!isTRUE(fit$fixed_spec$fixed_population_mean)) {
    mean_col <- if (identical(fit$slope_type, "ability_only"))
      exp(drop(prep$design_slope_X[cell[rows], , drop = FALSE] %*%
        fit$parameters_free[fit$layout$idx_gamma])) else 1
    B <- cbind(B, mean_col)
  }
  blocks <- prep$basis[prep$facets]
  cols <- .mfrm_facet_block_columns(blocks)
  if (is.null(L)) .mfrm_single_person_rank(B, owner, blocks, cols) else
    .mfrm_single_person_rank(B, owner, list(L), list(cols[[facet]]))
}

.mfrm_testlet_contrasts <- function(fit, contrasts, facet = "Criterion", study_id = NA_character_,
                                    level = 0.95, se_type = c("model", "sandwich"), response_id = NULL, tolerance = NULL) {
  fit <- .testlet_review_saved(fit)
  .mfrm_validate_interval_level(level)
  se_type <- match.arg(se_type)
  if (!is.character(study_id) || length(study_id) != 1L) {
    stop("Supply one character study identifier.", call. = FALSE)
  }
  if (!length(facet) || length(facet) != 1L || !facet %in% fit$prep$facets) {
    stop("Choose one fitted base facet.", call. = FALSE)
  }
  labels <- names(contrasts)
  if (!is.list(contrasts) || !length(contrasts) || is.null(labels) ||
      anyNA(labels) || any(!nzchar(trimws(labels))) || anyDuplicated(labels)) {
    stop("Supply a uniquely named list of contrasts.", call. = FALSE)
  }
  tab <- fit$facets[fit$facets$Facet == facet, , drop = FALSE]
  ids <- as.character(tab$Level)
  W <- matrix(0.0, length(labels), length(ids), dimnames = list(labels, ids))
  for (i in seq_along(labels)) {
    w <- contrasts[[i]]
    if (!is.numeric(w) || !is.null(dim(w)) || !length(w) || any(!is.finite(w)) ||
        is.null(names(w)) || anyDuplicated(names(w)) || !all(names(w) %in% ids) ||
        !any(w != 0) || abs(sum(w / max(abs(w)))) > 1e-10) {
      stop("Invalid weights for ", labels[i], ". Use named fitted levels and zero-sum weights.", call. = FALSE)
    }
    W[i, names(w)] <- w
  }
  fit <- .mfrm_check_facet_sandwich(fit)
  Bf_c <- fit$prep$basis[[facet]]
  cols <- .mfrm_facet_block_columns(fit$prep$basis[fit$prep$facets])[[facet]]
  V <- if (se_type == "sandwich")
    .mfrm_contrast_sandwich(fit, facet, Bf_c, cols) else fit$covariance_model[[facet]]
  ready <- isTRUE(fit$readiness$ready) && is.matrix(V) && all(is.finite(V)) &&
    !anyDuplicated(ids) && !anyDuplicated(rownames(V)) && !anyDuplicated(colnames(V)) &&
    setequal(ids, rownames(V)) && setequal(ids, colnames(V))
  fixed <- ids[tab$Anchored]
  support <- lapply(seq_along(labels), function(i) ids[W[i, ] != 0])
  free_sup <- lapply(support, setdiff, fixed)
  # Rank decisions use normalized weights. Return estimates and covariance
  # on the caller's original scale, even for very small contrasts.
  scaled <- W / apply(abs(W), 1L, max)
  basis <- Bf_c[ids, , drop = FALSE]
  free_coef <- scaled %*% basis
  is_fixed <- .mfrm_fixed_contrast(scaled, basis, free_coef)
  locs <- stats::setNames(tab$Estimate, ids)
  est <- as.double(W %*% locs)
  cov_c <- matrix(NA_real_, length(labels), length(labels), dimnames = list(labels, labels))
  if (ready) {
    cov_c <- W %*% V[ids, ids, drop = FALSE] %*% t(W)
    cov_c[is_fixed, ] <- 0.0
    cov_c[, is_fixed] <- 0.0
  }
  var_c <- diag(cov_c)
  unmatched_anc <- "unmatched_anchor" %in% fit$readiness$reason_codes
  cross_sub <- if ("Subset" %in% names(tab)) {
    vapply(seq_along(labels), function(i) {
      length(free_sup[[i]]) > 0L && length(unique(tab$Subset[match(support[[i]], ids)])) > 1L
    }, logical(1))
  } else rep(FALSE, length(labels))
  not_ready_code <- if (!isTRUE(fit$readiness$ready)) {
    paste(c("inference_not_ready", fit$readiness$reason_codes), collapse = "/")
  } else ""
  status <- character(length(labels))
  for (i in seq_along(labels)) {
    if (!unmatched_anc && is_fixed[i] && is.finite(est[i])) {
      status[i] <- "fixed_by_design"
    } else if (cross_sub[i]) {
      status[i] <- "cross_subset_link_unverified"
    } else if (!isTRUE(fit$readiness$ready)) {
      status[i] <- not_ready_code
    } else if (ready && is.finite(var_c[i]) && var_c[i] > 0) {
      status[i] <- "provided"
    } else {
      status[i] <- "nonpositive_or_unavailable_variance"
    }
  }
  single <- rep(NA, length(labels))
  eligible <- which(!is_fixed & !cross_sub & isTRUE(fit$readiness$ready))
  if (length(eligible)) {
    # A linear combination of independently identified levels cannot
    # lose identification. Rebuild the design only for affected facets.
    affected <- fit$facets$Facet[fit[["single_person_facets"]]]
    single[eligible] <- if (facet %in% affected)
      .testlet_single_person(fit, facet = facet, L = free_coef[eligible, , drop = FALSE]) else FALSE
    if (se_type == "sandwich") status[single %in% TRUE] <- "single_person_facet"
  }
  withheld <- !status %in% c("provided", "fixed_by_design")
  cov_c[withheld, ] <- cov_c[, withheld] <- NA_real_
  est[withheld] <- NA_real_
  se <- ifelse(status == "provided", sqrt(var_c), NA_real_)
  z <- stats::qnorm((1 + level) / 2)
  d <- fit$prep$retained_data
  p_col <- fit$prep$person_col
  if (!is.null(response_id)) {
    if (length(response_id) != 1L || !response_id %in% names(d) ||
        response_id %in% c(facet, fit$prep$score_col) || !is.atomic(d[[response_id]]) || !is.null(dim(d[[response_id]]))) {
      stop("response_id must name a retained-data column.", call. = FALSE)
    }
    resp_val <- d[[response_id]]
    blank_resp <- !is.na(resp_val) & !nzchar(trimws(as.character(resp_val)))
    if (any(blank_resp)) d[[response_id]][blank_resp] <- NA
  }
  keys <- unique(c(p_col, setdiff(fit$prep$facets, facet), response_id))
  paired <- repeated <- rep(NA_integer_, length(labels))
  if (all(c(keys, facet) %in% names(d))) {
    cells <- d[stats::complete.cases(d[c(keys, facet)]), c(keys, facet), drop = FALSE]
    if (nrow(cells) > 0L) {
      groups <- do.call(paste, lapply(cells[keys], function(x) match(x, unique(x))))
      used <- split(as.character(cells[[facet]]), groups)
      paired <- vapply(support, function(s) sum(vapply(used, function(x) all(s %in% x), logical(1))), integer(1))
      repeated <- vapply(support, function(s) sum(vapply(used, function(x)
        all(s %in% x) && anyDuplicated(x[x %in% s]) > 0L, logical(1))), integer(1))
    } else {
      paired <- repeated <- integer(length(labels))
    }
  }
  w_pos_rows <- if (!is.null(fit$prep$w_vec)) fit$prep$w_vec > 0 else rep(TRUE, nrow(d))
  shared_p <- vapply(seq_along(labels), function(i) {
    pos <- ids[W[i, ] > 0]; neg <- ids[W[i, ] < 0]
    length(intersect(unique(d[[p_col]][w_pos_rows & d[[facet]] %in% pos]),
                     unique(d[[p_col]][w_pos_rows & d[[facet]] %in% neg])))
  }, integer(1))
  shared_r <- if (is.null(response_id)) rep(NA_integer_, length(labels)) else {
    vapply(seq_along(labels), function(i) {
      w_row <- W[i, as.character(d[[facet]])]
      rows_i <- which(!is.na(w_row) & w_row != 0 & w_pos_rows)
      if (!length(rows_i)) return(0L)
      known_i <- rows_i[stats::complete.cases(d[rows_i, c(p_col, response_id), drop = FALSE])]
      if (length(known_i) < length(rows_i)) return(NA_integer_)
      r_code <- paste(match(d[[p_col]][known_i], unique(d[[p_col]][known_i])),
                      match(trimws(as.character(d[[response_id]][known_i])),
                            unique(trimws(as.character(d[[response_id]][known_i])))),
                      sep = ":")
      length(intersect(unique(r_code[w_row[known_i] > 0]),
                       unique(r_code[w_row[known_i] < 0])))
    }, integer(1))
  }

  est_df <- data.frame(
    Study = rep(as.character(study_id), length(labels)),
    Facet = facet,
    Contrast = labels,
    Estimate = est,
    SE = se,
    Lower = est - z * se,
    Upper = est + z * se,
    Level = level,
    Interval = paste(se_type, "Wald"),
    Unit = if (identical(fit$slope_type, "ability_only")) "response logit" else "logit",
    FacetSign = tab$Sign[1L],
    PositiveLocation = .mfrm_positive_location(fit, tab$Sign[1L]),
    Status = status,
    MatchedBlocks = paired,
    MatchedWithRepeat = repeated,
    SharedPersons = shared_p,
    SinglePerson = single,
    SharedResponses = shared_r,
    JMLInformativeSharedPersons = rep(NA_integer_, length(labels)),
    LinkBasis = ifelse(status == "fixed_by_design", "fixed constraints",
      if (any(fit$facets$Anchored %in% TRUE)) "testlet population model conditional on calibration anchors" else
      "testlet population model and observed rating design"),
    stringsAsFactors = FALSE
  )
  design_df <- data.frame(
    Study = study_id, Model = fit$model, Estimator = fit$method,
    InputRows = fit$prep$input_rows %||% NA_integer_, RetainedRows = fit$n_obs, Persons = fit$n_person,
    Subsets = if (!is.null(fit$connectivity$n_subsets)) fit$connectivity$n_subsets else 1L,
    ScoreMin = min(.mfrm_rating_values(fit)), ScoreMax = max(.mfrm_rating_values(fit)),
    StepFacet = fit$step_facet %||% "shared",
    CenteringScope = if (length(fixed) || (is.data.frame(fit$prep$group_anchors) && nrow(fit$prep$group_anchors) > 0L)) "anchored" else "facet",
    FacetNoncentered = length(fixed) > 0L || (is.data.frame(fit$prep$group_anchors) && nrow(fit$prep$group_anchors) > 0L),
    FixedLevels = length(fixed),
    GroupAnchorRows = if (is.data.frame(fit$prep$group_anchors)) as.integer(nrow(fit$prep$group_anchors)) else 0L,
    RaterLevels = if ("Rater" %in% fit$prep$facets) length(fit$prep$facet_levels$Rater) else NA_integer_,
    PopulationMode = paste0("testlet:", paste(fit$testlet, collapse = "->")),
    CalibrationVersion = .mfrm_calibration_version(fit),
    CovarianceBasis = if (se_type == "sandwich") "person-clustered sandwich (testlet MML)" else "observed information (testlet MML)",
    ResponseIdentifier = response_id %||% NA_character_,
    BlockIdentifiers = paste(keys, collapse = ", "),
    stringsAsFactors = FALSE
  )
  exposure <- as.data.frame(table(factor(d[[facet]], levels = ids)), stringsAsFactors = FALSE)
  names(exposure) <- c("Level", "RetainedRows")
  structure(list(
    estimates = .mfrm_contrast_output(est_df, tolerance),
    weights = W,
    covariance = cov_c,
    design = design_df,
    facet_counts = lengths(fit$prep$facet_levels),
    exposure = exposure,
    overlap = NULL,
    steps = fit$steps,
    anchors = NULL
  ), class = c("mfrm_contrasts", "list"))
}

# Match the optimizer's search limit, including when displaying a saved fit.
.testlet_variance_cap <- 16
.testlet_at_cap <- function(x) x >= .testlet_variance_cap - 1e-5

# Earlier objects could report ready without verification or after comparing
# a capped rule to itself. Work on a copy, leaving the saved fit untouched.
.testlet_review_saved <- function(x) {
  if (!identical(x$rating_levels, x$prep$rating_levels) ||
      (!is.null(x$rating_levels) &&
       length(.mfrm_rating_scale(x$rating_levels)) != x$prep$K + 1L))
    stop("Saved testlet rating_levels disagree with the calibration. Refit the original ratings.", call. = FALSE)
  if (!isTRUE(x$readiness$ready)) return(x)
  check <- x$checks
  verified <- isTRUE(check$QuadratureVerified) && isTRUE(check$QuadratureStable)
  # The first audited 0.4.4 build recorded the distinct at-limit check
  # before it had a version field. Older verified interior rules are usable.
  audited <- identical(check$QuadratureAuditVersion, 1L) ||
    (is.null(check$QuadratureAuditVersion) && !is.null(check$QuadratureAtLimit))
  orders <- x$eval_quadrature %||% x$quadrature
  active <- c(x$person_variance, x$testlet_variance) > 0
  interior <- is.null(check$QuadratureAuditVersion) && length(active) &&
    length(orders) >= length(active) && isTRUE(all(orders[seq_along(active)][active] < 243))
  if (verified && (audited || interior)) {
    pr <- x$prep
    if (isTRUE(pr$within_person_rank_checked)) return(x)
    # Recheck the original retained assignments in pre-fix objects.
    reason <- "saved_design_requires_refit"
    d <- pr$retained_data
    if (length(pr$person_col) && all(c(pr$person_col, pr$facets) %in% names(d)) &&
        length(pr$w_vec) == nrow(d) && nrow(d) == x$n_obs &&
        all(pr$facets %in% names(pr$basis))) {
      if (!length(pr$facets)) return(x)
      X <- do.call(cbind, lapply(pr$facets, function(f) {
        B <- pr$basis[[f]]
        B[match(d[[f]], rownames(B)), , drop = FALSE]
      }))
      if (!anyNA(X)) {
        if (!.testlet_population_linked(X, d[[pr$person_col]], pr$w_vec)) return(x)
        reason <- "population_assumption_linked"
      }
    }
  } else {
    reason <- "saved_quadrature_requires_refit"
    x$checks$NumericalReady <- FALSE
    x$checks$QuadratureStable <- NA
    x$checks$QuadratureVerified <- isTRUE(check$QuadratureVerified)
  }
  x$readiness <- list(ready = FALSE, status = "review_required",
                      reason_codes = reason)
  x$eap_reliability <- NA_real_
  for (key in c("facets", "interactions", "steps", "slopes", "variance_components")) {
    if (!is.data.frame(x[[key]])) next
    for (nm in intersect(names(x[[key]]), c("ModelSE", "SandwichSE", "LogModelSE", "LogSandwichSE", "z", "pValue")))
      x[[key]][[nm]][] <- NA_real_
  }
  for (nm in intersect(names(x$person), c("Estimate", "SD", "Lower", "Upper",
                                         "FairM", "FairLower", "FairUpper")))
    x$person[[nm]][] <- NA_real_
  x
}

.testlet_variance_intervals <- function(fit, level, se_type) {
  ci <- confint.mfrm_testlet(fit, "variance", level = level, se_type = se_type)
  ci[ci$Component != "PopulationMean", , drop = FALSE]
}

.testlet_print_intervals <- function(ci, digits = 3L) {
  cat(sprintf("%g%% %s intervals for variances (logits^2)\n",
              100 * ci$ConfidenceLevel[1L], ci$SEType[1L]))
  cols <- c("Component", "Estimate", "SE", "Lower", "Upper", "Status")
  print(.testlet_round_df(ci[cols], digits), row.names = FALSE)
}

.testlet_design_advice <- function(readiness, model = NULL, step_facet = NULL) {
  rc <- readiness$reason_codes %||% character(0)
  if (!length(rc)) return(NULL)
  unobs_hint <- if (identical(model, "RSM") || is.null(step_facet)) {
    "One or more declared rubric categories are unobserved. Check `rating_min`/`rating_max`."
  } else {
    "One or more rubric categories are unobserved in a step group. Check `rating_min`/`rating_max` or use `model = 'RSM'`."
  }
  hints <- c(
    population_assumption_linked = "Some facet differences rely on population assumptions. Check shared persons and whether anchors link all relevant panels.",
    saved_design_requires_refit = "The saved fit lacks the assignments needed to verify facet differences. Refit with the original ratings.",
    saved_quadrature_requires_refit = "Saved quadrature checks are insufficient. Refit with `verify_quadrature = TRUE`.",
    repeated_rating_cells_require_review = "Duplicate (person, testlet, facet) cells were detected. Verify whether they are independent repeat occasions; if so, pass `repeated_ratings = 'independent'`.",
    unobserved_step_category = unobs_hint,
    scale_weakly_identified = "A log-slope or log-SD SE exceeds 3. Simplify `slope_facet` or check category coverage.",
    quadrature_not_verified = "Quadrature verification was skipped (`verify_quadrature = FALSE`). Refit with `verify_quadrature = TRUE` for inference.",
    quadrature_limit_unresolved = "Quadrature did not stabilize at the 243-node cap. Inspect extreme variances or sparseness.",
    quadrature_sensitivity_not_stable = "Quadrature differed across grid orders. Refit with larger `quad_points` or `inner_quad_points`.",
    person_variance_at_boundary = "Estimated person variance hit zero. Use `confint(fit, 'variance', interval = 'profile')` for a one-sided bound, or check score dispersion.",
    parameter_at_search_box_bound = "A parameter hit its optimizer search bound. Inspect category counts, separation, or fixed anchors.",
    nonunit_observation_weights_inference_unvalidated = "Non-unit observation weights were used; inference and prediction require unit weights on retained rows.",
    disconnected_design = "The rating graph has disjoint subsets. Add common linking records or anchors before comparing facets.",
    unmatched_anchor = "An anchor row did not match observed levels in retained ratings. Fix the anchor labels or set `on_unmatched_anchor = 'error'`."
  )
  matched <- unname(hints[intersect(rc, names(hints))])
  if (length(matched)) paste(matched, collapse = " ") else NULL
}

.testlet_print_review <- function(readiness, model = NULL, step_facet = NULL, checks = NULL) {
  if (!is.null(readiness$person_record_hold))
    cat("Person inference withheld (", readiness$person_record_hold, ").\n", sep = "")
  if (length(readiness$reason_codes))
    cat("Review:", paste(readiness$reason_codes, collapse = ", "), "\n")
  if ("optimizer_not_converged" %in% readiness$reason_codes &&
      isTRUE(checks$ConvergenceCode == 0L) && isTRUE(checks$MaxProjectedGradient >= 5e-4)) {
    cat(sprintf(paste0("The optimizer reported success, but the maximum projected gradient ",
                       "(%.6g) must be below 0.0005 for inference.\n"), checks$MaxProjectedGradient))
    cat("Intervals withheld. Check the design and numerical settings before refitting.\n")
  }
  advice <- .testlet_design_advice(readiness, model = model, step_facet = step_facet)
  if (length(advice)) cat(strwrap(advice), sep = "\n")
}

.testlet_round_df <- function(df, digits = 3L) {
  if (!is.data.frame(df) || !nrow(df)) return(df)
  num_c <- vapply(df, is.numeric, logical(1))
  df[num_c] <- lapply(df[num_c], round, digits = digits)
  df
}

#' @export
print.mfrm_testlet <- function(x, digits = 3L, ...) {
  x <- .testlet_review_saved(x)
  if (!is.null(x$error)) {
    cat(sprintf("Random-Testlet MFRM (`mfrm_testlet`) [failed: %s]\n", x$error))
    return(invisible(x))
  }
  t_lbl <- paste(x$testlet, collapse = " -> ")
  cat(sprintf("Random-Testlet MFRM (`mfrm_testlet` | Model: %s | Hierarchy: Person -> %s)\n",
              x$model, t_lbl))
  if (identical(x$model, "GPCM") && length(x$slope_facet) > 0L) {
    cat(sprintf("  Slopes: %s (%s) | Steps: %s\n",
                paste(x$slope_facet, collapse = ", "),
                x$slope_type %||% "full_predictor",
                x$step_facet %||% "Common"))
  }
  grades <- .mfrm_rating_values(x)
  cat(sprintf("  Data: %.0f ratings | %d persons | %d categories (%s..%s) | Quadrature: (%s)\n",
              x$n_obs, x$n_person, x$rating_max - x$rating_min + 1L,
              min(grades), max(grades),
              paste(stats::na.omit(x$quadrature), collapse = ", ")))
  cat(sprintf("  Fit : MML logLik = %.*f | AIC = %.*f | BIC = %.*f | EAP rel = %.*f | Converged = %s | Ready = %s\n",
              digits, x$loglik, digits, x$aic, digits, x$bic,
              digits, x$eap_reliability %||% NA_real_, x$converged, x$readiness$ready))
  .testlet_print_review(x$readiness, model = x$model, step_facet = x$step_facet, checks = x$checks)
  nb <- x$near_boundary
  if (is.data.frame(nb) && nrow(nb) > 0L) {
    cat("  Near-boundary concentration:",
        paste(sprintf("%s:%s (%d/%d %s)", nb$Facet, nb$Level, nb$ExtremeCount, nb$ObsCount, nb$Endpoint),
              collapse = ", "), "\n")
  }
  .testlet_print_minimum(.testlet_stages(x))
  tab <- x$variance_components
  tab$Status <- confint.mfrm_testlet(x, "variance")$Status
  print(.testlet_round_df(tab, digits = digits), row.names = FALSE)
  invisible(x)
}

#' @export
summary.mfrm_testlet <- function(object, level = 0.95, se_type = c("model", "sandwich"), ...,
                                 facet_contrasts = NULL, contrast_facet = "Rater",
                                 response_id = NULL, conf.level = NULL, tolerance = NULL) {
  object <- .testlet_review_saved(object)
  rlang::check_dots_empty()
  if (missing(contrast_facet)) .mfrm_contrast_target(object, facet_contrasts, "contrast_facet")
  level <- .mfrm_resolve_level(level, conf.level, "conf.level",
    level_supplied = !missing(level), alias_supplied = !missing(conf.level) && !is.null(conf.level))
  .mfrm_validate_interval_level(level)
  se_type <- match.arg(se_type)
  if (!is.null(object$error)) {
    return(structure(list(overview = data.frame(Converged = FALSE, InferenceReady = FALSE),
                          error = object$error, readiness = object$readiness),
                     class = "summary.mfrm_testlet"))
  }
  out <- structure(
    list(
      overview = data.frame(
        Model = object$model,
        Testlet = paste(object$testlet, collapse = " -> "),
        N = object$n_obs,
        Persons = object$n_person,
        FreeParams = object$n_free_par,
        LogLik = object$loglik,
        AIC = object$aic,
        BIC = object$bic,
        EAPReliability = object$eap_reliability,
        Converged = object$converged,
        InferenceReady = object$readiness$ready,
        QuadratureVerified = object$checks$QuadratureVerified,
        QuadratureStable = if (isTRUE(object$checks$QuadratureVerified)) object$checks$QuadratureStable else NA,
        stringsAsFactors = FALSE
      ),
      block_design = .testlet_stages(object),
      variance_components = object$variance_components,
      facets = confint.mfrm_testlet(object, parm = "facets", level = level, se_type = se_type),
      interactions = if (!is.null(object$interactions)) confint.mfrm_testlet(object, parm = "interactions", level = level, se_type = se_type) else NULL,
      steps = object$steps,
      step_facet = object$step_facet,
      slopes = if (!is.null(object$slopes)) confint.mfrm_testlet(object, parm = "slopes", level = level, se_type = se_type) else NULL,
      checks = object$checks,
      readiness = object$readiness,
      near_boundary = object$near_boundary,
      variance_intervals = .testlet_variance_intervals(object, level, se_type),
      methods_specification = .mfrm_testlet_methods_spec(object)
    ),
    class = "summary.mfrm_testlet"
  )
  if (!is.null(tolerance) && is.null(facet_contrasts)) stop("Supply facet_contrasts with tolerance.", call. = FALSE)
  if (!is.null(facet_contrasts))
    out$contrasts <- mfrm_contrasts(object, facet_contrasts, contrast_facet, level = level,
                                    se_type = se_type, response_id = response_id, tolerance = tolerance)
  out
}

#' @export
print.summary.mfrm_testlet <- function(x, digits = 3L, ...) {
  print(.testlet_round_df(x$overview, digits = digits), row.names = FALSE)
  .testlet_print_review(x$readiness, model = x$overview$Model[1L], step_facet = x$step_facet, checks = x$checks)
  nb <- x$near_boundary
  if (is.data.frame(nb) && nrow(nb) > 0L) {
    cat("Near-boundary concentration:",
        paste(sprintf("%s:%s (%d/%d %s)", nb$Facet, nb$Level, nb$ExtremeCount, nb$ObsCount, nb$Endpoint),
              collapse = ", "), "\n")
  }
  if (!is.null(x$error)) {
    cat(x$error, "\n")
    return(invisible(x))
  }
  if (!is.null(x$block_design)) {
    cat("\nWithin-person blocks by stage:\n")
    print(x$block_design, row.names = FALSE)
    .testlet_print_minimum(x$block_design)
  }
  cat("\nVariance components:\n")
  if (is.null(x$variance_intervals)) {
    print(.testlet_round_df(x$variance_components, digits = digits), row.names = FALSE)
  } else {
    cat(sprintf("Population mean: %.*f logits\n", digits, x$variance_components$Estimate[1L]))
    .testlet_print_intervals(x$variance_intervals, digits)
  }
  if (nrow(x$facets) > 0L) {
    cat("\nFixed facets:\n")
    print(.testlet_round_df(x$facets, digits = digits), row.names = FALSE)
  }
  if (!is.null(x$slopes) && nrow(x$slopes) > 0L) {
    cat("\nDiscrimination slopes:\n")
    print(.testlet_round_df(x$slopes, digits = digits), row.names = FALSE)
  }
  if (!is.null(x$interactions) && nrow(x$interactions) > 0L) {
    cat("\nFacet interactions:\n")
    print(.testlet_round_df(x$interactions, digits = digits), row.names = FALSE)
  }
  if (!is.null(x$contrasts)) print(x$contrasts, digits = digits)
  invisible(x)
}

.testlet_require_fit <- function(x) {
  if (!is.null(x$error))
    stop(errorCondition(paste0("No testlet estimates for this replicate. ", x$error,
      " Inspect summary() for the reason."), class = "mfrm_failed_replicate"))
}

#' @export
coef.mfrm_testlet <- function(object, type = c("all", "facets", "steps", "variance", "person", "slopes", "interactions"), ...) {
  object <- .testlet_review_saved(object)
  rlang::check_dots_empty()
  .testlet_require_fit(object)
  type <- match.arg(type)
  f_vec <- if (nrow(object$facets)) {
    stats::setNames(object$facets$Estimate, paste0(object$facets$Facet, ":", object$facets$Level))
  } else numeric(0)
  s_vec <- stats::setNames(object$steps$Estimate, paste0(object$steps$ScaleLevel, ":", object$steps$Step))
  v_vec <- stats::setNames(object$variance_components$Estimate, object$variance_components$Component)
  p_vec <- stats::setNames(object$person$Estimate, paste0("Person:", object$person$Person))
  sl_vec <- if (is.data.frame(object$slopes) && nrow(object$slopes)) {
    stats::setNames(object$slopes$Estimate, paste0("Slope:", object$slopes$Facet, ":", object$slopes$Level))
  } else numeric(0)
  in_vec <- if (is.data.frame(object$interactions) && nrow(object$interactions)) {
    stats::setNames(object$interactions$Estimate, paste0("Interaction:", object$interactions$Interaction, ":", object$interactions$Cell))
  } else numeric(0)
  result <- switch(
    type,
    facets = f_vec,
    steps = s_vec,
    variance = v_vec,
    person = p_vec,
    slopes = sl_vec,
    interactions = in_vec,
    all = c(f_vec, s_vec, sl_vec, in_vec, v_vec)
  )
  .mfrm_check_parameter_names(names(result))
  result
}

#' @export
vcov.mfrm_testlet <- function(object, facet = NULL, se_type = c("model", "sandwich"), ...) {
  object <- .testlet_review_saved(object)
  rlang::check_dots_empty()
  se_type <- match.arg(se_type)
  if (!isTRUE(object$readiness$ready)) {
    stop("Covariance matrix is unavailable. ",
         .testlet_design_advice(object$readiness, model = object$model, step_facet = object$step_facet) %||%
           "Inspect the readiness checks in summary(object).", call. = FALSE)
  }
  if (is.null(facet)) {
    return(if (se_type == "sandwich") object$vcov_free_sandwich else object$vcov_free_model)
  }
  if (!is.character(facet) || length(facet) != 1L || !facet %in% names(object$covariance_model)) {
    stop("`facet` must name one of the fitted fixed facets.", call. = FALSE)
  }
  if (se_type == "sandwich")
    .mfrm_check_facet_sandwich(object)$covariance_sandwich[[facet]] else object$covariance_model[[facet]]
}

#' @export
confint.mfrm_testlet <- function(object, parm = c("facets", "variance", "steps", "slopes", "interactions"),
                                 level = 0.95, se_type = c("model", "sandwich"), ...,
                                 interval = c("wald", "profile")) {
  object <- .testlet_review_saved(object)
  if (...length() && "component" %in% ...names()) {
    stop("`confint()` uses `parm` (not `component`) to select parameter blocks. Use `parm = ...` (or `tidy(object, component = ...)`).", call. = FALSE)
  }
  rlang::check_dots_empty()
  if (!is.null(object$error)) stop(object$error, call. = FALSE)
  parm <- match.arg(parm)
  interval <- match.arg(interval)
  .mfrm_validate_interval_level(level)
  se_type <- match.arg(se_type)
  if (identical(interval, "profile")) {
    if (!identical(parm, "variance")) {
      stop("`interval = 'profile'` is currently supported for `parm = 'variance'`.", call. = FALSE)
    }
    if (!missing(se_type) && identical(se_type, "sandwich")) {
      stop("Profile likelihood intervals do not use `se_type = 'sandwich'`.", call. = FALSE)
    }
    return(.testlet_profile_variance_ci(object, level = level))
  }
  z <- stats::qnorm((1 + level) / 2)
  if (parm == "facets") {
    if (se_type == "sandwich") object <- .mfrm_check_facet_sandwich(object)
    tb <- object$facets
    se <- if (se_type == "sandwich") tb$SandwichSE else tb$ModelSE
    out <- data.frame(
      Facet = tb$Facet, Level = tb$Level, Estimate = tb$Estimate, SE = se,
      Lower = tb$Estimate - z * se, Upper = tb$Estimate + z * se,
      ConfidenceLevel = rep(level, nrow(tb)), SEType = rep(se_type, nrow(tb)), stringsAsFactors = FALSE
    )
    idx <- object[["single_person_facets"]]
    if (se_type == "sandwich" && length(idx))
      attr(out, "reason_code") <- stats::setNames(rep("single_person_facet", length(idx)),
                                                  paste(tb$Facet[idx], tb$Level[idx], sep = ":"))
    return(out)
  }
  if (parm == "slopes") {
    tb <- object$slopes
    if (is.null(tb) || !nrow(tb)) {
      stop("Slope intervals apply only to GPCM testlet fits.", call. = FALSE)
    }
    se <- if (se_type == "sandwich") tb$SandwichSE else tb$ModelSE
    log_se <- if (se_type == "sandwich") tb$LogSandwichSE else tb$LogModelSE
    return(data.frame(
      Facet = tb$Facet, Level = tb$Level, LogEstimate = tb$LogEstimate,
      Estimate = tb$Estimate, SE = se,
      Lower = exp(tb$LogEstimate - z * log_se),
      Upper = exp(tb$LogEstimate + z * log_se),
      ConfidenceLevel = level, SEType = se_type, stringsAsFactors = FALSE
    ))
  }
  if (parm == "interactions") {
    tb <- object$interactions
    if (is.null(tb) || !nrow(tb)) {
      stop("Interaction intervals require a testlet fit with `facet_interactions`.", call. = FALSE)
    }
    se <- if (se_type == "sandwich") tb$SandwichSE else tb$ModelSE
    return(data.frame(
      Interaction = tb$Interaction, FacetA = tb$FacetA, LevelA = tb$LevelA,
      FacetB = tb$FacetB, LevelB = tb$LevelB, Estimate = tb$Estimate, SE = se,
      Lower = tb$Estimate - z * se, Upper = tb$Estimate + z * se,
      ConfidenceLevel = level, SEType = se_type, stringsAsFactors = FALSE
    ))
  }
  if (parm == "variance") {
    tb <- object$variance_components
    se <- if (se_type == "sandwich") tb$SandwichSE else tb$ModelSE
    fields <- c("fixed_population_mean", "fixed_person_variance",
                "fixed_testlet1_variance", "fixed_testlet2_variance")
    fixed <- vapply(fields[seq_len(nrow(tb))], function(k) isTRUE(object$fixed_spec[[k]]),
                    logical(1), USE.NAMES = FALSE)
    variance <- tb$Component != "PopulationMean"
    upper <- variance & !fixed & is.finite(tb$Estimate) & .testlet_at_cap(tb$Estimate)
    lo <- tb$Estimate - z * se
    lo[variance] <- pmax(0, lo[variance])
    hi <- tb$Estimate + z * se
    status <- ifelse(is.finite(lo) & is.finite(hi), "Estimated", "Interval unavailable")
    if (!isTRUE(object$readiness$ready)) status[] <- "Inference withheld"
    status[tb$AtBoundary] <- "Variance boundary"
    status[upper] <- "Search upper bound"
    status[fixed] <- "Fixed by constraint"
    available <- status == "Estimated"
    se[!available] <- lo[!available] <- hi[!available] <- NA_real_
    return(data.frame(
      Component = tb$Component, Estimate = tb$Estimate, SE = se,
      Lower = lo, Upper = hi,
      AtBoundary = tb$AtBoundary, ConfidenceLevel = level, SEType = se_type,
      Fixed = fixed, AtUpperBound = upper, Interval = available, Status = status,
      stringsAsFactors = FALSE
    ))
  }
  tb <- object$steps
  se <- if (se_type == "sandwich") tb$SandwichSE else tb$ModelSE
  data.frame(
    ScaleLevel = tb$ScaleLevel, Step = tb$Step, Estimate = tb$Estimate, SE = se,
    Lower = tb$Estimate - z * se, Upper = tb$Estimate + z * se,
    ConfidenceLevel = level, SEType = se_type, stringsAsFactors = FALSE
  )
}

#' @export
logLik.mfrm_testlet <- function(object, ...) {
  .testlet_require_fit(object)
  val <- object$loglik
  attr(val, "df") <- object$n_free_par
  attr(val, "nobs") <- object$n_person
  class(val) <- "logLik"
  val
}

#' @export
AIC.mfrm_testlet <- function(object, ..., k = 2) {
  if (!is.numeric(k) || length(k) != 1L || !is.finite(k))
    stop("k must be a finite numeric penalty.", call. = FALSE)
  .mfrm_information_criteria(c(list(object), list(...)), match.call(expand.dots = FALSE), "AIC", k)
}

#' @export
BIC.mfrm_testlet <- function(object, ...) {
  .mfrm_information_criteria(c(list(object), list(...)), match.call(expand.dots = FALSE), "BIC")
}

#' @export
nobs.mfrm_testlet <- function(object, ...) {
  .testlet_require_fit(object)
  object$n_obs
}

#' @export
as.data.frame.mfrm_testlet <- function(x, row.names = NULL, optional = FALSE,
                                       component = c("facets", "variance", "person", "steps", "slopes", "interactions"), ...) {
  if (...length()) .mfrm_unused_arguments("as.data.frame()", ...names(), "Use `component` to select a table.")
  .testlet_require_fit(x)
  x <- .testlet_review_saved(x)
  component <- match.arg(component)
  out <- switch(
    component,
    facets = x$facets,
    variance = x$variance_components,
    person = x$person,
    steps = x$steps,
    slopes = if (!is.null(x$slopes)) x$slopes else stop("This testlet fit has no slope table (`model = 'GPCM'` required).", call. = FALSE),
    interactions = if (!is.null(x$interactions)) x$interactions else stop("This testlet fit has no interaction table (`facet_interactions` required).", call. = FALSE)
  )
  if (!is.null(row.names)) rownames(out) <- row.names
  out
}

# Sort the retained records as a multiset, keeping repeated ratings and weights.
.testlet_comparison_rows <- function(fit, ids) {
  hierarchical <- inherits(fit, "mfrm_testlet")
  enc <- if (hierarchical) fit$prep else fit$encoding
  d <- enc$retained_data
  if (!all(c(enc$person_col, enc$score_col, ids) %in% names(d)))
    stop("Cannot verify the retained rating rows and block IDs for this comparison.", call. = FALSE)
  w <- if (hierarchical) enc$w_vec else enc$weight
  keep <- which(w > 0)
  grades <- as.double(.mfrm_rating_values(enc))
  observed <- as.double(d[[enc$score_col]])
  if (!is.null(enc$rating_levels)) observed <- grades[observed + 1L]
  cols <- c(list(as.character(d[[enc$person_col]])), lapply(d[ids], as.character),
            list(observed, as.double(w)))
  if (hierarchical) {
    lower <- rep(min(grades), nrow(d))
    upper <- rep(max(grades), nrow(d))
  } else {
    lower <- grades[1L + enc$step_cat_min[enc$step_group0 + 1L]]
    upper <- grades[1L + enc$step_cat_max[enc$step_group0 + 1L]]
  }
  cols <- lapply(c(cols, list(as.double(lower), as.double(upper))), function(x) unname(x[keep]))
  i <- do.call(order, unname(cols))
  # Matching observed rows alone cannot detect different unused interior grades.
  list(grades = grades, rows = lapply(cols, `[`, i))
}

#' @export
anova.mfrm_testlet <- function(object, ..., nested = TRUE) {
  fits <- c(list(object), list(...))
  exprs <- c(list(substitute(object)), as.list(substitute(list(...)))[-1L])
  .testlet_compare_models(fits, vapply(exprs, deparse1, character(1)), nested)
}

.testlet_compare_models <- function(fits, labels, nested) {
  if (length(fits) < 2L) {
    stop("Supply at least two `mfrm_testlet` (or MML `mfrm_fit`) calibrations to `anova()`.", call. = FALSE)
  }
  ok_cls <- vapply(fits, function(f) {
    inherits(f, "mfrm_testlet") || (inherits(f, "mfrm_fit") && identical(f$method, "MML"))
  }, logical(1))
  if (!all(ok_cls)) {
    stop("`anova.mfrm_testlet()` compares `mfrm_testlet` calibrations (and marginal `mfrm_fit` MML calibrations on the same ratings).",
         call. = FALSE)
  }
  if (!is.logical(nested) || length(nested) != 1L || is.na(nested))
    stop("`nested` must be TRUE or FALSE.", call. = FALSE)
  if (any(vapply(fits, function(f) inherits(f, "mfrm_fit") &&
                 any(is.finite(f$encoding$person_anchor)), logical(1))))
    stop("Testlet comparisons cannot reproduce individual person anchors. Use the same person constraints in both models.", call. = FALSE)
  for (f in fits) if (inherits(f, "mfrm_testlet")) .testlet_require_fit(f)
  ids <- unique(unlist(lapply(fits, function(f)
    if (inherits(f, "mfrm_testlet")) c(f$prep$facets, f$testlet) else f$encoding$base_facets)))
  ref <- .testlet_comparison_rows(fits[[1L]], ids)
  for (f in fits[-1L]) {
    if (!identical(.testlet_comparison_rows(f, ids), ref))
      stop("Models in `anova()` were not fitted to the same retained rating observations, weights, IDs or category range.",
           call. = FALSE)
  }
  ll_v <- vapply(fits, function(f) as.double(stats::logLik(f)), numeric(1))
  df_v <- vapply(fits, function(f) as.integer(attr(stats::logLik(f), "df", exact = TRUE)), integer(1))
  pen_v <- vapply(fits, function(f) inherits(f, "mfrm_fit") && .mfrm_is_penalized(f), logical(1))
  if (any(pen_v)) {
    warning("Penalized MML fit(s) do not have ordinary unpenalized AIC/BIC or chi-square LRTs; AIC, BIC, LRStat, and PValue are withheld as NA.",
            call. = FALSE)
  }
  aic_v <- vapply(seq_along(fits), function(i) if (pen_v[i]) NA_real_ else stats::AIC(fits[[i]]), numeric(1))
  bic_v <- vapply(seq_along(fits), function(i) if (pen_v[i]) NA_real_ else stats::BIC(fits[[i]]), numeric(1))
  rdy_v <- vapply(fits, function(f) {
    if (inherits(f, "mfrm_testlet")) isTRUE(.testlet_review_saved(f)$readiness$ready) else isTRUE(.mfrm_readiness(f)$ready)
  }, logical(1))
  desc_v <- vapply(fits, function(f) {
    if (inherits(f, "mfrm_testlet")) {
      int_sfx <- if (length(f$prep$interaction_meta) > 0L) "; interactions" else ""
      paste0(f$model, " [Person -> ", paste(f$testlet, collapse = " -> "), int_sfx, "]")
    } else {
      has_int <- length(f$encoding$interaction_meta) > 0L
      has_exp <- length(f$encoding$explanatory_meta) > 0L ||
        (is.matrix(f$encoding$pop_X_mat) && ncol(f$encoding$pop_X_mat) > 1L)
      base_lbl <- if (has_int && has_exp) "interaction + explanatory"
                  else if (has_int) "interaction"
                  else if (has_exp) "explanatory"
                  else "additive"
      pen_lbl <- if (.mfrm_is_penalized(f)) "penalized " else ""
      paste0(f$model, " [", pen_lbl, base_lbl, " MML]")
    }
  }, character(1))

  d_df <- c(NA_integer_, diff(df_v))
  lr_v <- c(NA_real_, 2 * diff(ll_v))
  pv_v <- rep(NA_real_, length(fits))
  note_v <- rep("", length(fits))
  for (k in seq_along(fits)[-1L]) {
    a <- fits[[k - 1L]]
    b <- fits[[k]]
    if (pen_v[k - 1L] || pen_v[k]) {
      lr_v[k] <- NA_real_
      pv_v[k] <- NA_real_
      note_v[k] <- "penalized_likelihood_ineligible"
      next
    }
    int_a <- a$prep$interaction_meta
    nested_int <- .mfrm_interactions_contained(int_a, b$prep$interaction_meta) &&
      (!length(int_a) || identical(a$prep$interaction_policy, b$prep$interaction_policy))
    nested_model <- inherits(a, "mfrm_testlet") && inherits(b, "mfrm_testlet") && (
      (a$model == "RSM" && b$model %in% c("RSM", "PCM", "GPCM")) ||
      (a$model == "PCM" && b$model %in% c("PCM", "GPCM") && identical(a$step_facet, b$step_facet)) ||
      (a$model == "GPCM" && b$model == "GPCM" &&
         identical(a$slope_type, b$slope_type) &&
         (is.null(a$step_facet) || identical(a$step_facet, b$step_facet)) &&
         all((a$slope_facet %||% character(0)) %in% (b$slope_facet %||% character(0))))
    )
    same_signs <- function(x) {
      f <- x$prep$facets %||% character(0)
      if (!length(f)) return(integer(0))
      if (is.null(x$prep$facet_signs)) rep.int(-1L, length(f)) else unname(as.integer(x$prep$facet_signs[f]))
    }
    same_structure <- inherits(a, "mfrm_testlet") && inherits(b, "mfrm_testlet") &&
      identical(a$testlet, b$testlet) && identical(a$prep$facets, b$prep$facets) &&
      identical(same_signs(a), same_signs(b)) &&
      identical(a$prep$anchor_map, b$prep$anchor_map) &&
      isTRUE(all.equal(a$prep$group_anchors, b$prep$group_anchors, check.attributes = FALSE, tolerance = 1e-12)) &&
      nested_int && nested_model
    if (!isTRUE(nested)) {
      note_v[k] <- "not_requested"
    } else if (!rdy_v[k - 1L] || !rdy_v[k]) {
      note_v[k] <- "inference_not_ready"
    } else if (!same_structure || is.null(a$fixed_spec) || is.null(b$fixed_spec)) {
      note_v[k] <- "nesting_not_verified"
    } else {
      va <- a$variance_components
      vb <- b$variance_components
      fixed_a <- unname(unlist(a$fixed_spec))[seq_len(nrow(va))]
      fixed_b <- unname(unlist(b$fixed_spec))[seq_len(nrow(vb))]
      if (any(fixed_b & !fixed_a) || !identical(va$Estimate[fixed_b], vb$Estimate[fixed_b])) {
        note_v[k] <- "nonnested_constraints"
      } else if (any(fixed_a & !fixed_b & va$Component != "PopulationMean" & va$Estimate == 0)) {
        note_v[k] <- "variance_boundary_self_liang_1987"
      } else if (any(va$AtBoundary & !fixed_a) || any(vb$AtBoundary & !fixed_b)) {
        note_v[k] <- "estimated_variance_at_boundary"
      } else if (d_df[k] > 0L && is.finite(lr_v[k]) && lr_v[k] >= -1e-6) {
        pv_v[k] <- stats::pchisq(max(0, lr_v[k]), df = d_df[k], lower.tail = FALSE)
        note_v[k] <- "interior_chi_square"
      } else {
        note_v[k] <- "nonnested_or_nonincreasing_df"
      }
    }
  }
  data.frame(
    Call = labels,
    Specification = desc_v,
    InferenceReady = rdy_v,
    FreeParams = df_v,
    LogLik = ll_v,
    AIC = aic_v,
    BIC = bic_v,
    Df = d_df,
    LRStat = lr_v,
    PValue = pv_v,
    LRTBasis = note_v,
    stringsAsFactors = FALSE
  )
}

# Calibration verifies only the observed panels. A new, longer panel can
# concentrate an examinee's posterior between the frozen Hermite nodes.
.testlet_prediction_integral <- function(evaluate, orders, active) {
  gh <- .testlet_rules()
  rule <- function(n) {
    if (n == 0L) return(list(nodes = 0, weights = 1))
    gh(n)
  }
  # Independently check the outer rule by midpoint integration in standard
  # normal coordinates. Halve spacing and expand both tails on refinement.
  ability_rule <- function(stage) {
    h <- 2^(-3L - stage)
    limit <- 12 + 2 * stage
    z <- seq(-limit + h/2, limit - h/2, by = h)
    list(nodes = z, weights = h * stats::dnorm(z))
  }
  orders[!active] <- 0L
  grid <- lapply(orders, rule)
  base <- evaluate(grid)
  axes <- which(active)
  stage <- 0L
  agrees <- function(x, y) {
    delta <- c(abs(x$person_loglik - y$person_loglik),
               abs(x$person_eap - y$person_eap), abs(x$person_psd - y$person_psd))
    all(is.finite(delta) & delta < 1e-6)
  }
  repeat {
    # Increase only axes with evidence of error. Also check them jointly
    # to detect interactions, without relying on cancellation across axes.
    finer <- orders
    candidate <- grid
    if (active[1L]) candidate[[1L]] <- ability_rule(stage)
    for (i in setdiff(axes, 1L)) {
      n <- orders[i]
      finer[i] <- if (n == 243L) 242L else min(243L, 2L * n + 1L)
      candidate[[i]] <- rule(finer[i])
    }
    refine <- rep(FALSE, length(grid))
    for (i in axes) {
      probe <- grid
      probe[[i]] <- candidate[[i]]
      refine[i] <- !agrees(base, evaluate(probe))
    }
    if (!any(refine)) {
      if (length(axes) <= 1L || agrees(base, evaluate(candidate))) return(base)
      refine[axes] <- TRUE
    }
    # At the block cap 242 is only a cross-check. Never step backwards.
    refine[-1L] <- refine[-1L] & orders[-1L] != 243L
    if (!any(refine) || (refine[1L] && stage == 4L))
      stop("Prediction quadrature did not stabilize for these ratings; predictions are withheld.",
           call. = FALSE)
    if (refine[1L]) stage <- stage + 1L
    grid[refine] <- candidate[refine]
    orders[refine] <- finer[refine]
    base <- evaluate(grid)
  }
}

.testlet_validate_frozen_inputs <- function(object, df_sub, w_sub = NULL) {
  pr <- object$prep
  yv <- as.integer(round(as.numeric(df_sub[[pr$score_col]])))
  if (anyNA(yv) || any(yv < pr$rating_min | yv > pr$rating_max)) {
    stop("Scores fall outside the calibrated category bounds.", call. = FALSE)
  }
  if (is.null(w_sub)) {
    w_sub <- if (!is.null(pr$weight_col) && pr$weight_col %in% names(df_sub)) {
      as.double(df_sub[[pr$weight_col]])
    } else {
      rep(1.0, nrow(df_sub))
    }
  }
  if (any(!is.finite(w_sub) | w_sub <= 0)) {
    stop("Observation weights in prediction data must be finite and positive.", call. = FALSE)
  }
  c(list(yv = yv, w_sub = w_sub), .testlet_cell_parameters(object, df_sub, "`newdata`"))
}

# Scoring and evaluating the reference curve must resolve the same coordinates.
.testlet_cell_parameters <- function(object, df_sub, context) {
  pr <- object$prep
  row_off <- numeric(nrow(df_sub))
  for (f in pr$facets) {
    sub_f <- object$facets[object$facets$Facet == f, , drop = FALSE]
    mf <- match(df_sub[[f]], sub_f$Level)
    if (anyNA(mf)) stop(context, " contains uncalibrated level(s) in facet '", f, "'.", call. = FALSE)
    sf_dir <- if (!is.null(pr$facet_signs)) -as.double(pr$facet_signs[[f]]) else 1.0
    row_off <- row_off + sf_dir * sub_f$Estimate[mf]
  }
  if (length(pr$interaction_meta) > 0L) {
    for (im in pr$interaction_meta) {
      dir_int <- if (!is.null(pr$facet_signs)) -as.double(pr$facet_signs[[im$facet_a]]) else 1.0
      row_off <- row_off + dir_int * .testlet_interaction_estimate(object, im, df_sub, context)
    }
  }
  row_sg0 <- if (!is.null(pr$step_facet)) {
    ms <- match(df_sub[[pr$step_facet]], pr$step_owners)
    if (anyNA(ms)) stop(context, " contains unknown step_facet level(s).", call. = FALSE)
    ms - 1L
  } else rep.int(0L, nrow(df_sub))

  is_gpcm <- identical(pr$model, "GPCM") && length(pr$slope_facet) > 0L
  row_log_a <- numeric(nrow(df_sub))
  if (is_gpcm) {
    for (sf in pr$slope_facet) {
      sl_sub <- object$slopes[object$slopes$Facet == sf, , drop = FALSE]
      msl <- match(df_sub[[sf]], sl_sub$Level)
      if (anyNA(msl)) stop(context, " contains uncalibrated slope level(s) in facet '", sf, "'.", call. = FALSE)
      row_log_a <- row_log_a + sl_sub$LogEstimate[msl]
    }
  }
  list(row_off = row_off, row_sg0 = row_sg0,
       is_gpcm = is_gpcm, row_log_a = row_log_a)
}

.testlet_eval_frozen_df <- function(object, df_sub, w_sub = NULL, persons_order = NULL) {
  pr <- object$prep
  vi <- .testlet_validate_frozen_inputs(object, df_sub, w_sub = w_sub)
  yv <- vi$yv
  w_sub <- vi$w_sub
  row_off <- vi$row_off
  row_sg0 <- vi$row_sg0
  is_gpcm <- vi$is_gpcm
  row_log_a <- vi$row_log_a

  u_p <- if (is.null(persons_order)) unique(df_sub[[pr$person_col]]) else persons_order
  key_d <- if (is_gpcm) paste(row_off, row_sg0, row_log_a, sep = ":") else paste(row_off, row_sg0, sep = ":")
  u_d <- unique(key_d)
  d0 <- match(key_d, u_d) - 1L
  f_idx <- match(u_d, key_d)
  X_zero <- matrix(0.0, nrow = length(u_d), ncol = 0L)
  off_u <- row_off[f_idx]
  sg_u <- as.integer(row_sg0[f_idx])
  slope_X_u <- if (is_gpcm) matrix(as.double(row_log_a[f_idx]), ncol = 1L) else matrix(0.0, nrow = length(u_d), ncol = 0L)
  slope_par_u <- if (is_gpcm) 1.0 else numeric(0)
  ability_only <- identical(pr$slope_type, "ability_only")

  p_idx <- match(df_sub[[pr$person_col]], u_p)
  by_p <- lapply(seq_along(u_p), function(pi) which(p_idx == pi))
  p_t1_c <- integer(length(u_p))
  t1_t2_c <- list()
  sub_rows <- list()
  for (pi in seq_along(u_p)) {
    pr_i <- by_p[[pi]]
    t1_v <- df_sub[[pr$testlet_cols[1L]]][pr_i]
    ut1 <- unique(t1_v)
    p_t1_c[pi] <- length(ut1)
    for (tv1 in ut1) {
      tr_i <- pr_i[t1_v == tv1]
      if (pr$has_t2) {
        t2_v <- df_sub[[pr$testlet_cols[2L]]][tr_i]
        ut2 <- unique(t2_v)
        t1_t2_c[[length(t1_t2_c) + 1L]] <- length(ut2)
        for (tv2 in ut2) sub_rows[[length(sub_rows) + 1L]] <- tr_i[t2_v == tv2]
      } else {
        t1_t2_c[[length(t1_t2_c) + 1L]] <- 1L
        sub_rows[[length(sub_rows) + 1L]] <- tr_i
      }
    }
  }
  ent_d <- unlist(lapply(sub_rows, function(r) d0[r]), use.names = FALSE)
  ent_y <- unlist(lapply(sub_rows, function(r) yv[r] - pr$rating_min), use.names = FALSE)
  ent_w <- unlist(lapply(sub_rows, function(r) w_sub[r]), use.names = FALSE)
  t2_ptr <- c(0L, cumsum(lengths(sub_rows)))

  eq <- if (!is.null(object$eval_quadrature)) object$eval_quadrature else object$quadrature
  v1 <- object$testlet_variance[[1L]]
  v2 <- if (pr$has_t2) object$testlet_variance[[2L]] else 0.0
  evaluate <- function(q) mfrm_cpp_hier_testlet_eval(
    X_zero, off_u, sg_u, object$step_mat, numeric(0),
    slope_X_u, slope_par_u, ability_only,
    object$population_mean, object$person_variance, v1, v2, pr$has_t2,
    q[[1L]]$nodes, q[[1L]]$weights, q[[2L]]$nodes, q[[2L]]$weights,
    q[[3L]]$nodes, q[[3L]]$weights,
    c(0L, cumsum(p_t1_c)), c(0L, cumsum(unlist(t1_t2_c))), t2_ptr,
    as.integer(ent_d), as.integer(ent_y), as.double(ent_w), FALSE
  )
  ev <- .testlet_prediction_integral(evaluate, unname(eq[c("ability", "testlet1", "testlet2")]),
                                     c(object$person_variance, v1, v2) > 0)
  list(
    persons = u_p,
    obs_count = vapply(by_p, function(r) sum(w_sub[r]), numeric(1)),
    person_eap = as.double(ev$person_eap),
    person_psd = as.double(ev$person_psd),
    person_loglik = as.double(ev$person_loglik)
  )
}

# Both scoring paths start with the entire identifiable roster. Integrating
# only retained people avoids assigning a prior-only score to a pending ID.
.testlet_person_scores <- function(object, retained, persons, weights = NULL, warn = TRUE, for_fair = FALSE) {
  n <- length(persons)
  out <- data.frame(Person = persons, Estimate = rep(NA_real_, n), SE = rep(NA_real_, n),
                    Status = rep("no_usable_ratings", n), ObsCount = numeric(n),
                    LogLik = rep(NA_real_, n))
  if (!nrow(retained)) return(out)
  ids <- retained[[object$prep$person_col]]
  at <- which(persons %in% ids)
  if (!isTRUE(object$readiness$ready)) {
    .testlet_validate_frozen_inputs(object, retained, w_sub = weights)
    out$Status[at] <- paste(c("calibration_not_ready", object$readiness$reason_codes), collapse = "/")
    return(out)
  }
  ev <- .testlet_eval_frozen_df(object, retained, w_sub = weights, persons_order = persons[at])
  out$ObsCount[at] <- ev$obs_count
  out$Estimate[at] <- ev$person_eap
  out$SE[at] <- ev$person_psd
  out$LogLik[at] <- ev$person_loglik
  ok <- is.finite(ev$person_eap) & is.finite(ev$person_psd)
  out$Status[at] <- ifelse(ok, "converged", "nonfinite_posterior")
  out[at[!ok], c("Estimate", "SE")] <- NA_real_
  pr <- object$prep
  out <- .mfrm_review_scoring_repeats(out, retained, unique(c(pr$person_col, pr$testlet_cols, pr$facets)),
                                      pr$repeated_ratings, warn)
  # The conditional spread is needed internally to integrate a point prediction.
  if (for_fair) return(out)
  .mfrm_point_only(out, TRUE, object$readiness$person_record_hold)
}

#' @export
predict.mfrm_testlet <- function(object,
                                 newdata = NULL,
                                 type = c("fair_score", "person", "log_predictive", "decision"),
                                 reference_plan = NULL,
                                 level = 0.95,
                                 ...,
                                 ci_level = NULL,
                                 cut_scores = NULL) {
  if (...length()) .mfrm_unused_arguments("predict()", ...names(),
    "Use `newdata` for new observations, `reference_plan` for fair scores, and `cut_scores` for decisions.")
  .testlet_require_fit(object)
  type <- match.arg(type)
  level <- .mfrm_resolve_level(level, ci_level, "ci_level",
    level_supplied = !missing(level), alias_supplied = !missing(ci_level) && !is.null(ci_level))
  .mfrm_validate_interval_level(level)
  object <- .testlet_review_saved(object)
  if (!isTRUE(object$readiness$ready)) {
    if ("saved_quadrature_requires_refit" %in% object$readiness$reason_codes)
      stop("Saved quadrature checks are insufficient; refit before prediction.", call. = FALSE)
    advice <- .testlet_design_advice(object$readiness, model = object$model, step_facet = object$step_facet)
    stop("Calibration did not pass readiness checks; predictions are withheld.",
         if (length(advice)) paste0(" ", advice), call. = FALSE)
  }
  if (!is.null(reference_plan) && type != "fair_score" &&
      !(type == "person" && is.null(newdata) && "FairM" %in% names(object$person))) {
    stop("This prediction does not return fair scores. Use `type = 'fair_score'` with `reference_plan`.",
         call. = FALSE)
  }
  if (!is.null(cut_scores) && !identical(type, "decision")) {
    stop("Supply `cut_scores` only when `type = 'decision'`.", call. = FALSE)
  }
  if (identical(type, "decision")) {
    lower <- .mfrm_lower_pass(object)
    if (!is.finite(object$person_variance) || as.double(object$person_variance) <= 0) {
      stop("Individual EAP pass/fail decisions require a positive person variance; ",
           "with `person_variance = 0`, all EAP estimates collapse to the prior mean with SD = 0.",
           call. = FALSE)
    }
    if (is.null(cut_scores)) {
      stop("Supply a non-empty finite numeric vector of logit `cut_scores` when `type = 'decision'`.", call. = FALSE)
    }
    cut_scores <- .mfrm_cut_input(cut_scores, "logit", notify = TRUE)
    if (!is.null(names(cut_scores))) names(cut_scores) <- trimws(names(cut_scores))
    cut_scores <- mfrm_validate_cut_scores(cut_scores, notify = FALSE)
    cut_nms <- names(cut_scores) %||% paste0("Cut_", seq_along(cut_scores))
    # Use the same two-sided screen for the person rows and each cut summary.
    rule <- list(DecisionRule = if (lower) "EAP <= logit cut" else "EAP >= logit cut",
                 ProbabilityBasis = "Normal posterior approximation, fixed calibration",
                 CertaintyLevel = unname(level),
                 ClearPassMin = unname((1 + level) / 2),
                 ClearFailMax = unname((1 - level) / 2))
    if (rule$ClearPassMin <= 0.5 || rule$ClearFailMax >= 0.5 || rule$ClearPassMin >= 1)
      stop("Choose a less extreme `level` for distinct, finite-precision certainty thresholds.", call. = FALSE)
    p_tab <- if (is.null(newdata)) {
      object$person
    } else {
      stats::predict(object, newdata = newdata, type = "person", level = level)
    }
    est_p <- as.double(p_tab$Estimate)
    sd_p <- as.double(p_tab$SD)
    hold <- object$readiness$person_record_hold
    if (!is.null(hold)) sd_p[] <- NA_real_
    ok_p <- is.finite(est_p) & is.finite(sd_p) & sd_p > 0
    n_screen <- sum(ok_p)
    out <- data.frame(
      Person = as.character(p_tab$Person),
      ObsCount = p_tab$ObsCount,
      Estimate = est_p,
      SD = sd_p,
      Category = .mfrm_point_category(est_p, cut_scores, lower = lower),
      stringsAsFactors = FALSE
    )
    if (!is.null(newdata)) out$Status <- p_tab$Status
    if (!is.null(hold)) {
      out$InferenceReason <- hold
      out$Category[] <- NA_integer_
    }
    sum_rows <- vector("list", length(cut_scores))
    screens <- list()
    for (ci_i in seq_along(cut_scores)) {
      c_val <- cut_scores[ci_i]
      pass_prob <- ifelse(ok_p, stats::pnorm((est_p - c_val) / sd_p, lower.tail = !lower), NA_real_)
      col_nm <- if (length(cut_scores) == 1L) "PassProb" else
        paste0(if (lower) "ProbBelow_" else "ProbAbove_", cut_nms[ci_i])
      out[[col_nm]] <- pass_prob
      pass_v <- .mfrm_cut_pass(est_p, c_val, lower = lower)
      elig <- !is.na(pass_v) & is.null(hold)
      clr_p <- ok_p & pass_prob >= rule$ClearPassMin
      clr_f <- ok_p & pass_prob <= rule$ClearFailMax
      brd <- ok_p & !clr_p & !clr_f
      suffix <- if (length(cut_scores) == 1L) "" else paste0("_", cut_nms[ci_i])
      screens[[paste0("Decision", suffix)]] <- ifelse(elig, ifelse(pass_v, "Pass", "Fail"), NA_character_)
      screens[[paste0("Certainty", suffix)]] <- ifelse(ok_p, ifelse(clr_p, "ClearPass", ifelse(clr_f, "ClearFail", "Borderline")), NA_character_)
      screens[[paste0("CutLogit", suffix)]] <- unname(c_val)
      n_elig <- sum(elig)
      sum_rows[[ci_i]] <- data.frame(
        Label = cut_nms[ci_i],
        CutScore = unname(c_val), CutUnit = "logit",
        DecisionEligible = as.integer(n_elig),
        PendingCount = as.integer(nrow(out) - n_elig),
        PassCount = if (n_elig > 0L) as.integer(sum(pass_v[elig])) else NA_integer_,
        PassRatePct = if (n_elig > 0L) 100 * mean(pass_v[elig]) else NA_real_,
        ClearPass = if (n_screen) sum(clr_p) else NA_integer_,
        Borderline = if (n_screen) sum(brd) else NA_integer_,
        ClearFail = if (n_screen) sum(clr_f) else NA_integer_,
        CertaintyAvailable = n_screen,
        rule,
        stringsAsFactors = FALSE
      )
    }
    out[names(screens)] <- screens
    out[names(rule)] <- rule
    attr(out, "summary") <- do.call(rbind, sum_rows)
    return(out)
  }
  if (is.null(newdata)) {
    if (type == "fair_score") {
      return(.testlet_fair_scores(object, reference_plan = reference_plan, ci_level = level))
    }
    if (type == "person") {
      z <- stats::qnorm((1 + level) / 2)
      p <- object$person
      p$Lower <- p$Estimate - z * p$SD
      p$Upper <- p$Estimate + z * p$SD
      if ("FairM" %in% names(p) && (level != .95 || !is.null(reference_plan))) {
        fair <- .testlet_fair_scores(object, reference_plan = reference_plan, ci_level = level)
        p$FairM <- fair$Estimate
        p$FairLower <- fair$Lower
        p$FairUpper <- fair$Upper
      }
      return(p)
    }
    stop("Supply `newdata` when `type = 'log_predictive'`.", call. = FALSE)
  }

  pr <- object$prep
  req_c <- unique(c(pr$person_col, pr$testlet_cols, pr$facets, pr$score_col))
  if (!is.data.frame(newdata) || anyDuplicated(names(newdata)) || !all(req_c %in% names(newdata))) {
    stop("`newdata` must contain columns: ", paste(req_c, collapse = ", "), ".", call. = FALSE)
  }
  keep_cols <- unique(c(req_c, if (!is.null(pr$weight_col) && pr$weight_col %in% names(newdata)) pr$weight_col))
  ndf <- as.data.frame(newdata[, keep_cols, drop = FALSE], stringsAsFactors = FALSE)
  id_c <- unique(c(pr$person_col, pr$testlet_cols, pr$facets))
  ok_row <- rep(TRUE, nrow(ndf))
  for (ic in id_c) {
    v <- trimws(.mfrm_id_labels(ndf[[ic]], ic))
    v[is.na(ndf[[ic]])] <- NA_character_
    ok_row <- ok_row & !is.na(v) & nzchar(v)
    ndf[[ic]] <- v
  }
  raw_y <- if (is.null(pr$rating_levels)) .mfrm_score_values(ndf[[pr$score_col]]) else
    .mfrm_rating_codes(ndf[[pr$score_col]], pr$rating_levels)
  if (any(!is.na(ndf[[pr$score_col]]) & is.na(raw_y))) {
    stop("`newdata` score column must contain numeric integer category values.", call. = FALSE)
  }
  ok_row <- ok_row & !is.na(raw_y)
  if (!is.null(pr$weight_col) && pr$weight_col %in% names(ndf)) {
    if (!is.numeric(ndf[[pr$weight_col]]) || is.object(ndf[[pr$weight_col]]) || !is.null(dim(ndf[[pr$weight_col]])))
      stop("`newdata` weight must be a numeric vector.", call. = FALSE)
    wv <- as.double(ndf[[pr$weight_col]])
    if (any(!is.na(wv) & (!is.finite(wv) | wv < 0))) {
      stop("`newdata` weight values must be finite and nonnegative.", call. = FALSE)
    }
    # A weighted likelihood contribution p(y)^w does not define a
    # normalized predictive distribution over possible rubric scores.
    if (any(ok_row & !is.na(wv) & wv > 0 & wv != 1))
      stop("Testlet predictions require unit weights on retained ratings.", call. = FALSE)
    ok_row <- ok_row & !is.na(wv) & (wv > 0)
    ndf[[pr$weight_col]] <- wv
  }
  ids <- ndf[[pr$person_col]]
  roster <- unique(ids[!is.na(ids) & nzchar(ids)])
  ndf <- ndf[ok_row, , drop = FALSE]
  if (!length(roster)) {
    stop("`newdata` contains no complete rating rows.", call. = FALSE)
  }
  raw_y_ok <- raw_y[ok_row]
  if (length(raw_y_ok) && !.testlet_valid_scores(raw_y_ok)) {
    stop("`newdata` scores must be integer-valued.", call. = FALSE)
  }
  ndf[[pr$score_col]] <- as.integer(round(raw_y_ok))

  if (type %in% c("person", "fair_score")) {
    pt <- .testlet_person_scores(object, ndf, roster, for_fair = type == "fair_score")
    if (type == "fair_score") {
      out <- .testlet_fair_scores_eval(
        object, pt$Person, pt$Estimate, pt$SE, pt$ObsCount, reference_plan, ci_level = level
      )
      out$Status <- .mfrm_point_only(pt, TRUE, object$readiness$person_record_hold)$Status
      return(out)
    }
    z <- stats::qnorm((1 + level) / 2)
    return(data.frame(Person = pt$Person, ObsCount = pt$ObsCount, Estimate = pt$Estimate,
                      SD = pt$SE, Lower = pt$Estimate - z * pt$SE, Upper = pt$Estimate + z * pt$SE,
                      LogLik = pt$LogLik, Status = pt$Status))
  }

  u_p <- unique(ndf[[pr$person_col]])
  # type == "log_predictive": exact conditional marginal log-likelihood
  # log p(y_new | y_obs, psi_hat) = log p(y_obs, y_new | psi_hat) - log p(y_obs | psi_hat)
  # for known calibration examinees, and marginal log p(y_new | psi_hat) for unseen examinees.
  in_cal <- u_p %in% object$person$Person
  overlap <- character()
  log_pred <- numeric(length(u_p))
  w_new_all <- if (!is.null(pr$weight_col) && pr$weight_col %in% names(ndf)) {
    as.double(ndf[[pr$weight_col]])
  } else {
    rep(1.0, nrow(ndf))
  }

  if (any(!in_cal)) {
    u_unseen <- u_p[!in_cal]
    keep_u <- ndf[[pr$person_col]] %in% u_unseen
    ev_u <- .testlet_eval_frozen_df(object, ndf[keep_u, req_c, drop = FALSE],
                                    w_sub = w_new_all[keep_u], persons_order = u_unseen)
    log_pred[!in_cal] <- ev_u$person_loglik
  }

  if (any(in_cal)) {
    u_known <- u_p[in_cal]
    cal_df <- pr$retained_data[, req_c, drop = FALSE]
    cal_w <- if (!is.null(pr$w_vec)) as.double(pr$w_vec) else rep(1.0, nrow(cal_df))
    keep_cal <- cal_df[[pr$person_col]] %in% u_known
    cal_sub <- cal_df[keep_cal, , drop = FALSE]
    w_cal_sub <- cal_w[keep_cal]

    keep_k <- ndf[[pr$person_col]] %in% u_known
    new_sub <- ndf[keep_k, req_c, drop = FALSE]
    w_new_sub <- w_new_all[keep_k]

    # The ratio below conditions on the calibration rows. A shared cell
    # could be a new occasion or a replay, regardless of the score.
    cells <- .mfrm_composite_key(list(cal_sub, new_sub), id_c)
    overlap <- unique(new_sub[[pr$person_col]][cells[[2L]] %in% cells[[1L]]])

    ev_past <- .testlet_eval_frozen_df(object, cal_sub, w_sub = w_cal_sub, persons_order = u_known)
    ev_both <- .testlet_eval_frozen_df(object, rbind(cal_sub, new_sub),
                                       w_sub = c(w_cal_sub, w_new_sub), persons_order = u_known)
    log_pred[in_cal] <- ev_both$person_loglik - ev_past$person_loglik
  }

  idx <- match(roster, u_p)
  out <- data.frame(Person = roster, InCalibration = roster %in% object$person$Person,
                    LogPredictive = log_pred[idx],
                    Status = ifelse(is.na(idx), "no_usable_ratings", "converged"),
                    stringsAsFactors = FALSE)
  bad <- !is.na(idx) & !is.finite(out$LogPredictive)
  out$Status[bad] <- "nonfinite_predictive"
  out$LogPredictive[bad] <- NA_real_
  out <- .mfrm_review_scoring_repeats(out, ndf, id_c, pr$repeated_ratings)
  out$CalibrationOverlap <- ifelse(is.finite(out$LogPredictive), roster %in% overlap, NA)
  if (length(overlap) && !identical(pr$repeated_ratings, "independent")) {
    review <- which(out$CalibrationOverlap)
    if (length(review)) {
      out$Status[review] <- "calibration_overlap_requires_review"
      message("Rating cells overlap calibration for ", length(review),
              " person(s). LogPredictive assumes new occasions. ",
              "Verify that the ratings were held out before evaluating predictive performance.")
    }
  }
  out
}

# Marginalize expected scores and category probabilities over random testlet variance
# matching src/mml_backend.cpp: eta = (theta + u1 + u2) - shift.
.testlet_row_predictions <- function(object, gh_order = 21L) {
  pr <- object$prep
  d <- pr$retained_data
  n <- if (is.data.frame(d)) nrow(d) else 0L
  K <- pr$K
  s_vals <- as.double(.mfrm_rating_values(pr))
  observed <- if (n && is.data.frame(d) && !is.null(pr$score_col) && pr$score_col %in% names(d)) {
    s_vals[as.double(d[[pr$score_col]]) - pr$rating_min + 1L]
  } else rep(NA_real_, n)
  if (!isTRUE(object$readiness$ready) || !is.data.frame(d) || n == 0L) {
    probs_na <- matrix(NA_real_, nrow = n, ncol = K + 1L,
                       dimnames = list(NULL, as.character(s_vals)))
    return(list(expected = rep(NA_real_, n), variance = rep(NA_real_, n),
                probs = probs_na, observed = observed, residual = rep(NA_real_, n)))
  }
  th_idx <- match(d[[pr$person_col]], object$person$Person)
  th_row <- object$person$Estimate[th_idx]
  sh_row <- numeric(n)
  for (f in pr$facets) {
    sub_f <- object$facets[object$facets$Facet == f, , drop = FALSE]
    mf <- match(d[[f]], sub_f$Level)
    sf_dir <- if (!is.null(pr$facet_signs)) -as.double(pr$facet_signs[[f]]) else 1.0
    sh_row <- sh_row + sf_dir * sub_f$Estimate[mf]
  }
  if (length(pr$interaction_meta) > 0L) {
    for (im in pr$interaction_meta) {
      dir_int <- if (!is.null(pr$facet_signs)) -as.double(pr$facet_signs[[im$facet_a]]) else 1.0
      sh_row <- sh_row + dir_int * .testlet_interaction_estimate(object, im, d, "fitted data")
    }
  }
  sg_row <- if (!is.null(pr$step_facet)) match(d[[pr$step_facet]], pr$step_owners) else rep.int(1L, n)
  a_row <- rep.int(1.0, n)
  if (identical(pr$model, "GPCM") && length(pr$slope_facet) > 0L) {
    la_row <- numeric(n)
    for (sf in pr$slope_facet) {
      sl_sub <- object$slopes[object$slopes$Facet == sf, , drop = FALSE]
      la_row <- la_row + sl_sub$LogEstimate[match(d[[sf]], sl_sub$Level)]
    }
    a_row <- exp(la_row)
  }
  ability_only <- identical(pr$slope_type, "ability_only")
  n_sg <- nrow(object$step_mat)
  cum_mat <- matrix(0.0, nrow = n_sg, ncol = K + 1L)
  for (g in seq_len(n_sg)) {
    cum_mat[g, -1L] <- cumsum(object$step_mat[g, ])
  }
  cs_row <- cum_mat[sg_row, , drop = FALSE]
  v_tot <- sum(pmax(0, object$testlet_variance))
  if (v_tot > 0) {
    gh <- .testlet_gauss_hermite(gh_order)
    u_nodes <- sqrt(v_tot) * gh$nodes
    u_weights <- gh$weights
  } else {
    u_nodes <- 0.0
    u_weights <- 1.0
  }
  k_seq <- as.double(0:K)
  probs <- matrix(0.0, nrow = n, ncol = K + 1L)
  for (qi in seq_along(u_nodes)) {
    lat_q <- th_row + u_nodes[qi]
    if (ability_only) {
      eta_q <- a_row * lat_q - sh_row
      logits <- outer(eta_q, k_seq) - cs_row
    } else {
      eta_q <- lat_q - sh_row
      logits <- a_row * (outer(eta_q, k_seq) - cs_row)
    }
    rmax <- do.call(pmax, lapply(seq_len(K + 1L), function(j) logits[, j]))
    ex <- exp(logits - rmax)
    probs <- probs + u_weights[qi] * (ex / rowSums(ex))
  }
  colnames(probs) <- as.character(s_vals)
  # Center before computing both the residual and the second moment.
  # A common score offset can otherwise swamp the within-row variance.
  grades <- s_vals - s_vals[1L]
  mean0 <- as.double(probs %*% grades)
  variance <- rowSums(probs * outer(mean0, grades, "-")^2)
  list(expected = s_vals[1L] + mean0, variance = variance, probs = probs,
       observed = observed, residual = (observed - s_vals[1L]) - mean0)
}

#' @export
fitted.mfrm_testlet <- function(object, type = c("response", "probs"), ...) {
  rlang::check_dots_empty()
  .testlet_require_fit(object)
  object <- .testlet_review_saved(object)
  type <- match.arg(type)
  pred <- .testlet_row_predictions(object)
  if (identical(type, "probs")) pred$probs else pred$expected
}

#' @export
residuals.mfrm_testlet <- function(object, type = c("response", "pearson", "standardized"), ...) {
  rlang::check_dots_empty()
  .testlet_require_fit(object)
  object <- .testlet_review_saved(object)
  type <- match.arg(type)
  pred <- .testlet_row_predictions(object)
  raw_res <- pred$residual
  if (identical(type, "response")) return(raw_res)
  floor_var <- if (is.null(object$rating_levels)) 1e-12 else 0
  ifelse(is.finite(pred$variance) & pred$variance > floor_var, raw_res / sqrt(pred$variance), NA_real_)
}

#' @rdname tidy
#' @export
tidy.mfrm_testlet <- function(x, component = c("facets", "variance", "steps", "persons", "slopes", "interactions", "population"),
                              conf.level = 0.95, se_type = c("model", "sandwich"), ...) {
  rlang::check_dots_empty()
  .testlet_require_fit(x)
  x <- .testlet_review_saved(x)
  component <- match.arg(component)
  se_type <- match.arg(se_type)
  .mfrm_validate_interval_level(conf.level)
  ready <- isTRUE(x$readiness$ready)
  reason_codes <- x$readiness$reason_codes
  reason_str <- paste(reason_codes, collapse = "; ")
  if (identical(component, "facets")) {
    x <- .mfrm_check_facet_sandwich(x)
    ci <- confint.mfrm_testlet(x, parm = "facets", level = conf.level, se_type = se_type)
    tb <- x$facets
    anchored <- if ("Anchored" %in% names(tb)) tb$Anchored %in% TRUE else rep(FALSE, nrow(tb))
    se_use <- ci$SE
    sw_se <- tb$SandwichSE
    lo <- ci$Lower
    hi <- ci$Upper
    status <- ifelse(anchored, "fixed_by_design", ifelse(ready & is.finite(lo) & is.finite(hi), "ready",
                     if (!ready) x$readiness$status else "unavailable"))
    reason <- ifelse(anchored, paste(c("fixed_by_design", reason_codes), collapse = "; "),
                     ifelse(status == "ready", "", if (!ready) reason_str else "interval_unavailable"))
    if (ready && se_type == "sandwich") reason[x[["single_person_facets"]]] <- "single_person_facet"
    se_use[anchored] <- sw_se[anchored] <- lo[anchored] <- hi[anchored] <- NA_real_
    return(tibble::tibble(
      facet = tb$Facet, term = tb$Level, estimate = tb$Estimate,
      std.error = se_use, sandwich.se = sw_se, interval.se = se_use,
      interval_basis = se_type, conf.low = lo, conf.high = hi,
      anchored = anchored, inference_status = as.character(status), inference_reason = as.character(reason),
      higher_estimate = as.character(.mfrm_bias_direction(tb$Sign %||% rep(NA_real_, nrow(tb))))
    ))
  }
  if (identical(component, "population")) {
    ci <- confint.mfrm_testlet(x, parm = "variance", level = conf.level, se_type = se_type)
    keep <- ci$Component %in% c("PopulationMean", "PersonVariance")
    sub <- ci[keep, , drop = FALSE]
    sw_se <- x$variance_components$SandwichSE[match(sub$Component, x$variance_components$Component)]
    avail <- sub$Status == "Estimated"
    sw_se[!avail] <- NA_real_
    param <- ifelse(sub$Component == "PopulationMean", "Mean", "Variance")
    scale_lbl <- ifelse(sub$Component == "PopulationMean", "logit", "logit^2")
    st_out <- ifelse(sub$Fixed, "fixed_by_design", ifelse(avail, "ready",
                     if (!ready) x$readiness$status else sub$Status))
    rsn_out <- ifelse(sub$Fixed,
                      ifelse(sub$Component == "PopulationMean", "population_mean_fixed", "population_variance_fixed"),
                      ifelse(avail, "", if (!ready) reason_str else sub$Status))
    return(tibble::tibble(
      term = sub$Component, parameter = param, scale = scale_lbl,
      estimate = sub$Estimate, std.error = sub$SE,
      sandwich.se = sw_se, interval.se = sub$SE,
      interval_basis = se_type, conf.low = sub$Lower, conf.high = sub$Upper,
      inference_status = st_out, inference_reason = rsn_out
    ))
  }
  if (identical(component, "variance")) {
    ci <- confint.mfrm_testlet(x, parm = "variance", level = conf.level, se_type = se_type)
    sw_se <- x$variance_components$SandwichSE
    avail <- ci$Status == "Estimated"
    sw_se[!avail] <- NA_real_
    return(tibble::tibble(
      term = ci$Component, estimate = ci$Estimate,
      std.error = ci$SE, sandwich.se = sw_se, interval.se = ci$SE,
      interval_basis = se_type, conf.low = ci$Lower, conf.high = ci$Upper,
      at_boundary = ci$AtBoundary, fixed = ci$Fixed, at_upper_bound = ci$AtUpperBound,
      inference_status = ci$Status,
      inference_reason = ifelse(avail, "", if (!ready) reason_str else ci$Status)
    ))
  }
  if (identical(component, "steps")) {
    ci <- confint.mfrm_testlet(x, parm = "steps", level = conf.level, se_type = se_type)
    tb <- x$steps
    status <- ifelse(ready & is.finite(ci$Lower) & is.finite(ci$Upper), "ready",
                     if (!ready) x$readiness$status else "unavailable")
    reason <- ifelse(status == "ready", "", if (!ready) reason_str else "interval_unavailable")
    return(tibble::tibble(
      scale = tb$ScaleLevel, step = tb$Step, estimate = tb$Estimate,
      std.error = ci$SE, sandwich.se = tb$SandwichSE, interval.se = ci$SE,
      interval_basis = se_type, conf.low = ci$Lower, conf.high = ci$Upper,
      inference_status = status, inference_reason = reason
    ))
  }
  if (identical(component, "slopes")) {
    ci <- confint.mfrm_testlet(x, parm = "slopes", level = conf.level, se_type = se_type)
    tb <- x$slopes
    status <- ifelse(ready & is.finite(ci$Lower) & is.finite(ci$Upper), "ready",
                     if (!ready) x$readiness$status else "unavailable")
    reason <- ifelse(status == "ready", "", if (!ready) reason_str else "interval_unavailable")
    return(tibble::tibble(
      facet = tb$Facet, term = tb$Level, log_estimate = tb$LogEstimate,
      estimate = tb$Estimate, std.error = ci$SE, sandwich.se = tb$SandwichSE,
      interval.se = ci$SE, interval_basis = se_type,
      conf.low = ci$Lower, conf.high = ci$Upper,
      formula = tb$Formula, inference_status = status, inference_reason = reason
    ))
  }
  if (identical(component, "interactions")) {
    ci <- confint.mfrm_testlet(x, parm = "interactions", level = conf.level, se_type = se_type)
    tb <- x$interactions
    unobs <- tb$ElementStatus == "unobserved"
    status <- ifelse(unobs, "unobserved",
                     ifelse(ready & is.finite(ci$Lower) & is.finite(ci$Upper), "ready",
                            if (!ready) x$readiness$status else "unavailable"))
    reason <- ifelse(unobs, "unobserved_cell",
                     ifelse(status == "ready", "", if (!ready) reason_str else "interval_unavailable"))
    return(tibble::tibble(
      interaction = tb$Interaction, facet_a = tb$FacetA, level_a = tb$LevelA,
      facet_b = tb$FacetB, level_b = tb$LevelB, term = tb$Cell,
      estimate = tb$Estimate, std.error = ci$SE, sandwich.se = tb$SandwichSE,
      interval.se = ci$SE, interval_basis = se_type,
      conf.low = ci$Lower, conf.high = ci$Upper, obs_count = tb$ObsCount,
      inference_status = status, inference_reason = reason
    ))
  }
  if (!missing(se_type) && identical(se_type, "sandwich")) {
    stop("Person intervals in tidy.mfrm_testlet() use posterior SD (`se_type = 'model'`).", call. = FALSE)
  }
  pt <- x$person
  z <- stats::qnorm((1 + conf.level) / 2)
  se_p <- pt$SD
  hold <- x$readiness$person_record_hold
  if (!is.null(hold)) ready <- FALSE
  lo <- if (ready) pt$Estimate - z * se_p else rep(NA_real_, nrow(pt))
  hi <- if (ready) pt$Estimate + z * se_p else rep(NA_real_, nrow(pt))
  if (!ready) se_p[] <- NA_real_
  status <- ifelse(ready & is.finite(lo) & is.finite(hi), "ready",
                   if (!ready) x$readiness$status else "unavailable")
  reason <- ifelse(status == "ready", "", if (!ready) reason_str else "interval_unavailable")
  if (!is.null(hold)) {
    status[] <- "withheld"
    reason[] <- paste(c(x$readiness$reason_codes, hold), collapse = "; ")
  }
  tibble::tibble(
    term = pt$Person, estimate = pt$Estimate,
    std.error = se_p, interval.se = se_p, interval_basis = "posterior_sd",
    conf.low = lo, conf.high = hi, obs_count = pt$ObsCount,
    fair_m = if ("FairM" %in% names(pt)) pt$FairM else rep(NA_real_, nrow(pt)),
    inference_status = status, inference_reason = reason
  )
}

#' @rdname glance
#' @export
glance.mfrm_testlet <- function(x, ...) {
  rlang::check_dots_empty()
  x <- .testlet_review_saved(x)
  records <- .mfrm_glance_person(x, x$readiness)
  if (!is.null(x$error)) {
    return(tibble::tibble(
      model = x$model %||% NA_character_,
      method = x$method %||% "MML",
      testlet = if (!is.null(x$testlet)) paste(x$testlet, collapse = " -> ") else NA_character_,
      n_obs = x$n_obs %||% NA_real_,
      n_person = x$n_person %||% NA_integer_,
      n_free_par = x$n_free_par %||% NA_integer_,
      converged = FALSE,
      inference_ready = FALSE,
      inference_status = x$readiness$status %||% "review_required",
      logLik = NA_real_, AIC = NA_real_, BIC = NA_real_,
      eap_reliability = NA_real_,
      quadrature_verified = isTRUE(x$checks$QuadratureVerified),
      quadrature_stable = NA,
      elapsed_sec = x$elapsed_sec %||% NA_real_,
      person_interval_status = records$status, person_interval_reason = records$reason
    ))
  }
  tibble::tibble(
    model = x$model,
    method = x$method %||% "MML",
    testlet = paste(x$testlet, collapse = " -> "),
    n_obs = x$n_obs,
    n_person = x$n_person,
    n_free_par = x$n_free_par,
    converged = x$converged,
    inference_ready = isTRUE(x$readiness$ready),
    inference_status = x$readiness$status,
    logLik = x$loglik,
    AIC = x$aic,
    BIC = x$bic,
    eap_reliability = x$eap_reliability,
    quadrature_verified = isTRUE(x$checks$QuadratureVerified),
    quadrature_stable = if (isTRUE(x$checks$QuadratureVerified)) x$checks$QuadratureStable else NA,
    elapsed_sec = x$elapsed_sec %||% NA_real_,
    person_interval_status = records$status, person_interval_reason = records$reason
  )
}
