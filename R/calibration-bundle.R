.mfrm_sha256 <- function(x) {
  digest::digest(x, algo = "sha256", serializeVersion = 2L)
}

.mfrm_runtime <- function() {
  c(mfrmr = as.character(getNamespaceVersion("mfrmr")), R = as.character(getRversion()))
}

# Reading a saved calibration does not change the software that fitted it.
.mfrm_calibration_version <- function(fit) {
  manifest <- fit[["provenance"]][["manifest"]]
  for (v in list(manifest["calibration_mfrmr"], fit[["package_version"]])) {
    if (is.character(v) && length(v) == 1L && !is.na(v) && nzchar(trimws(v)))
      return(unname(trimws(v)))
  }
  "unknown"
}

# Strip formula environments and data-frame bookkeeping before hashing a specification.
.mfrm_spec_value <- function(x) {
  if (inherits(x, "formula")) return(enc2utf8(deparse1(x, width.cutoff = 500L)))
  if (is.data.frame(x)) return(lapply(as.list(x), .mfrm_spec_value))
  if (is.list(x)) return(lapply(x, .mfrm_spec_value))
  if (is.factor(x)) {
    return(list(codes = as.integer(x), levels = enc2utf8(levels(x)), ordered = is.ordered(x)))
  }
  if (is.character(x)) return(enc2utf8(x))
  x
}

.mfrm_rating_hash <- function(data, enc) {
  columns <- c(enc$person_col, enc$base_facets, enc$score_col, enc$weight_col)
  .mfrm_sha256(stats::setNames(lapply(columns, function(key) {
    .mfrm_spec_value(data[[key]])
  }), columns))
}

.mfrm_retained_hash <- function(data, enc, scores, weights) {
  ids <- c(enc$person_col, enc$base_facets)
  .mfrm_sha256(list(ids = stats::setNames(lapply(ids, function(key) {
    enc2utf8(as.character(data[[key]]))
  }), ids), scores = as.double(round(scores)), weights = as.double(weights)))
}

# A finite score can still have no defensible uncertainty estimate.
.mfrm_weight_review <- "nonunit_observation_weights_inference_unvalidated"
.mfrm_point_reviews <- c(.mfrm_weight_review, "repeated_rating_cells_require_review")

.mfrm_scoring_scale_status <- function(fit, ready = NULL) {
  fit <- .mfrm_refresh_steps(fit)
  enc <- fit$encoding
  lay <- fit$xi_layout
  exact <- .mfrm_ordinary_jml(fit)
  audit <- if (identical(fit$method, "JML")) .mfrm_current_boundary(fit) else fit$boundary_audit
  step_audit <- .mfrm_step_support_audit(fit)
  if (is.null(ready)) ready <- .mfrm_readiness(fit)
  blocking <- setdiff(ready$reason_codes, .mfrm_point_reviews)
  local <- exact && length(audit$flat) > 0L && !isTRUE(audit$detected) &&
    !length(setdiff(blocking, c("structural_nonidentification",
      "conditional_location_rank_deficient", "disconnected_design",
      "structural_information_unavailable"))) &&
    is.matrix(.mfrm_jml_identified_vcov(fit, audit))
  if (!length(blocking)) {
    return(list(ready = TRUE, local = FALSE, boundary_status = audit$status %||% "ready",
                reason_codes = character(0)))
  }
  if (local) {
    flat_xi <- audit$flat
    if (length(audit$units)) flat_xi <- flat_xi / audit$units
    flat_facets <- stats::setNames(lapply(seq_along(enc$base_facets), function(f)
      .mfrm_facet_shifts(fit, flat_xi, f)), enc$base_facets)
    flat_explanatory <- stats::setNames(lapply(names(enc$explanatory_meta), function(fnm) {
      f <- enc$explanatory_meta[[fnm]]$facet_idx
      cols <- lay$facet_start[f] + seq_len(lay$facet_len[f])
      flat_xi[cols, , drop = FALSE]
    }), names(enc$explanatory_meta))
    flat_interactions <- stats::setNames(lapply(enc$interaction_meta, function(im) {
      f <- im$facet_idx
      cols <- lay$facet_start[f] + seq_len(lay$facet_len[f])
      .mfrm_facet_basis(enc, f) %*% flat_xi[cols, , drop = FALSE]
    }), names(enc$interaction_meta))
    SB <- .mfrm_step_basis(enc, lay)
    cols_s <- lay$step_start + seq_len(lay$step_len)
    flat_steps <- if (length(cols_s)) SB %*% flat_xi[cols_s, , drop = FALSE] else matrix(0, nrow(SB), 0L)
    K <- enc$n_cat - 1L
    step_unid <- vapply(seq_len(enc$n_step_groups), function(g) {
      isTRUE(step_audit$unidentified_group[g]) ||
        (ncol(flat_steps) > 0L && any(abs(flat_steps[(g - 1L) * K + seq_len(K), , drop = FALSE]) > 1e-8))
    }, logical(1))
    return(list(ready = FALSE, local = TRUE, boundary_status = audit$status %||% "structural_nonidentification",
                reason_codes = blocking, flat_facets = flat_facets, flat_explanatory = flat_explanatory,
                flat_interactions = flat_interactions, step_unidentified = step_unid))
  }
  facet_ray <- stats::setNames(lapply(seq_along(enc$base_facets), function(f) {
    B <- .mfrm_facet_basis(enc, f)
    cols <- lay$facet_start[f] + seq_len(lay$facet_len[f])
    st <- vapply(seq_len(nrow(B)), function(r) {
      if (rowSums(abs(B))[r] == 0) return("fixed_by_design")
      if (exact) {
        tg <- numeric(lay$n_xi)
        tg[cols] <- B[r, ]
        chk <- .mfrm_jml_contrast_status(audit, tg)
        if (identical(chk, "no_finite_contrast_mle")) return("no_finite_calibration_mle")
        if (identical(chk, "unidentified_contrast")) return("unidentified_calibration_scale")
      }
      ""
    }, character(1))
    stats::setNames(st, enc$facet_levels[[f]])
  }), enc$base_facets)
  SB <- .mfrm_step_basis(enc, lay)
  K <- enc$n_cat - 1L
  step_fixed <- vapply(seq_len(enc$n_step_groups), function(g) {
    K == 0L || all(rowSums(abs(SB[(g - 1L) * K + seq_len(K), , drop = FALSE])) == 0)
  }, logical(1))
  list(ready = FALSE, local = FALSE, boundary_status = audit$status %||% "review_required",
       reason_codes = blocking, facet_ray = facet_ray, step_fixed = step_fixed,
       step_unidentified = as.logical(step_audit$unidentified_group))
}

