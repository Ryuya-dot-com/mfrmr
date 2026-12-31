classification_table <- function(fit, rating_plan = NULL, cut_scores = 0, score_cuts = NULL, theta = seq(-3,
    3, by = 0.5), theta_weights = NULL, operational_cuts = cut_scores, facets = NULL, readiness_policy = c("error",
    "review"), additional_plan = NULL, combined_score_cuts = NULL,
    calibration_reps = 0L, calibration_seed = NULL, shared_fraction = 0,
    severity_shift = 0) {
    if (inherits(fit, c("mfrm_fit", "mfrm_testlet")) && !is.null(fit[["direction"]]) &&
        !identical(fit$direction$decision, "higher"))
        stop("classification_table() evaluates higher-is-passing logit and sum rules only. For lower Fair(M) cuts use mfrm_analysis(). Do not use a non-decision rubric for passing rates.", call. = FALSE)
    is_testlet <- inherits(fit, "mfrm_testlet")
    if (is_testlet) {
        .testlet_require_fit(fit)
        fit <- .testlet_review_saved(fit)
    } else {
        .mfrm_validate_fit(fit)
        if (!fit$model %in% c("RSM", "PCM", "GPCM") || !fit$method %in% c("MML", "JML") ||
            identical(fit$control$method_code, 1L) || (!is.null(fit$interactions) && nrow(fit$interactions) > 0L)) {
            stop("`fit` must be a native ordinary RSM/PCM/GPCM MML/JML calibration without interactions or random effects, or an `mfrm_testlet` fit.",
                call. = FALSE)
        }
    }
    readiness_policy <- match.arg(readiness_policy)
    nb <- if (is_testlet) {
        fit$near_boundary %||% .testlet_near_boundary_elements(fit$prep, fit$facets)
    } else {
        fit$boundary_audit$near_boundary %||% .mfrm_near_boundary_elements(fit)
    }
    if (is.data.frame(nb) && nrow(nb) > 0L) {
        nb_desc <- paste(sprintf("%s:%s (%d/%d %s)", nb$Facet, nb$Level, nb$ExtremeCount, nb$ObsCount, nb$Endpoint),
                         collapse = ", ")
        warning("Near-boundary extreme score concentration detected for ", nb_desc,
            ". Classification pass rates and Fair(M) averages may be severely shifted by the sum-to-zero origin; run sensitivity checks.",
            call. = FALSE)
    }
    show_unit <- !missing(cut_scores)
    cut_scores <- mfrm_validate_cut_scores(cut_scores, notify = show_unit)
    if (is.null(cut_scores))
        stop("Supply at least one true ability cut.", call. = FALSE)
    operational_cuts <- mfrm_validate_cut_scores(operational_cuts, "operational_cuts", notify = FALSE)
    if (length(operational_cuts) != length(cut_scores)) {
        stop("Supply one `operational_cuts` value per true ability cut.", call. = FALSE)
    }
    finite_vector <- function(x) is.numeric(x) && !is.complex(x) && !is.object(x) && is.null(dim(x)) && length(x) >
        0L && all(is.finite(x))
    if (!finite_vector(theta))
        stop("`theta` must be a nonempty finite numeric vector.", call. = FALSE)
    if (!finite_vector(shared_fraction) || length(shared_fraction) != 1L ||
        shared_fraction < 0 || shared_fraction > 1)
        stop("`shared_fraction` must be a number between 0 and 1.", call. = FALSE)
    if (shared_fraction > 0 && is.null(additional_plan))
        stop("Supply `additional_plan` with a positive `shared_fraction`.", call. = FALSE)
    shift <- c(initial = 0, additional = 0)
    if (!finite_vector(severity_shift) ||
        (is.null(names(severity_shift)) && length(severity_shift) != 1L) ||
        anyDuplicated(names(severity_shift)) || !all(names(severity_shift) %in% names(shift)))
        stop("Use a finite scalar or name each `severity_shift` value 'initial' or 'additional'.", call. = FALSE)
    if (is.null(names(severity_shift))) shift[] <- severity_shift
    else shift[names(severity_shift)] <- severity_shift
    if (any(shift != 0) && is.null(additional_plan))
        stop("Supply `additional_plan` with a nonzero `severity_shift`.", call. = FALSE)
    fitted_population <- identical(theta_weights, "fitted")
    if (fitted_population) {
        grid <- .mfrm_fitted_population_grid(fit, cut_scores, if (!missing(theta)) theta)
        theta <- grid$theta
        theta_weights <- grid$weights
    }
    if (!is.null(theta_weights) && (!finite_vector(theta_weights) || length(theta_weights) != length(theta) ||
        any(theta_weights < 0) || !any(theta_weights > 0))) {
        stop("`theta_weights` must match theta and be finite, nonnegative, with positive total mass.", call. = FALSE)
    }

    if (is_testlet) {
        pr <- fit$prep
        base_f <- unique(c(pr$testlet_cols, pr$facets))
        rating_min <- pr$rating_min
        n_cat <- pr$K + 1L
        retained_person <- match(as.character(pr$retained_data[[pr$person_col]]), pr$persons)
        obs_counts <- tabulate(retained_person[pr$w_vec > 0], nbins = length(pr$persons))
        obs_range <- if (length(obs_counts)) range(obs_counts) else c(0L, 0L)
        retained_unique <- unique(pr$retained_data[, base_f, drop = FALSE])
    } else {
        enc <- fit$encoding
        base_f <- enc$base_facets
        rating_min <- enc$rating_min
        n_cat <- enc$n_cat
        obs_range <- range(tabulate(enc$person0 + 1L, nbins = enc$n_person))
        retained_unique <- unique(enc$retained_data[, base_f, drop = FALSE])
    }

    if (is.null(facets)) {
        mapping <- stats::setNames(base_f, base_f)
    } else {
        if (anyNA(facets) || anyNA(names(facets)))
            stop("`facets` must not contain missing names.", call. = FALSE)
        if (!is.character(facets) || !is.null(dim(facets)) || any(!nzchar(trimws(facets))) ||
            anyDuplicated(names(facets)) || anyDuplicated(facets))
            stop("`facets` must map each model facet to a distinct, nonblank plan column exactly once.", call. = FALSE)
        if (is.null(names(facets))) {
            if (length(facets) != length(base_f))
                stop("Unnamed `facets` must match model facets length.", call. = FALSE)
            mapping <- stats::setNames(as.character(facets), base_f)
        } else {
            if (!setequal(names(facets), base_f))
                stop("Named `facets` must match model facets: ", paste(base_f, collapse = ", "), ".", call. = FALSE)
            mapping <- as.character(facets[base_f])
            names(mapping) <- base_f
        }
    }
    default_plan <- is.null(rating_plan)
    if (default_plan) {
        rating_plan <- retained_unique
        rownames(rating_plan) <- NULL
        names(rating_plan) <- unname(mapping)
    }
    plan <- if (is_testlet) {
        .mfrm_testlet_classification_plan(rating_plan, mapping, pr)
    } else {
        .mfrm_classification_plan(rating_plan, mapping, enc)
    }
    if (!is.null(combined_score_cuts) && is.null(additional_plan))
        stop("Supply `additional_plan` with `combined_score_cuts`.", call. = FALSE)
    calibration_reps <- .mfrm_validate_count(calibration_reps, "calibration_reps", lower = 0L)
    if (!is.null(calibration_seed))
        calibration_seed <- .mfrm_validate_count(calibration_seed, "calibration_seed", lower = 0L)
    if (calibration_reps && is_testlet)
        stop("Calibration bootstrap (`calibration_reps > 0`) is not supported for `mfrm_testlet`.", call. = FALSE)
    if (calibration_reps && (is.null(additional_plan) || is.null(theta_weights)))
        stop("Supply both `additional_plan` and `theta_weights` for calibration resampling.", call. = FALSE)
    levels <- if (is_testlet) pr$rating_levels else enc$rating_levels
    grades <- levels %||% (rating_min:(rating_min + n_cat - 1L))
    default_sum <- is.null(score_cuts)
    score_cuts <- .mfrm_sum_cut(score_cuts, "score_cuts", grades, nrow(plan))
    if (!is.null(additional_plan)) {
        additional_plan <- if (is_testlet) {
            .mfrm_testlet_classification_plan(additional_plan, mapping, pr)
        } else {
            .mfrm_classification_plan(additional_plan, mapping, enc)
        }
        combined_score_cuts <- .mfrm_sum_cut(combined_score_cuts, "combined_score_cuts",
                                              grades, nrow(plan) + nrow(additional_plan))
        if (anyDuplicated(rbind(plan, additional_plan)))
            stop("The additional plan must not repeat any initial rating cells.", call. = FALSE)
        if (is_testlet) {
            t1_col <- pr$testlet_cols[1L]
            if (any(additional_plan[[t1_col]] %in% plan[[t1_col]]))
                stop("Under `mfrm_testlet`, `additional_plan` must use disjoint Level-1 testlet blocks from `rating_plan` so initial and additional totals are conditionally independent given ability.",
                    call. = FALSE)
            if (default_sum)
                stop("Under `mfrm_testlet`, supply both `score_cuts` and `combined_score_cuts` with `additional_plan`.",
                    call. = FALSE)
        } else if (identical(fit$model, "GPCM") && default_sum) {
            stop("Paired WLE decisions with `additional_plan` require equal-slope RSM/PCM; under GPCM, supply both `score_cuts` and `combined_score_cuts`.",
                call. = FALSE)
        }
        if (default_sum != is.null(combined_score_cuts))
            stop("Supply both `score_cuts` and `combined_score_cuts`, or omit both for WLE.", call. = FALSE)
    }

    if (is_testlet) {
        tpars <- .mfrm_testlet_plan_parameters(fit, plan)
        offsets <- tpars$offsets
        sg0 <- tpars$sg0
        sg_idx <- sg0 + 1L
        step_cum_all <- tpars$step_cum
        step_min_vec <- tpars$step_cat_min
        step_max_vec <- tpars$step_cat_max
        alpha <- tpars$alpha
        slope_formula <- tpars$slope_formula
        cumulative <- step_cum_all[sg_idx, , drop = FALSE]
        min_sum <- 0L
        att_max_sum <- nrow(plan) * as.integer(pr$K)
        max_sum <- att_max_sum
    } else {
        pars <- .mfrm_newdata_parameters(fit, plan)
        offsets <- pars$offset
        sg0 <- as.integer(pars$group)
        sg_idx <- sg0 + 1L
        alpha <- pars$alpha
        slope_formula <- enc$slope_formula %||% 0L
        if (!is.null(alpha) && any(!is.finite(alpha) | alpha <= 0))
            stop("Classification requires finite positive discrimination slopes.", call. = FALSE)
        step_cum_all <- fit$step_cumulative
        step_min_vec <- enc$step_cat_min
        step_max_vec <- enc$step_cat_max
        cumulative <- step_cum_all[sg_idx, , drop = FALSE]
        min_sum <- sum(step_min_vec[sg_idx])
        att_max_sum <- sum(step_max_vec[sg_idx])
        max_sum <- nrow(plan) * (n_cat - 1L)
    }

    if (default_sum) {
        span_sum <- max(0L, att_max_sum - min_sum)
        score_cuts <- pmin(att_max_sum, pmax(min(att_max_sum, min_sum + 1L),
            min_sum + round(seq(1, length(cut_scores))/(length(cut_scores) + 1) * span_sum)))
    }
    if (!finite_vector(score_cuts) || length(score_cuts) != length(cut_scores) || any(score_cuts != floor(score_cuts)) ||
        any(diff(score_cuts) < 0) || any(score_cuts < 0 | score_cuts > max_sum + 1)) {
        stop("`score_cuts` must be nondecreasing integers from 0 through maximum sum + 1, one per true cut.",
            call. = FALSE)
    }

    if (is_testlet) {
        source <- fit$readiness
        if (!isTRUE(source$ready) && readiness_policy == "error") {
            advice <- .testlet_design_advice(source, model = fit$model, step_facet = fit$step_facet)
            stop("The source calibration is not ready: ", paste(source$reason_codes, collapse = ", "), ". ",
                if (length(advice)) paste0(advice, " ") else "",
                "Use readiness_policy = 'review' only for explicit review. See ?mfrmr_messages.",
                call. = FALSE)
        }
    } else {
        source <- .mfrm_readiness(fit)
        hold <- .mfrm_person_record_hold(fit)
        if (nzchar(hold)) source$person_record_hold <- hold
        if (identical(fit$method, "JML") && any(!.mfrm_jml_informative_persons(fit))) {
            source$reason_codes <- c(source$reason_codes, "boundary_not_scoring_ready:has_exclusions")
            source$ready <- FALSE
            source$status <- "review_required"
        }
        if (!isTRUE(source$ready) && readiness_policy == "error") {
            stop("The source calibration is not ready: ", paste(source$reason_codes, collapse = ", "), ". ",
                .mfrm_review_action(source$reason_codes, fit$interactions),
                " Use readiness_policy = 'review' only for explicit review. See ?mfrmr_messages.",
                call. = FALSE)
        }
    }

    score_map <- data.frame(ObservedScore = grades,
        InternalScore = rating_min:(rating_min + n_cat - 1L),
        CategoryScore = seq.int(0L, n_cat - 1L))
    cfg_model <- fit$model
    cfg_method <- fit$method
    n <- length(theta)
    categories <- seq_len(length(cut_scores) + 1L)
    true <- findInterval(theta, cut_scores) + 1L
    methods <- c("lee_sum", "rudner_normal")
    # Each grid point contributes the same methods and categories, in this order.
    # Construct each result table once, including rows with zero information.
    prob <- matrix(NA_real_, n * length(methods), length(categories))
    mass <- vector("list", n)
    info_vec <- exp_vec <- sem_vec <- numeric(n)
    has_eap_pop <- FALSE
    mu_pop <- NA_real_
    v_th <- NA_real_
    if (is_testlet) {
        if (is.finite(fit$population_mean) && is.finite(fit$person_variance) && fit$person_variance > 0) {
            has_eap_pop <- TRUE
            mu_pop <- as.double(fit$population_mean)
            v_th <- as.double(fit$person_variance)
        }
    } else if (identical(fit$method, "MML") && identical(fit$score_method, "EAP")) {
        pop_eap <- tryCatch(.mfrm_population_person_means(fit, fit$encoding$person_levels), error = function(e) NULL)
        u_mu <- if (!is.null(pop_eap) && length(pop_eap$mu)) unique(pop_eap$mu) else numeric(0)
        if (length(u_mu) == 1L && is.finite(u_mu) && is.finite(pop_eap$sigma) && pop_eap$sigma > 0) {
            has_eap_pop <- TRUE
            mu_pop <- as.double(u_mu)
            v_th <- as.double(pop_eap$sigma^2)
        }
    }
    last <- 0L
    for (i in seq_len(n)) {
        if (i > last) {
            first <- i
            last <- min(n, i - 1L + .mfrm_grid_batch_size(nrow(plan), n_cat))
            grid <- if (is_testlet) .mfrm_testlet_grid(theta[first:last], tpars) else
                .mfrm_classification_grid(theta[first:last], offsets, step_cum_all, sg0,
                    step_min_vec, step_max_vec, alpha, slope_formula)
        }
        j <- i - first + 1L
        point <- .mfrm_classification_result(theta[i], grid$pmf[j, ], grid$expected[j],
            grid$information[j], score_cuts, operational_cuts)
        prob[2L * i - 1L, ] <- point$lee
        prob[2L * i, ] <- point$rudner
        mass[[i]] <- point$pmf
        info_vec[i] <- point$information
        exp_vec[i] <- point$expected
        sem_vec[i] <- point$sem
    }
    results <- function(p, method) {
        id <- rep(seq_len(n), each = length(method))
        target <- true[id]
        status <- ifelse(rowSums(!is.finite(p)) == 0L, "available", "zero_information")
        tab <- data.frame(Point = id, Theta = theta[id], TrueCategory = target,
            Method = rep(method, n), Accuracy = p[cbind(seq_along(id), target)],
            Consistency = rowSums(p^2),
            Overclassification = rowSums(p * outer(target, categories, "<")),
            Underclassification = rowSums(p * outer(target, categories, ">")),
            ExpectedSum = exp_vec[id], Information = info_vec[id], SEM = sem_vec[id],
            Status = status, row.names = NULL)
        tab[status != "available", c("Accuracy", "Consistency", "Overclassification", "Underclassification")] <- NA_real_
        rows <- rep(seq_along(id), each = length(categories))
        pr <- data.frame(Point = id[rows], Theta = tab$Theta[rows], Method = tab$Method[rows],
            Category = categories, Probability = as.vector(t(p)), Status = status[rows], row.names = NULL)
        list(table = tab, probabilities = pr)
    }
    main <- results(prob, methods)
    table <- main$table
    probabilities <- main$probabilities
    id <- rep(seq_len(n), lengths(mass))
    scores <- data.frame(Point = id, Theta = theta[id], SumScore = sequence(lengths(mass)) - 1L,
                         Probability = unlist(mass, use.names = FALSE), row.names = NULL)
    if (has_eap_pop) {
        # Keep the historical output slot. Only a sufficient total supports
        # the same EAP decision for every pattern with that total.
        eap_status <- if (is_testlet && (tpars$v1 > 0 || tpars$v2 > 0)) {
            "eap_requires_testlet_patterns"
        } else if (length(unique(alpha)) > 1L) {
            "eap_requires_slope_patterns"
        } else "available"
        eap <- matrix(NA_real_, n, length(categories))
        decisions <- NULL
        if (eap_status == "available") {
            decisions <- .mfrm_eap_decisions(mu_pop, sqrt(v_th), operational_cuts,
                offsets, step_cum_all, sg0, step_min_vec, step_max_vec, alpha, slope_formula)
            if (is.null(decisions)) eap_status <- "eap_integration_unresolved"
            else if (anyNA(decisions$Category)) eap_status <- "eap_cut_unresolved"
            else for (h in categories) {
                idx <- decisions$SumScore[decisions$Category == h] + 1L
                eap[, h] <- vapply(mass, function(p) sum(p[idx]), numeric(1))
            }
        }
        shrunk <- results(eap, "eap_normal")
        shrunk$table$Status[] <- shrunk$probabilities$Status[] <- eap_status
    }
    cut_moments <- function(x) t(vapply(x, function(t) {
        if (is_testlet) {
            z <- .mfrm_testlet_classification_point(t, tpars, score_cuts, operational_cuts)
        } else {
            z <- mfrm_classification_response(t, offsets, step_cum_all, step_group0 = sg0,
                step_cat_min = step_min_vec, step_cat_max = step_max_vec, rating_min = 0,
                alpha = alpha, slope_formula = slope_formula)
        }
        c(z$expected, z$information, z$sem)
    }, numeric(3)))
    at_true <- cut_moments(cut_scores)
    at_operational <- if (identical(cut_scores, operational_cuts)) at_true else cut_moments(operational_cuts)
    cuts <- data.frame(Cut = names(cut_scores) %||% paste0("Cut", seq_along(cut_scores)), TrueCut = unname(cut_scores),
        OperationalAbilityCut = unname(operational_cuts), ScoreCut = unname(score_cuts), ExpectedSumAtTrueCut = at_true[,
            1], InformationAtTrueCut = at_true[, 2], SEMAtTrueCut = at_true[, 3], ExpectedSumAtOperationalCut = at_operational[,
            1], InformationAtOperationalCut = at_operational[, 2], SEMAtOperationalCut = at_operational[,
            3])
    population <- data.frame(Point = seq_len(n), Theta = unname(theta), Weight = if (is.null(theta_weights))
        NA_real_
    else unname(theta_weights), NormalizedWeight = NA_real_)
    marginal <- table[FALSE, c("Method", "Accuracy", "Consistency", "Overclassification", "Underclassification",
        "Status")]
    joint <- data.frame(Method = character(), TrueCategory = integer(), ObservedCategory = integer(), Probability = numeric(),
        Status = character())
    if (!is.null(theta_weights)) {
        w <- theta_weights/max(theta_weights)
        w <- w/sum(w)
        population$NormalizedWeight <- unname(w)
        marginal <- do.call(rbind, lapply(methods, function(method) {
            d <- table[table$Method == method & theta_weights[table$Point] > 0, , drop = FALSE]
            ok <- all(d$Status == "available")
            out <- data.frame(Method = method)
            for (col in c("Accuracy", "Consistency", "Overclassification", "Underclassification")) out[[col]] <- if (ok)
                sum(d[[col]] * w[d$Point])
            else NA_real_
            out$Status <- if (ok)
                "available"
            else "positive_weight_point_unavailable"
            out
        }))
        joint <- do.call(rbind, lapply(methods, function(method) {
            d <- probabilities[probabilities$Method == method & theta_weights[probabilities$Point] > 0, ]
            out <- expand.grid(TrueCategory = categories, ObservedCategory = categories)
            ok <- all(d$Status == "available")
            out$Probability <- vapply(seq_len(nrow(out)), function(j) {
                if (!ok)
                  return(NA_real_)
                take <- true[d$Point] == out$TrueCategory[j] & d$Category == out$ObservedCategory[j]
                sum(d$Probability[take] * w[d$Point[take]])
            }, 0)
            data.frame(Method = method, out, Status = if (ok)
                "available"
            else "positive_weight_point_unavailable")
        }))
    }
    table$SourceStatus <- rep(source$status, nrow(table))
    probabilities$SourceStatus <- rep(source$status, nrow(probabilities))
    scores$SourceStatus <- rep(source$status, nrow(scores))
    cuts$SourceStatus <- rep(source$status, nrow(cuts))
    marginal$SourceStatus <- rep(source$status, nrow(marginal))
    joint$SourceStatus <- rep(source$status, nrow(joint))
    cal_out <- list(model = cfg_model, method = cfg_method, offsets = offsets,
        cumulative_steps = cumulative, score_map = score_map)
    if (!is.null(alpha)) {
        cal_out$slopes <- alpha
        cal_out$slope_type <- if (is_testlet) fit$slope_type else enc$slope_type
    }
    if (is_testlet) {
        cal_out$testlet <- fit$testlet
        cal_out$testlet_variance <- fit$testlet_variance
    }
    eap_normal_out <- NULL
    if (has_eap_pop) {
        eap_tab <- shrunk$table
        eap_prb <- shrunk$probabilities
        eap_marg <- eap_tab[FALSE, c("Method", "Accuracy", "Consistency", "Overclassification", "Underclassification", "Status")]
        eap_joint <- data.frame(Method = character(), TrueCategory = integer(), ObservedCategory = integer(),
            Probability = numeric(), Status = character())
        if (!is.null(theta_weights)) {
            d_m <- eap_tab[theta_weights[eap_tab$Point] > 0, , drop = FALSE]
            ok_m <- all(d_m$Status == "available")
            eap_marg <- data.frame(Method = "eap_normal")
            for (col in c("Accuracy", "Consistency", "Overclassification", "Underclassification"))
                eap_marg[[col]] <- if (ok_m) sum(d_m[[col]] * w[d_m$Point]) else NA_real_
            eap_marg$Status <- eap_status
            d_p <- eap_prb[theta_weights[eap_prb$Point] > 0, , drop = FALSE]
            out_j <- expand.grid(TrueCategory = categories, ObservedCategory = categories)
            ok_p <- all(d_p$Status == "available")
            out_j$Probability <- vapply(seq_len(nrow(out_j)), function(j) {
                if (!ok_p) return(NA_real_)
                take <- true[d_p$Point] == out_j$TrueCategory[j] & d_p$Category == out_j$ObservedCategory[j]
                sum(d_p$Probability[take] * w[d_p$Point[take]])
            }, 0)
            eap_joint <- data.frame(Method = "eap_normal", out_j, Status = eap_status)
        }
        eap_tab$SourceStatus <- rep(source$status, nrow(eap_tab))
        eap_prb$SourceStatus <- rep(source$status, nrow(eap_prb))
        eap_marg$SourceStatus <- rep(source$status, nrow(eap_marg))
        eap_joint$SourceStatus <- rep(source$status, nrow(eap_joint))
        eap_normal_out <- list(table = eap_tab, probabilities = eap_prb,
            marginal = eap_marg, classification_matrix = eap_joint,
            decisions = decisions, status = eap_status,
            basis = if (eap_status == "available") "eap_by_category_sum" else "withheld")
    }
    notes <- c(
        if (is.null(levels)) "Lee uses the sum after subtracting the rating minimum from each score. Rudner uses operational ability cuts in logits."
        else "Lee cutoffs and expected sums use zero-based category indices. See calibration$score_map for original grades. Rudner uses operational ability cuts in logits.",
        if (default_sum) "The number of cuts determines their spacing on the sum scale. Changing the logit values alone leaves these sum cuts unchanged.",
        if (identical(cfg_model, "GPCM")) "Under GPCM, Rudner SEM uses discrimination-weighted Fisher information.",
        if (is_testlet) "Under mfrm_testlet, Lee integrates the summed-score PMF over testlet random effects. Effective information E[I_b / (1 + sigma^2_b * I_b)] is a Laplace approximation whose SEM can be slightly conservative (by a few percent) when testlet variance is large.",
        if (has_eap_pop) paste0(
            "Rudner assumes an approximately unbiased estimator and ignores EAP posterior shrinkage. ",
            if (eap_status == "available")
                "The historical $eap_normal slot now uses attainable totals and integrated posterior means. Check $eap_normal$decisions against the operational cuts."
            else paste0("EAP forecast withheld (", eap_status, "). ",
                if (is.null(decisions) && grepl("patterns", eap_status))
                    "Validate EAP decisions on complete response patterns. "
                else "Check posterior integration and cut proximity. ",
                "Lee remains a forecast for a separate sum rule.")),
        if (is_testlet) "SEM is inverse-information precision on the ability scale, conditional on fixed calibration and testlet random-effect integration."
        else "SEM is inverse-information precision on the ability scale, conditional on fixed calibration and local independence.",
        if (!is_testlet && .mfrm_is_penalized(fit)) "Calibration includes regularization or prior shrinkage; classification indices condition on those shrunken parameter estimates.",
        "Source review status applies to all rows; numerical availability does not establish source or approximation adequacy.",
        "The classification matrix contains joint population probabilities; its true-category row sums are the population proportions, not necessarily one.",
        "Marginal overclassification and underclassification average over the full supplied population. For two categories, divide each joint error probability by its true-category population proportion for a conditional false-pass or false-fail rate; a zero denominator is undefined.",
        "Conditioning on an observed decision instead uses that observed category's column sum in the joint matrix and answers a different question.",
        "Population indices require supplied true-ability weights; calibration, cut and population estimation uncertainty is excluded.")
    out <- list(table = table, probabilities = probabilities, scores = scores, cuts = cuts, marginal = marginal,
        classification_matrix = joint, population = population, rating_plan = plan, calibration = cal_out,
        source = source, settings = list(facets = mapping, readiness_policy = readiness_policy, category_rule = "lower_inclusive_upper_exclusive",
            cut_units = c(cut_scores = "logit", operational_cuts = "logit",
                          score_cuts = "category_sum", combined_score_cuts = "category_sum"),
            calibration = "fixed_point_estimates",
            repetition = if (is_testlet) "testlet_block_dependence_integrated" else "conditionally_independent_identical_plan",
            maximum_sum = max_sum,
            plan_source = if (default_plan) "unique_observed_cells" else "supplied",
            ratings_per_person = nrow(plan),
            observed_rating_range = obs_range,
            score_cut_source = if (default_sum) "equal_spacing" else "supplied",
            rating_min = rating_min), notes = notes)
    if (!is.null(eap_normal_out)) out$eap_normal <- eap_normal_out
    if (!is.null(levels)) {
        out$settings$rating_levels <- levels
        out$settings$rating_min <- levels[1L]
    }
    if (fitted_population) {
        out$settings$theta_weights <- "fitted"
        out$notes <- c(out$notes, "The MML pilot population gives equal weight to each retained person's covariate profile. These weights stay fixed in calibration refits.")
    }
    if (shared_fraction > 0) {
        out$settings$shared_fraction <- shared_fraction
        out$notes <- c(out$notes, "Shared quantiles are an assumed sensitivity scenario for paired totals. The fraction is not an estimated correlation.")
    }
    if (any(shift != 0)) {
        out$settings$severity_shift <- shift
        out$notes <- c(out$notes, "Severity shifts affect only the paired forecast in additional. Scoring rules and the main classification tables use the original calibration.")
    }
    if (!is.null(additional_plan)) {
        if (!default_sum && (!finite_vector(combined_score_cuts) || length(combined_score_cuts) != length(cut_scores) ||
            any(combined_score_cuts != floor(combined_score_cuts)) || any(diff(combined_score_cuts) < 0) ||
            any(combined_score_cuts < 0 | combined_score_cuts > max_sum + nrow(additional_plan) * (n_cat - 1L) + 1)))
            stop("Supply one valid nondecreasing integer `combined_score_cuts` value per cut.", call. = FALSE)
        out$additional <- .mfrm_additional_ratings(fit, out, additional_plan, true, operational_cuts,
            if (!default_sum) score_cuts, combined_score_cuts, !is.null(theta_weights))
        if (anyNA(out$additional$combined_decisions$RawSum))
            out$notes <- c(out$notes, "Unequally spaced grades do not generally give a unique raw total for a multi-rating category sum. RawSum is withheld for those plans.")
        if (calibration_reps)
            out$additional$calibration <- .mfrm_additional_bootstrap(fit, out, true, calibration_reps, calibration_seed)
    }
    if (default_plan || (default_sum && is.null(additional_plan))) {
        plan_note <- if (default_plan) sprintf(
            "Default plan uses all %d distinct rating cells per person (observed range %d to %d).",
            nrow(plan), out$settings$observed_rating_range[1], out$settings$observed_rating_range[2])
        cut_note <- if (default_sum) sprintf(
            "Lee uses equally spaced sum cuts (%s) independent of the logit values. Supply score_cuts to set the decision rule.",
            paste(score_cuts, collapse = ", "))
        message(paste(c(plan_note, cut_note), collapse = " "))
    }
    scope <- .mfrm_projection_scope(fit)
    mark <- function(x, keys, basis = scope) {
        for (key in intersect(keys, names(x)))
            if (is.data.frame(x[[key]])) {
                tab <- .mfrm_mark_projection(x[[key]], basis)
                if (key %in% c("table", "by_theta", "marginal", "classification_matrix", "by_score")) {
                    target <- switch(key, table = , by_theta = "at_theta",
                        by_score = "given_initial_score", "weighted_population")
                    tab$ForecastFor <- rep(target, nrow(tab))
                    tab$RatingsPerPerson <- rep(nrow(plan), nrow(tab))
                    if ("combined_decisions" %in% keys) {
                        tab$CombinedRatingsPerPerson <- rep(nrow(plan) + nrow(additional_plan), nrow(tab))
                        tab$Method <- rep(x$method, nrow(tab))
                    }
                }
                x[[key]] <- tab
            }
        x
    }
    main <- c("table", "probabilities", "scores", "cuts", "marginal", "classification_matrix")
    out <- mark(out, main)
    if (!is.null(out$eap_normal)) out$eap_normal <- mark(out$eap_normal, c(main, "decisions"))
    if (!is.null(out$additional)) {
        paired <- scope
        if (shared_fraction > 0) paired$basis <- "paired_quantile_scenario"
        out$additional <- mark(out$additional, c("by_theta", "by_score", "marginal",
            "initial_decisions", "combined_decisions"), paired)
    }
    out$notes <- c(.mfrm_projection_note(scope),
        "Consistency compares decisions on two replications of the plan at the same ability. It does not measure agreement between criteria.",
        out$notes)
    out
}

