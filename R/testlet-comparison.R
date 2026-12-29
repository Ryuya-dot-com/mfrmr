# Score differences require a common origin and orientation in addition to
# the identical retained rows checked by .testlet_compare_models().
.mfrm_testlet_common_scale <- function(a, b) {
    e <- a$encoding
    if (!a$model %in% c("RSM", "PCM", "GPCM") || !identical(a$model, b$model) ||
        (a$model %in% c("PCM", "GPCM") && !identical(e$step_facet, b$step_facet)) ||
        (a$model == "GPCM" && (!setequal(e$slope_facets, b$slope_facet) ||
                               !identical(e$slope_type, b$slope_type))) ||
        !setequal(e$base_facets, b$prep$facets) ||
        length(e$interaction_meta) || length(b$prep$interaction_meta) ||
        any(e$facet_dummy != 0) ||
        any(vapply(seq_along(e$base_facets), function(i) {
            f <- e$base_facets[i]
            expected_s <- if (!is.null(b$prep$facet_signs)) as.integer(b$prep$facet_signs[[f]]) else -1L
            as.integer(e$facet_signs[i]) != expected_s
        }, logical(1))) ||
        any(e$has_custom_facet_map != 0 & !(e$base_facets %in% names(e$group_anchor_meta))) ||
        isTRUE(e$has_custom_step_map) || .mfrm_is_penalized(a))
        stop("Use the same unpenalized RSM, PCM, or GPCM, base facets, directions, slope structure, and step structure without interactions. Use anova() for fit comparisons alone.",
             call. = FALSE)
    ga_a <- e$group_anchors
    ga_b <- b$prep$group_anchors
    if (!is.null(ga_a) || !is.null(ga_b)) {
        norm_ga <- function(g) {
            if (is.null(g) || !nrow(g)) return(NULL)
            fc <- intersect(c("Facet", "facet"), names(g))[1L]
            lc <- intersect(c("Level", "level", "Element", "element"), names(g))[1L]
            gc <- intersect(c("Group", "group"), names(g))[1L]
            vc <- intersect(c("GroupValue", "Value", "Anchor", "value", "anchor"), names(g))[1L]
            out <- data.frame(Facet = as.character(g[[fc]]), Level = as.character(g[[lc]]),
                              Group = as.character(g[[gc]]), GroupValue = as.double(g[[vc]]),
                              stringsAsFactors = FALSE)
            out[order(out$Facet, out$Level, out$Group), , drop = FALSE]
        }
        na <- norm_ga(ga_a)
        nb <- norm_ga(ga_b)
        if (!isTRUE(all.equal(na, nb, check.attributes = FALSE, tolerance = 1e-12))) {
            stop("Score comparisons require identical group anchors.", call. = FALSE)
        }
    }
    if (a$model == "GPCM") {
        # Testlet GPCM always enforces GM(alpha) = 1 per slope family.
        all_gm1 <- length(e$slope_B) > 0L && all(vapply(e$slope_B, function(Bs) {
            ncol(Bs) == 0L || max(abs(colSums(Bs))) <= 1e-10
        }, logical(1)))
        if (!all_gm1) {
            stop("Score comparisons require geometric-mean-one slope constraints on all slope families.",
                 call. = FALSE)
        }
    }
    for (i in seq_along(e$base_facets)) {
        facet <- e$base_facets[i]
        fixed <- which(e$anchor_fixed[[i]] == 1)
        levels <- e$facet_levels[[facet]][fixed]
        anchor <- b$prep$anchor_map[[facet]]
        has_ga_f <- !is.null(e$group_anchor_meta[[facet]]) ||
            (is.data.frame(ga_b) && facet %in% ga_b$Facet)
        if ((!has_ga_f && e$facet_noncenter[i] != as.integer(length(fixed) > 0L)) ||
            !setequal(levels, names(anchor)) ||
            (length(fixed) && any(e$anchor_val[[i]][fixed] != anchor[levels])))
            stop("Score comparisons require identical anchors and centering for ", facet, ".", call. = FALSE)
    }
    fixed_mean <- e$pop_mode == 0L
    fixed_sd <- fixed_mean || isTRUE(e$fix_pop_sd)
    if ((!fixed_mean && (!identical(e$pop_col_names, "(Intercept)") || any(e$pop_X_mat != 1))) ||
        !identical(fixed_mean, b$fixed_spec$fixed_population_mean) ||
        !identical(fixed_sd, b$fixed_spec$fixed_person_variance) ||
        (fixed_mean && b$population_mean != 0) ||
        (fixed_sd && !isTRUE(all.equal(e$fixed_sigma^2, unname(b$person_variance), tolerance = 1e-12))))
        stop("Use matching population mean and variance constraints without covariates.", call. = FALSE)
}

