# ==============================================================================
# Fit engine: prediction, fitted values, residuals, logLik, and IC methods
# ==============================================================================

.mfrm_fitted_offset <- function(object) {
    enc <- object$encoding
    base_eta <- numeric(enc$n_obs)
    for (f in seq_along(enc$facets)) {
        fnm <- enc$facets[f]
        if (f <= length(enc$base_facets)) {
            rows <- object$facets$Facet == fnm
            pos <- match(enc$facet_levels[[f]], object$facets$Level[rows])
            b_vec <- object$facets$Estimate[rows][pos]
        }
        else {
            b_vec <- object$interactions$Estimate[object$interactions$Interaction == fnm]
        }
        base_eta <- base_eta + enc$facet_signs[f] * b_vec[enc$facet_mat0[, f] + 1L]
    }
    base_eta
}

.mfrm_eval_row_predictions <- function(eta_vec, step_cum, step_group0, step_cat_min, step_cat_max, rating_min,
                                       alpha_vec = NULL, theta_vec = NULL, base_eta_vec = NULL, slope_formula = 0L) {
  out <- mfrm_cpp_row_predictions(
    as.double(eta_vec), step_cum, as.integer(step_group0), as.integer(step_cat_min),
    as.integer(step_cat_max), rating_min, as.double(alpha_vec),
    as.double(theta_vec), as.double(base_eta_vec), slope_formula == 1L
  )
  colnames(out$probs) <- as.character(rating_min + seq_len(ncol(step_cum)) - 1L)
  out$eta <- eta_vec
  out
}

.mfrm_wle_columns <- function(newdata, enc) {
  non_score_roles <- unique(c(enc$person_col, enc$base_facets, enc$weight_col))
  non_person_roles <- unique(c(enc$base_facets, enc$score_col, enc$weight_col))
  score_candidates <- unique(c(enc$score_col, setdiff(c("Score", "score"), non_score_roles)))
  person_candidates <- unique(c(enc$person_col, setdiff(c("Person", "person"), non_person_roles)))
  choose <- function(candidates) {
    original <- candidates[1L]
    if (original %in% names(newdata)) return(original)
    available <- intersect(candidates, names(newdata))
    if (length(available) > 1L)
      stop("Missing fitted column '", original, "'. Ambiguous scoring columns: ",
           paste(available, collapse = ", "), ". Rename the intended column to '", original, "'.", call. = FALSE)
    available[1L]
  }
  score_col <- choose(score_candidates)
  person_col <- choose(person_candidates)
  if (is.na(score_col) || is.na(person_col)) {
    stop("`newdata` must contain person ('", enc$person_col, "') and score ('", enc$score_col,
         "') columns when `type = 'wle'`.", call. = FALSE)
  }
  .mfrm_check_columns(newdata, c(person_col, score_col), "`newdata`")
  fitted <- c(enc$person_col, enc$score_col)
  chosen <- c(person_col, score_col)
  alias <- chosen != fitted
  if (any(alias)) message("WLE scoring uses ", paste(sprintf("'%s' for '%s'", chosen[alias], fitted[alias]), collapse = ", "),
                          ". Verify or rename the columns before using these scores.")
  list(person = person_col, score = score_col)
}

.mfrm_wle_newdata <- function(newdata, enc, step_group0, input_rows = seq_len(nrow(newdata))) {
  columns <- .mfrm_wle_columns(newdata, enc)
  person_col <- columns$person
  score_col <- columns$score
  persons <- trimws(.mfrm_id_labels(newdata[[person_col]], paste0("newdata$", person_col)))
  if (anyNA(persons) || any(!nzchar(trimws(persons)))) {
    stop("New-data WLE requires a non-missing Person ID on every row.", call. = FALSE)
  }
  w_new <- if (!is.null(enc$weight_col) && enc$weight_col %in% names(newdata)) {
    w_raw <- .mfrm_extract_weights(newdata, enc$weight_col)
    if (anyNA(w_raw) || any(!is.finite(w_raw)) || any(w_raw < 0)) {
      stop("New-data WLE observation weights must be finite and nonnegative.", call. = FALSE)
    }
    w_raw
  } else {
    rep(1.0, nrow(newdata))
  }
  scores <- newdata[[score_col]]
  if (is.factor(scores)) scores <- as.character(scores)
  if (is.object(scores) || !is.null(dim(scores)) || !(is.character(scores) || is.numeric(scores)) || is.complex(scores)) {
    stop("New-data WLE scores must be finite, integer-valued categories.", call. = FALSE)
  }
  scores <- suppressWarnings(as.numeric(scores))
  active_w <- w_new > 0
  if (any(!is.finite(scores[active_w])) || any(abs(scores[active_w] - round(scores[active_w])) > 1e-8)) {
    stop("New-data WLE scores must be finite, integer-valued categories.", call. = FALSE)
  }
  offset <- ifelse(active_w, round(scores) - enc$rating_min, 0)
  group <- step_group0 + 1L
  invalid <- which(active_w & (offset < enc$step_cat_min[group] | offset > enc$step_cat_max[group]))
  if (length(invalid)) {
    stop(sprintf("New-data WLE score at row %d falls outside the fitted rubric or category support.",
                 input_rows[invalid[1L]]), call. = FALSE)
  }
  levels <- .mfrm_sort_levels(newdata[[person_col]])
  list(levels = levels, person0 = match(persons, levels) - 1L, score0 = as.integer(offset), weights = as.double(w_new))
}