.mfrm_row_scale_reasons <- function(scale_status, newdata, enc, sg0, facet_data = NULL) {
  n <- nrow(newdata)
  if (!n) return(character(0))
  if (is.null(scale_status) || !is.list(scale_status) || !is.logical(scale_status$ready) ||
      length(scale_status$ready) != 1L || is.na(scale_status$ready))
    return(rep("scale_status_unavailable", n))
  if (isTRUE(scale_status$ready)) return(rep("", n))
  grp <- sg0 + 1L
  if (isTRUE(scale_status$local)) {
    d_flat <- ncol(scale_status$flat_facets[[1L]])
    row_flat <- matrix(0, n, d_flat)
    for (f in seq_along(enc$base_facets)) {
      fnm <- enc$base_facets[f]
      vals <- as.character(newdata[[fnm]])
      ff <- scale_status$flat_facets[[fnm]]
      m <- match(vals, rownames(ff))
      mat_f <- ff[m, , drop = FALSE]
      if (anyNA(m)) {
        unseen <- which(is.na(m))
        mm_new <- .mfrm_facet_predict_matrix(enc$explanatory_meta[[fnm]], facet_data, fnm, vals[unseen])
        mat_f[unseen, ] <- mm_new %*% scale_status$flat_explanatory[[fnm]]
      }
      row_flat <- row_flat + enc$facet_signs[f] * mat_f
    }
    for (im in enc$interaction_meta) {
      fa <- match(im$facet_a, enc$base_facets)
      fb <- match(im$facet_b, enc$base_facets)
      ia <- match(as.character(newdata[[im$facet_a]]), rownames(scale_status$flat_facets[[im$facet_a]]))
      ib <- match(as.character(newdata[[im$facet_b]]), rownames(scale_status$flat_facets[[im$facet_b]]))
      cidx <- (ia - 1L) * enc$facet_n_levels[fb] + ib
      row_flat <- row_flat + enc$facet_signs[im$facet_idx] * scale_status$flat_interactions[[im$name]][cidx, , drop = FALSE]
    }
    out <- rep("", n)
    out[apply(abs(row_flat), 1L, max) > 1e-8] <- "unidentified_calibration_scale"
    step_bad <- scale_status$step_unidentified[grp]
    out[step_bad & !nzchar(out)] <- "unobserved_step_category"
    return(out)
  }
  out <- rep("", n)
  all_fixed <- !length(enc$interaction_meta) && !length(enc$slope_facets) &&
    !any(c("solver_error", "optimizer_not_converged", "nonfinite_calibration",
           "unmatched_anchor", "factor_score_input") %in% scale_status$reason_codes)
  row_fixed <- rep(all_fixed, n) & scale_status$step_fixed[grp]
  for (f in seq_along(enc$base_facets)) {
    fnm <- enc$base_facets[f]
    ray <- scale_status$facet_ray[[fnm]][as.character(newdata[[fnm]])]
    ray[is.na(ray)] <- ""
    row_fixed <- row_fixed & (ray == "fixed_by_design")
    hit <- ray %in% c("no_finite_calibration_mle", "unidentified_calibration_scale") & !nzchar(out)
    out[hit] <- ray[hit]
  }
  step_bad <- scale_status$step_unidentified[grp]
  out[step_bad & !nzchar(out)] <- "unobserved_step_category"
  fallback <- paste(c("calibration_not_ready", scale_status$reason_codes), collapse = "/")
  out[!row_fixed & !nzchar(out)] <- fallback
  out
}

.mfrm_scoring_parameters <- function(fit) {
  enc <- fit$encoding
  keys <- c("person_col", "base_facets", "score_col", "weight_col", "facet_signs",
            "facet_n_levels", "model_code", "n_cat", "rating_min", "rating_max",
            "step_facet", "step_owners", "step_cat_min", "step_cat_max",
            "slope_formula", "slope_facets", "missing_codes", "repeated_ratings")
  encoding <- enc[keys]
  encoding$rating_levels <- enc$rating_levels
  if (!is.null(enc$step_design)) {
    encoding$step_design <- enc$step_design
    encoding$step_design$group0 <- NULL
    encoding$facet_levels <- enc$facet_levels[enc$base_facets]
  }
  encoding$interaction_meta <- lapply(enc$interaction_meta, function(im) {
    im[c("name", "facet_a", "facet_b", "facet_idx")]
  })
  parameters <- list(encoding = encoding, facets = fit$facets[c("Facet", "Level", "Estimate")],
       slopes = if (NROW(fit$slopes)) fit$slopes[c("Facet", "Level", "Estimate")],
       interactions = if (NROW(fit$interactions)) fit$interactions[c("Interaction", "Estimate")],
       step_cumulative = fit$step_cumulative,
       scale_status = .mfrm_scoring_scale_status(fit))
  # Freeze only the decision, never the roster or individual rating records.
  hold <- .mfrm_person_record_hold(fit)
  if (nzchar(hold)) parameters$person_record_hold <- hold
  parameters
}

