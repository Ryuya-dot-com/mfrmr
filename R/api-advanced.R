


analyze_dff <- function(fit, facet, group, data = NULL, focal = NULL,
    method = c("mml_lrt", "cml_lrt", "raju_welch", "mh", "logistic"),
    df_method = c("facets", "classical"), min_obs = 10, p_adjust = "holm", threads = 1L,
    repeated = c("screen", "withhold"), reference = NULL,
    purify = FALSE, anchor_levels = NULL) {
    .mfrm_validate_fit(fit)
    min_obs <- .mfrm_validate_count(min_obs, "min_obs", lower = 1L)
    if (!is.logical(purify) || length(purify) != 1L || is.na(purify))
        stop("`purify` must be TRUE or FALSE.", call. = FALSE)
    if (!is.null(anchor_levels)) {
        if (!is.character(anchor_levels) || !length(anchor_levels) ||
            anyNA(anchor_levels) || any(!nzchar(trimws(anchor_levels))))
            stop("`anchor_levels` must be a non-empty character vector of level names.", call. = FALSE)
        if (anyDuplicated(anchor_levels))
            stop("`anchor_levels` must not contain duplicate level names.", call. = FALSE)
    }
    if (isTRUE(purify) && !is.null(anchor_levels))
        stop("Supply either `purify = TRUE` or `anchor_levels`, not both.", call. = FALSE)
    m <- match.arg(method)
    if ((isTRUE(purify) || !is.null(anchor_levels)) && !m %in% c("mml_lrt", "cml_lrt"))
        stop("`purify` and `anchor_levels` are supported only for `method = 'mml_lrt'` and `'cml_lrt'`.",
             call. = FALSE)
    .mfrm_analyze_dff(fit = fit, facet = facet, group = group, data = data, focal = focal,
        method = m, df_method = match.arg(df_method), min_obs = min_obs,
        p_adjust = p_adjust, threads = threads, repeated = match.arg(repeated),
        reference = reference, purify = purify, anchor_levels = anchor_levels)
}


.mfrm_cml_counts_saved <- function(tbl) {
    fields <- if ("ReferenceGroup" %in% names(tbl))
        c("InformativePersonsRef", "InformativePersonsFocal", "InformativeObsRef", "InformativeObsFocal")
    else c("InformativePersonsMin", "InformativeObsMin")
    all(fields %in% names(tbl))
}

# The order field was introduced with the split-refit checks. CML records
# a named NULL because its likelihood does not use quadrature. Earlier
# fits also had base_readiness, so that field alone is insufficient.
.mfrm_split_audited <- function(x) {
    if (!"quadrature_orders" %in% names(x) || is.null(x[["base_readiness"]]) ||
        !all(c("InferenceStatus", "InferenceReason") %in% names(x$table))) return(FALSE)
    q <- x[["quadrature_orders"]]
    if (identical(x$method, "cml_lrt")) return(is.null(q) && .mfrm_cml_counts_saved(x$table))
    # A design hold precedes both quadrature orders; there was no split fit.
    if (identical(x$method, "mml_lrt") && is.null(q) &&
        identical(x$base_readiness$reason_codes, "population_location_constrained") &&
        all(x$table$InferenceStatus == "review_required") && all(is.na(x$table$pValue))) return(TRUE)
    identical(x$method, "mml_lrt") && is.numeric(q) && length(q) == 2L &&
        all(is.finite(q)) && all(q > 0 & q == floor(q)) && q[2L] > q[1L]
}

.mfrm_dff_unidentified <- function(tbl) {
    grepl("(^|; *)(conditional_location_rank_deficient|no_informative_person_group)(;|$)",
          tbl[["InferenceReason"]] %||% rep("", nrow(tbl)))
}

.mfrm_review_saved_dff <- function(tbl, settings, split_audited, omnibus = NULL) {
    if (!NROW(tbl)) return(tbl)
    method <- settings[["method"]]
    label <- tbl[["Method"]]
    # Older pairwise tables carried their omnibus label even for Wald z tests.
    if (length(label) && all(c("ReferenceGroup", "FocalGroup", "df") %in% names(tbl))) {
        label <- as.character(label)
        wald <- is.infinite(tbl$df)
        label[wald & label %in% "MML_LRT"] <- "MML Wald z"
        label[wald & label %in% "CML_LRT"] <- "CML Wald z"
        label[wald & label %in% "Cumulative Logit LRT"] <- "Cumulative Logit Wald z"
        tbl$Method <- label
    }
    if (identical(method, "logistic") || any(label %in% c("Cumulative Logit LRT", "Cumulative Logit Wald z")) ||
        any(label %in% "Cumulative Logit Omnibus LRT")) {
        if (identical(settings[["logistic_audit"]], 1L)) return(tbl)
        reason <- "saved_logistic_needs_refit"
        if ("Contrast" %in% names(tbl)) tbl$Contrast[] <- NA
    } else if (identical(method, "mh") || any(label %in% "Mantel-Haenszel (Mean-Score)") ||
               any(label %in% "Generalized CMH (Mean-Score)")) {
        if (identical(settings[["mh_matching"]], "plan_total")) return(tbl)
        reason <- "saved_mh_needs_refit"
        if ("Contrast" %in% names(tbl)) tbl$Contrast[] <- NA
    } else if (any(method %in% c("mml_lrt", "cml_lrt")) ||
               any(label %in% c("MML_LRT", "CML_LRT", "MML Wald z", "CML Wald z"))) {
        # Older workflows saved a successful refit audit before the CML
        # screen distinguished informative totals from all retained rows.
        cml <- identical(method, "cml_lrt") || any(label %in% c("CML_LRT", "CML Wald z"))
        if (cml) {
            # A saved split may retain arbitrary locations even after its test was withheld.
            blocked <- .mfrm_dff_unidentified(tbl)
            if (NROW(omnibus))
                blocked <- blocked | tbl$Level %in% omnibus$Level[.mfrm_dff_unidentified(omnibus)]
            if (any(blocked)) {
                for (nm in intersect(c("EstRef", "EstFocal", "Contrast", "MaxAbsContrast", "MaxPair"), names(tbl)))
                    tbl[[nm]][blocked] <- NA
            }
        }
        if (isTRUE(split_audited) && (!cml || .mfrm_cml_counts_saved(tbl))) {
            # Previous split checks did not test whether the difference
            # depends on a single person. Only a sandwich-selected baseline
            # can propagate this uncertainty into the model-based tests.
            if (identical(method, "mml_lrt") && !"SandwichReason" %in% names(tbl) &&
                "SandwichP" %in% names(tbl)) {
                pur <- settings[["purification"]]
                if (isTRUE(pur$enabled) && identical(pur$criterion, "sandwich") &&
                    length(pur$split_elements))
                    return(.mfrm_withhold_dff(tbl, "saved_split_refits_need_review"))
                for (nm in grep("^Sandwich", names(tbl), value = TRUE)) tbl[[nm]][] <- NA
                tbl$SandwichReason <- "saved_sandwich_needs_refit"
            }
            return(tbl)
        }
        reason <- "saved_split_refits_need_review"
    } else return(tbl)
    .mfrm_withhold_dff(tbl, reason)
}

.mfrm_withhold_dff <- function(tbl, reason) {
    if (!NROW(tbl)) return(tbl)
    for (nm in intersect(c(.mfrm_dff_inference_fields, "pAdjGlobal", "OmnibusFlagged"), names(tbl)))
        tbl[[nm]][] <- NA
    tbl$InferenceStatus <- "review_required"
    prior <- tbl[["InferenceReason"]] %||% rep("", nrow(tbl))
    prior[is.na(prior) | !nzchar(prior)] <- reason
    add <- !grepl(reason, prior, fixed = TRUE)
    prior[add] <- paste(prior[add], reason, sep = "; ")
    tbl$InferenceReason <- prior
    tbl
}