.mfrm_validate_ability_input <- function(x, n_rows, label = "`theta`") {
  if (!is.numeric(x) || is.factor(x) || is.object(x) || is.complex(x) || !is.null(dim(x))) {
    stop(label, " must contain plain numeric ability values; factor or character IDs are not coerced.", call. = FALSE)
  }
  if (!length(x) %in% c(1L, n_rows)) {
    stop(label, " must have length 1 or `nrow(newdata)` (", n_rows, ").", call. = FALSE)
  }
  as.double(rep_len(x, n_rows))
}

.mfrm_facet_predict_matrix <- function(em, facet_data, facet, levels) {
    fdf <- if (is.data.frame(facet_data)) facet_data else facet_data[[facet]]
    if (!is.data.frame(fdf))
        stop("Supply a covariate data frame for facet '", facet, "'.", call. = FALSE)
    id <- intersect(c(facet, "Level", "Element"), names(fdf))
    if (length(id)) .mfrm_check_columns(fdf, id[1L], "`facet_data`")
    ids <- if (length(id)) fdf[[id[1L]]] else rownames(fdf)
    rows <- match(levels, .mfrm_unique_covariate_ids(ids, paste0("`facet_data` for facet '", facet, "'")))
    if (anyNA(rows))
        stop("Unseen level(s) of facet '", facet, "' missing in `facet_data`: ",
             paste(unique(levels[is.na(rows)]), collapse = ", "), ".", call. = FALSE)
    .mfrm_require_covariates(em$terms, fdf, "`facet_data`")
    mf <- stats::model.frame(em$terms, data = fdf[rows, , drop = FALSE],
        xlev = em$xlevels, na.action = stats::na.pass)
    mm <- stats::model.matrix(em$terms, data = mf, contrasts.arg = em$contrasts)
    mm <- mm[, em$colnames, drop = FALSE]
    if (any(!is.finite(mm))) stop("Non-finite covariates in `facet_data` for '", facet, "'.", call. = FALSE)
    if (em$centered) mm <- sweep(mm, 2L, em$col_means, "-")
    mm
}

.mfrm_newdata_parameters <- function(object, newdata, facet_data = NULL) {
  enc <- object$encoding
  N_new <- nrow(newdata)
  base_eta <- numeric(N_new)
  f_lidx_list <- vector("list", length(enc$base_facets))
  for (f in seq_along(enc$base_facets)) {
      fnm <- enc$base_facets[f]
      vals_chr <- as.character(newdata[[fnm]])
      rows <- object$facets$Facet == fnm
      m_old <- match(vals_chr, object$facets$Level[rows])
      b_row <- object$facets$Estimate[rows][m_old]
      if (anyNA(m_old)) {
          em <- enc$explanatory_meta[[fnm]]
          if (!is.null(em) && !is.null(facet_data)) {
            unseen <- which(is.na(m_old))
            mm_new <- .mfrm_facet_predict_matrix(em, facet_data, fnm, vals_chr[unseen])
            exp_sub <- object$explanatory[object$explanatory$Facet == fnm, ]
            gam <- exp_sub$Estimate[match(colnames(mm_new), exp_sub$Term)]
            b_row[unseen] <- as.numeric(mm_new %*% gam)
          }
          else {
            stop("Unknown level(s) in `newdata[['", fnm, "']]`: ", paste(unique(vals_chr[is.na(m_old)]),
              collapse = ", "), ".", call. = FALSE)
          }
      }
      base_eta <- base_eta + enc$facet_signs[f] * b_row
      f_lidx_list[[f]] <- m_old - 1L
  }
  if (length(enc$interaction_meta) > 0L) {
      for (im in enc$interaction_meta) {
          fa <- match(im$facet_a, enc$base_facets)
          fb <- match(im$facet_b, enc$base_facets)
          unseen_int <- c(
            if (anyNA(f_lidx_list[[fa]])) paste0(im$facet_a, ": ", paste(unique(as.character(newdata[[im$facet_a]])[is.na(f_lidx_list[[fa]])]), collapse = ", ")),
            if (anyNA(f_lidx_list[[fb]])) paste0(im$facet_b, ": ", paste(unique(as.character(newdata[[im$facet_b]])[is.na(f_lidx_list[[fb]])]), collapse = ", "))
          )
          if (length(unseen_int)) {
            stop("Unseen level(s) (", paste(unseen_int, collapse = "; "),
                 ") have uncalibrated interaction parameters in '", im$name,
                 "'; covariates only predict main effects.", call. = FALSE)
          }
          Lb <- enc$facet_n_levels[fb]
          cidx <- f_lidx_list[[fa]] * Lb + f_lidx_list[[fb]] + 1L
          f_lidx_list[[im$facet_idx]] <- cidx - 1L
          rows <- object$interactions$Interaction == im$name
          base_eta <- base_eta + enc$facet_signs[im$facet_idx] * object$interactions$Estimate[rows][cidx]
      }
  }
  sg0 <- if (!is.null(enc$step_design)) {
      .mfrm_observed_step_group(enc, newdata) - 1L
  } else if (enc$model_code == 1L) {
      sf_chr <- as.character(newdata[[enc$step_facet]])
      m_sg <- match(sf_chr, enc$step_owners)
      if (anyNA(m_sg))
          stop("Unseen level(s) (", enc$step_facet, ": ",
               paste(unique(sf_chr[is.na(m_sg)]), collapse = ", "),
               ") have uncalibrated step parameters in step_facet '",
               enc$step_facet, "'; covariates only predict main effects.", call. = FALSE)
      as.integer(m_sg - 1L)
  }
  else {
      integer(N_new)
  }
  alpha_new <- NULL
  if (!is.null(object$slopes) && nrow(object$slopes) > 0L) {
      alpha_new <- rep(1, N_new)
      for (fnm_s in enc$slope_facets) {
          rows <- object$slopes$Facet == fnm_s
          vals_s <- as.character(newdata[[fnm_s]])
          m_sl <- match(vals_s, object$slopes$Level[rows])
          if (anyNA(m_sl)) {
              stop("Unseen level(s) (", fnm_s, ": ",
                   paste(unique(vals_s[is.na(m_sl)]), collapse = ", "),
                   ") have uncalibrated discrimination parameters in slope facet '",
                   fnm_s, "'; covariates only predict main effects.", call. = FALSE)
          }
          alpha_new <- alpha_new * object$slopes$Estimate[rows][m_sl]
      }
  }
  list(offset = base_eta, group = sg0, alpha = alpha_new, index0 = f_lidx_list)
}