# Integrate the MML population over cells. Keep true category cuts on cell
# boundaries so that their population shares do not depend on grid spacing.
.mfrm_fitted_population_grid <- function(fit, cuts, theta) {
    if (inherits(fit, "mfrm_testlet")) {
        means <- as.double(fit$population_mean)
        sigma <- sqrt(as.double(fit$person_variance))
        if (!is.finite(means) || !is.finite(fit$person_variance) || fit$person_variance <= 0 || !is.finite(sigma))
            stop("Fitted population weights require a finite population mean and positive person variance.", call. = FALSE)
        shares <- 1
    } else {
        if (fit$method != "MML")
            stop("Fitted population weights require an MML calibration.", call. = FALSE)
        pop <- .mfrm_population_person_means(fit, fit$encoding$person_levels)
        if (!length(pop$mu) || any(!is.finite(pop$mu)) || pop$sigma <= 0)
            stop("Fitted population weights require finite means and a positive SD.", call. = FALSE)
        means <- unique(pop$mu)
        shares <- tabulate(match(pop$mu, means), nbins = length(means)) / length(pop$mu)
        sigma <- pop$sigma
    }
    if (is.null(theta)) {
        span <- range(means) + c(-7, 7) * sigma
        if (any(!is.finite(span)) || !is.finite(diff(span)) || diff(span) <= 0)
            stop("The fitted population range is numerically unresolved.", call. = FALSE)
        ends <- c(span[1], cuts[cuts > span[1] & cuts < span[2]], span[2])
        n <- pmax(1, ceiling(280 * (diff(ends) / diff(span))))
        breaks <- c(span[1], unlist(lapply(seq_along(n), function(i)
            seq(ends[i], ends[i + 1L], length.out = n[i] + 1L)[-1L])))
        # Even a cut outside the central grid needs mass on both sides.
        if (min(cuts) <= span[1])
            breaks <- c(min(cuts) - .05 * sigma, cuts[cuts < span[1]], breaks)
        if (max(cuts) >= span[2])
            breaks <- c(breaks, cuts[cuts > span[2]], max(cuts) + .05 * sigma)
        theta <- breaks[-1L] - diff(breaks) / 2
        boundaries <- breaks[-c(1L, length(breaks))]
    } else {
        if (length(theta) < 2L || any(diff(theta) <= 0))
            stop("Use strictly increasing theta points for fitted population weights.", call. = FALSE)
        # A supplied point at the cut belongs to the higher category.
        split <- findInterval(cuts, theta, left.open = TRUE)
        if (any(split == 0L | split == length(theta)) || anyDuplicated(split))
            stop("Supply a theta point in each true category or omit theta.", call. = FALSE)
        boundaries <- theta[-1L] / 2 + theta[-length(theta)] / 2
        boundaries[split] <- cuts
    }
    # Difference from the closer tail to retain small upper cell probabilities.
    tails <- vapply(boundaries, function(t) {
        z <- (t - means) / sigma
        c(sum(shares * stats::pnorm(z)), sum(shares * stats::pnorm(-z)))
    }, numeric(2))
    lower <- c(0, tails[1, ], 1)
    upper <- c(1, tails[2, ], 0)
    weights <- ifelse(lower[-length(lower)] < .5, diff(lower), -diff(upper))
    list(theta = theta, weights = weights)
}

