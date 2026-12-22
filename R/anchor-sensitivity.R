#' Sensitivity of facet contrasts to individual ability benchmarks
#'
#' @param fit An ordinary unpenalized RSM or PCM JML calibration with fixed
#'   person or script abilities.
#' @param contrasts A named list of zero-sum contrast weights for one facet,
#'   as in [mfrm_contrasts()].
#' @param facet Name of the facet whose locations are compared.
#' @param tolerance Optional practical tolerance in logits. Supply a nonnegative half-width or a lower and upper limit containing zero.
#' @param level Confidence level for two-sided model-based Wald intervals.
#' @return A data frame with one row per contrast in the original calibration
#'   (`ReleasedID = NA`), followed by one per contrast after each individual
#'   release. `AnchorTheta` is the released benchmark's original logit value.
#'   `Change` is the estimate minus the original contrast, in logits. An
#'   unavailable estimate makes the corresponding change missing. `Status`
#'   gives the contrast-specific inference decision, and `Detail` records
#'   refit warnings or errors. `RetainedRows` counts ratings before any JML
#'   treatment of free persons with extreme totals.
#' @details The tolerance applies to the signed facet contrast under each calibration.
#' The Change column is the shift from the baseline contrast. Each refit uses the same ratings, weights, threshold structure,
#'   facet constraints and estimation controls. Only one ability is freed at a
#'   time. All free parameters, including free thresholds, are re-estimated.
#'   Releasing the last benchmark may leave absolute locations unidentified
#'   while a relative contrast remains estimable. Each interval conditions on
#'   the remaining fixed values. The range over refits measures sensitivity.
#' @examples
#' d <- load_mfrmr_data("example_core")
#' a <- data.frame(Facet = "Person", Level = c("P001", "P002"), Anchor = c(-1, 1))
#' f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
#'               method = "JML", anchors = a)
#' w <- list(accuracy_content = c(Accuracy = 1, Content = -1))
#' mfrm_anchor_sensitivity(f, w, facet = "Criterion")
#' @seealso [fit_mfrm()], [mfrm_contrasts()], [anchor_to_baseline()]
#' @md
#' @export
mfrm_anchor_sensitivity <- function(fit, contrasts, facet = "Rater", level = 0.95, tolerance = NULL) {
  .mfrm_validate_fit(fit)
  if (!.mfrm_ordinary_jml(fit) || !is.null(fit$facets$MLEEstimate))
    stop("Supply an ordinary unpenalized RSM/PCM JML fit with unshrunk facet estimates.", call. = FALSE)
  enc <- fit$encoding
  fixed <- which(is.finite(enc$person_anchor))
  if (!length(fixed)) stop("The fit has no fixed person or script abilities.", call. = FALSE)

  if (missing(facet)) .mfrm_contrast_target(fit, contrasts, "facet")
  estimate <- function(x) {
    tab <- mfrm_contrasts(x, contrasts, facet, level = level)$estimates
    tab[c("Facet", "Contrast", "Estimate", "SE", "Lower", "Upper", "Level", "Status")]
  }
  baseline <- estimate(fit)
  make_rows <- function(tab, id, value, remaining, detail = NA_character_) {
    data.frame(ReleasedID = id, AnchorTheta = value, RemainingAnchors = remaining,
               RetainedRows = enc$n_obs, tab, Change = tab$Estimate - baseline$Estimate,
               Detail = detail, row.names = NULL)
  }
  rows <- list(make_rows(baseline, NA_character_, NA_real_, length(fixed)))
  person_key <- if ("Person" %in% enc$base_facets) enc$person_col else "Person"
  applications <- enc$anchor_application$individual
  for (p in fixed) {
    id <- enc$person_levels[p]
    design <- enc
    design$person_anchor[p] <- NA_real_
    if (length(fixed) == 1L) design$person_anchor <- NULL
    released <- applications$Facet == person_key & applications$Level == id
    design$anchor_application$individual <- applications[!released, , drop = FALSE]
    messages <- character()
    tab <- tryCatch(withCallingHandlers({
      raw <- mfrm_cpp_fast_fit_spec(design, fit$control)
      if (length(raw$error) && nzchar(raw$error)) stop(raw$error, call. = FALSE)
      refit <- .mfrm_format_result(design, raw, fit$method, fit$score_method,
                                   fit$control$xtreme, fit$control)
      estimate(refit)
    }, warning = function(w) {
      messages <<- c(messages, conditionMessage(w))
      invokeRestart("muffleWarning")
    }), error = function(e) {
      messages <<- c(messages, conditionMessage(e))
      failed <- baseline
      failed[c("Estimate", "SE", "Lower", "Upper")] <- NA_real_
      failed$Status <- "refit_error"
      failed
    })
    rows[[length(rows) + 1L]] <- make_rows(tab, id, enc$person_anchor[p], length(fixed) - 1L,
      if (length(messages)) paste(unique(messages), collapse = "\n") else NA_character_)
  }
  .mfrm_contrast_output(do.call(rbind, rows), tolerance)
}