.mfrm_apply_wle_scale_gate <- function(out, scale_status, data, enc, sg0, person0, weights, facet_data = NULL) {
  if (is.null(data) || !all(enc$base_facets %in% names(data))) {
    if (!is.null(scale_status) && !isTRUE(scale_status$ready)) {
      reason <- paste(c("calibration_not_ready", scale_status$reason_codes), collapse = "/")
      has_obs <- (seq_len(nrow(out)) - 1L) %in% person0[weights > 0]
      out$Estimate[has_obs] <- NA_real_
      out$SE[has_obs] <- NA_real_
      out$Status[has_obs] <- reason
    }
    return(out)
  }
  row_reasons <- .mfrm_row_scale_reasons(scale_status, data, enc, sg0, facet_data)
  if (any(nzchar(row_reasons))) {
    for (p in seq_len(nrow(out))) {
      p_rows <- which(person0 == (p - 1L) & weights > 0)
      if (length(p_rows) && any(nzchar(row_reasons[p_rows]))) {
        out$Estimate[p] <- NA_real_
        out$SE[p] <- NA_real_
        out$Status[p] <- paste(unique(row_reasons[p_rows][nzchar(row_reasons[p_rows])]), collapse = "; ")
      }
    }
  }
  out
}

# Keep diagnostic scores without turning conditional spreads into usable SEs.
# A person can have both a calibration-wide and an individual review reason.
.mfrm_point_only <- function(out, affected, reasons) {
  if (!length(reasons) || !any(affected)) return(out)
  prior <- startsWith(out$Status, "point_only/")
  held <- affected & is.finite(out$Estimate) &
    (out$Status %in% c("converged", "convergence_not_recorded") | prior)
  out$SE[held] <- NA_real_
  out$Status[held] <- paste(ifelse(prior[held], out$Status[held], "point_only"),
                            paste(reasons, collapse = "/"), sep = "/")
  out
}

