# The encoded design includes the actual transformed model matrices. Never
# evaluate saved formulas, or hash the changing environment of their caller.
.mfrm_refit_signature <- function(fit) {
  enc <- fit$encoding
  drop_env <- function(x) {
    if (inherits(x, "formula")) attr(x, ".Environment") <- NULL
    x
  }
  enc$pop_formula <- drop_env(enc$pop_formula)
  enc$pop_terms <- drop_env(enc$pop_terms)
  enc$explanatory_meta <- lapply(enc$explanatory_meta, function(x) {
    x$formula <- drop_env(x$formula)
    x$terms <- drop_env(x$terms)
    x
  })
  enc$retained_data <- .mfrm_rating_hash(enc$retained_data, enc)
  .mfrm_sha256(list(enc, fit$model, fit$method, fit$control,
                    .mfrm_spec_value(fit[["formula"]]), fit$provenance))
}

.mfrm_check_refit_design <- function(object) {
  signature <- object[["refit_signature"]]
  if (is.null(signature) || !identical(signature, .mfrm_refit_signature(object))) {
    stop(errorCondition(paste0("The saved refit design is missing or has changed. ",
      "Run fit_mfrm() on the original ratings and specification before refitting."),
      class = "mfrm_refit_unavailable"))
  }
}

update.mfrm_fit <- function(object, ..., control = list(), evaluate = TRUE) {
  .mfrm_validate_fit(object)
  .mfrm_check_refit_design(object)
  if (!is.logical(evaluate) || length(evaluate) != 1L || is.na(evaluate))
    stop("`evaluate` must be TRUE or FALSE.", call. = FALSE)
  allowed <- c("maxit", "reltol", if (object$method == "MML") c("quad_points", "mml_integration"))
  if (...length() || length(setdiff(names(control), allowed))) {
    stop("update() preserves the ratings, estimator and model. Use control = list(...) with ",
         paste(allowed, collapse = ", "), ". For other changes use fit_mfrm().", call. = FALSE)
  }
  control <- .mfrm_validate_control_list(control, "update()")
  spec <- object$provenance$specification
  spec[names(control)] <- control
  if ("mml_integration" %in% names(control) &&
      !(length(spec$mml_integration) == 1L && is.character(spec$mml_integration) &&
        spec$mml_integration %in% c("fixed", "adaptive", "auto")))
    stop("`mml_integration` must be one of 'fixed', 'adaptive' or 'auto'.", call. = FALSE)
  if (!evaluate) {
    call <- match.call()
    call[[1L]] <- quote(stats::update)
    call$evaluate <- NULL
    call$control <- control
    return(call)
  }

  # Only the presence of a regression or support declaration matters here.
  # Their actual designs, anchors, and row selection are already in .encoded.
  args <- c(list(.encoded = object$encoding, model = object$model, method = object$method,
                 population_formula = spec$population_formula,
                 category_support = spec$category_support), spec[.mfrm_fit_control_keys()])
  out <- do.call(.mfrm_estimate, args, quote = TRUE)
  if (!is.null(object[["formula"]])) out$formula <- object[["formula"]]
  out$provenance <- .mfrm_calibration_provenance(out, spec, object$provenance$manifest)
  out$refit_signature <- .mfrm_refit_signature(out)
  out
}