# Group precision belongs to the element's split fit, not its row position.
.mfrm_dff_group_estimates <- function(groups, tbl) {
    if (!NROW(groups)) return(groups)
    i <- match(groups$Level, tbl$Level)
    if ("Estimate" %in% names(groups) && any(tbl[["Method"]] %in% "CML_LRT"))
        groups$Estimate[.mfrm_dff_unidentified(tbl)[i] %in% TRUE] <- NA_real_
    if (!"SE" %in% names(groups)) return(groups)
    ok <- tbl[["InferenceStatus"]][i] %in% "ready"
    if (!length(ok)) ok <- rep(FALSE, nrow(groups))
    # An isolated Welch cell failure need not invalidate the other local fits.
    if ("CellStatus" %in% names(groups)) {
        local <- tbl[["InferenceReason"]][i] %in% "test_statistic_unavailable"
        if (length(local)) ok <- ok | (local & groups$CellStatus %in% "converged")
    }
    groups$SE[!ok] <- NA_real_
    groups
}

.mfrm_dff_purification <- function(pur, tbl) {
    if (!isTRUE(pur$enabled)) return(pur)
    p <- if (identical(pur$criterion, "sandwich")) tbl$SandwichP else tbl$pValue
    if (any(is.finite(p))) return(pur)
    list(enabled = FALSE, iterations = NA_integer_, reason = "no_available_purification_test")
}

# Use the currently displayed table so a refreshed saved workflow cannot
# report a withheld test as part of the multiplicity adjustment.
.mfrm_dff_summary <- function(tbl, eligibility, settings) {
    if (is.null(tbl) && is.null(eligibility)) return(NULL)
    known <- !is.null(eligibility)
    is_mg <- identical(settings[["design"]], "multigroup") ||
        (known && "GroupsTotal" %in% names(eligibility))
    levels <- if (known) eligibility$Level else as.character(tbl$Level)
    index <- match(levels, tbl$Level)
    eligible <- if (known) eligibility$Eligible else rep(TRUE, length(levels))
    tested <- is.finite(tbl$pValue)[index] & !is.na(index)
    flagged <- (tbl[["Flagged"]] %||% rep(NA, NROW(tbl)))[index]
    reason <- if (known) eligibility$Reason else rep("", length(levels))
    withheld <- eligible & !tested
    inference <- tbl[["InferenceReason"]][index]
    reason[withheld] <- if (length(inference)) inference[withheld] else NA_character_
    status <- ifelse(!eligible, "excluded", ifelse(!tested, "unavailable",
        ifelse(is.na(flagged), "tested", ifelse(flagged, "flagged", "not_flagged"))))
    adj <- settings$p_adjust %||% NA_character_
    in_adj <- if (is.na(adj)) rep(NA, length(levels)) else tested & adj != "none"
    screen <- data.frame(Level = levels, Status = status, Reason = reason, InAdjustment = in_adj,
                         stringsAsFactors = FALSE)
    # Older objects do not record repeats across group labels.
    screen$RepeatedWithinPerson <- eligibility[["RepeatedWithinPerson"]] %||% rep(NA, length(levels))
    if (any(nzchar(tbl[["SandwichReason"]]), na.rm = TRUE))
        screen$SandwichReason <- tbl[["SandwichReason"]][index]
    strata <- settings$strata_counts
    if (!is.null(strata) && identical(settings[["mh_matching"]], "plan_total")) {
        k <- match(levels, strata$Level)
        for (field in setdiff(names(strata), "Level")) screen[[field]] <- strata[[field]][k]
    }
    method <- settings$method %||% NA_character_
    contrast_col <- if ("Contrast" %in% names(tbl)) tbl$Contrast else tbl[["MaxAbsContrast"]]
    max_abs <- if (!is.null(contrast_col) && any(is.finite(contrast_col))) {
        max(abs(contrast_col), na.rm = TRUE)
    } else NA_real_
    groups_vec <- settings[["groups"]]
    ref_val <- settings$reference %||% tbl[["ReferenceGroup"]][1L] %||%
        (if (length(groups_vec)) groups_vec[1L] else NA_character_)
    foc_val <- if (is_mg) NA_character_ else (settings$focal %||% tbl[["FocalGroup"]][1L] %||% NA_character_)
    ov <- data.frame(Method = method, Facet = settings$facet %||% tbl$Facet[1L] %||% NA_character_,
        Group = settings[["group"]] %||% NA_character_,
        Reference = ref_val,
        Focal = foc_val,
        Design = if (is_mg) "multigroup" else "pairwise",
        GroupCount = if (is_mg) (if (length(groups_vec)) length(groups_vec) else
            (if (known && "GroupsTotal" %in% names(eligibility)) eligibility$GroupsTotal[1L] else NA_integer_)) else 2L,
        Groups = if (is_mg && length(groups_vec)) paste(groups_vec, collapse = ", ") else
            paste(stats::na.omit(c(ref_val, foc_val)), collapse = ", "),
        ElementsTested = sum(tested), ElementsUnavailable = sum(withheld),
        Flagged = if (all(is.na(flagged))) NA_integer_ else sum(tested & flagged, na.rm = TRUE),
        MaxAbsContrast = max_abs,
        ElementsExcluded = if (known) sum(!eligible) else NA_integer_,
        ElementsTotal = if (known) length(levels) else NA_integer_,
        ElementsEligible = if (known) sum(eligible) else NA_integer_,
        MinObs = eligibility[["MinObs"]][1L] %||% NA_integer_, Adjustment = adj,
        AdjustmentN = sum(in_adj), ContrastUnit = if (is.na(method)) NA_character_ else
            if (method == "mh") "score points" else "logits", stringsAsFactors = FALSE)
    ov$RepeatedLevels <- sum(screen$RepeatedWithinPerson)
    ov$RepeatedPolicy <- settings[["repeated"]] %||% NA_character_
    min_p_elig <- if (known && any(eligible)) {
        if (identical(method, "cml_lrt")) {
            if (is_mg) eligibility[["InformativePersonsMin"]][eligible] else
                pmin(eligibility[["InformativePersonsRef"]][eligible],
                     eligibility[["InformativePersonsFocal"]][eligible])
        } else if ("PersonsMin" %in% names(eligibility)) {
            eligibility$PersonsMin[eligible]
        } else if (all(c("PersonsRef", "PersonsFocal") %in% names(eligibility))) {
            pmin(eligibility$PersonsRef[eligible], eligibility$PersonsFocal[eligible])
        } else integer(0)
    } else integer(0)
    # Zero is informative only when all eligible levels have person counts.
    counts_known <- known && length(min_p_elig) == sum(eligible) && all(is.finite(min_p_elig))
    ov$SinglePersonLevels <- if (counts_known) sum(min_p_elig == 1L) else NA_integer_
    ov$SmallGroupLevels <- if (counts_known) sum(min_p_elig >= 2L & min_p_elig <= 4L) else NA_integer_
    if ("MirrorLevel" %in% names(screen))
        ov$MirrorPairs <- sum(!is.na(screen$MirrorLevel)) %/% 2L
    persons <- if (identical(method, "mh") &&
                   (identical(settings[["mh_matching"]], "plan_total") || !any(eligible)))
        settings[["mh_persons"]]
    list(overview = ov, screening = screen, mh_persons = persons,
         review = .mfrm_dff_review(screen, eligibility %||% tbl, persons, settings[["support"]]))
}