.mfrm_calibration_provenance <- function(fit, resolved, previous = NULL) {
  enc <- fit$encoding
  if (is.null(previous)) {
    specification <- lapply(resolved[setdiff(names(resolved), c("data", "person_data", "facet_data"))],
                            .mfrm_spec_value)
    input_rows <- nrow(resolved$data)
    input_hash <- .mfrm_rating_hash(resolved$data, enc)
  } else {
    # Excluded rows are not recoverable from the retained design.
    specification <- resolved
    input_rows <- previous[["calibration_input_rows"]]
    input_hash <- previous[["calibration_input_sha256"]]
  }
  covariate_design <- if (!is.null(resolved$person_data) || length(enc$explanatory_meta) ||
                          "covariate_design_sha256" %in% names(previous)) {
    .mfrm_sha256(list(
      persons = enc$person_levels, population = enc$pop_X_mat,
      facets = lapply(enc$explanatory_meta, function(x) x$B), levels = enc$facet_levels))
  }
  # An automatic quadrature warm start depends on the data, even with identical settings.
  effective_control <- fit$control
  if (!is.null(effective_control$warm_init)) {
    effective_control$warm_init_sha256 <- .mfrm_sha256(effective_control$warm_init)
    effective_control$warm_init <- NULL
  }
  runtime <- .mfrm_runtime()
  readiness <- .mfrm_readiness(fit)
  manifest <- c(
    calibration_mfrmr = unname(runtime["mfrmr"]), calibration_R = unname(runtime["R"]),
    model = fit$model, estimator = fit$method, calibration_person_score = fit$score_method,
    calibration_readiness = readiness$status,
    if (length(readiness$reason_codes)) c(calibration_readiness_reasons = paste(readiness$reason_codes, collapse = "; ")),
    optimizer_maxit = fit$control$maxit, optimizer_reltol = fit$control$reltol,
    if (fit$method == "MML") c(integration = resolved$mml_integration,
      final_quad_points = fit$control$quad_points, population = fit$population$mode),
    calibration_input_rows = input_rows, calibration_retained_rows = fit$n_obs,
    specification_sha256 = .mfrm_sha256(specification), actual_control_sha256 = .mfrm_sha256(effective_control),
    covariate_design_sha256 = covariate_design,
    calibration_input_sha256 = input_hash,
    calibration_retained_sha256 = .mfrm_retained_hash(enc$retained_data, enc,
      enc$rating_min + enc$score0, enc$weight),
    parameters_sha256 = .mfrm_sha256(.mfrm_scoring_parameters(fit))
  )
  list(specification = specification, effective_control = effective_control, manifest = manifest)
}

