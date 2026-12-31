# A coordinate can move while all fitted response probabilities stay fixed.
# Keep raw coefficients for likelihood calculations and estimable contrasts.
.mfrm_facet_shifts <- function(fit, flat, i) {
  lay <- fit$xi_layout
  cols <- lay$facet_start[i] + seq_len(lay$facet_len[i])
  m <- .mfrm_facet_basis(fit$encoding, i) %*% flat[cols, , drop = FALSE]
  rownames(m) <- fit$encoding$facet_levels[[i]]
  m
}

.mfrm_checked_facets <- function(fit, tb = fit$facets, comparison = FALSE) {
  if (!NROW(tb) || (!is.null(fit$error) && nzchar(fit$error))) return(tb)
  if (.mfrm_gmfrm_unidentified(fit)) tb <- .mfrm_clear_fair_scores(tb)
  flat <- NULL
  if (identical(fit$method, "JML")) {
    audit <- .mfrm_current_boundary(fit)
    flat <- audit$flat
    if (length(flat) && length(audit$units)) flat <- flat / audit$units
  } else if (identical(fit$method, "CML")) {
    loc <- .mfrm_current_location_rank(fit)
    if (loc$rank < loc$columns) flat <- loc$conditional_flat %||% .mfrm_cml_flat(fit)
  } else if (identical(fit$method, "MML")) {
    loc <- .mfrm_current_location_rank(fit)
    flat <- loc$population_flat
  }
  within <- comparison && identical(fit$method, "MML") && loc$within_rank < (loc$informative_columns %||% loc$columns)
  if (!length(flat) && !within) return(tb)
  enc <- fit$encoding
  hold <- logical(nrow(tb))
  fair_hold <- logical(nrow(tb))
  for (i in seq_along(enc$base_facets)) {
    rows <- which(tb$Facet == enc$base_facets[i])
    if (length(flat)) {
      shifts <- .mfrm_facet_shifts(fit, flat, i)
      moves <- rowSums(abs(shifts) > 1e-8) > 0L
      # Fair averages for another facet depend on the reference levels here.
      if (any(moves)) fair_hold[tb$Facet != enc$base_facets[i]] <- TRUE
    }
    if (!length(rows)) next
    ix <- match(tb$Level[rows], enc$facet_levels[[i]])
    if (length(flat)) hold[rows] <- moves[ix]
    if (within) {
      lay <- fit$xi_layout
      cols <- lay$facet_start[i] + seq_len(lay$facet_len[i])
      basis <- .mfrm_facet_basis(enc, i)[ix, , drop = FALSE]
      hold[rows] <- hold[rows] | !.mfrm_within_person_contrasts(fit, basis, cols)
    }
  }
  fields <- c("Estimate", "MLEEstimate", "ModelSE", "RealSE", "SandwichSE", "FairM", "FairZ")
  if (any(hold)) for (nm in intersect(fields, names(tb))) tb[[nm]][hold] <- NA_real_
  if (any(fair_hold)) for (nm in intersect(c("FairM", "FairZ"), names(tb))) tb[[nm]][fair_hold] <- NA_real_
  tb
}

