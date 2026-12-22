.mfrm_sha256 <- function(x) {
  digest::digest(x, algo = "sha256", serializeVersion = 2L)
}

.mfrm_runtime <- function() {
  c(mfrmr = as.character(getNamespaceVersion("mfrmr")), R = as.character(getRversion()))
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

.mfrm_scoring_scale_status <- function(fit) {
  fit <- .mfrm_refresh_steps(fit)
  enc <- fit$encoding
  lay <- fit$xi_layout
  exact <- .mfrm_ordinary_jml(fit)
  audit <- if (identical(fit$method, "JML")) .mfrm_current_boundary(fit) else fit$boundary_audit
  step_audit <- .mfrm_step_support_audit(fit)
  ready <- .mfrm_readiness(fit)
  non_blocking <- c("nonunit_observation_weights_inference_unvalidated",
                    "repeated_rating_cells_require_review")
  blocking <- setdiff(ready$reason_codes, non_blocking)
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
    flat_facets <- stats::setNames(lapply(seq_along(enc$base_facets), function(f) {
      cols <- lay$facet_start[f] + seq_len(lay$facet_len[f])
      m <- .mfrm_facet_basis(enc, f) %*% flat_xi[cols, , drop = FALSE]
      rownames(m) <- enc$facet_levels[[f]]
      m
    }), enc$base_facets)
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
    !any(c("optimizer_not_converged", "nonfinite_calibration", "unmatched_anchor", "factor_score_input") %in% scale_status$reason_codes)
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
  if (!is.null(enc$step_design)) {
    encoding$step_design <- enc$step_design
    encoding$step_design$group0 <- NULL
    encoding$facet_levels <- enc$facet_levels[enc$base_facets]
  }
  encoding$interaction_meta <- lapply(enc$interaction_meta, function(im) {
    im[c("name", "facet_a", "facet_b", "facet_idx")]
  })
  list(encoding = encoding, facets = fit$facets[c("Facet", "Level", "Estimate")],
       slopes = if (NROW(fit$slopes)) fit$slopes[c("Facet", "Level", "Estimate")],
       interactions = if (NROW(fit$interactions)) fit$interactions[c("Interaction", "Estimate")],
       step_cumulative = fit$step_cumulative,
       scale_status = .mfrm_scoring_scale_status(fit))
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

#' Freeze a calibration and score a new cohort
#'
#' Save a versioned calibration with `saveRDS()`, then use it to score people
#' assessed on the same rubric by calibrated facet levels. Each score report
#' identifies its calibration and incoming ratings by SHA-256.
#'
#' @param fit A single calibration from [fit_mfrm()] with fit-time provenance.
#' @param version A nonempty character label identifying this calibration,
#'   for example `"writing-2026-v1"`. Use a new label when recalibrating.
#' @param bundle A calibration bundle returned by `mfrm_calibration_bundle()`.
#' @param newdata Nonempty long-format data frame with the original person,
#'   facet, score and any designated weight column.
#' @param leave_one_out Optional name of a calibrated facet, such as `"Item"`
#'   or `"Rater"`. Omit each observed level in turn and rescore affected people.
#' @param cut_scores Optional strictly increasing finite WLE cut points in logits.
#'   Category 1 is below the first cut. Equality enters the higher category.
#' @details
#' For two-facet steps, the bundle stores the mapping of observed pairs.
#' Fixed scoring requires an observed pair on every retained row.
#'
#' The bundle contains the specification, frozen facet and interaction locations,
#'   slopes, cumulative steps and category bounds. Original calibration ratings
#'   and fitted person scores are omitted. Use the captured readiness status
#'   when deciding whether to adopt the calibration. Fits saved before provenance
#'   was recorded and fits returned by the simulation batch runner require a
#'   fresh [fit_mfrm()] call to create a bundle.
#'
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
#' Scoring applies the calibration's missing-code, identifier and weight rules.
#'   Each retained row must have known facet levels and a valid category for its
#'   step group. Scores and SEs use Warm's weighted likelihood with calibration
#'   fixed. SEs condition on the saved parameter values. Structural separation and
#'   non-identification states are stored in the bundle; persons whose incoming
#'   ratings cannot be placed on a finite identified common scale receive missing
#'   measures and SEs with the withholding reason in `Status`. Identified persons with
#'   no usable rows receive missing measures and status `no_usable_ratings`.
#'   The score fingerprint uses unrounded estimates, SEs and status. Software
#'   or platform differences can change floating-point results slightly.
#'
#' @return `mfrm_calibration_bundle()` returns a list with a format version,
#'   calibration label, SHA-256, specification, actual solver controls, manifest and scoring
#'   parameters. `score_mfrm_bundle()` checks bundle integrity and returns
#'   `scores` (Person, Estimate, SE and Status), `manifest` (a named character
#'   vector) and `row_events` keyed to one-based incoming row numbers.
#'   With `cut_scores`, `scores$Category` uses unrounded converged estimates.
#'   With `leave_one_out`, `influence` compares each exposed person's WLE
#'   and conditional SE before and after removing all retained rows for a level.
#'   `Change` is the reduced estimate minus the original. When cuts are supplied,
#'   `DecisionChanged` compares ordered categories. If either score is unavailable
#'   the comparison is missing. `influence_summary` counts affected, comparable
#'   and unavailable people by omitted level. Absolute changes and movement
#'   counts use comparable pairs. A person can contribute to multiple levels.
#'   These are sensitivity checks with the original calibration held fixed.
#'   A change alone does not establish a scoring error or justify exclusion.
#'   Pass this result to [render_mfrm_report()] for Markdown, HTML or Word.
#' @examples
#' ratings <- load_mfrmr_data("example_core")
#' incoming <- ratings$Person %in% c("P001", "P002")
#' fit <- fit_mfrm(ratings[!incoming, ], "Person", c("Rater", "Criterion"), "Score")
#' bundle <- mfrm_calibration_bundle(fit, "writing-v1")
#' path <- tempfile(fileext = ".rds")
#' saveRDS(bundle, path)
#' batch <- score_mfrm_bundle(readRDS(path), ratings[incoming, ])
#' batch$scores
#' review <- score_mfrm_bundle(bundle, ratings[incoming, ], leave_one_out = "Rater", cut_scores = 0)
#' review$influence_summary
#' render_mfrm_report(review)
#' unlink(path)
#' @export
mfrm_calibration_bundle <- function(fit, version) {
  .mfrm_validate_fit(fit)
  if (!is.character(version) || length(version) != 1L || is.na(version) || !nzchar(trimws(version)))
    stop("Supply a nonempty calibration version label.", call. = FALSE)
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
  bundle <- c(list(format_version = 2L, version = unname(enc2utf8(version))), provenance,
              list(parameters = parameters))
  bundle$sha256 <- .mfrm_sha256(bundle)
  structure(bundle, class = "mfrm_calibration_bundle")
}

#' @rdname mfrm_calibration_bundle
#' @param object A calibration bundle.
#' @param type Scoring method. The bundle supports `"wle"`.
#' @param ... Additional arguments are rejected.
#' @return `predict(bundle, newdata)` returns the score table from `score_mfrm_bundle()`.
#' @export
predict.mfrm_calibration_bundle <- function(object, newdata, type = "wle", ...) {
  rlang::check_dots_empty()
  if (!identical(type, "wle")) stop("Choose type = 'wle' for fixed-calibration scoring.", call. = FALSE)
  score_mfrm_bundle(object, newdata)$scores
}

#' @rdname mfrm_calibration_bundle
#' @export
score_mfrm_bundle <- function(bundle, newdata, leave_one_out = NULL, cut_scores = NULL) {
  if (!inherits(bundle, "mfrm_calibration_bundle"))
    stop("Supply a supported mfrmr calibration bundle.", call. = FALSE)
  if (identical(bundle$format_version, 1L))
    stop("This calibration bundle uses format_version 1 without scale-identification metadata. Recreate it with fit_mfrm() and mfrm_calibration_bundle().", call. = FALSE)
  if (!identical(bundle$format_version, 2L) || !is.list(bundle$parameters$scale_status))
    stop("Supply a supported mfrmr calibration bundle.", call. = FALSE)
  if (!identical(bundle$sha256, .mfrm_sha256(unclass(bundle)[names(bundle) != "sha256"])))
    stop("Calibration bundle SHA-256 mismatch.", call. = FALSE)
  parameters <- bundle$parameters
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
  recoded <- .mfrm_recode_fit_input(newdata, enc$person_col, enc$base_facets, enc$score_col, enc$missing_codes)
  input <- .mfrm_ingest_ratings(recoded, enc$person_col, enc$base_facets, enc$score_col, enc$weight_col)
  events <- .mfrm_row_events(newdata, recoded, input, c(enc$person_col, enc$base_facets),
                             enc$score_col, enc$weight_col, enc$repeated_ratings)
  keep <- input$keep
  retained <- input$data[keep, , drop = FALSE]
  persons <- .mfrm_sort_levels(input$data[[enc$person_col]])
  scores <- data.frame(Person = persons, Estimate = rep(NA_real_, length(persons)),
                       SE = rep(NA_real_, length(persons)), Status = rep("no_usable_ratings", length(persons)))
  rows <- NULL
  if (any(keep)) {
    rows <- .mfrm_newdata_parameters(parameters, retained)
    scored <- .mfrm_fixed_wle(parameters, retained, rows, which(keep))
    scores[match(scored$Person, persons), ] <- scored
  }
  if (!is.null(cut_scores)) scores$Category <- .mfrm_score_category(scores, cut_scores)
  runtime <- .mfrm_runtime()
  manifest <- c(bundle_version = bundle$version, bundle_sha256 = bundle$sha256, bundle$manifest,
    scoring_mfrmr = unname(runtime["mfrmr"]), scoring_R = unname(runtime["R"]),
    scoring_method = "WLE", scoring_SE = "Conditional on fixed calibration",
    scoring_input_rows = nrow(newdata), scoring_retained_rows = sum(keep),
    scoring_input_sha256 = .mfrm_rating_hash(newdata, enc),
    scoring_retained_sha256 = .mfrm_retained_hash(retained, enc, input$score[keep], input$weights[keep]),
    scores_sha256 = .mfrm_sha256(scores))
  result <- list(scores = scores, manifest = manifest, row_events = events)
  if (!is.null(cut_scores) || !is.null(leave_one_out)) {
    checks <- list(cut_scores = cut_scores, leave_one_out = leave_one_out)
    if (!is.null(leave_one_out)) {
      checks <- c(checks, .mfrm_score_deletions(parameters, retained, rows, scores, leave_one_out, cut_scores))
    }
    result$manifest <- c(manifest, decision_sha256 = .mfrm_sha256(checks))
    result <- c(result, checks)
  }
  structure(result, class = "mfrm_scoring_batch")
}

.mfrm_score_category <- function(scores, cuts) {
  category <- findInterval(scores$Estimate, cuts) + 1L
  category[!is.finite(scores$Estimate) | !scores$Status %in% "converged"] <- NA_integer_
  category
}

.mfrm_score_deletions <- function(parameters, retained, rows, scores, facet, cuts) {
  person <- match(as.character(retained[[parameters$encoding$person_col]]), scores$Person)
  level <- as.character(retained[[facet]])
  levels <- unique(level)
  # Only people exposed to the omitted level need rescoring.
  check <- function(omit) {
    removed <- level == omit
    count <- tabulate(person[removed], nbins = nrow(scores))
    affected <- which(count > 0L)
    keep <- !removed & person %in% affected
    base <- scores[affected, , drop = FALSE]
    after <- base[c("Person", "Estimate", "SE", "Status")]
    after$Estimate[] <- after$SE[] <- NA_real_
    after$Status[] <- "no_usable_ratings"
    if (any(keep)) {
      pars <- lapply(rows, function(x) x[keep])
      reduced <- .mfrm_fixed_wle(parameters, retained[keep, , drop = FALSE], pars)
      after[match(reduced$Person, base$Person), ] <- reduced
    }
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
      d$Category <- .mfrm_score_category(after, cuts)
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