.mfrm_compare_testlet_pair <- function(fits, labels, warn_constraints, nested, cuts,
                                       contrasts, facet, tolerance, se_type, level) {
    local <- vapply(fits, inherits, logical(1), what = "mfrm_testlet")
    if (length(fits) != 2L || sum(local) != 1L ||
        !inherits(fits[[which(!local)]], "mfrm_fit") || !identical(fits[[which(!local)]]$method, "MML"))
        stop("Supply one additive MML fit and one testlet fit. Use anova() for other testlet comparisons.", call. = FALSE)
    if (!is.logical(warn_constraints) || length(warn_constraints) != 1L || is.na(warn_constraints))
        stop("warn_constraints must be TRUE or FALSE.", call. = FALSE)
    if (is.null(labels)) labels <- ifelse(local, "Testlet", "Additive")
    if (!is.character(labels) || !is.null(dim(labels)) || length(labels) != 2L ||
        anyNA(labels) || any(!nzchar(trimws(labels))) || anyDuplicated(labels))
        stop("Supply two distinct nonempty model labels.", call. = FALSE)

    fits[[which(local)]] <- .testlet_review_saved(fits[[which(local)]])
    a <- fits[[which(!local)]]
    b <- fits[[which(local)]]
    .mfrm_testlet_common_scale(a, b)
    ic <- .testlet_compare_models(fits, labels, nested)
    status <- lapply(fits, function(f)
        if (inherits(f, "mfrm_testlet")) f$readiness else .mfrm_readiness(f))
    ready <- vapply(status, function(s) isTRUE(s$ready), logical(1))
    tab <- data.frame(Model = labels, Family = a$model, Method = "MML",
                      Specification = ic$Specification, N = vapply(fits, stats::nobs, numeric(1)),
                      ic[c("FreeParams", "LogLik", "AIC", "BIC")],
                      Converged = vapply(fits, function(f) isTRUE(f$converged), logical(1)),
                      Ready = ready, BICUnit = "persons", BIC_N = a$n_person)
    ok <- all(ready & tab$Converged)
    reason <- NULL
    if (!ok) {
        codes <- unique(unlist(lapply(status, `[[`, "reason_codes")))
        reason <- paste(c("Calibration requires review", codes), collapse = " / ")
    } else if (any(!is.finite(c(tab$AIC, tab$BIC)))) {
        reason <- "One or more information criteria are unavailable."
    }
    if (!is.null(reason) && warn_constraints) warning(reason, call. = FALSE)
    if (nested && warn_constraints)
        warning("No ordinary chi-square test for adding a variance component at the zero boundary.", call. = FALSE)
    tab$DeltaAIC <- if (is.null(reason)) tab$AIC - min(tab$AIC) else NA_real_
    tab$DeltaBIC <- if (is.null(reason)) tab$BIC - min(tab$BIC) else NA_real_

    scores <- lapply(fits, function(f) {
        if (inherits(f, "mfrm_testlet")) {
            p <- f$person
            return(data.frame(Person = as.character(p$Person), ObsCount = p$ObsCount,
                              EAP = p$Estimate, SD = p$SD %||% NA_real_))
        }
        p <- .mfrm_checked_persons(f)
        data.frame(Person = as.character(p$Person), ObsCount = p$ObsCount,
                   EAP = p$EAP, SD = p$PosteriorSD %||% NA_real_)
    })
    x <- scores[[1L]]
    y <- scores[[2L]]
    if (anyNA(x$Person) || anyDuplicated(x$Person) || anyDuplicated(y$Person) ||
        !setequal(x$Person, y$Person) || nrow(x) != a$n_person)
        stop("Cannot match person scores uniquely by ID.", call. = FALSE)
    y <- y[match(x$Person, y$Person), ]
    hold <- unique(c(.mfrm_person_record_hold(a), b$readiness$person_record_hold))
    hold <- paste(hold[nzchar(hold)], collapse = "; ")
    if (nzchar(hold)) x$SD <- y$SD <- NA_real_
    # WLE can be available even when that person's EAP integration failed.
    # Retain the descriptive points, but compare only verified EAP pairs.
    why <- rep("", nrow(x))
    why[!is.finite(x$SD) | x$SD <= 0 | !is.finite(y$SD) | y$SD <= 0] <- "eap_precision_unavailable"
    why[!is.finite(x$EAP) | !is.finite(y$EAP)] <- "nonfinite_person_measure"
    pending <- .mfrm_person_quadrature_blocked(a, eap = TRUE)
    why[x$Person %in% a$person$Person[pending]] <- "person_quadrature_not_verified"
    if (nzchar(hold)) why[] <- hold
    if (!ok) why[] <- reason
    use <- !nzchar(why)
    persons <- data.frame(Person = x$Person, ObsCount = x$ObsCount, FirstEAP = x$EAP, SecondEAP = y$EAP,
                          Change = ifelse(use, y$EAP - x$EAP, NA_real_),
                          FirstSD = x$SD, SecondSD = y$SD, Comparable = use, InferenceReason = why)
    delta <- abs(persons$Change[use])
    totals <- data.frame(Total = nrow(x), Comparable = sum(use), Unavailable = sum(!use))
    overall <- data.frame(totals, MeanAbsChange = if (any(use)) mean(delta) else NA_real_,
                          MaxAbsChange = if (any(use)) max(delta) else NA_real_,
                          FirstMeanSD = if (any(use)) mean(x$SD[use]) else NA_real_,
                          SecondMeanSD = if (any(use)) mean(y$SD[use]) else NA_real_)

    facets <- merge(fits[[1L]]$facets[c("Facet", "Level", "Estimate")],
                    fits[[2L]]$facets[c("Facet", "Level", "Estimate")],
                    by = c("Facet", "Level"), all = TRUE, sort = FALSE, suffixes = c("First", "Second"))
    if (anyDuplicated(facets[c("Facet", "Level")]) ||
        any(vapply(fits, function(f) nrow(f$facets) != nrow(facets), logical(1))))
        stop("Cannot match levels uniquely within each facet.", call. = FALSE)
    names(facets)[3:4] <- c("FirstEstimate", "SecondEstimate")
    facets$Change <- if (ok) facets$SecondEstimate - facets$FirstEstimate else NA_real_

    paired <- NULL
    if (!is.null(contrasts)) {
        estimates <- lapply(fits, function(f)
            mfrm_contrasts(f, contrasts, facet, level = level, se_type = se_type,
                           tolerance = tolerance)$estimates)
        common <- c("Facet", "Contrast", "Level", "Interval", "Unit", "IntervalScope",
                    if (!is.null(tolerance)) c("ToleranceLower", "ToleranceUpper"))
        fields <- c("Estimate", "SE", "Lower", "Upper", "Status",
                    if (!is.null(tolerance)) c("Decision", "DecisionReason"))
        paired <- data.frame(estimates[[1L]][common],
            stats::setNames(estimates[[1L]][fields], paste0("First", fields)),
            stats::setNames(estimates[[2L]][fields], paste0("Second", fields)))
        paired$Change <- if (ok) paired$SecondEstimate - paired$FirstEstimate else NA_real_
        if (!is.null(tolerance)) {
            available <- ok & paired$FirstStatus == "provided" & paired$SecondStatus == "provided"
            paired$DecisionChanged <- ifelse(available, paired$FirstDecision != paired$SecondDecision, NA)
        }
    }
    basis <- list(ic_comparable = is.null(reason), ic_reason = reason, eap_precision_checked = TRUE,
                  lrt_status = ic$LRTBasis[2L], direction = paste(labels[2L], "minus", labels[1L]))
    if (nzchar(hold)) basis$person_record_hold <- hold
    cmp <- structure(list(table = tab, lrt = NULL, comparison_basis = basis, persons = persons,
                   score_summary = overall, classification = NULL,
                   facets = facets, contrasts = paired,
                   block_design = .testlet_stages(b),
                   variance_intervals = .testlet_variance_intervals(b, level, se_type)),
              class = "mfrm_comparison")
    if (is.null(cuts)) cmp else .mfrm_classify_testlet_pair(cmp, cuts)
}