.mfrm_boundary_origin_rows <- function(fit, tb, rank_checked = FALSE) {
  n <- if (is.data.frame(tb)) nrow(tb) else 0L
  if (!n || !all(c("Facet", "Level") %in% names(tb))) {
    return(list(unest = logical(n), shifted = logical(n), fixed = logical(n),
                shifted_facets = character(0)))
  }
  el_st <- if ("ElementStatus" %in% names(tb)) {
    as.character(tb$ElementStatus)
  } else {
    lf <- .mfrm_readiness(fit)$local$facets
    if (is.data.frame(lf) && nrow(lf) && all(c("Facet", "Level", "ElementStatus") %in% names(lf))) {
      key_tb <- paste(tb$Facet, tb$Level, sep = "\r")
      key_lf <- paste(lf$Facet, lf$Level, sep = "\r")
      as.character(lf$ElementStatus[match(key_tb, key_lf)])
    } else {
      rep(NA_character_, n)
    }
  }
  enc <- fit$encoding
  # Method comparisons check the exact location basis first. A component
  # label by itself can also flag the identified partner of a fixed rater.
  unest <- !is.na(el_st) & el_st %in% c("boundary_separated", "unobserved",
                                       if (!rank_checked) "rank_unidentified")
  fixed <- .mfrm_fixed_facet_rows(enc, tb)
  fixed <- (!is.na(fixed) & fixed) | (!is.na(el_st) & el_st == "fixed_by_design")
  shifted <- logical(n)
  ga <- enc$group_anchors
  ga_fcol <- if (is.data.frame(ga)) intersect(c("Facet", "facet"), names(ga))[1L] else NA_character_
  ga_lcol <- if (is.data.frame(ga)) intersect(c("Level", "level", "Element", "element"), names(ga))[1L] else NA_character_
  ga_gcol <- if (is.data.frame(ga)) intersect(c("Group", "group"), names(ga))[1L] else NA_character_
  ga_ok <- is.data.frame(ga) && nrow(ga) > 0L && !is.na(ga_fcol) && !is.na(ga_lcol) && !is.na(ga_gcol)
  for (i in seq_along(enc$base_facets)) {
    fnm <- enc$base_facets[i]
    rows <- which(as.character(tb$Facet) == fnm)
    if (!length(rows)) next
    sep_rows <- rows[!is.na(el_st[rows]) & el_st[rows] == "boundary_separated"]
    if (!length(sep_rows)) next
    sep_levels <- as.character(tb$Level[sep_rows])
    is_noncenter <- length(enc$facet_noncenter) >= i && isTRUE(enc$facet_noncenter[i] == 1L)
    facet_wide_centering <- !is_noncenter &&
      (identical(enc$centering_scope, 1L) || identical(enc$centering_policy, "facet"))
    has_indiv_anchor <- length(enc$anchor_fixed) >= i && any(enc$anchor_fixed[[i]] == 1L)
    clean_groups <- character(0)
    contaminated_levels <- character(0)
    if (ga_ok) {
      ga_sub <- ga[as.character(ga[[ga_fcol]]) == fnm, , drop = FALSE]
      if (nrow(ga_sub)) {
        lv_f <- as.character(tb$Level[rows])
        est_lv_f <- lv_f[!unest[rows]]
        grp_split <- split(as.character(ga_sub[[ga_lcol]]), as.character(ga_sub[[ga_gcol]]))
        for (gnm in names(grp_split)) {
          g_lvs <- unique(grp_split[[gnm]])
          if (any(g_lvs %in% sep_levels)) {
            contaminated_levels <- union(contaminated_levels, g_lvs)
          } else if (any(g_lvs %in% est_lv_f)) {
            clean_groups <- c(clean_groups, gnm)
          }
        }
      }
    }
    has_independent_origin <- !facet_wide_centering && (has_indiv_anchor || length(clean_groups) > 0L)
    if (!has_independent_origin) {
      hit <- rows[!unest[rows] & !fixed[rows]]
      if (length(hit)) shifted[hit] <- TRUE
    } else {
      if (!is_noncenter) {
        ga_levels_f <- if (ga_ok) {
          unique(as.character(ga[[ga_lcol]][as.character(ga[[ga_fcol]]) == fnm]))
        } else {
          character(0)
        }
        rem_levels <- as.character(tb$Level[rows])[!fixed[rows] & !(as.character(tb$Level[rows]) %in% ga_levels_f)]
        if (any(rem_levels %in% sep_levels)) {
          contaminated_levels <- union(contaminated_levels, rem_levels)
        }
      }
      if (length(contaminated_levels)) {
        hit <- rows[!unest[rows] & !fixed[rows] & (as.character(tb$Level[rows]) %in% contaminated_levels)]
        if (length(hit)) shifted[hit] <- TRUE
      }
    }
  }
  list(unest = unest, shifted = shifted, fixed = fixed,
       shifted_facets = unique(as.character(tb$Facet[shifted])))
}

.mfrm_boundary_origin_facets <- function(fit, tb) {
  .mfrm_boundary_origin_rows(fit, tb)$shifted_facets
}

