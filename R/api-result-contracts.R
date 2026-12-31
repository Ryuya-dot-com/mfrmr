# The public class denotes the statistical result, independently of its implementation.
.mfrm_detect_legacy_fit_version <- function(x) {
  if (!is.list(x)) return(NULL)
  candidates <- list(
    x[["package_version"]],
    x[["version"]],
    if (is.list(x[["config"]]) && is.list(x[["config"]][["replay_inputs"]])) x[["config"]][["replay_inputs"]][["package_version"]],
    if (is.list(x[["config"]]) && is.list(x[["config"]][["optimizer_trace"]])) x[["config"]][["optimizer_trace"]][["package_version"]],
    if (is.list(x[["meta"]])) x[["meta"]][["PackageVersion"]],
    if (is.list(x[["provenance"]])) x[["provenance"]][["package_version"]],
    attr(x, "package_version", exact = TRUE),
    attr(x, "version", exact = TRUE)
  )
  for (v in candidates) {
    if (!is.null(v) && length(v) == 1L && !is.na(v)) {
      s <- trimws(as.character(v))
      if (nzchar(s)) return(s)
    }
  }
  if (is.list(x[["readiness"]])) {
    cv <- as.character(x[["readiness"]][["contract_version"]] %||% x[["readiness"]][["ReadinessContractVersion"]] %||% "")
    if (length(cv) == 1L && grepl("[0-9]+\\.[0-9]+\\.[0-9]+", cv)) {
      m <- regmatches(cv, regexpr("[0-9]+\\.[0-9]+\\.[0-9]+", cv))
      if (length(m) == 1L && nzchar(m)) return(m)
    }
  }
  if (is.list(x[["facets"]]) && !is.data.frame(x[["facets"]]) &&
      all(c("person", "others") %in% names(x[["facets"]]))) {
    return("< 0.3.2")
  }
  if (inherits(x, c("mfrm_fit", "mfrm", "mfrm_bundle", "mfrm_jml", "mfrm_mml"))) {
    return("< 0.4.0")
  }
  NULL
}

# Early schema-1 fits did not distinguish repeated cells from independent
# occasions. Only retained rows and original facets define a rating cell.
.mfrm_check_saved_repeats <- function(enc) {
  policy <- enc[["repeated_ratings"]]
  rows <- enc[["duplicate_rows"]]
  if (identical(policy, "independent") ||
      (identical(policy, "review") && !is.null(rows))) return(invisible(NULL))
  cols <- match(enc$base_facets, enc$facets)
  if (!length(cols) || anyNA(cols) || !is.matrix(enc$facet_mat0) ||
      max(cols) > ncol(enc$facet_mat0) || length(enc$person0) != nrow(enc$facet_mat0))
    stop("Cannot check repeated rating cells in this saved fit. Refit the original ratings.", call. = FALSE)
  if (length(rows) || anyDuplicated(cbind(enc$person0, enc$facet_mat0[, cols, drop = FALSE])))
    stop(errorCondition(paste("Repeated rating cells in this saved fit lack a verified repeat policy.",
      "Check the original occasions and refit with repeated_ratings = 'review'.",
      "Use 'independent' only for conditionally independent ratings."), class = "mfrm_refit_unavailable"))
}

.mfrm_validate_fit <- function(x) {
  if (inherits(x, "mfrm_drift")) stop("Ordinary time-invariant diagnostics do not apply to dynamic `mfrm_drift` fits. Use summary(), confint(), and plot() on the drift result.", call. = FALSE)
  if (inherits(x, "mfrm_testlet")) stop("This operation requires an additive `fit_mfrm()` calibration. For hierarchical `mfrm_testlet` fits, use summary(), coef(), vcov(), confint(), predict(), anova(), and mfrm_contrasts().", call. = FALSE)
  if (!inherits(x, "mfrm_fit") || !identical(x$schema_version, 1L) ||
      !is.data.frame(x$person) || !is.data.frame(x$facets) || !is.list(x$encoding)) {
    ver <- .mfrm_detect_legacy_fit_version(x)
    if (!is.null(ver)) {
      cur_ver <- as.character(utils::packageVersion("mfrmr"))
      ver_lbl <- if (startsWith(ver, "<")) paste0("an earlier mfrmr release (", ver, ")") else paste("mfrmr", ver)
      stop("This operation requires a current fit_mfrm() calibration (mfrmr ", cur_ver,
           "; received saved object from ", ver_lbl,
           "). Refit older saved objects from their original rating data using fit_mfrm(); changing their class does not convert their contents.",
           call. = FALSE)
    }
    stop("This operation requires a current fit_mfrm() calibration. Refit older saved objects from their original data and model specification; changing their class does not convert their contents.", call. = FALSE)
  }
  .mfrm_check_direction(x)
  enc <- x$encoding
  .mfrm_check_saved_repeats(enc)
  if (!is.null(x[["provenance"]]) && !is.null(x[["person_intervals"]])) {
    loss <- .mfrm_observation_hold(x)
    if (length(loss) && !identical(loss, enc[["observation_hold"]]))
      stop(errorCondition(paste("Saved calibration lacks a check for", loss,
        "Refit the original ratings with their rating_records."), class = "mfrm_selection_withheld"))
  }
  if (identical(x$method, "CML") &&
      (isTRUE(enc[["rating_records"]]$sharing %in% c("score", "quota")) ||
       isTRUE(x[["person_intervals"]]$assumptions$sharing %in% c("score", "quota"))) &&
      (is.null(enc[["cml_selection_hold"]]) ||
       (!length(enc[["cml_selection_hold"]]) && !is.null(x[["provenance"]]) &&
        identical(.mfrm_person_record_hold(x), "rating_record_review_changed"))))
    stop(errorCondition(paste("This saved CML fit lacks a consistent check for first-score selection.",
      "Refit the original ratings with their rating_records."), class = "mfrm_selection_withheld"))
  .mfrm_check_covariate_terms(enc$pop_terms, "saved `population_formula`")
  for (em in enc$explanatory_meta)
    .mfrm_check_covariate_terms(em$terms, "saved `facet_formulas`")
  # Older update() calls could retain a regularized design but silently fit
  # an unpenalized objective. Their signatures still match the saved results.
  if (length(enc$interaction_meta) && !is.null(enc$interaction_policy) &&
      (!identical(enc$interaction_policy, x$control$interaction_policy) ||
       (identical(enc$interaction_policy, "regularized") && !isTRUE(x$control$interaction_l2_pen > 0)))) {
    stop(errorCondition(paste0("The saved interaction policy and fitted controls disagree. ",
      "Run fit_mfrm() on the original ratings and specification before using the estimates."),
      class = "mfrm_refit_unavailable"))
  }
  if (identical(x$method, "JML") && isTRUE(x$control$xtreme > 0) &&
      !isTRUE(enc$checked_extreme_order) && any(x$person$ExtremeFlag %in% c(-1L, 1L) &
        !(seq_len(nrow(x$person)) %in% which(is.finite(enc$person_anchor))))) {
    stop("This saved JML fit predates the score-order and discrimination checks for xtreme. ",
         "Refit the original ratings with xtreme = 0 before using the estimates.", call. = FALSE)
  }
  if (identical(x$model, "RSM") && identical(enc$model_code, 1L))
    stop("This saved RSM fit used separate thresholds. Refit the original ratings with ",
         "`model = 'PCM'` to retain separate thresholds or omit `step_facet` for a shared RSM.",
         call. = FALSE)
  # update() reuses the encoded design. Older fits may already have merged IDs.
  if (!identical(enc$id_labels_checked, "stable") && is.data.frame(enc$retained_data)) {
    for (id in c(enc$person_col, enc$base_facets)) {
      raw <- enc$retained_data[[id]]
      if (!is.double(raw)) next
      keys <- .mfrm_id_labels(raw, paste0("saved ratings (", id, ")"))
      # Earlier fits could pass precision checks but save display-dependent
      # keys. A new lookup would silently classify a known person as new.
      if (is.object(raw) && !identical(class(raw), "AsIs")) next
      saved <- if (identical(id, enc$person_col)) enc$person_levels[enc$person0 + 1L] else {
        j <- match(id, enc$base_facets)
        enc$facet_levels[[j]][enc$facet_mat0[, j] + 1L]
      }
      if (!identical(unname(keys), unname(saved)))
        stop(errorCondition(paste0("Saved numeric IDs in `", id,
             "` have inconsistent labels. Refit with the original IDs imported as text."),
             class = "mfrm_refit_unavailable"))
    }
  }
  if (!identical(x$rating_levels, enc$rating_levels) ||
      (!is.null(enc$rating_levels) && (length(.mfrm_rating_scale(enc$rating_levels)) != enc$n_cat ||
       x$rating_min != 0 || x$rating_max != enc$n_cat - 1L)))
    stop("The saved rating_levels and encoded scale disagree. Refit the original ratings.", call. = FALSE)
  .mfrm_validate_rating_bound(x$rating_min, "fit$rating_min")
  .mfrm_validate_rating_bound(x$rating_max, "fit$rating_max")
  .mfrm_check_parameter_names(names(x$xi))
  invisible(x)
}

# A finite but weakly identified scale permits descriptive Wald limits only.
.mfrm_joint_wald <- function(fit, readiness) {
  if (!identical(fit$summary$StructuralCovariance, "joint_observed")) return(NULL)
  if (readiness$ready) return("regular")
  reasons <- readiness$reason_codes
  if (identical(reasons, "scale_weakly_identified")) return("review")
  if (all(reasons %in% c("optimizer_not_converged", "structural_information_unavailable",
                         "scale_weakly_identified")))
    return(if ("optimizer_not_converged" %in% reasons) "nonconverged" else "no_information")
  NULL
}

.mfrm_joint_note <- function(state) {
  if (is.null(state)) return(NULL)
  switch(state,
    regular = "GMFRM JML Wald intervals can have below-nominal coverage with few ratings per person.",
    review = paste("The GMFRM scale is weakly identified. Wald limits are shown for review only.",
                   "Check the spread of performances and the shared ratings before drawing conclusions."),
    nonconverged = paste("GMFRM optimization did not converge. The reported values are optimizer endpoints.",
                         "Check the gradient and model specification before using estimates. Wald limits are unavailable."),
    no_information = paste("The joint GMFRM information matrix could not be inverted reliably.",
                           "The optimizer values may not be unique. Structural SEs and Wald limits are unavailable.",
                           "Check the spread of performances, rating overlap and category use."))
}