.mfrm_classification_plan <- function(rating_plan, mapping, enc) {
    base_f <- enc$base_facets
    if (!is.data.frame(rating_plan) || !nrow(rating_plan) || anyDuplicated(names(rating_plan)) || anyDuplicated(unname(mapping)) ||
        !setequal(names(rating_plan), unname(mapping))) {
        stop("The rating plan must contain exactly the mapped facet columns and at least one rating.", call. = FALSE)
    }
    plan <- as.data.frame(rating_plan[unname(mapping)], stringsAsFactors = FALSE)
    names(plan) <- names(mapping)
    for (fi in seq_along(base_f)) {
        f <- base_f[fi]
        ids <- plan[[f]]
        if (!(is.character(ids) || is.factor(ids) || is.numeric(ids)) || !is.null(dim(ids)) || anyNA(ids) ||
            any(!nzchar(trimws(as.character(ids))))) {
            stop("Rating-plan identifiers must be nonmissing, nonblank vectors.", call. = FALSE)
        }
        plan[[f]] <- trimws(.mfrm_id_labels(ids, paste0("rating_plan$", mapping[[f]])))
        if (any(!plan[[f]] %in% enc$facet_levels[[fi]])) {
            stop("Unknown rating-plan level in facet `", f, "`.", call. = FALSE)
        }
    }
    if (anyDuplicated(plan))
        stop("Duplicate complete facet cells in the rating plan are not supported.", call. = FALSE)
    plan
}

