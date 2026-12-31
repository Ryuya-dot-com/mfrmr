#' Check how each fixed ability affects a facet comparison
#'
#' Does a comparison depend on one benchmark script? Supply a fit with
#' fixed abilities and named contrast weights. Each refit frees one ability
#' while keeping its ratings. Find the original row (`ReleasedID = NA`),
#' then check `Status` and compare `Change` in logits across the refits.
#'
#' @param fit An ordinary unpenalized RSM or PCM JML or MML calibration with
#'   fixed person or script abilities.
#' @param contrasts A named list of zero-sum contrast weights for one facet,
#'   as in [mfrm_contrasts()].
#' @param facet Name of the facet whose locations are compared.
#' @param level Confidence level for two-sided model-based Wald intervals.
#' @param tolerance Optional practical tolerance in logits. Supply a
#'   nonnegative half-width or lower and upper limits containing zero.
#' @return A data frame with one row per contrast in the original calibration
#'   (`ReleasedID = NA`), followed by one per contrast after each individual
#'   release. `Scenario` distinguishes `baseline` from `one_released`.
#'   `AnchorTheta` is the released benchmark's original logit value.
#'   `Change` is the estimate minus the original contrast, in logits. An
#'   unavailable estimate makes the corresponding change missing. `Status`
#'   gives the contrast-specific inference decision, and `Detail` records
#'   refit warnings or errors. `RetainedRows` counts ratings before any JML
#'   treatment of free persons with extreme totals.
#'   For MML, `SinglePerson` marks a contrast whose identification depends
#'   on one person in the current fit. Its model interval needs particular
#'   care. A missing flag means the check was not applied.
#' @details If a refit fails, inspect `Detail` and the remaining links between
#'   raters. A missing change cannot establish stability. If the practical
#'   decision changes, review the benchmark value and how its script was rated.
#'   The interval and any tolerance `Decision` concern the signed contrast
#'   (`Estimate`) in that calibration. No interval is computed for `Change`.
#'   Report the original fixed values, contrast weights, and any failed
#'   refits alongside the observed changes.
#'
#'   Each refit uses the same ratings, weights, threshold structure,
#'   facet constraints and estimation controls. Only one ability is freed at a
#'   time. All free parameters, including free thresholds, are re-estimated.
#'   Releasing the last benchmark may leave absolute locations unidentified
#'   while a relative contrast remains estimable. For MML calibrations with a
#'   free noncentered facet origin, releasing the last benchmark drops the
#'   redundant population intercept so relative contrasts remain identified.
#'   Each interval conditions on the remaining fixed values. The range over
#'   refits measures sensitivity.
#' @examples
#' d <- load_mfrmr_data("example_core")
#' # For illustration, fix two scripts at -1 and +1 logits.
#' a <- data.frame(Facet = "Person", Level = c("P001", "P002"), Anchor = c(-1, 1))
#' f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
#'               method = "MML", anchors = a)
#' w <- list(accuracy_content = c(Accuracy = 1, Content = -1))
#' # Compare Accuracy minus Content against an illustrative +/-0.30 logit band.
#' s <- mfrm_anchor_sensitivity(f, w, facet = "Criterion", tolerance = 0.30)
#' s[, c("Scenario", "ReleasedID", "Estimate", "Change", "Lower", "Upper", "Decision")]
#' # Here Accuracy stays harder. All three lower limits exceed 0.30 logits.
#' # Neither release changes the estimate by as much as 0.01 logits.
#' # The baseline has both benchmarks fixed. Every refit keeps both scripts.
#' base <- s$Scenario == "baseline"
#' stopifnot(sum(base) == 1L, sum(!base) == 2L, all(s$RetainedRows == nrow(d)),
#'           max(abs(s$Change - (s$Estimate - s$Estimate[base]))) < 1e-10)
#' @seealso [mfrm_contrasts()] for the original signed comparison,
#'   [anchor_to_baseline()] for linking a new cohort to selected facet levels.
#' @md
#' @export
mfrm_anchor_sensitivity <- function(fit, contrasts, facet = "Rater", level = 0.95, tolerance = NULL) {
  .mfrm_validate_fit(fit)
  if (!fit$method %in% c("JML", "MML") || !fit$model %in% c("RSM", "PCM") ||
      .mfrm_is_penalized(fit) || !is.null(fit$facets$MLEEstimate))
    stop("Supply an ordinary unpenalized RSM/PCM JML or MML fit with unshrunk facet estimates.", call. = FALSE)
  enc <- fit$encoding
  fixed <- which(is.finite(enc$person_anchor))
  if (!length(fixed)) stop("The fit has no fixed person or script abilities.", call. = FALSE)

  if (missing(facet)) .mfrm_contrast_target(fit, contrasts, "facet")
  estimate <- function(x) {
    tab <- mfrm_contrasts(x, contrasts, facet, level = level)$estimates
    tab[c("Facet", "Contrast", "Estimate", "SE", "Lower", "Upper", "Level", "Status",
          intersect("SinglePerson", names(tab)))]
  }
  baseline <- estimate(fit)
  make_rows <- function(tab, id, value, remaining, detail = NA_character_) {
    data.frame(ReleasedID = id, AnchorTheta = value, RemainingAnchors = remaining,
               RetainedRows = enc$n_obs, tab, Change = tab$Estimate - baseline$Estimate,
               Detail = detail, Scenario = if (is.na(id)) "baseline" else "one_released",
               row.names = NULL)
  }
  rows <- list(make_rows(baseline, NA_character_, NA_real_, length(fixed)))
  person_key <- if ("Person" %in% enc$base_facets) enc$person_col else "Person"
  applications <- enc$anchor_application$individual
  free_facet_origin <- any(vapply(which(enc$facet_noncenter == 1L), function(f) {
    if (!enc$has_custom_facet_map[f]) return(!any(enc$anchor_fixed[[f]] == 1L))
    B <- enc$custom_facet_B[[f]]
    ncol(B) > 0L && qr(cbind(B, 1))$rank == qr(B)$rank
  }, logical(1)))
  for (p in fixed) {
    id <- enc$person_levels[p]
    design <- enc
    design$person_anchor[p] <- NA_real_
    if (length(fixed) == 1L) design$person_anchor <- NULL
    messages <- character()
    if (identical(fit$method, "MML")) {
      design$all_persons_anchored <- FALSE
      if (isTRUE(enc$all_persons_anchored)) {
        messages <- c(messages, sprintf(
          "Released person integrated under fixed N(0, %s^2) prior because all persons were anchored.",
          format(design$fixed_sigma, trim = TRUE)
        ))
      }
      if (length(fixed) == 1L && free_facet_origin && identical(design$pop_mode, 1L) &&
          "(Intercept)" %in% design$pop_col_names) {
        keep_c <- design$pop_col_names != "(Intercept)"
        design$pop_X_mat <- design$pop_X_mat[, keep_c, drop = FALSE]
        design$pop_col_names <- design$pop_col_names[keep_c]
        if (isTRUE(design$fix_pop_sd) && !ncol(design$pop_X_mat)) {
          design$pop_mode <- 0L
        }
      }
    }
    released <- applications$Facet == person_key & applications$Level == id
    design$anchor_application$individual <- applications[!released, , drop = FALSE]
    tab <- tryCatch(withCallingHandlers({
      if (identical(fit$method, "MML")) {
        rnk <- .mfrm_population_location_rank(design)
        if (!is.null(rnk) && rnk$rank < rnk$columns) {
          stop("The MML population and facet location design is rank-deficient after releasing '",
               id, "'.", call. = FALSE)
        }
      }
      refit <- .mfrm_refit_encoded(fit, design)
      estimate(refit)
    }, warning = function(w) {
      messages <<- c(messages, conditionMessage(w))
      invokeRestart("muffleWarning")
    }), error = function(e) {
      messages <<- c(messages, conditionMessage(e))
      failed <- baseline
      failed[c("Estimate", "SE", "Lower", "Upper")] <- NA_real_
      if ("SinglePerson" %in% names(failed)) failed$SinglePerson <- NA
      failed$Status <- "refit_error"
      failed
    })
    rows[[length(rows) + 1L]] <- make_rows(tab, id, enc$person_anchor[p], length(fixed) - 1L,
      if (length(messages)) paste(unique(messages), collapse = "\n") else NA_character_)
  }
  .mfrm_contrast_output(do.call(rbind, rows), tolerance)
}