#' Freeze a calibration and score new ratings on the same scale
#'
#' Use `mfrm_calibration_bundle()` with a fitted model and a version label.
#' Give `score_mfrm_bundle()` that bundle and new ratings on the same rubric
#' from known facet levels. First check `manifest["calibration_readiness"]`
#' and each person's `scores$Status`. Read `Estimate` and `SE` in logits,
#' conditional on the frozen calibration.
#'
#' @order 1
#' @param fit A single calibration from [fit_mfrm()] or [fit_mfrm_testlet()]
#'   with fit-time provenance.
#' @param version A nonempty character label identifying this calibration,
#'   for example `"writing-2026-v1"`. Use a new label when recalibrating.
#' @param bundle A calibration bundle returned by `mfrm_calibration_bundle()`.
#' @param newdata Nonempty long-format data frame with the original person,
#'   facet, score and any designated weight column. Include all testlet
#'   columns for a testlet calibration. Supply original grades for a
#'   calibration with `rating_levels`. The bundle retains the mapping.
#' @param leave_one_out Optional name of a calibrated facet, such as `"Item"`
#'   or `"Rater"` (for `mfrm_testlet`, any fixed facet or testlet column).
#'   Omit each observed level in turn and rescore affected people.
#' @param cut_scores Optional strictly increasing finite ability cut points.
#'   Use `list(logit = 0)` to specify the unit explicitly. A numeric vector
#'   also uses logits (WLE for `mfrm_fit`, EAP for `mfrm_testlet`). A fair-score
#'   list is rejected. Categories increase with the score. Equality enters
#'   the higher category by default and the lower one for a lower-passes
#'   rubric. With a no-decision rubric, omit the cuts.
#'   Nonzero differences within the larger of machine epsilon
#'   to the power 0.75 and eight times machine epsilon times the larger absolute
#'   estimate or cut leave the category and any affected change count missing.
#' @details
#' \subsection{What must stay the same?}{
#' For two-facet steps, the bundle stores the mapping of observed pairs.
#' Fixed scoring requires an observed pair on every retained row.
#'
#' The bundle contains the specification, frozen facet and interaction locations,
#'   slopes, cumulative steps and category bounds. Original calibration ratings
#'   and fitted person scores are omitted. Use the captured readiness status
#'   when deciding whether to adopt the calibration. If fit-time provenance or
#'   scale-identification information is missing, refit the original ratings
#'   with [fit_mfrm()] or [fit_mfrm_testlet()]
#'   as appropriate. This also applies to batch fits without provenance.
#'   Bundles with `direction` use format version 4. Their fingerprint covers
#'   the endpoint labels, rating bounds and decision rule. Inspect
#'   `attr(batch$scores, "direction")` and `attr(batch$scores, "rating_endpoints")`.
#'   For a single lower-passes cut, category 1 passes. With several cuts
#'   the categories describe ordered score bands. They are not pass counts.
#'   Without `direction`, bundles still use version 3 for `rating_levels`
#'   and version 2 otherwise. These older formats assume higher-passes
#'   cuts. Recreate the bundle from a labeled fit to change that rule.
#'   A rating record restriction follows both ordinary and companion testlet
#'   calibrations into scoring. The manifest records `scoring_person_record_hold`.
#'   Descriptive scores can remain available while SEs, categories and change
#'   comparisons are withheld.
#'
#'   Save the bundle and the batch manifest. Distinguish the calibration label
#'   (`bundle_version`) from the software versions used for calibration
#'   and scoring (`calibration_mfrmr` and `scoring_mfrmr`).
#'   Check `calibration_readiness` and each person's `Status` before
#'   using a cut. Preserving a scale assumes its rubric and calibrated facet
#'   effects still apply to the incoming cohort. A matching fingerprint cannot
#'   test this assumption.
#'
#' }
#' \subsection{Tracing a scoring run}{
#' Each score report identifies its calibration and incoming ratings by SHA-256.
#' Input fingerprints cover the model columns in role order, with rows in input
#'   order. They preserve storage type, factor levels and missing values, use
#'   UTF-8 for character values, and ignore data-frame row names and unrelated
#'   columns. Retained fingerprints use normalized identifier labels, integer
#'   categories represented as doubles, and numerical observation weights.
#'   Hashes use SHA-256 on R version-2 serialized objects with the serialization
#'   header skipped. The specification records the resolved fitting arguments.
#'   Actual solver controls and any fitted covariate designs have separate
#'   fingerprints so that a data change can be traced to its source.
#'
#' }
#' \subsection{When to review the original ratings}{
#' The calibration's `repeated_ratings` setting applies to incoming ratings.
#'   By default, multiple retained rows for the same person and all facet
#'   levels (including testlet IDs) withhold that person's score, SE and
#'   category with status `repeated_rating_cells_require_review`. Rows remain
#'   in the audit even if grades differ. Review the original rating occasions.
#'   Only when repeats are conditionally independent, use
#'   `spec = list(repeated_ratings = "independent")` in [fit_mfrm()] or
#'   `repeated_ratings = "independent"` in [fit_mfrm_testlet()] before freezing.
#'   Unresolved repeats in the calibration affect all incoming scores.
#'   Each deletion recomputes repeat status on the remaining ratings.
#'   When the baseline is held, changes and decision comparisons remain unavailable.
#'
#' For ordinary WLE scoring, nonunit weights on retained calibration rows
#'   affect everyone. Nonunit weights confined to incoming ratings affect
#'   only the people whose scores use those weights. Where a point estimate
#'   is available, `Status` is
#'   `point_only/nonunit_observation_weights_inference_unvalidated`.
#'   The point is descriptive. SEs, cut categories and change comparisons are
#'   withheld because the weights alone do not establish independent information.
#'   Zero-weight rows are excluded. Rescore older weighted batches before reporting.
#'
#' }
#' \subsection{How to read scores and uncertainty}{
#' Scoring applies the calibration's missing-code, identifier and weight rules.
#'   For ordinary WLE scoring a factor score column uses its printed labels.
#'   Each retained row must have known facet levels and a valid category for its
#'   step group. Ordinary `mfrm_fit` bundles compute Warm's weighted likelihood
#'   (WLE) scores with calibration fixed. `mfrm_testlet` bundles compute
#'   marginalized EAP scores and posterior SDs with unit weights on retained
#'   rows. SEs condition on the saved parameter values. Structural separation and
#'   non-identification states are stored in the bundle. Persons whose incoming
#'   ratings cannot be placed on a finite identified common scale receive missing
#'   measures and SEs with the withholding reason in `Status`. Identified persons with
#'   no usable rows receive missing measures and status `no_usable_ratings`.
#'   Distinct tied WLE maxima give `multiple_maxima` and missing estimate,
#'   SE and category. Testlet interactions use the two original facet levels.
#'   The score fingerprint uses unrounded estimates, SEs and status. Software
#'   or platform differences can change floating-point results slightly.
#'
#' }
#' @return `mfrm_calibration_bundle()` returns a list with a format version,
#'   calibration label, SHA-256, specification, actual solver controls, manifest and scoring
#'   parameters. `score_mfrm_bundle()` checks bundle integrity and returns
#'   `scores` (Person, Estimate, SE and Status), `manifest` (a named character
#'   vector) and `row_events` keyed to one-based incoming row numbers.
#'   With `cut_scores`, `scores$Category` uses unrounded converged estimates.
#'   Numerically unresolved nonzero differences leave the category and any
#'   affected change count missing.
#'   With `leave_one_out`, `influence` compares each exposed person's
#'   score and uncertainty before and after removing all retained rows for
#'   a level. These are WLE and conditional SE for an ordinary fit or EAP
#'   and posterior SD for a testlet fit.
#'   `Change` is the reduced estimate minus the original. When cuts are supplied,
#'   `DecisionChanged` compares ordered categories. If either score is unavailable
#'   the comparison is missing. `influence_summary` counts affected, comparable
#'   and unavailable people by omitted level. Absolute changes and movement
#'   counts use comparable pairs. A person can contribute to multiple levels.
#'   These are sensitivity checks with the original calibration held fixed.
#'   A change alone does not establish a scoring error or justify exclusion.
#'   Pass this result to [render_mfrm_report()] for Markdown, HTML or Word.
#' @seealso [anchor_to_baseline()] to refit with selected anchors,
#'   [detect_anchor_drift()] to investigate changes in common facet levels.
#' @examples
#' # Keep two people out of calibration. All raters and criteria are known.
#' ratings <- load_mfrmr_data("example_core")
#' incoming <- ratings$Person %in% c("P001", "P002")
#' fit <- fit_mfrm(ratings[!incoming, ], "Person", c("Rater", "Criterion"), "Score")
#' bundle <- mfrm_calibration_bundle(fit, "writing-v1")
#' batch <- score_mfrm_bundle(bundle, ratings[incoming, ])
#' batch$manifest["calibration_readiness"]
#' # Both WLEs converged. The SEs hold the calibration fixed.
#' batch$scores
#'
#' # A descriptive rubric can be scored without a pass/fail rule.
#' labeled <- fit_mfrm(ratings[!incoming, ], "Person", c("Rater", "Criterion"),
#'   "Score", rating_min = 1, rating_max = 4,
#'   direction = list(construct = "Rating", low_label = "Low", high_label = "High"))
#' descriptive <- mfrm_calibration_bundle(labeled, "descriptive-v1")
#' scores <- predict(descriptive, ratings[incoming, ])
#' attr(scores, "direction")
#' stopifnot(identical(attr(scores, "direction")$decision, "none"))
#'
#' # Save a versioned copy and reproduce the incoming scores.
#' path <- tempfile(fileext = ".rds")
#' saveRDS(bundle, path)
#' stopifnot(identical(batch$scores, predict(readRDS(path), ratings[incoming, ])))
#' batch$manifest[c("bundle_version", "calibration_mfrmr", "scoring_mfrmr",
#'                  "scoring_method", "scoring_SE", "calibration_readiness")]
#'
#' # This illustrative cut uses ability logits.
#' review <- score_mfrm_bundle(bundle, ratings[incoming, ],
#'                             leave_one_out = "Rater", cut_scores = list(logit = 0))
#' # Both scores are above the example cut. Check how often removing a
#' # rater changes a category and how many comparisons were possible.
#' review$scores
#' review$influence_summary
#' s <- review$influence_summary
#' stopifnot(all(s$Affected == s$Comparable + s$Unavailable))
#' report <- render_mfrm_report(review)
#' stopifnot(grepl(review$manifest[["bundle_sha256"]], report, fixed = TRUE))
#' unlink(path)
#'
#' # If one person has no usable ratings, review the incoming rows.
#' # The other person's score and category remain available.
#' incomplete <- ratings[incoming, ]
#' incomplete$Score[incomplete$Person == "P001"] <- NA
#' checked <- score_mfrm_bundle(bundle, incomplete, cut_scores = list(logit = 0))
#' checked$scores
#' head(checked$row_events, 2)
#' stopifnot(is.na(checked$scores$Category[checked$scores$Person == "P001"]),
#'           checked$scores$Category[checked$scores$Person == "P002"] == 2)
#'
#' # Freeze a random-testlet calibration and score incoming examinees with EAP.
#' t_fit <- fit_mfrm_testlet(ratings[!incoming, ], "Person", "Rater",
#'     c("Rater", "Criterion"), "Score", model = "RSM",
#'     quad_points = 11L, inner_quad_points = 7L)
#' t_bundle <- mfrm_calibration_bundle(t_fit, "testlet-v1")
#' t_batch <- score_mfrm_bundle(t_bundle, ratings[incoming, ],
#'     leave_one_out = "Rater", cut_scores = list(logit = 0))
#' # Here SE is the posterior SD conditional on the frozen testlet calibration.
#' t_batch$manifest[c("scoring_method", "scoring_SE")]
#' t_batch$scores
#' @export
mfrm_calibration_bundle <- function(fit, version) {
  if (!is.character(version) || length(version) != 1L || is.na(version) || !nzchar(trimws(version)))
    stop("Supply a nonempty calibration version label.", call. = FALSE)
  if (inherits(fit, "mfrm_testlet")) {
    .testlet_require_fit(fit)
    fit <- .testlet_review_saved(fit)
    provenance <- fit$provenance
    if (is.null(provenance))
      stop("Fit-time provenance is unavailable. Run fit_mfrm_testlet() on the original calibration ratings.", call. = FALSE)
    parameters <- .testlet_scoring_parameters(fit)
    if (!identical(.mfrm_sha256(parameters), provenance$manifest[["parameters_sha256"]]) ||
        !identical(.mfrm_sha256(provenance$specification), provenance$manifest[["specification_sha256"]]) ||
        !identical(.mfrm_sha256(provenance$effective_control), provenance$manifest[["actual_control_sha256"]]))
      stop("Calibration parameters or specification have changed since fitting.", call. = FALSE)
    format <- if (is.null(parameters$prep$rating_levels)) 2L else 3L
    bundle <- c(list(format_version = format, version = unname(enc2utf8(version))), provenance,
                list(parameters = parameters))
    return(.mfrm_finish_bundle(bundle, fit, fit$prep))
  }
  .mfrm_validate_fit(fit)
  provenance <- fit$provenance
  if (is.null(provenance))
    stop("Fit-time provenance is unavailable. Run fit_mfrm() on the original calibration ratings.", call. = FALSE)
  parameters <- .mfrm_scoring_parameters(fit)
  legacy_params <- parameters[names(parameters) != "scale_status"]
  if (identical(.mfrm_sha256(legacy_params), provenance$manifest[["parameters_sha256"]]))
    stop("Fit-time provenance predates scale-identification tracking. Rerun fit_mfrm() on the original calibration ratings.", call. = FALSE)
  if (!identical(.mfrm_sha256(parameters), provenance$manifest[["parameters_sha256"]]) ||
      !identical(.mfrm_sha256(provenance$specification), provenance$manifest[["specification_sha256"]]) ||
      !identical(.mfrm_sha256(provenance$effective_control), provenance$manifest[["actual_control_sha256"]]))
    stop("Calibration parameters or specification have changed since fitting.", call. = FALSE)
  format <- if (is.null(parameters$encoding$rating_levels)) 2L else 3L
  bundle <- c(list(format_version = format, version = unname(enc2utf8(version))), provenance,
              list(parameters = parameters))
  if (identical(fit$method, "CML"))
    bundle$selection_review <- .mfrm_check_selection(fit)
  .mfrm_finish_bundle(bundle, fit, fit$encoding)
}