.mfrm_warn_joint <- function(state) {
  warning(warningCondition(.mfrm_joint_note(state), class = "mfrm_interval_warning",
                           interval_status = state, call = NULL))
}

.mfrm_sandwich_note <- function() {
  "Person-clustered sandwich SEs can be too small with few independent persons. Check the number of persons supporting each level."
}

.mfrm_jml_extreme_note <- function(fit) {
  if (!identical(fit$method, "JML")) return(NULL)
  extreme <- fit$person$ExtremeFlag %in% c(-1L, 1L)
  if (!any(extreme)) return(NULL)
  fixed <- which(is.finite(fit$encoding$person_anchor))
  n_fixed <- sum(extreme[fixed])
  n <- sum(extreme) - n_fixed
  x <- fit$control$xtreme
  c(if (n && isTRUE(x == 0))
      sprintf(paste("With xtreme = 0, unanchored extreme totals (%d) have no finite JML measure or Fair average.",
                    "Check the ratings and category limits. For each cutoff, check ExtremeResolved and ExtremeExcluded. Keep unresolved decisions pending."), n)
    else if (n && isTRUE(x > 0))
      sprintf("JML adjusted unanchored extreme totals (%d) with xtreme = %s %s", n, format(x),
              if (.mfrm_ordinary_jml(fit)) "after calibration. Their scores and intervals depend on this choice."
              else "during calibration. This can also change facet estimates."),
    if (n_fixed) sprintf("Extreme totals with fixed abilities (%d) retain their supplied values.", n_fixed))
}

# Count rating rows, not weight mass, independent performances or rows
# supporting a particular contrast. Older fits may lack the assignment.
.mfrm_panel_size <- function(fit) {
  e <- fit$encoding
  n <- fit$n_person
  if (!length(n) || !length(e$person0) || !isTRUE(length(e$person0) == fit$n_obs) ||
      length(e$weight) != length(e$person0) || anyNA(e$weight) || anyNA(e$person0) ||
      any(e$person0 < 0L | e$person0 >= n) ||
      !length(e$person_anchor) %in% c(0L, n)) return(NULL)
  counts <- tabulate(e$person0[e$weight > 0] + 1L, nbins = n)
  levels <- sort(unique(counts))
  id <- match(counts, levels)
  fixed <- which(is.finite(e$person_anchor))
  persons <- tabulate(id, length(levels))
  anchored <- tabulate(id[fixed], length(levels))
  out <- data.frame(Ratings = levels, Persons = persons, FixedPersons = anchored,
                    UnanchoredPersons = persons - anchored)
  if (.mfrm_ordinary_jml(fit) && is.null(fit$error) &&
      length(fit$person$ExtremeFlag) == n && !anyNA(fit$person$ExtremeFlag)) {
    active <- .mfrm_jml_informative_persons(fit) & counts > 0L
    out$OrdinaryJMLPersons <- tabulate(id[active], length(levels))
  }
  out
}

.mfrm_panel_caution <- function(method) {
  if (identical(method, "JML_jeffreys"))
    return("With few ratings per person, Jeffreys JML can still give intervals that are too narrow.")
  "Short panels can inflate JML facet differences. Adding more people alone may leave this bias."
}

.mfrm_jml_panel_note <- function(fit, panel = .mfrm_panel_size(fit)) {
  if (!isTRUE(fit$method %in% c("JML", "JML_jeffreys")) || .mfrm_all_fixed_people(fit)) return(NULL)
  if (is.null(panel))
    return(paste("Panel lengths unavailable. Check the original rows.", .mfrm_panel_caution(fit$method)))
  free <- panel$UnanchoredPersons
  n <- sum(free)
  if (!n) return(NULL)
  e <- fit$encoding
  steps <- if (is.null(fit$xi_layout$step_len)) "step status unknown" else
    if (isTRUE(fit$xi_layout$step_len == 0L)) "no free steps" else
    if (any(e$custom_step_fixed == 1L)) "some steps estimated" else "steps estimated"
  span <- unique(range(panel$Ratings[free > 0L]))
  # Use the two central ranks, without expanding the frequency table.
  cumulative <- cumsum(free)
  med <- mean(panel$Ratings[c(which(cumulative >= n/2)[1L], which(cumulative > n/2)[1L])])
  comparison <- if (identical(fit$model, "GPCM"))
    "Compare a supported MML fit on the same ratings. With varying slopes, ordinary CML totals generally do not remove ability."
  else if (sum(panel$FixedPersons) == 0L && all(e$weight == 1))
    "Compare CML or MML on the same ratings where supported."
  else "Check whether MML supports the same weights and anchors."
  paste0("Ratings per person without an ability anchor: ", paste(span, collapse = "-"),
    " (", steps, "). Median across ", n, " unanchored ",
    if (n == 1L) "person" else "persons", " in the full calibration sample: ",
    format(med, trim = TRUE), " retained rating rows. ",
    if (!is.null(panel$OrdinaryJMLPersons))
      sprintf("Ordinary JML uses %d of these persons after excluding extreme totals. ",
              sum(panel$OrdinaryJMLPersons) - sum(panel$FixedPersons[panel$Ratings > 0L])),
    .mfrm_panel_caution(fit$method), " Passing numerical checks does not guarantee interval coverage. ",
    comparison)
}


.mfrm_conditional_count_note <- function(readiness) {
  b <- readiness$category_bounds
  if (!NROW(b)) return(NULL)
  sprintf(paste0("With person totals and assignments fixed, step group %s, ",
    "category %s has count %d (attainable count %d to %d). "),
    b$StepGroup[1L], b$Category[1L], b$Observed[1L], b$Minimum[1L], b$Maximum[1L])
}

.mfrm_boundary_detail <- function(readiness) {
  v <- readiness$variance_check
  c(trimws(.mfrm_conditional_count_note(readiness)),
    if (length(v)) switch(v$status,
      no_gain_over_zero = "The fitted likelihood does not improve on zero population variance at the fitted locations and steps.",
      near_zero_negative_score = sprintf(paste("The fitted population variance is near zero.",
        "The right derivative at zero is %.4g with the other coefficients held fixed."), v$score_at_zero),
      weak_log_sd = sprintf("Population variance is weakly identified. The standard error of log SD is %.4g (above 3).", v$log_sd_se)))
}

.mfrm_calibration_scope <- function(fit, readiness = fit$readiness, panel = .mfrm_panel_size(fit)) {
  scope <- .mfrm_calibration_assumptions(fit, readiness, panel)
  if (isTRUE(readiness$ready)) return(scope)
  why <- readiness$reason_codes
  enc <- fit$encoding
  notes <- character()
  if ("structural_likelihood_boundary" %in% why) {
    notes <- "Some fitted effects have no finite estimate. Withhold affected comparisons and check score coding and shared assignments."
    if (length(enc$score0) && length(enc$step_cat_min) && length(enc$step_cat_max) &&
        is.matrix(enc$facet_mat0) && length(enc$step_group0) == length(enc$score0)) {
      ends <- .mfrm_score_endpoints(enc)
      for (j in match(enc$base_facets, enc$facets, nomatch = 0L)) {
        if (!j || j > ncol(enc$facet_mat0)) next
        id <- enc$facet_mat0[, j] + 1L
        levels <- enc$facet_levels[[j]]
        n <- tabulate(id, length(levels))
        for (side in c("low", "high")) {
          at <- which(n > 0 & tabulate(id[which(ends[[side]])], length(levels)) == n)
          if (length(at)) {
            side_lbl <- if (side == "low") "minimum" else "maximum"
            for (i in at) {
              notes <- c(notes, sprintf("%s %s has all %d retained ratings at the allowed %s.",
                enc$facets[j], levels[i], n[i], side_lbl))
            }
          }
        }
      }
    }
  }
  if ("unobserved_step_category" %in% why) {
    missing <- fit$step_support_audit$unobserved_by_group
    i <- which(lengths(missing) > 0L)
    if (length(i) && length(names(missing))) {
      notes <- c(notes, .mfrm_unused_step_note(fit))
    }
    notes <- c(notes, "Check the rubric and missing-value codes before interpreting thresholds. Keep the declared scale unless the scoring rules changed.")
  }
  notes <- c(notes, .mfrm_boundary_detail(readiness))
  if ("population_variance_not_resolved" %in% why)
    notes <- c(notes, "Withhold intervals and review the population model.")
  if (!length(notes)) return(scope)
  paste(c(notes, scope), collapse = " ")
}

.mfrm_calibration_assumptions <- function(fit, readiness = fit$readiness, panel = .mfrm_panel_size(fit)) {
  if (identical(fit$method, "JML_jeffreys")) return(.mfrm_jml_panel_note(fit, panel))
  if (identical(fit$method, "JML")) {
    n <- sum(!is.finite(fit$person$Estimate))
    extreme <- sum(.mfrm_extreme_person(fit))
    fixed <- sum(is.finite(fit$encoding$person_anchor))
    audited <- if (.mfrm_ordinary_jml(fit)) .mfrm_current_boundary(fit)$status
    return(paste(c(if (length(audited) && audited != "finite_identified")
                     paste("The stored calibration coordinates are optimizer endpoints.",
                           "Use mfrm_contrasts() for the estimate and interval of an identified comparison."),
                   .mfrm_jml_panel_note(fit, panel),
                   if (identical(fit$model, "GPCM")) {
                     switch(fit$summary$StructuralCovariance %||% "legacy",
                       joint_observed = "Facet, step and discrimination model SEs use joint information for the structural parameters and jointly estimated abilities.",
                       conditional_on_abilities = "Facet, step and discrimination model SEs condition on fitted abilities.",
                       "This saved fit predates the covariance label. Earlier GMFRM JML model SEs conditioned on fitted abilities. Refit for joint observed-information SEs with unpenalized JML.")
                   },
                   .mfrm_joint_note(.mfrm_joint_wald(fit, readiness)),
                   if (isTRUE(readiness$ready)) sprintf("Finite person measures: %d of %d.", fit$n_person - n, fit$n_person),
                   .mfrm_jml_extreme_note(fit),
                   if (fixed) sprintf("The %d supplied abilities have no estimated SE or interval. Other intervals condition on their values.", fixed),
                   if (extreme) sprintf("Person intervals unavailable for %d extreme scores (extreme_person_score).", extreme)),
                 collapse = " "))
  }
  if (identical(fit$method, "MML")) {
    fixed <- sum(is.finite(fit$encoding$person_anchor))
    return(paste(c("MML facet differences and intervals depend on the assumed ability population.",
                   "When assignments differ across groups, compare plausible group means on the same ratings.",
                   if (fixed) sprintf("The %d supplied abilities have no estimated SE or interval. Other intervals condition on their values.", fixed),
                   "Model SE assumes conditionally independent ratings.",
                   "For dependence within persons, compare sandwich SEs for calibration parameters.",
                   .mfrm_sandwich_note(), .mfrm_step_use_note(fit$step_calibration, readiness)), collapse = " "))
  }
  NULL
}

