# ==============================================================================
# Fit engine: coef, vcov, confint, as.data.frame, print, and summary methods
# ==============================================================================

.mfrm_warn_population_link <- function(object) {
    if (!identical(object$method, "MML")) return(invisible(NULL))
    loc <- .mfrm_current_location_rank(object)
    if (loc$rank < (loc$informative_columns %||% loc$columns))
        warning(warningCondition(
            paste("Some MML locations rely on population assumptions.",
                  "Use mfrm_contrasts() to check support before interpreting facet differences."),
            class = "mfrm_population_link_warning", call = NULL))
}

.mfrm_check_parameter_names <- function(labels) {
    i <- anyDuplicated(labels)
    if (i) stop("Ambiguous parameter name '", labels[i],
                "'. Rename the conflicting facet, level or population predictor and refit.", call. = FALSE)
}


coef.mfrm_fit <- function(object, type = c("all", "facets", "locations", "steps", "slopes", "person", "persons",
    "explanatory", "interactions", "population", "free"), ...) {
    rlang::check_dots_empty()
    .mfrm_validate_fit(object)
    type <- match.arg(type)
    if (identical(type, "locations"))
        type <- "facets"
    if (type %in% c("all", "facets", "free", "explanatory", "interactions"))
        .mfrm_warn_population_link(object)
    if (identical(type, "persons"))
        type <- "person"
    if (identical(type, "free"))
        return(object$xi)
    if (type %in% c("facets", "all")) object$facets <- .mfrm_report_facet_locations(object)
    if (identical(type, "facets")) {
        return(stats::setNames(object$facets$Estimate, paste0(object$facets$Facet, ":", object$facets$Level)))
    }
    if (identical(type, "steps")) {
        st_tb <- .mfrm_refresh_steps(object)$steps
        return(stats::setNames(st_tb$Estimate, paste0(st_tb$ScaleLevel, ":", st_tb$Step)))
    }
    if (identical(type, "slopes")) {
        if (is.null(object$slopes) || nrow(object$slopes) == 0L)
            return(numeric(0))
        return(stats::setNames(object$slopes$Estimate, paste0(object$slopes$Facet, ":", object$slopes$Level)))
    }
    if (identical(type, "person")) {
        if (!.mfrm_step_prediction_ready(object))
            warning("Person estimates are for diagnostic review only. Step calibration unavailable: ",
                    object$step_calibration$status %||% "missing_calibration",
                    ". Inspect mfrm_step_thresholds().", call. = FALSE)
        return(stats::setNames(.mfrm_checked_persons(object)$Estimate, paste0("Person:", object$person$Person)))
    }
    if (identical(type, "explanatory")) {
        if (is.null(object$explanatory))
            return(numeric(0))
        return(stats::setNames(object$explanatory$Estimate, paste0(object$explanatory$Facet, ":", object$explanatory$Term)))
    }
    if (identical(type, "interactions")) {
        if (is.null(object$interactions))
            return(numeric(0))
        labels <- paste0(object$interactions$Interaction, ":", object$interactions$LevelA,
                         ":", object$interactions$LevelB)
        .mfrm_check_parameter_names(labels)
        return(stats::setNames(object$interactions$Estimate, labels))
    }
    if (identical(type, "population")) {
        .mfrm_require_population(object)
        if (is.null(object$population$table))
            return(c("Pop:(Intercept)" = 0, "Pop:SD" = unname(object$population$sigma)))
        return(stats::setNames(object$population$table$Estimate, paste0("Pop:", object$population$table$Term)))
    }
    .mfrm_all_coefficients(.mfrm_refresh_steps(object))
}

.mfrm_all_coefficients <- function(object) {
    st_all <- object$steps
    result <- c(stats::setNames(object$facets$Estimate, paste0(object$facets$Facet, ":", object$facets$Level)), stats::setNames(st_all$Estimate,
        paste0(st_all$ScaleLevel, ":", st_all$Step)), if (!is.null(object$slopes) && nrow(object$slopes) >
        0L) {
        stats::setNames(object$slopes$Estimate, paste0("Slope:", object$slopes$Facet, ":", object$slopes$Level))
    }, if (!is.null(object$explanatory)) {
        stats::setNames(object$explanatory$Estimate, paste0("Explanatory:", object$explanatory$Facet, ":",
            object$explanatory$Term))
    }, if (!is.null(object$population$table)) {
        stats::setNames(object$population$table$Estimate, paste0("Pop:", object$population$table$Term))
    })
    .mfrm_check_parameter_names(names(result))
    result
}


vcov.mfrm_fit <- function(object, component = c("design", "facets", "steps", "slopes", "explanatory", "population",
    "reported_population"),
    se_type = c("model", "sandwich"), facet = NULL, ...) {
    rlang::check_dots_empty()
    .mfrm_validate_fit(object)
    if (!is.null(facet) && missing(component)) component <- "facets"
    component <- match.arg(component)
    if (component %in% c("population", "reported_population")) .mfrm_require_population(object)
    if (.mfrm_ordinary_jml(object)) {
        audit <- .mfrm_current_boundary(object)
        if (!identical(audit$status, "finite_identified"))
            stop("Full JML covariance unavailable (", audit$status,
                 "). Use mfrm_contrasts() to assess a specified facet contrast.", call. = FALSE)
    } else if (identical(object$method, "JML") && identical(object$model, "GPCM")) {
        audit <- .mfrm_current_boundary(object)
        if (isTRUE(audit$detected) || audit$status %in% c("solver_unavailable", "information_unavailable"))
            stop("GMFRM JML covariance unavailable (", audit$status, ").", call. = FALSE)
    }
    se_type <- match.arg(se_type)
    .mfrm_check_interval_basis(object, component, se_type)
    if (!is.null(facet) && (!is.character(facet) || length(facet) != 1L || is.na(facet)))
        stop("`facet` must name one fitted facet.", call. = FALSE)
    if (!is.null(facet) && !component %in% c("facets", "slopes"))
        stop("Use `facet` only with component = 'facets' or 'slopes'.", call. = FALSE)
    if (component %in% c("design", "facets", "explanatory")) .mfrm_warn_population_link(object)
    hold <- .mfrm_calibration_hold(object)
    record <- .mfrm_record_reason(object)
    if (nzchar(record)) hold <- union(hold, record)
    if (length(hold))
        stop(errorCondition(paste("Covariance withheld.", paste(hold, collapse = ", "), .mfrm_review_action(hold)),
                            class = "mfrm_selection_withheld"))
    result <- .mfrm_covariance_block(object, component, se_type, facet)
    if (length(object$encoding$duplicate_rows) && identical(object$encoding$repeated_ratings, "review")) {
        tag <- function(V) {
            attr(V, "inference_reasons") <- "repeated_rating_cells_require_review"
            V
        }
        result <- if (is.list(result)) lapply(result, tag) else tag(result)
    }
    result
}

.mfrm_covariance_block <- function(object, component, se_type, facet) {
    use_sw <- identical(se_type, "sandwich")
    if (identical(component, "design")) {
        return(if (use_sw) .mfrm_population_sandwich(object) else object$xi_covariance_model)
    }
    if (identical(component, "steps")) {
        object <- .mfrm_refresh_steps(object)
        return(if (use_sw) object$step_covariance_sandwich else object$step_covariance_model)
    }
    if (identical(component, "slopes")) {
        sl_cov <- if (use_sw)
            object$slope_covariance_sandwich
        else object$slope_covariance_model
        if (is.null(sl_cov) || length(sl_cov) == 0L)
            return(matrix(0, 0L, 0L))
        if (!is.null(facet)) {
            if (!facet %in% names(sl_cov)) {
                stop("`facet` must be one of: ", paste(names(sl_cov), collapse = ", "), ".", call. = FALSE)
            }
            return(sl_cov[[facet]])
        }
        if (length(sl_cov) == 1L)
            return(sl_cov[[1L]])
        return(sl_cov)
    }
    if (identical(component, "explanatory")) {
        V <- if (use_sw)
            object$xi_covariance_sandwich
        else object$xi_covariance_model
        idx <- unlist(lapply(object$encoding$explanatory_meta, function(em) {
            f <- em$facet_idx
            object$xi_layout$facet_start[f] + seq_len(object$xi_layout$facet_len[f])
        }))
        if (length(idx) == 0L || nrow(V) < max(idx))
            return(matrix(0, 0L, 0L))
        return(V[idx, idx, drop = FALSE])
    }
    if (identical(component, "reported_population")) {
        # The stored covariance uses log(SD). Transform both axes, including
        # the regression cross-covariances. Fixed quantities have no SE.
        b <- coef.mfrm_fit(object, "population")
        out <- matrix(NA_real_, length(b), length(b), dimnames = list(names(b), names(b)))
        V <- .mfrm_covariance_block(object, "population", se_type, NULL)
        if (!nrow(V)) return(out)
        labels <- rownames(V)
        jac <- rep(1, nrow(V))
        # With a fixed SD, 'log_sd' can itself be a regression term.
        if (!isTRUE(object$encoding$fix_pop_sd)) {
            jac[nrow(V)] <- b[["Pop:SD"]]
            labels[nrow(V)] <- "Pop:SD"
        }
        out[labels, labels] <- V * tcrossprod(jac)
        return(out)
    }
    if (identical(component, "population")) {
        V <- if (use_sw)
            .mfrm_population_sandwich(object)
        else object$xi_covariance_model
        n_xi <- object$xi_layout$n_xi
        if (nrow(V) <= n_xi)
            return(matrix(0, 0L, 0L))
        idx <- seq.int(n_xi + 1L, nrow(V))
        return(V[idx, idx, drop = FALSE])
    }
    cov_list <- if (use_sw)
        .mfrm_check_facet_sandwich(object)$covariance_sandwich
    else object$covariance_model
    if (is.null(facet)) {
        if (length(object$encoding$base_facets) == 1L)
            return(cov_list[[1L]])
        return(cov_list[object$encoding$base_facets])
    }
    if (!facet %in% names(cov_list)) {
        stop("`facet` must be one of: ", paste(names(cov_list), collapse = ", "), ".", call. = FALSE)
    }
    .mfrm_check_parameter_names(rownames(cov_list[[facet]]))
    cov_list[[facet]]
}

