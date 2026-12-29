# The rating process is distinct from numerical readiness. A structural
# problem can affect every person using the same estimated calibration.
.mfrm_person_record_hold <- function(fit) {
    review <- fit[["person_intervals"]]
    hold <- review[["hold_codes"]]
    enc <- fit[["encoding"]]
    records <- enc[["rating_records"]]
    saved <- enc[["rating_record_hold"]]
    # Earlier fits can legitimately lack all record checks. A surviving
    # declaration or hold must still agree with the completed review.
    if (!is.null(records) || !is.null(saved)) {
        keys <- c("missing", "dependence", "sharing", "rater", "cutoff")
        if (is.null(records) || is.null(saved) || !identical(hold, saved) ||
            !identical(review[["assumptions"]], records[keys]))
            return("rating_record_review_changed")
    }
    paste(hold, collapse = "; ")
}

# A numerical solution can still lack independent evidence. Keep the
# calibration for descriptive scores and hypothetical fixed-parameter plans.
.mfrm_record_reason <- function(fit) {
    if (is.null(fit)) return("")
    if (identical(.mfrm_person_record_hold(fit), "rating_record_review_changed"))
        return("rating_record_review_changed")
    if (identical(fit$encoding[["rating_records"]]$dependence, "halo") ||
        "local_dependence" %in% fit$person_intervals$hold_codes)
        return("local_dependence")
    ""
}

# A conditional design calculation cannot certify the observations it came
# from. Keep the assumption and the source restriction on extracted tables.
.mfrm_projection_scope <- function(fit) {
    block <- inherits(fit, "mfrm_testlet")
    hold <- .mfrm_person_record_hold(fit)
    review <- fit[["person_intervals"]]
    # A companion fit can retain just the review status, without the audit rows.
    if (block && !nzchar(hold)) hold <- fit$readiness$person_record_hold %||% ""
    list(basis = if (block) "testlet_plan_only" else "independent_plan_only",
         records = if (nzchar(hold)) "withheld" else if (is.null(review)) "not_assessed" else
             if (is.null(review$checks)) review$status %||% "not_assessed" else
             if (any(review$checks$Status == "review")) "review" else "conditional",
         hold = hold)
}

.mfrm_mark_projection <- function(tab, scope) {
    if (is.null(tab)) return(NULL)
    tab$ProjectionBasis <- rep(scope$basis, nrow(tab))
    tab$SourceRecordStatus <- rep(scope$records, nrow(tab))
    tab$SourceRecordHold <- rep(scope$hold, nrow(tab))
    tab
}

.mfrm_projection_note <- function(scope) {
    if (nzchar(scope$hold))
        paste0("For a hypothetical plan only. Source person inference withheld (", scope$hold,
               "). Do not apply these results to the original ratings.")
    else if (scope$records != "conditional")
        "For a hypothetical plan only. Check the source scoring process before use."
}

.mfrm_test_readiness <- function(fit, readiness = .mfrm_readiness(fit)) {
    reason <- .mfrm_record_reason(fit)
    if (nzchar(reason)) {
        readiness$ready <- FALSE
        readiness$status <- "review_required"
        readiness$reason_codes <- union(readiness$reason_codes, reason)
        readiness$local <- NULL
    }
    readiness
}

# Check recovered marks against the declared rubric. Observed extremes
# can themselves reflect the loss, so never use them as declared limits.
.mfrm_recovered_grades <- function(enc, data) {
    score <- enc$score_col
    input <- .mfrm_recode_fit_input(data[score], character(), character(), score, enc$missing_codes)
    y <- input[[score]]
    if (!is.numeric(y) || is.object(y) || !is.null(dim(y)) || any(!is.finite(y))) return(NULL)
    if (!is.null(enc$rating_levels)) {
        y <- .mfrm_grade_index(y, enc$rating_levels) - 1L
        if (anyNA(y)) return(NULL)
    } else {
        if (any(abs(y - round(y)) > 1e-8)) return(NULL)
        y <- round(y)
    }
    if (identical(enc$rating_min_source, "declared") && any(y < enc$rating_min)) return(NULL)
    if (identical(enc$rating_max_source, "declared") && any(y > enc$rating_max)) return(NULL)
    support <- enc$category_support
    if (!is.null(support)) {
        owner <- enc$step_facet
        ids <- if (is.null(owner)) "Common" else trimws(as.character(data[[owner]]))
        index <- match(ids, .mfrm_support_levels(support, is.null(owner)))
        if (any(y < support$Min[index] | y > support$Max[index], na.rm = TRUE)) return(NULL)
    }
    y
}