.mfrm_fixed_population <- function(fit) {
  if (!identical(fit$method, "MML") || isTRUE(fit$encoding$all_persons_anchored)) return(NULL)
  anchor_note <- if (isTRUE(fit$encoding$partial_anchor_fixed_mean))
    paste("Partial anchors set the facet origin and the population model restricts the cohort location.",
          "Unanchored estimates are conditional on this restriction.",
          "Use population_formula = ~ 1 to estimate a common cohort shift if intended.")
  restricted_gpcm <- identical(fit$model, "GPCM") && identical(fit$population$mode, "fixed") &&
    identical(fit$encoding$center_jml_persons, FALSE)
  fixed_sd <- (fit$model %in% c("RSM", "PCM") || restricted_gpcm) &&
    any(fit$population$mode %in% c("fixed", "fixed_sd"))
  if (!fixed_sd) {
    if (is.null(anchor_note)) return(NULL)
    return(list(reason_code = "anchored_population_location_restricted", note = anchor_note))
  }
  sigma <- fit$population$sigma
  mean_fixed <- identical(fit$population$mode, "fixed")
  note <- if (mean_fixed) sprintf(paste("Person population fixed at mean 0 and SD %s.",
      "Calibration intervals are conditional on these values.",
      "A population variance interval is unavailable."), format(sigma, trim = TRUE)) else
    sprintf("Population mean coefficients are estimated with SD fixed at %s. Their intervals condition on that SD.",
            format(sigma, trim = TRUE))
  list(mean = if (mean_fixed) 0, sd = sigma, reason_code = "population_variance_fixed",
       note = paste(c(note, anchor_note, if (restricted_gpcm)
         paste("The facet origins are also constrained. The fixed cohort mean restricts the calibration.",
               "To allow an overall location shift under a fixed population, specify a free unanchored facet with noncenter_facet.")),
         collapse = " "))
}

.mfrm_warn_fixed_population <- function(assumption) {
  if (!is.null(assumption))
    warning(warningCondition(paste("Specification note (not an error):", assumption$note),
                             class = "mfrm_fixed_population_warning",
                             reason_code = assumption$reason_code, call = NULL))
}

# Targets affect planning decisions only. Older G studies may have no targets,
# and older multivariate D studies keep their settings in the parent G study.
# Before projections are rebuilt, recover a single, complete pair of recorded
# targets. The fixed 0.80 flags cannot establish the analyst's intended targets.
.mfrm_saved_targets <- function(x) {
  invalid <- function() stop("Incomplete or inconsistent saved targets. Recreate the G-study with the original G and Phi targets.", call. = FALSE)
  parent <- x[["gstudy"]]
  records <- list(x[["targets"]], parent[["targets"]])
  # Check the original projections before refreshing any flags or recommendations.
  for (tab in list(x[["coefficients"]] %||% x[["d_study"]], parent[["d_study"]])) {
    keys <- names(tab)[names(tab) %in% c("TargetG", "TargetPhi")]
    if (!NROW(tab) || !length(keys)) next
    if (anyDuplicated(keys)) invalid()
    values <- vapply(keys, function(key) {
      v <- tab[[key]]
      if (!is.numeric(v) || is.object(v) || !is.null(dim(v)) || !isTRUE(all(v == v[1L]))) invalid()
      v[1L]
    }, 0)
    records[[length(records) + 1L]] <- setNames(values, substring(keys, 7L))
  }
  if (all(vapply(records, is.null, TRUE))) return(NULL)
  # Never assemble a pair from two incomplete sources.
  if (!any(lengths(records) == 2L)) invalid()
  stored <- c(G = NA_real_, Phi = NA_real_)
  for (v in records) {
    if (is.null(v)) next
    key <- names(v)
    if (!is.numeric(v) || is.object(v) || !is.null(dim(v)) || !length(v) ||
        is.null(key) || anyDuplicated(key) || !all(key %in% names(stored)) ||
        any(!is.finite(v) | v < 0 | v > 1) || any(stored[key] != v, na.rm = TRUE)) invalid()
    stored[key] <- v
  }
  if ((isTRUE(x[["reference_only"]]) || isTRUE(parent[["reference_only"]])) && any(stored != .8))
    invalid()
  stored
}

.mfrm_reference_only <- function(x) {
  isTRUE(x[["reference_only"]]) || isTRUE(x[["gstudy"]][["reference_only"]]) ||
    is.null(.mfrm_saved_targets(x))
}

.mfrm_reference_note <- "Original targets were not recorded. Treat 0.80 as a reference only."

.mfrm_gstudy_targets <- function(x, target_g = NULL, target_phi = NULL) {
  if (!is.null(x)) {
    stored <- .mfrm_saved_targets(x) %||% c(G = .80, Phi = .80)
    target_g <- target_g %||% stored[["G"]]
    target_phi <- target_phi %||% stored[["Phi"]]
  }
  for (target in list(target_g, target_phi)) {
    if (!is.numeric(target) || is.object(target) || !is.null(dim(target)) ||
        length(target) != 1L || !is.finite(target) || target < 0 || target > 1)
      stop("`target_g` and `target_phi` must each be a number between 0 and 1, such as 0.80.", call. = FALSE)
  }
  c(G = as.numeric(target_g), Phi = as.numeric(target_phi))
}

.mfrm_target_fields <- c("MeetsG80", "MeetsPhi80", "TargetG", "TargetPhi",
                         "MeetsTargetG", "MeetsTargetPhi")

.mfrm_d_target_note <- function(x) {
  targets <- vapply(.mfrm_gstudy_targets(x), format, "", digits = 15, trim = TRUE, nsmall = 2)
  if (.mfrm_reml_failed(x))
    return("REML convergence not established. G, Phi and recommendations are withheld.")
  if (.mfrm_reference_only(x)) return(.mfrm_reference_note)
  paste0("D-study targets use unrounded projections (G = ", targets[["G"]], ", Phi = ", targets[["Phi"]], "). ",
    "MeetsG80 and MeetsPhi80 always use 0.80. ",
    .mfrm_facet_sampling(x[["gstudy"]] %||% x), ". ",
    "Recommendations minimize rating rows per person by point estimate. ",
    "Check mandatory levels, budget and independent evidence before adopting a plan.",
    if (!is.null(x[["d_interval"]])) " Check GDecision and PhiDecision for interval evidence.")
}

.mfrm_facet_sampling <- function(g) {
  random <- paste("Random", paste(g$facets, collapse = ", "))
  w <- g$design$fixed_weights
  if (!length(w)) return(random)
  paste(random, "/ fixed", paste(names(w), lengths(w), sep = " x ", collapse = ", "))
}

# A saved or user-supplied facet can already have the new column name.
.mfrm_sampling_field <- function(g) {
  counts <- unique(c(unname(g$design$count_columns), unname(g$facets)))
  make.unique(c(counts, "FacetSampling"))[length(counts) + 1L]
}

.mfrm_observed_status <- function(x) {
  gs <- x$g_study_summary
  if (!is.finite(gs$G) || !is.finite(gs$Phi))
    sprintf("Observed G and Phi status: G (%s), Phi (%s).", gs$GStatus, gs$PhiStatus)
}

.mfrm_apply_d_targets <- function(tab, targets, study = NULL) {
  if (!NROW(tab)) return(tab)
  # Use unrounded coefficients. A missing projection is neither success nor failure.
  available <- function(metric) {
    value <- tab[[metric]]
    status <- tab[[paste0(metric, "Status")]]
    value[!is.finite(value)] <- NA_real_
    if (!is.null(status)) value[!status %in% "Available"] <- NA_real_
    value
  }
  g <- available("G")
  phi <- available("Phi")
  tab$MeetsG80 <- g >= .80
  tab$MeetsPhi80 <- phi >= .80
  tab$TargetG <- targets[["G"]]
  tab$TargetPhi <- targets[["Phi"]]
  tab$MeetsTargetG <- g >= tab$TargetG
  tab$MeetsTargetPhi <- phi >= tab$TargetPhi
  if (all(c("IntervalMethod", "GIntervalStatus", "PhiIntervalStatus") %in% names(tab))) {
    for (key in c("G", "Phi")) {
      lo <- tab[[paste0(key, "Lower")]]
      hi <- tab[[paste0(key, "Upper")]]
      target <- targets[[key]]
      ok <- is.finite(lo) & is.finite(hi) & lo <= hi & !is.na(tab[[paste0("MeetsTarget", key)]])
      tab[[paste0(key, "Decision")]] <- ifelse(!ok, "Unavailable",
        ifelse(lo >= target, "Supported", ifelse(hi < target, "Below", "Uncertain")))
    }
  }
  if (!is.null(study)) tab[[.mfrm_sampling_field(study)]] <- .mfrm_facet_sampling(study)
  tab
}

# Keep explicit count labels when a raw name such as G would hide a result.
.mfrm_plan_facets <- function(gt) {
  if (gt$method_code %in% c("anova", "minque0") && !.mfrm_mvgt_valid_facets(gt$facets))
    return(unname(gt$design$count_columns))
  gt$facets
}