# 1D C++ profile-likelihood CI helper for any affine structural parameter row (or free xi coordinate)
.mfrm_profile_targets_ci <- function(object, targets, level = 0.95) {
  if (.mfrm_is_penalized(object) ||
      identical(object$method, "JML_jeffreys")) {
    stop(
      "Profile likelihood intervals (`se_type = 'profile'`) require an unpenalized MLE/MML/CML calibration.",
      call. = FALSE
    )
  }
  enc <- object$encoding
  lay <- object$xi_layout
  ll_max <- object$loglik
  crit <- 0.5 * stats::qchisq(level, df = 1L)
  target_ll <- ll_max - crit
  xi_hat <- object$xi

  n_fac <- length(enc$facets)
  K <- enc$n_cat - 1L
  G <- enc$n_step_groups

  base_f_d0 <- vector("list", n_fac)
  base_f_B <- vector("list", n_fac)
  for (f in seq_len(n_fac)) {
    Lf <- enc$facet_n_levels[f]
    if (enc$facet_dummy[f] == 1L) {
      base_f_d0[[f]] <- numeric(Lf)
      base_f_B[[f]] <- matrix(0.0, Lf, 0L)
    } else if (enc$has_custom_facet_map[f] == 1L) {
      base_f_d0[[f]] <- enc$custom_facet_d0[[f]]
      base_f_B[[f]] <- enc$custom_facet_B[[f]]
    } else {
      d0 <- numeric(Lf)
      anc <- which(enc$anchor_fixed[[f]] == 1L)
      unanc <- which(enc$anchor_fixed[[f]] == 0L)
      if (length(anc) > 0L) d0[anc] <- enc$anchor_val[[f]][anc]
      targ <- if (enc$centering_scope == 1L) -sum(d0[anc]) else 0.0
      if (length(unanc) == 0L) {
        B <- matrix(0.0, Lf, 0L)
      } else if (enc$facet_noncenter[f] == 1L) {
        B <- matrix(0.0, Lf, length(unanc))
        B[cbind(unanc, seq_along(unanc))] <- 1.0
      } else {
        qf <- length(unanc) - 1L
        d0[unanc[length(unanc)]] <- targ
        B <- matrix(0.0, Lf, qf)
        if (qf > 0L) {
          B[cbind(unanc[seq_len(qf)], seq_len(qf))] <- 1.0
          B[unanc[length(unanc)], ] <- -1.0
        }
      }
      base_f_d0[[f]] <- d0
      base_f_B[[f]] <- B
    }
  }

  if (isTRUE(enc$has_custom_step_map)) {
    base_s_d0 <- enc$custom_step_d0
    base_s_B <- enc$custom_step_B
    base_s_fix <- enc$custom_step_fixed
  } else {
    qs <- lay$step_len
    base_s_d0 <- rep(NA_real_, G * K)
    base_s_B <- matrix(0.0, G * K, qs)
    base_s_fix <- rep(1L, G * K)
    cc <- 0L
    for (g in seq_len(G)) {
      ag <- enc$step_cat_min[g]
      bg <- enc$step_cat_max[g]
      Kg <- bg - ag
      if (Kg >= 1L) base_s_d0[(g - 1L) * K + seq.int(ag + 1L, bg)] <- 0.0
      if (Kg >= 2L) {
        for (t in seq_len(Kg - 1L)) {
          rt <- (g - 1L) * K + ag + t
          rl <- (g - 1L) * K + bg
          base_s_B[rt, cc + t] <- 1.0
          base_s_B[rl, cc + t] <- -1.0
          base_s_fix[rt] <- 0L
        }
        base_s_fix[(g - 1L) * K + bg] <- 0L
        cc <- cc + (Kg - 1L)
      }
    }
  }

  eliminate_affine_row <- function(d0, B, r, val) {
    if (ncol(B) == 0L || !is.finite(d0[r])) return(NULL)
    brow <- B[r, ]
    p_col <- which.max(abs(brow))
    piv <- brow[p_col]
    if (!is.finite(piv) || abs(piv) <= 1e-12) return(NULL)
    act <- is.finite(d0)
    d0_new <- d0
    d0_new[act] <- d0[act] + B[act, p_col] * ((val - d0[r]) / piv)
    B_rem <- B[, -p_col, drop = FALSE]
    if (ncol(B_rem) > 0L) {
      B_rem[act, ] <- B_rem[act, , drop = FALSE] - outer(B[act, p_col], brow[-p_col] / piv)
    }
    list(d0 = d0_new, B = B_rem, p_col = p_col)
  }

  eval_target_ll <- function(tg, val) {
    ds_p <- enc
    ds_p$has_custom_facet_map <- rep(1L, n_fac)
    ds_p$custom_facet_d0 <- base_f_d0
    ds_p$custom_facet_B <- base_f_B
    ds_p$custom_facet_q <- vapply(base_f_B, ncol, integer(1))
    ds_p$has_custom_step_map <- TRUE
    ds_p$custom_step_d0 <- base_s_d0
    ds_p$custom_step_B <- base_s_B
    ds_p$custom_step_q <- ncol(base_s_B)
    ds_p$custom_step_fixed <- base_s_fix

    j_drop <- NA_integer_
    if (identical(tg$kind, "xi")) {
      j_global <- tg$index
      j_drop <- j_global
      if (j_global <= lay$step_start) {
        f_hit <- which(lay$facet_start < j_global & (lay$facet_start + lay$facet_len) >= j_global)[1L]
        c_loc <- j_global - lay$facet_start[f_hit]
        Bf <- ds_p$custom_facet_B[[f_hit]]
        ds_p$custom_facet_d0[[f_hit]] <- ds_p$custom_facet_d0[[f_hit]] + Bf[, c_loc] * val
        ds_p$custom_facet_B[[f_hit]] <- Bf[, -c_loc, drop = FALSE]
        ds_p$custom_facet_q[f_hit] <- ncol(ds_p$custom_facet_B[[f_hit]])
      } else if (j_global <= (lay$slope_start %||% (lay$step_start + lay$step_len))) {
        c_loc <- j_global - lay$step_start
        Bs <- ds_p$custom_step_B
        act <- is.finite(ds_p$custom_step_d0)
        ds_p$custom_step_d0[act] <- ds_p$custom_step_d0[act] + Bs[act, c_loc] * val
        ds_p$custom_step_B <- Bs[, -c_loc, drop = FALSE]
        ds_p$custom_step_q <- ncol(ds_p$custom_step_B)
      } else {
        sl_lens <- enc$slope_q
        sl_starts <- lay$slope_offset
        s_hit <- which(sl_starts < j_global & (sl_starts + sl_lens) >= j_global)[1L]
        c_loc <- j_global - sl_starts[s_hit]
        Bsl <- ds_p$slope_B[[s_hit]]
        ds_p$slope_d0[[s_hit]] <- ds_p$slope_d0[[s_hit]] + Bsl[, c_loc] * val
        ds_p$slope_B[[s_hit]] <- Bsl[, -c_loc, drop = FALSE]
        ds_p$slope_q[s_hit] <- ncol(ds_p$slope_B[[s_hit]])
      }
    } else if (identical(tg$kind, "facet_row")) {
      f_hit <- tg$block
      el <- eliminate_affine_row(ds_p$custom_facet_d0[[f_hit]], ds_p$custom_facet_B[[f_hit]], tg$row, val)
      if (is.null(el)) return(NA_real_)
      ds_p$custom_facet_d0[[f_hit]] <- el$d0
      ds_p$custom_facet_B[[f_hit]] <- el$B
      ds_p$custom_facet_q[f_hit] <- ncol(el$B)
      j_drop <- lay$facet_start[f_hit] + el$p_col
    } else if (identical(tg$kind, "step_row")) {
      el <- eliminate_affine_row(ds_p$custom_step_d0, ds_p$custom_step_B, tg$row, val)
      if (is.null(el)) return(NA_real_)
      ds_p$custom_step_d0 <- el$d0
      ds_p$custom_step_B <- el$B
      ds_p$custom_step_q <- ncol(el$B)
      j_drop <- lay$step_start + el$p_col
    } else if (identical(tg$kind, "slope_row")) {
      s_hit <- tg$block
      el <- eliminate_affine_row(ds_p$slope_d0[[s_hit]], ds_p$slope_B[[s_hit]], tg$row, val)
      if (is.null(el)) return(NA_real_)
      ds_p$slope_d0[[s_hit]] <- el$d0
      ds_p$slope_B[[s_hit]] <- el$B
      ds_p$slope_q[s_hit] <- ncol(el$B)
      j_drop <- lay$slope_offset[s_hit] + el$p_col
    } else {
      return(NA_real_)
    }

    ctrl_p <- object$control
    ctrl_p$likelihood_only <- TRUE
    ctrl_p$compute_diagnostics <- FALSE
    ctrl_p$compute_wle <- FALSE
    ctrl_p$bias_facet_a <- -1L
    ctrl_p$bias_facet_b <- -1L
    ctrl_p$warm_init <- if (!is.na(j_drop) && length(xi_hat) >= j_drop) as.double(xi_hat[-j_drop]) else numeric(0)
    rw <- tryCatch(mfrm_cpp_fast_fit_spec(ds_p, ctrl_p), error = function(e) {
      if (identical(conditionMessage(e), "MML final log likelihood is not finite.")) return(NULL)
      stop(e)
    })
    if (!isTRUE(rw$converged)) return(NA_real_)
    as.numeric(rw$loglik)
  }

  out_ci <- matrix(NA_real_, nrow = length(targets), ncol = 2L)
  z_mult <- stats::qnorm(0.5 + 0.5 * level)
  for (ii in seq_along(targets)) {
    tg <- targets[[ii]]
    est <- tg$est
    se0 <- tg$se
    if (!is.finite(est) || !is.finite(se0) || se0 <= 0) next
    for (dir in c(-1.0, 1.0)) {
      step <- dir * max(1e-3, z_mult * se0)
      x_lo <- est
      x_hi <- est + step
      f_hi <- eval_target_ll(tg, x_hi) - target_ll
      for (k_exp in seq_len(8L)) {
        if (!is.finite(f_hi) || f_hi <= 0.0) break
        x_lo <- x_hi
        step <- step * 1.8
        x_hi <- est + step
        f_hi <- eval_target_ll(tg, x_hi) - target_ll
      }
      # A large Wald step can skip over a finite root into an invalid
      # part of the likelihood. Only bracket with successful refits.
      if (!is.finite(f_hi) && identical(object$method, "MML")) {
        invalid <- x_hi
        while (abs(invalid - x_lo) > 1e-4) {
          x_hi <- x_lo + (invalid - x_lo) / 2
          if (x_hi == invalid || x_hi == x_lo) break
          f_hi <- eval_target_ll(tg, x_hi) - target_ll
          if (!is.finite(f_hi)) invalid <- x_hi
          else if (f_hi > 0) x_lo <- x_hi
          else break
        }
      }
      if (is.finite(f_hi) && f_hi <= 0.0) {
        iv <- sort(c(x_lo, x_hi))
        rt <- tryCatch(
          stats::uniroot(function(v) {
            value <- eval_target_ll(tg, v) - target_ll
            if (!is.finite(value)) stop("Profile likelihood unavailable.")
            value
          }, interval = iv, tol = 1e-4, check.conv = TRUE)$root,
          error = function(e) NA_real_
        )
        out_ci[ii, if (dir < 0) 1L else 2L] <- rt
      }
    }
  }
  out_ci
}