.mfrm_fitted_ability <- function(fit, type) {
  fit <- .mfrm_refresh_steps(fit)
  enc <- fit$encoding
  pt <- fit$person
  ready <- .mfrm_readiness(fit)
  if (type == "wle") {
    out <- data.frame(Person = pt$Person, Estimate = pt$WLE, SE = pt$WLE_SE,
                      Status = pt$WLEStatus %||% rep(NA_character_, nrow(pt)), stringsAsFactors = FALSE)
    # Older fits stored WLEs without a convergence flag. Keep the recorded
    # scores subject to the same calibration and rating-record checks.
    missing_status <- is.na(out$Status)
    out$Status[missing_status] <- ifelse(is.finite(out$Estimate[missing_status]),
                                         "convergence_not_recorded", "not_computed")
    out <- .mfrm_apply_wle_scale_gate(out, .mfrm_scoring_scale_status(fit, ready),
      enc$retained_data, enc, enc$step_group0, enc$person0, enc$weight)
  } else {
    out <- data.frame(Person = pt$Person, Estimate = pt$EAP, SE = pt$PosteriorSD,
                      Status = ifelse(is.finite(pt$EAP), "converged", "not_computed"),
                      stringsAsFactors = FALSE)
    blocking <- setdiff(ready$reason_codes, .mfrm_point_reviews)
    if (length(blocking)) {
      out$Estimate[] <- out$SE[] <- NA_real_
      out$Status[] <- paste(c("calibration_not_ready", blocking), collapse = "/")
    } else {
      support <- .mfrm_score_support(fit)
      if (any(support$location)) {
        out$Estimate[support$location] <- out$SE[support$location] <- NA_real_
        out$Status[support$location] <- support$reason
      }
      out <- .mfrm_point_only(out, .mfrm_person_quadrature_blocked(fit, eap = TRUE),
                              "person_quadrature_not_verified")
    }
  }
  unobserved <- which(pt$MeasureState == "unobserved")
  out$Estimate[unobserved] <- out$SE[unobserved] <- NA_real_
  out$Status[unobserved] <- "no_usable_ratings"
  # Anchors are supplied values independent of the success of calibration.
  fixed <- which(is.finite(enc$person_anchor))
  out$Estimate[fixed] <- enc$person_anchor[fixed]
  out$SE[fixed] <- NA_real_
  out$Status[fixed] <- "fixed_anchor"
  hold <- .mfrm_person_record_hold(fit)
  .mfrm_point_only(out, TRUE, c(intersect(ready$reason_codes, .mfrm_point_reviews),
                               if (nzchar(hold)) hold))
}

.mfrm_fixed_wle <- function(object, newdata, rows, input_rows = seq_len(nrow(newdata)), facet_data = NULL,
                            incoming = TRUE, warn = TRUE) {
  enc <- object$encoding
  scoring <- .mfrm_wle_newdata(newdata, enc, rows$group, input_rows)
  ans <- mfrm_cpp_fast_wle(
      as.integer(length(scoring$levels)),
      as.integer(enc$n_cat),
      as.integer(scoring$person0),
      scoring$score0,
      scoring$weights,
      as.double(rows$offset),
      object$step_cumulative,
      rows$group,
      enc$step_cat_min,
      enc$step_cat_max,
      as.double(if (is.null(rows$alpha)) numeric(0) else rows$alpha),
      as.integer(enc$slope_formula %||% 0L)
  )
  out <- data.frame(Person = scoring$levels, Estimate = ans$theta, SE = ans$se,
      Status = .mfrm_wle_status_label(ans$status, length(scoring$levels)), stringsAsFactors = FALSE)
  scale_status <- if ("scale_status" %in% names(object)) object$scale_status else
      if (inherits(object, "mfrm_fit")) .mfrm_scoring_scale_status(object) else NULL
  out <- .mfrm_apply_wle_scale_gate(out, scale_status, newdata, enc, rows$group, scoring$person0, scoring$weights, facet_data)
  if (!incoming) return(out)
  if (isTRUE(object[["calibration_repeat_review"]]) ||
      (length(enc$duplicate_rows) && !identical(enc$repeated_ratings, "independent"))) {
    active <- unique(scoring$person0[scoring$weights > 0] + 1L)
    out$Estimate[active] <- out$SE[active] <- NA_real_
    out$Status[active] <- "calibration_not_ready/repeated_rating_cells_require_review"
    return(out)
  }
  ids <- c(enc$person_col, enc$base_facets)
  newdata[[enc$person_col]] <- scoring$levels[scoring$person0 + 1L]
  out <- .mfrm_review_scoring_repeats(out, newdata[scoring$weights > 0, ids, drop = FALSE],
                                     ids, enc$repeated_ratings, warn)
  # A weighted calibration affects everyone. New weights enter only the
  # corresponding person's likelihood. Zero-weight rows contribute nothing.
  global <- isTRUE(object[["calibration_weight_review"]]) || any(enc[["weight"]] != 1)
  weighted <- scoring$weights > 0 & scoring$weights != 1
  affected <- global | seq_len(nrow(out)) %in% (scoring$person0[weighted] + 1L)
  out <- .mfrm_point_only(out, affected, .mfrm_weight_review)
  hold <- if (inherits(object, "mfrm_fit")) .mfrm_person_record_hold(object) else
    object[["person_record_hold"]] %||% ""
  if (nzchar(hold)) .mfrm_point_only(out, TRUE, hold) else out
}

# Apply declared missing codes before matching levels and retain the identifiable roster.
.mfrm_wle_batch <- function(parameters, newdata, facet_data = NULL) {
  enc <- parameters$encoding
  if (is.factor(newdata[[enc$score_col]]))
    newdata[[enc$score_col]] <- as.character(newdata[[enc$score_col]])
  recoded <- .mfrm_recode_fit_input(newdata, enc$person_col, enc$base_facets, enc$score_col, enc$missing_codes,
                                    warn_ids = TRUE)
  input <- .mfrm_ingest_ratings(recoded, enc$person_col, enc$base_facets, enc$score_col, enc$weight_col,
                                 rating_levels = enc$rating_levels)
  retained <- input$data[input$keep, , drop = FALSE]
  persons <- .mfrm_sort_levels(input$data[[enc$person_col]])
  scores <- data.frame(Person = persons, Estimate = rep(NA_real_, length(persons)),
                       SE = rep(NA_real_, length(persons)), Status = rep("no_usable_ratings", length(persons)))
  rows <- NULL
  if (nrow(retained)) {
    rows <- .mfrm_newdata_parameters(parameters, retained, facet_data)
    scored <- .mfrm_fixed_wle(parameters, retained, rows, which(input$keep), facet_data)
    scores[match(scored$Person, persons), ] <- scored
  }
  list(scores = scores, rows = rows, retained = retained, input = input, recoded = recoded)
}