# The G-study summary uses the first composite. Compare its projections
# across scenarios, without treating component scores as competing plans.
.mfrm_gstudy_plans <- function(gt) {
  ds <- gt$d_study
  if (!NROW(ds) || !isTRUE(gt$method_code %in% c("anova", "minque0"))) return(ds)
  composite <- ds$Kind == "Composite"
  if (any(composite)) ds <- ds[composite, , drop = FALSE]
  ds <- ds[!duplicated(ds$Scenario), , drop = FALSE]
  counts <- unname(gt$design$count_columns)
  if (length(counts)) names(ds)[match(counts, names(ds))] <- .mfrm_plan_facets(gt)
  ds
}

.mfrm_set_gstudy_targets <- function(x, targets = .mfrm_gstudy_targets(x)) {
  if (missing(targets) && .mfrm_reference_only(x)) x$reference_only <- TRUE
  x$targets <- targets
  if (x$method_code %in% c("anova", "minque0")) {
    # Older results used the first requested plan for their observed summary.
    if (is.null(x$obs_component_denoms)) x <- .mfrm_moment_observed(x)
    if (NROW(x$d_study)) x$d_study <- .mfrm_moment_plan_counts(x$d_study, x)
  }
  if (.mfrm_reml_failed(x)) {
    x$g_study_summary <- .mfrm_withhold_reml(x$g_study_summary)
    x$d_study <- .mfrm_withhold_reml(x$d_study)
  }
  x$d_study <- .mfrm_apply_d_targets(x$d_study, targets, x)
  ds <- .mfrm_gstudy_plans(x)
  for (metric in c("G", "Phi")) {
    rows <- ds[ds[[paste0("MeetsTarget", metric)]] %in% TRUE, , drop = FALSE]
    if (nrow(rows)) rows <- rows[order(rows$TotalRatingsPerPerson, -rows[[metric]])[1L], , drop = FALSE]
    rule <- make.unique(c(names(rows), "SelectionRule"))[ncol(rows) + 1L]
    rows[[rule]] <- rep(paste("Fewest rows by point", metric), nrow(rows))
    x[[paste0("recommended_for_", tolower(metric))]] <- rows
  }
  x
}

.mfrm_moment_plan_counts <- function(tab, x) {
  counts <- unname(x$design$count_columns)
  if (!length(counts)) counts <- paste0(names(x$design$counts)[-1L], "s")
  tab$TotalRatingsPerPerson <- (x$design$ratings_per_cell %||% 1) * apply(as.matrix(tab[counts]), 1L, prod)
  tab
}

# Observed reliability is independent of the choice and order of future plans.
# Nested children are counted per parent, including in the component divisors
# used for reporting effective weights.
.mfrm_moment_observed <- function(x, observed = NULL) {
  if (!isTRUE(x$design$balanced) || !isTRUE(x$design$complete)) {
    reason <- "Observed design is incomplete or unbalanced"
    x$obs_component_denoms <- c(1, rep(NA_real_, length(x$components) - 1L))
    gs <- .mfrm_gstudy_metrics(x$variance_components$Estimate[1L], NA_real_, NA_real_)
    gs$GStatus <- gs$PhiStatus <- reason
    x$g_study_summary <- gs
    x$univariate <- data.frame(Kind = "Score", Score = x$scores,
      UniverseVariance = diag(x$components$Person), G = NA_real_, Phi = NA_real_,
      Status = "Unavailable", GStatus = reason, PhiStatus = reason, row.names = NULL)
    return(x)
  }
  if (is.null(observed))
    observed <- .mfrm_d_study_moments(x, weights = x$weights)$coefficients
  counts <- x$design$counts
  if (length(x$nesting)) counts[names(x$nesting)] <- x$design$child_counts[1L]
  subsets <- .mfrm_mvgt_subsets(names(counts), x$nesting)
  x$obs_component_denoms <- vapply(subsets, function(i) prod(counts[i[i != 1L]]), 0)
  x$univariate <- .mfrm_fixed_counts(observed[observed$Kind == "Score", , drop = FALSE], x)
  cc <- observed[which(observed$Kind == "Composite")[1L], , drop = FALSE]
  x$g_study_summary <- data.frame(UniverseVar = cc$UniverseVariance, RelErrorVar = cc$RelativeErrorVariance,
    AbsErrorVar = cc$AbsoluteErrorVariance, RelSEM = cc$RelativeSEM, AbsSEM = cc$AbsoluteSEM,
    G = cc$G, Phi = cc$Phi, GStatus = cc$GStatus, PhiStatus = cc$PhiStatus)
  x
}

.mfrm_validate_gstudy <- function(x) {
  if (!inherits(x, "mfrm_gtheory") || !identical(x$schema_version, 1L) ||
      !x$method_code %in% c("anova", "minque0", "urgenova", "reml") ||
      !is.list(x$components) || !is.list(x$design) || !is.data.frame(x$variance_components))
    stop("Recreate this G-Study with mfrm_g_study(); its saved result schema is unavailable or incompatible.", call. = FALSE)
  if (identical(x$method_code, "reml") && !isTRUE(x$reml_design$identified)) {
    if (is.null(x$reml_design))
      stop("Recreate this REML G-study to check the design for identifiable components.", call. = FALSE)
    .mfrm_check_reml_design(x$reml_design)
  }
  invisible(x)
}

.mfrm_new_gstudy <- function(x, method, data) {
  x$schema_version <- 1L
  x$method_code <- method
  class(x) <- "mfrm_gtheory"
  if (method == "reml") {
    x$data <- data
  } else if (method == "urgenova") {
    x$components <- x$vcov_components
    if (is.null(x$components)) x$components <- stats::setNames(lapply(x$variance_components$RawEstimate / x$weights[1L]^2,
      function(v) matrix(v, 1L, 1L, dimnames = list(x$scores, x$scores))), x$variance_components$Component)
    x$design <- list(person = x$person, facets = stats::setNames(x$facets, x$facets), scores = x$scores,
      counts = c(Person = x$n_person, stats::setNames(x$facet_levels, x$facets)),
      nesting = x$nesting, method = x$method, rows = x$n_obs)
    x$data <- data
  } else {
    req_grid <- x[["requested_d_study_grid"]]
    x[["requested_d_study_grid"]] <- NULL
    x$person <- x$design$person
    x$facets <- unname(x$design$facets)
    x$scores <- x$score <- x$design$scores
    default_w <- stats::setNames(rep(1/length(x$scores), length(x$scores)), x$scores)
    uw <- x[["user_weights"]]
    w_summary <- if (is.null(uw)) default_w else if (is.matrix(uw)) uw[, 1L] else uw
    x$weights <- w_summary
    x$nesting <- x$design$nesting
    x$n_obs <- x$design$rows
    x$n_person <- unname(x$design$counts[1L])
    x$facet_levels <- unname(x$design$counts[-1L])
    x$method <- x$design$method
    x$truncate_negative <- FALSE
    x$vcov_components <- x$components
    estimate <- vapply(x$components, function(v) as.numeric(crossprod(w_summary, v %*% w_summary)), 0)
    x$variance_components <- data.frame(Component = names(estimate), RawEstimate = unname(estimate),
      Estimate = unname(estimate), SE = NA_real_, df = NA_real_,
      PercentVariance = if (sum(estimate) > 0) 100*estimate/sum(estimate) else NA_real_,
      ContainsPerson = vapply(.mfrm_mvgt_subsets(names(x$design$counts), x$design$nesting),
                              function(v) 1L %in% v, logical(1)), row.names = NULL)
    x$covariance_basis <- "Score- or composite-specific Gaussian moment covariance; request vcov() explicitly."
    x$d_study <- data.frame()
    if (!is.null(req_grid) || (isTRUE(x$design$balanced) && isTRUE(x$design$complete))) {
      ds <- .mfrm_d_study_moments(x, design_grid = req_grid, weights = uw %||% default_w)
      x$d_study <- ds$coefficients
    }
    x <- .mfrm_moment_observed(x, if (is.null(req_grid)) x$d_study)
    x$elapsed_sec <- NA_real_
  }
  # Optional method-specific numerical ingredients have fixed, explicit slots.
  optional <- c("mean_products", "degrees_of_freedom", "estimation", "data_usage", "component_diagnostics",
    "score_scale", "vc_vcov", "obs_n_per_facet", "obs_n_total_per_person", "obs_component_scales",
    "obs_component_denoms", "obs_scale_version", "has_replicates", "obs_denominators_unavailable", "non_person_subsets")
  for (nm in setdiff(optional, names(x))) x[nm] <- list(NULL)
  .mfrm_validate_gstudy(x)
  x
}

vcov.mfrm_gtheory <- function(object, ...) {
  .mfrm_validate_gstudy(object)
  if (object$method_code %in% c("urgenova", "reml")) .mfrm_gstudy_vcov_henderson(object, ...)
  else .mfrm_gstudy_vcov_moments(object, ...)
}
confint.mfrm_gtheory <- function(object, parm = NULL, level = 0.95, ...) {
  .mfrm_validate_gstudy(object)
  if (object$method_code == "reml") {
    .mfrm_gstudy_confint_reml(object, parm, level, ...)
  } else if (object$method_code == "urgenova") {
    object <- .mfrm_refresh_gstudy(object)
    .mfrm_gstudy_confint_henderson(object, parm, level, ...)
  } else {
    .mfrm_gstudy_confint_moments(object, parm, level, ...)
  }
}

nobs.mfrm_gtheory <- function(object, ...) {
  .mfrm_validate_gstudy(object)
  as.integer(object$n_obs)
}

logLik.mfrm_gtheory <- function(object, ...) {
  .mfrm_validate_gstudy(object)
  if (!identical(object$method_code, "reml")) {
    stop("logLik() is only defined for likelihood-based G-Study fits (method = 'reml').", call. = FALSE)
  }
  p_fix <- NROW(object$fixed_effects)
  n_vc <- NROW(object$variance_components)
  val <- as.numeric(object$reml_loglik %||% NA_real_)
  structure(val, df = as.integer(n_vc + p_fix),
            nobs = as.integer(object$n_obs), class = "logLik")
}