.mfrm_report_facet_locations <- function(fit, tb = fit$facets, show_fixed = TRUE, comparison = FALSE) {
  if (missing(tb) && identical(fit$method, "MML"))
    tb <- .mfrm_check_facet_sandwich(fit)$facets
  tb <- .mfrm_checked_facets(fit, tb, comparison = comparison)
  if (!NROW(tb)) return(tb)
  fixed <- .mfrm_fixed_facet_rows(fit$encoding, tb)
  if (show_fixed) tb$Fixed <- fixed
  origin <- .mfrm_boundary_origin_rows(fit, tb, rank_checked = comparison)
  mask <- origin$unest | origin$shifted
  if (any(mask)) {
    for (nm in intersect(c("Estimate", "MLEEstimate", "FairZ"), names(tb)))
      tb[[nm]][mask] <- NA_real_
    # The centred Fair(M) can remain invariant under a common shift.
    if ("FairM" %in% names(tb)) tb$FairM[origin$unest] <- NA_real_
  }
  if (.mfrm_failed_calibration(fit, fit$readiness))
    for (nm in intersect(c("FairM", "FairZ"), names(tb))) tb[[nm]][] <- NA_real_
  for (nm in intersect(c("ModelSE", "RealSE", "SandwichSE"), names(tb)))
    tb[[nm]][fixed | mask] <- NA_real_
  tb
}

.mfrm_require_population <- function(fit) {
  if (!identical(fit$method, "MML"))
    stop(errorCondition(paste0("Population parameters apply only to MML calibrations (`method = 'MML'`). ",
      "This fit uses ", fit$method, ". Use `component = 'person'` in confint() for individual scores."),
      class = "mfrm_no_population", method = fit$method))
  if (isTRUE(fit$encoding$all_persons_anchored))
    stop(errorCondition(paste0("All observed persons have fixed ability anchors. ",
      "No population distribution was estimated. Use `component = 'person'` for fixed benchmark values."),
      class = "mfrm_no_population", method = fit$method))
}

.mfrm_check_interval_basis <- function(fit, part, se_type) {
  if (se_type == "real" && !part %in% c("facets", "person"))
    stop("Real SE is available for facets and persons.", call. = FALSE)
  if (se_type == "sandwich" && (fit$method != "MML" || part == "person"))
    stop(errorCondition(paste0("Sandwich SE requires MML structural or population parameters. ",
      "This fit uses ", fit$method, " and you requested '", part,
      "'. Use `se_type = 'model'` only if model-based uncertainty suits your analysis."),
      class = "mfrm_unsupported_se", method = fit$method, component = part))
}