.mfrm_testlet_classification_plan <- function(rating_plan, mapping, pr) {
    plan_cols <- unique(c(pr$testlet_cols, pr$facets))
    if (!is.data.frame(rating_plan) || !nrow(rating_plan) || anyDuplicated(names(rating_plan)) ||
        anyDuplicated(unname(mapping)) || !setequal(names(rating_plan), unname(mapping))) {
        stop("The rating plan must contain exactly the mapped testlet/facet columns and at least one rating.", call. = FALSE)
    }
    plan <- as.data.frame(rating_plan[unname(mapping)], stringsAsFactors = FALSE)
    names(plan) <- names(mapping)
    for (col in plan_cols) {
        ids <- plan[[col]]
        if (!(is.character(ids) || is.factor(ids) || is.numeric(ids)) || !is.null(dim(ids)) || anyNA(ids) ||
            any(!nzchar(trimws(as.character(ids))))) {
            stop("Rating-plan identifiers must be nonmissing, nonblank vectors.", call. = FALSE)
        }
        plan[[col]] <- trimws(.mfrm_id_labels(ids, paste0("rating_plan$", mapping[[col]])))
        if (col %in% pr$facets && any(!plan[[col]] %in% pr$facet_levels[[col]])) {
            stop("Unknown rating-plan level in facet `", col, "`.", call. = FALSE)
        }
    }
    if (anyDuplicated(plan))
        stop("Duplicate complete facet cells in the rating plan are not supported.", call. = FALSE)
    plan
}