# G/D projections depend on the observed units and selection, not the
# success or failure of the Rasch optimizer. Reordering the same pilot
# cannot remove a hold. A restored roster can resolve actual score loss.
.mfrm_planning_hold <- function(fit, data = NULL, scores = NULL) {
    if (is.null(fit)) return(NULL)
    reason <- .mfrm_record_reason(fit)
    loss <- .mfrm_observation_hold(fit)
    if (!nzchar(reason) && length(loss)) reason <- loss
    enc <- fit$encoding
    rec <- enc[["rating_records"]]
    selected <- isTRUE(rec$sharing %in% c("score", "quota")) &&
        length(.mfrm_cml_selection_reason(fit)) > 0L
    if (!nzchar(reason) && selected) reason <- "score_dependent_assignment"
    if (!nzchar(reason)) return(NULL)
    person <- enc$person_col
    if (!is.data.frame(data) || !person %in% names(data)) return(reason)
    used <- c(person, scores)
    if (!all(used %in% names(data))) return(reason)
    data <- data[stats::complete.cases(data[used]), , drop = FALSE]
    if (!nrow(data)) return(reason)
    people <- union(as.character(enc$retained_data[[person]]), as.character(rec$plan[[person]]))
    if (!any(trimws(as.character(data[[person]])) %in% trimws(people))) return(NULL)
    if (reason == "score_dependent_missing" && !selected && !is.null(rec$plan)) {
        ids <- c(person, enc$base_facets)
        if (!all(ids %in% names(data)) || !.mfrm_same_roster(data[ids], rec$plan, ids)) return(reason)
        if (!enc$score_col %in% scores) return(NULL)
        grades <- .mfrm_recovered_grades(enc, data)
        if (is.null(grades)) return(reason)
        # Reconstructing missing marks may add data, but cannot silently
        # replace observed marks. Match the retained subset by assignment.
        retained <- enc$retained_data
        if (!NROW(retained) || !all(ids %in% names(retained)) ||
            length(enc[["score0"]]) != NROW(retained)) return(reason)
        keys <- .mfrm_composite_key(list(.mfrm_roster_labels(retained, ids),
                                          .mfrm_roster_labels(data, ids)), ids)
        index <- match(keys[[1L]], keys[[2L]])
        if (anyNA(index) || !isTRUE(all(grades[index] == enc$score0 + enc$rating_min)))
            return("recovered_grade_mismatch")
        return(NULL)
    }
    reason
}

# Use the same label checks before reconciling plans and before matching observations.
.mfrm_roster_labels <- function(x, ids) {
    out <- as.data.frame(x)[ids]
    for (id in ids) out[[id]] <- trimws(.mfrm_id_labels(out[[id]], id))
    if (anyNA(out) || any(vapply(out, function(y) any(!nzchar(y)), logical(1))))
        stop("Supply complete, nonblank assignment IDs.", call. = FALSE)
    out
}

