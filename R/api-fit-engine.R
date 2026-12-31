# ==============================================================================
# Fit engine: parameter layout, result assembly, estimation, and batch fitting
# ==============================================================================

.mfrm_compute_xi_layout <- function(enc) {
  n_fac <- length(enc$facets)
  K <- enc$n_cat - 1L
  f_start <- integer(n_fac)
  f_len <- integer(n_fac)
  f_names <- vector("list", n_fac)
  cur <- 0L
  for (f in seq_len(n_fac)) {
    f_start[f] <- cur
    fnm <- enc$facets[f]
    if (enc$facet_dummy[f] == 1L) {
      f_len[f] <- 0L
      f_names[[f]] <- character(0)
      next
    }
    if (enc$has_custom_facet_map[f] == 1L) {
      qf <- enc$custom_facet_q[f]
      f_len[f] <- qf
      if (!is.null(enc$explanatory_meta[[fnm]])) {
        f_names[[f]] <- paste0(fnm, ":", enc$explanatory_meta[[fnm]]$colnames)
      } else if (!is.null(enc$interaction_meta[[fnm]])) {
        f_names[[f]] <- paste0(fnm, "[c", seq_len(qf), "]")
      } else {
        f_names[[f]] <- paste0(fnm, "[", seq_len(qf), "]")
      }
      cur <- cur + qf
      next
    }
    unanc <- which(enc$anchor_fixed[[f]] == 0L)
    if (length(unanc) == 0L) {
      qf <- 0L
      nms <- character(0)
    } else if (enc$facet_noncenter[f] == 1L) {
      qf <- length(unanc)
      nms <- paste0(fnm, ":", enc$facet_levels[[f]][unanc])
    } else {
      qf <- max(0L, length(unanc) - 1L)
      nms <- if (qf > 0L) paste0(fnm, ":", enc$facet_levels[[f]][unanc[seq_len(qf)]]) else character(0)
    }
    f_len[f] <- qf
    f_names[[f]] <- nms
    cur <- cur + qf
  }
  step_start <- cur
  if (isTRUE(enc$has_custom_step_map)) {
    qs <- enc$custom_step_q
    s_names <- if (qs > 0L) paste0("StepBasis[", seq_len(qs), "]") else character(0)
  } else {
    qs <- 0L
    s_names <- character(0)
    for (g in seq_len(enc$n_step_groups)) {
      ag <- enc$step_cat_min[g]
      bg <- enc$step_cat_max[g]
      Kg <- bg - ag
      if (Kg >= 2L) {
        qs <- qs + (Kg - 1L)
        s_names <- c(s_names, paste0(enc$step_owners[g], ":Step_", seq_len(Kg - 1L)))
      }
    }
  }
  cur <- cur + qs

  slope_start <- cur
  q_sl_tot <- 0L
  sl_names <- character(0)
  sl_offset <- integer(enc$n_slope_facets %||% 0L)
  if (isTRUE((enc$n_slope_facets %||% 0L) > 0L)) {
    for (s in seq_len(enc$n_slope_facets)) {
      sl_offset[s] <- cur
      q_s <- enc$slope_q[s]
      fnm_s <- enc$slope_facets[s]
      f_idx_s <- enc$slope_facets0[s] + 1L
      lvs_s <- enc$facet_levels[[f_idx_s]]
      if (q_s > 0L) {
        sl_names <- c(sl_names, paste0("LogSlope:", fnm_s, ":", lvs_s[seq_len(q_s)]))
      }
      cur <- cur + q_s
      q_sl_tot <- q_sl_tot + q_s
    }
  }
  list(
    facet_start = f_start,
    facet_len = f_len,
    facet_xi_names = f_names,
    step_start = step_start,
    step_len = qs,
    step_xi_names = s_names,
    slope_start = slope_start,
    slope_len = q_sl_tot,
    slope_offset = sl_offset,
    slope_xi_names = sl_names,
    n_xi = cur,
    xi_names = c(unlist(f_names, use.names = FALSE), s_names, sl_names)
  )
}

# Labels for the native Warm score-equation status codes (see `WleStatus` in
# src/fast_engine.h). Failed searches return NA estimates with a reason.
.mfrm_wle_status_label <- function(code, n) {
    if (length(code) != n) return(rep(NA_character_, n))
    c("converged", "no_information", "no_root", "not_converged", "multiple_maxima")[as.integer(code) + 1L]
}

# The native engine reports the same diagnostic columns for persons and facets.
.mfrm_diagnostic_columns <- function(d) {
    n <- d$obs_n
    list(FairM = d$fair_m, FairZ = d$fair_z, ObsCount = n,
         ObsAvg = ifelse(n > 0, d$obs_score / n, NA_real_),
         ExpAvg = ifelse(n > 0, d$exp_score / n, NA_real_),
         InfitMnSq = d$infit_mnsq, InfitZSTD = d$infit_zstd,
         OutfitMnSq = d$outfit_mnsq, OutfitZSTD = d$outfit_zstd,
         PostInfitMnSq = d$post_infit_mnsq %||% rep(NA_real_, length(n)),
         PostInfitZSTD = d$post_infit_zstd %||% rep(NA_real_, length(n)),
         PostOutfitMnSq = d$post_outfit_mnsq %||% rep(NA_real_, length(n)),
         PostOutfitZSTD = d$post_outfit_zstd %||% rep(NA_real_, length(n)))
}