summary.mfrm_dff <- function(object, ...) {
    audited <- .mfrm_split_audited(object)
    tbl <- .mfrm_review_saved_dff(object$table, object, audited)
    pw <- if (NROW(object[["pairwise"]])) {
        .mfrm_review_saved_dff(object[["pairwise"]], object, audited, tbl)
    } else object[["pairwise"]]
    flagged <- if ("Flagged" %in% names(tbl))
        tbl[!is.na(tbl$Flagged) & tbl$Flagged, , drop = FALSE]
    else tbl[FALSE, , drop = FALSE]
    dff <- .mfrm_dff_summary(tbl, object$eligibility, object)
    ov <- dff$overview
    out <- list(overview = ov, summary = ov, dif_table = tbl, table = tbl,
        omnibus = if (identical(object$design, "multigroup")) tbl else NULL,
        pairwise = pw, group_estimates = .mfrm_dff_group_estimates(object[["group_estimates"]], tbl),
        design = object$design %||% "pairwise", groups = object$groups,
        flagged = flagged, eligibility = object$eligibility, screening = dff$screening,
        support = object[["support"]], sign_note = object$sign_note, review = dff$review,
        purification = .mfrm_dff_purification(object[["purification"]], tbl), anchor_levels = object[["anchor_levels"]])
    out$logistic_audit <- object[["logistic_audit"]]
    out$mh_matching <- object[["mh_matching"]]
    out$mh_persons <- dff$mh_persons
    if (object$method %in% c("mml_lrt", "cml_lrt")) out$split_dff_audited <- audited
    structure(out, class = "summary.mfrm_dff")
}


print.summary.mfrm_dff <- function(x, ..., type = c("contrast", "support", "pairwise")) {
    tp <- match.arg(type)
    if (tp == "support") return(.mfrm_print_dff_support(x))
    ov <- x$overview
    settings <- list(method = ov$Method, facet = ov$Facet, group = ov$Group,
                     reference = ov$Reference, focal = ov$Focal, p_adjust = ov$Adjustment,
                     repeated = ov$RepeatedPolicy, logistic_audit = x[["logistic_audit"]],
                     mh_matching = x[["mh_matching"]], design = x[["design"]] %||% ov$Design,
                     groups = x[["groups"]], support = x[["support"]], purification = x[["purification"]])
    checked <- .mfrm_review_saved_dff(x$table, settings, x[["split_dff_audited"]])
    if (!is.null(x[["purification"]])) x$purification <- .mfrm_dff_purification(x$purification, checked)
    if (!is.null(x[["group_estimates"]])) x$group_estimates <- .mfrm_dff_group_estimates(x$group_estimates, checked)
    if (!identical(checked, x$table)) {
        x$table <- x$dif_table <- checked
        if (identical(settings$design, "multigroup")) x$omnibus <- checked
        x$flagged <- checked[which(checked[["Flagged"]] %in% TRUE), , drop = FALSE]
        current <- .mfrm_dff_summary(checked, x$eligibility, settings)
        ov <- x$overview <- x$summary <- current$overview
        x$screening <- current$screening
        x$mh_persons <- current$mh_persons
        x$review <- current$review
    }
    if (NROW(x$pairwise))
        x$pairwise <- .mfrm_review_saved_dff(x$pairwise, settings, x[["split_dff_audited"]], checked)
    if (tp == "pairwise") {
        if (!NROW(x$pairwise)) {
            cat("No multi-group pairwise follow-up table is stored for this DFF summary.\n")
            return(invisible(x))
        }
        cat(sprintf("DFF Pairwise Follow-Ups [%s | Facet: %s | Group: %s]\n",
                    ov$Method, ov$Facet, ov$Group))
        disp <- x$pairwise
        nc <- vapply(disp, is.numeric, logical(1))
        disp[nc] <- lapply(disp[nc], round, 4)
        print(disp, row.names = FALSE)
        return(invisible(x))
    }
    if (identical(ov$Design, "multigroup")) {
        cat(sprintf("Differential Facet Functioning Summary [%s | Facet: %s | Group: %s (%d groups: %s; omnibus)]\n",
                    ov$Method, ov$Facet, ov$Group, ov$GroupCount, ov$Groups))
    } else {
        cat(sprintf("Differential Facet Functioning Summary [%s | Facet: %s | Group: %s (%s vs %s)]\n", ov$Method,
            ov$Facet, ov$Group, ov$Reference, ov$Focal))
    }
    cat(sprintf("  %s: %d | Max |Contrast|: %.4f\n",
                .mfrm_dff_flag_label(ov$Adjustment), ov$Flagged, ov$MaxAbsContrast))
    if (!is.null(x[["anchor_levels"]])) {
        cat("  Designated anchor levels:", paste(x[["anchor_levels"]], collapse = ", "), "\n")
    } else if (isTRUE(x[["purification"]]$enabled)) {
        pf <- x[["purification"]]
        crit_lbl <- if (!is.null(pf$criterion) && nzchar(pf$criterion)) sprintf(" (%s)", pf$criterion) else ""
        cat(sprintf("  Purification%s: %s in %d step(s) | Split: %s | Anchor: %s\n",
                    crit_lbl,
                    if (isTRUE(pf$converged)) "converged" else "stopped",
                    pf$iterations,
                    if (length(pf$split_elements)) paste(pf$split_elements, collapse = ", ") else "(none)",
                    if (length(pf$anchor_elements)) paste(pf$anchor_elements, collapse = ", ") else "(none)"))
    }
    if (!is.null(x$sign_note) && nzchar(x$sign_note)) {
        cat("  Sign convention:", x$sign_note, "\n")
    }
    cat("\n")
    if (nrow(x$table) > 0L) {
        disp <- x$table
        nc <- vapply(disp, is.numeric, logical(1))
        disp[nc] <- lapply(disp[nc], round, 4)
        print(disp, row.names = FALSE)
    }
    .mfrm_print_dff_screen(x)
    if (identical(ov$Design, "multigroup") && NROW(x$pairwise)) {
        cat(sprintf("  Pairwise follow-ups: %d contrast(s) in $pairwise (use print(x, type = \"pairwise\")).\n",
                    nrow(x$pairwise)))
    }
    if (NROW(x[["review"]])) cat("  See summary(x)$review for decisions, group counts and next checks.\n")
    return(invisible(x))
}




compute_information <- function(fit, theta_range = c(-6, 6), theta_points = 201L, rating_plan = NULL, exposure_basis = c("unique_contexts", "observed_total",
    "per_person_average"), by = NULL) {
    .mfrm_validate_fit(fit)
    theta_points <- .mfrm_validate_count(theta_points, "theta_points", lower = 2L)
    if (!is.null(rating_plan) && !missing(exposure_basis))
        stop("A rating_plan already specifies one person's rating counts. Omit exposure_basis.", call. = FALSE)
    basis <- if (missing(exposure_basis))
        "unique_contexts"
    else match.arg(exposure_basis)
    return(.mfrm_information_fit(fit, theta_range, theta_points, rating_plan, basis, by))
}

# Match by ID across calibrations, as wave order and membership can differ.
.mfrm_unverified_drift_person <- function(reference, current, levels) {
    pending <- function(fit) fit$person$Person[.mfrm_person_quadrature_blocked(fit)]
    levels %in% c(pending(reference), pending(current))
}

.mfrm_wave_record_reason <- function(reference, current) {
    reasons <- unique(c(.mfrm_record_reason(reference), .mfrm_record_reason(current)))
    paste(reasons[nzchar(reasons)], collapse = "; ")
}

.mfrm_drift_record_hold <- function(reference, current) {
    reasons <- unique(c(.mfrm_person_record_hold(reference), .mfrm_person_record_hold(current)))
    paste(reasons[nzchar(reasons)], collapse = "; ")
}