# Return the permutation of y that aligns its rows with x. A missing flag
# column can be supplied by the other roster. Two supplied flags must agree.
.mfrm_roster_match <- function(x, y, ids) {
    valid <- function(z) is.data.frame(z) && nrow(z) > 0L && !anyDuplicated(names(z)) && all(ids %in% names(z))
    if (!length(ids) || !valid(x) || !valid(y) || nrow(x) != nrow(y)) return(NULL)
    keys <- .mfrm_composite_key(list(.mfrm_roster_labels(x, ids), .mfrm_roster_labels(y, ids)), ids)
    if (anyDuplicated(keys[[1L]]) || anyDuplicated(keys[[2L]])) return(NULL)
    index <- match(keys[[1L]], keys[[2L]])
    if (anyNA(index)) return(NULL)
    flags <- setdiff(c("Initial", "Selected"), ids)
    for (flag in intersect(flags, intersect(names(x), names(y)))) {
        if (!identical(unname(x[[flag]]), unname(y[[flag]][index]))) return(NULL)
    }
    index
}

.mfrm_same_roster <- function(x, y, ids) !is.null(.mfrm_roster_match(x, y, ids))

.mfrm_record_options <- function(records, plan = NULL, rater = NULL, ids = NULL) {
    if (is.null(records)) records <- list()
    else if (!is.list(records) || is.data.frame(records) || !length(records) ||
             is.null(names(records)) || anyDuplicated(names(records)) ||
             !all(names(records) %in% c("plan", "rater", "missing", "dependence", "sharing", "cutoff")))
        stop("Use a named `rating_records` list with plan, rater, missing, dependence, sharing or cutoff.", call. = FALSE)
    if (!is.null(plan)) {
        if (is.null(records$plan)) records$plan <- plan
        else if (!identical(records$plan, plan)) {
            index <- .mfrm_roster_match(records$plan, plan, ids)
            if (is.null(index))
                stop("Supply a single assignment roster in `expected_design` or `rating_records$plan`.", call. = FALSE)
            for (flag in setdiff(intersect(c("Initial", "Selected"), names(plan)), names(records$plan)))
                records$plan[[flag]] <- plan[[flag]][index]
        }
    }
    if (!is.null(rater)) {
        if (!is.null(records$rater) && !identical(records$rater, rater))
            stop("`rating_records$rater` and `rater_facet` must agree.", call. = FALSE)
        records$rater <- rater
    }
    for (key in c("missing", "dependence", "sharing")) {
        z <- records[[key]] %||% "unknown"
        choices <- c("unknown", switch(key, missing = c("none", "random", "score"),
            dependence = c("independent", "halo"), sharing = c("none", "random", "score", "quota")))
        if (!is.character(z) || !is.null(dim(z)) || length(z) != 1L || !z %in% choices)
            stop("Choose `rating_records$", key, "` from: ", paste(choices, collapse = ", "), ".", call. = FALSE)
        records[[key]] <- unname(z)
    }
    cutoff <- records$cutoff
    if (!is.null(cutoff) && (records$sharing != "score" || !is.numeric(cutoff) || is.object(cutoff) ||
        !is.null(dim(cutoff)) || length(cutoff) != 1L || !is.finite(cutoff)))
        stop("Use one finite initial total `cutoff` with sharing = 'score'.", call. = FALSE)
    records
}