.mfrm_format_result <- function(enc, raw, method_label, person_score, xtreme, ctrl_list, elapsed_sec = NA_real_, cached_audits = NULL, refinement = FALSE) {
    use_wle_primary <- (identical(method_label, "MML") && identical(toupper(person_score), "WLE"))
    p_est <- if (use_wle_primary)
        raw$person_wle
    else raw$person_est
    p_se <- if (use_wle_primary)
        raw$person_wle_se
    else raw$person_se
    p_infit <- raw$person_diag$infit_mnsq
    p_rse <- if (use_wle_primary) {
        ifelse(is.finite(p_se) & is.finite(p_infit), p_se * sqrt(pmax(1, p_infit)), p_se)
    }
    else {
        raw$person_real_se
    }
    n_base <- length(enc$base_facets)
    score_lbl <- switch(method_label, JML = if (xtreme > 0) "JML_xtreme" else "JML", JML_jeffreys = "JML_jeffreys",
        MML = if (use_wle_primary) "WLE" else "EAP", CML = "WLE", method_label)
    measure_state <- rep("interior", enc$n_person)
    ext_flag <- raw$person_extreme_flag
    is_jml_adj <- identical(method_label, "JML") && isTRUE(xtreme > 0)
    measure_state[ext_flag == 1L] <- if (is_jml_adj) "extreme_max_adjusted" else "extreme_max"
    measure_state[ext_flag == -1L] <- if (is_jml_adj) "extreme_min_adjusted" else "extreme_min"
    if (length(enc$person_anchor)) measure_state[is.finite(enc$person_anchor)] <- "fixed_anchor"
    ret_obs <- tabulate(enc$person0[enc$weight > 0] + 1L, nbins = enc$n_person)
    measure_state[ret_obs <= 0L] <- "unobserved"
    # Native result columns already have one value per person or facet level.
    person_df <- list2DF(c(list(Person = enc$person_levels, Estimate = p_est, ModelSE = p_se, RealSE = p_rse,
        ConditionalSE = raw$person_cond_se, EAP = if (length(raw$person_eap) == enc$n_person)
            raw$person_eap
        else rep(NA_real_, enc$n_person), PosteriorSD = if (length(raw$person_psd) == enc$n_person)
            raw$person_psd
        else rep(NA_real_, enc$n_person), WLE = if (length(raw$person_wle) == enc$n_person)
            raw$person_wle
        else rep(NA_real_, enc$n_person), WLE_SE = if (length(raw$person_wle_se) == enc$n_person)
            raw$person_wle_se
        else rep(NA_real_, enc$n_person), WLEStatus = .mfrm_wle_status_label(raw$person_wle_status, enc$n_person)),
        .mfrm_diagnostic_columns(raw$person_diag),
        list(ExtremeFlag = ext_flag, MeasureState = measure_state, Subset = raw$person_subset,
             ScoreMethod = rep.int(score_lbl, enc$n_person))))
    if (length(enc$person_anchor)) {
        fixed_p <- is.finite(enc$person_anchor)
        person_df$ScoreMethod[fixed_p] <- "fixed_anchor"
        person_df$WLEStatus[fixed_p] <- "fixed_anchor"
    }
    facet_rows <- vector("list", n_base)
    cov_model <- vector("list", length(enc$facets))
    cov_sandwich <- vector("list", length(enc$facets))
    names(cov_model) <- names(cov_sandwich) <- enc$facets
    for (f in seq_along(enc$facets)) {
        fnm <- enc$facets[f]
        lvs <- enc$facet_levels[[f]]
        cm <- raw$facet_cov_model[[f]]
        cs <- raw$facet_cov_sandwich[[f]]
        if (nrow(cm) == length(lvs) && ncol(cm) == length(lvs))
            dimnames(cm) <- list(lvs, lvs)
        if (nrow(cs) == length(lvs) && ncol(cs) == length(lvs))
            dimnames(cs) <- list(lvs, lvs)
        cov_model[[f]] <- cm
        cov_sandwich[[f]] <- cs
        if (f <= n_base) {
            facet_rows[[f]] <- c(list(
                Facet = rep.int(fnm, length(lvs)), Level = lvs,
                Sign = rep.int(enc$facet_signs[f], length(lvs)), Estimate = raw$facet_est[[f]],
                ModelSE = raw$facet_se[[f]], RealSE = raw$facet_real_se[[f]], SandwichSE = raw$facet_joint_se[[f]]),
                .mfrm_diagnostic_columns(raw$facet_diag[[f]]),
                list(Subset = raw$facet_subset[[f]]))
        }
    }
    # All facets supply the same ordered vector columns, including single-level facets.
    facets_df <- list2DF(do.call(Map, c(list(f = c), facet_rows)))
    interactions_df <- NULL
    if (length(enc$interaction_meta) > 0L) {
        int_policy <- enc$interaction_policy %||% "strict"
        int_rows <- lapply(enc$interaction_meta, function(im) {
            f <- im$facet_idx
            est <- raw$facet_est[[f]]
            mse <- raw$facet_se[[f]]
            sse <- raw$facet_joint_se[[f]]
            fd <- raw$facet_diag[[f]]
            obs_n <- fd$obs_n
            if (identical(int_policy, "observed_cells")) {
                unobs <- obs_n <= 0L
                est[unobs] <- NA_real_
                mse[unobs] <- NA_real_
                sse[unobs] <- NA_real_
                el_status <- ifelse(unobs, "unobserved", "ready")
            } else if (identical(int_policy, "regularized")) {
                el_status <- ifelse(obs_n <= 0L, "regularized_unobserved", "regularized")
            } else {
                el_status <- ifelse(obs_n <= 0L, "unobserved", "ready")
            }
            zval <- ifelse(is.finite(mse) & mse > 0, est/mse, NA_real_)
            data.frame(Interaction = im$name, FacetA = im$facet_a, LevelA = im$levels_a, FacetB = im$facet_b,
                LevelB = im$levels_b, Estimate = est, ModelSE = mse, SandwichSE = sse, ObsCount = obs_n,
                z = zval, pValue = 2 * stats::pnorm(-abs(zval)), ElementStatus = el_status,
                stringsAsFactors = FALSE)
        })
        interactions_df <- do.call(rbind, int_rows)
        rownames(interactions_df) <- NULL
    }
    layout <- cached_audits$xi_layout %||% .mfrm_compute_xi_layout(enc)
    xi_est <- as.numeric(raw$xi_est)
    xi_info <- raw$xi_info
    xi_cov_mod <- raw$xi_cov_model
    xi_cov_sw <- raw$xi_cov_sandwich
    full_xi_names <- layout$xi_names
    if (identical(method_label, "MML") && enc$pop_mode == 1L) {
        beta_names <- if (length(enc$pop_col_names)) paste0("Pop:", enc$pop_col_names)
        full_xi_names <- c(full_xi_names, beta_names, if (!isTRUE(enc$fix_pop_sd)) "Pop:log_sd")
    }
    if (length(xi_est) == length(full_xi_names)) {
        names(xi_est) <- full_xi_names
        if (is.matrix(xi_info) && nrow(xi_info) == length(full_xi_names)) {
            dimnames(xi_info) <- list(full_xi_names, full_xi_names)
        }
        if (nrow(xi_cov_mod) == length(full_xi_names)) {
            dimnames(xi_cov_mod) <- list(full_xi_names, full_xi_names)
        }
        if (nrow(xi_cov_sw) == length(full_xi_names)) {
            dimnames(xi_cov_sw) <- list(full_xi_names, full_xi_names)
        }
    }
    explanatory_df <- NULL
    if (length(enc$explanatory_meta) > 0L) {
        exp_rows <- lapply(enc$explanatory_meta, function(em) {
            f <- em$facet_idx
            idx <- layout$facet_start[f] + seq_len(layout$facet_len[f])
            est <- unname(xi_est[idx])
            mse <- if (nrow(xi_cov_mod) >= max(idx))
                sqrt(pmax(0, diag(xi_cov_mod)[idx]))
            else rep(NA_real_, length(idx))
            sse <- if (nrow(xi_cov_sw) >= max(idx))
                sqrt(pmax(0, diag(xi_cov_sw)[idx]))
            else rep(NA_real_, length(idx))
            zval <- ifelse(is.finite(mse) & mse > 0, est/mse, NA_real_)
            data.frame(Facet = em$facet, Term = em$colnames, Estimate = est, ModelSE = mse, SandwichSE = sse,
                z = zval, pValue = 2 * stats::pnorm(-abs(zval)), stringsAsFactors = FALSE)
        })
        explanatory_df <- do.call(rbind, exp_rows)
        rownames(explanatory_df) <- NULL
    }
    K <- enc$n_cat - 1L
    n_sg <- nrow(raw$step_est)
    # Covariance rows are group-major, with all transitions of a group together.
    group <- rep(seq_len(n_sg), each = K)
    step <- rep.int(seq_len(K), n_sg)
    step_sw_se <- if (nrow(raw$step_cov_sandwich) == length(step)) {
        sqrt(pmax(0, diag(raw$step_cov_sandwich)))
    } else {
        rep(NA_real_, length(step))
    }
    steps_df <- list2DF(list(
        StepFacet = rep.int(.mfrm_step_label(enc), length(step)),
        ScaleLevel = enc$step_owners[group],
        Step = paste0("Step_", step), StepIndex = step,
        FromCategory = .mfrm_rating_values(enc)[step], ToCategory = .mfrm_rating_values(enc)[step + 1L],
        Estimate = as.numeric(t(raw$step_est)), ModelSE = as.numeric(t(raw$step_se)),
        SandwichSE = as.numeric(step_sw_se),
        Supported = step > enc$step_cat_min[group] & step <= enc$step_cat_max[group]
    ))
    if (!is.null(enc$step_design)) {
        cells <- enc$step_design$cells
        steps_df$FacetA <- names(cells)[1L]
        steps_df$LevelA <- rep(cells[[1L]], each = K)
        steps_df$FacetB <- names(cells)[2L]
        steps_df$LevelB <- rep(cells[[2L]], each = K)
    }
    step_row_nms <- paste0(steps_df$ScaleLevel, ":", steps_df$Step)
    step_cov_mod <- raw$step_cov_model
    step_cov_sw <- raw$step_cov_sandwich
    if (nrow(step_cov_mod) == length(step_row_nms))
        dimnames(step_cov_mod) <- list(step_row_nms, step_row_nms)
    if (nrow(step_cov_sw) == length(step_row_nms))
        dimnames(step_cov_sw) <- list(step_row_nms, step_row_nms)
    slopes_df <- NULL
    slope_cov_mod <- list()
    slope_cov_sw <- list()
    if (isTRUE((enc$n_slope_facets %||% 0L) > 0L) && length(raw$slope_est) == enc$n_slope_facets) {
        sl_rows <- vector("list", enc$n_slope_facets)
        for (s in seq_len(enc$n_slope_facets)) {
            fnm_s <- enc$slope_facets[s]
            f_idx_s <- enc$slope_facets0[s] + 1L
            lvs_s <- enc$facet_levels[[f_idx_s]]
            fd_s <- raw$facet_diag[[f_idx_s]]
            cm_s <- raw$slope_cov_model[[s]]
            cs_s <- raw$slope_cov_sandwich[[s]]
            if (nrow(cm_s) == length(lvs_s))
                dimnames(cm_s) <- list(lvs_s, lvs_s)
            if (nrow(cs_s) == length(lvs_s))
                dimnames(cs_s) <- list(lvs_s, lvs_s)
            slope_cov_mod[[fnm_s]] <- cm_s
            slope_cov_sw[[fnm_s]] <- cs_s
            sl_rows[[s]] <- data.frame(Facet = fnm_s, SlopeFacet = lvs_s, Level = lvs_s, LogEstimate = as.numeric(raw$log_slope_est[[s]]),
                Estimate = as.numeric(raw$slope_est[[s]]), ModelSE = as.numeric(raw$slope_se[[s]]), SandwichSE = as.numeric(raw$slope_joint_se[[s]]),
                ObsCount = as.numeric(fd_s$obs_n), Formula = enc$slope_type, stringsAsFactors = FALSE)
        }
        slopes_df <- do.call(rbind, sl_rows)
        rownames(slopes_df) <- NULL
    }
    bias_df <- NULL
    if (length(raw$local_bias$level_a) > 0L) {
        bias_df <- data.frame(LevelA_Index = raw$local_bias$level_a + 1L, LevelB_Index = raw$local_bias$level_b +
            1L, ObsCount = raw$local_bias$obs_count, ObsScore = raw$local_bias$obs_score, ExpScore = raw$local_bias$exp_score,
            BiasEstimate = raw$local_bias$bias_est, BiasSE = raw$local_bias$bias_se, tStat = raw$local_bias$t_stat,
            df = raw$local_bias$df, pValue = 2 * stats::pt(-abs(raw$local_bias$t_stat), df = raw$local_bias$df),
            stringsAsFactors = FALSE)
    }
    pop_se_mod <- as.numeric(raw$pop_se_model)
    pop_se_sw <- as.numeric(raw$pop_se_sandwich)
    pop_tbl <- NULL
    if (enc$pop_mode == 1L) {
        dX <- length(enc$pop_col_names)
        p_terms <- c(enc$pop_col_names, "SD")
        p_vals <- c(as.numeric(raw$pop_beta), raw$pop_sigma)
        se_m <- c(pop_se_mod[seq_len(dX)], raw$pop_sigma * pop_se_mod[dX + 1L])
        se_s <- c(pop_se_sw[seq_len(dX)], raw$pop_sigma * pop_se_sw[dX + 1L])
        pop_tbl <- list2DF(list(Term = p_terms, Estimate = p_vals, ModelSE = se_m, SandwichSE = se_s))
    }
    pop_list <- list(mode = if (isTRUE(enc$all_persons_anchored)) "fixed_anchors" else if (isTRUE(enc$fix_pop_sd)) "fixed_sd" else if (enc$pop_mode == 1L) "estimated" else "fixed",
        sigma = if (isTRUE(enc$all_persons_anchored)) NA_real_ else raw$pop_sigma,
        variance = if (isTRUE(enc$all_persons_anchored)) NA_real_ else raw$pop_sigma^2,
        coefficients = stats::setNames(as.numeric(raw$pop_beta), enc$pop_col_names), table = pop_tbl, eap_reliability = NA_real_)
    n_fp <- as.integer(raw$n_free_par)
    ll_val <- as.numeric(raw$loglik)
    aic_val <- if (is.finite(ll_val))
        -2 * ll_val + 2 * n_fp
    else NA_real_
    bic_n <- if (identical(method_label, "MML"))
        enc$n_person
    else enc$n_obs
    bic_val <- if (is.finite(ll_val) && bic_n > 0L)
        -2 * ll_val + log(bic_n) * n_fp
    else NA_real_
    summary_tbl <- list2DF(list(Model = enc$model, Method = method_label, N = as.integer(enc$n_obs), Persons = as.integer(enc$n_person),
        FreeParams = n_fp, LogLik = ll_val, AIC = aic_val, BIC = bic_val, Converged = isTRUE(raw$converged),
        Iterations = as.integer(raw$iterations)))
    out <- structure(list(method = method_label, model = enc$model, step_facet = enc$step_facet, score_method = score_lbl,
        converged = isTRUE(raw$converged), iterations = as.integer(raw$iterations), loglik = ll_val, aic = aic_val,
        bic = bic_val, objective = as.numeric(raw$objective), max_abs_grad = as.numeric(raw$max_abs_grad),
        n_obs = as.integer(enc$n_obs), n_person = as.integer(enc$n_person), n_free_par = n_fp, rating_min = enc$rating_min,
        rating_max = enc$rating_max, connectivity = list(connected = isTRUE(raw$connected), n_subsets = as.integer(raw$n_subsets),
            interior_categories_supported = isTRUE(raw$interior_categories_supported)), summary = summary_tbl,
        person = person_df, facets = facets_df, steps = steps_df, slopes = slopes_df, explanatory = explanatory_df,
        interactions = interactions_df, step_cumulative = raw$step_cum, alpha_obs = if (length(raw$alpha_obs) ==
            enc$n_obs) as.numeric(raw$alpha_obs) else rep(1, enc$n_obs), population = pop_list, covariance_model = cov_model,
        covariance_sandwich = cov_sandwich, step_covariance_model = step_cov_mod, step_covariance_sandwich = step_cov_sw,
        slope_covariance_model = slope_cov_mod, slope_covariance_sandwich = slope_cov_sw, xi = xi_est, xi_information = xi_info, xi_covariance_model = xi_cov_mod,
        xi_covariance_sandwich = xi_cov_sw, xi_layout = layout, local_bias = bias_df, encoding = enc, control = ctrl_list,
        error = if (!is.null(raw$error) && nzchar(raw$error)) as.character(raw$error) else NULL,
        elapsed_sec = elapsed_sec), class = "mfrm_fit")
    out$rating_levels <- enc$rating_levels
    out$schema_version <- 1L
    if (identical(method_label, "JML") && identical(enc$model, "GPCM")) {
        out$summary$StructuralCovariance <- if (ctrl_list$facet_l2_pen == 0 && (ctrl_list$interaction_l2_pen %||% 0) == 0 && ctrl_list$slope_l2_pen == 0)
            "joint_observed" else "conditional_on_abilities"
    }
    if (.mfrm_ordinary_jml(out)) {
        out$summary$CalibrationRows <- if (is.null(out$error)) sum(.mfrm_jml_calibration_rows(out)) else NA_integer_
        out$summary$FitDiagnosticRows <- raw$fit_diagnostic_rows
    }
    out$package_version <- as.character(getNamespaceVersion("mfrmr"))
    out$population$fixed_assumption <- .mfrm_fixed_population(out)
    # Each score column needs its own audit. Only the quadrature order may change.
    out <- .mfrm_refresh_steps(out, if (refinement) cached_audits$step_support)
    # The reported and free scales differ (e.g. Pop:SD and Pop:log_sd).
    .mfrm_all_coefficients(out)
    out$boundary_audit <- if (!is.null(cached_audits) && !is.null(cached_audits$boundary_audit)) {
        cached_audits$boundary_audit
    } else {
        .mfrm_structural_boundary(out)
    }
    out$boundary_audit$near_boundary <- .mfrm_near_boundary_elements(out)
    if (identical(method_label, "MML")) {
        out["population_location_rank"] <- list(
            if (!is.null(cached_audits) && "population_location_rank" %in% names(cached_audits)) {
                cached_audits$population_location_rank
            } else {
                .mfrm_population_location_rank(enc, exclude_interactions = isTRUE(ctrl_list$interaction_l2_pen > 0))
            }
        )
    }
    out$conditional_location_rank <- if (!is.null(cached_audits) && !is.null(cached_audits$conditional_location_rank)) {
        cached_audits$conditional_location_rank
    } else {
        .mfrm_conditional_location_rank(out)
    }
    if (identical(method_label, "MML"))
        out$population <- c(out$population, .mfrm_zero_sd_loglik(out))
    out$readiness <- .mfrm_readiness(out)
    out$local_readiness <- out$readiness$local
    if (!is.null(out$local_readiness$facets) && nrow(out$local_readiness$facets) == nrow(out$facets)) {
        out$facets$ElementStatus <- out$local_readiness$facets$ElementStatus
        out$facets$ComponentId <- out$local_readiness$facets$ComponentId
    }
    if (!is.null(out$local_readiness$persons) && nrow(out$local_readiness$persons) == nrow(out$person)) {
        out$person$ComponentId <- out$local_readiness$persons$ComponentId
    }
    if (NROW(out$explanatory)) out$explanatory <- .mfrm_checked_terms(out$explanatory, out, out$readiness)
    if (NROW(out$interactions)) out$interactions <- .mfrm_checked_interactions(out, out$readiness)
    if (!is.null(enc$step_design)) {
        out$step_formula <- enc$step_formula
        out$step_calibration <- .mfrm_step_calibration(enc, raw, keep_covariance = FALSE, fit = out)
        out$person$StepCalibrationStatus <- out$step_calibration$status
    }
    if (!is.null(bias_df)) {
        a <- ctrl_list$bias_facet_a + 1L
        b <- ctrl_list$bias_facet_b + 1L
        bias_df$FacetA <- enc$facets[a]
        bias_df$LevelA <- enc$facet_levels[[a]][bias_df$LevelA_Index]
        bias_df$FacetB <- enc$facets[b]
        bias_df$LevelB <- enc$facet_levels[[b]][bias_df$LevelB_Index]
        bias_df$TargetSign <- enc$facet_signs[a]
        bias_df$PositiveDirection <- .mfrm_bias_direction(bias_df$TargetSign)
        bias_df$ObsExpAvg <- (bias_df$ObsScore - bias_df$ExpScore) / bias_df$ObsCount
        out$local_bias <- .mfrm_local_results(cbind(bias_df, .mfrm_local_cell_details(raw$local_bias, out)),
            out$readiness, "BiasEstimate", "BiasSE", c("BiasSE", "tStat", "pValue"))
    }
    out$summary$InferenceReady <- out$readiness$ready
    out$summary$InferenceStatus <- out$readiness$status
    support <- .mfrm_score_support(out)
    if (!is.null(support)) {
        out$person$FairM[support$blocked] <- NA_real_
        out$person$FairZ[support$location] <- NA_real_
    }
    out$person$FairM <- .mfrm_restore_midpoint(out$person$FairM, .mfrm_fair_midpoint(out))
    out <- .mfrm_mask_gmfrm_fair(out)
    if (refinement) return(out)
    if (isTRUE(out$boundary_audit$detected))
        warning("No finite structural ", method_label, " estimate. ",
            .mfrm_conditional_count_note(out$readiness),
            .mfrm_review_action("structural_likelihood_boundary", out$interactions, out$local_readiness),
            " More iterations cannot resolve separation. See ?mfrmr_messages.",
            if (length(.mfrm_unused_step_note(out))) paste0(" ", paste(.mfrm_unused_step_note(out), collapse = " ")),
            call. = FALSE)
    else if (isTRUE(out$step_support_audit$step_rank_deficient))
        warning("One or more rating categories within a step ladder have zero observed counts. Affected step thresholds are withheld. ",
            .mfrm_review_action("unobserved_step_category"), " See ?mfrmr_messages.",
            call. = FALSE)
    out
}