.mfrm_testlet_plan_parameters <- function(fit, plan) {
    pr <- fit$prep
    n_row <- nrow(plan)
    offsets <- numeric(n_row)
    # mfrm_cpp_hier_testlet_eval computes eta = lat - shift_d where shift_d sums (-facet_signs) * Estimate;
    # .mfrm_eval_row_predictions computes eta = lat + offset, so offset adds (+facet_signs) * Estimate.
    for (f in pr$facets) {
        sub_f <- fit$facets[fit$facets$Facet == f, , drop = FALSE]
        mf <- match(plan[[f]], sub_f$Level)
        if (anyNA(mf))
            stop("Unknown rating-plan level in facet `", f, "`.", call. = FALSE)
        sf_dir <- if (!is.null(pr$facet_signs)) as.double(pr$facet_signs[[f]]) else -1.0
        offsets <- offsets + sf_dir * sub_f$Estimate[mf]
    }
    if (length(pr$interaction_meta) > 0L) {
        for (im in pr$interaction_meta) {
            dir_int <- if (!is.null(pr$facet_signs)) as.double(pr$facet_signs[[im$facet_a]]) else -1.0
            offsets <- offsets + dir_int * .testlet_interaction_estimate(fit, im, plan, "rating plan")
        }
    }
    sg0 <- if (!is.null(pr$step_facet)) {
        ms <- match(plan[[pr$step_facet]], pr$step_owners)
        if (anyNA(ms))
            stop("Unknown step_facet level in `rating_plan`.", call. = FALSE)
        as.integer(ms - 1L)
    } else {
        integer(n_row)
    }
    alpha <- NULL
    is_gpcm <- identical(pr$model, "GPCM") && length(pr$slope_facet) > 0L
    if (is_gpcm) {
        alpha <- rep(1.0, n_row)
        for (sf in pr$slope_facet) {
            sl_sub <- fit$slopes[fit$slopes$Facet == sf, , drop = FALSE]
            msl <- match(plan[[sf]], sl_sub$Level)
            if (anyNA(msl))
                stop("Unknown slope level in facet `", sf, "`.", call. = FALSE)
            alpha <- alpha * sl_sub$Estimate[msl]
        }
        if (any(!is.finite(alpha) | alpha <= 0))
            stop("Classification requires finite positive discrimination slopes.", call. = FALSE)
    }
    slope_formula <- if (identical(pr$slope_type, "ability_only")) 1L else 0L
    step_cum <- matrix(0.0, nrow(fit$step_mat), ncol(fit$step_mat) + 1L)
    for (s in seq_len(ncol(fit$step_mat))) {
        step_cum[, s + 1L] <- step_cum[, s] + fit$step_mat[, s]
    }
    eq <- fit$eval_quadrature %||% fit$quadrature
    q_rule <- function(x, nm) {
        val <- if (is.list(x)) x[[nm]] else if (!is.null(x) && nm %in% names(x)) unname(x[nm]) else NA_integer_
        if (is.list(val) && !is.null(val$nodes)) return(val)
        ord <- if (is.list(val)) as.integer(val$order) else as.integer(val)
        .testlet_gauss_hermite(ord)
    }
    v1 <- as.double(fit$testlet_variance[[1L]])
    v2 <- if (isTRUE(pr$has_t2)) as.double(fit$testlet_variance[[2L]]) else 0.0
    if (v1 > 0) {
        q1 <- q_rule(eq, "testlet1")
        u1 <- sqrt(v1) * q1$nodes
        w1 <- q1$weights
    } else {
        u1 <- 0.0
        w1 <- 1.0
    }
    if (isTRUE(pr$has_t2) && v2 > 0) {
        q2 <- q_rule(eq, "testlet2")
        u2 <- sqrt(v2) * q2$nodes
        w2 <- q2$weights
    } else {
        u2 <- 0.0
        w2 <- 1.0
    }
    t1 <- as.character(plan[[pr$testlet_cols[1L]]])
    t2 <- if (isTRUE(pr$has_t2)) as.character(plan[[pr$testlet_cols[2L]]]) else NULL
    blocks <- lapply(split(seq_len(n_row), t1), function(idx_b) {
        if (isTRUE(pr$has_t2)) {
            list(idx = idx_b, subs = unname(split(idx_b, t2[idx_b])))
        } else {
            list(idx = idx_b, subs = NULL)
        }
    })
    list(offsets = offsets, sg0 = sg0, alpha = alpha, slope_formula = slope_formula,
        step_cum = step_cum, step_cat_min = integer(nrow(step_cum)),
        step_cat_max = rep.int(as.integer(pr$K), nrow(step_cum)),
        K = as.integer(pr$K), has_t2 = isTRUE(pr$has_t2),
        v1 = v1, v2 = v2, u1 = u1, w1 = w1, u2 = u2, w2 = w2,
        blocks = unname(blocks))
}

# One conditional score distribution per row. Accumulate the shorter
# distribution in increasing score order, as in the scalar convolution.
.mfrm_convolve_pmfs <- function(a, b) {
    if (ncol(a) > ncol(b)) return(.mfrm_convolve_pmfs(b, a))
    if (ncol(a) == 1L) return(b * a[, 1L])
    out <- matrix(0, nrow(a), ncol(a) + ncol(b) - 1L)
    for (i in seq_len(ncol(a))) {
        cells <- i - 1L + seq_len(ncol(b))
        out[, cells] <- out[, cells, drop = FALSE] + a[, i] * b
    }
    out
}

.mfrm_classification_pmf <- function(probs) {
    pmf <- as.vector(mfrm_cpp_sum_distribution(probs, nrow(probs)))
    z <- sum(pmf)
    if (any(!is.finite(pmf)) || any(pmf < 0) || abs(z - 1) > 1e-10)
        stop("Classification summed-score probability mass is numerically unresolved.", call. = FALSE)
    pmf / z
}

