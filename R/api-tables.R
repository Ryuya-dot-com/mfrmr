


fair_average_table <- function(fit, diagnostics = NULL, facets = NULL, umean = 0, uscale = 1, fair_se = FALSE,
    level = 0.95, reference_plan = NULL, ci_level = NULL) {
    .mfrm_validate_fit(fit)
    level <- .mfrm_resolve_level(level, ci_level, "ci_level",
        level_supplied = !missing(level), alias_supplied = !missing(ci_level) && !is.null(ci_level))
    if (!is.numeric(umean) || is.complex(umean) || !is.null(dim(umean)) || length(umean) != 1L || !is.finite(umean))
        stop("`umean` must be a single finite number.", call. = FALSE)
    if (!is.numeric(uscale) || is.complex(uscale) || !is.null(dim(uscale)) || length(uscale) != 1L || !is.finite(uscale) ||
        uscale <= 0)
        stop("`uscale` must be a finite positive number.", call. = FALSE)
    if (!is.null(diagnostics) && !identical(diagnostics$fit, fit))
        stop("Diagnostics must match the source calibration.", call. = FALSE)
    if (!is.logical(fair_se) || length(fair_se) != 1L || !is.null(dim(fair_se)) || is.na(fair_se))
        stop("`fair_se` must be TRUE or FALSE.", call. = FALSE)
    if (fair_se && is.null(reference_plan))
        stop("Fair-average intervals are not implemented without a reference_plan; measure SEs are not fair-score SEs.",
            call. = FALSE)
    .mfrm_validate_interval_level(level)
    key <- if ("Person" %in% fit$encoding$base_facets) fit$encoding$person_col else "Person"
    .mfrm_check_facet_selection(facets, c(key, unique(fit$facets$Facet)))
    readiness <- .mfrm_readiness(fit)
    failed <- .mfrm_failed_calibration(fit, readiness)
    if (failed)
        warning("Fair scores and measures withheld. Calibration failed: ",
                paste(readiness$reason_codes, collapse = ", "), ".", call. = FALSE)
    make_rows <- function(x, fnm, person = FALSE) {
        id <- if (person) x$Person else x$Level
        observed <- .mfrm_fair_observed(fit$encoding, id, if (!person) fnm)
        rows <- data.frame(Facet = fnm, Level = id, observed,
            DiagnosticWeight = x$ObsCount, DiagnosticObsAvg = x$ObsAvg, ExpAvg = x$ExpAvg,
            FairM = x$FairM, FairZ = x$FairZ, Measure = umean + uscale * x$Estimate,
            SE = uscale * x$ModelSE, InferenceStatus = readiness$status,
            InferenceReason = paste(readiness$reason_codes, collapse = "; "), stringsAsFactors = FALSE)
        if (failed)
            rows[c("ExpAvg", "FairM", "FairZ", "Measure", "SE")] <- NA_real_
        unavailable <- !is.finite(rows$Measure)
        rows[unavailable, c("Measure", "SE")] <- NA_real_
        if (any(unavailable) && !failed) {
            why <- if (person) ifelse(.mfrm_extreme_person(fit), "extreme_person_score",
                                      "nonfinite_person_measure") else rep("unavailable_facet_location", nrow(rows))
            rows$InferenceStatus[unavailable] <- "review_required"
            prefix <- rows$InferenceReason[unavailable]
            rows$InferenceReason[unavailable] <- paste0(ifelse(nzchar(prefix), paste0(prefix, "; "), ""),
                                                        why[unavailable])
        }
        if (person && !failed) {
            why <- .mfrm_person_interval_reason(fit)
            held <- nzchar(why)
            rows$SE[held] <- NA_real_
            rows$InferenceStatus[held] <- ifelse(why[held] == "fixed_by_design",
                                                 "fixed_by_design", "review_required")
            rows$InferenceReason[held] <- if (length(readiness$reason_codes))
                paste(paste(readiness$reason_codes, collapse = "; "), why[held], sep = "; ") else why[held]
        }
        if (person) {
            records <- .mfrm_glance_person(fit, readiness)
            review <- rows$InferenceStatus == "ready" & records$status != "conditional"
            rows$InferenceStatus[review] <- "review_required"
            rows$InferenceReason[review] <- if (is.na(records$reason)) "rating_records_not_assessed" else records$reason
        }
        rows
    }
    pt <- .mfrm_fair_person_output(fit, readiness = readiness,
        notify = !failed && (is.null(facets) || key %in% facets))
    by_f <- stats::setNames(list(make_rows(pt, key, TRUE)), key)
    fc <- .mfrm_report_facet_locations(fit)
    for (fnm in unique(fc$Facet))
        by_f[[fnm]] <- make_rows(fc[fc$Facet == fnm, , drop = FALSE], fnm)
    if (!is.null(facets))
        by_f <- by_f[facets]
    stacked <- do.call(rbind, by_f)
    rownames(stacked) <- NULL
    bundle <- list(stacked = stacked, raw_by_facet = by_f, readiness = readiness, model = fit$model)
    if (!is.null(fit$encoding[["rating_records"]]))
        bundle$person_intervals <- fit$person_intervals
    if (!is.null(reference_plan)) {
        plan <- mfrm_fair_reference_plan(fit, reference_plan)
        bundle$reference_scores <- mfrm_fair_reference_scores(fit, plan, if (isTRUE(fair_se))
            level)
        bundle$reference_plan <- plan
        bundle$reference_fit <- fit
        bundle$settings <- list(reference_target = "common_plan_expected_average", score_method = fit$score_method)
    }
    return(structure(bundle, class = c("mfrm_fair_average", "mfrm_bundle")))
}

