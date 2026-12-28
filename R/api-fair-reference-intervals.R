.mfrm_checked_reference_scores <- function(object, level) {
  fit <- object$reference_fit
  plan <- object$reference_plan
  if (is.null(plan)) stop("Supply an explicit reference_plan to fair_average_table().", call. = FALSE)
  plan <- mfrm_fair_reference_plan(fit, plan[setdiff(names(plan), "NormalizedWeight")])
  current <- mfrm_fair_reference_scores(fit, plan, level)
  saved <- object$reference_scores
  # An earlier table can contain estimates now withheld by the person checks.
  expected <- saved$Estimate
  if (is.null(saved[["InferenceReason"]])) expected[is.na(current$Estimate)] <- NA_real_
  if (!identical(current$Person, saved$Person) ||
      !isTRUE(all.equal(current$Estimate, expected, tolerance = 1e-10)))
    stop("The retained calibration or reference plan changed; recreate fair_average_table().", call. = FALSE)
  current
}

confint.mfrm_fair_average <- function(object, parm = NULL, level = 0.95, ...) {
  rlang::check_dots_empty()
  .mfrm_validate_interval_level(level)
  out <- .mfrm_checked_reference_scores(object, level)
  if (!is.null(parm)) {
    if (!is.character(parm) || anyNA(parm) || anyDuplicated(parm) || any(!parm %in% out$Person))
      stop("`parm` must select distinct known Person identifiers.", call. = FALSE)
    out <- out[match(parm, out$Person), , drop = FALSE]
  }
  out
}