# Match by the complete assignment key, never by row order or observed extrema.
.mfrm_record_review <- function(d, person, facets, grades, records, omitted = 0L) {
    ids <- c(person, facets)
    rater <- records$rater
    if (!is.null(rater) && (!is.character(rater) || length(rater) != 1L ||
        !is.null(dim(rater)) || !rater %in% facets))
        stop("`rating_records$rater` must name a fitted facet.", call. = FALSE)
    plan <- records$plan
    if (!is.null(plan) && (!is.data.frame(plan) || !nrow(plan) || anyDuplicated(names(plan)) ||
        !all(ids %in% names(plan))))
        stop("`rating_records$plan` needs one row per assignment with the person and all facet IDs.", call. = FALSE)
    d <- .mfrm_roster_labels(d, ids)
    planned <- !is.null(plan)
    p <- if (planned) .mfrm_roster_labels(plan, ids) else d[0, , drop = FALSE]
    keys <- .mfrm_composite_key(list(d, p), ids)
    if (anyDuplicated(keys[[2L]]))
        stop("Duplicate planned cells in `rating_records$plan`. Include an occasion facet for repeated assignments.", call. = FALSE)
    found <- match(keys[[2L]], keys[[1L]])
    off <- if (planned) !keys[[1L]] %in% keys[[2L]] else rep(FALSE, nrow(d))
    people <- union(d[[person]], p[[person]])
    n <- length(people)
    i <- match(d[[person]], people)
    j <- match(p[[person]], people)
    counts <- function(index) tabulate(index, nbins = n)
    by <- data.frame(Person = people, Observed = counts(i), Planned = if (planned) counts(j) else NA_integer_,
        Missing = if (planned) counts(j[is.na(found)]) else NA_integer_, Unexpected = counts(i[off]))
    if (!is.null(rater)) {
        distinct <- !duplicated(d[c(person, rater)])
        by$Raters <- counts(i[distinct])
        by$RatingsBeyondFirstPerRater <- by$Observed - by$Raters
    }
    checks <- list()
    add <- function(reason, action, hold = FALSE) {
        checks[[reason]] <<- data.frame(Status = if (hold) "withheld" else "review",
            Reason = reason, Action = action, stringsAsFactors = FALSE)
    }
    if (!planned) add("roster_unknown", "Compare all assigned cells with the retained ratings, including people with no scores.")
    if (any(off)) add("unplanned_ratings", "Reconcile ratings outside the assignment roster.", TRUE)
    repeated <- anyDuplicated(keys[[1L]]) > 0L
    if (repeated) add("repeated_cells", "Distinguish repeated assignments and check their independence.")
    gaps <- anyNA(found)
    if (records$missing == "score")
        add("score_dependent_missing", "Recover original scores or audit their retention by score. The observed ratings alone may not identify the intended scale.", TRUE)
    else if (gaps && records$missing == "none")
        add("missing_record_conflict", "Resolve the missing assigned cells before declaring the records complete.", TRUE)
    else if (records$missing == "unknown" && (gaps || !planned || omitted > 0L))
        add("missing_process_unknown", "Check why assigned scores were lost. Unassigned cells are not missing ratings.")
    if (records$dependence == "halo")
        add("local_dependence", "Review shared impressions across criteria. Use independent evidence or a validated joint model.", TRUE)
    else if (records$dependence == "unknown")
        add("dependence_unknown", "Check independence within each performance and rater. Repeated criteria alone cannot establish a halo effect.")
    if (records$sharing == "unknown")
        add("sharing_unknown", "Verify how extra ratings were assigned and whether the initial scores were kept.")
    flags <- c("Initial", "Selected")
    supplied <- intersect(setdiff(flags, ids), names(plan))
    if (length(supplied) && records$sharing %in% c("none", "score", "quota")) {
        if (any(vapply(supplied, function(key) {
            x <- plan[[key]]
            !is.logical(x) || !is.null(dim(x))
        }, logical(1))))
            stop("`Initial` and `Selected` must be logical columns in the assignment plan.", call. = FALSE)
        if (records$sharing == "none" &&
            (("Selected" %in% supplied && any(plan[["Selected"]] %in% TRUE)) ||
             ("Initial" %in% supplied && any(plan[["Initial"]] %in% FALSE))))
            add("selection_history_conflict", "Additional readings conflict with the declared absence of sharing.", TRUE)
    }
    if (records$sharing %in% c("score", "quota")) {
        if (is.null(rater) || length(supplied) != 2L)
            add("selection_history_unverified", "Supply the rater facet and the initial and additional assignments with a decision for every candidate.", TRUE)
        # Missing metadata cannot erase a known loss of first marks. Count
        # retained assignments by key even if the rater field is unspecified.
        if ("Initial" %in% supplied) {
            first <- which(plan$Initial)
            extra <- which(!plan$Initial)
            by$InitialPlanned <- counts(j[first])
            by$InitialObserved <- counts(j[first[!is.na(found[first])]])
            by$AdditionalPlanned <- counts(j[extra])
            by$AdditionalObserved <- counts(j[extra[!is.na(found[extra])]])
            if (any(by$InitialPlanned == 0L) || any(by$InitialObserved < by$InitialPlanned))
                add("initial_ratings_unavailable", "Restore the original first ratings, including those replaced by later scores.", TRUE)
        }
        if (length(supplied) == 2L) {
            sel <- counts(j[which(plan$Selected)]) > 0L
            by$Selected <- sel
            unclear <- counts(j[is.na(plan$Initial) | is.na(plan$Selected)]) > 0L |
                (sel & counts(j[which(!plan$Selected)]) > 0L) | (sel != (by$AdditionalPlanned > 0L))
            if (any(unclear) || repeated)
                add("selection_history_conflict", "Check the recorded selection flag against the additional assignments for every candidate.", TRUE)
            ambiguous <- rep(FALSE, n)
            if (!is.null(rater)) {
                ri <- p[[rater]][first[match(seq_len(n), j[first])]]
                ambiguous <- counts(j[first][p[[rater]][first] != ri[j[first]]]) > 0L |
                    counts(j[extra][p[[rater]][extra] == ri[j[extra]]]) > 0L
                if (any(ambiguous))
                    add("initial_rater_ambiguous", "Verify one initial rater per person and a distinct additional rater.", TRUE)
            }
            # A missing or duplicated first cell invalidates only that person's
            # cutoff check. Keep every global reason for withholding intervals.
            complete <- !unclear & !ambiguous & by$InitialObserved == by$InitialPlanned
            if (repeated) {
                duplicates <- keys[[1L]][duplicated(keys[[1L]])]
                complete[j[first][keys[[2L]][first] %in% duplicates]] <- FALSE
            }
            check <- first[complete[j[first]]]
            if (is.null(records$cutoff))
                add("selection_rule_unverified", "Check the complete selection rule, including ties and eligibility, against the original decisions.")
            else if (length(check)) {
                total <- rowsum(grades[found[check]], j[check])
                if (any(.mfrm_cutoff_selected(total[, 1L], records$cutoff) != sel[as.integer(rownames(total))]))
                    add("selection_rule_conflict", "Reconcile decisions with the declared initial total cutoff and document exceptions.", TRUE)
            }
        }
    }
    checks <- if (length(checks)) do.call(rbind, unname(checks)) else
        data.frame(Status = character(), Reason = character(), Action = character())
    hold <- checks$Reason[checks$Status == "withheld"]
    # Local dependence affects the information calculation. Selection
    # and missing scores can instead change the observed-data likelihood.
    history <- setdiff(hold, "local_dependence")
    list(identification = list(calibration = "not_fitted",
            observation_process = if (length(history)) "not_established" else
                if (any(checks$Status == "review")) "unverified" else "conditional_on_declarations",
            independence = records$dependence),
         status = if (length(hold)) "withheld" else if (nrow(checks)) "review" else "conditional",
         reason_codes = checks$Reason, hold_codes = hold, checks = checks, by_person = by,
         omitted_rows = omitted, missing_cells = p[is.na(found), , drop = FALSE],
         unexpected_cells = d[off, , drop = FALSE],
         assumptions = records[c("missing", "dependence", "sharing", "rater", "cutoff")],
         scope = "Review assignments and missing ratings before fitting the model.")
}

