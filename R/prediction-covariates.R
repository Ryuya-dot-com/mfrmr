# model.frame() can otherwise find a missing variable in the formula environment.
.mfrm_require_covariates <- function(terms, data, label) {
  vars <- all.vars(terms)
  .mfrm_check_columns(data, vars)
  missing <- setdiff(vars, names(data))
  if (length(missing)) stop(label, " is missing covariate column(s) required by the model: ",
    paste(missing, collapse = ", "), ".", call. = FALSE)
}

.mfrm_population_matrix <- function(enc, data) {
  mf <- stats::model.frame(enc$pop_terms, data = data,
    xlev = enc$pop_xlevels, na.action = stats::na.pass)
  mm <- stats::model.matrix(enc$pop_terms, data = mf, contrasts.arg = enc$pop_contrasts)
  mm[, enc$pop_col_names, drop = FALSE]
}

# Predict once per unseen ID. Keep the design rows for the delta-method SE.
.mfrm_predict_population <- function(object, ids, rows, person_data, reference) {
  enc <- object$encoding
  if (enc$pop_mode != 1L || !length(enc$pop_col_names))
    return(list(theta = rep(0, length(rows)), design = NULL))
  people <- unique(ids[rows])
  idx <- match(ids[rows], people)
  vars <- all.vars(enc$pop_terms)
  X <- matrix(NA_real_, length(people), length(enc$pop_col_names),
    dimnames = list(NULL, enc$pop_col_names))
  if (!length(vars) && identical(enc$pop_col_names, "(Intercept)")) {
    X[,] <- 1
  } else {
    if (!length(vars)) stop("Missing population terms. Refit before predicting new persons.", call. = FALSE)
    key <- enc$person_id
    at <- rep(NA_integer_, length(people))
    if (!is.null(person_data)) {
      if (!is.data.frame(person_data) || !key %in% names(person_data))
        stop("`person_data` must contain person ID column '", key, "'.", call. = FALSE)
      .mfrm_check_columns(person_data, c(key, vars))
      at <- match(people, .mfrm_unique_covariate_ids(person_data[[key]], "`person_data`"))
    }
    absent <- is.na(at)
    if (!is.null(reference)) {
      .mfrm_require_covariates(enc$pop_terms, reference, "`population_reference`")
      ref <- .mfrm_population_matrix(enc, reference)
      if (any(!is.finite(ref))) stop("`population_reference` must supply finite covariates.", call. = FALSE)
      if (any(absent)) X[absent, ] <- ref[rep(1L, sum(absent)), , drop = FALSE]
    }
    missing <- setdiff(vars, names(person_data))
    if (any(!absent) && !length(missing)) {
      use <- which(!absent)
      for (v in vars) {
        x <- person_data[[v]][at[use]]
        valid <- !is.na(x)
        if (is.numeric(x)) valid <- valid & is.finite(x)
        if (is.character(x) || is.factor(x)) valid <- valid & nzchar(trimws(as.character(x)))
        if (v %in% names(enc$pop_xlevels)) valid <- valid & x %in% enc$pop_xlevels[[v]]
        use <- use[valid]
      }
      # A transformed factor can still introduce a new level. Isolate it on error.
      design <- function(i) .mfrm_population_matrix(enc, person_data[at[i], , drop = FALSE])
      if (length(use)) X[use, ] <- tryCatch(design(use), error = function(e)
        do.call(rbind, lapply(use, function(i) tryCatch(design(i), error = function(e) X[i, , drop = FALSE]))))
    }
    bad <- rowSums(!is.finite(X)) > 0L
    if (any(bad)) {
      held <- rows[bad[idx]]
      reason <- ifelse(absent[bad], "missing person",
        if (length(missing)) "missing column" else "invalid value or unseen level")
      warning(warningCondition(paste0("No population covariates usable for ", sum(bad),
        " new person(s) (", paste(utils::head(people[bad], 5L), collapse = ", "),
        "). Predictions are NA. Check ", paste(vars, collapse = ", "), " in `person_data` (",
        paste(unique(reason), collapse = ", "), ")."),
        class = "mfrm_missing_covariates", rows = held, ids = people[bad], reasons = reason))
      X[bad, ] <- NA_real_
    }
  }
  design <- matrix(0, length(ids), ncol(X), dimnames = list(NULL, colnames(X)))
  design[rows, ] <- X[idx, , drop = FALSE]
  list(theta = as.numeric(X %*% object$population$coefficients)[idx], design = design)
}