.mfrm_resolve_facets_compat <- function(method, facets_compat = FALSE, xtreme = 0.0,
                                        whexact = FALSE, xtreme_supplied = FALSE,
                                        whexact_supplied = FALSE, jml_penalty = "none") {
  if (!is.logical(facets_compat) || length(facets_compat) != 1L || is.na(facets_compat)) {
    stop("`facets_compat` must be a single logical value (TRUE or FALSE).", call. = FALSE)
  }
  if (isTRUE(facets_compat)) {
    if (!identical(method, "JML") || identical(jml_penalty, "jeffreys")) {
      stop("`facets_compat = TRUE` is only supported with `method = 'JML'` (unpenalized). ",
           "For MML individual decisions, use `person_score = 'WLE'` or default `EAP`.",
           call. = FALSE)
    }
    if (!isTRUE(xtreme_supplied)) xtreme <- 0.3
    if (!isTRUE(whexact_supplied)) whexact <- FALSE
  }
  list(facets_compat = isTRUE(facets_compat), xtreme = xtreme, whexact = whexact)
}

.mfrm_extreme_person <- function(fit) {
    fit$method == "JML" & !is.finite(fit$person$Estimate) & fit$person$ExtremeFlag %in% c(-1L, 1L)
}

.mfrm_interval_rows <- function(parm, labels) {
    if (is.null(parm)) return(seq_along(labels))
    if (is.character(parm) && is.null(dim(parm))) {
        if (any(parm %in% labels[duplicated(labels)]))
            stop("Ambiguous parameter name(s) in `parm`. Select rows by positive integer index.", call. = FALSE)
        i <- match(parm, labels)
        if (anyNA(i)) stop("Unknown parameter(s) in `parm`: ", paste(parm[is.na(i)], collapse = ", "), ".", call. = FALSE)
        return(i)
    }
    if (!is.numeric(parm) || is.object(parm) || !is.null(dim(parm)) ||
        any(!is.finite(parm) | parm < 1 | parm > length(labels) | parm != floor(parm)))
        stop("Use parameter names or positive integer row numbers within the selected component in `parm`.", call. = FALSE)
    as.integer(parm)
}

# Sensitivity limits for MML slopes. The independent contributions to the
# sandwich are people. N counts unit-weight ratings, not independent people.
.mfrm_slope_adjustment <- function(fit, component, se_type, level, method) {
    if (component != "slopes" || se_type != "sandwich" || !NROW(fit$slopes) ||
        !identical(fit$method, "MML"))
        stop(method, " requires MML slopes, component = 'slopes' and se_type = 'sandwich'.",
             call. = FALSE)
    enc <- fit$encoding
    if (.mfrm_is_penalized(fit) || any(is.finite(enc$person_anchor)))
        stop(method, " requires an unpenalized calibration without fixed person abilities.",
             call. = FALSE)
    n <- length(enc$person0)
    if (length(enc$weight) != n || !isTRUE(all(enc$weight == 1)))
        stop(method, " requires unit weights on all retained ratings.", call. = FALSE)
    if (length(enc$duplicate_rows))
        stop(method, " is unavailable for repeated person-facet cells.", call. = FALSE)
    g <- length(unique(enc$person0))
    p <- length(fit$xi)
    if (!isTRUE(n == fit$n_obs) || !isTRUE(g == fit$n_person) ||
        !isTRUE(p == fit$n_free_par) || p < 1L ||
        !identical(dim(fit$xi_covariance_sandwich), c(p, p)))
        stop(method, " needs consistent rating, person and free parameter counts. Refit the calibration.",
             call. = FALSE)
    if (g <= p)
        stop(method, " requires more independent persons than free parameters (",
             g, " persons, ", p, " parameters).", call. = FALSE)
    checked <- .mfrm_check_facet_sandwich(fit)
    if (length(checked[["single_person_facets"]]) ||
        length(checked[["single_person_population"]]))
        stop(method, " is unavailable when identification depends on a single person.",
             call. = FALSE)
    # CR1p uses only the number of independent score vectors and the
    # full free dimension. It does not imply a t reference with G - p df.
    if (method == "CR1p")
        return(list(method = method, scale = "log", persons = g, ratings = n,
                    parameters = p, multiplier = sqrt(g / (g - p)), df = Inf,
                    critical = stats::qnorm((1 - level) / 2, lower.tail = FALSE)))
    list(method = method, scale = "sqrt", persons = g, ratings = n,
         parameters = p, multiplier = sqrt((g / (g - 1)) * ((n - 1) / (n - p))),
         df = g - 1L, critical = stats::qt((1 - level) / 2, g - 1L, lower.tail = FALSE))
}