# A standalone saved comparison has no fits from which to recover the
# quadrature checks. A workflow can rebuild the comparison from both fits.
.mfrm_review_testlet_summary <- function(x) {
    if (!is.null(x$score_summary) && !isTRUE(x$comparison_basis$eap_precision_checked)) {
        x$score_summary <- x$classification <- NULL
        x$comparison_note <- paste(c(x$comparison_note,
            "The saved comparison lacks EAP precision checks. Run compare_mfrm() again with both fits."),
            collapse = " ")
    }
    x
}

# Score comparisons use verified EAP pairs. Workflow decisions additionally
# require the current exposure rule and a common additive logit cutoff.
.mfrm_classify_testlet_pair <- function(cmp, cuts, use = cmp$persons$Comparable, lower = FALSE) {
    persons <- cmp$persons
    use <- use & persons$Comparable
    persons$FirstCategory <- persons$SecondCategory <- NA_integer_
    persons$FirstCategory[use] <- .mfrm_point_category(persons$FirstEAP[use], cuts, lower = lower)
    persons$SecondCategory[use] <- .mfrm_point_category(persons$SecondEAP[use], cuts, lower = lower)
    use <- use & !is.na(persons$FirstCategory) & !is.na(persons$SecondCategory)
    persons$DecisionChanged <- persons$FirstCategory != persons$SecondCategory
    cmp$persons <- persons
    cmp$score_summary$Changed <- if (any(use)) sum(persons$DecisionChanged[use]) else NA_integer_
    cmp$classification <- do.call(rbind, lapply(seq_along(cuts), function(i) {
        before <- persons$FirstCategory[use] > i
        after <- persons$SecondCategory[use] > i
        data.frame(Label = names(cuts)[i] %||% as.character(cuts[i]), CutScore = unname(cuts[i]), CutUnit = "logit",
                   Total = length(use), Comparable = sum(use), Unavailable = sum(!use),
                   Up = sum(!before & after), Down = sum(before & !after),
                   Changed = sum(before != after), StableBelow = sum(!before & !after),
                   StableAbove = sum(before & after))
    }))
    if (!any(use))
        cmp$classification[c("Up", "Down", "Changed", "StableBelow", "StableAbove")] <- NA_integer_
    cmp
}