.mfrm_unused_arguments <- function(method, supplied, hint) {
    labels <- if (is.null(supplied)) "unnamed" else ifelse(nzchar(supplied), supplied, "unnamed")
    stop(errorCondition(
        paste0("Unused argument(s) in ", method, " (", paste(labels, collapse = ", "), "). ", hint),
        class = "mfrm_unused_argument", arguments = supplied))
}

predict.mfrm_fit <- function(object, newdata = NULL, type = c("response", "probs", "prob", "link", "fair",
    "wle", "eap"), person_data = NULL, facet_data = NULL, se.fit = FALSE, ..., theta = NULL,
    population_reference = NULL) {
    if (...length()) .mfrm_unused_arguments("predict()", ...names(),
        "Use `newdata` for new rows and `se.fit` for prediction standard errors.")
    .mfrm_validate_fit(object)
    type <- match.arg(type)
    if (!is.logical(se.fit) || length(se.fit) != 1L || is.na(se.fit))
        stop("`se.fit` must be TRUE or FALSE.", call. = FALSE)
    if (!is.null(population_reference) &&
        (!is.data.frame(population_reference) || nrow(population_reference) != 1L ||
         !length(all.vars(object$encoding$pop_terms)) || !is.null(theta) ||
         !object$encoding$person_col %in% names(newdata) || type %in% c("fair", "eap", "wle")))
        stop("Supply `population_reference` as a single covariate row for new IDs under a population regression, without `theta`.", call. = FALSE)
    if (!is.null(theta) && (is.null(newdata) || type %in% c("fair", "eap", "wle")))
        stop("`theta` sets ability for new predictions. Supply `newdata` and use 'response', 'link' or 'probs'.", call. = FALSE)
    if (isTRUE(se.fit) && !type %in% c("response", "link"))
        stop("`se.fit = TRUE` is unavailable for type = '", type, "'. Use 'response' or 'link' for prediction standard errors.", call. = FALSE)
    if (identical(type, "prob"))
        type <- "probs"
    enc <- object$encoding
    if (type != "wle")
        .mfrm_require_step_prediction(object)
    if (identical(type, "fair")) {
        if (!is.null(newdata)) stop("Fair scores are available for fitted persons only. Omit `newdata`.", call. = FALSE)
        pt <- .mfrm_fair_person_output(object, readiness = .mfrm_readiness(object), notify = TRUE)
        return(stats::setNames(pt$FairM, pt$Person))
    }
    if (identical(type, "eap") && !is.null(newdata))
        stop("EAP scoring of new ratings is unavailable. Omit `newdata` for fitted EAP scores.", call. = FALSE)
    if (type %in% c("eap", "wle") && is.null(newdata))
        return(.mfrm_fitted_ability(object, type))
    pop_pred_X <- NULL
    if (is.null(newdata)) {
        th_row <- object$person$Estimate[enc$person0 + 1L]
        base_eta <- .mfrm_fitted_offset(object)
        eta_vec <- th_row + base_eta
        sg0 <- enc$step_group0
    }
    else {
        if (!is.data.frame(newdata) || nrow(newdata) == 0L) {
            stop("`newdata` must be a non-empty data.frame.", call. = FALSE)
        }
        model_cols <- unique(c(enc$person_col, enc$base_facets, enc$score_col, enc$weight_col))
        .mfrm_check_columns(newdata, c(model_cols, "theta", "Theta"))
        miss_f <- setdiff(enc$base_facets, names(newdata))
        if (length(miss_f) > 0L) {
            stop("`newdata` is missing facet column(s): ", paste(miss_f, collapse = ", "), ".", call. = FALSE)
        }
        if (type == "wle") {
            columns <- .mfrm_wle_columns(newdata, enc)
            newdata[[enc$person_col]] <- newdata[[columns$person]]
            newdata[[enc$score_col]] <- newdata[[columns$score]]
            if (!is.null(enc$weight_col) && !enc$weight_col %in% names(newdata))
                newdata[[enc$weight_col]] <- 1
            if (!is.null(enc$rating_levels) || (!is.null(enc$missing_codes) && !isFALSE(enc$missing_codes)))
                return(.mfrm_wle_batch(object, newdata, facet_data)$scores)
        }
        id_cols <- intersect(c(enc$person_col, enc$base_facets), names(newdata))
        if (!is.null(enc$trimmed_ids)) {
            newdata <- .mfrm_normalize_ids(newdata, id_cols)$data
        } else {
            for (id in id_cols) .mfrm_id_labels(newdata[[id]], id)
        }
        N_new <- nrow(newdata)
        if (!is.null(enc$step_design) && type != "wle") {
            object <- .mfrm_project_steps(object, newdata, se.fit)
            enc <- object$encoding
        }
        rows <- .mfrm_newdata_parameters(object, newdata, facet_data)
        if (identical(type, "wle")) return(.mfrm_fixed_wle(object, newdata, rows, facet_data = facet_data))
        m_p <- NULL
        unseen_p <- integer()
        base_eta <- rows$offset
        sg0 <- rows$group
        pop_pred_X <- NULL
        has_th_low <- "theta" %in% names(newdata) && !("theta" %in% model_cols)
        has_th_up <- "Theta" %in% names(newdata) && !("Theta" %in% model_cols)
        if (has_th_low && has_th_up) {
            v_low <- .mfrm_validate_ability_input(newdata[["theta"]], N_new, "`newdata$theta`")
            v_up <- .mfrm_validate_ability_input(newdata[["Theta"]], N_new, "`newdata$Theta`")
            if (!isTRUE(all.equal(v_low, v_up))) {
                stop("theta and Theta specify different abilities; supply one ability column.", call. = FALSE)
            }
        }
        th_attr <- attr(newdata, ".mfrm_theta", exact = TRUE)
        if (!is.null(population_reference) && (has_th_low || has_th_up || !is.null(th_attr)))
            stop("Supply either `population_reference` or explicit abilities.", call. = FALSE)
        if (!is.null(names(theta)) && !identical(names(theta), as.character(newdata[[enc$person_col]])))
            stop("Names on `theta` must match the person ID in each row. Align by ID first or use unname(theta) for positional values.", call. = FALSE)
        if (!is.null(th_attr)) {
            th_row <- .mfrm_validate_ability_input(th_attr, N_new, "`attr(newdata, '.mfrm_theta')`")
        }
        else if (!is.null(theta)) {
            th_row <- .mfrm_validate_ability_input(theta, N_new, "`theta`")
        }
        else if (has_th_low) {
            th_row <- .mfrm_validate_ability_input(newdata[["theta"]], N_new, "`newdata$theta`")
        }
        else if (has_th_up) {
            th_row <- .mfrm_validate_ability_input(newdata[["Theta"]], N_new, "`newdata$Theta`")
        }
        else if (enc$person_col %in% names(newdata)) {
            p_chr <- as.character(newdata[[enc$person_col]])
            # Numeric NaN would otherwise match a literal ID called "NaN".
            p_chr[is.na(newdata[[enc$person_col]])] <- NA_character_
            m_p <- match(p_chr, object$person$Person)
            th_row <- object$person$Estimate[m_p]
            missing_id <- which(is.na(p_chr))
            if (length(missing_id)) {
                warning(warningCondition(paste0("Missing person ID in `", enc$person_col,
                    "` at row(s) ", paste(utils::head(missing_id, 5L), collapse = ", "),
                    if (length(missing_id) > 5L) " ..." else "",
                    ". Predictions are NA. Check the roster or supply `theta` for known abilities."),
                    class = "mfrm_missing_person_id", rows = missing_id))
            }
            unseen_p <- which(is.na(m_p) & !is.na(p_chr))
            if (length(unseen_p)) {
                pop <- .mfrm_predict_population(object, p_chr, unseen_p, person_data, population_reference)
                th_row[unseen_p] <- pop$theta
                pop_pred_X <- pop$design
            }
        }
        else {
            th_row <- rep(0, N_new)
        }
        eta_vec <- th_row + base_eta
    }
    sform <- enc$slope_formula %||% 0L
    alpha_row <- NULL
    if (!is.null(object$slopes) && nrow(object$slopes) > 0L) {
        if (is.null(newdata)) {
            alpha_row <- object$alpha_obs
        }
        else {
            alpha_row <- rows$alpha
        }
    }
    ev <- .mfrm_eval_row_predictions(eta_vec = eta_vec, step_cum = object$step_cumulative, step_group0 = sg0,
        step_cat_min = enc$step_cat_min, step_cat_max = enc$step_cat_max, rating_min = enc$rating_min, alpha_vec = alpha_row,
        theta_vec = th_row, base_eta_vec = base_eta, slope_formula = sform)
    if (!is.null(newdata)) {
        support <- .mfrm_score_support(object, rows, m_p)
        blocked <- support$blocked
        if (any(blocked)) {
            ev$probs[blocked, ] <- NA_real_
            ev$eta[blocked] <- ev$expected[blocked] <- NA_real_
            warning(sum(blocked), " prediction rows withheld. ", .mfrm_score_message(support$reason, object$interactions),
                    " Match NA rows to newdata. See ?mfrmr_messages.", call. = FALSE)
        }
        if (identical(enc$interaction_policy, "observed_cells") && length(enc$interaction_meta) > 0L) {
            unobs_int <- rep(FALSE, nrow(newdata))
            for (im in enc$interaction_meta) {
                if (is.null(im$observed_cells)) next
                cidx0 <- rows$index0[[im$facet_idx]]
                if (length(cidx0) == length(unobs_int)) {
                    unobs_int <- unobs_int | (is.finite(cidx0) & !im$observed_cells[cidx0 + 1L])
                }
            }
            if (any(unobs_int)) {
                ev$probs[unobs_int, ] <- NA_real_
                ev$eta[unobs_int] <- ev$expected[unobs_int] <- NA_real_
                warning(sprintf(
                    "%d prediction row(s) hit unobserved interaction cells under interaction_policy = 'observed_cells' and were returned as NA.",
                    sum(unobs_int)
                ), call. = FALSE)
            }
        }
        if (length(unseen_p) && any(!is.na(m_p))) {
            used <- unseen_p[is.finite(ev$expected[unseen_p])]
            if (length(used)) {
                basis <- if (is.null(pop_pred_X)) "zero ability" else "the model population mean"
                text <- paste0("New person IDs at row(s) ",
                    paste(utils::head(used, 5L), collapse = ", "), if (length(used) > 5L) " ..." else "",
                    " use ", basis, ". These predictions do not estimate individual ability.\n")
                # Preserve the structured message on R versions before 4.6.
                message(structure(list(message = text, call = NULL, rows = used, basis = basis),
                                  class = c("mfrm_new_person_reference", "message", "condition")))
            }
        }
    }
    if (!is.null(enc$rating_levels)) {
        colnames(ev$probs) <- as.character(enc$rating_levels)
        if (type == "response")
            ev$expected <- .mfrm_response_mean(ev, enc$rating_levels)
    }
    if (identical(type, "probs"))
        return(ev$probs)
    val <- if (identical(type, "link"))
        ev$eta
    else ev$expected
    if (!isTRUE(se.fit))
        return(val)
    V <- object$xi_covariance_model
    se_out <- rep(NA_real_, length(val))
    # Only rows using a fitted free score inherit its uncertainty restriction.
    # Supplied theta, fixed anchors and population references are separate.
    scored <- if (is.null(newdata)) enc$person0 + 1L else m_p
    hold <- .mfrm_person_record_hold(object)
    held <- nzchar(hold) & !is.na(scored) & !(scored %in% which(is.finite(enc$person_anchor)))
    # Even a supplied ability uses the fitted structural covariance.
    record <- .mfrm_record_reason(object)
    if (nzchar(record)) return(list(fit = val, se.fit = se_out, inference_reason = rep(record, length(val))))
    if (is.null(object$facets$MLEEstimate) && .mfrm_readiness(object)$ready && all(is.finite(V))) {
        G <- .mfrm_prediction_gradient(object, newdata, ev, th_row, base_eta, sg0, alpha_row, type, facet_data, pop_X_new = pop_pred_X)
        ok <- is.finite(val)
        if (length(scored))
            ok <- ok & !held & !(scored %in% which(.mfrm_person_quadrature_blocked(object)))
        G <- G[ok, , drop = FALSE]
        se_out[ok] <- sqrt(pmax(0, rowSums((G %*% V) * G)))
    }
    out <- list(fit = val, se.fit = se_out)
    if (any(held)) out$inference_reason <- ifelse(held, hold, "")
    out
}