confint.mfrm_fit <- function(object, parm = NULL, level = 0.95, component = c("facets", "steps", "slopes",
    "person", "explanatory", "interactions", "population", "free"), se_type = c("model", "real", "sandwich",
    "profile"), ..., adjustment = "none") {
    .mfrm_validate_interval_level(level)
    if (...length()) stop("Unused arguments in confint.mfrm_fit().", call. = FALSE)
    .mfrm_validate_fit(object)
    readiness <- .mfrm_readiness(object)
    if (!is.null(parm) && is.character(parm) && length(parm) == 1L && parm %in% c("facets", "locations", "steps",
        "slopes", "person", "persons", "explanatory", "interactions", "population", "free")) {
        selected <- switch(parm, locations = "facets", persons = "person", parm)
        if (!missing(component) && !identical(component, selected))
            stop("`parm` and `component` specify different components.", call. = FALSE)
        component <- selected
        parm <- NULL
    }
    component <- match.arg(component)
    if (component == "population") .mfrm_require_population(object)
    if (component %in% c("slopes","explanatory","interactions") && !NROW(object[[component]]))
        .mfrm_interval_rows(parm, character())
    se_type <- match.arg(se_type)
    if (!identical(adjustment, "none") && !identical(adjustment, "CR1S") &&
        !identical(adjustment, "CR1p"))
        stop("Use adjustment = 'none', 'CR1S' or 'CR1p'.", call. = FALSE)
    adj <- if (!identical(adjustment, "none"))
        .mfrm_slope_adjustment(object, component, se_type, level, adjustment)
    state <- if (se_type != "profile" && !component %in% c("person", "population"))
        .mfrm_joint_wald(object, readiness)
    hold <- .mfrm_calibration_hold(object)
    record <- .mfrm_record_reason(object)
    if (nzchar(record)) hold <- union(hold, record)
    if (!readiness$ready && is.null(state) && !length(hold)) {
        codes <- readiness$reason_codes
        if (component == "person" && nzchar(.mfrm_person_record_hold(object)))
            codes <- c(codes, .mfrm_person_record_hold(object))
        stop("Calibration is not ready for intervals: ", paste(codes, collapse = ", "), ". ",
            .mfrm_review_action(readiness$reason_codes, object$interactions), " See ?mfrmr_messages.",
            call. = FALSE)
    }
    z <- stats::qnorm(0.5 + 0.5 * level)
    pct_lbls <- paste0(format(100 * c((1 - level)/2, (1 + level)/2), trim = TRUE), "%")
    if (identical(se_type, "profile")) {
        if (component %in% c("person", "population")) {
            stop(
              "Profile likelihood intervals (`se_type = 'profile'`) are supported for structural components (`'facets'`, `'steps'`, `'slopes'`, `'explanatory'`, `'interactions'`, `'free'`), not `'",
              component, "'`.",
              call. = FALSE
            )
        }
        enc <- object$encoding
        lay <- object$xi_layout
        exp_transform <- FALSE
        if (identical(component, "facets")) {
            tb <- object$facets
            nms <- paste0(tb$Facet, ":", tb$Level)
            if ("MLEEstimate" %in% names(tb)) {
                nms <- nms[.mfrm_interval_rows(parm, nms)]
                return(matrix(NA_real_, length(nms), 2L, dimnames = list(nms, pct_lbls)))
            }
            targets <- lapply(seq_len(nrow(tb)), function(i) {
                f_idx <- match(tb$Facet[i], enc$base_facets)
                r_idx <- match(tb$Level[i], enc$facet_levels[[f_idx]])
                list(kind = "facet_row", block = f_idx, row = r_idx, est = tb$Estimate[i], se = tb$ModelSE[i])
            })
        } else if (identical(component, "steps")) {
            tb <- .mfrm_refresh_steps(object)$steps
            nms <- paste0(tb$ScaleLevel, ":", tb$Step)
            targets <- lapply(seq_len(nrow(tb)), function(i) {
                list(kind = "step_row", row = i, est = tb$Estimate[i], se = tb$ModelSE[i])
            })
        } else if (identical(component, "slopes")) {
            tb <- object$slopes
            if (is.null(tb) || nrow(tb) == 0L)
                return(matrix(NA_real_, 0L, 2L, dimnames = list(character(0), pct_lbls)))
            nms <- paste0(tb$Facet, ":", tb$Level)
            exp_transform <- TRUE
            targets <- lapply(seq_len(nrow(tb)), function(i) {
                s_idx <- match(tb$Facet[i], enc$slope_facets)
                f_idx <- enc$slope_facets0[s_idx] + 1L
                r_idx <- match(tb$Level[i], enc$facet_levels[[f_idx]])
                se_log <- if (is.finite(tb$ModelSE[i]) && is.finite(tb$Estimate[i]) && tb$Estimate[i] > 0) tb$ModelSE[i] / tb$Estimate[i] else NA_real_
                list(kind = "slope_row", block = s_idx, row = r_idx, est = tb$LogEstimate[i], se = se_log)
            })
        } else if (identical(component, "explanatory")) {
            tb <- object$explanatory
            if (is.null(tb) || nrow(tb) == 0L)
                return(matrix(NA_real_, 0L, 2L, dimnames = list(character(0), pct_lbls)))
            nms <- paste0(tb$Facet, ":", tb$Term)
            idx_vec <- unlist(lapply(enc$explanatory_meta, function(em) {
                f <- em$facet_idx
                lay$facet_start[f] + seq_len(lay$facet_len[f])
            }))
            targets <- lapply(seq_len(nrow(tb)), function(i) {
                list(kind = "xi", index = idx_vec[i], est = tb$Estimate[i], se = tb$ModelSE[i])
            })
        } else if (identical(component, "interactions")) {
            tb <- object$interactions
            if (is.null(tb) || nrow(tb) == 0L)
                return(matrix(NA_real_, 0L, 2L, dimnames = list(character(0), pct_lbls)))
            nms <- paste0(tb$Interaction, ":", tb$LevelA, ":", tb$LevelB)
            targets <- lapply(seq_len(nrow(tb)), function(i) {
                im <- enc$interaction_meta[[tb$Interaction[i]]]
                ia <- match(im$facet_a, enc$base_facets)
                ib <- match(im$facet_b, enc$base_facets)
                a_idx <- match(tb$LevelA[i], enc$facet_levels[[ia]])
                b_idx <- match(tb$LevelB[i], enc$facet_levels[[ib]])
                r_idx <- (a_idx - 1L) * enc$facet_n_levels[ib] + b_idx
                list(kind = "facet_row", block = im$facet_idx, row = r_idx, est = tb$Estimate[i], se = tb$ModelSE[i])
            })
        } else {
            n_xi <- lay$n_xi
            nms <- names(object$xi)
            V_m <- object$xi_covariance_model
            se_xi <- if (nrow(V_m) >= n_xi) sqrt(pmax(0, diag(V_m)[seq_len(n_xi)])) else rep(NA_real_, n_xi)
            targets <- lapply(seq_len(n_xi), function(j) {
                list(kind = "xi", index = j, est = unname(object$xi[j]), se = se_xi[j])
            })
        }
        sel <- .mfrm_interval_rows(parm, nms)
        nms <- nms[sel]
        supported <- sel <= length(targets)
        targets <- targets[sel[supported]]
        ci_mat <- matrix(NA_real_, length(sel), 2L, dimnames = list(nms, pct_lbls))
        if (length(hold)) {
            attr(ci_mat, "reason_code") <- union(readiness$reason_codes, hold)
            return(ci_mat)
        }
        if (length(targets)) ci_mat[supported, ] <- .mfrm_profile_targets_ci(object, targets, level = level)
        if (exp_transform) ci_mat <- exp(ci_mat)
        if (any(!supported))
            attr(ci_mat, "reason_code") <- stats::setNames(rep("population_profile_unavailable", sum(!supported)),
                                                            nms[!supported])
        attempted <- vapply(targets, function(tg) is.finite(tg$se) && tg$se > 0, logical(1))
        incomplete <- attempted & rowSums(is.finite(ci_mat[supported, , drop = FALSE])) < 2L
        if (any(incomplete))
            warning("Could not establish both profile limits for ",
                    paste(nms[supported][incomplete], collapse = ", "),
                    ". Inspect the fitted estimates and uncertainty before interpreting the available limits.",
                    call. = FALSE)
        dimnames(ci_mat) <- list(nms, pct_lbls)
        return(ci_mat)
    }
    .mfrm_check_interval_basis(object, component, se_type)
    pick_se <- function(mod_se, real_se = NULL, sw_se = NULL) {
        chosen <- switch(se_type, model = mod_se, real = real_se, sandwich = sw_se)
        if (is.null(chosen)) rep(NA_real_, length(mod_se)) else chosen
    }
    if (identical(component, "facets")) {
        if (se_type == "sandwich") object <- .mfrm_check_facet_sandwich(object)
        tb <- object$facets
        est <- tb$Estimate
        se <- pick_se(tb$ModelSE, tb$RealSE, tb$SandwichSE)
        if ("MLEEstimate" %in% names(tb)) se[] <- NA_real_
        nms <- paste0(tb$Facet, ":", tb$Level)
    }
    else if (identical(component, "steps")) {
        tb <- .mfrm_refresh_steps(object)$steps
        est <- tb$Estimate
        se <- pick_se(tb$ModelSE, NULL, tb$SandwichSE)
        nms <- paste0(tb$ScaleLevel, ":", tb$Step)
    }
    else if (identical(component, "slopes")) {
        tb <- object$slopes
        if (is.null(tb) || nrow(tb) == 0L)
            return(matrix(NA_real_, 0L, 2L, dimnames = list(character(0), pct_lbls)))
        slope_se <- pick_se(tb$ModelSE, NULL, tb$SandwichSE)
        if (identical(adjustment, "CR1S")) {
            est <- sqrt(tb$Estimate)
            se <- adj$multiplier * slope_se / (2 * est)
        } else {
            est <- log(tb$Estimate)
            se <- slope_se / tb$Estimate
            if (!is.null(adj)) se <- adj$multiplier * se
        }
        if (!is.null(adj)) z <- adj$critical
        nms <- paste0(tb$Facet, ":", tb$Level)
    }
    else if (identical(component, "person")) {
        tb <- object$person
        est <- tb$Estimate
        se <- pick_se(tb$ModelSE, tb$RealSE, NULL)
        person_reason <- .mfrm_person_interval_reason(object)
        se[nzchar(person_reason)] <- NA_real_
        nms <- paste0("Person:", tb$Person)
    }
    else if (identical(component, "explanatory")) {
        tb <- object$explanatory
        if (is.null(tb))
            return(matrix(NA_real_, 0L, 2L, dimnames = list(character(0), pct_lbls)))
        est <- tb$Estimate
        se <- pick_se(tb$ModelSE, NULL, tb$SandwichSE)
        nms <- paste0(tb$Facet, ":", tb$Term)
    }
    else if (identical(component, "interactions")) {
        tb <- object$interactions
        if (is.null(tb))
            return(matrix(NA_real_, 0L, 2L, dimnames = list(character(0), pct_lbls)))
        est <- tb$Estimate
        se <- pick_se(tb$ModelSE, NULL, tb$SandwichSE)
        nms <- paste0(tb$Interaction, ":", tb$LevelA, ":", tb$LevelB)
    }
    else if (identical(component, "population")) {
        if (se_type == "sandwich") object <- .mfrm_check_facet_sandwich(object)
        tb <- object$population$table
        if (is.null(tb)) {
            .mfrm_interval_rows(parm, character())
            out <- matrix(NA_real_, 0L, 2L, dimnames = list(character(0), pct_lbls))
            attr(out, "reason_code") <- .mfrm_fixed_population(object)$reason_code
            return(out)
        }
        est <- tb$Estimate
        se <- pick_se(tb$ModelSE, NULL, tb$SandwichSE)
        nms <- paste0("Pop:", tb$Term)
    }
    else {
        est <- unname(object$xi)
        V <- if (identical(se_type, "sandwich") && identical(object$method, "MML"))
            .mfrm_population_sandwich(object)
        else object$xi_covariance_model
        se <- if (nrow(V) == length(est))
            sqrt(pmax(0, diag(V)))
        else rep(NA_real_, length(est))
        nms <- names(object$xi)
    }
    ok <- is.finite(est) & is.finite(se) & (se > 0)
    lo <- ifelse(ok, est - z * se, NA_real_)
    hi <- ifelse(ok, est + z * se, NA_real_)
    out <- cbind(lo, hi)
    if (!is.null(adj)) {
        # Squaring a negative lower endpoint folds it back into the parameter space.
        root <- identical(adj$scale, "sqrt")
        folded <- root & ok & lo <= 0
        out <- if (root) out^2 else exp(out)
        invalid <- !ok | folded | !is.finite(out[, 1L]) | !is.finite(out[, 2L]) |
            out[, 1L] <= 0 | out[, 1L] >= out[, 2L]
        out[invalid, ] <- NA_real_
        codes <- ifelse(folded, "sqrt_lower_nonpositive", "adjusted_limits_unavailable")
    } else if (identical(component, "slopes")) {
        out <- exp(out)
    }
    dimnames(out) <- list(nms, pct_lbls)
    selected <- if (is.null(parm)) seq_along(nms) else .mfrm_interval_rows(parm, nms)
    if (!is.null(parm)) out <- out[selected, , drop = FALSE]
    if (!is.null(adj)) {
        attr(out, "adjustment") <- adj
        missing_rows <- selected[invalid[selected]]
        if (length(missing_rows))
            attr(out, "reason_code") <- stats::setNames(codes[missing_rows], nms[missing_rows])
    }
    if (length(hold)) {
        out[] <- NA_real_
        attr(out, "reason_code") <- union(readiness$reason_codes, hold)
    }
    if (!is.null(state) && (state != "regular" || component == "slopes")) {
        if (state %in% c("no_information", "nonconverged")) out[] <- NA_real_
        if (state != "regular") attr(out, "reason_code") <- readiness$reason_codes
        .mfrm_warn_joint(state)
    }
    if (component == "person") {
        reasons <- stats::setNames(person_reason, nms)[rownames(out)]
        reasons <- reasons[nzchar(reasons)]
        if (length(reasons)) attr(out, "reason_code") <- reasons
    }
    if (component == "facets" && se_type == "sandwich") {
        single <- intersect(nms[object[["single_person_facets"]]], rownames(out))
        if (length(single)) attr(out, "reason_code") <- c(attr(out, "reason_code", exact = TRUE),
            stats::setNames(rep("single_person_facet", length(single)), single))
    }
    if (component %in% c("population", "free") && se_type == "sandwich") {
        i <- .mfrm_check_facet_sandwich(object)[["single_person_population"]]
        if (length(i)) {
            single <- intersect(paste0("Pop:", object$population$table$Term[i]), rownames(out))
            if (length(single)) attr(out, "reason_code") <- c(attr(out, "reason_code", exact = TRUE),
                stats::setNames(rep("single_person_regression", length(single)), single))
        }
    }
    if (component == "population" && isTRUE(object$encoding$fix_pop_sd) && "Pop:SD" %in% rownames(out))
        attr(out, "reason_code") <- c(attr(out, "reason_code", exact = TRUE),
                                      "Pop:SD" = "population_variance_fixed")
    out
}