.mfrm_person_interval_scope <- function(fit) {
    if (.mfrm_all_fixed_people(fit)) return("All abilities are fixed. No person intervals are estimated.")
    paste(c(if (identical(fit$score_method, "EAP"))
        "EAP intervals can miss more often at either ability tail.",
        "Fair(M) is a point estimate. Reference intervals hold the fitted rating curve fixed."),
        collapse = " ")
}

.mfrm_person_review <- function(fit) {
    enc <- fit$encoding
    rec <- .mfrm_record_options(enc[["rating_records"]])
    z <- .mfrm_record_review(enc$retained_data, enc$person_col, enc$base_facets,
        .mfrm_rating_values(enc)[enc$score0 + 1L], rec, length(enc$omitted_rows))
    state <- fit$readiness
    z$scope <- .mfrm_person_interval_scope(fit)
    z$identification$calibration <- state$status
    z$identification$calibration_reasons <- state$reason_codes
    if (!isTRUE(state$ready)) {
        z$status <- "withheld"
        z$reason_codes <- unique(c(z$reason_codes, state$reason_codes))
        if (length(state$reason_codes))
            z$checks <- rbind(z$checks, data.frame(Status = "withheld", Reason = state$reason_codes,
                Action = "Resolve the calibration problem before interpreting person intervals."))
    }
    i <- match(z$by_person$Person, fit$person$Person)
    reason <- .mfrm_person_interval_reason(fit, records = FALSE)[i]
    reason[is.na(i)] <- "no_usable_ratings"
    bad <- !is.finite(fit$person$ModelSE) | fit$person$ModelSE <= 0
    reason[which(!nzchar(reason) & bad[i])] <- "conditional_interval_unavailable"
    z$by_person$IntervalStatus <- ifelse(nzchar(reason), "withheld", z$status)
    reason[!nzchar(reason)] <- paste(z$reason_codes, collapse = "; ")
    z$by_person$InferenceReason <- reason
    z
}