score_category_support_profile <- function(prep = NULL, score_distribution = NULL) {
    support <- integer(0)
    observed <- integer(0)
    unused <- integer(0)
    if (!is.null(prep)) {
        rating_min <- suppressWarnings(as.integer(prep$rating_min %||% NA_integer_))
        rating_max <- suppressWarnings(as.integer(prep$rating_max %||% NA_integer_))
        if (!is.null(prep$rating_levels)) {
            support <- prep$rating_levels
        } else if (is.finite(rating_min) && is.finite(rating_max) && rating_min <= rating_max) {
            support <- seq(rating_min, rating_max)
        }
        prep_data <- as.data.frame(prep$data %||% data.frame(), stringsAsFactors = FALSE)
        if (nrow(prep_data) > 0 && "Score" %in% names(prep_data)) {
            observed <- sort(unique(suppressWarnings(as.numeric(prep_data$Score))))
            observed <- observed[is.finite(observed)]
        }
        unused <- sort(unique(suppressWarnings(as.numeric(prep$unused_score_categories %||% integer(0)))))
        unused <- unused[is.finite(unused)]
    }
    score_distribution <- as.data.frame(score_distribution %||% data.frame(), stringsAsFactors = FALSE)
    if (nrow(score_distribution) > 0) {
        category_col <- if ("Category" %in% names(score_distribution)) {
            "Category"
        }
        else if ("Score" %in% names(score_distribution)) {
            "Score"
        }
        else {
            NA_character_
        }
        if (!is.na(category_col)) {
            dist_categories <- suppressWarnings(as.numeric(score_distribution[[category_col]]))
            dist_categories <- dist_categories[is.finite(dist_categories)]
            support <- sort(unique(c(support, dist_categories)))
            raw_n <- suppressWarnings(as.numeric(score_distribution$RawN %||% score_distribution$Count %||%
                NA_real_))
            weighted_n <- suppressWarnings(as.numeric(score_distribution$WeightedN %||% raw_n))
            zero_mask <- (is.finite(raw_n) & raw_n <= 0) | (is.finite(weighted_n) & weighted_n <= 0)
            if (length(zero_mask) == nrow(score_distribution)) {
                zero_categories <- suppressWarnings(as.numeric(score_distribution[[category_col]][zero_mask]))
                zero_categories <- zero_categories[is.finite(zero_categories)]
                unused <- sort(unique(c(unused, zero_categories)))
                positive_categories <- suppressWarnings(as.numeric(score_distribution[[category_col]][!zero_mask]))
                positive_categories <- positive_categories[is.finite(positive_categories)]
                observed <- sort(unique(c(observed, positive_categories)))
            }
        }
    }
    if (length(support) == 0L) {
        support <- sort(unique(c(observed, unused)))
    }
    support <- support[is.finite(support)]
    if (length(support) == 0L) {
        return(tibble::tibble(Category = integer(0), ZeroCount = logical(0), UnusedCategoryType = character(0),
            WeaklyIdentified = logical(0), CategoryCaveat = character(0)))
    }
    if (length(observed) == 0L && length(unused) > 0L) {
        observed <- setdiff(support, unused)
    }
    observed_min <- suppressWarnings(min(observed, na.rm = TRUE))
    observed_max <- suppressWarnings(max(observed, na.rm = TRUE))
    zero_count <- support %in% unused
    internal <- if (is.finite(observed_min) && is.finite(observed_max)) {
        support > observed_min & support < observed_max
    }
    else {
        rep(FALSE, length(support))
    }
    unused_type <- ifelse(zero_count & internal, "internal", ifelse(zero_count, "boundary", "none"))
    caveat <- ifelse(unused_type == "internal",
        "Zero-count intermediate category; adjacent thresholds are weakly identified.",
        ifelse(unused_type == "boundary",
            "Zero-count boundary category; document the retained support and avoid overinterpreting adjacent thresholds.",
            ""))
    tibble::tibble(Category = support, ZeroCount = zero_count, UnusedCategoryType = unused_type, WeaklyIdentified = zero_count,
        CategoryCaveat = caveat)
}

empty_mfrm_caveats <- .mfrmr_empty_table(c(Area = "character", Severity = "character", Condition = "character",
    Categories = "character", CategoryType = "character", Message = "character", RecommendedAction = "character",
    Details = "character"))