as.data.frame.mfrm_fit <- function(x, row.names = NULL, optional = FALSE, component = c("facets", "person",
    "steps", "slopes"), ...) {
    if (...length()) .mfrm_unused_arguments("as.data.frame()", ...names(),
        "Select the table with `component`, for example `component = 'person'`.")
    .mfrm_validate_fit(x)
    component <- match.arg(component)
    if (component == "steps") x <- .mfrm_refresh_steps(x)
    # Older saved two-facet fits stored this status only with the calibration.
    if (component == "person" && !is.null(x$encoding$step_design) && is.null(x$person$StepCalibrationStatus))
        x$person$StepCalibrationStatus <- x$step_calibration$status
    out <- switch(component, person = .mfrm_fair_person_output(x),
                  facets = .mfrm_report_facet_locations(x, show_fixed = FALSE),
                  slopes = .mfrm_slope_display(x), x[[component]])
    if (component == "slopes" && is.null(out)) {
        out <- data.frame(Facet = character(), SlopeFacet = character(), Level = character(),
                          LogEstimate = numeric(), Estimate = numeric(), ModelSE = numeric(),
                          SandwichSE = numeric(), ObsCount = numeric(), Formula = character())
    }
    if (!is.null(row.names)) {
        if (length(row.names) != NROW(out))
            stop("`row.names` needs one name per row. Select a table by name, e.g. `component = 'person'`.", call. = FALSE)
        row.names(out) <- row.names
    }
    out
}

.mfrm_model_label <- function(model, slope_facets = character()) {
  if (!identical(model, "GPCM")) return(model)
  label <- "Generalized Many-Facet Rasch Model (GMFRM)"
  if (!length(slope_facets)) return(label)
  paste0(label, ", discrimination by ", paste(slope_facets, collapse = ", "))
}