anchor_to_baseline <- function(new_data, baseline_fit, person, facets, score, anchor_facets = NULL, include_person = FALSE,
    weight = NULL, model = NULL, method = NULL, anchor_policy = "warn", mml_integration = NULL, centering_scope = NULL,
    ..., drift_reference = NULL) {
    .mfrm_validate_fit(baseline_fit)
    if (!is.logical(include_person) || length(include_person) != 1L || is.na(include_person))
        stop("`include_person` must be TRUE or FALSE.", call. = FALSE)
    anchor_policy <- match.arg(anchor_policy, c("warn", "error", "silent"))
    # Resolve the same settings for retained-row matching and the linked fit.
    dots <- list(...)
    spec <- .mfrm_validate_spec_list(dots[["spec"]])
    control <- .mfrm_validate_control_list(dots[["control"]])
    direct <- c(names(match.call(expand.dots = FALSE))[-1L], names(dots))
    .mfrm_check_setting_sources(direct, spec, control)
    supplied <- c(names(dots), names(spec), names(control))
    if ("anchors" %in% supplied)
        stop("Use `anchor_facets` to select baseline anchors. For custom `anchors` use fit_mfrm().", call. = FALSE)
    model <- .mfrm_model_code(model %||% spec$model %||% baseline_fit$model)
    method <- method %||% spec$method %||% baseline_fit$method
    weight <- weight %||% spec$weight
    spec[c("model", "method", "weight")] <- NULL
    dots$spec <- spec
    if (include_person && (!method %in% c("JML", "JMLE", "MML") || !model %in% c("RSM", "PCM")))
        stop("`include_person = TRUE` requires ordinary RSM/PCM JML or MML.", call. = FALSE)
    base_enc <- baseline_fit$encoding
    base_pos <- base_enc$base_facets[base_enc$facet_signs[seq_along(base_enc$base_facets)] > 0]
    common_f <- intersect(facets, base_enc$base_facets)
    if ("positive_facets" %in% supplied) {
        raw_pos <- dots$positive_facets %||% spec$positive_facets
        user_pos <- if (is.null(raw_pos)) character(0) else as.character(raw_pos)
        if (any(!user_pos %in% facets))
            stop("`positive_facets` must name columns in `facets`.", call. = FALSE)
        if (any((common_f %in% user_pos) != (common_f %in% base_pos)))
            stop("Explicit `positive_facets` conflicts with the facet orientation of `baseline_fit`.", call. = FALSE)
    }
    anchor_tbl <- as.data.frame(make_anchor_table(baseline_fit, facets = anchor_facets, include_person = include_person))
    if (!nrow(anchor_tbl))
        stop("No anchors could be extracted from the baseline.", call. = FALSE)
    args <- c(list(data = new_data, person = person, facets = facets, score = score, weight = weight, model = model,
        method = method), dots)
    if (method == "MML" && model %in% c("RSM", "PCM") && identical(baseline_fit$method, "MML") &&
        !isTRUE(base_enc$all_persons_anchored) &&
        (identical(base_enc$pop_mode, 0L) || isTRUE(base_enc$fix_pop_sd)) &&
        !any(c("population_formula", "population_sd") %in% supplied)) {
        args$spec$population_sd <- base_enc$fixed_sigma
        if (isTRUE(base_enc$fix_pop_sd)) args$spec$population_formula <- base_enc$pop_formula
    }
    if (!"positive_facets" %in% supplied && length(intersect(facets, base_pos)) > 0L) {
        args$spec$positive_facets <- intersect(facets, base_pos)
    }
    if (!"person_score" %in% supplied && identical(method, baseline_fit$method) &&
        !is.null(baseline_fit$score_method) && baseline_fit$score_method %in% c("EAP", "WLE")) {
        args$person_score <- baseline_fit$score_method
    }
    if (length(base_enc$interaction_meta) > 0L && !any(c("facet_interactions", "formula") %in% supplied) &&
        is.null(drift_reference)) {
        base_int_pairs <- lapply(base_enc$interaction_meta, function(im) c(im$facet_a, im$facet_b))
        in_new <- vapply(base_int_pairs, function(pr) all(pr %in% facets), logical(1))
        if (any(!in_new)) {
            dropped <- vapply(base_int_pairs[!in_new], paste, character(1), collapse = ":")
            warning("Skipping baseline interaction term(s) whose facet(s) are absent from `facets`: ",
                    paste(dropped, collapse = ", "), ".", call. = FALSE)
        }
        if (any(in_new)) {
            args$facet_interactions <- base_int_pairs[in_new]
            base_int_policy <- baseline_fit$control$interaction_policy %||% base_enc$interaction_policy
            if (!is.null(base_int_policy) && !"interaction_policy" %in% supplied) {
                args$spec$interaction_policy <- base_int_policy
            }
            if (identical(base_int_policy, "regularized") &&
                !"interaction_prior_sd" %in% supplied &&
                isTRUE(baseline_fit$control$interaction_l2_pen > 0)) {
                args$control$interaction_prior_sd <- 1 / sqrt(baseline_fit$control$interaction_l2_pen)
            }
        }
    }
    if (!is.null(base_enc$step_design) && identical(model, baseline_fit$model)) {
        if (!setequal(facets, base_enc$base_facets))
            stop("The baseline step formula requires the same two facets.", call. = FALSE)
        if (!any(c("step_formula", "step_facet") %in% supplied))
            args$spec$step_formula <- base_enc$step_formula
        if (!is.null(drift_reference))
            stop("Drift reference comparisons are unavailable for two-facet steps.", call. = FALSE)
    } else if (!any(c("step_facet", "step_formula") %in% supplied) && identical(model, baseline_fit$model)) {
        args$step_facet <- if (identical(model, "GPCM"))
            baseline_fit$encoding$step_facet %||% "Common"
        else baseline_fit$encoding$step_facet
    }
    if (!any(c("facet_shrinkage", "facet_prior_sd") %in% supplied) &&
        identical(method, baseline_fit$method) &&
        isTRUE(baseline_fit$control$facet_l2_pen > 0)) {
        args$control$facet_shrinkage <- "laplace"
        args$control$facet_prior_sd <- 1 / sqrt(baseline_fit$control$facet_l2_pen)
    }
    if (identical(model, "GPCM") && identical(baseline_fit$model, "GPCM")) {
        if (!"slope_facet" %in% supplied) args$slope_facet <- base_enc$slope_facets
        families <- args$slope_facet %||% args$spec$slope_facet
        ref <- base_enc$slope_reference %||% base_enc$slope_facets[1L]
        if (!"slope_reference" %in% supplied && length(families) > 1L && ref %in% families)
            args$spec$slope_reference <- ref
        if (!"slope_type" %in% supplied) args$spec$slope_type <- base_enc$slope_type
        if (!"slope_prior_sd" %in% supplied && isTRUE(baseline_fit$control$slope_l2_pen > 0)) {
            args$control$slope_prior_sd <- 1 / sqrt(baseline_fit$control$slope_l2_pen)
        }
    }
    if (!is.null(base_enc$rating_levels) || "rating_levels" %in% supplied) {
        if (!"rating_levels" %in% supplied) args$rating_levels <- base_enc$rating_levels
        if (!identical(.mfrm_rating_scale(args$rating_levels %||% args$spec$rating_levels), base_enc$rating_levels))
            stop("Use the baseline rating_levels when anchoring new ratings.", call. = FALSE)
    } else {
        if (!"rating_min" %in% supplied) args$rating_min <- baseline_fit$rating_min
        if (!"rating_max" %in% supplied) args$rating_max <- baseline_fit$rating_max
    }
    # Linking reuses the rubric, never the earlier cohort's assignment records.
    rubric <- baseline_fit[["direction"]]
    if (is.null(base_enc$rating_levels)) {
        lo <- args[["rating_min"]] %||% args$spec[["rating_min"]]
        hi <- args[["rating_max"]] %||% args$spec[["rating_max"]]
        if (!isTRUE(lo == baseline_fit$rating_min) || !isTRUE(hi == baseline_fit$rating_max))
            stop("Use the original rating bounds for the baseline rubric, including unused categories.", call. = FALSE)
    }
    if (!is.null(rubric)) {
        chosen <- .mfrm_direction(args[["direction"]] %||% rubric, .mfrm_rating_values(base_enc), NULL, NULL)
        if (!identical(chosen, rubric))
            stop("Use the original direction and decision rule of baseline_fit when linking cohorts.", call. = FALSE)
        args$direction <- rubric
    }
    if (!"missing_codes" %in% supplied) args$spec$missing_codes <- base_enc$missing_codes
    if (!is.null(centering_scope))
        args$spec$centering_scope <- centering_scope
    if (!is.null(mml_integration))
        args$control$mml_integration <- mml_integration
    cols <- c(person, facets, score, weight)
    if (any(!cols %in% names(new_data)))
        stop("Missing rating columns in new_data.", call. = FALSE)
    matching_data <- .mfrm_recode_fit_input(new_data, person, facets, score, args$missing_codes %||% args$spec$missing_codes)
    input <- .mfrm_ingest_ratings(matching_data, person, facets, score, weight, base_enc$rating_levels)
    keep <- input$keep
    owner <- args$step_facet %||% args$spec$step_facet
    if (identical(model, baseline_fit$model) && !"category_support" %in% supplied &&
        (identical(owner, base_enc$step_facet) ||
         (is.null(base_enc$step_facet) && any(owner %in% c("Common", "RSM"))))) {
        restricted <- base_enc$step_cat_min > 0L | base_enc$step_cat_max < base_enc$n_cat - 1L
        if (!is.null(base_enc$step_facet))
            restricted <- restricted & base_enc$step_owners %in% input$data[[owner]][keep]
        if (any(restricted)) args$category_support <- data.frame(
            Level = base_enc$step_owners[restricted],
            Min = .mfrm_rating_values(base_enc)[base_enc$step_cat_min[restricted] + 1L],
            Max = .mfrm_rating_values(base_enc)[base_enc$step_cat_max[restricted] + 1L])
    }
    person_key <- if ("Person" %in% base_enc$base_facets) base_enc$person_col else "Person"
    target_key <- if ("Person" %in% facets) person else "Person"
    person_rows <- include_person & anchor_tbl$Facet == person_key
    anchor_tbl$Facet[person_rows] <- target_key
    present <- vapply(seq_len(nrow(anchor_tbl)), function(i) {
        f <- anchor_tbl$Facet[i]
        if (person_rows[i]) return(anchor_tbl$Level[i] %in% as.character(input$data[[person]][keep]))
        f %in% facets && anchor_tbl$Level[i] %in% as.character(input$data[[f]][keep])
    }, logical(1))
    if (any(!present)) {
        msg <- paste("Baseline anchor elements absent or unsupported in the retained ratings:", paste(paste(anchor_tbl$Facet[!present],
            anchor_tbl$Level[!present], sep = "/"), collapse = ", "))
        if (anchor_policy == "error")
            stop(msg, call. = FALSE)
        if (anchor_policy == "warn")
            warning(msg, call. = FALSE)
    }
    anchors_used <- anchor_tbl[present, , drop = FALSE]
    if (!nrow(anchors_used))
        stop("No baseline anchors are available in the retained ratings.", call. = FALSE)
    new_fit <- do.call(fit_mfrm, c(args, list(anchors = anchors_used)))
    saved_rater <- base_enc[["rating_records"]]$rater %||% baseline_fit[["workflow_rater"]]
    if (length(saved_rater) && saved_rater %in% facets)
        new_fit$workflow_rater <- .mfrm_rater_name(new_fit, saved_rater)
    drift_df <- data.frame(Facet = anchors_used$Facet, Level = anchors_used$Level, Baseline = anchors_used$Anchor,
        NewFree = NA_real_, SE_New = NA_real_, Drift = NA_real_, SE_Diff = NA_real_, Drift_SE_Ratio = NA_real_,
        Flag = NA, Status = "independent_reference_required", stringsAsFactors = FALSE)
    if (!is.null(drift_reference)) {
        if (!is.data.frame(drift_reference) || !all(c("Facet", "Level") %in% names(drift_reference)) || !nrow(drift_reference) ||
            anyNA(drift_reference[c("Facet", "Level")]) || anyDuplicated(drift_reference[c("Facet", "Level")])) {
            stop("Supply unique Facet and Level rows in drift_reference.", call. = FALSE)
        }
        ref <- merge(drift_reference[c("Facet", "Level")], anchors_used[c("Facet", "Level", "Anchor")], by = c("Facet",
            "Level"))
        if (nrow(ref) != nrow(drift_reference))
            stop("Drift reference elements require retained baseline anchors.", call. = FALSE)
        if (!identical(model, baseline_fit$model) || !identical(method, baseline_fit$method) || !model %in%
            c("RSM", "PCM") || length(baseline_fit$encoding$explanatory_meta) || length(baseline_fit$encoding$interaction_meta) ||
            (identical(base_enc$pop_mode, 1L) && !identical(base_enc$pop_col_names, "(Intercept)"))) {
            stop("Drift comparisons with reference anchors require the same additive RSM/PCM estimator and step structure.",
                call. = FALSE)
        }
        candidates <- .mfrm_match_elements(drift_df, ref)
        drift_df$Status[!is.na(candidates)] <- "reference_anchor"
        compare <- is.na(candidates) & drift_df$Facet %in% ref$Facet
        args$control$warn_connectivity <- NULL
        args$warn_connectivity <- FALSE
        nc <- args$noncenter_facet %||% args$spec$noncenter_facet %||% "Person"
        args$noncenter_facet <- NULL
        args$spec$noncenter_facet <- union(nc, intersect(ref$Facet, facets))
        reference_fit <- do.call(fit_mfrm, c(args, list(anchors = ref)))
        if (any(compare) && is.null(reference_fit$facets$MLEEstimate) && is.null(baseline_fit$facets$MLEEstimate) &&
            .mfrm_readiness(reference_fit)$ready && .mfrm_readiness(baseline_fit)$ready &&
            identical(reference_fit$encoding$step_facet, baseline_fit$encoding$step_facet) && identical(reference_fit$encoding$facet_signs,
            baseline_fit$encoding$facet_signs) && all(c(reference_fit$connectivity$n_subsets, baseline_fit$connectivity$n_subsets) ==
            1L)) {
            measured <- reference_fit$facets[c("Facet", "Level", "Estimate", "ModelSE")]
            if (include_person) measured <- rbind(measured, data.frame(Facet = target_key,
                Level = reference_fit$person$Person, Estimate = reference_fit$person$Estimate,
                ModelSE = reference_fit$person$ModelSE))
            idx <- .mfrm_match_elements(drift_df, measured)
            drift_df$NewFree[compare] <- measured$Estimate[idx[compare]]
            drift_df$SE_New[compare] <- measured$ModelSE[idx[compare]]
            pending <- include_person & compare & drift_df$Facet == target_key &
                .mfrm_unverified_drift_person(baseline_fit, reference_fit, drift_df$Level)
            hold <- .mfrm_drift_record_hold(baseline_fit, reference_fit)
            structural <- .mfrm_wave_record_reason(baseline_fit, reference_fit)
            if (nzchar(structural)) hold <- structural
            held <- compare & (nzchar(structural) | (include_person & drift_df$Facet == target_key & nzchar(hold)))
            drift_df$SE_New[pending | held] <- NA_real_
            drift_df$Drift[compare] <- drift_df$NewFree[compare] - drift_df$Baseline[compare]
            drift_df$SE_Diff[compare] <- drift_df$SE_New[compare]
            available <- compare & is.finite(drift_df$Drift) & is.finite(drift_df$SE_Diff) & drift_df$SE_Diff >
                0
            drift_df$Drift_SE_Ratio[available] <- abs(drift_df$Drift[available])/drift_df$SE_Diff[available]
            drift_df$Flag[available] <- abs(drift_df$Drift[available]) > 0.5 | drift_df$Drift_SE_Ratio[available] >
                2
            drift_df$Status[available] <- "conditional_on_baseline"
            drift_df$Status[compare & !available] <- "comparison_unavailable"
            drift_df$Status[held] <- hold
            drift_df$Status[pending] <- "person_quadrature_not_verified"
            if (any(pending))
                warning("Person drift inference withheld for unverified EAP quadrature. Refit with automatic integration.",
                        call. = FALSE)
        }
        else {
            drift_df$Status[compare] <- "comparison_unavailable"
            if (any(compare) && !isTRUE(reference_fit$converged)) {
                warning("Reference calibration did not converge. Drift inference is unavailable.", call. = FALSE)
                drift_df$Status[compare] <- "optimizer_not_converged"
            }
        }
    }
    return(structure(list(fit = new_fit, diagnostics = diagnose_mfrm(new_fit), baseline_anchors = anchor_tbl,
        drift = drift_df), class = c("mfrm_anchored_fit", "list")))
}