# Reconcile saved summaries with the precision checks in force at read time.
# Keep a numerical failure local to the affected free EAPs.
.mfrm_review_person_intervals <- function(fit, readiness = fit$readiness) {
    z <- fit[["person_intervals"]]
    if (!is.null(z)) z$scope <- .mfrm_person_interval_scope(fit)
    blocked <- .mfrm_person_quadrature_blocked(fit)
    changed <- identical(.mfrm_person_record_hold(fit), "rating_record_review_changed")
    if (!changed && !any(blocked)) return(z)
    if (is.null(z)) z <- .mfrm_person_review(fit)
    if (changed) {
        why <- "rating_record_review_changed"
        action <- "Refit the original ratings with the complete assignment records."
        affected <- rep(TRUE, nrow(z$by_person))
        z$hold_codes <- union(z$hold_codes, why)
    } else {
        why <- "person_quadrature_not_verified"
        action <- "Refit using automatic integration or a verified higher order."
        affected <- z$by_person$Person %in% fit$person$Person[blocked]
    }
    all_held <- changed || all(blocked[.mfrm_integrated_persons(fit)]) ||
        identical(z$status, "withheld") || isFALSE(readiness$ready)
    z$status <- if (all_held) "withheld" else "review"
    z$reason_codes <- union(z$reason_codes, why)
    z$by_person$IntervalStatus[affected] <- "withheld"
    z$by_person$InferenceReason[affected] <- why
    if (!why %in% z$checks$Reason)
        z$checks <- rbind(z$checks, data.frame(Status = z$status, Reason = why, Action = action))
    z
}

.mfrm_store_person_review <- function(fit, review = .mfrm_person_review(fit)) {
    fit$person_intervals <- review
    fit <- .mfrm_store_selection_hold(fit)
    review <- fit$person_intervals
    if (!is.null(fit$encoding[["rating_records"]])) {
        fit$encoding$rating_record_hold <- review$hold_codes
        if (length(review$hold_codes)) {
            fields <- intersect(c("ModelSE", "RealSE", "ConditionalSE", "PosteriorSD", "WLE_SE", "ShrunkSE"),
                                names(fit$person))
            fit$person[fields] <- NA_real_
        }
        if (identical(fit$method, "MML"))
            fit$population$eap_reliability <- .mfrm_eap_reliability(fit, fit$readiness)
    }
    fit$person_intervals <- .mfrm_review_person_intervals(fit)
    .mfrm_check_local_results(fit)
}

.mfrm_print_person_intervals <- function(x) {
    if (is.null(x)) return(invisible(NULL))
    cat("  Person and reference Fair intervals: ", x$status,
        if (length(x$reason_codes)) paste0(" (", paste(x$reason_codes, collapse = ", "), ")"),
        ". See $person_intervals for checks and individual exceptions.\n", sep = "")
    if (x$status != "withheld") cat("  ", x$scope, "\n", sep = "")
}
