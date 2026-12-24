classification_table <- function(fit, rating_plan = NULL, cut_scores = 0, score_cuts = NULL, theta = seq(-3,
    3, by = 0.5), theta_weights = NULL, operational_cuts = cut_scores, facets = NULL, readiness_policy = c("error",
    "review"), additional_plan = NULL, combined_score_cuts = NULL,
    calibration_reps = 0L, calibration_seed = NULL, shared_fraction = 0,
    severity_shift = 0) {
    .mfrm_validate_fit(fit)
    if (!fit$model %in% c("RSM", "PCM") || !fit$method %in% c("MML", "JML") || identical(fit$control$method_code,
        1L) || (!is.null(fit$interactions) && nrow(fit$interactions) > 0L)) {
        stop("`fit` must be a native ordinary RSM/PCM MML/JML calibration without interactions or random effects.",
            call. = FALSE)
    }
    readiness_policy <- match.arg(readiness_policy)
    nb <- fit$boundary_audit$near_boundary %||% .mfrm_near_boundary_elements(fit)
    if (is.data.frame(nb) && nrow(nb) > 0L) {
        nb_desc <- paste(sprintf("%s:%s (%d/%d %s)", nb$Facet, nb$Level, nb$ExtremeCount, nb$ObsCount, nb$Endpoint),
                         collapse = ", ")
        warning("Near-boundary extreme score concentration detected for ", nb_desc,
            ". Classification pass rates and Fair(M) averages may be severely shifted by the sum-to-zero origin; run sensitivity checks.",
            call. = FALSE)
    }
    cut_scores <- mfrm_validate_cut_scores(cut_scores)
    if (is.null(cut_scores))
        stop("Supply at least one true ability cut.", call. = FALSE)
    operational_cuts <- mfrm_validate_cut_scores(operational_cuts)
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
    enc <- fit$encoding
    base_f <- enc$base_facets
    if (is.null(facets)) {
        mapping <- stats::setNames(base_f, base_f)
    }
    else {
        if (anyNA(facets) || anyNA(names(facets)))
            stop("`facets` must not contain missing names.", call. = FALSE)
        if (is.null(names(facets))) {
            if (length(facets) != length(base_f))
                stop("Unnamed `facets` must match model facets length.", call. = FALSE)
            mapping <- stats::setNames(as.character(facets), base_f)
        }
        else {
            if (!setequal(names(facets), base_f))
                stop("Named `facets` must match model facets: ", paste(base_f, collapse = ", "), ".", call. = FALSE)
            mapping <- as.character(facets[base_f])
            names(mapping) <- base_f
        }
    }
    default_plan <- is.null(rating_plan)
    if (default_plan) {
        rating_plan <- unique(enc$retained_data[, base_f, drop = FALSE])
        rownames(rating_plan) <- NULL
        names(rating_plan) <- unname(mapping)
    }
    plan <- .mfrm_classification_plan(rating_plan, mapping, enc)
    if (!is.null(combined_score_cuts) && is.null(additional_plan))
        stop("Supply `additional_plan` with `combined_score_cuts`.", call. = FALSE)
    calibration_reps <- .mfrm_validate_count(calibration_reps, "calibration_reps", lower = 0L)
    if (!is.null(calibration_seed))
        calibration_seed <- .mfrm_validate_count(calibration_seed, "calibration_seed", lower = 0L)
    if (calibration_reps && (is.null(additional_plan) || is.null(theta_weights)))
        stop("Supply both `additional_plan` and `theta_weights` for calibration resampling.", call. = FALSE)
    default_sum <- is.null(score_cuts)
    if (!is.null(additional_plan)) {
        additional_plan <- .mfrm_classification_plan(additional_plan, mapping, enc)
        if (anyDuplicated(rbind(plan, additional_plan)))
            stop("The additional plan must not repeat any initial rating cells.", call. = FALSE)
        if (default_sum != is.null(combined_score_cuts))
            stop("Supply both `score_cuts` and `combined_score_cuts`, or omit both for WLE.", call. = FALSE)
    }
    sg_idx <- if (!is.null(enc$step_design)) {
        .mfrm_observed_step_group(enc, plan)
    } else if (identical(enc$model_code, 1L)) {
        m_sg <- match(plan[[enc$step_facet]], enc$step_owners)
        if (anyNA(m_sg))
            stop("Unknown step_facet level in `rating_plan`.", call. = FALSE)
        m_sg
    }
    else {
        rep(1L, nrow(plan))
    }
    sg0 <- as.integer(sg_idx - 1L)
    min_sum <- sum(enc$step_cat_min[sg_idx])
    att_max_sum <- sum(enc$step_cat_max[sg_idx])
    max_sum <- nrow(plan) * (enc$n_cat - 1L)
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
    source <- .mfrm_readiness(fit)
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
    offsets <- numeric(nrow(plan))
    for (fi in seq_along(base_f)) {
        fnm <- base_f[fi]
        f_sub <- fit$facets[fit$facets$Facet == fnm, ]
        b_vec <- f_sub$Estimate[match(plan[[fnm]], f_sub$Level)]
        offsets <- offsets + enc$facet_signs[fi] * b_vec
    }
    cumulative <- fit$step_cumulative[sg_idx, , drop = FALSE]
    step_cum_all <- fit$step_cumulative
    step_min_vec <- enc$step_cat_min
    step_max_vec <- enc$step_cat_max
    score_map <- data.frame(ObservedScore = enc$rating_min:enc$rating_max, InternalScore = enc$rating_min:enc$rating_max,
        CategoryScore = seq.int(0L, enc$n_cat - 1L))
    cfg_model <- fit$model
    cfg_method <- fit$method
    n <- length(theta)
    categories <- seq_len(length(cut_scores) + 1L)
    true <- findInterval(theta, cut_scores) + 1L
    methods <- c("lee_sum", "rudner_normal")
    tables <- probabilities <- scores <- vector("list", n)
    for (i in seq_len(n)) {
        point <- mfrm_classification_point(theta[i], offsets, step_cum_all, score_cuts, operational_cuts,
            step_group0 = sg0, step_cat_min = step_min_vec, step_cat_max = step_max_vec, rating_min = 0)
        p <- rbind(point$lee, point$rudner)
        status <- c("available", if (all(is.finite(point$rudner))) "available" else "zero_information")
        tables[[i]] <- data.frame(Point = i, Theta = theta[i], TrueCategory = true[i], Method = methods, Accuracy = p[,
            true[i]], Consistency = rowSums(p^2), Overclassification = rowSums(p[, categories > true[i], drop = FALSE]),
            Underclassification = rowSums(p[, categories < true[i], drop = FALSE]), ExpectedSum = point$expected,
            Information = point$information, SEM = point$sem, Status = status, row.names = NULL)
        tables[[i]][status != "available", c("Accuracy", "Consistency", "Overclassification", "Underclassification")] <- NA_real_
        probabilities[[i]] <- data.frame(Point = i, Theta = theta[i], Method = rep(methods, each = length(categories)),
            Category = rep(categories, 2), Probability = as.vector(t(p)), Status = rep(status, each = length(categories)))
        scores[[i]] <- data.frame(Point = i, Theta = theta[i], SumScore = seq_along(point$pmf) - 1L, Probability = point$pmf)
    }
    table <- do.call(rbind, tables)
    probabilities <- do.call(rbind, probabilities)
    cut_moments <- function(x) t(vapply(x, function(t) {
        z <- mfrm_classification_response(t, offsets, step_cum_all, step_group0 = sg0, step_cat_min = step_min_vec,
            step_cat_max = step_max_vec, rating_min = 0)
        c(z$expected, z$information, z$sem)
    }, numeric(3)))
    at_true <- cut_moments(cut_scores)
    at_operational <- cut_moments(operational_cuts)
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
    scores <- do.call(rbind, scores)
    scores$SourceStatus <- rep(source$status, nrow(scores))
    cuts$SourceStatus <- rep(source$status, nrow(cuts))
    marginal$SourceStatus <- rep(source$status, nrow(marginal))
    joint$SourceStatus <- rep(source$status, nrow(joint))
    out <- list(table = table, probabilities = probabilities, scores = scores, cuts = cuts, marginal = marginal,
        classification_matrix = joint, population = population, rating_plan = plan, calibration = list(model = cfg_model,
            method = cfg_method, offsets = offsets, cumulative_steps = cumulative, score_map = score_map),
        source = source, settings = list(facets = mapping, readiness_policy = readiness_policy, category_rule = "lower_inclusive_upper_exclusive",
            calibration = "fixed_point_estimates", repetition = "conditionally_independent_identical_plan",
            maximum_sum = max_sum,
            plan_source = if (default_plan) "unique_observed_cells" else "supplied",
            ratings_per_person = nrow(plan),
            observed_rating_range = range(tabulate(enc$person0 + 1L, nbins = enc$n_person)),
            score_cut_source = if (default_sum) "equal_spacing" else "supplied",
            rating_min = enc$rating_min), notes = c(
            "Lee uses the sum after subtracting the rating minimum from each score. Rudner uses operational ability cuts in logits.",
            if (default_sum) "The number of cuts determines their spacing on the sum scale. Changing the logit values alone leaves these sum cuts unchanged.",
            "SEM is inverse-information precision on the ability scale, conditional on fixed calibration and local independence.",
            "Source review status applies to all rows; numerical availability does not establish source or approximation adequacy.",
            "The classification matrix contains joint population probabilities; its true-category row sums are the population proportions, not necessarily one.",
            "Marginal overclassification and underclassification average over the full supplied population. For two categories, divide each joint error probability by its true-category population proportion for a conditional false-pass or false-fail rate; a zero denominator is undefined.",
            "Conditioning on an observed decision instead uses that observed category's column sum in the joint matrix and answers a different question.",
            "Population indices require supplied true-ability weights; calibration, cut and population estimation uncertainty is excluded."))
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
            any(combined_score_cuts < 0 | combined_score_cuts > max_sum + nrow(additional_plan) * (enc$n_cat - 1L) + 1)))
            stop("Supply one valid nondecreasing integer `combined_score_cuts` value per cut.", call. = FALSE)
        out$additional <- .mfrm_additional_ratings(fit, out, additional_plan, true, operational_cuts,
            if (!default_sum) score_cuts, combined_score_cuts, !is.null(theta_weights))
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
    out
}