.mfrm_finish_bundle <- function(bundle, fit, encoding) {
  .mfrm_check_direction(fit)
  if (!is.null(fit[["direction"]])) {
    # Older readers must not silently apply the upper-category tie rule.
    bundle$format_version <- 4L
    bundle$rating_endpoints <- range(.mfrm_rating_values(encoding))
    bundle$direction <- .mfrm_direction(fit$direction, bundle$rating_endpoints, NULL, NULL)
  }
  bundle$sha256 <- .mfrm_sha256(bundle)
  structure(bundle, class = "mfrm_calibration_bundle")
}

.mfrm_label_scores <- function(scores, bundle, cuts) {
  if (!is.null(cuts))
    scores$Category <- .mfrm_score_category(scores, cuts, lower = .mfrm_lower_pass(bundle))
  if (!is.null(bundle[["direction"]])) {
    attr(scores, "direction") <- bundle$direction
    attr(scores, "rating_endpoints") <- bundle$rating_endpoints
  }
  scores
}

#' @rdname mfrm_calibration_bundle
#' @order 3
#' @param object A calibration bundle.
#' @param type Scoring method. Defaults to `"wle"` for `mfrm_fit` bundles and
#'   `"eap"` for `mfrm_testlet` bundles.
#' @param ... Additional arguments are rejected.
#' @return `predict(bundle, newdata)` returns the score table from `score_mfrm_bundle()`.
#' @export
predict.mfrm_calibration_bundle <- function(object, newdata, type = NULL, ...) {
  rlang::check_dots_empty()
  is_testlet <- inherits(object, "mfrm_calibration_bundle") &&
    is.list(object$parameters) && identical(object$parameters$fit_class, "mfrm_testlet")
  if (is.null(type)) type <- if (is_testlet) "eap" else "wle"
  if (is_testlet && !identical(type, "eap"))
    stop("Choose type = 'eap' for fixed-calibration testlet scoring.", call. = FALSE)
  if (!is_testlet && !identical(type, "wle"))
    stop("Choose type = 'wle' for fixed-calibration scoring.", call. = FALSE)
  score_mfrm_bundle(object, newdata)$scores
}