summary.mfrm_anchored_fit <- function(object, ...) {
    drift <- object$drift
    n_requested <- nrow(object$baseline_anchors)
    n_common <- nrow(drift)
    applied <- object$fit$encoding$anchor_application$individual
    n_anchored <- if (is.null(applied)) n_common else sum(applied$Status == "applied")
    n_available <- sum(!is.na(drift$Flag))
    n_flagged <- if (n_available) sum(drift$Flag, na.rm = TRUE) else NA_integer_
    .mfrm_validate_fit(object$fit)
    drift_summary <- if (n_common > 0L) {
        grp <- .mfrm_group_indices_list(drift, "Facet")
        tibble::tibble(
            Facet = grp$keys$Facet,
            N = lengths(grp$rows),
            N_Available = vapply(grp$rows, function(i) sum(is.finite(drift$Drift[i])), integer(1)),
            Mean_Drift = vapply(grp$rows, function(i) {
                d <- drift$Drift[i]
                if (any(is.finite(d))) mean(abs(d), na.rm = TRUE) else NA_real_
            }, numeric(1)),
            Max_Drift = vapply(grp$rows, function(i) {
                d <- drift$Drift[i]
                if (any(is.finite(d))) max(abs(d), na.rm = TRUE) else NA_real_
            }, numeric(1)),
            N_Flagged = vapply(grp$rows, function(i) {
                f <- drift$Flag[i]
                if (all(is.na(f))) NA_integer_ else as.integer(sum(f, na.rm = TRUE))
            }, integer(1)),
            N_Screened = vapply(grp$rows, function(i) sum(!is.na(drift$Flag[i])), integer(1))
        )
    } else {
        tibble::tibble()
    }
    flagged <- drift[!is.na(drift$Flag) & drift$Flag, , drop = FALSE]
    rownames(flagged) <- NULL
    out <- list(n_anchored = n_anchored, n_common = n_common, n_available = n_available, n_flagged = n_flagged,
        n_requested = n_requested,
        drift_summary = drift_summary, flagged = flagged,
        converged = isTRUE(object$fit$converged),
        optimizer_code_zero = isTRUE(object$fit$converged),
        convergence_status = if (isTRUE(object$fit$converged)) "converged" else "not_converged")
    class(out) <- "summary.mfrm_anchored_fit"
    out
}

