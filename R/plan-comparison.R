.mfrm_normalize_plan_table <- function(plan, facets, facet_levels, label) {
  if (any(c("Count", "ObservedContext") %in% facets)) {
    stop("Facet names cannot collide with reserved planning columns 'Count' or 'ObservedContext'.", call. = FALSE)
  }
  if (!is.data.frame(plan) || !nrow(plan) || anyDuplicated(names(plan))) {
    stop("Plan '", label, "' must be a nonempty data.frame with unique column names.", call. = FALSE)
  }
  has_count <- "Count" %in% names(plan)
  expected_cols <- if (has_count) c(facets, "Count") else facets
  if (!setequal(names(plan), expected_cols)) {
    stop("Plan '", label, "' must contain every non-Person facet (", paste(facets, collapse = ", "),
         ") and optional 'Count'.", call. = FALSE)
  }
  contexts <- .mfrm_normalize_ids(as.data.frame(plan)[facets], facets, warn = TRUE)$data
  for (f in facets) {
    values <- contexts[[f]]
    levels <- facet_levels[[match(f, facets)]]
    if (!is.atomic(values) || !is.null(dim(values)) || anyNA(values) ||
        !all(as.character(values) %in% levels)) {
      stop("Unknown or missing rating-plan level in facet ", f, " (plan '", label, "').", call. = FALSE)
    }
    contexts[[f]] <- as.character(values)
  }
  if (anyDuplicated(contexts)) {
    stop("Combine repeated rating-plan contexts in Count (plan '", label, "').", call. = FALSE)
  }
  counts <- if (has_count) plan$Count else rep(1L, nrow(contexts))
  if (!is.numeric(counts) || !is.null(dim(counts)) ||
      any(!is.finite(counts) | counts < 1 | counts != floor(counts)) || !is.finite(sum(counts))) {
    stop("Rating-plan Count in '", label, "' must be positive finite integers.", call. = FALSE)
  }
  contexts$Count <- if (all(counts <= .Machine$integer.max)) as.integer(counts) else as.double(counts)
  rownames(contexts) <- NULL
  contexts
}

.mfrm_plan_dstudy_counts <- function(plan_df, facets, nesting = NULL, person = NULL) {
  if (any(plan_df$Count != 1L)) {
    return(list(counts = NULL, status = "repeated_cell_counts"))
  }
  n_vec <- stats::setNames(integer(length(facets)), facets)
  if (is.null(nesting) || !length(nesting)) {
    for (f in facets) n_vec[[f]] <- length(unique(plan_df[[f]]))
    if (prod(as.double(n_vec)) != nrow(plan_df)) {
      return(list(counts = NULL, status = "incomplete_plan_allocation"))
    }
    return(list(counts = n_vec, status = "matched"))
  }
  child_names <- names(nesting)
  all_factors <- c(person, facets)
  if (!is.character(nesting) || is.null(child_names) || anyNA(child_names) || anyNA(nesting) ||
      anyDuplicated(child_names) || any(!child_names %in% facets) || any(!nesting %in% all_factors)) {
    return(list(counts = NULL, status = "invalid_nesting"))
  }
  ancestors_of <- function(f) {
    anc <- character(0)
    cur <- f
    while (cur %in% child_names) {
      par <- nesting[[cur]]
      if (par == f || par %in% anc) return(NULL)
      anc <- c(anc, par)
      cur <- par
    }
    anc
  }
  for (f in facets) {
    if (f %in% child_names) {
      anc <- ancestors_of(f)
      if (is.null(anc)) return(list(counts = NULL, status = "invalid_nesting"))
      anc_facets <- setdiff(anc, person)
      if (!length(anc_facets)) {
        n_vec[[f]] <- length(unique(plan_df[[f]]))
      } else {
        parent_key <- do.call(paste, c(lapply(plan_df[anc_facets], function(x) match(x, unique(x))), sep = ":"))
        by_parent <- split(plan_df[[f]], parent_key)
        per_parent <- unique(vapply(by_parent, function(v) length(unique(v)), integer(1)))
        if (length(per_parent) != 1L) {
          return(list(counts = NULL, status = "unbalanced_nested_plan"))
        }
        n_vec[[f]] <- per_parent
      }
    } else {
      n_vec[[f]] <- length(unique(plan_df[[f]]))
    }
  }
  if (prod(as.double(n_vec)) != nrow(plan_df)) {
    return(list(counts = NULL, status = "incomplete_plan_allocation"))
  }
  list(counts = n_vec, status = "matched")
}