fitted.mfrm_fit <- function(object, type = c("response", "probs", "prob"), ...) {
    .mfrm_validate_fit(object)
    type <- match.arg(type)
    predict.mfrm_fit(object, newdata = NULL, type = type, ...)
}


residuals.mfrm_fit <- function(object, type = c("response", "pearson", "standardized"), ...) {
    .mfrm_validate_fit(object)
    type <- match.arg(type)
    .mfrm_row_residuals(.mfrm_fitted_rows(object), object$encoding, type)
}

.mfrm_response_mean <- function(ev, levels) {
    if (is.null(levels)) return(ev$expected)
    origin <- levels[1L]
    origin + as.vector(ev$probs %*% (levels - origin))
}

.mfrm_fitted_rows <- function(object) {
    .mfrm_require_step_prediction(object)
    enc <- object$encoding
    th_row <- object$person$Estimate[enc$person0 + 1L]
    base_eta <- .mfrm_fitted_offset(object)
    .mfrm_eval_row_predictions(eta_vec = th_row + base_eta, step_cum = object$step_cumulative, step_group0 = enc$step_group0,
        step_cat_min = enc$step_cat_min, step_cat_max = enc$step_cat_max, rating_min = enc$rating_min, alpha_vec = if (!is.null(object$slopes))
            object$alpha_obs
        else NULL, theta_vec = th_row, base_eta_vec = base_eta, slope_formula = enc$slope_formula %||% 0L)
}