.mfrm_match_elements <- function(x, lookup) {
    target <- data.frame(Facet = as.character(x$Facet), Level = as.character(x$Level),
                         stringsAsFactors = FALSE)
    index <- data.frame(Facet = as.character(lookup$Facet), Level = as.character(lookup$Level),
                        .pos = seq_len(nrow(lookup)), stringsAsFactors = FALSE)
    index <- index[!duplicated(index[c("Facet", "Level")]), , drop = FALSE]
    .mfrm_left_join(target, index, by = c("Facet", "Level"))$.pos
}

.mfrm_aligned_drift <- function(raw, covariance, alignment) {
    k <- length(raw)
    offset <- switch(alignment, mean = mean(raw), median = stats::median(raw), none = 0)
    drift <- raw - offset
    out <- list(offset = -offset, drift = drift, se = rep(NA_real_, k), p = rep(NA_real_, k))
    if (is.null(covariance)) return(out)
    if (alignment != "none" && (any(!is.finite(covariance)) || any(!is.finite(raw)))) return(out)
    if (alignment == "median") {
        # Gaussian null for independent calibrations. Re-estimate the median on
        # every draw, including ties and the non-smooth odd-K middle element.
        eig <- eigen(covariance, symmetric = TRUE)
        if (min(eig$values) < -1e-9 * max(1, eig$values)) return(out)
        root <- sweep(eig$vectors, 2L, sqrt(pmax(0, eig$values)), "*")
        draws <- with_preserved_rng_seed(104729L, root %*% matrix(stats::rnorm(k * 4096L), k))
        draws <- sweep(draws, 2L, apply(draws, 2L, stats::median))
        out$se <- apply(draws, 1L, stats::sd)
        out$p <- (1 + rowSums(abs(draws) >= abs(drift))) / (1 + ncol(draws))
    } else {
        variances <- if (alignment == "none") covariance else diag(covariance)
        if (alignment == "mean")
            variances <- variances - 2 * rowMeans(covariance) + mean(covariance)
        out$se <- sqrt(ifelse(variances >= -1e-12, pmax(0, variances), NA_real_))
        out$p <- 2 * stats::pnorm(-abs(drift / out$se))
    }
    out
}

# One wave unit expressed in reference units. Only fixed contrasts can identify
# this multiplier without fitting a scale transformation to the drift itself.
.mfrm_drift_unit <- function(ref, wave, supplied = NULL, persons = FALSE) {
    a <- ref$encoding
    b <- wave$encoding
    if (!identical(a$slope_type, b$slope_type))
        stop("Drift screening requires the same GMFRM slope placement across waves.", call. = FALSE)
    if (identical(a$slope_type, "ability_only") && !persons) return(1)
    if (identical(a$slope_type, "full_predictor")) {
        fixed <- function(enc, facet) {
            f <- match(facet, enc$base_facets)
            idx <- which(enc$anchor_fixed[[f]] == 1L)
            stats::setNames(enc$facet_signs[f] * enc$anchor_val[[f]][idx], enc$facet_levels[[facet]][idx])
        }
        u <- v <- numeric()
        for (facet in intersect(a$base_facets, b$base_facets)) {
            x <- fixed(a, facet)
            y <- fixed(b, facet)
            common <- intersect(names(x), names(y))
            if (length(common) < 2L) next
            u <- c(u, x[common] - mean(x[common]))
            v <- c(v, y[common] - mean(y[common]))
        }
        if (any(abs(c(u, v)) > 1e-8)) {
            i <- which.max(abs(v))
            factor <- supplied %||% unname(u[i] / v[i])
            if (!is.finite(factor) || factor <= 0 ||
                max(abs(u - factor * v)) > 1e-8 * max(1, abs(u)))
                stop("Common fixed anchors have incompatible spacings across waves.", call. = FALSE)
            return(factor)
        }
    }
    if (!is.null(supplied)) return(supplied)
    normalized <- function(enc) length(enc$slope_facets) > 0L && length(enc$slope_q) == length(enc$slope_facets) &&
        all(enc$slope_q < enc$facet_n_levels[enc$slope_facets0 + 1L])
    if (normalized(a) && normalized(b) && setequal(a$slope_facets, b$slope_facets) &&
        all(vapply(a$slope_facets, function(f) setequal(a$facet_levels[[f]], b$facet_levels[[f]]), logical(1))))
        return(1)
    stop("GMFRM drift requires a common scale unit. Supply known unit_factors or link through common distinct fixed anchors.", call. = FALSE)
}

