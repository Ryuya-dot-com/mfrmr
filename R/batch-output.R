# A row identifier is evidence about order, never a request to sort the design.
.mfrm_batch_design <- function(data, scores, rating_min, rating_max) {
  if (!is.null(rating_min)) .mfrm_validate_rating_bound(rating_min, "rating_min")
  if (!is.null(rating_max)) .mfrm_validate_rating_bound(rating_max, "rating_max")
  if (!is.null(rating_min) && !is.null(rating_max) && rating_min >= rating_max)
    stop("`rating_max` must exceed `rating_min`.", call. = FALSE)
  labels <- rownames(scores)
  if (!is.null(labels) && !identical(labels, rownames(data)) &&
      (setequal(labels, rownames(data)) ||
       (is.data.frame(data) && .row_names_info(data) > 0L && !identical(labels, as.character(seq_len(nrow(data)))))))
    stop("`score_matrix` row names disagree with the rating design. Align rows explicitly before fitting.", call. = FALSE)
}

# A rejected column must not extend the shared rubric of the other replicates.
# Unlisted owners have no local bounds. Keep the first offending input row.
.mfrm_batch_support_errors <- function(scores, design, keep, owner, support) {
  levels <- .mfrm_support_levels(support, is.null(owner))
  rows <- which(keep)
  ids <- if (is.null(owner)) rep("Common", length(rows)) else
    trimws(as.character(design[[owner]][rows]))
  idx <- match(ids, levels)
  lower <- support$Min[idx]
  upper <- support$Max[idx]
  vapply(seq_len(ncol(scores)), function(i) {
    y <- round(scores[, i])
    j <- which(y < lower | y > upper)[1L]
    if (is.na(j)) return(NA_character_)
    .mfrm_support_error(scores[j, i], rows[j], lower[j], upper[j], ids[j])
  }, character(1))
}

# Check each candidate on its own scale before its endpoints can affect
# other columns. A constant replicate needs the other columns' scale.
.mfrm_batch_span_errors <- function(scores, design, keep, valid, owner, support, lower, upper) {
  rows <- which(keep)
  errors <- rep(NA_character_, ncol(scores))
  covered <- if (!is.null(support) && !is.null(owner)) {
    trimws(as.character(design[[owner]][rows])) %in% .mfrm_support_levels(support, FALSE)
  }
  constant <- rep(FALSE, ncol(scores))
  for (i in which(valid)) {
    used <- !is.na(scores[, i])
    y <- round(scores[used, i])
    lo <- lower %||% min(y, as.double(support$Min))
    hi <- upper %||% max(y, as.double(support$Max))
    if (lo == hi && is.null(lower) && is.null(upper)) {
      constant[i] <- TRUE
      next
    }
    declared <- !is.null(support) && (is.null(owner) || all(covered[used]))
    errors[i] <- tryCatch({
      .mfrm_check_category_span(y, lo, hi,
        rmin_declared = !is.null(lower) || (declared && min(support$Min) <= min(y)),
        rmax_declared = !is.null(upper) || (declared && max(support$Max) >= max(y)),
        input_rows = rows[used], caller = "mfrm_batch_fit()")
      NA_character_
    }, error = conditionMessage)
  }
  varying <- valid & !constant & is.na(errors)
  if (any(constant) && any(varying)) {
    limits <- range(round(scores[, varying, drop = FALSE]), na.rm = TRUE)
    for (i in which(constant)) {
      used <- !is.na(scores[, i])
      y <- round(scores[used, i])
      errors[i] <- tryCatch({
        .mfrm_check_category_span(y, min(y, limits), max(y, limits),
                                  input_rows = rows[used], caller = "mfrm_batch_fit()")
        NA_character_
      }, error = conditionMessage)
    }
  }
  errors
}