.mfrm_row_residuals <- function(ev, enc, type) {
    if (type == "response" && !is.null(enc$rating_levels)) {
        grades <- enc$rating_levels - enc$rating_levels[1L]
        return(grades[enc$score0 + 1L] - as.vector(ev$probs %*% grades))
    }
    y_obs <- enc$rating_min + enc$score0
    raw_res <- y_obs - ev$expected
    if (identical(type, "response"))
        return(raw_res)
    ifelse(is.finite(ev$variance) & ev$variance > 1e-12, raw_res/sqrt(ev$variance), NA_real_)
}

.mfrm_likelihood_n <- function(object) {
    if (identical(object$method, "MML")) object$n_person else object$n_obs
}

.mfrm_quadrature_note <- function(fit) {
    if (identical(fit$method, "MML") && isFALSE(fit$quadrature_check$stable))
        "Quadrature stability was not established. Use logLik, AIC and BIC for diagnostics only. Inspect quadrature_check before comparing models."
}


logLik.mfrm_fit <- function(object, ...) {
    .mfrm_validate_fit(object)
    note <- .mfrm_quadrature_note(object)
    if (!is.null(note)) warning(note, call. = FALSE)
    structure(object$loglik, df = object$n_free_par, nobs = .mfrm_likelihood_n(object), class = "logLik")
}