# With ability-only slopes, shifting theta by d can move one intercept
# by a_r * d. Centering the intercept differences cannot undo this.
# Check the joint compatibility of explicit anchors. Substitute fixed
# levels first, so individual anchors alone need no dense constraint matrix.
.mfrm_drift_anchor_conflict <- function(a, b) {
    fixed <- function(enc, facet) {
        f <- match(facet, enc$base_facets)
        idx <- which(enc$anchor_fixed[[f]] == 1L)
        stats::setNames(enc$anchor_val[[f]][idx], enc$facet_levels[[f]][idx])
    }
    means <- function(enc, facet) {
        groups <- enc[["group_anchors"]]
        if (!NROW(groups)) return(list())
        g <- groups[groups$Facet == facet, , drop = FALSE]
        split(g, g$Group, drop = TRUE)
    }
    # A shift on a non-slope facet can also move the ability origin.
    for (facet in intersect(a$base_facets, b$base_facets)) {
        if (a$facet_signs[match(facet, a$base_facets)] != b$facet_signs[match(facet, b$base_facets)])
            stop("Facet signs must agree across waves: ", facet, call. = FALSE)
        x <- fixed(a, facet)
        y <- fixed(b, facet)
        common <- intersect(names(x), names(y))
        if (any(abs(x[common] - y[common]) > 1e-8 * pmax(1, abs(x[common]), abs(y[common]))))
            return(TRUE)
        groups <- c(means(a, facet), means(b, facet))
        if (!length(groups)) next
        values <- c(x, y[!names(y) %in% common])
        levels <- lapply(groups, function(g) unique(g$Level))
        free <- setdiff(unique(unlist(levels, use.names = FALSE)), names(values))
        lhs <- matrix(0, nrow = length(groups), ncol = length(free))
        rhs <- numeric(length(groups))
        for (i in seq_along(groups)) {
            members <- levels[[i]]
            idx <- match(members, free, nomatch = 0L)
            lhs[i, idx] <- 1 / length(members)
            rhs[i] <- groups[[i]]$GroupValue[1L] -
                sum(values[members[idx == 0L]]) / length(members)
        }
        # Different group partitions can fix the same linear combination.
        residual <- if (length(free)) qr.resid(qr(lhs), rhs) else rhs
        if (any(!is.finite(residual)) || any(abs(residual) > 1e-8 * pmax(1, abs(rhs))))
            return(TRUE)
    }
    FALSE
}

detect_anchor_drift <- function(fits, facets = NULL, drift_threshold = 0.5, flag_se_ratio = 2, reference = 1L,
    include_person = FALSE, alignment = c("mean", "median", "none"), independent_waves = NULL,
    unit_factors = NULL, ..., common_ability_origin = FALSE) {
    if (...length()) stop("Unused arguments in detect_anchor_drift(). Supply common_ability_origin by its full name.", call. = FALSE)
    if (!identical(common_ability_origin, TRUE) && !identical(common_ability_origin, FALSE))
        stop("common_ability_origin must be TRUE or FALSE.", call. = FALSE)
    alignment <- match.arg(alignment)
    if (!is.null(independent_waves) && (!is.logical(independent_waves) || length(independent_waves) != 1L || is.na(independent_waves)))
        stop("independent_waves must be NULL, TRUE or FALSE.", call. = FALSE)
    if (!is.list(fits) || length(fits) < 2L)
        stop("Supply at least two current fit_mfrm() results.", call. = FALSE)
    invisible(lapply(fits, .mfrm_validate_fit))
    for (fit in fits) {
        if (!identical(fit$model, "GPCM")) next
        enc <- fit$encoding
        code <- match(enc[["slope_type"]], c("full_predictor", "ability_only")) - 1L
        if (length(code) != 1L || is.na(code) || !identical(code, enc[["slope_formula"]]))
            stop("GMFRM slope placement is missing or inconsistent. Refit before comparing waves.", call. = FALSE)
    }
    for (threshold in list(drift_threshold, flag_se_ratio)) {
        if (!is.numeric(threshold) || length(threshold) != 1L || !is.finite(threshold) || threshold < 0)
            stop("Drift thresholds must be finite nonnegative numbers.", call. = FALSE)
    }
    if (!is.logical(include_person) || length(include_person) != 1L || is.na(include_person))
        stop("include_person must be TRUE or FALSE.", call. = FALSE)
    if (is.null(names(fits)))
        names(fits) <- paste0("Wave", seq_along(fits))
    if (anyNA(names(fits)) || any(!nzchar(names(fits))) || anyDuplicated(names(fits)))
        stop("Wave names must be nonempty and unique.", call. = FALSE)
    ref_idx <- if (is.character(reference))
        match(reference, names(fits))
    else reference
    if (!is.numeric(ref_idx) || length(ref_idx) != 1L || !is.finite(ref_idx) ||
        ref_idx != as.integer(ref_idx) || ref_idx < 1L || ref_idx > length(fits))
        stop("reference must identify one supplied wave by name or integer index.", call. = FALSE)
    if (!is.null(unit_factors)) {
        if (!is.null(names(unit_factors))) {
            if (anyDuplicated(names(unit_factors)) || !setequal(names(unit_factors), names(fits)))
                stop("Named unit_factors must match the wave names.", call. = FALSE)
            unit_factors <- unit_factors[names(fits)]
        }
        if (!is.numeric(unit_factors) || is.complex(unit_factors) || !is.null(dim(unit_factors)) ||
            length(unit_factors) != length(fits) || any(!is.finite(unit_factors) | unit_factors <= 0) ||
            unit_factors[ref_idx] != 1 || !all(vapply(fits, function(x) identical(x$model, "GPCM"), logical(1))))
            stop("Supply one positive unit factor per GMFRM wave, with 1 for the reference.", call. = FALSE)
    }
    # A real facet can itself be called Person. Use one unambiguous ID
    # label across all waves before matching on facet and level.
    all_facets <- unique(unlist(lapply(fits, function(x) x$encoding$base_facets), use.names = FALSE))
    person_key <- if ("Person" %in% all_facets) fits[[ref_idx]]$encoding$person_col else "Person"
    if (include_person && person_key %in% all_facets)
        stop("Use a person ID column name distinct from the facets in all waves.", call. = FALSE)
    element_table <- function(fit) {
        out <- fit$facets[, c("Facet", "Level", "Estimate", "ModelSE"), drop = FALSE]
        if (!is.null(fit$facets$MLEEstimate)) out$ModelSE[] <- NA_real_
        if (include_person) {
            out <- rbind(out, data.frame(Facet = person_key, Level = fit$person$Person,
                Estimate = fit$person$Estimate, ModelSE = fit$person$ModelSE))
        }
        .mfrm_check_facet_selection(facets, unique(out$Facet))
        out
    }
    ref_f <- fits[[ref_idx]]
    ability_only <- identical(ref_f$model, "GPCM") && identical(ref_f$encoding$slope_type, "ability_only")
    if (common_ability_origin && !ability_only)
        stop("common_ability_origin applies only to ability_only GMFRM comparisons.", call. = FALSE)
    ref_tbl <- element_table(ref_f)
    if (!is.null(facets))
        ref_tbl <- ref_tbl[ref_tbl$Facet %in% facets, , drop = FALSE]
    rows <- list()
    for (w in setdiff(seq_along(fits), ref_idx)) {
        wf <- element_table(fits[[w]])
        m <- .mfrm_match_elements(ref_tbl, wf)
        ok <- which(!is.na(m))
        if (length(ok) == 0L)
            next
        current <- fits[[w]]
        if (!identical(ref_f$model, current$model) || ref_f$rating_min != current$rating_min ||
            ref_f$rating_max != current$rating_max || !identical(ref_f$rating_levels, current$rating_levels))
            stop("Drift screening requires comparable response models and score scales.", call. = FALSE)
        # Different decisions do not change the order or meaning of a score.
        labels <- c("construct", "low_label", "high_label")
        .mfrm_check_direction(ref_f)
        .mfrm_check_direction(current)
        if (!identical(ref_f[["direction"]][labels], current[["direction"]][labels]))
            stop("Drift screening requires matching direction labels for the construct and both endpoints across waves. Check the rubric and refit.", call. = FALSE)
        origin_hold <- NULL
        if (ability_only) {
            if (!setequal(ref_f$encoding$slope_facets, current$encoding$slope_facets))
                stop("Use the same ability_only slope facets across waves.", call. = FALSE)
            if (.mfrm_drift_anchor_conflict(ref_f$encoding, current$encoding))
                origin_hold <- "ability_origin_anchor_conflict"
            else if (!common_ability_origin)
                origin_hold <- "common_ability_origin_required"
        }
        independent <- independent_waves %||% !length(intersect(ref_f$person$Person, current$person$Person))
        unit <- if (identical(current$model, "GPCM"))
            .mfrm_drift_unit(ref_f, current, unit_factors[[w]], include_person && person_key %in% ref_tbl$Facet[ok]) else 1
        for (facet in unique(ref_tbl$Facet[ok])) {
            idx <- ok[ref_tbl$Facet[ok] == facet]
            levels <- ref_tbl$Level[idx]
            is_person <- include_person && facet == person_key
            multiplier <- if (!is_person && identical(current$encoding$slope_type, "ability_only")) 1 else unit
            raw <- multiplier * wf$Estimate[m[idx]] - ref_tbl$Estimate[idx]
            k <- length(idx)
            covariance <- NULL
            status <- "inference_unavailable"
            ready <- .mfrm_readiness(ref_f)$ready && .mfrm_readiness(current)$ready &&
                is.null(ref_f$facets$MLEEstimate) && is.null(current$facets$MLEEstimate)
            if (!is_person) {
                f1 <- match(facet, ref_f$encoding$base_facets)
                f2 <- match(facet, current$encoding$base_facets)
                if (ref_f$encoding$facet_signs[f1] != current$encoding$facet_signs[f2])
                    stop("Facet signs must agree across waves: ", facet, call. = FALSE)
            }
            # A common shift cancels from centered person scores, but not
            # from ability-only intercepts or unaligned person differences.
            hold_origin <- !is.null(origin_hold) && (!is_person || alignment == "none")
            if (hold_origin) {
                raw[] <- NA_real_
            } else if (alignment != "none" && !all(is.finite(raw))) {
                status <- "nonfinite_common_estimates"
            } else if (alignment != "none" && k < 2L) {
                status <- "insufficient_common_elements"
            } else if (alignment != "none" && is_person) {
                status <- "joint_person_covariance_unavailable"
            } else if (ready && !independent) {
                status <- "cross_wave_covariance_unavailable"
            } else if (ready) {
                if (alignment == "none") {
                    covariance <- ref_tbl$ModelSE[idx]^2 + (multiplier * wf$ModelSE[m[idx]])^2
                } else {
                    common_v <- function(fit) {
                        v <- fit$covariance_model[[facet]]
                        if (!is.matrix(v)) return(NULL)
                        ix <- match(levels, rownames(v) %||% fit$encoding$facet_levels[[facet]])
                        jx <- match(levels, colnames(v) %||% fit$encoding$facet_levels[[facet]])
                        if (anyNA(c(ix, jx)) || max(ix) > nrow(v) || max(jx) > ncol(v)) return(NULL)
                        v[ix, jx, drop = FALSE]
                    }
                    first <- common_v(ref_f)
                    second <- common_v(current)
                    if (!is.null(first) && !is.null(second)) covariance <- first + multiplier^2 * second
                }
            }
            aligned <- .mfrm_aligned_drift(raw, covariance, alignment)
            if (hold_origin) aligned$offset <- NA_real_
            if (status == "insufficient_common_elements") aligned$drift[] <- NA_real_
            available <- is.finite(aligned$se) & aligned$se > 0 & is.finite(aligned$p)
            if (is_person && (!isTRUE(ref_f$converged) || !isTRUE(current$converged))) {
                status <- "optimizer_not_converged"
                available[] <- FALSE
            } else if (is_person) {
                hold <- .mfrm_drift_record_hold(ref_f, current)
                if (nzchar(hold)) {
                    available[] <- FALSE
                    status <- hold
                }
                pending <- .mfrm_unverified_drift_person(ref_f, current, levels)
                available[pending] <- FALSE
                status <- ifelse(pending, "person_quadrature_not_verified", status)
            }
            reason <- .mfrm_wave_record_reason(ref_f, current)
            if (!is_person && nzchar(reason)) {
                available[] <- FALSE
                status <- reason
            }
            if (hold_origin) status <- origin_hold
            z <- ifelse(available, aligned$drift / aligned$se, NA_real_)
            # The median null has a point mass at zero. Use its simulated tails.
            p <- ifelse(available, aligned$p, NA_real_)
            flags <- abs(aligned$drift) > drift_threshold | p < 2 * stats::pnorm(-flag_se_ratio)
            rows[[length(rows) + 1L]] <- data.frame(Reference = names(fits)[ref_idx], Wave = names(fits)[w],
                Facet = facet, Level = levels, EstRef = ref_tbl$Estimate[idx], EstWave = wf$Estimate[m[idx]],
                Alignment = alignment, CommonN = k, UnitFactor = multiplier, Offset = aligned$offset,
                EstWaveAligned = multiplier * wf$Estimate[m[idx]] + aligned$offset,
                Drift = aligned$drift, SE = ifelse(available, aligned$se, NA_real_), z = z, pValue = p,
                Flagged = ifelse(available, flags, NA), Status = ifelse(available, paste0("independent_waves_", alignment), status))
        }
    }
    tbl <- if (length(rows)) do.call(rbind, rows) else data.frame(Reference = character(), Wave = character(),
        Facet = character(), Level = character(), EstRef = numeric(), EstWave = numeric(), Alignment = character(),
        CommonN = integer(), UnitFactor = numeric(), Offset = numeric(), EstWaveAligned = numeric(), Drift = numeric(), SE = numeric(),
        z = numeric(), pValue = numeric(), Flagged = logical(), Status = character())
    if (any(tbl$Status == "optimizer_not_converged"))
        warning("A wave calibration did not converge. Affected person displacements are diagnostic only.",
                call. = FALSE)
    if (any(tbl$Status == "person_quadrature_not_verified"))
        warning("Person drift inference withheld for unverified EAP quadrature. Refit with automatic integration.",
                call. = FALSE)
    tbl$CommonShift <- rep(if (alignment == "none") "external_origin_required" else "not_identified", nrow(tbl))
    return(structure(list(table = tbl, reference = names(fits)[ref_idx],
        ability_origin = if (!ability_only) "not_applicable" else if (common_ability_origin) "declared" else "unverified"),
        class = c("mfrm_anchor_drift", "mfrm_comparison")))
}