.mfrm_warn_near_boundary <- function(fit) {
    nb <- fit$boundary_audit$near_boundary %||% .mfrm_near_boundary_elements(fit)
    if (is.data.frame(nb) && nrow(nb) > 0L) {
        nb_desc <- paste(sprintf("%s:%s (%d/%d %s)", nb$Facet, nb$Level, nb$ExtremeCount, nb$ObsCount, nb$Endpoint),
                         collapse = ", ")
        warning("Near-boundary extreme score concentration detected for ", nb_desc,
            ". Although not fully separated, extreme estimates can distort the sum-to-zero origin, Fair(M), and pass rates. ",
            "Verify these ratings and consider sensitivity analysis.", call. = FALSE)
    }
    invisible(nb)
}


# Estimator used by fit_mfrm(); result layout is independent of estimation method.
# A complete conditional likelihood has no ability prior. Joint fits
# report the person parameter estimated in the joint objective.
.mfrm_check_person_score <- function(method, score) {
  if (method == "CML" && score == "EAP")
    stop("CML has no ability prior for EAP. Set `person_score` to 'auto' or 'WLE'.", call. = FALSE)
  if (method %in% c("JML", "JML_jeffreys") && score != "auto")
    stop(method, " reports joint estimates. Use `person_score = 'auto'`.", call. = FALSE)
}