.mfrm_gtheory_ic <- function(objs, call, criterion, k = 2) {
  if (!is.numeric(k) || length(k) != 1L || !is.finite(k))
    stop("k must be a finite numeric penalty.", call. = FALSE)
  lls <- lapply(objs, stats::logLik)
  if (length(objs) == 1L) {
    ll <- lls[[1L]]
    pen <- if (criterion == "BIC") log(attr(ll, "nobs", exact = TRUE)) else k
    return(-2 * as.numeric(ll) + pen * attr(ll, "df", exact = TRUE))
  }
  expr <- c(list(call$object), as.list(call$...))
  labels <- vapply(seq_along(objs), function(i) {
    if (is.symbol(expr[[i]]) || is.call(expr[[i]])) deparse1(expr[[i]]) else paste0("Model", i)
  }, character(1))
  dfs <- vapply(lls, function(ll) as.numeric(attr(ll, "df", exact = TRUE)), numeric(1))
  vals <- vapply(lls, function(ll) {
    pen <- if (criterion == "BIC") log(attr(ll, "nobs", exact = TRUE)) else k
    -2 * as.numeric(ll) + pen * attr(ll, "df", exact = TRUE)
  }, numeric(1))
  out <- data.frame(df = dfs, row.names = make.unique(labels))
  out[[criterion]] <- vals
  out
}

AIC.mfrm_gtheory <- function(object, ..., k = 2) {
  .mfrm_gtheory_ic(c(list(object), list(...)), match.call(expand.dots = FALSE), "AIC", k)
}

BIC.mfrm_gtheory <- function(object, ...) {
  .mfrm_gtheory_ic(c(list(object), list(...)), match.call(expand.dots = FALSE), "BIC")
}

coef.mfrm_gtheory <- function(object, component = c("fixed", "variance_components"), ...) {
  .mfrm_validate_gstudy(object)
  component <- match.arg(component)
  if (identical(component, "fixed")) {
    fe <- object$fixed_effects
    if (is.null(fe) || !NROW(fe)) return(stats::setNames(numeric(0), character(0)))
    return(stats::setNames(as.numeric(fe$Estimate), as.character(fe$Term)))
  }
  vc <- object$variance_components
  stats::setNames(as.numeric(vc$Estimate), as.character(vc$Component))
}

as.data.frame.mfrm_gtheory <- function(x, row.names = NULL, optional = FALSE,
                                       component = c("variance_components", "d_study", "fixed_effects"), ...) {
  .mfrm_validate_gstudy(x)
  component <- match.arg(component)
  out <- switch(component,
    variance_components = as.data.frame(x$variance_components),
    d_study = as.data.frame(.mfrm_set_gstudy_targets(x)$d_study),
    fixed_effects = as.data.frame(x$fixed_effects %||% data.frame(Term = character(), Estimate = numeric(), stringsAsFactors = FALSE))
  )
  if (!is.null(row.names)) {
    if (length(row.names) != NROW(out))
      stop("`row.names` needs one name per row.", call. = FALSE)
    row.names(out) <- row.names
  }
  out
}
mfrm_d_study.mfrm_gtheory <- function(x, design_grid = NULL, ..., plan = NULL,
                                        d_interval = NULL, d_level = NULL) {
  .mfrm_validate_gstudy(x)
  targets <- .mfrm_gstudy_targets(x)
  interval <- d_interval %||% (if (is.null(plan)) x[["d_interval"]]) %||% "none"
  level <- d_level %||% x[["d_level"]] %||% .95
  .mfrm_d_check_interval(x$method_code, interval, level)
  if (!is.null(plan)) {
    if (!is.null(design_grid)) stop("Choose either `plan` or `design_grid`.", call. = FALSE)
    if (interval != "none")
      stop("D-study intervals require a count grid. Explicit allocations need separate validation.", call. = FALSE)
    tab <- .mfrm_d_study_plan(x, plan = plan, ...)
    if (.mfrm_reml_failed(x)) tab <- .mfrm_withhold_reml(tab)
    return(.mfrm_apply_d_targets(tab, targets, x))
  }
  if (x$method_code == "reml") {
    if (interval != "none" && ...length())
      stop("Refit the intended score weights in mfrm_g_study() before requesting D-study intervals.", call. = FALSE)
    tab <- .mfrm_d_study_reml(x, design_grid, ...)
    if (.mfrm_reml_failed(x)) tab <- .mfrm_withhold_reml(tab)
    return(.mfrm_apply_d_targets(.mfrm_d_limits(x, tab, interval, level), targets, x))
  }
  if (x$method_code == "urgenova") {
    d <- .mfrm_d_study_henderson(x, design_grid, ...)
    return(.mfrm_apply_d_targets(.mfrm_fixed_counts(d, x), targets, x))
  }
  d <- .mfrm_d_study_moments(x, design_grid, ...)
  if (.mfrm_reference_only(x)) d$reference_only <- TRUE
  d$targets <- targets
  d$coefficients <- .mfrm_apply_d_targets(.mfrm_moment_plan_counts(d$coefficients, x), targets, x)
  d
}
print.mfrm_gtheory <- function(x, ...) {
  .mfrm_validate_gstudy(x)
  cat(.mfrm_d_target_note(x), "\n")
  if (x$method_code == "reml") return(.mfrm_gstudy_print_reml(.mfrm_set_gstudy_targets(x), ...))
  if (!is.null(x$design$facet_roles)) cat(x$design$score_convention, "\n")
  if (x$method_code == "urgenova") .mfrm_gstudy_print_henderson(x, ...)
  else .mfrm_gstudy_print_moments(x, ...)
}
# A variance decomposition may predate or follow a separate calibration.
.mfrm_gstudy_provenance <- function(g) {
  if (is.null(g)) return(NULL)
  v <- g[["package_version"]]
  if (!is.character(v) || length(v) != 1L || is.na(v) || !nzchar(trimws(v))) v <- "unknown"
  c(g_study_mfrmr = unname(trimws(v)), g_study_method = unname(g[["method_code"]]))
}

.mfrm_variance_policy <- function(g) {
  if (is.null(g)) return(NULL)
  if (identical(g[["method_code"]], "reml")) return("nonnegative_reml")
  if (isTRUE(g[["truncate_negative"]])) return("negative_to_zero")
  if (isFALSE(g[["truncate_negative"]])) return("raw")
  "unknown"
}

summary.mfrm_gtheory <- function(object, ...) {
  .mfrm_validate_gstudy(object)
  if (object$method_code == "urgenova") object <- .mfrm_refresh_gstudy(object)
  else object <- .mfrm_set_gstudy_targets(object)
  out <- list(variance_components = object$variance_components, components = object$components,
    component_diagnostics = object$component_diagnostics, univariate = object$univariate,
    g_study_summary = object$g_study_summary, d_study = object$d_study, method = object$method,
    targets = object$targets, recommended_for_g = object$recommended_for_g,
    recommended_for_phi = object$recommended_for_phi,
    variance_policy = .mfrm_variance_policy(object),
    g_study_provenance = .mfrm_gstudy_provenance(object))
  if (.mfrm_reference_only(object)) out$target_note <- .mfrm_reference_note
  if (object$method_code == "reml") {
    out$fixed_effects <- object$fixed_effects
    out$reml_loglik <- object$reml_loglik
    out$converged <- object$converged
  }
  if (!is.null(object$design$facet_roles)) out$design <- object$design
  out
}
plot.mfrm_gtheory <- function(x, type = NULL, palette = c("okabe_ito", "viridis", "monochrome"),
                               base_size = 11, ..., show_notes = FALSE, view = "split",
                               target_g = NULL, target_phi = NULL) {
  .mfrm_validate_gstudy(x)
  moments <- x$method_code %in% c("anova", "minque0")
  d_options <- !missing(view) || !is.null(target_g) || !is.null(target_phi)
  if (is.null(type)) type <- if (moments && !d_options) "variance" else "dstudy"
  type <- match.arg(type, c("dstudy", "variance"))
  if (missing(palette) && type == "dstudy") palette <- "viridis"
  palette <- match.arg(palette)
  if (!moments) .mfrm_check_plot_dots(list(...), "draw", "plot.mfrm_gtheory()")
  if (type == "variance") {
    if (d_options) stop("`view` and coefficient targets apply only to `type = 'dstudy'`.", call. = FALSE)
    p <- if (moments) .mfrm_gstudy_plot_moments(x, palette = palette, base_size = base_size, ...)
         else .mfrm_gstudy_plot_henderson(x, palette = palette, base_size = base_size)
  } else if (moments) {
    # Keep a supplied grid, weights and component treatment when drawing an
    # existing analysis. Explicit D-study arguments request a new projection.
    d <- if (!length(list(...)) && NROW(x$d_study))
      structure(list(coefficients = x$d_study, gstudy = x), class = "mfrm_multivariate_d_study")
    else mfrm_d_study(x, ...)
    p <- plot(d, palette = palette, base_size = base_size, view = view,
              target_g = target_g, target_phi = target_phi)
  } else {
    p <- .tidymfrm_plot_dstudy(.mfrm_refresh_gstudy(x), palette, base_size, view, target_g, target_phi)
  }
  .mfrm_apply_plot_notes(p, show_notes = show_notes)
}

.mfrm_quad_cached_audits <- function(fit) {
  if (fit$model %in% c("RSM", "PCM")) {
    out <- list(
      # Within one additive fit the ratings, anchors and step basis are fixed.
      xi_layout = fit$xi_layout,
      step_support = if (identical(fit$step_support_audit$version, 2L)) fit$step_support_audit,
      boundary_audit = fit$boundary_audit,
      conditional_location_rank = .mfrm_current_location_rank(fit)
    )
    out["population_location_rank"] <- list(fit$population_location_rank)
    out
  } else NULL
}

# Inference can require review even when the step calibration supports prediction.
.mfrm_step_prediction_ready <- function(fit) {
  is.null(fit$encoding$step_design) || identical(fit$step_calibration$status, "ready")
}

.mfrm_require_step_prediction <- function(fit) {
  if (!.mfrm_step_prediction_ready(fit))
    stop("Step calibration unavailable: ", fit$step_calibration$status %||% "missing_calibration",
         ". Inspect mfrm_step_thresholds().", call. = FALSE)
}

.mfrm_integrated_persons <- function(fit) {
  n <- NROW(fit$person)
  anchor <- fit$encoding$person_anchor
  free <- if (length(anchor) == n) !is.finite(anchor) else rep(TRUE, n)
  if (length(fit$person$MeasureState) == n)
    free <- free & !(fit$person$MeasureState %in% c("fixed_anchor", "unobserved"))
  free
}