# For independent common-slope ratings P(Y | sum, theta) is free of theta.
# Consequently P(sum | theta) is a likelihood for the EAP of any such pattern.
# Integrate under the fitted prior, independently of the evaluation points.
.mfrm_eap_decisions <- function(mu, sigma, cuts, offsets, cumulative, group, lower, upper,
                                alpha, slope_formula) {
    lo <- lower[group + 1L]
    hi <- upper[group + 1L]
    totals <- seq.int(sum(lo), sum(hi))
    # On the standard normal scale the negative log posterior curvature is
    # bounded by 1 + sigma^2 * sum(a^2 * span^2 / 4). Resolve even narrow peaks.
    a <- alpha %||% 1
    precision <- sqrt(1 + sum((sigma * a * (hi - lo) / 2)^2))
    m <- ceiling(24 * precision)
    if (!is.finite(m) || m > .Machine$integer.max / 4) return(NULL)
    z <- seq.int(-2 * m, 2 * m) * (6 / m)
    pmf <- .mfrm_plan_grid_pmf(mu + sigma * z, offsets, cumulative, group, lower, upper,
                               alpha, slope_formula, totals)
    # Validate both quadrature resolution and truncation. Outside +/-12 SD
    # each total probability is at most one, so the normal tails bound both
    # the omitted prior mass and its first absolute moment.
    w <- stats::dnorm(z)
    w[c(1L, length(w))] <- w[1L] / 2
    coarse <- w
    coarse[seq.int(2L, length(w), 2L)] <- 0
    mass <- drop(pmf %*% w)
    if (any(mass <= 0)) return(NULL)
    fine <- mu + sigma * drop(pmf %*% (w * z)) / mass
    check <- mu + sigma * drop(pmf %*% (coarse * z)) / drop(pmf %*% coarse)
    tail_bound <- 2 * (sigma * stats::dnorm(12) + abs(fine - mu) * stats::pnorm(-12)) /
        (mass * (6 / m))
    if (any(!is.finite(c(fine, check))) || any(diff(fine) <= 0) ||
        any(abs(fine - check) + tail_bound > 1e-9)) return(NULL)
    # For a common symmetric scale with opposing offsets, reflection about
    # the prior mean fixes the middle total. Preserve this exact tie.
    if (length(totals) %% 2L && length(unique(group)) == 1L) {
        steps <- cumulative[group[1L] + 1L, seq.int(lo[1L], hi[1L]) + 1L]
        eta <- sort(if (slope_formula == 1L) a * mu + offsets else a * (mu + offsets))
        if (all(steps == rev(steps)) && all(eta == -rev(eta))) {
            mid <- (length(totals) + 1L) / 2
            fine[mid] <- check[mid] <- mu
        }
    }
    category <- .mfrm_point_category(fine, cuts)
    other <- .mfrm_point_category(check, cuts)
    category[!(fine %in% cuts) & (is.na(other) | category != other)] <- NA_integer_
    data.frame(SumScore = totals, Estimate = fine, Category = category)
}

.mfrm_rudner_normal <- function(theta, sem, operational_cuts) {
    rudner <- rep(NA_real_, length(operational_cuts) + 1L)
    if (is.finite(sem)) {
        cuts <- c(-Inf, operational_cuts, Inf)
        edges <- (cuts - theta) / sem
        rudner <- vapply(seq_along(rudner), function(h) {
            lo <- edges[h]
            hi <- edges[h + 1L]
            tails <- if (lo >= 0)
                stats::pnorm(c(lo, hi), lower.tail = FALSE)
            else stats::pnorm(c(hi, lo))
            value <- tails[1L] - tails[2L]
            width <- (cuts[h + 1L] - cuts[h]) / sem
            if (is.finite(lo) && is.finite(width) && width > 0 && value < 1e-04 * tails[1L]) {
                peak <- stats::dnorm(max(lo, min(0, lo + width)), log = TRUE)
                if (is.finite(peak)) {
                    mass <- stats::integrate(function(t) exp(stats::dnorm(lo + t * width, log = TRUE) -
                        peak), 0, 1, rel.tol = 1e-10, abs.tol = 0)$value
                    value <- exp(log(width) + peak + log(mass))
                }
            }
            value
        }, 0)
        if (any(!is.finite(rudner)) || any(rudner < 0) || abs(sum(rudner) - 1) > 1e-10)
            stop("Classification normal probabilities are numerically unresolved.", call. = FALSE)
    }
    rudner
}

mfrm_classification_response <- function(theta, offsets, cumulative, step_group0 = NULL, step_cat_min = NULL,
    step_cat_max = NULL, rating_min = 0, alpha = NULL, slope_formula = 0L, by_row = FALSE) {
    eta_vec <- theta + offsets
    if (any(!is.finite(theta)) || any(!is.finite(offsets)) || any(!is.finite(eta_vec)))
        stop("Classification response probabilities are numerically unresolved.", call. = FALSE)
    if (!is.null(alpha) && any(!is.finite(alpha) | alpha <= 0))
        stop("Classification requires finite positive discrimination slopes.", call. = FALSE)
    if (is.null(step_group0))
        step_group0 <- seq_len(nrow(cumulative)) - 1L
    if (is.null(step_cat_min)) {
        step_cat_min <- apply(cumulative, 1L, function(r) {
            w <- which(is.finite(r))
            if (length(w)) min(w) - 1L else 0L
        })
    }
    if (is.null(step_cat_max)) {
        step_cat_max <- apply(cumulative, 1L, function(r) {
            w <- which(is.finite(r))
            if (length(w)) max(w) - 1L else ncol(cumulative) - 1L
        })
    }
    pred <- .mfrm_eval_row_predictions(
        eta_vec = eta_vec,
        step_cum = cumulative,
        step_group0 = step_group0,
        step_cat_min = step_cat_min,
        step_cat_max = step_cat_max,
        rating_min = 0,
        alpha_vec = alpha,
        theta_vec = if (!is.null(alpha)) rep(as.double(theta), length.out = length(eta_vec)) else NULL,
        base_eta_vec = if (!is.null(alpha)) offsets else NULL,
        slope_formula = slope_formula
    )
    p <- pred$probs
    if (any(!is.finite(p)) || any(p < 0) || any(abs(rowSums(p) - 1) > 1e-10) ||
        any(!is.finite(pred$expected)) || any(!is.finite(pred$variance)))
        stop("Classification response probabilities are numerically unresolved.", call. = FALSE)
    a_sq <- if (is.null(alpha)) rep(1, length(offsets)) else alpha^2
    if (by_row) return(list(probs = p, expected = pred$expected, information = a_sq * pred$variance))
    information <- sum(a_sq * pred$variance)
    list(probs = p, expected = sum(pred$expected), information = information, sem = 1/sqrt(information))
}

mfrm_classification_point <- function(theta, offsets, cumulative, score_cuts, operational_cuts, step_group0 = NULL,
    step_cat_min = NULL, step_cat_max = NULL, rating_min = 0, alpha = NULL, slope_formula = 0L) {
    x <- mfrm_classification_response(theta, offsets, cumulative, step_group0 = step_group0, step_cat_min = step_cat_min,
        step_cat_max = step_cat_max, rating_min = rating_min, alpha = alpha, slope_formula = slope_formula)
    pmf <- .mfrm_classification_pmf(x$probs)
    .mfrm_classification_result(theta, pmf, x$expected, x$information, score_cuts, operational_cuts)
}

.mfrm_classification_result <- function(theta, pmf, expected, information, score_cuts, operational_cuts) {
    sem <- 1 / sqrt(information)
    bands <- findInterval(seq_along(pmf) - 1L, score_cuts) + 1L
    lee <- vapply(seq_len(length(score_cuts) + 1L), function(h) sum(pmf[bands == h]), 0)
    rudner <- .mfrm_rudner_normal(theta, sem, operational_cuts)
    list(expected = expected, information = information, sem = sem, pmf = pmf, lee = lee, rudner = rudner)
}

.mfrm_testlet_classification_point <- function(theta, tpars, score_cuts, operational_cuts) {
    g <- .mfrm_testlet_grid(theta, tpars)
    .mfrm_classification_result(theta, g$pmf[1L, ], g$expected, g$information, score_cuts, operational_cuts)
}

# Keep the ability grid in rows. Only ratings in the same block share a
# random effect. Average conditional masses before combining independent blocks.
.mfrm_testlet_grid <- function(theta, tpars) {
    if (any(!is.finite(theta)))
        stop("Classification response probabilities are numerically unresolved.", call. = FALSE)
    b <- length(theta)
    pmf_total <- matrix(1, b, 1L)
    info_total <- numeric(b)
    K <- tpars$K
    mixture <- function(rows, location, nodes, weights, variance) {
        pmf <- matrix(0, b, length(rows) * K + 1L)
        information <- numeric(b)
        batch <- .mfrm_grid_batch_size(b * length(rows), K + 1L)
        for (start in seq.int(1L, length(nodes), by = batch)) {
            idx <- seq.int(start, min(start + batch - 1L, length(nodes)))
            points <- rep(location, times = length(idx)) + rep(nodes[idx], each = b)
            grid <- .mfrm_classification_grid(points, tpars$offsets[rows], tpars$step_cum,
                tpars$sg0[rows], tpars$step_cat_min, tpars$step_cat_max,
                tpars$alpha[rows], tpars$slope_formula)
            for (i in seq_along(idx)) {
                use <- (i - 1L) * b + seq_len(b)
                w <- weights[idx[i]]
                pmf <- pmf + w * grid$pmf[use, , drop = FALSE]
                info <- grid$information[use]
                information <- information + w * (info / (1.0 + variance * info))
            }
        }
        list(pmf = pmf, information = information)
    }
    for (blk in tpars$blocks) {
        if (!tpars$has_t2) {
            r <- mixture(blk$idx, theta, tpars$u1, tpars$w1, tpars$v1)
            pmf_b <- r$pmf
            info_b <- r$information
        } else {
            pmf_b <- matrix(0, b, length(blk$idx) * K + 1L)
            info_b <- numeric(b)
            for (m in seq_along(tpars$u1)) {
                th_m <- theta + tpars$u1[m]
                pmf_m <- matrix(1, b, 1L)
                info_sub <- numeric(b)
                for (rows in blk$subs) {
                    r <- mixture(rows, th_m, tpars$u2, tpars$w2, tpars$v2)
                    pmf_m <- .mfrm_convolve_pmfs(pmf_m, r$pmf)
                    info_sub <- info_sub + r$information
                }
                info_m <- info_sub / (1.0 + tpars$v1 * info_sub)
                pmf_b <- pmf_b + tpars$w1[m] * pmf_m
                info_b <- info_b + tpars$w1[m] * info_m
            }
        }
        pmf_total <- .mfrm_convolve_pmfs(pmf_total, pmf_b)
        info_total <- info_total + info_b
    }
    z <- rowSums(pmf_total)
    if (any(!is.finite(pmf_total)) || any(pmf_total < 0) || any(abs(z - 1) > 1e-10))
        stop("Classification summed-score probability mass is numerically unresolved.", call. = FALSE)
    pmf_total <- pmf_total / z
    expected <- rowSums(pmf_total * rep(seq_len(ncol(pmf_total)) - 1L, each = b))
    list(pmf = pmf_total, expected = expected, information = info_total)
}