.mfrm_information_criteria <- function(fits, call, criterion, k = 2) {
    if (!is.numeric(k) || length(k) != 1L || !is.finite(k))
        stop("k must be a finite numeric penalty.", call. = FALSE)
    if (length(fits) == 1L) {
        ll <- stats::logLik(fits[[1L]])
        penalty <- if (criterion == "BIC") log(attr(ll, "nobs", exact = TRUE)) else k
        return(-2 * as.numeric(ll) + penalty * attr(ll, "df", exact = TRUE))
    }
    if (any(vapply(fits, inherits, logical(1), "mfrm_testlet"))) {
        if (any(vapply(fits, function(f) inherits(f, "mfrm_fit") && .mfrm_is_penalized(f), logical(1))))
            stop(criterion, " comparison requires unpenalized likelihood estimates.", call. = FALSE)
        t <- .testlet_compare_models(fits, paste0("Model", seq_along(fits)), nested = FALSE)
        if (!all(t$InferenceReady) || any(!is.finite(c(t$AIC, t$BIC))))
            stop(criterion, " comparison unavailable. Calibration requires review. See summary() for each fit.", call. = FALSE)
        t$Model <- t$Call
    } else {
        cmp <- .mfrm_compare_fits(fits, warn_constraints = FALSE)
        if (!cmp$comparison_basis$ic_comparable)
            stop(criterion, " comparison unavailable: ", cmp$comparison_basis$ic_reason, call. = FALSE)
        if (criterion == "BIC" && !is.null(cmp$comparison_basis$cml_bic_note))
            warning(cmp$comparison_basis$cml_bic_note, " See compare_mfrm() for both counts.", call. = FALSE)
        t <- cmp$table
    }
    expr <- c(list(call$object), as.list(call$...))
    labels <- vapply(seq_along(fits), function(i) {
        if (!is.null(names(fits)) && nzchar(names(fits)[i])) return(names(fits)[i])
        if (is.symbol(expr[[i]]) || is.call(expr[[i]])) return(deparse1(expr[[i]]))
        t$Model[i]
    }, character(1))
    out <- data.frame(df = t$FreeParams, row.names = make.unique(labels))
    out[[criterion]] <- if (criterion == "BIC") t$BIC else -2 * t$LogLik + k * t$FreeParams
    out
}


AIC.mfrm_fit <- function(object, ..., k = 2) {
    .mfrm_information_criteria(c(list(object), list(...)), match.call(expand.dots = FALSE), "AIC", k)
}


BIC.mfrm_fit <- function(object, ...) {
    .mfrm_information_criteria(c(list(object), list(...)), match.call(expand.dots = FALSE), "BIC")
}


nobs.mfrm_fit <- function(object, ...) {
    .mfrm_validate_fit(object)
    object$n_obs
}


formula.mfrm_fit <- function(x, ...) {
    .mfrm_validate_fit(x)
    if (!is.null(x[["formula"]])) return(x$formula)
    enc <- x$encoding
    base_f <- enc$base_facets
    is_dum <- enc$facet_dummy[seq_along(base_f)]
    main_terms <- base_f[is.na(is_dum) | is_dum == 0L]
    if (!length(main_terms)) main_terms <- base_f
    # A facet name is a single symbol even when it contains spaces or operators.
    interactions <- lapply(enc$interaction_meta, function(im)
        call(":", as.name(im$facet_a), as.name(im$facet_b)))
    terms <- c(lapply(main_terms, as.name), interactions)
    rhs <- Reduce(function(a, b) call("+", a, b), terms)
    stats::as.formula(call("~", rhs), env = baseenv())
}


weights.mfrm_fit <- function(object, ...) {
    .mfrm_validate_fit(object)
    as.numeric(object$encoding$weight)
}


deviance.mfrm_fit <- function(object, ...) {
    .mfrm_validate_fit(object)
    ll <- as.numeric(stats::logLik(object))
    if (is.finite(ll)) -2 * ll else NA_real_
}