# Automatic refinement is checked at the fit level. For a manually selected
# rule a missing check (including older saved fits) cannot certify an EAP.
.mfrm_person_quadrature_blocked <- function(fit, eap = FALSE) {
  n <- NROW(fit$person)
  if (!identical(fit$method, "MML") || !(eap || identical(fit$score_method, "EAP")) ||
      !is.null(fit[["quadrature_check"]])) return(rep(FALSE, n))
  free <- .mfrm_integrated_persons(fit)
  check <- fit[["person_quadrature_check"]]
  if (!identical(check$Person, fit$person$Person) || !is.logical(check$blocked) ||
      length(check$blocked) != n || anyNA(check$blocked)) return(free)
  free & check$blocked
}

# The reliability ratio uses every posterior SD. Dropping unverified
# persons would silently change the population summarized by the ratio.
.mfrm_eap_reliability <- function(fit, readiness = .mfrm_readiness(fit)) {
  if (!identical(fit$method, "MML") || !isTRUE(readiness$ready) ||
      nzchar(.mfrm_person_record_hold(fit)) ||
      any(.mfrm_person_quadrature_blocked(fit, eap = TRUE))) return(NA_real_)
  free <- .mfrm_integrated_persons(fit)
  if (sum(free) < 2L || length(fit$person$EAP) != length(free) ||
      length(fit$person$PosteriorSD) != length(free)) return(NA_real_)
  e <- fit$person$EAP[free]
  s <- fit$person$PosteriorSD[free]
  if (any(!is.finite(e) | !is.finite(s) | s <= 0)) return(NA_real_)
  v <- stats::var(e)
  total <- v + mean(s^2)
  if (is.finite(total) && total > 0) v / total else NA_real_
}

.mfrm_person_quad_tolerance <- c(eap = 1e-4, posterior_sd = 1e-3)

.mfrm_person_quad_differences <- function(coarse, fine, free) {
  n <- length(free)
  out <- cbind(eap = numeric(n), posterior_sd = numeric(n))
  if (!any(free)) return(out)
  out[free, ] <- Inf
  valid <- function(x) length(x$EAP) == n && length(x$PosteriorSD) == n
  if (!valid(coarse) || !valid(fine) || !identical(coarse$Person, fine$Person)) return(out)
  ok <- free & is.finite(coarse$EAP) & is.finite(fine$EAP) &
    is.finite(coarse$PosteriorSD) & coarse$PosteriorSD > 0 &
    is.finite(fine$PosteriorSD) & fine$PosteriorSD > 0
  out[ok, 1L] <- abs(coarse$EAP[ok] - fine$EAP[ok])
  out[ok, 2L] <- abs(coarse$PosteriorSD[ok] - fine$PosteriorSD[ok]) / fine$PosteriorSD[ok]
  out
}

.mfrm_check_manual_person_quadrature <- function(fit) {
  if (!identical(fit$method, "MML") || is.null(fit$encoding) || length(fit$error)) return(fit)
  start <- proc.time()[[3L]]
  free <- .mfrm_integrated_persons(fit)
  orders <- integer()
  person <- fit$person
  tolerance <- .mfrm_person_quad_tolerance
  if (any(free) && isTRUE(fit$converged) && .mfrm_step_prediction_ready(fit)) {
    # Hold every calibration parameter fixed, including the regression and
    # population SD. Compare to an adaptive reference and check it in turn.
    orders <- c(31L, 63L)
    evaluate <- function(order) {
      ctrl <- fit$control
      if (isTRUE(ctrl$adaptive_quad) && ctrl$quad_points == order) return(person)
      ctrl$adaptive_quad <- TRUE
      ctrl$quad_points <- order
      ctrl$warm_init <- as.double(fit$xi)
      ctrl$posterior_only <- TRUE
      out <- mfrm_cpp_fast_fit_spec(fit$encoding, ctrl)
      out$Person <- fit$encoding$person_levels
      out
    }
    reference <- evaluate(orders[2L])
    diffs <- pmax(.mfrm_person_quad_differences(person, reference, free),
                  .mfrm_person_quad_differences(evaluate(orders[1L]), reference, free))
  } else {
    diffs <- .mfrm_person_quad_differences(person, NULL, free)
  }
  blocked <- diffs[, 1L] > tolerance[1L] | diffs[, 2L] > tolerance[2L]
  fit$person_quadrature_check <- list(
    Person = person$Person, blocked = blocked, differences = diffs, tolerance = tolerance,
    adaptive_orders = orders,
    status = if (!any(free)) "exact_fixed_abilities" else if (any(blocked))
      "person_quadrature_not_verified" else "stable_at_checked_orders"
  )
  fit$population$eap_reliability <- .mfrm_eap_reliability(fit, fit$readiness)
  fit$elapsed_sec <- fit$elapsed_sec + (proc.time()[[3L]] - start)
  fit
}

.mfrm_refresh_inference <- function(fit, readiness = .mfrm_readiness(fit)) {
  # Post-fit checks can invalidate tables built by the optimizer.
  fit$readiness <- readiness
  if (identical(fit$method, "MML"))
    fit$population$eap_reliability <- .mfrm_eap_reliability(fit, fit$readiness)
  fit$summary$InferenceReady <- fit$readiness$ready
  fit$summary$InferenceStatus <- fit$readiness$status
  .mfrm_check_local_results(fit)
}

.mfrm_check_local_results <- function(fit) {
  check <- if (is.null(fit[["person_intervals"]])) fit$readiness else
    .mfrm_test_readiness(fit, fit$readiness)
  if (!check$ready) {
    if (NROW(fit$explanatory))
      fit$explanatory <- .mfrm_checked_terms(fit$explanatory, fit, check)
    if (NROW(fit$interactions))
      fit$interactions <- .mfrm_checked_interactions(fit, check)
    if (NROW(fit$local_bias))
      fit$local_bias <- .mfrm_local_results(fit$local_bias, check,
        "BiasEstimate", "BiasSE", c("BiasSE", "tStat", "pValue"))
  }
  fit
}

.mfrm_eval_quad_step <- function(fit, fine, q, next_q, adaptive_flag, previous = NULL, fresh = FALSE, deferred = NULL) {
  coarse_cov <- fit$xi_covariance_model
  fine_cov <- fine$xi_covariance_model
  parameter_delta <- covariance_delta <- standard_error_delta <- Inf
  same_size <- is.numeric(fit$xi) && is.numeric(fine$xi) && length(fit$xi) == length(fine$xi)
  fixed <- same_size && !length(fine$xi) &&
    identical(dim(coarse_cov), c(0L, 0L)) && identical(dim(fine_cov), c(0L, 0L))
  if (fixed) {
    # No structural quantities can change. Check the posterior moments below.
    parameter_delta <- covariance_delta <- standard_error_delta <- 0
  } else if (same_size && length(fine$xi) && all(is.finite(fit$xi)) && all(is.finite(fine$xi))) {
    parameter_delta <- max(abs(fine$xi - fit$xi) / pmax(1, abs(fine$xi)))
  }
  if (identical(dim(coarse_cov), dim(fine_cov)) && length(fine_cov) &&
      all(is.finite(coarse_cov)) && all(is.finite(fine_cov)) &&
      all(diag(coarse_cov) > 0) && all(diag(fine_cov) > 0)) {
    coarse_se <- sqrt(diag(coarse_cov))
    fine_se <- sqrt(diag(fine_cov))
    standard_error_delta <- max(abs(coarse_se - fine_se) / fine_se)
    covariance_delta <- max(abs(coarse_cov - fine_cov) / outer(fine_se, fine_se))
  }
  # A refinement can lose an identified step calibration. Keep its diagnostics
  # and mark the comparison unstable without requesting withheld predictions.
  expected_delta <- Inf
  exp_fine <- NULL
  if (.mfrm_step_prediction_ready(fit) && .mfrm_step_prediction_ready(fine)) {
    # Refinement tolerance is in model steps, independent of the grade unit.
    expected_index <- function(x) {
      if (is.null(x$rating_levels)) return(fitted(x))
      drop(fitted(x, type = "probs") %*% (seq_along(x$rating_levels) - 1L))
    }
    exp_fine <- expected_index(fine)
    exp_coarse <- previous$expected %||% expected_index(fit)
    if (all(is.finite(exp_fine)) && all(is.finite(exp_coarse)))
      expected_delta <- max(abs(exp_fine - exp_coarse))
  }
  metrics <- c(
    standard_error = standard_error_delta,
    covariance = covariance_delta,
    parameter = parameter_delta,
    expected_score = expected_delta,
    loglik_per_rating = if (is.finite(fine$loglik) && is.finite(fit$loglik)) abs(fine$loglik - fit$loglik)/fit$n_obs else Inf
  )
  tolerance <- c(standard_error = 1e-3, covariance = 1e-3, parameter = 1e-4, expected_score = 1e-4, loglik_per_rating = 1e-6)
  # Similar structural estimates or predicted grades do not guarantee
  # similar posterior spreads, even with freely estimated calibration.
  diffs <- .mfrm_person_quad_differences(fit$person, fine$person, .mfrm_integrated_persons(fit))
  metrics <- c(metrics, eap = max(diffs[, 1L]), posterior_sd = max(diffs[, 2L]))
  tolerance <- c(tolerance, .mfrm_person_quad_tolerance)
  within_tol <- all(is.finite(metrics)) && all(metrics <= tolerance)
  stable <- isTRUE(fit$converged) && isTRUE(fine$converged) && within_tol
  # Only an adjacent comparison in this same sequence can reuse the fine
  # predictions. A withheld comparison clears the vector.
  if (!is.null(previous)) previous$expected <- if (!stable) exp_fine
  if (!is.null(deferred) && stable)
    fine <- .mfrm_finish_result(fine, deferred, refinement = TRUE)
  fine$quadrature_check <- list(
    orders = c(as.integer(q), as.integer(next_q)),
    selected_order = as.integer(next_q),
    quadrature_mode = if (isTRUE(adaptive_flag)) "adaptive" else "fixed",
    differences = metrics,
    tolerance = tolerance,
    within_tolerance = within_tol,
    stable = stable,
    status = if (stable) "stable_at_checked_orders" else "quadrature_review_required"
  )
  if (!is.null(deferred) && !stable) return(fine)
  # Only a just-formatted fit has a current audit. Stable integration
  # adds no hold. Recheck unstable, withheld and externally supplied fits.
  if (fresh && stable && isTRUE(fine$readiness$ready)) {
    .mfrm_validate_fit(fine)
    .mfrm_refresh_inference(fine, fine$readiness)
  } else .mfrm_refresh_inference(fine)
}