.mfrm_quadrature_label <- function(fit) {
    if (!identical(fit$method, "MML") || .mfrm_all_fixed_people(fit)) return(NULL)
    qc <- fit$quadrature_check
    q_final <- as.integer(fit$control$quad_points %||% NA_integer_)
    mode <- if (is.null(fit$control[["adaptive_quad"]])) "rule unknown" else
      if (isTRUE(fit$control$adaptive_quad)) "adaptive" else "fixed"
    note <- .mfrm_quadrature_note(fit)
    if (!is.null(note)) {
        if (is.na(q_final)) return(note)
        orders <- unique(c(qc$initial_order, q_final))
        return(sprintf("%s nodes (%s). %s", paste(orders, collapse = " -> "), mode, note))
    }
    if (is.list(qc) && !is.null(qc$initial_order) && is.finite(qc$initial_order)) {
        q_init <- as.integer(qc$initial_order)
        if (!is.na(q_final) && q_init != q_final) {
            return(sprintf("%d -> %d nodes (auto stability check; use control = list(mml_integration = 'fixed') to hold %d)",
                           q_init, q_final, q_init))
        }
        return(sprintf("%d nodes (auto/%s)", q_final, qc$quadrature_mode %||% mode))
    }
    if (!is.na(q_final)) {
        pending <- sum(.mfrm_person_quadrature_blocked(fit, eap = TRUE))
        return(sprintf("%d nodes (%s)%s", q_final, mode,
                       if (pending) sprintf(". EAP precision unverified for %d persons", pending) else ""))
    }
    NULL
}

.mfrm_rating_range_source <- function(fit) {
  if (is.null(fit)) return(NA_character_)
  src <- fit$encoding$rating_range_source
  if (is.character(src) && length(src) == 1L && nzchar(src)) return(src)
  NA_character_
}

print.mfrm_fit <- function(x, ...) {
    .mfrm_validate_fit(x)
    cat(sprintf("Many-Facet Measurement Fit [%s / %s | Score: %s]\n", x$method, .mfrm_model_label(x$model,
        unique(x$slopes$Facet)), .mfrm_person_scoring_label(x)))
    .mfrm_print_rubric(.mfrm_direction_note(x), .mfrm_category_use(x))
    cat(sprintf("  Ratings: %d | Persons: %d | Free par: %d | Connected: %s (%d subset%s)\n", x$n_obs, x$n_person,
        x$n_free_par, if (x$connectivity$connected)
            "YES"
        else "NO", x$connectivity$n_subsets, if (x$connectivity$n_subsets == 1L)
            ""
        else "s"))
    rsrc <- .mfrm_rating_range_source(x)
    if (!is.na(rsrc) && !is.null(x$encoding$rating_min) && !is.null(x$encoding$rating_max)) {
        cat(sprintf("  Scale: [%g, %g] (%s)\n", min(.mfrm_rating_values(x)), max(.mfrm_rating_values(x)), rsrc))
    }
    cat(sprintf("  Converged: %s (%d iter, max|grad| = %.2e, %.4f s) | LogLik = %.4f | AIC = %.2f\n", if (x$converged)
        "TRUE"
    else "FALSE", x$iterations, x$max_abs_grad, x$elapsed_sec, x$loglik, x$aic))
    readiness <- .mfrm_readiness(x)
    .mfrm_print_fit_linkage(x$connectivity, readiness, .mfrm_fit_links(x, readiness))
    cat("  Inference:", readiness$status, if (length(readiness$reason_codes))
        paste0(" (", paste(readiness$reason_codes, collapse = ", "), ")")
    else "", "\n")
    .mfrm_print_person_intervals(.mfrm_review_person_intervals(x, readiness))
    nb <- x$boundary_audit$near_boundary %||% .mfrm_near_boundary_elements(x)
    if (is.data.frame(nb) && nrow(nb) > 0L) {
        cat("  Near-boundary concentration:",
            paste(sprintf("%s:%s (%d/%d %s)", nb$Facet, nb$Level, nb$ExtremeCount, nb$ObsCount, nb$Endpoint),
                  collapse = ", "), "\n")
    }
    .mfrm_print_review(readiness, x$interactions)
    if (!isTRUE(readiness$ready)) {
        next_cmd <- .mfrm_next_command(readiness$reason_codes, is_workflow = FALSE)
        if (!is.null(next_cmd)) cat("  Next check:", next_cmd, "\n")
    }
    if (!is.null(x$error)) cat("  Error:", x$error, "\n")
    assumption <- NULL
    if (identical(x$method, "MML")) {
        if (isTRUE(x$encoding$all_persons_anchored)) {
            cat(sprintf("  Population: all %d person abilities fixed by anchor\n", x$n_person))
        } else {
            rel <- .mfrm_eap_reliability(x, readiness)
            cat(sprintf("  Population SD = %.4f | EAP Reliability = %s\n", x$population$sigma,
                        if (is.finite(rel)) sprintf("%.4f", rel) else "unavailable"))
        }
        qlbl <- .mfrm_quadrature_label(x)
        if (!is.null(qlbl)) cat("  Quadrature:", qlbl, "\n")
        assumption <- .mfrm_fixed_population(x)
    }
    if (!is.null(x$slopes) && nrow(x$slopes) > 0L) {
        sl <- .mfrm_slope_display(x, readiness)
        for (f in unique(sl$Facet)) {
            rows <- sl$Facet == f
            gm <- sl$FamilyGM[rows][1L]
            cat(sprintf("  GMFRM discrimination (%s): %d levels, geometric mean %s (%s)\n",
                f, sum(rows), if (is.finite(gm)) sprintf("%.3f", gm) else "withheld",
                sl$ScaleConstraint[rows][1L]))
        }
        for (note in .mfrm_slope_note(x, readiness)) cat("  ", note, "\n", sep = "")
    }
    if (!is.null(x$explanatory)) {
        cat("  Explanatory Covariate Terms:", nrow(x$explanatory), "\n")
    }
    .mfrm_print_migration(.mfrm_migration(x))
    scope <- .mfrm_calibration_scope(x, readiness)
    notes <- c(if (!is.null(assumption)) assumption$note, scope)
    if (length(notes)) {
        cat("  Notes:\n")
        for (nt in notes) cat("    - ", nt, "\n", sep = "")
    }
    invisible(x)
}

.mfrm_fit_overview <- function(object) {
    overview <- object$summary
    if (.mfrm_ordinary_jml(object) && is.null(overview$CalibrationRows)) {
        # Older fits stored diagnostic weight totals rather than row counts.
        enc <- object$encoding
        overview$CalibrationRows <- overview$FitDiagnosticRows <- NA_integer_
        if (is.null(object$error) && length(enc$weight) == object$n_obs &&
            length(enc$person0) == object$n_obs && length(object$person$ExtremeFlag) == enc$n_person) {
            overview$CalibrationRows <- sum(.mfrm_jml_calibration_rows(object))
            if (all(enc$weight == 1) && length(object$person$ObsCount) == enc$n_person)
                overview$FitDiagnosticRows <- as.integer(sum(object$person$ObsCount))
        }
    }
    overview
}

# Workflow checks need fresh inference status, without constructing all the
# display tables. Preserve summary dispatch for subclasses and replacements.
.mfrm_standard_summary <- function(fit) {
    identical(class(fit), "mfrm_fit") &&
        identical(utils::getS3method("summary", "mfrm_fit"), summary.mfrm_fit)
}

.mfrm_workflow_overview <- function(fit) {
    if (!.mfrm_standard_summary(fit)) return(summary(fit))
    .mfrm_validate_fit(fit)
    fit <- .mfrm_refresh_steps(fit)
    if (identical(fit$method, "JML")) fit$boundary_audit <- .mfrm_current_boundary(fit)
    list(readiness = .mfrm_readiness(fit),
         model_label = .mfrm_model_label(fit$model, unique(fit$slopes$Facet)))
}