.mfrm_raw_totals <- function(totals, n, enc) {
    levels <- enc$rating_levels
    if (is.null(levels)) return(totals + n * as.double(enc$rating_min))
    if (n == 1L) return(levels[totals + 1L])
    n * levels[1L] + .mfrm_grade_step(levels) * totals
}

# With unit weights and Rasch slopes, a plan's WLE depends on the total.
# Use one admissible pattern per attainable total and the same scorer as predict().
.mfrm_plan_decisions <- function(fit, plan, cuts, sum_cuts) {
    if (inherits(fit, "mfrm_testlet")) {
        totals <- seq.int(0L, nrow(plan) * as.integer(fit$prep$K))
        map <- data.frame(SumScore = totals, RawSum = .mfrm_raw_totals(totals, nrow(plan), fit$prep))
        map$Category <- findInterval(totals, sum_cuts) + 1L
        return(map)
    }
    enc <- fit$encoding
    group <- .mfrm_newdata_parameters(fit, plan)$group + 1L
    low <- enc$step_cat_min[group]
    span <- enc$step_cat_max[group] - low
    totals <- sum(low) + seq.int(0L, sum(span))
    map <- data.frame(SumScore = totals, RawSum = .mfrm_raw_totals(totals, nrow(plan), enc))
    if (!is.null(sum_cuts)) {
        map$Category <- findInterval(totals, sum_cuts) + 1L
        return(map)
    }
    index <- rep(seq_along(totals), each = nrow(plan))
    d <- plan[rep(seq_len(nrow(plan)), times = length(totals)), , drop = FALSE]
    d[[enc$person_col]] <- index
    d[[enc$score_col]] <- as.double(enc$rating_min) + low +
        pmin(span, pmax(0, index - 1L - (cumsum(span) - span)))
    # These are synthetic category indices. Missing codes apply to source grades only.
    scores <- .mfrm_fixed_wle(fit, d, .mfrm_newdata_parameters(fit, d), incoming = FALSE)
    scores <- scores[match(seq_along(totals), scores$Person), ]
    map$WLE <- scores$Estimate
    map$Status <- scores$Status
    map$Category <- .mfrm_score_category(scores, cuts)
    map
}

# Two inverse CDFs evaluated at the same uniform quantile. Accumulate
# both tails from zero to preserve rare rows that would round away near one.
.mfrm_shared_totals <- function(a, b) {
    half <- function(x, y) {
        xx <- pmin(cumsum(x), .5)
        yy <- pmin(cumsum(y), .5)
        mass <- outer(xx, yy, pmin) - outer(c(0, xx[-length(xx)]), c(0, yy[-length(yy)]), pmax)
        pmax(mass, 0)
    }
    half(a, b) + half(rev(a), rev(b))[rev(seq_along(a)), rev(seq_along(b)), drop = FALSE]
}

.mfrm_grid_batch_size <- function(ratings, categories) {
    max(1L, floor(65536 / (as.double(ratings) * categories)))
}

# Convolve independently down the grid, preserving the scalar order of
# ratings and categories. Each row is a distinct conditional distribution.
.mfrm_classification_grid <- function(theta, offsets, cumulative, group, lower, upper, alpha, slope_formula) {
    n <- length(offsets)
    b <- length(theta)
    r <- mfrm_classification_response(rep(theta, each = n), rep(offsets, b),
        cumulative, rep(group, b), lower, upper,
        alpha = if (!is.null(alpha)) rep(alpha, b), slope_formula = slope_formula, by_row = TRUE)
    mass <- mfrm_cpp_sum_distribution(r$probs, n)
    z <- rowSums(mass)
    if (any(!is.finite(mass)) || any(mass < 0) || any(abs(z - 1) > 1e-10))
        stop("Classification summed-score probability mass is numerically unresolved.", call. = FALSE)
    list(pmf = mass / z, expected = colSums(matrix(r$expected, n)),
        information = colSums(matrix(r$information, n)))
}

.mfrm_plan_grid_pmf <- function(theta, offsets, cumulative, group, lower, upper, alpha, slope_formula, totals) {
    n <- length(offsets)
    k <- ncol(cumulative)
    batch <- .mfrm_grid_batch_size(n, k)
    out <- matrix(0, length(totals), length(theta))
    for (start in seq.int(1L, length(theta), by = batch)) {
        idx <- seq.int(start, min(start + batch - 1L, length(theta)))
        grid <- .mfrm_classification_grid(theta[idx], offsets, cumulative, group, lower,
            upper, alpha, slope_formula)
        out[, idx] <- t(grid$pmf[, totals + 1L, drop = FALSE])
    }
    out
}