collect_mfrm_caveats <- function(prep = NULL, score_distribution = NULL, include_recode = TRUE,
    context = c("fit", "data")) {
    context <- match.arg(context)
    profile <- score_category_support_profile(prep = prep, score_distribution = score_distribution)
    out <- empty_mfrm_caveats
    support_phrase <- if (identical(context, "data"))
        "prepared score support"
    else "fitted score support"
    add_caveat <- function(severity, condition, categories, category_type, message, action) {
        out <<- rbind(out, data.frame(Area = "score_categories", Severity = severity, Condition = condition,
            Categories = paste(as.character(categories), collapse = ", "), CategoryType = category_type,
            Message = message, RecommendedAction = action, Details = "", stringsAsFactors = FALSE))
        invisible(NULL)
    }
    zero_rows <- if (nrow(profile) > 0 && "ZeroCount" %in% names(profile)) {
        profile[as.logical(profile$ZeroCount), , drop = FALSE]
    }
    else {
        profile[0, , drop = FALSE]
    }
    if (nrow(zero_rows) > 0) {
        internal <- zero_rows$Category[zero_rows$UnusedCategoryType == "internal"]
        boundary <- zero_rows$Category[zero_rows$UnusedCategoryType == "boundary"]
        if (length(internal) > 0L) {
            internal_text <- paste(as.character(internal), collapse = ", ")
            add_caveat(severity = "warning", condition = "zero_count_intermediate_score_category", categories = internal,
                category_type = "internal", message = paste0("Unused intermediate score categories retained in the ",
                  support_phrase, ": ", internal_text, ". Under the current sum-zero step parameterization, a zero-count internal category creates an unsupported adjacent-step recession direction in its fitted ladder. Review step support and inference status before interpreting adjacent thresholds."),
                action = "Collect observations in the internal category, revise the score support or response model, or separate the affected ladder before fitting.")
        }
        if (length(boundary) > 0L) {
            boundary_text <- paste(as.character(boundary), collapse = ", ")
            add_caveat(severity = "review", condition = "zero_count_boundary_score_category", categories = boundary,
                category_type = "boundary", message = paste0("Unused boundary score categories retained in the ",
                  support_phrase, ": ", boundary_text, ". Document the zero-count category and avoid overinterpreting adjacent threshold estimates."),
                action = "Document the intended score support and verify `rating_levels` or `rating_min` / `rating_max` before reporting category functioning.")
        }
    }
    if (isTRUE(include_recode) && !is.null(prep)) {
        score_map <- as.data.frame(prep$score_map %||% data.frame(), stringsAsFactors = FALSE)
        if (nrow(score_map) > 0L && all(c("OriginalScore", "InternalScore") %in% names(score_map)) &&
            any(as.character(score_map$OriginalScore) != as.character(score_map$InternalScore))) {
            add_caveat(severity = "info", condition = "score_categories_recoded", categories = .mfrm_sort_radix(unique(as.character(score_map$OriginalScore))),
                category_type = "recoded", message = "Observed score categories were internally recoded; inspect `describe_mfrm_data(...)$score_support$score_map` before interpreting category labels.",
                action = "Use `describe_mfrm_data(...)$score_support$score_map` when connecting internal category estimates back to original score labels.")
        }
        if (is.null(prep$rating_levels) && nrow(score_map) > 0L && "OriginalScore" %in% names(score_map)) {
            original_scores <- sort(unique(suppressWarnings(as.integer(score_map$OriginalScore))))
            original_scores <- original_scores[is.finite(original_scores)]
            if (length(original_scores) >= 2L) {
                original_support <- seq(min(original_scores), max(original_scores))
                missing_original <- setdiff(original_support, original_scores)
                retained_zero <- suppressWarnings(as.integer(zero_rows$Category %||% integer(0)))
                retained_zero <- retained_zero[is.finite(retained_zero)]
                missing_not_retained <- setdiff(missing_original, retained_zero)
                if (length(missing_not_retained) > 0L) {
                  add_caveat(severity = "warning", condition = "original_score_gap_before_recoding",
                    categories = missing_not_retained, category_type = "original_gap", message = paste0("Original score labels skip category ",
                      paste(missing_not_retained, collapse = ", "), " before the fitted internal scale is formed. If the intended scale includes ",
                      if (length(missing_not_retained) == 1L)
                        "this category"
                      else "these categories", ", refit with `rating_min`, `rating_max`, and `keep_original = TRUE` so zero-frequency categories remain visible in category-functioning output."),
                    action = "Check the declared rating scale; retain intended zero-count intermediate categories when threshold functioning is part of the analysis.")
                }
            }
        }
    }
    out
}

estimate_bias <- function(fit, facet_a = NULL, facet_b = NULL, interaction_facets = NULL,
    method = c("local", "joint"), df_method = c("facets", "classical"), p_adjust = "holm",
    endpoint_adjustment = c("fixed", "facets")) {
    .mfrm_validate_fit(fit)
    .mfrm_estimate_bias_cpp(fit = fit, facet_a = facet_a, facet_b = facet_b,
        interaction_facets = interaction_facets, method = match.arg(method),
        df_method = match.arg(df_method), p_adjust = p_adjust,
        endpoint_adjustment = match.arg(endpoint_adjustment))
}
