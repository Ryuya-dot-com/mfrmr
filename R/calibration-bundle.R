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

.mfrm_scoring_parameters <- function(fit) {
  enc <- fit$encoding
  keys <- c("person_col", "base_facets", "score_col", "weight_col", "facet_signs",
            "facet_n_levels", "model_code", "n_cat", "rating_min", "rating_max",
            "step_facet", "step_owners", "step_cat_min", "step_cat_max",
            "slope_formula", "slope_facets", "missing_codes", "repeated_ratings")
  encoding <- enc[keys]
  encoding$interaction_meta <- lapply(enc$interaction_meta, function(im) {
    im[c("name", "facet_a", "facet_b", "facet_idx")]
  })
  list(encoding = encoding, facets = fit$facets[c("Facet", "Level", "Estimate")],
       slopes = if (NROW(fit$slopes)) fit$slopes[c("Facet", "Level", "Estimate")],
       interactions = if (NROW(fit$interactions)) fit$interactions[c("Interaction", "Estimate")],
       step_cumulative = fit$step_cumulative)
}

.mfrm_calibration_provenance <- function(fit, resolved) {
  enc <- fit$encoding
  specification <- lapply(resolved[setdiff(names(resolved), c("data", "person_data", "facet_data"))],
                          .mfrm_spec_value)
  covariate_design <- if (!is.null(resolved$person_data) || length(enc$explanatory_meta)) {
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
  manifest <- c(
    calibration_mfrmr = unname(runtime["mfrmr"]), calibration_R = unname(runtime["R"]),
    model = fit$model, estimator = fit$method, calibration_person_score = fit$score_method,
    calibration_readiness = fit$readiness$status,
    optimizer_maxit = fit$control$maxit, optimizer_reltol = fit$control$reltol,
    if (fit$method == "MML") c(integration = resolved$mml_integration,
      final_quad_points = fit$control$quad_points, population = fit$population$mode),
    calibration_input_rows = nrow(resolved$data), calibration_retained_rows = fit$n_obs,
    specification_sha256 = .mfrm_sha256(specification), actual_control_sha256 = .mfrm_sha256(effective_control),
    covariate_design_sha256 = covariate_design,
    calibration_input_sha256 = .mfrm_rating_hash(resolved$data, enc),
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
#' @details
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
#'   fixed. SEs condition on the saved parameter values. Identified persons with
#'   no usable rows receive missing measures and status `no_usable_ratings`.
#'   The score fingerprint uses unrounded estimates, SEs and status. Software
#'   or platform differences can change floating-point results slightly.
#'
#' @return `mfrm_calibration_bundle()` returns a list with a format version,
#'   calibration label, SHA-256, specification, actual solver controls, manifest and scoring
#'   parameters. `score_mfrm_bundle()` checks bundle integrity and returns
#'   `scores` (Person, Estimate, SE and Status), `manifest` (a named character
#'   vector) and `row_events` keyed to one-based incoming row numbers.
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
#' render_mfrm_report(batch)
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
  if (!identical(.mfrm_sha256(parameters), provenance$manifest[["parameters_sha256"]]) ||
      !identical(.mfrm_sha256(provenance$specification), provenance$manifest[["specification_sha256"]]) ||
      !identical(.mfrm_sha256(provenance$effective_control), provenance$manifest[["actual_control_sha256"]]))
    stop("Calibration parameters or specification have changed since fitting.", call. = FALSE)
  bundle <- c(list(format_version = 1L, version = unname(enc2utf8(version))), provenance,
              list(parameters = parameters))
  bundle$sha256 <- .mfrm_sha256(bundle)
  structure(bundle, class = "mfrm_calibration_bundle")
}

#' @rdname mfrm_calibration_bundle
#' @export
score_mfrm_bundle <- function(bundle, newdata) {
  if (!inherits(bundle, "mfrm_calibration_bundle") || !identical(bundle$format_version, 1L))
    stop("Supply a supported mfrmr calibration bundle.", call. = FALSE)
  if (!identical(bundle$sha256, .mfrm_sha256(unclass(bundle)[names(bundle) != "sha256"])))
    stop("Calibration bundle SHA-256 mismatch.", call. = FALSE)
  parameters <- bundle$parameters
  enc <- parameters$encoding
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
  if (any(keep)) {
    rows <- .mfrm_newdata_parameters(parameters, retained)
    scored <- .mfrm_fixed_wle(parameters, retained, rows, which(keep))
    scores[match(scored$Person, persons), ] <- scored
  }
  runtime <- .mfrm_runtime()
  manifest <- c(bundle_version = bundle$version, bundle_sha256 = bundle$sha256, bundle$manifest,
    scoring_mfrmr = unname(runtime["mfrmr"]), scoring_R = unname(runtime["R"]),
    scoring_method = "WLE", scoring_SE = "Conditional on fixed calibration",
    scoring_input_rows = nrow(newdata), scoring_retained_rows = sum(keep),
    scoring_input_sha256 = .mfrm_rating_hash(newdata, enc),
    scoring_retained_sha256 = .mfrm_retained_hash(retained, enc, input$score[keep], input$weights[keep]),
    scores_sha256 = .mfrm_sha256(scores))
  structure(list(scores = scores, manifest = manifest, row_events = events), class = "mfrm_scoring_batch")
}

.mfrm_manifest_table <- function(manifest) {
  if (length(manifest)) data.frame(Field = names(manifest), Value = unname(manifest))
}