# Publication tables use the same interval calculation as confint(fit).
.mfrm_parameter_table <- function(fit, component, se_type, conf.level) {
  fit <- .mfrm_refresh_steps(fit)
  enc <- fit$encoding
  part <- switch(component, raters = "facets", persons = "person", component)
  if (!part %in% c("facets", "person", "steps", "slopes", "population", "explanatory", "interactions"))
    stop("Select facets, raters, persons, steps, slopes, population, explanatory or interactions for a fitted model.", call. = FALSE)
  if (part == "population") .mfrm_require_population(fit)
  .mfrm_check_interval_basis(fit, part, se_type)
  .mfrm_validate_interval_level(conf.level)
  if (part == "population") {
    tb <- .mfrm_check_facet_sandwich(fit)$population$table
    if (is.null(tb)) {
      fixed_reason <- .mfrm_fixed_population(fit)$reason_code %||% "population_variance_fixed"
      st_lbl <- paste0("Fixed by constraint (", fixed_reason, ")")
      return(data.frame(
        Group = c("Population", "Population"),
        Level = c("(Intercept)", "SD"),
        Parameter = c("Latent mean", "Standard deviation"),
        Scale = c("Ability mean (logits)", "Ability SD (logits)"),
        Estimate = c(0, as.numeric(fit$population$sigma)),
        SE = c(NA_real_, NA_real_),
        Lower = c(NA_real_, NA_real_),
        Upper = c(NA_real_, NA_real_),
        Status = c("Fixed by constraint (population_mean_fixed)", st_lbl),
        row.names = NULL, check.names = FALSE
      ))
    }
  } else {
    tb <- switch(part, facets = .mfrm_checked_facets(fit),
                 slopes = .mfrm_slope_display(fit), fit[[part]])
  }
  n <- NROW(tb)
  if (n == 0L) {
    return(data.frame(Group = character(0), Level = character(0), Parameter = character(0),
                      Scale = character(0), Estimate = numeric(0), SE = numeric(0),
                      Lower = numeric(0), Upper = numeric(0), Status = character(0),
                      row.names = NULL, check.names = FALSE))
  }
  fixed <- rep(FALSE, n)
  supported <- identified <- rep(TRUE, n)
  if (part == "steps") {
    group <- if (enc$model_code == 1L) paste("Steps within", .mfrm_step_label(enc)) else "Shared steps"
    level <- tb$ScaleLevel
    term <- paste(tb$FromCategory, "to", tb$ToCategory)
    scale <- if (isTRUE(enc$slope_formula == 1L)) "Step offset (response logits)" else "Step offset (logits)"
    fixed <- rowSums(abs(.mfrm_step_basis(enc, fit$xi_layout))) == 0
    supported <- tb$Supported
    identified <- tb$Identified
  } else if (part == "slopes") {
    group <- tb$Facet
    level <- tb$Level
    term <- "Discrimination"
    scale <- "Fitted discrimination (back-transformed interval)"
    for (i in seq_along(enc$slope_facets)) {
      rows <- which(group == enc$slope_facets[i])
      ix <- match(level[rows], enc$facet_levels[[match(enc$slope_facets[i], enc$facets)]])
      fixed[rows] <- rowSums(abs(enc$slope_B[[i]]))[ix] == 0
    }
  } else if (part == "person") {
    group <- "Person"
    level <- tb$Person
    fixed <- is.finite(enc$person_anchor[match(level, enc$person_levels)])
    term <- fit$score_method
    scale <- "Ability (logits)"
  } else if (part == "population") {
    group <- "Population"
    level <- tb$Term
    term <- ifelse(tb$Term == "SD", "Standard deviation", "Latent regression")
    scale <- ifelse(tb$Term == "SD", "Ability SD (logits)", "Ability shift (logits)")
    fixed <- (tb$Term == "SD") & isTRUE(enc$fix_pop_sd)
  } else if (part == "explanatory") {
    group <- tb$Facet
    level <- tb$Term
    term <- "Explanatory covariate"
    scale <- "Logits"
  } else if (part == "interactions") {
    group <- tb$Interaction
    level <- paste0(tb$LevelA, " x ", tb$LevelB)
    term <- "Interaction"
    scale <- "Logits"
  } else {
    group <- tb$Facet
    level <- tb$Level
    term <- "Location"
    scale <- ifelse(tb$Sign < 0, "Logits (subtracted)", "Logits (added)")
    if (isTRUE(enc$slope_formula == 1L)) scale <- sub("Logits", "Response logits", scale, fixed = TRUE)
    fixed <- .mfrm_fixed_facet_rows(enc, tb)
  }
  ready <- .mfrm_test_readiness(fit)
  review <- part != "person" && identical(.mfrm_joint_wald(fit, ready), "review")
  ci <- if (ready$ready || review) stats::confint(fit, component = part, level = conf.level, se_type = se_type) else
    matrix(NA_real_, n, 2L)
  se <- tb[[switch(se_type, model = "ModelSE", real = "RealSE", sandwich = "SandwichSE")]]
  status <- rep("Estimated", n)
  status[!is.finite(ci[, 1L]) | !is.finite(ci[, 2L])] <- "Interval unavailable"
  if (part == "person") {
    why <- .mfrm_person_interval_reason(fit)
    status[nzchar(why)] <- why[nzchar(why)]
  }
  if (!ready$ready && !review) status[] <- paste("Review:", paste(ready$reason_codes, collapse = ", "))
  if (part %in% c("facets", "population") && se_type == "sandwich" && ready$ready) {
    why <- attr(ci, "reason_code", exact = TRUE)
    reason <- if (part == "facets") "single_person_facet" else "single_person_regression"
    status[rownames(ci) %in% names(why)[why == reason]] <- reason
  }
  if (part == "facets" && "MLEEstimate" %in% names(tb)) status[] <- "Shrunken estimate; interval unavailable"
  status[fixed] <- switch(part, person = "fixed_by_design",
                          population = "Fixed by constraint (population_variance_fixed)", "Fixed by constraint")
  status[!identified] <- "Unidentified"
  status[!supported] <- "Outside rubric support"
  se[status != "Estimated"] <- NA_real_
  ci[status != "Estimated", ] <- NA_real_
  if (review) status[status == "Estimated"] <- "Review: scale_weakly_identified"
  est_out <- as.numeric(tb$Estimate)
  if (part == "facets") {
    mask_info <- .mfrm_boundary_origin_rows(fit, tb)
    if (any(mask_info$unest | mask_info$shifted)) {
      mask_all <- mask_info$unest | mask_info$shifted
      est_out[mask_all] <- NA_real_
      se[mask_all] <- NA_real_
      ci[mask_all, ] <- NA_real_
      status[mask_info$unest] <- ifelse(
        nzchar(status[mask_info$unest]),
        paste0("Not estimable; ", status[mask_info$unest]),
        "Not estimable"
      )
      status[mask_info$shifted] <- ifelse(
        nzchar(status[mask_info$shifted]),
        paste0("Origin shifted; ", status[mask_info$shifted]),
        "Origin shifted"
      )
    }
  }
  df <- data.frame(Group = as.character(rep_len(group, n)), Level = as.character(level), Parameter = rep_len(term, n),
    Scale = rep_len(scale, n), Estimate = est_out, SE = as.numeric(se),
    Lower = ci[, 1L], Upper = ci[, 2L], Status = status, row.names = NULL, check.names = FALSE)
  if (component == "raters") {
    rater <- .mfrm_rater_name(fit)
    if (is.null(rater)) stop("Cannot identify a rater facet. Select component = 'facets'.", call. = FALSE)
    df <- df[df$Group == rater, , drop = FALSE]
  }
  df
}