summary.mfrm_fit <- function(object, ..., facet_contrasts = NULL, contrast_facet = "Rater",
                             response_id = NULL, level = 0.95, se_type = "model", tolerance = NULL,
                             population_alternative = NULL, conf.level = NULL, group_contrasts = NULL) {
    rlang::check_dots_empty()
    level <- .mfrm_resolve_level(level, conf.level, "conf.level",
        level_supplied = !missing(level), alias_supplied = !missing(conf.level) && !is.null(conf.level))
    .mfrm_validate_fit(object)
    object <- .mfrm_refresh_steps(object)
    if (identical(object$method, "JML")) object$boundary_audit <- .mfrm_current_boundary(object)
    near_boundary <- object$boundary_audit$near_boundary %||% .mfrm_near_boundary_elements(object)
    readiness <- .mfrm_readiness(object)
    overview <- .mfrm_fit_overview(object)
    panel <- .mfrm_panel_size(object)
    overview$BIC_N <- if (identical(object$method, "MML")) object$n_person else object$n_obs
    overview$BICUnit <- if (identical(object$method, "MML")) "persons" else "ratings"
    if (identical(object$method, "CML")) overview <- cbind(overview, .mfrm_cml_bic(object))
    overview$RatingRangeSource <- .mfrm_rating_range_source(object)
    overview$InferenceReady <- readiness$ready
    overview$InferenceStatus <- readiness$status
    object <- .mfrm_check_facet_sandwich(object)
    object$population$fixed_assumption <- .mfrm_fixed_population(object)
    pt <- .mfrm_fair_person_output(object, readiness = readiness)
    finite_mean <- function(x) if (any(is.finite(x))) mean(x[is.finite(x)]) else NA_real_
    fc_out <- .mfrm_report_facet_locations(object, show_fixed = FALSE)
    use_post_sum <- identical(object$method, "MML") &&
        is.data.frame(fc_out) &&
        all(c("PostInfitMnSq", "PostOutfitMnSq") %in% names(fc_out)) &&
        any(is.finite(fc_out$PostInfitMnSq))
    if (use_post_sum) {
        fc_out <- .mfrm_on_fit_basis(fc_out, "posterior")
    }
    mask_info <- .mfrm_boundary_origin_rows(object, fc_out)
    shifted_facets <- mask_info$shifted_facets
    if (any(mask_info$unest | mask_info$shifted)) {
        mask_all <- mask_info$unest | mask_info$shifted
        if ("Estimate" %in% names(fc_out)) fc_out$Estimate[mask_all] <- NA_real_
        for (scol in intersect(c("MLEEstimate", "ModelSE", "RealSE", "SandwichSE"), names(fc_out))) {
            fc_out[[scol]][mask_all] <- NA_real_
        }
    }
    out <- list(overview = overview, model_label = .mfrm_model_label(object$model, unique(object$slopes$Facet)),
        direction_note = .mfrm_direction_note(object), category_use = .mfrm_category_use(object),
        location_note = .mfrm_location_guidance(object),
        rating_min = min(.mfrm_rating_values(object)), rating_max = max(.mfrm_rating_values(object)),
        readiness = readiness, local_readiness = readiness$local,
        fit_basis = if (use_post_sum) "posterior" else "plugin",
        origin_shifted_facets = shifted_facets,
        origin_shifted_rows = mask_info$shifted,
        panel_size = panel, inference_scope = .mfrm_calibration_scope(object, readiness, panel),
        quadrature = .mfrm_quadrature_label(object),
        connectivity = object$connectivity, population = object$population,
        facets = fc_out,
        anchor_application = object$encoding$anchor_application,
        steps = object$steps,
        slopes = .mfrm_slope_display(object, readiness), slope_note = .mfrm_slope_note(object, readiness),
        explanatory = .mfrm_checked_explanatory(object, readiness),
        interactions = .mfrm_checked_interactions(object, readiness),
        person_summary = data.frame(MeanAbility = finite_mean(pt$Estimate),
            SDAbility = stats::sd(pt$Estimate[is.finite(pt$Estimate)]), MeanModelSE = finite_mean(pt$ModelSE),
            MeanRealSE = finite_mean(pt$RealSE), MeanInfit = mean(object$person$InfitMnSq,
                na.rm = TRUE), MeanOutfit = mean(object$person$OutfitMnSq, na.rm = TRUE), MeanPostInfit = if ("PostInfitMnSq" %in%
                names(object$person) && any(is.finite(object$person$PostInfitMnSq))) mean(object$person$PostInfitMnSq,
                na.rm = TRUE) else NA_real_, MeanPostOutfit = if ("PostOutfitMnSq" %in%
                names(object$person) && any(is.finite(object$person$PostOutfitMnSq))) mean(object$person$PostOutfitMnSq,
                na.rm = TRUE) else NA_real_, ExtremeMin = sum(object$person$ExtremeFlag ==
                -1L), ExtremeMax = sum(object$person$ExtremeFlag == 1L)))
    out$rater_links <- .mfrm_fit_links(object, readiness)
    out$near_boundary <- near_boundary
    if (!is.null(object[["formula"]])) {
        out$formula <- object$formula
        facets <- object$encoding$base_facets
        out$zero_main_effects <- facets[object$encoding$facet_dummy[seq_along(facets)] == 1L]
    }
    if (!is.null(object$error)) out$error <- object$error
    if (!is.null(tolerance) && is.null(facet_contrasts)) stop("Supply facet_contrasts with tolerance.", call. = FALSE)
    if (!is.null(population_alternative) && is.null(facet_contrasts))
        stop("Supply facet_contrasts with population_alternative.", call. = FALSE)
    if (missing(contrast_facet)) .mfrm_contrast_target(object, facet_contrasts, "contrast_facet")
    if (!is.null(facet_contrasts))
        out$contrasts <- mfrm_contrasts(object, facet_contrasts, contrast_facet, level = level,
                                        se_type = se_type, response_id = response_id, tolerance = tolerance,
                                        population_alternative = population_alternative)
    if (!is.null(group_contrasts))
        out$group_contrasts <- .mfrm_requested_groups(object, group_contrasts, level, se_type)
    out$methods_specification <- .mfrm_methods_specification_text(object, readiness = readiness)
    out$population$eap_reliability <- .mfrm_eap_reliability(object, readiness)
    out$migration <- .mfrm_migration(object)
    out$person_intervals <- .mfrm_review_person_intervals(object, readiness)
    out$inference_guide <- .mfrm_viewer_readiness(out)
    class(out) <- c("summary.mfrm_fit", "list")
    out
}

.mfrm_validate_max_rows <- function(max_rows) {
    if (!is.numeric(max_rows) || is.factor(max_rows) || is.object(max_rows) ||
        is.complex(max_rows) || !is.null(dim(max_rows)) || length(max_rows) != 1L ||
        is.na(max_rows) ||
        !(is.infinite(max_rows) && max_rows > 0) &&
        !(is.finite(max_rows) && max_rows >= 1 && max_rows == floor(max_rows))) {
        stop("`max_rows` must be a positive integer or Inf.", call. = FALSE)
    }
    if (is.infinite(max_rows)) Inf else as.integer(max_rows)
}

.mfrm_format_summary_table <- function(df, cols, digits, use_posterior = FALSE,
                                       origin_shifted_facets = character(0),
                                       origin_shifted_rows = NULL) {
    sub <- as.data.frame(df)
    if (use_posterior &&
        all(c("PostInfitMnSq", "PostOutfitMnSq") %in% names(sub)) &&
        any(is.finite(sub$PostInfitMnSq))) {
        sub$InfitMnSq <- sub$PostInfitMnSq
        sub$OutfitMnSq <- sub$PostOutfitMnSq
    }
    unest <- if ("ElementStatus" %in% names(sub)) {
        !is.na(sub$ElementStatus) &
            sub$ElementStatus %in% c("boundary_separated", "rank_unidentified", "unobserved")
    } else {
        rep(FALSE, nrow(sub))
    }
    shifted <- if (!is.null(origin_shifted_rows) && length(origin_shifted_rows) == nrow(sub)) {
        !unest & as.logical(origin_shifted_rows)
    } else if (length(origin_shifted_facets) && "Facet" %in% names(sub)) {
        !unest & (as.character(sub$Facet) %in% origin_shifted_facets) &
            !(if ("Fixed" %in% names(sub)) !is.na(sub$Fixed) & as.logical(sub$Fixed) else rep(FALSE, nrow(sub))) &
            !(if ("ElementStatus" %in% names(sub)) !is.na(sub$ElementStatus) & sub$ElementStatus == "fixed_by_design" else rep(FALSE, nrow(sub)))
    } else {
        rep(FALSE, nrow(sub))
    }
    if (any(unest | shifted) && "ModelSE" %in% names(sub)) {
        sub$ModelSE[unest | shifted] <- NA_real_
    }
    keep <- intersect(cols, names(sub))
    if (!length(keep)) return(NULL)
    out <- sub[, keep, drop = FALSE]
    est_txt <- NULL
    if (any(unest | shifted) && "Estimate" %in% names(out) && is.numeric(out$Estimate)) {
        est_num <- out$Estimate
        fmt <- paste0("%.", digits, "f")
        est_txt <- ifelse(unest, "not estimable",
            ifelse(shifted, "origin shifted",
                ifelse(is.finite(est_num), sprintf(fmt, est_num), NA_character_)))
        out$Estimate <- est_txt
    }
    out <- round_numeric_df(out, digits)
    if (!is.null(est_txt)) out$Estimate <- est_txt
    out
}