#' Compare named rating panels at an ability cutoff
#'
#' Which panel measures most precisely near a pass mark? Supply a fitted
#' model, a table of ratings per person for each panel and a cutoff in
#' logits. In `comparison`, compare `LatentSE` at the same cut. Check
#' `DStudyStatus` before reading `G` and `Phi` for new samples of raters
#' and tasks of the same sizes.
#'
#' @param fit A fitted calibration from [fit_mfrm()]. Must pass readiness checks.
#' @param plans Optional single rating-plan `data.frame` or a uniquely named
#'   list of rating-plan `data.frame`s. Each plan names calibrated levels for
#'   every non-Person facet and an optional positive integer `Count` column
#'   (defaulting to `1L` per unique row). When `NULL`, uses each observed
#'   calibration context once (`"observed_unique"`). Leading and trailing
#'   whitespace is removed from IDs with a warning before matching calibrated
#'   levels. Read long numeric IDs as character strings to preserve precision.
#' @param cut Use `list(logit = 0)` to specify the unit explicitly. Finite numeric vector of latent ability cutoffs in logits
#'   (default `0`).
#' @param theta_range Numeric vector of length 2 giving the lower and upper
#'   logit bounds for plan information curves (default `c(-6, 6)`).
#' @param theta_points Integer number of grid points along `theta_range`
#'   (default `201L`).
#' @param g_data Optional long-format ratings `data.frame` used to estimate
#'   observed-score variance components via [mfrm_g_study()]. Defaults to the
#'   retained calibration ratings in `fit`. Use distinct person IDs for
#'   an independent pilot. A separate table cannot clear a calibration hold.
#' @param nesting Optional named character vector declaring nested facets for
#'   the observed-score G/D-Study (e.g., `c(Rater = "Task")`), forwarded to
#'   [mfrm_g_study()].
#' @details
#' With `rating_levels`, expected scores and their standard errors use
#' original grade units. The derivative of the expected grade with respect
#' to ability equals discrimination times the covariance of grade and
#' category index. Information uses the category index variance.
#'
#' Latent-scale quantities (`Information`, `LatentSE`, `ExpectedSum`,
#' `ExpectedSumSE`, `ExpectedAverage`, `ExpectedAverageSE`) condition on the
#' fixed calibrated locations, steps, interactions, and any slopes of the
#' specific facet levels named in each plan. `ExpectedSumSE` and
#' `ExpectedAverageSE` propagate `LatentSE = 1 / sqrt(Information)` through the
#' local derivative of the expected-score curve via the delta method. These SEs approximate
#' uncertainty in the expected score due to ability estimation and exclude
#' calibration uncertainty and the additional dispersion of future ratings.
#'
#' Check `TotalRatingsPerPerson` against the budget before choosing a panel.
#' `NamedLevels` counts distinct labels in the panel. For nested facets the
#' same label may occur in different groups. Check `exposures` for actual
#' combinations, missing pairs and repeated ratings. `DStudySampling` lists
#' the random facets used for G and Phi. A score requiring the same named
#' criteria needs a separate G-study with those criteria fixed.
#' `ProjectionBasis` describes latent precision only. `SourceRecordStatus`
#' and `SourceRecordHold` concern the original observations. They do not
#' certify a new panel or override the separate `DStudyStatus`.
#' A hypothetical independent plan can retain conditional latent precision
#' when the observed ratings cannot support a G or D projection. Check
#' DStudyStatus for the reason. A retained value does not validate the
#' independence assumption for those observations.
#' Observed-score D-Study columns (`UniverseVar`, `RelErrorVar`, `AbsErrorVar`,
#' `RelSEM`, `AbsSEM`, `G`, `Phi`) describe person mean observed scores on the
#' original rubric scale when non-person facets are treated as random draws of
#' the stated facet counts. They are populated only when a plan allocates a
#' balanced crossed (or balanced nested) product of unit-count facet cells so
#' that the D-Study sample sizes correspond to the exact rating count of the
#' plan; incomplete or repeated-cell plans retain latent-scale precision and
#' record why the D-Study projection is omitted in `DStudyStatus`. For an
#' incomplete allocation across people, give a G-study and a person-by-facet
#' assignment to [mfrm_d_study()] via `plan`.
#'
#' @return An S3 object of class `"mfrm_plan_comparison"` containing:
#' \itemize{
#'   \item `comparison`: `data.frame` with one row per plan and `cut` combining
#'     latent-scale precision, expected scores, and observed-score D-Study
#'     projections.
#'   \item `curves`: `data.frame` of `Plan`, `Theta`, `Information`, `SE`, and
#'     `ExpectedScore` across `theta_range`.
#'   \item `exposures`: `data.frame` of planned contexts, `Count`, and
#'     `ObservedContext`.
#'   \item `g_study`: fitted `"mfrm_gtheory"` object when evaluable, or `NULL`.
#'   \item `metadata`: list of scale units, row sources, and modeling assumptions.
#'   \item `notes`: character vector summarizing assumptions and warnings.
#' }
#' @seealso [compute_information()], [mfrm_g_study()], [mfrm_d_study()],
#'   [classification_table()]
#' @examples
#' ratings <- load_mfrmr_data("example_core")
#' fit <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score")
#' raters <- sort(unique(as.character(ratings$Rater)))
#' criteria <- sort(unique(as.character(ratings$Criterion)))
#' plans <- list(
#'   two_raters = expand.grid(Rater = raters[1:2], Criterion = criteria,
#'                            stringsAsFactors = FALSE),
#'   four_raters = expand.grid(Rater = raters, Criterion = criteria,
#'                             stringsAsFactors = FALSE)
#' )
#' # With equal counts, changing both raters can change LatentSE but
#' # leaves the projection for newly sampled raters (G and Phi) unchanged.
#' plans$other_pair <- expand.grid(Rater = raters[3:4], Criterion = criteria,
#'                                 stringsAsFactors = FALSE)
#' # Removing one context leaves seven ratings with unequal coverage.
#' plans$partial <- plans$two_raters[-1, ]
#' cmp <- mfrm_plan_comparison(fit, plans = plans, cut = list(logit = c(0, 1)))
#' # Check which pilot supplied the variance estimates and how many rows it used.
#' summary(cmp)$metadata[c("g_study_source", "g_study_used_rows")]
#' tab <- cmp$comparison
#' tab$WithinEightRows <- tab$TotalRatingsPerPerson <= 8
#' tab[tab$CutLogit == 0, c("Plan", "NamedLevels", "TotalRatingsPerPerson",
#'                          "WithinEightRows", "DStudyStatus")]
#' # Four raters need sixteen rows. Only the two complete pairs fit
#' # an eight-row budget with every rater scoring all four criteria.
#' tab[c("Plan", "CutLogit", "LatentSE", "ExpectedAverage", "ProjectionBasis",
#'       "SourceRecordStatus", "SourceRecordHold")]
#' # G and Phi refer to sampled criteria. For the same mandatory criteria
#' # on every assessment, see the fixed rubric in mfrm_g_study().
#' tab[tab$CutLogit == 0, c("Plan", "DStudySampling", "G", "Phi", "DStudyStatus")]
#' # At the same cut, compare the SE cost of losing a rating. For the
#' # partial plan, missing coefficients signal an unsupported allocation.
#' cmp$exposures[cmp$exposures$Plan == "partial", ]
#' @export
mfrm_plan_comparison <- function(fit,
                                 plans = NULL,
                                 cut = 0,
                                 theta_range = c(-6, 6),
                                 theta_points = 201L,
                                 g_data = NULL,
                                 nesting = NULL) {
  .mfrm_validate_fit(fit)
  readiness <- summary(fit)$readiness
  if (!isTRUE(readiness$ready)) {
    stop("Calibration is not ready for planning: ",
         paste(readiness$reason_codes, collapse = ", "), ".", call. = FALSE)
  }
  cut <- .mfrm_cut_input(cut, "logit", "cut")
  if (!is.numeric(cut) || is.complex(cut) || is.object(cut) || !is.null(dim(cut)) ||
      !length(cut) || any(!is.finite(cut)) || anyDuplicated(cut)) {
    stop("`cut` must be a nonempty vector of distinct finite numeric ability values in logits.", call. = FALSE)
  }
  cut <- as.double(cut)
  theta_points <- .mfrm_validate_count(theta_points, "theta_points", lower = 2L)

  enc <- fit$encoding
  facets <- enc$base_facets
  used <- enc$weight > 0
  if (is.null(plans)) {
    obs_unique <- unique(enc$retained_data[used, facets, drop = FALSE])
    obs_unique$Count <- 1L
    plans <- list(observed_unique = obs_unique)
  } else if (is.data.frame(plans)) {
    plans <- list(plan = plans)
  } else if (!is.list(plans) || !length(plans)) {
    stop("`plans` must be a rating-plan data.frame or a uniquely named list of data.frames.", call. = FALSE)
  }
  plan_names <- names(plans)
  if (is.null(plan_names) || anyNA(plan_names) || any(!nzchar(trimws(plan_names))) || anyDuplicated(plan_names)) {
    stop("Supply unique non-empty names when `plans` is a list.", call. = FALSE)
  }

  norm_plans <- stats::setNames(lapply(seq_along(plans), function(i) {
    .mfrm_normalize_plan_table(plans[[i]], facets, enc$facet_levels, plan_names[i])
  }), plan_names)

  g_source <- if (is.null(g_data)) "retained calibration ratings" else "supplied G-Study data"
  if (!is.null(g_data)) {
    req_g <- c(enc$person_col, facets, enc$score_col)
    if (!is.data.frame(g_data) || !nrow(g_data) || !all(req_g %in% names(g_data))) {
      stop("`g_data` must be a nonempty data.frame containing columns: ",
           paste(req_g, collapse = ", "), ".", call. = FALSE)
    }
    g_data <- .mfrm_normalize_ids(as.data.frame(g_data), c(enc$person_col, facets), warn = TRUE)$data
  }
  d_in <- g_data %||% .mfrm_original_ratings(enc)
  g_input_rows <- nrow(d_in)
  gt <- NULL
  g_status <- "available"
  reason <- .mfrm_planning_hold(fit, g_data, enc$score_col)
  if (!is.null(reason)) {
    g_status <- reason
  } else if (length(facets) > 4L) {
    g_status <- "too_many_facets_for_g_study"
  } else {
    gt_try <- tryCatch(
      mfrm_g_study(
        data = d_in,
        scores = enc$score_col,
        person = enc$person_col,
        facets = facets,
        nesting = nesting,
        method = "urgenova",
        missing = "omit"
      ),
      error = identity
    )
    if (inherits(gt_try, "error")) {
      g_status <- paste0("g_study_unavailable: ", conditionMessage(gt_try))
    } else {
      gt <- gt_try
    }
  }

  sform <- enc$slope_formula %||% 0L
  rows_out <- vector("list", length(norm_plans))
  curves_out <- vector("list", length(norm_plans))
  exposures_out <- vector("list", length(norm_plans))
  any_unobserved <- FALSE

  for (i in seq_along(norm_plans)) {
    p_nm <- plan_names[i]
    p_df <- norm_plans[[i]]
    info_obj <- compute_information(fit, theta_range = theta_range, theta_points = theta_points, rating_plan = p_df)
    curves_out[[i]] <- cbind(data.frame(Plan = p_nm, stringsAsFactors = FALSE), info_obj$test_information)
    exposures_out[[i]] <- cbind(data.frame(Plan = p_nm, stringsAsFactors = FALSE), info_obj$exposures)

    n_obs_ctx <- sum(info_obj$exposures$ObservedContext)
    n_unobs_ctx <- sum(!info_obj$exposures$ObservedContext)
    if (n_unobs_ctx > 0L) any_unobserved <- TRUE

    pars <- .mfrm_newdata_parameters(fit, p_df[facets])
    counts <- as.double(p_df$Count)
    total_ratings <- sum(counts)
    total_ratings_col <- if (total_ratings <= .Machine$integer.max) as.integer(total_ratings) else total_ratings
    comb_alpha <- pars$alpha %||% rep(1.0, nrow(p_df))

    info_cut <- numeric(length(cut))
    exp_sum <- numeric(length(cut))
    slope_sum <- numeric(length(cut))
    for (k in seq_along(cut)) {
      th <- cut[k]
      ev <- .mfrm_eval_row_predictions(
        eta_vec = th + pars$offset,
        step_cum = fit$step_cumulative,
        step_group0 = pars$group,
        step_cat_min = enc$step_cat_min,
        step_cat_max = enc$step_cat_max,
        rating_min = enc$rating_min,
        alpha_vec = pars$alpha,
        theta_vec = rep(th, nrow(p_df)),
        base_eta_vec = pars$offset,
        slope_formula = sform
      )
      info_cut[k] <- sum(counts * comb_alpha^2 * ev$variance)
      derivative <- ev$variance
      if (!is.null(enc$rating_levels)) {
        # d E[grade] / d eta = Cov(grade, category index).
        grades <- enc$rating_levels - enc$rating_levels[1L]
        mu <- drop(ev$probs %*% grades)
        cross <- drop(ev$probs %*% (grades * (seq_len(enc$n_cat) - 1L)))
        derivative <- cross - mu * ev$expected
        ev$expected <- mu + enc$rating_levels[1L]
      }
      exp_sum[k] <- sum(counts * ev$expected)
      slope_sum[k] <- sum(counts * comb_alpha * derivative)
    }
    latent_se <- ifelse(info_cut > 0, 1.0 / sqrt(info_cut), NA_real_)
    exp_sum_se <- ifelse(is.finite(latent_se), abs(slope_sum) * latent_se, NA_real_)
    exp_avg <- exp_sum / total_ratings
    exp_avg_se <- exp_sum_se / total_ratings

    d_cols <- data.frame(
      UniverseVar = NA_real_, RelErrorVar = NA_real_, AbsErrorVar = NA_real_,
      RelSEM = NA_real_, AbsSEM = NA_real_, G = NA_real_, Phi = NA_real_,
      DStudyStatus = g_status, stringsAsFactors = FALSE
    )
    if (!is.null(gt)) {
      cnt_chk <- .mfrm_plan_dstudy_counts(p_df, facets, nesting, person = enc$person_col)
      if (is.null(cnt_chk$counts)) {
        d_cols$DStudyStatus <- cnt_chk$status
      } else {
        ds_row <- mfrm_d_study(gt, design_grid = as.data.frame(as.list(cnt_chk$counts), check.names = FALSE))
        st_g <- ds_row$GStatus[1L]
        st_p <- ds_row$PhiStatus[1L]
        d_cols <- data.frame(
          UniverseVar = ds_row$UniverseVar[1L],
          RelErrorVar = ds_row$RelErrorVar[1L],
          AbsErrorVar = ds_row$AbsErrorVar[1L],
          RelSEM = ds_row$RelSEM[1L],
          AbsSEM = ds_row$AbsSEM[1L],
          G = ds_row$G[1L],
          Phi = ds_row$Phi[1L],
          DStudyStatus = if (identical(tolower(st_g), "available") && identical(tolower(st_p), "available"))
            "available" else paste0("G:", st_g, "/Phi:", st_p),
          stringsAsFactors = FALSE
        )
      }
    }
    d_rep <- d_cols[rep(1L, length(cut)), , drop = FALSE]
    rownames(d_rep) <- NULL
    rows_out[[i]] <- cbind(
      data.frame(
        Plan = rep(p_nm, length(cut)),
        CutLogit = cut,
        TotalRatingsPerPerson = rep(total_ratings_col, length(cut)),
        Information = info_cut,
        LatentSE = latent_se,
        ExpectedSum = exp_sum,
        ExpectedSumSE = exp_sum_se,
        ExpectedAverage = exp_avg,
        ExpectedAverageSE = exp_avg_se,
        stringsAsFactors = FALSE
      ),
      d_rep,
      data.frame(
        ObservedContexts = rep(as.integer(n_obs_ctx), length(cut)),
        UnobservedContexts = rep(as.integer(n_unobs_ctx), length(cut)),
        NamedLevels = paste(facets, vapply(p_df[facets], function(v) length(unique(v)), 0L),
                            sep = "=", collapse = ", "),
        DStudySampling = paste("Random", paste(facets, collapse = ", ")),
        stringsAsFactors = FALSE
      )
    )
  }

  comparison <- do.call(rbind, rows_out)
  curves <- do.call(rbind, curves_out)
  exposures <- do.call(rbind, exposures_out)
  rownames(comparison) <- rownames(curves) <- rownames(exposures) <- NULL

  scope <- .mfrm_projection_scope(fit)
  comparison <- .mfrm_mark_projection(comparison, scope)
  curves <- .mfrm_mark_projection(curves, scope)
  pop_mode <- if (identical(fit$method, "MML")) fit$population$mode %||% "estimated" else "not_modeled"
  metadata <- list(
    model = fit$model,
    estimator = fit$method,
    calibration_readiness = readiness$status,
    calibration_retained_rows = fit$n_obs,
    calibration_persons = fit$n_person,
    population_mode = pop_mode,
    rating_min = min(.mfrm_rating_values(fit)),
    rating_max = max(.mfrm_rating_values(fit)),
    g_study_source = g_source,
    g_study_input_rows = g_input_rows,
    g_study_used_rows = if (!is.null(gt)) gt$n_obs else NA_integer_,
    g_study_status = g_status,
    variance_policy = .mfrm_variance_policy(gt),
    nesting = nesting,
    units = c(
      CutLogit = "logit",
      Information = "logit^-2",
      LatentSE = "logit",
      ExpectedSum = "rubric_points_sum",
      ExpectedSumSE = "rubric_points_sum",
      ExpectedAverage = "rubric_points_mean",
      ExpectedAverageSE = "rubric_points_mean",
      UniverseVar = "rubric_points_mean^2",
      RelErrorVar = "rubric_points_mean^2",
      AbsErrorVar = "rubric_points_mean^2",
      RelSEM = "rubric_points_mean",
      AbsSEM = "rubric_points_mean",
      G = "proportion",
      Phi = "proportion"
    ),
    assumptions = c(
      latent = "Fixed calibration on the named facet levels with conditionally independent ratings.",
      observed = "Henderson Method 1 (urGENOVA) person-mean observed scores treating non-person facets as random draws of the stated counts."
    )
  )
  notes <- c(
    sprintf("Calibration: %s (%s), %d retained ratings across %d persons; population: %s.",
            fit$model, fit$method, fit$n_obs, fit$n_person, pop_mode),
    sprintf("G-Study source: %s (%s%d input rows; status: %s).",
            g_source,
            if (!is.null(gt)) paste0(gt$n_obs, " complete of ") else "",
            g_input_rows, g_status),
    "Check mandatory levels in exposures and the total rating rows per person before comparing precision. A plan can exceed the budget even when it is more precise.",
    "LatentSE uses logits. ExpectedAverageSE uses the calibrated rubric. RelSEM and AbsSEM use the mean score units of the G-study input.",
    .mfrm_projection_note(scope),
    "Latent projections assume independent ratings conditional on fixed calibration. Do not extend them to ratings sharing an impression.",
    "Latent precision conditions on the specific calibrated raters/tasks named in each plan; G and Phi project random draws of the stated facet counts.",
    if (any_unobserved) "One or more planned facet combinations were not observed in the calibration ratings."
  )

  structure(
    list(
      comparison = comparison,
      curves = curves,
      exposures = exposures,
      g_study = gt,
      metadata = metadata,
      notes = notes
    ),
    class = "mfrm_plan_comparison"
  )
}

#' @export
print.mfrm_plan_comparison <- function(x, digits = 3L, ...) {
  cat(sprintf("Known-Panel Assessment Plan Comparison [%s / %s | G-Study: %s]\n",
              x$metadata$model, x$metadata$estimator, x$metadata$g_study_source))
  for (ln in x$notes) cat("  -", ln, "\n")
  if (is.data.frame(x$comparison) && nrow(x$comparison) > 0L) {
    disp <- x$comparison
    num_c <- vapply(disp, function(col) is.numeric(col) && !is.integer(col), logical(1))
    num_c[names(disp) %in% "TotalRatingsPerPerson"] <- FALSE
    disp[num_c] <- lapply(disp[num_c], round, digits = digits)
    cat("\n")
    print(disp, row.names = FALSE)
  }
  invisible(x)
}

#' @export
summary.mfrm_plan_comparison <- function(object, ...) {
  list(
    comparison = object$comparison,
    metadata = object$metadata,
    notes = object$notes
  )
}