#' @rdname mfrm_calibration_bundle
#' @order 2
#' @export
score_mfrm_bundle <- function(bundle, newdata, leave_one_out = NULL, cut_scores = NULL) {
  if (!inherits(bundle, "mfrm_calibration_bundle"))
    stop("Supply a supported mfrmr calibration bundle.", call. = FALSE)
  if (identical(bundle$format_version, 1L))
    stop("This calibration bundle uses format_version 1 without scale-identification metadata. Recreate it with fit_mfrm() and mfrm_calibration_bundle().", call. = FALSE)
  if (!(identical(bundle$format_version, 2L) || identical(bundle$format_version, 3L) ||
        identical(bundle$format_version, 4L)) ||
      !is.list(bundle$parameters$scale_status))
    stop("Supply a supported mfrmr calibration bundle.", call. = FALSE)
  if (!identical(bundle$sha256, .mfrm_sha256(unclass(bundle)[names(bundle) != "sha256"])))
    stop("Calibration bundle SHA-256 mismatch.", call. = FALSE)
  if (identical(bundle$format_version, 4L) &&
      (is.null(bundle[["direction"]]) || length(bundle[["rating_endpoints"]]) != 2L))
    stop("Recreate this bundle with its original scale labels.", call. = FALSE)
  if (!is.null(cut_scores)) .mfrm_lower_pass(bundle)
  if (identical(bundle$parameters$fit_class, "mfrm_testlet"))
    return(.score_testlet_bundle(bundle, newdata, leave_one_out = leave_one_out, cut_scores = cut_scores))
  .mfrm_reject_offset(bundle$specification$population_formula, "saved `population_formula`")
  for (f in bundle$specification$facet_formulas)
    .mfrm_reject_offset(f, "saved `facet_formulas`")
  parameters <- bundle$parameters
  if (identical(unname(bundle$manifest["estimator"]), "CML") &&
      isTRUE(bundle[["selection_review"]] %||% TRUE)) message(.mfrm_selection_note)
  # Read fit-time reviews from the verified manifest, including older bundles.
  reasons <- unname(bundle$manifest["calibration_readiness_reasons"])
  parameters$calibration_repeat_review <- grepl("repeated_rating_cells_require_review", reasons, fixed = TRUE)
  parameters$calibration_weight_review <- grepl(.mfrm_weight_review, reasons, fixed = TRUE)
  enc <- parameters$encoding
  if (!is.null(leave_one_out) && (!is.character(leave_one_out) || length(leave_one_out) != 1L ||
      !is.null(dim(leave_one_out)) || !leave_one_out %in% enc$base_facets))
    stop("Supply one calibrated facet name in `leave_one_out`.", call. = FALSE)
  cut_scores <- mfrm_validate_cut_scores(cut_scores)
  columns <- c(enc$person_col, enc$base_facets, enc$score_col, enc$weight_col)
  if (!is.data.frame(newdata) || !nrow(newdata))
    stop("Supply a nonempty ratings data frame.", call. = FALSE)
  missing <- setdiff(columns, names(newdata))
  if (length(missing)) stop("Missing scoring column(s): ", paste(missing, collapse = ", "), ".", call. = FALSE)
  if (anyDuplicated(names(newdata)[names(newdata) %in% columns]))
    stop("Scoring column names must be unique.", call. = FALSE)
  batch <- .mfrm_wle_batch(parameters, newdata)
  input <- batch$input
  events <- .mfrm_row_events(newdata, batch$recoded, input, c(enc$person_col, enc$base_facets),
                             enc$score_col, enc$weight_col, enc$repeated_ratings)
  keep <- input$keep
  retained <- batch$retained
  scores <- batch$scores
  scores <- .mfrm_label_scores(scores, bundle, cut_scores)
  runtime <- .mfrm_runtime()
  manifest <- c(bundle_version = bundle$version, bundle_sha256 = bundle$sha256, bundle$manifest,
    scoring_mfrmr = unname(runtime["mfrmr"]), scoring_R = unname(runtime["R"]),
    scoring_method = "WLE", scoring_SE = if (is.null(parameters$person_record_hold))
      "Conditional on fixed calibration" else "Withheld after rating record review",
    scoring_input_rows = nrow(newdata), scoring_retained_rows = sum(keep),
    scoring_input_sha256 = .mfrm_rating_hash(newdata, enc),
    scoring_retained_sha256 = .mfrm_retained_hash(retained, enc, input$score[keep], input$weights[keep]),
    scores_sha256 = .mfrm_sha256(scores))
  if (!is.null(parameters$person_record_hold))
    manifest <- c(manifest, scoring_person_record_hold = parameters$person_record_hold)
  if (parameters$calibration_weight_review || any(input$weights[keep] != 1))
    manifest <- c(manifest, scoring_weight_review = "point_only")
  result <- list(scores = scores, manifest = manifest, row_events = events)
  if (!is.null(cut_scores) || !is.null(leave_one_out)) {
    checks <- list(cut_scores = cut_scores, leave_one_out = leave_one_out)
    if (!is.null(cut_scores)) checks$cut_unit <- "logit"
    if (!is.null(leave_one_out)) {
      checks <- c(checks, .mfrm_score_deletions(parameters, retained, batch$rows, scores, leave_one_out, cut_scores))
    }
    result$manifest <- c(manifest, decision_sha256 = .mfrm_sha256(checks))
    result <- c(result, checks)
  }
  structure(result, class = "mfrm_scoring_batch")
}

.mfrm_score_category <- function(scores, cuts, lower = FALSE) {
  category <- .mfrm_point_category(scores$Estimate, cuts, lower = lower)
  category[!is.finite(scores$Estimate) | !scores$Status %in% "converged"] <- NA_integer_
  category
}

.mfrm_score_deletions <- function(parameters, retained, rows, scores, facet, cuts) {
  rescore <- function(keep, base) {
    after <- base[c("Person", "Estimate", "SE", "Status")]
    after$Estimate[] <- after$SE[] <- NA_real_
    after$Status[] <- "no_usable_ratings"
    if (any(keep)) {
      pars <- lapply(rows, function(x) x[keep])
      reduced <- .mfrm_fixed_wle(parameters, retained[keep, , drop = FALSE], pars, warn = FALSE)
      after[match(reduced$Person, base$Person), ] <- reduced
    }
    after
  }
  .mfrm_deletion_influence(retained, parameters$encoding$person_col, scores, facet, cuts, rescore)
}