summary.mfrm_anchor_drift <- function(object, ...) {
    dt <- object$table
    # Derive the interpretation from the recorded alignment, including for saved screens.
    note <- if (!nrow(dt)) {
        "No common levels to compare."
    } else if (isTRUE(all(dt$Alignment == "none")) && length(dt$Alignment)) {
        "Unaligned differences require an externally established common origin. The screen cannot verify it."
    } else if (length(dt$Alignment) && all(dt$Alignment %in% c("mean", "median"))) {
        "Relative differences only. Alignment removes any common shift, so it cannot establish panel stability."
    } else "Check the original alignment before interpreting changes."
    if (nrow(dt)) {
        origin <- object[["ability_origin"]]
        if (is.null(origin))
            note <- paste(note, "Legacy screen. Recheck score direction and rerun ability_only comparisons with a verified common ability origin.")
        if ("ability_origin_anchor_conflict" %in% dt$Status)
            note <- paste(note, "Ability-only comparisons withheld for conflicting fixed anchors. Refit on a common origin.")
        if ("common_ability_origin_required" %in% dt$Status)
            note <- paste(note, "Ability-only comparisons withheld. Verify a common ability origin externally before setting common_ability_origin = TRUE.")
        if (identical(origin, "declared"))
            note <- paste(note, "A common ability origin was declared by the analyst.")
    }
    out <- list(reference = object$reference, n_comparisons = nrow(dt),
        n_flagged = if (anyNA(dt$Flagged)) NA_integer_ else sum(dt$Flagged),
        n_flagged_available = sum(dt$Flagged, na.rm = TRUE), n_unavailable = sum(is.na(dt$Flagged)),
        table = dt, flagged = dt[which(dt$Flagged), , drop = FALSE], comparison_note = note)
    class(out) <- "summary.mfrm_anchor_drift"
    out
}