.mfrm_se_label <- function(fit, component, se_type) {
  if (component == "persons" && fit$score_method == "EAP" && se_type == "model") return("Posterior SD")
  switch(se_type, model = "Model SE", real = "Real SE", sandwich = "Sandwich SE")
}

.mfrm_labeled_parameter_table <- function(fit, component, basis, level) {
  df <- .mfrm_parameter_table(fit, component, basis, level)
  names(df)[6:8] <- c(.mfrm_se_label(fit, component, basis),
                      paste0(100 * level, "% lower"), paste0(100 * level, "% upper"))
  df
}

.mfrm_models_table <- function(fits, component, se_type, conf.level, digits, nested) {
  labels <- names(fits)
  if (length(fits) < 2L || is.null(labels) || anyNA(labels) || any(!nzchar(trimws(labels))) ||
      anyDuplicated(labels) || !all(vapply(fits, inherits, logical(1), "mfrm_fit")))
    stop("Supply a list of at least two fitted models with unique nonempty names.", call. = FALSE)
  if (component == "comparison") {
    cmp <- do.call(compare_mfrm, c(unname(fits), list(labels = labels, nested = nested, warn_constraints = FALSE)))
    t <- summary(cmp)$table
    t$Persons <- vapply(fits, function(f) as.integer(f$n_person), integer(1))
    t$Inference <- vapply(fits, function(f) {
      r <- .mfrm_readiness(f)
      paste(c(r$status, r$reason_codes), collapse = " ")
    }, character(1))
    t$ICComparison <- if (cmp$comparison_basis$ic_comparable) "Comparable" else paste("Differences unavailable", cmp$comparison_basis$ic_reason)
    if (nested) {
      t$LRT <- cmp$comparison_basis$lrt_status
      if (NROW(cmp$lrt)) {
        at <- match(cmp$lrt$Complex, labels)
        t$LRT <- "Reference"
        p <- trimws(format.pval(cmp$lrt$pValue, digits = max(1L, digits)))
        t$LRT[at] <- sprintf("vs %s: chi-square = %s, df = %d, p %s", cmp$lrt$Simpler,
          format(round(cmp$lrt$ChiSq, digits), trim = TRUE), cmp$lrt$df,
          ifelse(startsWith(p, "<"), p, paste("=", p)))
      }
    }
    t <- .tidymfrm_round_df(t[setdiff(names(t), "Model")], digits)
    out <- data.frame(Statistic = names(t), check.names = FALSE)
    for (i in seq_along(fits)) out[[paste("Model", labels[i])]] <- unlist(lapply(t, function(v) as.character(v[i])), use.names = FALSE)
    return(out)
  }
  if (nested) stop("Select component = 'comparison' to request nested tests.", call. = FALSE)
  # Equal level labels alone do not identify a common origin, sign or logit unit.
  scale_spec <- function(fit) {
    e <- fit$encoding
    fields <- c("base_facets", "facets", "rating_min", "rating_max", "rating_levels", "facet_levels", "facet_signs",
      "anchor_fixed", "anchor_val", "facet_noncenter", "centering_scope", "custom_facet_d0",
      "custom_facet_B", "pop_mode", "fixed_sigma", "pop_col_names")
    fields <- c(fields, "pop_X_mat", "has_custom_step_map", "custom_step_d0", "custom_step_B")
    list(spec = e[fields], fixed_regression_sd = isTRUE(e$fix_pop_sd), observations = .mfrm_observation_basis(e))
  }
  ref <- scale_spec(fits[[1L]])
  if (!all(vapply(fits[-1L], function(f) identical(scale_spec(f), ref), logical(1)))) {
    diffs <- character(0)
    for (f in fits[-1L]) {
      cur <- scale_spec(f)
      if (!identical(cur$observations, ref$observations)) diffs <- c(diffs, "retained observations")
      if (!identical(cur$spec[c("base_facets", "facets", "facet_levels")], ref$spec[c("base_facets", "facets", "facet_levels")]))
        diffs <- c(diffs, "facets/levels")
      if (!identical(cur$spec[c("rating_min", "rating_max", "rating_levels")], ref$spec[c("rating_min", "rating_max", "rating_levels")]))
        diffs <- c(diffs, "rubric range")
      if (!identical(cur$spec$facet_signs, ref$spec$facet_signs))
        diffs <- c(diffs, "facet signs")
      if (!identical(cur$spec[c("anchor_fixed", "anchor_val", "facet_noncenter", "centering_scope")],
                     ref$spec[c("anchor_fixed", "anchor_val", "facet_noncenter", "centering_scope")]))
        diffs <- c(diffs, "anchors/origin centering")
      if (!identical(cur$spec[c("pop_mode", "fixed_sigma", "pop_col_names", "pop_X_mat")],
                     ref$spec[c("pop_mode", "fixed_sigma", "pop_col_names", "pop_X_mat")]) ||
          !identical(cur$fixed_regression_sd, ref$fixed_regression_sd))
        diffs <- c(diffs, "population specification")
      if (!identical(cur$spec[c("custom_facet_d0", "custom_facet_B", "has_custom_step_map", "custom_step_d0", "custom_step_B")],
                     ref$spec[c("custom_facet_d0", "custom_facet_B", "has_custom_step_map", "custom_step_d0", "custom_step_B")]))
        diffs <- c(diffs, "facet/step constraints")
    }
    diff_lbl <- if (length(diffs)) paste0(" (differing: ", paste(unique(diffs), collapse = ", "), ")") else ""
    stop("Side-by-side parameters require matching observations, facet coding, rubric and identification", diff_lbl,
         ". Use separate parameter tables or component = 'comparison' (or compare_mfrm() / anova() for model fit).",
         call. = FALSE)
  }
  generalized <- Filter(function(f) NROW(f$slopes) > 0L, fits)
  if (length(generalized) > 1L) {
    slope_spec <- function(f) f$encoding[c("slope_facets", "slope_formula", "slope_reference", "slope_d0", "slope_B")]
    if (!all(vapply(generalized[-1L], function(f) identical(slope_spec(f), slope_spec(generalized[[1L]])), logical(1))))
      stop("Discrimination coding differs. Use separate parameter tables or component = 'comparison'.", call. = FALSE)
  }
  keys <- c("Group", "Level", "Parameter", "Scale")
  rows <- lapply(fits, function(f) {
    d <- .mfrm_parameter_table(f, component, se_type, conf.level)
    nums <- lapply(d[c("Estimate", "SE", "Lower", "Upper")], function(v)
      ifelse(is.finite(v), formatC(v, format = "f", digits = digits), "NA"))
    value <- if (nrow(d)) paste0(nums$Estimate, " (", nums$SE, ") [", nums$Lower, ", ", nums$Upper, "]") else character()
    review <- d$Status != "Estimated"
    value[review] <- paste(nums$Estimate[review], d$Status[review], sep = " / ")
    data.frame(d[keys], Value = value, check.names = FALSE)
  })
  result <- unique(do.call(rbind, unname(lapply(rows, `[`, keys))))
  for (i in seq_along(rows)) {
    column <- paste0(labels[i], " / ", fits[[i]]$method, " / ", .mfrm_se_label(fits[[i]], component, se_type), " / ", 100 * conf.level, "% interval")
    right <- rows[[i]]
    names(right)[names(right) == "Value"] <- column
    result <- .mfrm_left_join(result, right, by = keys)
    result[[column]][is.na(result[[column]])] <- "Not in model"
  }
  result
}