.mfrm_run_quad_sequence <- function(fit, adaptive, limit, initial = fit$control$quad_points) {
  cur <- fit
  if (isTRUE(adaptive) && !isTRUE(cur$control$adaptive_quad)) {
    ctrl0 <- cur$control
    ctrl0$quad_points <- as.integer(initial)
    ctrl0$adaptive_quad <- TRUE
    ctrl0$warm_init <- if (isTRUE(fit$converged) && all(is.finite(fit$xi))) as.double(fit$xi) else numeric(0)
    t0 <- proc.time()[[3L]]
    raw0 <- mfrm_cpp_fast_fit_spec(cur$encoding, ctrl0)
    cur <- .mfrm_format_result(cur$encoding, raw0, cur$method, cur$score_method,
      ctrl0$xtreme, ctrl0, cur$elapsed_sec + proc.time()[[3L]] - t0,
      refinement = TRUE, cached_audits = .mfrm_quad_cached_audits(cur))
  }
  if (!isTRUE(adaptive) && !isTRUE(cur$converged)) {
    cur$quadrature_check <- list(
      orders = initial, selected_order = initial, quadrature_mode = "fixed",
      stable = FALSE, status = "initial_fit_not_converged", history = list()
    )
    return(.mfrm_refresh_inference(cur))
  }
  history <- list()
  previous <- new.env(parent = emptyenv())
  while (2 * as.double(cur$control$quad_points) + 1 <= limit) {
    cur <- .mfrm_refine_quadrature_once(cur, previous, limit)
    history[[length(history) + 1L]] <- cur$quadrature_check
    if (isTRUE(cur$quadrature_check$stable)) break
    if (!isTRUE(adaptive) && !isTRUE(cur$converged)) break
  }
  # A converged adaptive fit at the end of the regular sequence may be checked
  # at one further order. Decide the order before running it and record the
  # extended limit with the result.
  regular_limit <- limit
  next_order <- 2 * as.double(cur$control$quad_points) + 1
  if (isTRUE(adaptive) && !isTRUE(cur$quadrature_check$stable) &&
      isTRUE(cur$converged) && length(cur$quadrature_check$differences) &&
      all(is.finite(cur$quadrature_check$differences)) &&
      next_order > limit && next_order <= .Machine$integer.max) {
    limit <- next_order
    cur <- .mfrm_refine_quadrature_once(cur, previous)
    history[[length(history) + 1L]] <- cur$quadrature_check
  }
  cur$quadrature_check$initial_order <- initial
  cur$quadrature_check$regular_maximum_order <- regular_limit
  cur$quadrature_check$maximum_order <- limit
  cur$quadrature_check$quadrature_mode <- if (isTRUE(adaptive)) "adaptive" else "fixed"
  cur$quadrature_check$history <- history
  cur
}

.mfrm_refine_quadrature <- function(fit) {
  initial <- fit$control$quad_points
  if (isTRUE(fit$encoding$all_persons_anchored)) {
    fit$quadrature_check <- list(
      orders = initial, selected_order = initial,
      initial_order = initial, maximum_order = initial,
      quadrature_mode = "exact_fixed_abilities",
      stable = TRUE, history = list(),
      status = "exact_fixed_abilities"
    )
    return(.mfrm_refresh_inference(fit))
  }
  limit <- max(255, 2 * as.double(initial) + 1)
  if (!isTRUE(fit$converged) || !.mfrm_step_prediction_ready(fit)) {
    fit$quadrature_check <- list(
      orders = initial, selected_order = initial,
      initial_order = initial, maximum_order = limit,
      quadrature_mode = if (isTRUE(fit$control$adaptive_quad)) "adaptive" else "fixed",
      stable = FALSE, history = list(),
      status = if (isTRUE(fit$converged)) "step_calibration_unavailable" else "initial_fit_not_converged"
    )
    return(.mfrm_refresh_inference(fit))
  }
  if (isTRUE(fit$control$adaptive_quad)) {
    out <- .mfrm_run_quad_sequence(fit, adaptive = TRUE, limit = limit)
  } else {
    fixed_res <- .mfrm_run_quad_sequence(fit, adaptive = FALSE, limit = limit)
    if (isTRUE(fixed_res$quadrature_check$stable)) {
      out <- fixed_res
    } else {
      warm_seed <- if (isTRUE(fixed_res$converged)) fixed_res else fit
      adap_res <- .mfrm_run_quad_sequence(warm_seed, adaptive = TRUE, limit = limit, initial = initial)
      adap_res$quadrature_check$fixed_history <- fixed_res$quadrature_check$history
      out <- if (isTRUE(adap_res$converged) || !isTRUE(fixed_res$converged)) adap_res else fixed_res
    }
  }
  if (!isTRUE(out$quadrature_check$stable))
    warning("MML estimates, predictions or covariance changed across quadrature orders; increase quad_points and review quadrature_check before inference.", call. = FALSE)
  out
}

# A local quadrature sensitivity check, not a bound on integration error or coverage.
.mfrm_refine_quadrature_once <- function(fit, previous = NULL, limit = 0) {
  q <- fit$control$quad_points
  if (!is.finite(q) || q < 5L || q > (.Machine$integer.max - 1)/2)
    stop("Automatic quadrature requires a valid initial order of at least five.", call. = FALSE)
  control <- fit$control
  control$quad_points <- as.integer(2*q + 1)
  control$warm_init <- if (isTRUE(fit$converged) && all(is.finite(fit$xi))) as.double(fit$xi) else numeric(0)
  t0 <- proc.time()[[3L]]
  raw <- mfrm_cpp_fast_fit_spec(fit$encoding, control)
  # An unstable interior order is immediately superseded. Its predictions,
  # covariance and posterior moments still enter every adjacent comparison.
  # A step design needs the full audit before predictions are available.
  defer <- !is.null(previous) && 2 * as.double(control$quad_points) + 1 <= limit &&
    isTRUE(raw$converged) && fit$model %in% c("RSM", "PCM") &&
    is.null(fit$encoding$step_design) && !length(fit$encoding$interaction_meta)
  fine <- .mfrm_format_result(fit$encoding, raw, fit$method, fit$score_method,
    control$xtreme, control, fit$elapsed_sec + proc.time()[[3L]] - t0,
    refinement = TRUE, cached_audits = .mfrm_quad_cached_audits(fit), defer_inference = defer)
  .mfrm_eval_quad_step(fit, fine, q, control$quad_points, control$adaptive_quad, previous,
    fresh = TRUE, deferred = if (defer) raw)
}

.mfrm_run_quad_sequence_batch <- function(fits_sub, adaptive, limits, initials, threads = 1L) {
  n <- length(fits_sub)
  if (!n) return(fits_sub)
  cur_list <- fits_sub

  if (isTRUE(adaptive)) {
    need0 <- which(!vapply(cur_list, function(x) isTRUE(x$control$adaptive_quad), logical(1)))
    if (length(need0)) {
      encs0 <- lapply(need0, function(i) cur_list[[i]]$encoding)
      ctrls0 <- lapply(need0, function(i) {
        f <- cur_list[[i]]
        c0 <- f$control
        c0$quad_points <- as.integer(initials[i])
        c0$adaptive_quad <- TRUE
        c0$warm_init <- if (isTRUE(f$converged) && all(is.finite(f$xi))) as.double(f$xi) else numeric(0)
        c0
      })
      t0 <- proc.time()[[3L]]
      raws0 <- mfrm_cpp_fast_batch_warm_list(encs0, ctrls0, threads)
      dt0 <- (proc.time()[[3L]] - t0) / length(need0)
      for (pos in seq_along(need0)) {
        i <- need0[pos]
        f <- cur_list[[i]]
        cur_list[[i]] <- .mfrm_format_result(
          f$encoding, raws0[[pos]], f$method, f$score_method,
          ctrls0[[pos]]$xtreme, ctrls0[[pos]], f$elapsed_sec + dt0,
          refinement = TRUE, cached_audits = .mfrm_quad_cached_audits(f)
        )
      }
    }
  }

  early_stop <- rep(FALSE, n)
  if (!isTRUE(adaptive)) {
    non_conv <- which(!vapply(cur_list, function(x) isTRUE(x$converged), logical(1)))
    for (i in non_conv) {
      cur <- cur_list[[i]]
      cur$quadrature_check <- list(
        orders = initials[i], selected_order = initials[i], quadrature_mode = "fixed",
        stable = FALSE, status = "initial_fit_not_converged", history = list()
      )
      cur_list[[i]] <- .mfrm_refresh_inference(cur)
      early_stop[i] <- TRUE
    }
  }

  histories <- replicate(n, list(), simplify = FALSE)
  previous <- replicate(n, new.env(parent = emptyenv()), simplify = FALSE)
  reg_limits <- limits
  eff_limits <- limits
  active <- which(!early_stop)

  step_batch <- function(idx_vec) {
    qs <- vapply(idx_vec, function(i) cur_list[[i]]$control$quad_points, numeric(1))
    if (any(!is.finite(qs) | qs < 5L | qs > (.Machine$integer.max - 1) / 2)) {
      stop("Automatic quadrature requires a valid initial order of at least five.", call. = FALSE)
    }
    encs <- lapply(idx_vec, function(i) cur_list[[i]]$encoding)
    ctrls <- lapply(seq_along(idx_vec), function(pos) {
      f <- cur_list[[idx_vec[pos]]]
      ctrl <- f$control
      ctrl$quad_points <- as.integer(2 * qs[pos] + 1)
      ctrl$warm_init <- if (isTRUE(f$converged) && all(is.finite(f$xi))) as.double(f$xi) else numeric(0)
      ctrl
    })
    t0 <- proc.time()[[3L]]
    raws <- mfrm_cpp_fast_batch_warm_list(encs, ctrls, threads)
    dt <- (proc.time()[[3L]] - t0) / length(idx_vec)
    for (pos in seq_along(idx_vec)) {
      i <- idx_vec[pos]
      f <- cur_list[[i]]
      ctrl <- ctrls[[pos]]
      fine <- .mfrm_format_result(
        f$encoding, raws[[pos]], f$method, f$score_method,
        ctrl$xtreme, ctrl, f$elapsed_sec + dt,
        refinement = TRUE, cached_audits = .mfrm_quad_cached_audits(f)
      )
      fine <- .mfrm_eval_quad_step(f, fine, qs[pos], ctrl$quad_points, ctrl$adaptive_quad, previous[[i]], fresh = TRUE)
      histories[[i]][[length(histories[[i]]) + 1L]] <<- fine$quadrature_check
      cur_list[[i]] <<- fine
    }
  }

  while (length(active)) {
    active <- active[vapply(active, function(i) {
      2 * as.double(cur_list[[i]]$control$quad_points) + 1 <= eff_limits[i]
    }, logical(1))]
    if (!length(active)) break
    step_batch(active)
    active <- active[vapply(active, function(i) {
      f <- cur_list[[i]]
      !isTRUE(f$quadrature_check$stable) && (isTRUE(adaptive) || isTRUE(f$converged))
    }, logical(1))]
  }

  if (isTRUE(adaptive)) {
    ext <- which(!early_stop & vapply(seq_len(n), function(i) {
      f <- cur_list[[i]]
      next_o <- 2 * as.double(f$control$quad_points) + 1
      !isTRUE(f$quadrature_check$stable) && isTRUE(f$converged) &&
        length(f$quadrature_check$differences) > 0L &&
        all(is.finite(f$quadrature_check$differences)) &&
        next_o > eff_limits[i] && next_o <= .Machine$integer.max
    }, logical(1)))
    if (length(ext)) {
      for (i in ext) eff_limits[i] <- 2 * as.double(cur_list[[i]]$control$quad_points) + 1
      step_batch(ext)
    }
  }

  for (i in which(!early_stop)) {
    cur <- cur_list[[i]]
    cur$quadrature_check$initial_order <- initials[i]
    cur$quadrature_check$regular_maximum_order <- reg_limits[i]
    cur$quadrature_check$maximum_order <- eff_limits[i]
    cur$quadrature_check$quadrature_mode <- if (isTRUE(adaptive)) "adaptive" else "fixed"
    cur$quadrature_check$history <- histories[[i]]
    cur_list[[i]] <- cur
  }
  cur_list
}