# Use the same penalties and scoring flags for single and batch estimation.
.mfrm_solver_control <- function(method_code, maxit, reltol, quad_points, mml_integration,
                                 xtreme, whexact, facets_compat, person_score, bf_pair,
                                 facet_shrinkage, facet_prior_sd, slope_prior_sd,
                                 interaction_policy, interaction_prior_sd, has_interactions) {
  precision <- function(sd) {
    x <- if (is.null(sd)) 2 else as.numeric(sd)[1L]
    if (is.finite(x) && x > 0) 1 / (x * x) else 0
  }
  regularize <- identical(interaction_policy, "regularized") && has_interactions
  list(
    method_code = as.integer(method_code),
    maxit = as.integer(maxit),
    reltol = as.double(reltol),
    quad_points = as.integer(quad_points),
    adaptive_quad = identical(mml_integration, "adaptive"),
    xtreme = as.double(xtreme),
    whexact = .mfrm_validate_whexact(whexact),
    facets_compat = isTRUE(facets_compat),
    compute_diagnostics = TRUE,
    compute_wle = TRUE,
    wle_primary = identical(person_score, "WLE"),
    bias_facet_a = as.integer(bf_pair[1L]),
    bias_facet_b = as.integer(bf_pair[2L]),
    facet_l2_pen = if (identical(facet_shrinkage, "laplace")) precision(facet_prior_sd) else 0,
    interaction_l2_pen = if (regularize) precision(interaction_prior_sd) else 0,
    interaction_policy = interaction_policy,
    slope_l2_pen = if (is.null(slope_prior_sd)) 0 else precision(slope_prior_sd)
  )
}