.mfrm_additional_ratings <- function(fit, initial, extra, truth, cuts, sum_cuts, combined_cuts, weighted,
                                     reduction_only = FALSE) {
    is_testlet <- inherits(fit, "mfrm_testlet")
    plan <- initial$rating_plan
    # A bootstrap refit changes response probabilities but not the scoring rules in use.
    before <- initial$additional$initial_decisions %||% .mfrm_plan_decisions(fit, plan, cuts, sum_cuts)
    after <- initial$additional$combined_decisions %||% .mfrm_plan_decisions(fit, rbind(plan, extra), cuts, combined_cuts)
    if (is_testlet) {
        tpars_extra <- .mfrm_testlet_plan_parameters(fit, extra)
        sums <- seq.int(0L, nrow(extra) * as.integer(fit$prep$K))
    } else {
        enc <- fit$encoding
        pars <- .mfrm_newdata_parameters(fit, extra)
        group <- pars$group + 1L
        sums <- seq.int(sum(enc$step_cat_min[group]), sum(enc$step_cat_max[group]))
        sform <- enc$slope_formula %||% 0L
    }
    shared <- initial$settings$shared_fraction %||% 0
    shift <- initial$settings$severity_shift %||% c(initial = 0, additional = 0)
    # Each row retains the original score. Only the additional ratings are drawn.
    next_cat <- matrix(after$Category[outer(before$SumScore, sums, "+") - min(after$SumScore) + 1L],
                       nrow = nrow(before))
    old_cat <- before$Category
    if (!reduction_only) {
        up <- next_cat > old_cat
        down <- next_cat < old_cat
    }
    pop <- initial$population
    # The pilot rule stays fixed. A severity increase lowers the response logit.
    redraw_initial <- !is.null(initial$additional) || shift[["initial"]] != 0
    if (!redraw_initial) {
        p0 <- matrix(initial$scores$Probability, ncol = nrow(pop))[before$SumScore + 1L, , drop = FALSE]
    } else {
        if (is_testlet) old_tpars <- .mfrm_testlet_plan_parameters(fit, plan)
        else old <- .mfrm_newdata_parameters(fit, plan)
    }
    available <- !is.na(old_cat) & rowSums(is.na(next_cat)) == 0
    if (!all(available))
        warning("Some WLE decisions are unavailable. Affected probabilities are missing.", call. = FALSE)

    metrics <- c("ErrorBefore", "ErrorAfter", "Corrected", "Worsened", "Up", "Down",
                 "OverBefore", "UnderBefore", "OverAfter", "UnderAfter")
    # The bootstrap retains only the net reduction overall and by starting
    # score. Keep the corrected and worsened masses separate until the end.
    if (reduction_only) metrics <- c("Corrected", "Worsened")
    else by_theta <- matrix(0, nrow(pop), length(metrics), dimnames = list(NULL, metrics))
    joint <- matrix(0, nrow(before), length(metrics), dimnames = list(NULL, metrics))
    # Reuse one response calculation per block of ability points. Columns
    # remain in population order, even for repeated or unsorted values.
    pmf <- function(x, totals, shift_logit) {
        if (is_testlet) {
            x$offsets <- x$offsets - shift_logit
            out <- matrix(0, length(totals), nrow(pop))
            batch <- .mfrm_grid_batch_size(length(x$offsets), x$K + 1L)
            for (start in seq.int(1L, nrow(pop), by = batch)) {
                idx <- seq.int(start, min(nrow(pop), start + batch - 1L))
                grid <- .mfrm_testlet_grid(pop$Theta[idx], x)
                out[, idx] <- t(grid$pmf[, totals + 1L, drop = FALSE])
            }
            return(out)
        }
        .mfrm_plan_grid_pmf(pop$Theta, x$offset - shift_logit, fit$step_cumulative,
            x$group, enc$step_cat_min, enc$step_cat_max, x$alpha, sform, totals)
    }
    if (redraw_initial)
        p0 <- pmf(if (is_testlet) old_tpars else old, before$SumScore, shift[["initial"]])
    extra_mass <- pmf(if (is_testlet) tpars_extra else pars, sums, shift[["additional"]])
    for (i in seq_len(nrow(pop))) {
        p <- extra_mass[, i]
        # Adjacent points in the same true category share both error masks.
        if (i == 1L || truth[i] != truth[i - 1L]) {
            wrong <- old_cat != truth[i]
            wrong_after <- next_cat != truth[i]
            corrected <- wrong & !wrong_after
            worsened <- !wrong & wrong_after
        }
        conditional <- cbind(corrected %*% p, worsened %*% p)
        if (!reduction_only)
            conditional <- cbind(wrong, wrong_after %*% p, conditional, up %*% p, down %*% p,
                                 old_cat > truth[i], old_cat < truth[i],
                                 (next_cat > truth[i]) %*% p, (next_cat < truth[i]) %*% p)
        conditional[!available, ] <- NA_real_
        mass <- conditional * p0[, i]
        if (shared > 0) {
            paired <- .mfrm_shared_totals(p0[, i], p)
            coupled <- cbind(rowSums(paired * corrected), rowSums(paired * worsened))
            if (!reduction_only)
                coupled <- cbind(wrong * p0[, i], rowSums(paired * wrong_after), coupled,
                    rowSums(paired * up), rowSums(paired * down),
                    (old_cat > truth[i]) * p0[, i], (old_cat < truth[i]) * p0[, i],
                    rowSums(paired * (next_cat > truth[i])), rowSums(paired * (next_cat < truth[i])))
            mass <- (1 - shared) * mass + shared * coupled
        }
        mass[p0[, i] == 0, ] <- 0
        if (!reduction_only) by_theta[i, ] <- colSums(mass)
        if (weighted && pop$NormalizedWeight[i] > 0)
            joint <- joint + pop$NormalizedWeight[i] * mass
    }
    finish <- function(values) {
        x <- as.data.frame(values)
        x$Changed <- x$Up + x$Down
        x$ErrorReduction <- x$Corrected - x$Worsened
        x$Status <- ifelse(is.finite(x$ErrorReduction), "available", "wle_unavailable")
        x$SourceStatus <- initial$source$status
        # Leave the original columns in place for positional consumers.
        direction <- c("OverBefore", "UnderBefore", "OverAfter", "UnderAfter")
        x[c(setdiff(names(x), direction), direction)]
    }
    by_score <- marginal <- NULL
    if (weighted) {
        pr <- as.vector(p0 %*% pop$NormalizedWeight)
        conditional <- joint / pr
        conditional[pr == 0, ] <- NA_real_
        if (reduction_only) {
            totals <- colSums(joint)
            net <- totals[[1L]] - totals[[2L]]
            return(list(marginal = list(ErrorReduction = net,
                            Status = if (is.finite(net)) "available" else "wle_unavailable"),
                        by_score = list(ErrorReduction = conditional[, 1L] - conditional[, 2L])))
        }
        by_score <- data.frame(before[intersect(c("SumScore", "RawSum", "WLE", "Category"), names(before))],
                               Probability = pr, finish(conditional))
        by_score$Status[pr == 0] <- "zero_probability"
        marginal <- finish(t(colSums(joint)))
    }
    assumption <- if (shared > 0)
        paste0("Original ratings retained. Assumed shared quantile fraction for conditional totals = ", shared, ".")
    else if (is_testlet)
        "Original ratings retained. Additional Level-1 testlet blocks independent of initial blocks given ability and fixed calibration."
    else "Original ratings retained. Additional ratings independent given ability and fixed calibration."
    if (any(shift != 0))
        assumption <- paste0(assumption, " Assumed severity shifts in logits (positive is stricter): initial ",
                             shift[1], ", additional ", shift[2], ". Scoring rules unchanged.")
    list(method = if (is.null(sum_cuts)) "wle" else "lee_sum",
         rating_plan = extra, combined_score_cuts = combined_cuts,
         initial_decisions = before, combined_decisions = after,
         by_theta = data.frame(pop[c("Point", "Theta")], TrueCategory = truth, finish(by_theta)),
         by_score = by_score, marginal = marginal,
         assumption = assumption, severity_shift = shift)
}

.mfrm_additional_bootstrap <- function(fit, initial, truth, reps, seed) {
    a <- initial$additional
    tab <- data.frame(ErrorReduction = a$marginal$ErrorReduction, Requested = reps,
        Attempted = 0L, Converged = 0L, Ready = 0L, Usable = 0L, BootstrapSE = NA_real_,
        BootstrapStatus = "unavailable",
        Lower95 = NA_real_, Upper95 = NA_real_, FractionWorse = NA_real_)
    output <- function(reason, draws = NULL, by_score = NULL) {
        tab$Reason <- reason
        warning("Calibration bootstrap for additional ratings. ", reason, call. = FALSE)
        list(summary = tab, replicates = draws, by_score = by_score, seed = seed,
             rng_kind = RNGkind(), method = "fixed_decisions_percentile", quantile_type = 6L)
    }
    reason <- .mfrm_record_reason(fit)
    if (nzchar(reason)) return(output(reason))
    if (fit$method != "MML" || !is.null(fit$facets$MLEEstimate) || !initial$source$ready)
        return(output("Requires a ready MML calibration without empirical Bayes adjustment."))
    if (!is.finite(tab$ErrorReduction))
        return(output("The original expected error reduction is unavailable."))

    # Keep the primary scores for the integration check. Both decision rules
    # are frozen, so the refits need neither posterior fit indices nor secondary WLEs.
    refit <- fit
    refit$control$compute_diagnostics <- FALSE
    if (identical(fit$score_method, "EAP") && !isTRUE(fit$control$wle_primary))
        refit$control$compute_wle <- FALSE

    # Keep joint draws so a fixed allocation across initial scores can be evaluated.
    one <- function(scores, i) {
        x <- list2DF(list(Replicate = i, Converged = FALSE, Ready = FALSE,
                          ErrorReduction = NA_real_, Reason = ""))
        x$Conditional <- I(matrix(NA_real_, 1L, nrow(a$by_score)))
        warnings <- character()
        value <- tryCatch(withCallingHandlers({
            f <- .mfrm_refit_scores(refit, scores)
            x$Converged <- isTRUE(f$converged)
            x$Ready <- isTRUE(f$readiness$ready)
            if (x$Ready) {
                z <- .mfrm_additional_ratings(f, initial, a$rating_plan, truth, NULL,
                    if (a$method == "lee_sum") initial$cuts$ScoreCut, a$combined_score_cuts, TRUE,
                    reduction_only = TRUE)
                x$ErrorReduction <- z$marginal$ErrorReduction
                x$Conditional[1L, ] <- z$by_score$ErrorReduction
                if (!is.finite(x$ErrorReduction)) x$Reason <- z$marginal$Status
            } else x$Reason <- paste(f$readiness$reason_codes, collapse = ", ")
            x
        }, warning = function(w) {
            warnings <<- c(warnings, conditionMessage(w))
            invokeRestart("muffleWarning")
        }), error = function(e) {
            x$Reason <- conditionMessage(e)
            x
        })
        value$Warning <- paste(unique(warnings), collapse = " / ")
        value
    }
    draws <- tryCatch(.mfrm_population_draws(fit, reps, seed, one), error = identity)
    if (inherits(draws, "error")) return(output(conditionMessage(draws)))
    by_score <- unclass(draws$Conditional)
    labels <- if (anyNA(a$by_score$RawSum)) paste0("SumScore=", a$by_score$SumScore) else a$by_score$RawSum
    dimnames(by_score) <- list(draws$Replicate, labels)
    draws$Conditional <- NULL
    v <- draws$ErrorReduction[is.finite(draws$ErrorReduction)]
    n <- length(v)
    tab$Attempted <- nrow(draws)
    tab$Converged <- sum(draws$Converged)
    tab$Ready <- sum(draws$Ready)
    tab$Usable <- n
    if (n) tab$FractionWorse <- mean(v < 0)
    limits <- .mfrm_boot_limits(v, reps)
    tab$BootstrapSE <- limits$se
    tab$Lower95 <- limits$lower
    tab$Upper95 <- limits$upper
    tab$BootstrapStatus <- limits$status
    reason <- paste(c(.mfrm_boot_note(limits$status),
        if (any(nzchar(draws$Warning))) "Some refits emitted warnings. See replicates."), collapse = " ")
    output(reason, draws, by_score)
}