# Integrate the MML population over cells. Keep true category cuts on cell
# boundaries so that their population shares do not depend on grid spacing.
.mfrm_fitted_population_grid <- function(fit, cuts, theta) {
    if (fit$method != "MML")
        stop("Fitted population weights require an MML calibration.", call. = FALSE)
    pop <- .mfrm_population_person_means(fit, fit$encoding$person_levels)
    if (!length(pop$mu) || any(!is.finite(pop$mu)) || pop$sigma <= 0)
        stop("Fitted population weights require finite means and a positive SD.", call. = FALSE)
    means <- unique(pop$mu)
    shares <- tabulate(match(pop$mu, means), nbins = length(means)) / length(pop$mu)
    if (is.null(theta)) {
        span <- range(means) + c(-7, 7) * pop$sigma
        if (any(!is.finite(span)) || !is.finite(diff(span)) || diff(span) <= 0)
            stop("The fitted population range is numerically unresolved.", call. = FALSE)
        ends <- c(span[1], cuts[cuts > span[1] & cuts < span[2]], span[2])
        n <- pmax(1, ceiling(280 * (diff(ends) / diff(span))))
        breaks <- c(span[1], unlist(lapply(seq_along(n), function(i)
            seq(ends[i], ends[i + 1L], length.out = n[i] + 1L)[-1L])))
        # Even a cut outside the central grid needs mass on both sides.
        if (min(cuts) <= span[1])
            breaks <- c(min(cuts) - .05 * pop$sigma, cuts[cuts < span[1]], breaks)
        if (max(cuts) >= span[2])
            breaks <- c(breaks, cuts[cuts > span[2]], max(cuts) + .05 * pop$sigma)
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
        z <- (t - means) / pop$sigma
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

.mfrm_classification_pmf <- function(probs) {
    pmf <- 1
    for (j in seq_len(nrow(probs))) {
        next_mass <- numeric(length(pmf) + ncol(probs) - 1L)
        for (k in seq_len(ncol(probs))) {
            cells <- seq_along(pmf) + k - 1L
            next_mass[cells] <- next_mass[cells] + pmf * probs[j, k]
        }
        pmf <- next_mass
    }
    if (any(!is.finite(pmf)) || any(pmf < 0) || abs(sum(pmf) - 1) > 1e-10)
        stop("Classification summed-score probability mass is numerically unresolved.", call. = FALSE)
    pmf/sum(pmf)
}

mfrm_classification_response <- function(theta, offsets, cumulative, step_group0 = NULL, step_cat_min = NULL,
    step_cat_max = NULL, rating_min = 0) {
    eta_vec <- theta + offsets
    if (any(!is.finite(theta)) || any(!is.finite(offsets)) || any(!is.finite(eta_vec)))
        stop("Classification response probabilities are numerically unresolved.", call. = FALSE)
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
        rating_min = 0
    )
    p <- pred$probs
    if (any(!is.finite(p)) || any(p < 0) || any(abs(rowSums(p) - 1) > 1e-10) ||
        any(!is.finite(pred$expected)) || any(!is.finite(pred$variance)))
        stop("Classification response probabilities are numerically unresolved.", call. = FALSE)
    information <- sum(pred$variance)
    list(probs = p, expected = sum(pred$expected), information = information, sem = 1/sqrt(information))
}

mfrm_classification_point <- function(theta, offsets, cumulative, score_cuts, operational_cuts, step_group0 = NULL,
    step_cat_min = NULL, step_cat_max = NULL, rating_min = 0) {
    x <- mfrm_classification_response(theta, offsets, cumulative, step_group0 = step_group0, step_cat_min = step_cat_min,
        step_cat_max = step_cat_max, rating_min = rating_min)
    pmf <- .mfrm_classification_pmf(x$probs)
    bands <- findInterval(seq_along(pmf) - 1L, score_cuts) + 1L
    lee <- vapply(seq_len(length(score_cuts) + 1L), function(h) sum(pmf[bands == h]), 0)
    rudner <- rep(NA_real_, length(lee))
    if (is.finite(x$sem)) {
        cuts <- c(-Inf, operational_cuts, Inf)
        edges <- (cuts - theta)/x$sem
        rudner <- vapply(seq_along(lee), function(h) {
            lo <- edges[h]
            hi <- edges[h + 1L]
            tails <- if (lo >= 0)
                stats::pnorm(c(lo, hi), lower.tail = FALSE)
            else stats::pnorm(c(hi, lo))
            value <- tails[1L] - tails[2L]
            width <- (cuts[h + 1L] - cuts[h])/x$sem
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
    c(x[c("expected", "information", "sem")], list(pmf = pmf, lee = lee, rudner = rudner))
}

# With unit weights and Rasch slopes, a plan's WLE depends on the total.
# Use one admissible pattern per attainable total and the same scorer as predict().
.mfrm_plan_decisions <- function(fit, plan, cuts, sum_cuts) {
    enc <- fit$encoding
    group <- .mfrm_newdata_parameters(fit, plan)$group + 1L
    low <- enc$step_cat_min[group]
    span <- enc$step_cat_max[group] - low
    totals <- sum(low) + seq.int(0L, sum(span))
    map <- data.frame(SumScore = totals, RawSum = totals + nrow(plan) * as.double(enc$rating_min))
    if (!is.null(sum_cuts)) {
        map$Category <- findInterval(totals, sum_cuts) + 1L
        return(map)
    }
    index <- rep(seq_along(totals), each = nrow(plan))
    d <- plan[rep(seq_len(nrow(plan)), times = length(totals)), , drop = FALSE]
    d[[enc$person_col]] <- index
    d[[enc$score_col]] <- as.double(enc$rating_min) + low +
        pmin(span, pmax(0, index - 1L - (cumsum(span) - span)))
    scores <- stats::predict(fit, newdata = d, type = "wle")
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

.mfrm_additional_ratings <- function(fit, initial, extra, truth, cuts, sum_cuts, combined_cuts, weighted) {
    enc <- fit$encoding
    plan <- initial$rating_plan
    # A bootstrap refit changes response probabilities but not the scoring rules in use.
    before <- initial$additional$initial_decisions %||% .mfrm_plan_decisions(fit, plan, cuts, sum_cuts)
    after <- initial$additional$combined_decisions %||% .mfrm_plan_decisions(fit, rbind(plan, extra), cuts, combined_cuts)
    pars <- .mfrm_newdata_parameters(fit, extra)
    group <- pars$group + 1L
    sums <- seq.int(sum(enc$step_cat_min[group]), sum(enc$step_cat_max[group]))
    shared <- initial$settings$shared_fraction %||% 0
    shift <- initial$settings$severity_shift %||% c(initial = 0, additional = 0)
    # Each row retains the original score. Only the additional ratings are drawn.
    next_cat <- matrix(after$Category[outer(before$SumScore, sums, "+") - min(after$SumScore) + 1L],
                       nrow = nrow(before))
    old_cat <- before$Category
    up <- next_cat > old_cat
    down <- next_cat < old_cat
    pop <- initial$population
    # The pilot rule stays fixed. A severity increase lowers the response logit.
    redraw_initial <- !is.null(initial$additional) || shift[["initial"]] != 0
    if (!redraw_initial) {
        p0 <- matrix(initial$scores$Probability, ncol = nrow(pop))[before$SumScore + 1L, , drop = FALSE]
    } else {
        old <- .mfrm_newdata_parameters(fit, plan)
        p0 <- matrix(0, nrow(before), nrow(pop))
    }
    available <- !is.na(old_cat) & rowSums(is.na(next_cat)) == 0
    if (!all(available))
        warning("Some WLE decisions are unavailable. Affected probabilities are missing.", call. = FALSE)

    metrics <- c("ErrorBefore", "ErrorAfter", "Corrected", "Worsened", "Up", "Down",
                 "OverBefore", "UnderBefore", "OverAfter", "UnderAfter")
    by_theta <- matrix(0, nrow(pop), length(metrics), dimnames = list(NULL, metrics))
    joint <- matrix(0, nrow(before), length(metrics), dimnames = list(NULL, metrics))
    pmf <- function(theta, x, totals) {
        r <- mfrm_classification_response(theta, x$offset, fit$step_cumulative,
            x$group, enc$step_cat_min, enc$step_cat_max)
        .mfrm_classification_pmf(r$probs)[totals + 1L]
    }
    for (i in seq_len(nrow(pop))) {
        if (redraw_initial)
            p0[, i] <- pmf(pop$Theta[i] - shift[["initial"]], old, before$SumScore)
        p <- pmf(pop$Theta[i] - shift[["additional"]], pars, sums)
        wrong <- old_cat != truth[i]
        wrong_after <- next_cat != truth[i]
        conditional <- cbind(wrong, wrong_after %*% p, (wrong & !wrong_after) %*% p,
                             (!wrong & wrong_after) %*% p, up %*% p, down %*% p,
                             old_cat > truth[i], old_cat < truth[i],
                             (next_cat > truth[i]) %*% p, (next_cat < truth[i]) %*% p)
        conditional[!available, ] <- NA_real_
        mass <- conditional * p0[, i]
        if (shared > 0) {
            paired <- .mfrm_shared_totals(p0[, i], p)
            coupled <- cbind(wrong * p0[, i], rowSums(paired * wrong_after),
                rowSums(paired * (wrong & !wrong_after)), rowSums(paired * (!wrong & wrong_after)),
                rowSums(paired * up), rowSums(paired * down),
                (old_cat > truth[i]) * p0[, i], (old_cat < truth[i]) * p0[, i],
                rowSums(paired * (next_cat > truth[i])), rowSums(paired * (next_cat < truth[i])))
            mass <- (1 - shared) * mass + shared * coupled
        }
        mass[p0[, i] == 0, ] <- 0
        by_theta[i, ] <- colSums(mass)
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
        by_score <- data.frame(before[intersect(c("SumScore", "RawSum", "WLE", "Category"), names(before))],
                               Probability = pr, finish(conditional))
        by_score$Status[pr == 0] <- "zero_probability"
        marginal <- finish(t(colSums(joint)))
    }
    assumption <- if (shared > 0)
        paste0("Original ratings retained. Assumed shared quantile fraction for conditional totals = ", shared, ".")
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
        Lower95 = NA_real_, Upper95 = NA_real_, FractionWorse = NA_real_)
    output <- function(reason, draws = NULL, by_score = NULL) {
        tab$Reason <- reason
        warning("Calibration bootstrap for additional ratings. ", reason, call. = FALSE)
        list(summary = tab, replicates = draws, by_score = by_score, seed = seed,
             rng_kind = RNGkind(), method = "fixed_decisions_percentile", quantile_type = 6L)
    }
    if (fit$method != "MML" || !is.null(fit$facets$MLEEstimate) || !initial$source$ready)
        return(output("Requires a ready MML calibration without empirical Bayes adjustment."))
    if (!is.finite(tab$ErrorReduction))
        return(output("The original expected error reduction is unavailable."))

    # Keep joint draws so a fixed allocation across initial scores can be evaluated.
    one <- function(scores, i) {
        x <- data.frame(Replicate = i, Converged = FALSE, Ready = FALSE,
                        ErrorReduction = NA_real_, Reason = "")
        x$Conditional <- I(matrix(NA_real_, 1L, nrow(a$by_score)))
        warnings <- character()
        value <- tryCatch(withCallingHandlers({
            f <- .mfrm_refit_scores(fit, scores)
            x$Converged <- isTRUE(f$converged)
            x$Ready <- isTRUE(f$readiness$ready)
            if (x$Ready) {
                z <- .mfrm_additional_ratings(f, initial, a$rating_plan, truth, NULL,
                    if (a$method == "lee_sum") initial$cuts$ScoreCut, a$combined_score_cuts, TRUE)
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
    dimnames(by_score) <- list(draws$Replicate, a$by_score$RawSum)
    draws$Conditional <- NULL
    v <- draws$ErrorReduction[is.finite(draws$ErrorReduction)]
    n <- length(v)
    tab$Attempted <- nrow(draws)
    tab$Converged <- sum(draws$Converged)
    tab$Ready <- sum(draws$Ready)
    tab$Usable <- n
    if (n) tab$FractionWorse <- mean(v < 0)
    if (n > 1L) tab$BootstrapSE <- stats::sd(v)
    if (n >= 39L) {
        ends <- stats::quantile(v, c(.025, .975), names = FALSE, type = 6L)
        tab$Lower95 <- ends[1L]
        tab$Upper95 <- ends[2L]
    }
    reason <- paste(c("Exploratory percentile limits may have less than 95% coverage.",
        if (n < reps) "Some refits were unavailable. See replicates.",
        if (any(nzchar(draws$Warning))) "Some refits emitted warnings. See replicates.",
        if (n < 39L) "Limits require 39 usable refits." else if (n < 199L)
            "Few refits give coarse tail estimates."), collapse = " ")
    output(reason, draws, by_score)
}