.mfrm_estimate <- function(data,
                          person,
                          facets,
                          score,
                          model = c("RSM", "PCM", "GPCM"),
                          method = c("MML", "JML", "JMLE", "JML_jeffreys", "CML"),
                          step_facet = NULL,
                          slope_facet = NULL,
                          slope_reference = NULL,
                          slope_type = c("full_predictor", "ability_only"),
                          gpcm_mml_identification = c("free_population", "fixed_standard_normal", "unconstrained_slopes"),
                          gpcm_scale_unit = c("auto", "constraints"),
                          person_score = c("auto", "EAP", "WLE"),
                          rating_min = NULL,
                          rating_max = NULL,
                          weight = NULL,
                          anchors = NULL,
                          group_anchors = NULL,
                          dummy_facets = NULL,
                          noncenter_facet = "Person",
                          positive_facets = NULL,
                          centering_scope = c("auto", "remainder", "facet"),
                          population_formula = NULL,
                          person_data = NULL,
                          person_id = NULL,
                          population_sd = NULL,
                          step_constraints = NULL,
                          category_support = NULL,
                          category_policy = NULL,
                          facet_formulas = NULL,
                          facet_data = NULL,
                          facet_interactions = NULL,
                          interaction_policy = "strict",
                          facet_shrinkage = c("none", "empirical_bayes", "laplace"),
                          facet_prior_sd = NULL,
                          interaction_prior_sd = NULL,
                          slope_prior_sd = NULL,
                          quad_points = 31L,
                          mml_integration = c("fixed", "adaptive", "auto"),
                          xtreme = 0.0,
                          jml_penalty = c("none", "jeffreys"),
                          whexact = FALSE,
                          facets_compat = FALSE,
                          bias_facets = NULL,
                          warn_connectivity = TRUE,
                          maxit = 400L,
                          reltol = 1e-9, on_unmatched_anchor = "error", repeated_ratings = "review", missing_codes = NULL,
                          max_categories = 50L,
                          step_formula = NULL, .encoded = NULL, rating_levels = NULL, .rater = NULL) {
  t0 <- proc.time()[[3L]]
  model <- .mfrm_model_code(model)
  method_in <- method[1L]
  jml_penalty <- match.arg(jml_penalty)
  if (method_in %in% c("JML", "JMLE") && identical(jml_penalty, "jeffreys")) {
    method_in <- "JML_jeffreys"
  }
  if (identical(method_in, "JMLE")) method_in <- "JML"
  fc <- .mfrm_resolve_facets_compat(
    method = method_in,
    facets_compat = facets_compat,
    xtreme = xtreme,
    whexact = whexact,
    xtreme_supplied = !missing(xtreme),
    whexact_supplied = !missing(whexact),
    jml_penalty = jml_penalty
  )
  facets_compat <- fc$facets_compat
  xtreme <- fc$xtreme
  whexact <- fc$whexact
  .mfrm_validate_numerics(quad_points, maxit, reltol, slope_prior_sd, facet_prior_sd, xtreme)
  max_categories <- .mfrm_validate_max_categories(max_categories)
  interaction_policy <- match.arg(interaction_policy %||% "strict", c("strict", "observed_cells", "regularized"))
  if (!is.null(interaction_prior_sd)) {
    if (!is.numeric(interaction_prior_sd) || is.complex(interaction_prior_sd) ||
        !is.null(dim(interaction_prior_sd)) || length(interaction_prior_sd) != 1L ||
        !is.finite(interaction_prior_sd) || interaction_prior_sd <= 0) {
      stop("`interaction_prior_sd` must be NULL or a finite positive scalar.", call. = FALSE)
    }
    if (!identical(interaction_policy, "regularized")) {
      stop("`interaction_prior_sd` requires `spec = list(interaction_policy = 'regularized')`.", call. = FALSE)
    }
  }
  if (identical(interaction_policy, "regularized") && method_in %in% c("CML", "JML_jeffreys")) {
    stop("`interaction_policy = 'regularized'` is supported for `MML` and `JML` (use `interaction_policy = 'observed_cells'` for `CML` or `JML_jeffreys`).",
         call. = FALSE)
  }
  person_score <- match.arg(person_score)
  .mfrm_check_person_score(method_in, person_score)
  if (jml_penalty != "none" && method_in != "JML_jeffreys")
    stop("`jml_penalty` is only available for JML.", call. = FALSE)
  centering_scope <- match.arg(centering_scope)
  mml_integration <- match.arg(mml_integration)
  slope_type <- match.arg(slope_type)
  gpcm_mml_identification <- match.arg(gpcm_mml_identification)
  gpcm_scale_unit <- match.arg(gpcm_scale_unit)
  facet_shrinkage <- match.arg(facet_shrinkage)
  .mfrm_validate_estimation_options(model, method_in, mml_integration, facet_shrinkage, slope_prior_sd,
                                    slope_facet, slope_reference, slope_type,
                                    population_formula, person_data, person_id, population_sd)

  method_code <- switch(
    method_in,
    JML = 0L,
    JML_jeffreys = 1L,
    MML = 2L,
    CML = 3L
  )

  enc <- if (!is.null(.encoded)) .encoded else .mfrm_encode_dataset(
    data = data, person = person, facets = facets, score = score,
    model = model, step_facet = step_facet,
    slope_facet = slope_facet, slope_reference = slope_reference,
    slope_type = slope_type, gpcm_mml_identification = gpcm_mml_identification,
    gpcm_scale_unit = gpcm_scale_unit,
    method_in = method_in,
    rating_min = rating_min, rating_max = rating_max, weight = weight,
    anchors = anchors, group_anchors = group_anchors, on_unmatched_anchor = on_unmatched_anchor, repeated_ratings = repeated_ratings, missing_codes = missing_codes, dummy_facets = dummy_facets,
    noncenter_facet = noncenter_facet, positive_facets = positive_facets,
    centering_scope = centering_scope,
    population_formula = population_formula, person_data = person_data,
    person_id = person_id, population_sd = population_sd,
    step_constraints = step_constraints,
    category_support = category_support,
    category_policy = category_policy,
    facet_formulas = facet_formulas,
    facet_data = facet_data,
    facet_interactions = facet_interactions,
    interaction_policy = interaction_policy,
    max_categories = max_categories,
    step_formula = step_formula, rating_levels = rating_levels
  )

  if (is.null(.encoded) && !is.null(step_formula)) {
    enc <- .mfrm_apply_step_design(enc, step_formula, step_facet)
  }

  # L3 Safety Gate 1: MML population + facet separation non-existence audit
  if (identical(method_in, "MML") && !is.null(population_formula)) {
    .mfrm_check_mml_population_boundary(enc)
  }

  # L3 Safety Gate 2: Connectivity, multi-facet collinearity rank, & unused endpoint warning
  # The solver always checks connectivity. Only a pre-fit warning needs it twice.
  if (isTRUE(warn_connectivity)) {
    conn_pre <- mfrm_cpp_fast_connectivity_spec(enc)
    .mfrm_emit_connectivity_warning(conn_pre, warn_connectivity = TRUE)
    if (isTRUE(conn_pre$connected)) {
      .mfrm_check_design_rank(enc, warn_connectivity = TRUE)
      .mfrm_warn_rater_linkage(enc, .rater)
    }
    if (identical(model, "GPCM") && is.null(category_support)) {
      obs_cats <- unique(enc$score0)
      if (!(0L %in% obs_cats) || !((enc$n_cat - 1L) %in% obs_cats)) {
        warning(
          "One or more extreme rubric categories have zero observed counts in GPCM; unpenalized step/location parameters at unused endpoints may diverge without `category_support` or `step_constraints`.",
          call. = FALSE
        )
      }
    }
  }

  bf_pair <- .mfrm_validate_bias_facets(bias_facets, enc$base_facets)
  ctrl_list <- .mfrm_solver_control(
    method_code, maxit, reltol, quad_points, mml_integration, xtreme, whexact,
    facets_compat, person_score, bf_pair, facet_shrinkage, facet_prior_sd, slope_prior_sd,
    interaction_policy, interaction_prior_sd, length(enc$interaction_meta) > 0L
  )

  raw <- mfrm_cpp_fast_fit_spec(enc, ctrl_list)
  out <- .mfrm_format_result(enc, raw, method_in, person_score, xtreme, ctrl_list, proc.time()[[3L]] - t0)
  out <- if (identical(mml_integration, "auto")) .mfrm_refine_quadrature(out) else
    .mfrm_check_manual_person_quadrature(out)
  if (identical(facet_shrinkage, "empirical_bayes")) {
    out <- .mfrm_activate_eb_facets(out, facet_prior_sd = facet_prior_sd)
  }
  .mfrm_warn_fixed_population(out$population$fixed_assumption)
  .mfrm_warn_near_boundary(out)
  state <- .mfrm_joint_wald(out, out$readiness)
  if (!is.null(state) && state != "regular") .mfrm_warn_joint(state)
  .mfrm_check_facet_sandwich(out)
}

# Reuse the original constraints and restart automatic integration at its original order.
.mfrm_refit_encoded <- function(fit, e) {
  ctrl <- fit$control
  ctrl$warm_init <- NULL
  auto <- !is.null(fit$quadrature_check$initial_order)
  if (auto) {
    ctrl$quad_points <- fit$quadrature_check$initial_order
    ctrl$adaptive_quad <- FALSE
  }
  raw <- mfrm_cpp_fast_fit_spec(e, ctrl)
  if (length(raw$error) && nzchar(raw$error)) stop(raw$error, call. = FALSE)
  reduced <- .mfrm_format_result(e, raw, fit$method, fit$score_method, ctrl$xtreme, ctrl)
  if (auto) .mfrm_refine_quadrature(reduced) else .mfrm_check_manual_person_quadrature(reduced)
}

.mfrm_activate_eb_facets <- function(out, facet_prior_sd = NULL) {
  if (!is.null(out$error) && nzchar(out$error)) return(out)
  out <- .mfrm_apply_eb_shrinkage(out, facet_prior_sd = facet_prior_sd)
  out$shrinkage <- "empirical_bayes"
  out
}

# Internal helper retained for WLE scoring on any fit object