.mfrm_deletion_influence <- function(retained, person_col, scores, facet, cuts, rescore) {
  person <- match(as.character(retained[[person_col]]), scores$Person)
  level <- as.character(retained[[facet]])
  levels <- unique(level)
  # Only people exposed to the omitted level need rescoring.
  check <- function(omit) {
    removed <- level == omit
    count <- tabulate(person[removed], nbins = nrow(scores))
    affected <- which(count > 0L)
    keep <- !removed & person %in% affected
    base <- scores[affected, , drop = FALSE]
    after <- rescore(keep, base)
    valid <- base$Status %in% "converged" & after$Status %in% "converged" &
      is.finite(base$Estimate) & is.finite(after$Estimate)
    d <- data.frame(Facet = rep(unname(facet), nrow(base)), Level = rep(omit, nrow(base)),
      Person = base$Person, RemovedRows = count[affected], BaselineEstimate = base$Estimate,
      Estimate = after$Estimate, Change = after$Estimate - base$Estimate,
      BaselineSE = base$SE, SE = after$SE, BaselineStatus = base$Status, Status = after$Status,
      Comparable = valid, row.names = NULL)
    d$Change[!valid] <- NA_real_
    s <- data.frame(Facet = unname(facet), Level = omit, Affected = nrow(d),
      Comparable = sum(valid), Unavailable = sum(!valid),
      MeanAbsChange = if (any(valid)) mean(abs(d$Change[valid])) else NA_real_,
      MaxAbsChange = if (any(valid)) max(abs(d$Change[valid])) else NA_real_)
    if (!is.null(cuts)) {
      d$BaselineCategory <- base$Category
      d$Category <- .mfrm_score_category(after, cuts,
        lower = identical(attr(scores, "direction", exact = TRUE)$decision, "lower"))
      d$DecisionChanged <- d$Category != d$BaselineCategory
      s$Higher <- sum(d$Category[valid] > d$BaselineCategory[valid])
      s$Lower <- sum(d$Category[valid] < d$BaselineCategory[valid])
      s$Changed <- s$Higher + s$Lower
    }
    list(detail = d, summary = s)
  }
  if (!length(levels)) {
    empty <- check(NA_character_)
    return(list(influence = empty$detail, influence_summary = empty$summary[0L, ]))
  }
  parts <- lapply(levels, check)
  list(influence = do.call(rbind, lapply(parts, "[[", "detail")),
       influence_summary = do.call(rbind, lapply(parts, "[[", "summary")))
}

.mfrm_manifest_table <- function(manifest) {
  if (length(manifest)) data.frame(Field = names(manifest), Value = unname(manifest))
}

.testlet_bundle_readiness <- function(fit) {
  bundle_readiness <- fit$readiness
  has_pos_pv <- is.finite(fit$person_variance) && as.double(fit$person_variance) > 0
  if (!has_pos_pv) {
    bundle_readiness$ready <- FALSE
    bundle_readiness$status <- "review_required"
    bundle_readiness$reason_codes <- unique(c(bundle_readiness$reason_codes, "person_variance_zero_for_eap_scoring"))
  }
  bundle_readiness
}

.testlet_scoring_parameters <- function(fit) {
  pr <- fit$prep
  meta_keys <- c("person_col", "testlet_cols", "facets", "score_col", "weight_col",
                 "model", "step_facet", "slope_facet", "slope_type", "step_owners",
                 "score_levels", "rating_min", "rating_max", "K", "facet_levels",
                 "facet_signs", "interaction_meta", "interaction_policy", "has_t2",
                 "repeated_ratings")
  prep_meta <- pr[intersect(meta_keys, names(pr))]
  prep_meta$rating_levels <- pr$rating_levels
  bundle_readiness <- .testlet_bundle_readiness(fit)
  list(
    fit_class = "mfrm_testlet",
    model = fit$model,
    method = fit$method,
    step_facet = fit$step_facet,
    slope_facet = fit$slope_facet,
    slope_type = fit$slope_type,
    testlet = fit$testlet,
    prep = prep_meta,
    facets = if (is.data.frame(fit$facets) && nrow(fit$facets) > 0L)
      fit$facets[c("Facet", "Level", "Estimate")] else NULL,
    interactions = if (is.data.frame(fit$interactions) && nrow(fit$interactions) > 0L)
      fit$interactions[c("Interaction", "Cell", "Estimate")] else NULL,
    slopes = if (is.data.frame(fit$slopes) && nrow(fit$slopes) > 0L)
      fit$slopes[c("Facet", "Level", "Estimate", "LogEstimate")] else NULL,
    step_mat = fit$step_mat,
    population_mean = as.double(fit$population_mean),
    person_variance = as.double(fit$person_variance),
    testlet_variance = fit$testlet_variance,
    quadrature = fit$quadrature,
    eval_quadrature = fit$eval_quadrature,
    readiness = bundle_readiness,
    scale_status = list(
      ready = isTRUE(bundle_readiness$ready),
      local = FALSE,
      boundary_status = bundle_readiness$status %||% "review_required",
      reason_codes = bundle_readiness$reason_codes %||% character(0)
    )
  )
}

.testlet_hash_columns <- function(data, cols) {
  .mfrm_sha256(stats::setNames(lapply(cols, function(key) {
    .mfrm_spec_value(data[[key]])
  }), cols))
}

.testlet_retained_hash <- function(data, id_cols, scores, weights) {
  .mfrm_sha256(list(
    ids = stats::setNames(lapply(id_cols, function(key) enc2utf8(as.character(data[[key]]))), id_cols),
    scores = as.double(round(scores)),
    weights = as.double(weights)
  ))
}

