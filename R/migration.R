.mfrm_facet_default_note <- function() {
  message('Workflow tables now include all facets. Use `component = "raters"` for the earlier rater screen or `component = "facets"` for all estimates.')
}

# Never infer the source version from a class or assign reader defaults
# to an earlier calibration.
.mfrm_interval_migration <- function(version) {
  if (identical(version, .mfrm_runtime()[["mfrmr"]])) return(NULL)
  v <- numeric_version(version, strict = FALSE)
  if (is.na(v) || v < "0.4.8")
    paste("Current tidy() uses ModelSE for both std.error and intervals by default.",
          "Earlier tables could pair ModelSE with RealSE intervals.",
          "Use se_type = 'real' to check that interval basis. Recover the original table for exact reproduction.")
}

.mfrm_selection_note <- paste(
  "Check whether first scores determined second readings or a fixed quota.",
  "Recover the original scores and assignment rule before reusing CML estimates.",
  "Ordinary CML can be biased under score-dependent selection.")

# Unequal exposure is a reason to ask for the rule, not evidence of a rule.
.mfrm_check_selection <- function(fit) {
  if (!identical(fit$method, "CML")) return(FALSE)
  enc <- fit$encoding
  sharing <- enc[["rating_records"]]$sharing
  (is.null(sharing) || identical(sharing, "unknown")) &&
    length(unique(tabulate(enc$person0 + 1L))) > 1L
}

.mfrm_missing_decision_rule <- paste(
  "Cutoff decisions withheld. The saved workflow lacks min_obs_for_decision.",
  "Run step_mfrm_diagnose() with the original cutoffs and minimum rating count.")

.tidymfrm_migration <- function(wf) {
  .mfrm_migration(wf$fit, wf$diagnostics %||% wf[["screen_migration"]])
}

.mfrm_migration <- function(fit, dg = NULL) {
  if (is.null(fit)) return(NULL)
  version <- .mfrm_calibration_version(fit)
  reader <- .mfrm_runtime()[["mfrmr"]]
  mml <- identical(fit$method, "MML")
  jml <- identical(fit$method, "JML")
  ctrl <- fit$control
  interval <- .mfrm_interval_migration(version)
  pending <- sum(.mfrm_person_quadrature_blocked(fit))
  selection <- .mfrm_check_selection(fit)
  incomplete <- identical(.mfrm_person_record_hold(fit), "rating_record_review_changed")
  review <- c(dg[["screen_reason"]],
              if (length(dg[["withheld_cuts"]])) .mfrm_missing_decision_rule,
              if (length(dg[["missing_screen_limits"]]))
                "The original screening limits are unavailable. Rerun step_mfrm_diagnose() with the original settings.",
              if (length(dg)) .tidymfrm_dff_migration_note(dg))
  unknown <- c(if (jml && is.null(ctrl[["xtreme"]])) "xtreme",
               if (mml && is.null(fit$population[["mode"]])) "population model",
               if (mml && is.null(ctrl[["quad_points"]])) "quadrature order",
               if (mml && is.null(ctrl[["adaptive_quad"]])) "quadrature rule")
  notes <- c(if (version != reader)
               sprintf("Calibration mfrmr %s, reader mfrmr %s. Reading the fit does not refit the ratings.", version, reader),
             interval, review,
             if (selection) .mfrm_selection_note,
             if (incomplete)
               "The saved rating records and their review disagree. Refit from the original ratings and rating_records.",
             if (pending)
               sprintf(paste("EAP precision unverified for %d persons. Refit the original ratings",
                             "with automatic integration or a verified higher order for these intervals."), pending),
             if (length(unknown))
               sprintf("Missing calibration settings: %s. Recover the specification before refitting the original ratings.",
                       paste(unknown, collapse = ", ")))
  list(calibration_version = version, reader_version = reader,
       action = if (length(unknown)) "recover_specification" else if (pending || incomplete) "refit" else
         if (length(review)) "rediagnose" else
         if (selection) "check_selection" else if (length(interval)) "check_intervals" else "read",
       notes = notes, method = fit$method, model = fit$model, scoring = fit$score_method,
       ratings = fit$n_obs, persons = fit$n_person,
       rating_min = if (is.null(fit$rating_levels)) fit$rating_min else min(fit$rating_levels),
       rating_max = if (is.null(fit$rating_levels)) fit$rating_max else max(fit$rating_levels),
       xtreme = if (jml) ctrl[["xtreme"]] %||% NA_real_,
       population = if (mml) fit$population[["mode"]] %||% NA_character_,
       population_sd = if (mml) fit$population[["sigma"]] %||% NA_real_,
       quad_points = if (mml) ctrl[["quad_points"]] %||% NA_integer_,
       adaptive_quad = if (mml) ctrl[["adaptive_quad"]] %||% NA,
       cut_scores = dg[["cut_scores"]] %||% dg[["withheld_cuts"]] %||% dg$decisions$CutFairM,
       min_obs_for_decision = dg[["min_obs_for_decision"]] %||% NA_integer_,
       dff_min_obs = unique(dg[["dff_eligibility"]][["MinObs"]]) %||% NA_integer_,
       dff_adjustment = dg[["dff_settings"]][["p_adjust"]] %||% NA_character_)
}

.mfrm_print_migration <- function(info) {
  if (length(info$notes)) cat(strwrap(info$notes, prefix = "  "), sep = "\n")
}
