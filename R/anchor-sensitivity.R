































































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