.mfrm_refine_quadrature_batch <- function(fits, threads = 1L) {
  if (length(fits) <= 1L) return(lapply(fits, .mfrm_refine_quadrature))
  n <- length(fits)
  out <- fits
  initials <- vapply(fits, function(f) as.integer(f$control$quad_points), integer(1))
  limits <- pmax(255, 2 * as.double(initials) + 1)
  all_anc <- vapply(fits, function(f) isTRUE(f$encoding$all_persons_anchored), logical(1))
  conv <- vapply(fits, function(f) isTRUE(f$converged) && .mfrm_step_prediction_ready(f), logical(1)) & !all_anc
  is_adap <- vapply(fits, function(f) isTRUE(f$control$adaptive_quad), logical(1))

  for (i in which(!conv)) out[[i]] <- .mfrm_refine_quadrature(fits[[i]])

  idx_adap <- which(conv & is_adap)
  if (length(idx_adap)) {
    out[idx_adap] <- .mfrm_run_quad_sequence_batch(
      out[idx_adap], adaptive = TRUE, limits = limits[idx_adap],
      initials = initials[idx_adap], threads = threads
    )
  }

  idx_fixed <- which(conv & !is_adap)
  if (length(idx_fixed)) {
    fixed_res <- .mfrm_run_quad_sequence_batch(
      out[idx_fixed], adaptive = FALSE, limits = limits[idx_fixed],
      initials = initials[idx_fixed], threads = threads
    )
    unstable_rel <- which(!vapply(fixed_res, function(f) isTRUE(f$quadrature_check$stable), logical(1)))
    if (length(unstable_rel)) {
      u_abs <- idx_fixed[unstable_rel]
      warm_seeds <- lapply(unstable_rel, function(r_pos) {
        fr <- fixed_res[[r_pos]]
        if (isTRUE(fr$converged)) fr else fits[[idx_fixed[r_pos]]]
      })
      adap_res <- .mfrm_run_quad_sequence_batch(
        warm_seeds, adaptive = TRUE, limits = limits[u_abs],
        initials = initials[u_abs], threads = threads
      )
      for (pos in seq_along(unstable_rel)) {
        r_pos <- unstable_rel[pos]
        fr <- fixed_res[[r_pos]]
        ar <- adap_res[[pos]]
        ar$quadrature_check$fixed_history <- fr$quadrature_check$history
        fixed_res[[r_pos]] <- if (isTRUE(ar$converged) || !isTRUE(fr$converged)) ar else fr
      }
    }
    out[idx_fixed] <- fixed_res
  }

  for (i in which(conv)) {
    if (!isTRUE(out[[i]]$quadrature_check$stable)) {
      warning("MML estimates, predictions or covariance changed across quadrature orders; increase quad_points and review quadrature_check before inference.", call. = FALSE)
    }
  }
  out
}

.mfrm_threads <- function(threads) {
  if (!is.numeric(threads) || length(threads) != 1L || !is.finite(threads) ||
      threads < 1 || threads > .Machine$integer.max || threads != floor(threads))
    stop("threads must be a positive integer.", call. = FALSE)
  limit <- tolower(Sys.getenv("_R_CHECK_LIMIT_CORES_", ""))
  as.integer(if (nzchar(limit) && !limit %in% c("false", "no", "0")) min(threads, 2L) else threads)
}

.mfrm_describe_numeric <- function(x) {
  x <- x[is.finite(x)]
  n <- length(x)
  center <- if (n) mean(x) else NA_real_
  spread <- stats::sd(x)
  z <- if (is.finite(spread) && spread > 0) (x - center) / spread else NA_real_
  data.frame(vars = 1L, n = n, mean = center, sd = spread,
    median = if (n) stats::median(x) else NA_real_, min = if (n) min(x) else NA_real_,
    max = if (n) max(x) else NA_real_, range = if (n) diff(range(x)) else NA_real_,
    skew = mean(z^3), kurtosis = mean(z^4) - 3, se = spread / sqrt(n), row.names = "X1")
}

.mfrm_finish_batch <- function(fit_block, n, integration, return_fits, started,
                               facet_shrinkage, facet_prior_sd, threads = 1L,
                               ids = NULL, FUN = NULL, record = FALSE, invalid = NULL) {
  # Resolve the common support before partitioning. Keep the original order
  # (including invalid inputs) and defer callbacks until all fits are ready.
  fits <- if (length(invalid)) invalid else vector("list", n)
  good <- which(vapply(fits, is.null, logical(1)))
  compact <- function(f, i) {
    list(part = .mfrm_batch_reduce(f, i, ids[i], NULL, FALSE, record),
         assumption = f$population$fixed_assumption, events = f$encoding$row_events,
         state = if (!is.null(f$encoding)) .mfrm_joint_wald(f, f$readiness), error = f$error)
  }
  if (!return_fits && length(invalid))
    for (i in setdiff(seq_along(fits), good)) fits[[i]] <- compact(fits[[i]], i)
  width <- if (return_fits) n else 8L
  notices <- list()
  defer <- function(w) {
    notices[[length(notices) + 1L]] <<- w
    invokeRestart("muffleWarning")
  }
  run <- function(index) {
    block <- fit_block(index)
    if (identical(integration, "auto"))
      block <- withCallingHandlers(.mfrm_refine_quadrature_batch(block, threads), warning = defer)
    else block <- lapply(block, .mfrm_check_manual_person_quadrature)
    if (identical(facet_shrinkage, "empirical_bayes"))
      block <- lapply(block, .mfrm_activate_eb_facets, facet_prior_sd = facet_prior_sd)
    if (return_fits) lapply(block, .mfrm_check_facet_sandwich) else
      lapply(seq_along(index), function(j) compact(block[[j]], good[index[j]]))
  }
  if (n) for (start in seq.int(1L, n, by = width)) {
    index <- seq.int(start, min(n, start + width - 1L))
    fits[good[index]] <- run(index)
  }
  for (w in notices) warning(w)
  # Different retained levels can make the same anchors partial in only some replicates.
  assumptions <- lapply(fits, function(fit) if (return_fits) fit$population$fixed_assumption else fit$assumption)
  distinct <- unique(assumptions)
  for (assumption in distinct) .mfrm_warn_fixed_population(assumption)
  states <- unique(unlist(lapply(fits, function(f)
    if (!return_fits) f$state else if (!is.null(f$encoding)) .mfrm_joint_wald(f, f$readiness))))
  for (state in setdiff(states, "regular")) .mfrm_warn_joint(state)
  err_idx <- which(vapply(fits, function(x) !is.null(x$error) && nzchar(x$error), logical(1)))
  err_df <- if (length(err_idx)) {
    data.frame(
      Replicate = as.integer(err_idx),
      Error = vapply(fits[err_idx], function(x) as.character(x$error), character(1)),
      stringsAsFactors = FALSE
    )
  }
  if (!is.null(err_df)) {
    warning(sprintf("Batch estimation failed in %d of %d replicate(s) (replicate %s): %s",
                    nrow(err_df), length(fits), paste(err_df$Replicate, collapse = ", "),
                    err_df$Error[1L]), call. = FALSE)
  }
  parts <- if (return_fits) lapply(seq_along(fits), function(i)
    .mfrm_batch_reduce(fits[[i]], i, ids[i], FUN, TRUE, record)) else lapply(fits, `[[`, "part")
  out <- .mfrm_batch_collect(parts, ids, return_fits)
  if (!is.null(err_df)) {
    err_df$ReplicateID <- (ids %||% as.character(seq_along(fits)))[err_df$Replicate]
    attr(out, "errors") <- err_df
  }
  if (return_fits) {
    attr(out, "elapsed_sec") <- proc.time()[[3L]] - started
    return(out)
  }
  attr(out, "row_events") <- stats::setNames(lapply(fits, `[[`, "events"), out$ReplicateID)
  names(assumptions) <- out$ReplicateID
  if (length(distinct) == 1L) attr(out, "fixed_population") <- distinct[[1L]]
  if (length(distinct) > 1L) attr(out, "population_assumptions_by_replicate") <- assumptions
  out
}