#' Fit the same rating model to multiple samples
#'
#' How often can you draw inferences across repeated samples? Give one
#' score column per sample for a shared assignment or a list of data frames
#' for different assignments. With `return_fits = FALSE`, check
#' `InferenceReady` and `Reason` alongside `Converged` for every attempt.
#' In MML, an endpoint total can remove the only informative link between
#' panels. Check each column even when the assignment is identical.
#'
#' The numerical fits can run on multiple native C++ workers. R callbacks
#' receive results in input order.
#'
#' @param data Either a `list` of `data.frame`s (heterogeneous designs) OR a
#'   single template `data.frame` when `score_matrix` is supplied.
#' @param person Single character string naming the person column.
#' @param facets Character vector of non-person facet column names.
#' @param score Single character string naming the score column in `data`.
#' @param score_matrix Optional integer/numeric matrix (`nrow(data) x R`) of
#'   replicated scores. Missing scores are omitted per column. The common rubric
#'   spans retained ratings in columns that pass input checks and the declared
#'   category support unless explicit bounds are supplied.
#' @param missing_codes Missing-code policy as in [fit_mfrm()], applied before row selection.
#' @param model `"RSM"`, `"PCM"`, or `"GPCM"` (`"GMFRM"` is an alias).
#' @param method `"MML"`, `"JML"`, `"JML_jeffreys"`, or `"CML"`.
#' @param step_facet Facet owning thresholds for PCM or GMFRM. Omit for RSM.
#' @param person_score `"auto"`, `"EAP"`, or `"WLE"`.
#' @param rating_min,rating_max Declared integer rubric bounds.
#' @param dummy_facets Optional dummy facets fixed at 0.
#' @param population_formula Optional latent-regression formula for `MML`.
#' @param person_data Optional `person_data` (or `list` of `person_data` matching `data`).
#' @param step_constraints Optional step-constraint declarations.
#' @param category_support Optional per-level category support bounds.
#' @param facet_formulas,facet_data Optional explanatory facet covariate models.
#' @param quad_points Quadrature points for `MML` (default `31L`).
#' @param mml_integration `"auto"` (MML default), `"fixed"`, or `"adaptive"`. See [fit_mfrm()] for automatic refinement and the person-level checks at a manually selected order.
#' @param xtreme JML adjustment in weighted total-score units. The default
#'   `0` leaves unanchored extreme totals without finite measures or Fair
#'   averages. See [fit_mfrm()] for the effect on calibration.
#' @param whexact Add the Wilson-Hilferty q/3 term to plug-in ZSTD (default `FALSE`).
#' @param bias_facets Optional target and context facet names for local bias. Each returned fit identifies both elements, the target direction and the individual t interval.
#' @param maxit Maximum iterations (default `400L`).
#' @param reltol Convergence tolerance (default `1e-9`).
#' @param threads Integer number of C++ worker threads (default `1L` for CRAN
#'   safety; pass e.g. `parallel::detectCores()` for multi-core batch benchmarks).
#' @param return_fits Keep fits by default. Choose `FALSE` without `FUN` for
#'   a compact summary by replicate.
#' @param FUN An optional R function called for every fit or failure record.
#' @param replicate_id Unique replicate IDs in input order. Named person
#'   tables are aligned by ID before fitting.
#' @param on_error Choose `"record"` to retain individual encoding and
#'   callback errors in the status table.
#' @details The same rubric and anchor checks apply as in [fit_mfrm()]. CML
#'   requires unit observation weights on retained ratings and rejects Laplace
#'   facet regularization. Its conditional likelihood boundary check controls
#'   inference readiness in both output forms. Empirical Bayes shrinkage is
#'   applied after quadrature refinement.
#' @return A list of `mfrm_fit` objects (with attribute `"elapsed_sec"`) or
#'   a replicate summary with retained, omitted and repeated counts and a
#'   per-replicate `row_events` attribute.
#' @export
mfrm_batch_fit <- function(data,
                           person,
                           facets,
                           score = "score",
                           score_matrix = NULL,
                           model = c("RSM", "PCM", "GPCM"),
                           method = c("MML", "JML", "JML_jeffreys", "CML"),
                           step_facet = NULL,
                           slope_facet = NULL,
                           slope_reference = NULL,
                           slope_type = c("full_predictor", "ability_only"),
                           gpcm_mml_identification = c("free_population", "fixed_standard_normal", "unconstrained_slopes"),
                           gpcm_scale_unit = c("auto", "constraints"),
                           person_score = c("auto", "EAP", "WLE"),
                           rating_min = NULL,
                           rating_max = NULL,
                           anchors = NULL,
                           group_anchors = NULL,
                           dummy_facets = NULL,
                           population_formula = NULL,
                           person_data = NULL,
                           step_constraints = NULL,
                           category_support = NULL,
                           facet_formulas = NULL,
                           facet_data = NULL,
                           slope_prior_sd = NULL,
                           quad_points = 31L,
                           mml_integration = c("auto", "fixed", "adaptive"),
                           xtreme = 0.0,
                           whexact = FALSE,
                           facets_compat = FALSE,
                           bias_facets = NULL,
                           maxit = 400L,
                           reltol = 1e-9,
                           threads = 1L,
                           return_fits = TRUE,
                           weight = NULL,
                           noncenter_facet = "Person",
                           positive_facets = NULL,
                           centering_scope = c("auto", "remainder", "facet"),
                           person_id = NULL,
                           population_sd = NULL,
                           facet_interactions = NULL,
                           interaction_policy = "strict",
                           interaction_prior_sd = NULL,
                           facet_shrinkage = c("none", "empirical_bayes", "laplace"),
                           facet_prior_sd = NULL, on_unmatched_anchor = "error", repeated_ratings = "review", missing_codes = NULL,
                           FUN = NULL, replicate_id = NULL, on_error = c("stop", "record"),
                           rating_levels = NULL) {
  t0 <- proc.time()[[3L]]
  model <- .mfrm_model_code(model)
  method <- match.arg(method[1L], c("MML", "JML", "JML_jeffreys", "CML"))
  fc <- .mfrm_resolve_facets_compat(
    method = method,
    facets_compat = facets_compat,
    xtreme = xtreme,
    whexact = whexact,
    xtreme_supplied = !missing(xtreme),
    whexact_supplied = !missing(whexact)
  )
  facets_compat <- fc$facets_compat
  xtreme <- fc$xtreme
  whexact <- fc$whexact
  .mfrm_validate_numerics(quad_points, maxit, reltol, slope_prior_sd, facet_prior_sd, xtreme)
  interaction_policy <- match.arg(interaction_policy %||% "strict", c("strict", "observed_cells", "regularized"))
  if (!is.null(interaction_prior_sd)) {
    if (!is.numeric(interaction_prior_sd) || is.complex(interaction_prior_sd) ||
        !is.null(dim(interaction_prior_sd)) || length(interaction_prior_sd) != 1L ||
        !is.finite(interaction_prior_sd) || interaction_prior_sd <= 0) {
      stop("`interaction_prior_sd` must be NULL or a finite positive scalar.", call. = FALSE)
    }
    if (!identical(interaction_policy, "regularized")) {
      stop("`interaction_prior_sd` requires `interaction_policy = 'regularized'`.", call. = FALSE)
    }
  }
  if (identical(interaction_policy, "regularized") && method %in% c("CML", "JML_jeffreys")) {
    stop("`interaction_policy = 'regularized'` is supported for `MML` and `JML` (use `interaction_policy = 'observed_cells'` for `CML` or `JML_jeffreys`).",
         call. = FALSE)
  }
  person_score <- match.arg(person_score)
  .mfrm_check_person_score(method, person_score)
  centering_scope <- match.arg(centering_scope)
  facet_shrinkage <- match.arg(facet_shrinkage)
  if (missing(mml_integration) && method != "MML") mml_integration <- "fixed"
  mml_integration <- match.arg(mml_integration)
  slope_type <- match.arg(slope_type)
  .mfrm_validate_estimation_options(model, method, mml_integration, facet_shrinkage, slope_prior_sd,
                                    slope_facet, slope_reference, slope_type,
                                    population_formula, person_data, person_id, population_sd)
  gpcm_mml_identification <- match.arg(gpcm_mml_identification)
  gpcm_scale_unit <- match.arg(gpcm_scale_unit)
  threads <- .mfrm_threads(threads)

  if (!is.character(person) || is.object(person) || length(person) != 1L || is.na(person) || !nzchar(trimws(person))) {
    stop("`person` must be a single column name.", call. = FALSE)
  }
  if (!is.character(facets) || is.object(facets) || length(facets) < 1L || anyNA(facets) ||
      any(!nzchar(trimws(facets))) || anyDuplicated(facets) || person %in% facets) {
    stop("`facets` must be a non-empty character vector of distinct non-person facet column names.", call. = FALSE)
  }
  rating_levels <- .mfrm_rating_scale(rating_levels, rating_min, rating_max, missing_codes)
  .mfrm_validate_category_support_df(.mfrm_code_endpoints(category_support, c("Min", "Max"), rating_levels))
  owner <- .mfrm_step_owner(model, step_facet, facets, slope_facet)
  method_code <- switch(method, JML = 0L, JML_jeffreys = 1L, MML = 2L, CML = 3L)
  bf_pair <- .mfrm_validate_bias_facets(bias_facets, facets)
  ctrl_list <- .mfrm_solver_control(
    method_code, maxit, reltol, quad_points, mml_integration, xtreme, whexact,
    facets_compat, person_score, bf_pair, facet_shrinkage, facet_prior_sd, slope_prior_sd,
    interaction_policy, interaction_prior_sd, length(facet_interactions) > 0L
  )

  record <- match.arg(on_error) == "record"
  user_rmin_declared <- !is.null(rating_min)
  user_rmax_declared <- !is.null(rating_max)
  support_errors <- NULL
  infer_shared <- is.null(rating_levels) && record && !is.null(score_matrix) && (is.null(rating_min) || is.null(rating_max))
  if (is.null(score_matrix) && (!is.list(data) || is.data.frame(data) || !length(data)))
    stop("`data` must be a nonempty list of data.frames (or a template data.frame with `score_matrix`).", call. = FALSE)
  keys <- if (is.null(score_matrix)) {
    .mfrm_batch_keys(length(data), names(data), replicate_id, FUN, return_fits, person_data)
  }
  if (!is.null(score_matrix)) {
    if (!is.data.frame(data)) {
      stop("When `score_matrix` is supplied, `data` must be a single template data.frame.", call. = FALSE)
    }
    # as.matrix() can discard the original storage class before validation.
    classed <- if (is.data.frame(score_matrix)) any(vapply(score_matrix, is.object, logical(1))) else is.object(score_matrix)
    if (classed)
      stop("`score_matrix` must contain plain numeric ratings without date, time or encoded integer classes.", call. = FALSE)
    score_matrix <- as.matrix(score_matrix)
    if (nrow(score_matrix) != nrow(data)) {
      stop("`nrow(score_matrix)` must equal `nrow(data)`.", call. = FALSE)
    }
    if (ncol(score_matrix) == 0L || !is.numeric(score_matrix) || is.complex(score_matrix))
      stop("`score_matrix` must contain at least one column of finite integer-valued ratings or NA.", call. = FALSE)
    .mfrm_batch_design(data, score_matrix, rating_min, rating_max)
    keys <- .mfrm_batch_keys(ncol(score_matrix), colnames(score_matrix), replicate_id, FUN, return_fits, person_data)
  }
  if (!is.null(score_matrix) && is.null(rating_levels)) {
    tmp_df <- data
    tmp_df[[score]] <- score_matrix[, 1L]
    design <- .mfrm_recode_fit_input(tmp_df, person, facets, score, missing_codes)
    design[[score]] <- 0
    # Score omissions can differ by column. ID and weight omissions are shared.
    if (length(setdiff(c(person, facets, weight), names(design))))
      stop("Missing design column(s): ", paste(setdiff(c(person, facets, weight), names(design)), collapse = ", "), call. = FALSE)
    design_rows <- .mfrm_rating_rows(design, person, facets, score, weight)
    if (!any(design_rows)) stop("No complete finite rating rows remain.", call. = FALSE)
    ratings <- score_matrix
    if (!is.null(missing_codes) && !isFALSE(missing_codes)) {
      values <- .mfrm_recode_fit_input(data.frame(value = as.vector(ratings)),
                                      character(), character(), "value", missing_codes)
      ratings[] <- values$value
    }
    invalid <- is.nan(ratings) | is.infinite(ratings) |
      (!is.na(ratings) & (abs(ratings - round(ratings)) > 1e-8 | abs(ratings) > .Machine$integer.max))
    bad <- colSums(invalid) > 0L
    if (!record && any(bad))
      stop("`score_matrix` must contain finite integer-valued ratings or NA.", call. = FALSE)
    eligible_scores <- if (all(design_rows)) ratings else ratings[design_rows, , drop = FALSE]
    empty <- colSums(!is.na(eligible_scores)) == 0L
    if (!record && any(empty))
      stop("No complete finite rating rows remain in a score_matrix replicate.", call. = FALSE)
    if (record) {
      if (!is.null(rating_min)) bad <- bad | colSums(round(eligible_scores) < rating_min, na.rm = TRUE) > 0L
      if (!is.null(rating_max)) bad <- bad | colSums(round(eligible_scores) > rating_max, na.rm = TRUE) > 0L
      if (!is.null(category_support)) {
        support_errors <- .mfrm_batch_support_errors(eligible_scores, design, design_rows,
                                                      owner, category_support)
        bad <- bad | !is.na(support_errors)
      }
    }
    valid <- !(bad | empty)
    declared_min <- rating_min
    declared_max <- rating_max
    bounds <- function(use) {
      pooled <- if (all(use)) eligible_scores else eligible_scores[, use, drop = FALSE]
      c(if (is.null(declared_min)) min(round(pooled), as.double(category_support$Min), na.rm = TRUE) else declared_min,
        if (is.null(declared_max)) max(round(pooled), as.double(category_support$Max), na.rm = TRUE) else declared_max)
    }
    if (any(valid) && (is.null(rating_min) || is.null(rating_max))) {
      limits <- bounds(valid)
      # A single stray grade can make every column fail on the pooled scale.
      # The smallest gap tested by .mfrm_check_category_span() is five.
      if (infer_shared && diff(limits) >= 5) {
        span_errors <- .mfrm_batch_span_errors(eligible_scores, design, design_rows, valid,
                                                owner, category_support, rating_min, rating_max)
        if (is.null(support_errors)) support_errors <- span_errors
        else support_errors[valid] <- span_errors[valid]
        valid <- valid & is.na(span_errors)
        if (any(valid)) limits <- bounds(valid)
      }
      if (any(valid)) {
        rating_min <- limits[1L]
        rating_max <- limits[2L]
      }
    }
  }
  if (!is.null(score_matrix) && (!is.null(rating_levels) || anyNA(ratings) || keys$individual || record)) {
    # Encode each column on the original scale, preserving missing codes and row events.
    template <- data
    data <- lapply(seq_len(ncol(score_matrix)), function(i) {
      d <- template
      d[[score]] <- score_matrix[, i]
      d
    })
    score_matrix <- NULL
  }

  if (!is.null(score_matrix)) {
    enc <- .mfrm_encode_dataset(
      data = tmp_df, person = person, facets = facets, score = score,
      model = model, step_facet = step_facet,
      slope_facet = slope_facet, slope_reference = slope_reference,
      slope_type = slope_type, gpcm_mml_identification = gpcm_mml_identification,
    gpcm_scale_unit = gpcm_scale_unit,
      method_in = method,
      rating_min = rating_min, rating_max = rating_max, weight = weight,
      rating_min_declared = user_rmin_declared, rating_max_declared = user_rmax_declared,
      anchors = anchors, group_anchors = group_anchors, on_unmatched_anchor = on_unmatched_anchor, repeated_ratings = repeated_ratings, missing_codes = missing_codes,
      dummy_facets = dummy_facets, noncenter_facet = noncenter_facet,
      positive_facets = positive_facets, centering_scope = centering_scope,
      population_formula = population_formula, person_data = person_data,
      person_id = person_id, population_sd = population_sd,
      step_constraints = step_constraints, category_support = category_support,
      facet_formulas = facet_formulas, facet_data = facet_data,
      facet_interactions = facet_interactions, interaction_policy = interaction_policy
    )
    score_offset <- round(eligible_scores) - enc$rating_min
    if (any(score_offset < enc$step_cat_min[enc$step_group0 + 1L] |
            score_offset > enc$step_cat_max[enc$step_group0 + 1L])) {
      stop("Scores in `score_matrix` fall outside the rubric bounds or declared `category_support`.", call. = FALSE)
    }
    smat0 <- matrix(as.integer(score_offset), nrow = enc$n_obs, ncol = ncol(score_matrix))
    for (i in seq_len(ncol(smat0))[-1L]) {
      .mfrm_check_category_span(
        eligible_scores[, i], enc$rating_min, enc$rating_max,
        rmin_declared = user_rmin_declared, rmax_declared = user_rmax_declared,
        input_rows = enc$retained_rows, missing_codes = missing_codes,
        mode = "error", caller = "mfrm_batch_fit()"
      )
      .mfrm_warn_score_gap(eligible_scores[, i], enc$retained_rows)
    }
    pre_errors <- rep(NA_character_, ncol(smat0))
    if (method == "MML" && !is.null(population_formula)) {
      audit_enc <- enc
      for (i in seq_len(ncol(smat0))) {
        audit_enc$score0 <- smat0[, i]
        chk <- tryCatch(.mfrm_check_mml_population_boundary(audit_enc), error = conditionMessage)
        if (is.character(chk) && nzchar(chk)) pre_errors[i] <- chk
      }
    }
    shared_audits <- list(xi_layout = .mfrm_compute_xi_layout(enc))
    cml_cache <- if (identical(method, "CML"))
      .mfrm_cml_design_cache(enc, shared_audits$xi_layout)
    else NULL
    if (enc$model %in% c("RSM", "PCM")) {
      if (identical(method, "MML")) {
        # Population design is common, but informative links can change
        # with each score column. Check them after the individual fit.
        shared_audits["population_location_rank"] <- list(.mfrm_population_location_rank(
          enc, exclude_interactions = isTRUE(ctrl_list$interaction_l2_pen > 0)))
      } else if (!identical(method, "CML")) {
        shared_audits$conditional_location_rank <- .mfrm_conditional_location_rank(
          list(encoding = enc, alpha_obs = rep(1, enc$n_obs), method = method, control = ctrl_list)
        )
      }
    }
    fit_block <- function(index) {
      ctrl_run <- ctrl_list
      if (any(!is.na(pre_errors[index])))
        ctrl_run$pre_errors <- pre_errors[index]
      scores <- if (length(index) == ncol(smat0)) smat0 else smat0[, index, drop = FALSE]
      raw <- mfrm_cpp_fast_batch_shared_design(enc, scores, ctrl_run, threads)
      elapsed <- proc.time()[[3L]] - t0
      lapply(seq_along(index), function(j) {
        i <- index[j]
        replicate_enc <- enc
        replicate_enc$score0 <- scores[, j]
        replicate_enc$retained_data[[score]] <- score_matrix[enc$retained_rows, i]
        if (!is.null(cml_cache)) replicate_enc$cml_cache <- cml_cache
        res <- .mfrm_format_result(replicate_enc, raw[[j]], method, person_score,
                                   xtreme, ctrl_list, elapsed / length(index),
                                   cached_audits = shared_audits)
        res$encoding$cml_cache <- NULL
        res
      })
    }
    return(.mfrm_finish_batch(fit_block, ncol(smat0), mml_integration, return_fits, t0, facet_shrinkage, facet_prior_sd,
                              threads, keys$id, FUN, record))
  }

  .mfrm_batch_design(NULL, NULL, rating_min, rating_max)
  if (record) {
    required <- c(person, facets, score, weight)
    missing <- unique(unlist(lapply(data, function(d) setdiff(required, names(d)))))
    if (length(missing)) stop("Missing batch design column(s): ", paste(missing, collapse = ", "), call. = FALSE)
  }
  encode <- function(i) {
    if (!is.null(support_errors) && !is.na(support_errors[i]))
      stop(support_errors[i], call. = FALSE)
    pdata_i <- if (keys$individual) keys$person_data[[i]] else person_data
    enc <- .mfrm_encode_dataset(
      data = data[[i]], person = person, facets = facets, score = score, rating_levels = rating_levels,
      model = model, step_facet = step_facet,
      slope_facet = slope_facet, slope_reference = slope_reference,
      slope_type = slope_type, gpcm_mml_identification = gpcm_mml_identification,
    gpcm_scale_unit = gpcm_scale_unit,
      method_in = method,
      rating_min = rating_min, rating_max = rating_max, weight = weight,
      rating_min_declared = user_rmin_declared, rating_max_declared = user_rmax_declared,
      anchors = anchors, group_anchors = group_anchors, on_unmatched_anchor = on_unmatched_anchor, repeated_ratings = repeated_ratings, missing_codes = missing_codes,
      dummy_facets = dummy_facets, noncenter_facet = noncenter_facet,
      positive_facets = positive_facets, centering_scope = centering_scope,
      population_formula = population_formula, person_data = pdata_i,
      person_id = person_id, population_sd = population_sd,
      step_constraints = step_constraints, category_support = category_support,
      facet_formulas = facet_formulas, facet_data = facet_data,
      facet_interactions = facet_interactions, interaction_policy = interaction_policy
    )
    if (method == "MML" && !is.null(population_formula)) {
      chk <- tryCatch(.mfrm_check_mml_population_boundary(enc), error = conditionMessage)
      if (is.character(chk) && nzchar(chk)) attr(enc, "pre_error") <- chk
    }
    enc
  }
  encode_one <- function(i) {
    if (!record) return(encode(i))
    if (!infer_shared) return(tryCatch(encode(i), error = identity))
    # Only the final design's warnings belong to this replicate.
    notices <- list()
    out <- withCallingHandlers(tryCatch(encode(i), error = identity), warning = function(w) {
      notices[[length(notices) + 1L]] <<- w
      invokeRestart("muffleWarning")
    })
    if (valid[i] && inherits(out, "mfrm_category_span"))
      out$message <- paste("Check the shared score range across replicates.",
                           "Declare both `rating_min` and `rating_max` for a common rubric.", out$message)
    if (length(notices)) attr(out, "input_warnings") <- notices
    out
  }
  enc_list <- lapply(seq_along(data), encode_one)
  invalid <- NULL
  failed <- vapply(enc_list, inherits, logical(1), "error")
  # A replicate can fail later, for example when matching person covariates.
  # Keep its original error. Rebuild surviving designs only if a bound moved.
  # Each pass removes at least one input, before any estimation or callback.
  while (infer_shared && any(valid & failed)) {
    valid <- valid & !failed
    if (!any(valid)) break
    limits <- bounds(valid)
    if (limits[1L] == rating_min && limits[2L] == rating_max) break
    rating_min <- limits[1L]
    rating_max <- limits[2L]
    enc_list[valid] <- lapply(which(valid), encode_one)
    failed <- vapply(enc_list, inherits, logical(1), "error")
  }
  if (infer_shared) for (i in seq_along(enc_list)) {
    notices <- attr(enc_list[[i]], "input_warnings", exact = TRUE)
    if (length(notices)) {
      attr(enc_list[[i]], "input_warnings") <- NULL
      for (w in notices) warning(w)
    }
  }
  if (any(failed)) {
    invalid <- vector("list", length(data))
    invalid[failed] <- lapply(enc_list[failed], function(e)
      list(converged = FALSE, error = conditionMessage(e), readiness = list(ready = FALSE,
        status = "review_required", reason_codes = "invalid_replicate_input")))
    enc_list <- enc_list[!failed]
  }
  pre_errors <- rep(NA_character_, length(enc_list))
  for (i in seq_along(enc_list)) {
    pe <- attr(enc_list[[i]], "pre_error", exact = TRUE)
    if (!is.null(pe)) {
      pre_errors[i] <- pe
      attr(enc_list[[i]], "pre_error") <- NULL
    }
  }
  fit_block <- function(index) {
    ctrl_run <- ctrl_list
    if (any(!is.na(pre_errors[index]))) ctrl_run$pre_errors <- pre_errors[index]
    raw <- mfrm_cpp_fast_batch_list(enc_list[index], ctrl_run, threads)
    elapsed <- proc.time()[[3L]] - t0
    lapply(seq_along(index), function(j)
      .mfrm_format_result(enc_list[[index[j]]], raw[[j]], method, person_score,
                          xtreme, ctrl_list, elapsed / length(index)))
  }
  .mfrm_finish_batch(fit_block, length(enc_list), mml_integration, return_fits, t0, facet_shrinkage, facet_prior_sd,
                     threads, keys$id, FUN, record, invalid)
}