.mfrm_print_summary_table <- function(title, df, cols, slot_name, obj_hint, digits, max_rows,
                                      by_facet = FALSE, use_posterior = FALSE,
                                      origin_shifted_facets = character(0),
                                      origin_shifted_rows = NULL) {
    if (!is.data.frame(df) || !nrow(df)) return(invisible(NULL))
    if (!length(intersect(cols, names(df)))) return(invisible(NULL))
    cat("\n", title, "\n", sep = "")
    if (by_facet && "Facet" %in% names(df)) {
        f_vals <- as.character(df$Facet)
        f_order <- unique(f_vals)
        first <- TRUE
        for (fnm in f_order) {
            rows_f <- which(f_vals == fnm)
            n_f <- length(rows_f)
            take <- if (is.infinite(max_rows)) rows_f else rows_f[seq_len(min(n_f, max_rows))]
            sh_take <- if (!is.null(origin_shifted_rows) && length(origin_shifted_rows) == nrow(df)) {
                origin_shifted_rows[take]
            } else {
                NULL
            }
            tab <- .mfrm_format_summary_table(df[take, , drop = FALSE], cols, digits,
                                              use_posterior = use_posterior,
                                              origin_shifted_facets = origin_shifted_facets,
                                              origin_shifted_rows = sh_take)
            if (!first) cat("\n")
            first <- FALSE
            sign <- unique(df[["Sign"]][rows_f])
            if (length(sign) == 1L && sign %in% c(-1, 1))
                cat("Higher location: ", tolower(.mfrm_bias_direction(sign)),
                    " at fixed ability, thresholds, discrimination and other effects.\n", sep = "")
            print(tab, row.names = FALSE)
            if (is.finite(max_rows) && n_f > max_rows) {
                cat(sprintf("... (%d more %s rows; pass max_rows = Inf or inspect %s$%s)\n",
                            n_f - max_rows, fnm, obj_hint, slot_name))
            }
            has_sh_f <- if (!is.null(origin_shifted_rows) && length(origin_shifted_rows) == nrow(df)) {
                any(origin_shifted_rows[rows_f])
            } else {
                fnm %in% origin_shifted_facets
            }
            if (has_sh_f) {
                cat(sprintf("Note: origin shifted by separated element(s) in %s; anchor a non-extreme element to inspect healthy locations, or refit without the separated element(s) for mfrm_contrasts().\n", fnm))
            }
        }
    } else {
        n_tot <- nrow(df)
        take <- if (is.infinite(max_rows)) seq_len(n_tot) else seq_len(min(n_tot, max_rows))
        sh_take <- if (!is.null(origin_shifted_rows) && length(origin_shifted_rows) == nrow(df)) {
            origin_shifted_rows[take]
        } else {
            NULL
        }
        tab <- .mfrm_format_summary_table(df[take, , drop = FALSE], cols, digits,
                                          use_posterior = use_posterior,
                                          origin_shifted_facets = origin_shifted_facets,
                                          origin_shifted_rows = sh_take)
        print(tab, row.names = FALSE)
        if (is.finite(max_rows) && n_tot > max_rows) {
            cat(sprintf("... (%d more rows; pass max_rows = Inf or inspect %s$%s)\n",
                        n_tot - max_rows, obj_hint, slot_name))
        }
    }
    invisible(NULL)
}


print.summary.mfrm_fit <- function(x, digits = 3L, max_rows = 12L, ...) {
    digits <- .mfrm_validate_count(digits, "digits", lower = 0L)
    max_rows <- .mfrm_validate_max_rows(max_rows)
    o <- x$overview
    if (.mfrm_gmfrm_unidentified(list(model = o$Model, readiness = x$readiness)))
        x$facets <- .mfrm_clear_fair_scores(x$facets)
    cat(sprintf("%s (%s) | %d persons, %d ratings\n", x$model_label, o$Method, o$Persons, o$N))
    .mfrm_print_rubric(x[["direction_note"]], x[["category_use"]], max_rows)
    .mfrm_print_groups(x$group_contrasts, digits, max_rows)
    if (!is.null(x$contrasts)) {
        print(x$contrasts)
        cat("\nModel diagnostics\n")
    }
    if (!is.null(o$CalibrationRows))
        cat(sprintf("Rating rows: %d retained, %d in calibration, %d in fit diagnostics\n",
                    o$N, o$CalibrationRows, o$FitDiagnosticRows))
    if (!is.null(o$RatingRangeSource) && !is.na(o$RatingRangeSource) &&
        !is.null(x$rating_min) && !is.null(x$rating_max))
        cat(sprintf("Scale: [%g, %g] (%s)\n", x$rating_min, x$rating_max, o$RatingRangeSource))
    if (!is.null(x[["formula"]])) cat("Facet formula:", deparse1(x$formula), "\n")
    if (length(x$zero_main_effects))
        cat("Main effects fixed at zero:", paste(x$zero_main_effects, collapse = ", "), "\n")
    ll_txt <- if (!is.null(o$LogLik) && is.finite(o$LogLik[1L])) sprintf(" | LogLik: %.2f", o$LogLik[1L]) else ""
    aic_txt <- if (!is.null(o$AIC) && is.finite(o$AIC[1L])) sprintf(" | AIC: %.2f", o$AIC[1L]) else ""
    cat("Converged:", o$Converged, ll_txt, aic_txt, "| Inference:", x$readiness$status,
        paste(x$readiness$reason_codes, collapse = ", "), "\n")
    .mfrm_print_person_intervals(x[["person_intervals"]])
    guide <- x[["inference_guide"]]
    if (NROW(guide)) {
        first <- guide[1L, ]
        cat(strwrap(paste(first$Scope, "-", first$Meaning, first$Action), prefix = "  "), sep = "\n")
        if (nrow(guide) > 1L) cat("  All checks and suggested actions: summary(fit)$inference_guide\n")
    }
    nb <- x$near_boundary
    if (is.data.frame(nb) && nrow(nb) > 0L) {
        cat("Near-boundary concentration:",
            paste(sprintf("%s:%s (%d/%d %s)", nb$Facet, nb$Level, nb$ExtremeCount, nb$ObsCount, nb$Endpoint),
                  collapse = ", "), "\n")
    }
    if (identical(x$readiness$overall_status, "partial") && !is.null(x$local_readiness$summary)) {
        ls <- x$local_readiness$summary
        iso_txt <- if (length(ls$isolated_elements)) {
            paste0("; isolated: ", paste(utils::head(ls$isolated_elements, 5L), collapse = ", "),
                   if (length(ls$isolated_elements) > 5L) " ..." else "")
        } else ""
        cat(sprintf("Localized readiness: partial (%d/%d facet levels locally ready%s)\n",
                    ls$n_ready_facets, ls$n_total_facets, iso_txt))
    }
    .mfrm_print_fit_linkage(x$connectivity, x$readiness, x$rater_links)
    .mfrm_print_review(x$readiness, x$interactions)
    if (!isTRUE(x$readiness$ready)) {
        next_cmd <- .mfrm_next_command(x$readiness$reason_codes, is_workflow = FALSE)
        if (!is.null(next_cmd)) cat("  Next check:", next_cmd, "\n")
    }
    if (!is.null(x$error)) cat("Error:", x$error, "\n")
    if (!is.null(x$quadrature)) cat("Quadrature:", x$quadrature, "\n")
    .mfrm_print_migration(x[["migration"]])
    if (length(x$inference_scope)) cat("Note:", x$inference_scope, "\n")
    if (!is.null(x$population$fixed_assumption)) cat("Note:", x$population$fixed_assumption$note, "\n")
    use_post <- identical(o$Method, "MML") &&
        is.data.frame(x$facets) &&
        all(c("PostInfitMnSq", "PostOutfitMnSq") %in% names(x$facets)) &&
        any(is.finite(x$facets$PostInfitMnSq))
    facet_title <- if (identical(x$fit_basis, "posterior") || use_post) {
        "Facet Estimates (posterior-integrated MML fit):"
    } else {
        "Facet Estimates:"
    }
    if (length(x[["location_note"]])) cat(strwrap(x$location_note, width = 82L), sep = "\n")
    .mfrm_print_summary_table(
        facet_title, x$facets,
        c("Facet", "Level", "Estimate", "ModelSE", "FairM", "InfitMnSq", "OutfitMnSq"),
        "facets", "summary(fit)", digits, max_rows,
        by_facet = TRUE, use_posterior = use_post,
        origin_shifted_facets = x$origin_shifted_facets %||% character(0),
        origin_shifted_rows = x$origin_shifted_rows
    )
    .mfrm_print_summary_table(
        "Category Steps:", x$steps,
        c("ScaleLevel", "Step", "Estimate", "ModelSE"),
        "steps", "summary(fit)", digits, max_rows
    )
    .mfrm_print_summary_table(
        "Discrimination Slopes:", x$slopes,
        c("Facet", "Level", "Estimate", "ModelSE", "FamilyGM", "RelativeSlope", "ScaleConstraint", "InferenceStatus"),
        "slopes", "summary(fit)", digits, max_rows
    )
    for (note in x$slope_note) cat("  ", note, "\n", sep = "")
    cat("\nPerson Summary:\n")
    ps <- round_numeric_df(x$person_summary[c("MeanAbility", "SDAbility", "ExtremeMin", "ExtremeMax")], digits)
    print(ps, row.names = FALSE)
    invisible(x)
}