.testlet_calibration_provenance <- function(fit, data, spec_args) {
  pr <- fit$prep
  id_cols <- unique(c(pr$person_col, pr$testlet_cols, pr$facets))
  cols <- unique(c(id_cols, pr$score_col, pr$weight_col))
  specification <- lapply(spec_args, .mfrm_spec_value)
  q_ord <- function(x, nm) {
    val <- if (is.list(x)) x[[nm]] else if (!is.null(x) && nm %in% names(x)) unname(x[nm]) else NA_integer_
    if (is.list(val)) as.integer(val$order %||% length(val$nodes)) else as.integer(val)
  }
  effective_control <- list(
    quad_points = q_ord(fit$quadrature, "ability"),
    inner_quad_points = q_ord(fit$quadrature, "testlet1"),
    leaf_quad_points = q_ord(fit$quadrature, "testlet2"),
    eval_quad_points = q_ord(fit$eval_quadrature, "ability"),
    eval_inner_quad_points = q_ord(fit$eval_quadrature, "testlet1"),
    eval_leaf_quad_points = q_ord(fit$eval_quadrature, "testlet2"),
    fixed_spec = fit$fixed_spec
  )
  runtime <- .mfrm_runtime()
  readiness <- .testlet_bundle_readiness(fit)
  manifest <- c(
    calibration_mfrmr = unname(runtime["mfrmr"]),
    calibration_R = unname(runtime["R"]),
    model = fit$model,
    estimator = "MML_testlet",
    calibration_person_score = "EAP",
    calibration_readiness = readiness$status %||% "review_required",
    if (length(readiness$reason_codes))
      c(calibration_readiness_reasons = paste(readiness$reason_codes, collapse = "; ")),
    quad_points = effective_control$quad_points,
    inner_quad_points = effective_control$inner_quad_points,
    leaf_quad_points = effective_control$leaf_quad_points,
    calibration_input_rows = nrow(data),
    calibration_retained_rows = fit$n_obs,
    specification_sha256 = .mfrm_sha256(specification),
    actual_control_sha256 = .mfrm_sha256(effective_control),
    calibration_input_sha256 = .testlet_hash_columns(data, cols),
    calibration_retained_sha256 = .testlet_retained_hash(
      pr$retained_data, id_cols,
      as.numeric(pr$retained_data[[pr$score_col]]), pr$w_vec
    ),
    parameters_sha256 = .mfrm_sha256(.testlet_scoring_parameters(fit))
  )
  list(specification = specification, effective_control = effective_control, manifest = manifest)
}

.score_testlet_bundle <- function(bundle, newdata, leave_one_out = NULL, cut_scores = NULL) {
  parameters <- bundle$parameters
  pr <- parameters$prep
  id_cols <- unique(c(pr$person_col, pr$testlet_cols, pr$facets))
  allowed_loo <- unique(c(pr$testlet_cols, pr$facets))
  if (!is.null(leave_one_out) && (!is.character(leave_one_out) || length(leave_one_out) != 1L ||
      !is.null(dim(leave_one_out)) || !leave_one_out %in% allowed_loo))
    stop("Supply one calibrated facet or testlet column name in `leave_one_out`.", call. = FALSE)
  cut_scores <- mfrm_validate_cut_scores(cut_scores)
  columns <- unique(c(id_cols, pr$score_col, pr$weight_col))
  if (!is.data.frame(newdata) || !nrow(newdata))
    stop("Supply a nonempty ratings data frame.", call. = FALSE)
  missing_cols <- setdiff(columns, names(newdata))
  if (length(missing_cols))
    stop("Missing scoring column(s): ", paste(missing_cols, collapse = ", "), ".", call. = FALSE)
  if (anyDuplicated(names(newdata)[names(newdata) %in% columns]))
    stop("Scoring column names must be unique.", call. = FALSE)
  facet_ids <- unique(c(pr$testlet_cols, pr$facets))
  recoded <- .mfrm_recode_fit_input(newdata, pr$person_col, facet_ids, pr$score_col, NULL)
  input <- .mfrm_ingest_ratings(recoded, pr$person_col, facet_ids, pr$score_col, pr$weight_col,
                                 rating_levels = pr$rating_levels)
  events <- .mfrm_row_events(newdata, recoded, input, id_cols,
                             pr$score_col, pr$weight_col, pr$repeated_ratings %||% "review")
  keep <- input$keep
  retained <- input$data[keep, , drop = FALSE]
  persons <- .mfrm_sort_levels(input$data[[pr$person_col]])
  w_kept <- input$weights[keep]
  if (any(keep)) {
    raw_y <- input$score[keep]
    if (any(!is.finite(raw_y)) || any(abs(raw_y - round(raw_y)) > 1e-8))
      stop("`newdata` scores must be finite integer-valued categories.", call. = FALSE)
    if (any(!is.finite(w_kept) | w_kept <= 0))
      stop("Observation weights in scoring data must be finite and positive.", call. = FALSE)
    if (any(w_kept != 1))
      stop("Testlet bundle scoring requires unit weights on retained ratings.", call. = FALSE)
    retained[[pr$score_col]] <- as.integer(round(raw_y))
  }
  scores <- .testlet_person_scores(parameters, retained, persons, w_kept)[c("Person", "Estimate", "SE", "Status")]
  scores <- .mfrm_label_scores(scores, bundle, cut_scores)
  runtime <- .mfrm_runtime()
  manifest <- c(
    bundle_version = bundle$version,
    bundle_sha256 = bundle$sha256,
    bundle$manifest,
    scoring_mfrmr = unname(runtime["mfrmr"]),
    scoring_R = unname(runtime["R"]),
    scoring_method = "EAP",
    scoring_SE = if (is.null(parameters$readiness$person_record_hold))
      "Posterior SD conditional on fixed testlet calibration" else "Withheld after rating record review",
    scoring_input_rows = nrow(newdata),
    scoring_retained_rows = sum(keep),
    scoring_input_sha256 = .testlet_hash_columns(newdata, columns),
    scoring_retained_sha256 = .testlet_retained_hash(retained, id_cols,
      if (any(keep)) input$score[keep] else numeric(0),
      if (any(keep)) input$weights[keep] else numeric(0)),
    scores_sha256 = .mfrm_sha256(scores)
  )
  if (!is.null(parameters$readiness$person_record_hold))
    manifest <- c(manifest, scoring_person_record_hold = parameters$readiness$person_record_hold)
  result <- list(scores = scores, manifest = manifest, row_events = events)
  if (!is.null(cut_scores) || !is.null(leave_one_out)) {
    checks <- list(cut_scores = cut_scores, leave_one_out = leave_one_out)
    if (!is.null(cut_scores)) checks$cut_unit <- "logit"
    if (!is.null(leave_one_out)) {
      checks <- c(checks, .mfrm_testlet_score_deletions(parameters, retained,
        if (any(keep)) input$weights[keep] else numeric(0), scores, leave_one_out, cut_scores))
    }
    result$manifest <- c(manifest, decision_sha256 = .mfrm_sha256(checks))
    result <- c(result, checks)
  }
  structure(result, class = "mfrm_scoring_batch")
}

.mfrm_testlet_score_deletions <- function(parameters, retained, w_kept, scores, facet, cuts) {
  rescore <- function(keep, base) {
    .testlet_person_scores(parameters, retained[keep, , drop = FALSE],
                           base$Person, w_kept[keep], warn = FALSE)
  }
  .mfrm_deletion_influence(retained, parameters$prep$person_col, scores, facet, cuts, rescore)
}