# Positions are local to a call. User keys survive column permutations and splitting.
.mfrm_batch_keys <- function(n, input_names, replicate_id, FUN, return_fits, person_data = NULL) {
  if (!is.null(FUN) && !is.function(FUN)) stop("`FUN` must be a function or NULL.", call. = FALSE)
  if (!is.logical(return_fits) || length(return_fits) != 1L || is.na(return_fits))
    stop("`return_fits` must be TRUE or FALSE.", call. = FALSE)
  if (!is.null(FUN) && !return_fits)
    stop("Choose `FUN` for custom output or `return_fits = FALSE` for standard summaries.", call. = FALSE)
  individual <- is.list(person_data) && !is.data.frame(person_data)
  valid <- function(x) length(x) == n && !anyNA(x) && all(nzchar(trimws(x))) && !anyDuplicated(x)
  if (!is.null(replicate_id)) {
    if (!is.atomic(replicate_id) || !is.null(dim(replicate_id)) || !valid(as.character(replicate_id)))
      stop("Supply one unique, nonempty `replicate_id` per replicate.", call. = FALSE)
    id <- .mfrm_id_labels(replicate_id, "`replicate_id`")
    if (individual && !is.null(input_names) && !identical(input_names, id))
      stop("`replicate_id` conflicts with the rating names used to match `person_data`.", call. = FALSE)
  } else {
    id <- input_names
    if (!is.null(id) && !valid(id)) {
      if (individual) stop("Replicate names must be complete and unique to match `person_data`.", call. = FALSE)
      id <- NULL  # cbind() can generate partial or duplicate labels from expressions
    }
  }
  if (individual) {
    p <- names(person_data)
    if (length(person_data) != n || is.null(id) != is.null(p) ||
        (!is.null(p) && (!valid(p) || !setequal(p, id))))
      stop("Supply one `person_data` table per replicate. Use matching unique names on both inputs or leave both unnamed.",
           call. = FALSE)
    if (!identical(p, id)) {
      warning("Reordered `person_data` by replicate ID. Check earlier analyses that matched by position.", call. = FALSE)
      person_data <- person_data[match(id, p)]
    }
  }
  list(id = id, individual = individual, person_data = person_data)
}

.mfrm_batch_status <- function(f, i, id) {
  testlet <- inherits(f, "mfrm_testlet")
  enc <- if (testlet) f$prep else f$encoding
  err <- f$error %||% NA_character_
  failed <- !is.na(err) && nzchar(err)
  reasons <- f$readiness$reason_codes
  stage <- if (!failed) NA_character_ else if (any(reasons %in% c("invalid_replicate_score",
    "invalid_replicate_input"))) "input" else "estimation"
  quad <- if (testlet && isTRUE(f$checks$QuadratureVerified)) {
    if (isTRUE(f$checks$QuadratureStable)) "stable" else "unstable"
  } else if (!is.null(f[["person_quadrature_check"]])) {
    status <- f$person_quadrature_check$status
    if (identical(status, "stable_at_checked_orders")) "person_moments_stable" else status
  } else f$quadrature_check$status %||% "not_checked"
  data.frame(Replicate = i, ReplicateID = id %||% as.character(i),
    RetainedRows = as.integer(f$n_obs %||% enc$n_obs %||% NA_integer_),
    OmittedRows = if (is.null(enc)) NA_integer_ else if (testlet) as.integer(enc$input_rows - f$n_obs) else length(enc$omitted_rows),
    RepeatedRows = if (is.null(enc)) NA_integer_ else length(enc$duplicate_rows),
    Converged = isTRUE(f$converged), Iterations = as.integer(f$iterations %||% NA_integer_),
    LogLik = as.numeric(f$loglik %||% NA_real_),
    MaxAbsGrad = as.numeric(f$max_abs_grad %||% f$checks$MaxProjectedGradient %||% NA_real_),
    InferenceReady = !failed && isTRUE(f$readiness$ready), QuadratureStatus = quad,
    Reason = if (length(reasons)) paste(reasons, collapse = ",") else NA_character_,
    Error = err, FailedStage = stage, CallbackError = NA_character_, stringsAsFactors = FALSE)
}

# Testlets can discard the full fit immediately after reduction.
.mfrm_batch_reduce <- function(f, i, id, FUN, return_fits, record) {
  status <- if (record || !is.null(id) || !return_fits || (!is.null(FUN) && !inherits(f, "mfrm_testlet")))
    .mfrm_batch_status(f, i, id)
  value <- if (is.null(FUN)) {
    if (return_fits) f
  } else if (record) {
    tryCatch(FUN(f), error = function(e) {
      status$CallbackError <<- conditionMessage(e)
      if (is.na(status$FailedStage)) status$FailedStage <<- "callback"
      NULL
    })
  } else FUN(f)
  list(value = value, status = status)
}

.mfrm_batch_collect <- function(parts, ids, return_fits) {
  status <- if (!is.null(parts[[1L]]$status)) do.call(rbind, lapply(parts, `[[`, "status"))
  if (!is.null(status)) rownames(status) <- NULL
  if (!return_fits) return(status)
  out <- lapply(parts, `[[`, "value")
  names(out) <- ids
  if (!is.null(status)) attr(out, "status") <- status
  out
}
