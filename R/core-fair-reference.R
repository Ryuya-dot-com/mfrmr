
# An unfinished optimization cannot support adjusted scores. A deficiency
# confined to one direction (e.g. a step) needs a separate support check.
.mfrm_failed_calibration <- function(fit, readiness) {
  !isTRUE(fit$converged) || any(c("optimizer_not_converged", "no_finite_calibration",
    "nonfinite_calibration", "solver_error") %in% readiness$reason_codes)
}

# Keep the fitted coefficients, raw means and model diagnostics. The two
# adjusted scores need a common reference, even on locally estimable rows.
.mfrm_clear_fair_scores <- function(tab) {
  for (nm in intersect(c("FairM", "FairZ"), names(tab))) tab[[nm]][] <- NA_real_
  tab
}

.mfrm_mask_gmfrm_fair <- function(fit) {
  if (.mfrm_gmfrm_unidentified(fit)) {
    fit$person <- .mfrm_clear_fair_scores(fit$person)
    fit$facets <- .mfrm_clear_fair_scores(fit$facets)
  }
  fit
}

# Permit diagnostic plots to show unfinished values as pending, but never
# return them as fair scores via predictions, tables or saved fit summaries.
.mfrm_fair_person_output <- function(fit, support = .mfrm_score_support(fit),
                                     readiness = fit$readiness, notify = FALSE) {
  pt <- .mfrm_checked_persons(fit, support, readiness)
  if (.mfrm_failed_calibration(fit, readiness)) {
    pt$FairM[] <- pt$FairZ[] <- NA_real_
    if (notify)
      warning("Fair scores withheld. Calibration failed: ",
              paste(readiness$reason_codes, collapse = ", "), ".", call. = FALSE)
  } else if (notify && .mfrm_gmfrm_unidentified(fit, readiness) &&
             (is.null(support) || !all(support$blocked))) {
    warning(nrow(pt), " Fair averages withheld. The GMFRM reference is not identified: ",
            paste(readiness$reason_codes, collapse = ", "),
            ". Keep affected decisions pending. See ?mfrmr_messages.", call. = FALSE)
  } else if (notify && any(support$blocked)) {
    warning(sum(support$blocked), " Fair averages withheld. ",
            .mfrm_score_message(support$reason, fit$interactions),
            " Keep affected decisions pending. See ?mfrmr_messages.", call. = FALSE)
  }
  pt
}

# The diagnostic kernel excludes rows without a usable fitted variance.
# Raw rubric means must also include extreme and otherwise unscorable rows.
.mfrm_fair_observed <- function(enc, levels, facet = NULL) {
  j <- match(facet, enc$facets)
  ids <- if (is.null(facet)) enc$person0 else enc$facet_mat0[, j]
  labels <- if (is.null(facet)) enc$person_levels else enc$facet_levels[[j]]
  group <- match(labels, levels)[ids + 1L]
  w <- enc$weight
  obs <- .mfrm_rating_values(enc)[enc$score0 + 1L]
  sums <- rowsum(cbind(weight = w, total = w * obs), group)
  sums <- sums[match(seq_along(levels), as.integer(rownames(sums))), , drop = FALSE]
  count <- sums[, "weight"]
  count[is.na(count)] <- 0
  data.frame(RatingRows = tabulate(group[w > 0], nbins = length(levels)),
             ObsCount = count, ObsAvg = ifelse(count > 0, sums[, "total"] / count, NA_real_),
             row.names = NULL)
}

.mfrm_refresh_fair_table <- function(x) {
  scores <- x[["reference_scores"]]
  fit <- x[["reference_fit"]]
  if (is.null(scores) && is.null(x[["reference_plan"]])) {
    if (!is.null(x[["readiness"]]) && !is.null(x$stacked[["InferenceReason"]])) {
      # Standalone tables stored before the model code was added cannot
      # rule out a GMFRM. Recheck only the affected calibration conditions.
      source <- list(model = x[["model"]] %||% "GPCM", readiness = x$readiness)
      if (.mfrm_gmfrm_unidentified(source)) {
        x$stacked <- .mfrm_clear_fair_scores(x$stacked)
        x$raw_by_facet <- lapply(x$raw_by_facet, .mfrm_clear_fair_scores)
      }
      return(x)
    }
    x$readiness <- NULL
    reason <- .mfrm_fair_notice(x)
    withhold <- function(tab) {
      tab[intersect(c("ExpAvg", "FairM", "FairZ", "Measure", "SE"), names(tab))] <- NA_real_
      tab$InferenceStatus <- "review_required"
      tab$InferenceReason <- reason
      tab
    }
    x$stacked <- withhold(x$stacked)
    x$raw_by_facet <- lapply(x$raw_by_facet, withhold)
    return(x)
  }
  if (is.null(scores) || is.null(fit) || is.null(x[["reference_plan"]]))
    stop("Cannot verify this saved Fair Average table. Recreate fair_average_table() from the original fit.",
         call. = FALSE)
  level <- NULL
  if (any(c("Lower", "Upper", "Level") %in% names(scores))) {
    level <- unique(scores[["Level"]])
    .mfrm_validate_interval_level(level)
  }
  x$reference_scores <- .mfrm_checked_reference_scores(x, level)
  old <- x$stacked
  observed <- fair_average_table(fit, facets = unique(old$Facet))
  if (!identical(old$Facet, observed$stacked$Facet) || !identical(old$Level, observed$stacked$Level))
    stop("Saved facet levels disagree with the calibration. Recreate fair_average_table().", call. = FALSE)
  # Older tables stored transformed measures but not umean or uscale.
  for (nm in c("Measure", "SE")) {
    ok <- is.finite(observed$stacked[[nm]])
    observed$stacked[[nm]][ok] <- old[[nm]][ok]
    for (key in names(observed$raw_by_facet))
      observed$raw_by_facet[[key]][[nm]] <- observed$stacked[[nm]][old$Facet == key]
  }
  x$stacked <- observed$stacked
  x$raw_by_facet <- observed$raw_by_facet
  x$readiness <- observed$readiness
  x$person_intervals <- observed[["person_intervals"]]
  x
}

.mfrm_fair_notice <- function(x) {
  if (is.null(x[["readiness"]]))
    return("Saved table without calibration status. Regenerate from the original fit before use.")
  if (!is.null(x$reference_scores) && is.null(x$reference_scores$InferenceReason))
    return("Saved reference scores predate person-level interval checks. Recreate the table before use.")
  if (!isTRUE(x$readiness$ready))
    return(paste("Calibration requires review:", paste(x$readiness$reason_codes, collapse = ", ")))
  .mfrm_person_hold_note(x)
}

mfrm_fair_reference_score_fit <- function(fit) .mfrm_validate_fit(fit)

# At a fixed person total, transferring one point between two ratings
# relates steps a and b whenever the other ratings can absorb the remainder.
# Swapping those two ratings separates step changes from location changes.
.mfrm_cml_shared_steps <- function(enc) {
  K <- enc$n_cat - 1L
  if (K == 1L) return(TRUE)
  totals <- rowsum(cbind(score = enc$score0, count = 1L), enc$person0)
  lo <- pmax(1, totals[, 1L] - (totals[, 2L] - 2L) * K)
  hi <- pmin(2L * K - 1L, totals[, 1L])
  keep <- lo <= hi
  # A transfer between steps a and b requires a + b - 1 points.
  available <- cumsum(tabulate(lo[keep], 2L * K) - tabulate(hi[keep] + 1L, 2L * K)) > 0
  link <- matrix(available[outer(seq_len(K), seq_len(K), "+") - 1L], K)
  diag(link) <- TRUE
  all(.mfrm_bound_components(Matrix::Matrix(link, sparse = TRUE)) == 1L)
}

# Determine whether an MML structural likelihood boundary involves any facet
# or population-covariate location direction (as opposed to purely unobserved
# step categories). When lpSolve returns a step-only recession direction on a
# dataset that has both an unused category and a separated rater, a second LP
# with step columns omitted tests the non-step location cone directly.
.mfrm_mml_has_location_boundary <- function(fit, audit = NULL) {
  if (!identical(fit$method, "MML") || isTRUE(fit$control$facet_l2_pen > 0)) return(FALSE)
  if (is.null(audit)) audit <- .mfrm_current_boundary(fit)
  if (!isTRUE(audit$detected)) return(FALSE)
  e <- fit$encoding
  lay <- fit$xi_layout
  if (is.null(lay) || !length(audit$direction)) return(TRUE)
  active_f <- which(lay$facet_len > 0L)
  if (isTRUE(fit$control$interaction_l2_pen > 0) &&
      length(e$facet_is_interaction) == length(e$facets)) {
    active_f <- active_f[e$facet_is_interaction[active_f] == 0L]
  }
  f_cols <- if (length(active_f)) sum(lay$facet_len[active_f]) else 0L
  s_cols <- lay$step_len
  facet_dir <- f_cols > 0L &&
    any(abs(audit$direction[seq_len(min(f_cols, length(audit$direction)))]) > 1e-6)
  if (facet_dir) return(TRUE)
  pop_start <- f_cols + s_cols
  if (length(audit$direction) > pop_start && identical(e$pop_mode, 1L) &&
      is.matrix(e$pop_X_mat) && ncol(e$pop_X_mat) > 1L) {
    pop_cols <- (pop_start + 1L):min(length(audit$direction), pop_start + ncol(e$pop_X_mat))
    if (length(pop_cols) != ncol(e$pop_X_mat)) return(TRUE)
    pop_shift <- drop(e$pop_X_mat %*% audit$direction[pop_cols])
    if (length(pop_shift) > 0L && diff(range(pop_shift)) > 1e-6) return(TRUE)
  }
  sc <- .mfrm_structural_contrasts(fit)
  D <- sc$contrasts
  if (!length(D) || !nrow(D) || !length(sc$step_cols)) return(FALSE)
  keep_cols <- setdiff(seq_len(ncol(D)), sc$step_cols)
  if (!length(keep_cols)) return(FALSE)
  D_f <- D[, keep_cols, drop = FALSE]
  qf <- ncol(D_f)
  lp_f <- lpSolve::lp("max", c(colSums(D_f), -colSums(D_f)),
                      rbind(cbind(D_f, -D_f), diag(2L * qf)),
                      c(rep(">=", nrow(D_f)), rep("<=", 2L * qf)),
                      c(rep(0, nrow(D_f)), rep(1, 2L * qf)))
  if (lp_f$status != 0L) return(TRUE)
  df_dir <- lp_f$solution[seq_len(qf)] - lp_f$solution[qf + seq_len(qf)]
  cf <- drop(D_f %*% df_dir)
  min(cf) >= -1e-8 && max(cf) > 1e-6 && sum(cf) > 1e-6
}

# Fitted probabilities also enter the information matrix. Check identifiability
# without calling predict(), refitting, or changing the working coefficients.
.mfrm_score_support <- function(fit, rows = NULL, person = NULL) {
  e <- fit$encoding
  if (!fit$model %in% c("RSM", "PCM", "GPCM") ||
      !fit$method %in% c("JML", "CML", "MML") ||
      (!is.null(fit$error) && nzchar(fit$error))) return(NULL)
  n <- if (is.null(rows)) e$n_person else length(rows$offset)
  hold <- function(reason) list(blocked = rep(TRUE, n), location = rep(TRUE, n), reason = reason)
  lay <- fit$xi_layout
  if (fit$method == "MML") {
    if (.mfrm_mml_has_location_boundary(fit)) return(hold("no_finite_calibration"))
    flat_basis <- .mfrm_current_location_rank(fit)$population_flat
    if (!length(flat_basis)) return(NULL)
  } else {
    if (fit$method == "JML" && isTRUE(fit$control$facet_l2_pen > 0)) return(NULL)
    audit <- .mfrm_current_boundary(fit)
    if (isTRUE(audit$detected)) return(hold("no_finite_calibration"))
    if (fit$method == "JML" && isTRUE(fit$control$interaction_l2_pen > 0)) return(NULL)
    if (fit$method == "JML" && length(audit$flat)) {
      if (!identical(audit$status, "structural_nonidentification"))
        return(hold("calibration_not_verified"))
      flat_basis <- audit$flat / audit$units
    } else {
      rank <- .mfrm_current_location_rank(fit)
      if (rank$rank == rank$columns) return(NULL)
      if (fit$method == "CML") {
        if (identical(audit$status, "information_unavailable"))
          audit <- .mfrm_cml_boundary(fit, require_covariance = FALSE)
        if (isTRUE(audit$detected)) return(hold("no_finite_calibration"))
        if (!identical(audit$status, "no_conditional_recession_detected"))
          return(hold("calibration_not_verified"))
      }
      if (fit$method == "CML" && (fit$model == "PCM" || e$n_step_groups > 1L)) {
        flat_basis <- rank$conditional_flat %||% .mfrm_cml_flat(fit)
        if (ncol(flat_basis) < rank$columns - rank$rank) return(hold("calibration_not_verified"))
      } else {
        if (fit$method == "CML" && (e$step_cat_min != 0L || e$step_cat_max != e$n_cat - 1L ||
                                     !.mfrm_cml_shared_steps(e)))
          return(hold("step_locations_not_verified"))
        r <- .mfrm_conditional_location_rank(fit, return_basis = TRUE)
        flat_basis <- if (!r$rank) diag(r$columns) else
          qr.Q(qr(r$basis), complete = TRUE)[, seq_len(r$columns) > r$rank, drop = FALSE]
      }
    }
    if (nrow(flat_basis) > lay$step_start &&
        any(abs(flat_basis[lay$step_start + seq_len(lay$step_len), , drop = FALSE]) > 1e-8))
      return(hold("step_locations_not_verified"))
  }
  # Compare the change in a target offset to that in the person's calibration
  # rows along every direction of constant likelihood. Given theta cannot move.
  calibration <- matrix(0, e$n_obs, ncol(flat_basis))
  target <- matrix(0, n, ncol(flat_basis))
  for (f in seq_along(e$facets)) {
    cols <- lay$facet_start[f] + seq_len(lay$facet_len[f])
    delta <- e$facet_signs[f] * .mfrm_facet_basis(e, f) %*% flat_basis[cols, , drop = FALSE]
    calibration <- calibration + delta[e$facet_mat0[, f] + 1L, , drop = FALSE]
    if (is.null(rows)) {
      target <- sweep(target, 2L, colMeans(delta), "+")
    } else {
      target <- target + delta[rows$index0[[f]] + 1L, , drop = FALSE]
    }
  }
  if (identical(e$slope_formula, 1L)) {
    calibration <- calibration / fit$alpha_obs
    target <- target / if (is.null(rows)) .mfrm_fair_alpha(fit) else rows$alpha
  }
  moves <- function(x) rowSums(!is.finite(x) | abs(x) > 1e-8) > 0L
  if (is.null(rows)) person <- seq_len(n)
  if (is.null(person)) return(list(blocked = moves(target), reason = "unidentified_prediction"))
  p <- e$person0 + 1L
  shifts <- calibration[match(seq_len(e$n_person), p), , drop = FALSE]
  # Extreme totals contribute no within-person constraints. A single shift
  # must still cancel on every rating used to score that person.
  unstable <- unique(p[moves(calibration - shifts[p, , drop = FALSE])])
  shifts[unstable, ] <- NA_real_
  shifts[which(is.finite(e$person_anchor)), ] <- 0
  list(blocked = moves(target - shifts[person, , drop = FALSE]), location = moves(shifts),
       reason = "unidentified_prediction")
}

.mfrm_checked_persons <- function(fit, support = .mfrm_score_support(fit),
                                  readiness = fit$readiness) {
  pt <- fit$person
  if (.mfrm_gmfrm_unidentified(fit, readiness)) pt <- .mfrm_clear_fair_scores(pt)
  if (nzchar(.mfrm_person_record_hold(fit)) || .mfrm_failed_calibration(fit, readiness) ||
      any(.mfrm_point_reviews %in% readiness$reason_codes)) {
    fields <- intersect(c("ModelSE", "RealSE", "ConditionalSE", "PosteriorSD", "WLE_SE"), names(pt))
    pt[fields] <- NA_real_
  }
  if ("ShrunkSE" %in% names(pt)) {
    if (!isTRUE(readiness$ready)) pt$ShrunkSE[] <- NA_real_
    pt$ShrunkSE[nzchar(.mfrm_person_interval_reason(fit))] <- NA_real_
  }
  if ("PosteriorSD" %in% names(pt))
    pt$PosteriorSD[.mfrm_person_quadrature_blocked(fit, eap = TRUE)] <- NA_real_
  pending <- .mfrm_person_quadrature_blocked(fit)
  if (any(pending)) {
    pt[pending, c("ModelSE", "RealSE", "FairM", "FairZ")] <- NA_real_
    pt$MeasureState[pending] <- "person_quadrature_not_verified"
  }
  if (is.null(support)) return(pt)
  pt$FairM[support$blocked] <- NA_real_
  if ("MeasureState" %in% names(pt)) {
    pt$MeasureState[support$blocked] <- "support_blocked"
  }
  fields <- intersect(c("FairZ", "Estimate", "ModelSE", "RealSE", "ConditionalSE",
                        "EAP", "PosteriorSD", "WLE", "WLE_SE"), names(pt))
  pt[support$location, fields] <- NA_real_
  if ("WLEStatus" %in% names(pt)) pt$WLEStatus[support$location] <- support$reason
  pt
}

.mfrm_score_message <- function(reason, interactions) {
  why <- switch(reason,
    no_finite_calibration = "The model has no finite calibration.",
    unidentified_prediction = "Different calibrations fit the ratings equally well but give different predictions.",
    step_locations_not_verified = "The rating steps could not be verified.",
    "The calibration could not be verified.")
  paste(why, .mfrm_review_action(reason, interactions))
}


mfrm_fair_reference_plan <- function(fit, plan) {
    mfrm_fair_reference_score_fit(fit)
    facets <- fit$encoding$base_facets
    levels <- stats::setNames(fit$encoding$facet_levels, fit$encoding$facets)
    .mfrm_validate_reference_plan(plan, facets, levels)
}

# All scoring engines must use the same cells, ID conversion and normalized weights.
.mfrm_validate_reference_plan <- function(plan, facets, levels) {
    if (any(c("Weight", "NormalizedWeight") %in% facets))
        stop("The reference plan reserves the column names 'Weight' and 'NormalizedWeight'.", call. = FALSE)
    if (!is.data.frame(plan) || !nrow(plan) || anyDuplicated(names(plan)) || !setequal(setdiff(names(plan),
        "Weight"), facets))
        stop("`reference_plan` must contain every fitted facet and optional Weight only.", call. = FALSE)
    out <- as.data.frame(plan[facets], stringsAsFactors = FALSE)
    for (f in facets) {
        x <- plan[[f]]
        label <- trimws(.mfrm_id_labels(x, f))
        if (!(is.character(x) || is.factor(x) || is.numeric(x)) || anyNA(label) ||
            any(!nzchar(label) | !label %in% levels[[f]]))
            stop("Unknown or invalid reference-plan level in facet `", f, "`.", call. = FALSE)
        out[[f]] <- label
    }
    if (anyDuplicated(out))
        stop("Use weights for duplicate reference-plan cells.", call. = FALSE)
    w <- plan[["Weight"]] %||% rep(1, nrow(out))
    if (!is.numeric(w) || is.complex(w) || !is.null(dim(w)) || any(!is.finite(w)) || any(w <= 0))
        stop("Reference-plan weights (Weight) must be finite and positive.", call. = FALSE)
    out$Weight <- w
    out$NormalizedWeight <- (w/max(w))/sum(w/max(w))
    if (any(out$NormalizedWeight == 0))
        stop("Weight range is too wide for positive normalized weights.", call. = FALSE)
    out
}

# A calibration can be ready while a particular score has no interval.
# Keep the same per-person reasons for confint, reports and reference plans.
.mfrm_person_interval_reason <- function(fit, records = TRUE) {
    pt <- fit$person
    why <- rep("", nrow(pt))
    why[!is.finite(pt$Estimate)] <- "nonfinite_person_measure"
    if (identical(fit$score_method, "WLE")) {
        failed <- !is.finite(pt$Estimate) & !is.na(pt$WLEStatus)
        why[failed] <- pt$WLEStatus[failed]
    }
    why[.mfrm_extreme_person(fit)] <- "extreme_person_score"
    why[.mfrm_person_quadrature_blocked(fit)] <- "person_quadrature_not_verified"
    why[which(pt$MeasureState == "unobserved")] <- "no_usable_ratings"
    why[which(is.finite(fit$encoding$person_anchor))] <- "fixed_by_design"
    if (records) why[!nzchar(why)] <- .mfrm_person_record_hold(fit)
    why
}

mfrm_fair_reference_scores <- function(fit, plan, level = NULL) {
    .mfrm_validate_fit(fit)
    state <- .mfrm_readiness(fit)
    pt <- fit$person
    reason <- .mfrm_person_interval_reason(fit, records = FALSE)
    fixed <- reason == "fixed_by_design"
    theta <- pt$Estimate
    theta[nzchar(reason) & !fixed] <- NA_real_
    reason[!nzchar(reason)] <- .mfrm_person_record_hold(fit)
    eval_plan <- function(theta) .mfrm_reference_expected(fit, plan, theta)
    # A descriptive fitted mean on retained ratings can still be computed.
    # No interval or decision follows from this observation-process exception.
    loss_only <- length(fit$encoding[["observation_hold"]]) &&
        !length(setdiff(state$reason_codes, fit$encoding[["observation_hold"]]))
    score <- if (state$ready || loss_only) eval_plan(theta) else rep(NA_real_, nrow(pt))
    status <- paste0(tolower(pt$ScoreMethod %||% fit$score_method), "_plug_in_estimate")
    status <- rep_len(status, nrow(pt))
    status[nzchar(reason)] <- reason[nzchar(reason)]
    if (!state$ready) {
        status[] <- if (loss_only) "descriptive_only" else "unavailable_calibration"
        reason <- vapply(reason, function(r)
            paste(unique(c(r[nzchar(r)], state$reason_codes)), collapse = "; "), "")
    }
    out <- data.frame(Person = pt$Person, Estimate = score, Status = status,
        Target = "common_plan_expected_average", Units = "original_score",
        Uncertainty = "not_computed", InferenceReason = reason, stringsAsFactors = FALSE)
    if (!is.null(level)) {
        out$Lower <- out$Upper <- NA_real_
        if (state$ready) {
            # The curve is held fixed. In particular the Jeffreys model SE
            # includes calibration variation only in the ability direction.
            if (identical(fit$method, "JML_jeffreys")) {
                if (length(pt$ConditionalSE) != nrow(pt))
                    stop("Conditional person SEs are missing. Refit before requesting Fair intervals.", call. = FALSE)
                fit$person$ModelSE <- pt$ConditionalSE
            }
            bounds <- stats::confint(fit, component = "person", level = level)
            out$Lower <- eval_plan(bounds[, 1L])
            out$Upper <- eval_plan(bounds[, 2L])
        }
        out$Level <- level
        basis <- if (identical(fit$score_method, "EAP"))
            "conditional_normal_posterior_approximation"
        else "conditional_normal_ability_interval"
        available <- is.finite(out$Lower) & is.finite(out$Upper)
        out$Uncertainty <- ifelse(available, basis, "unavailable")
        records <- .mfrm_glance_person(fit, state)
        out$PersonIntervalStatus <- ifelse(fixed, "fixed_by_design",
            ifelse(available, records$status, "withheld"))
        out$PersonIntervalReason <- records$reason
        out$InferenceReason[!available & !nzchar(reason)] <- "conditional_interval_unavailable"
    }
    out
}

.mfrm_reference_expected <- function(fit, plan, theta) {
    nd <- plan[fit$encoding$base_facets]
    out <- rep(NA_real_, length(theta))
    ok <- which(is.finite(theta))
    batch <- max(1L, as.integer(50000/nrow(plan)))
    starts <- if (length(ok))
        seq.int(1L, length(ok), by = batch)
    else integer()
    for (start in starts) {
        ids <- ok[seq.int(start, min(length(ok), start + batch - 1L))]
        block <- nd[rep(seq_len(nrow(plan)), length(ids)), , drop = FALSE]
        attr(block, ".mfrm_theta") <- rep(theta[ids], each = nrow(plan))
        score <- matrix(predict(fit, block, type = "response"), nrow = nrow(plan))
        out[ids] <- drop(crossprod(plan$NormalizedWeight, score))
    }
    out
}

.mfrm_fair_alpha <- function(fit) {
  a <- fit$alpha_obs
  w <- fit$encoding$weight
  keep <- is.finite(a) & a > 0 & w > 0
  if (any(keep)) exp(stats::weighted.mean(log(a[keep]), w[keep])) else 1
}

# Use the same allowed step groups for an individual's ratings and the pooled ruler.
.mfrm_fair_mix <- function(enc, rows = NULL) {
  if (is.null(rows)) {
    totals <- rowsum(enc$weight, enc$step_group0 + 1L, reorder = FALSE)
    mix <- numeric(enc$n_step_groups)
    mix[as.integer(rownames(totals))] <- totals[, 1L] / sum(totals)
    return(mix)
  }
  group <- enc$step_group0[rows] + 1L
  weight <- enc$weight[rows]
  w <- vapply(seq_len(enc$n_step_groups), function(g) sum(weight[group == g]), numeric(1))
  w / sum(w)
}

.mfrm_person_fair_curve <- function(fit, facet_estimates = fit$facets$Estimate) {
  enc <- fit$encoding
  sc <- fit$step_cumulative
  # Fair(M) neutralizes facet locations, uses the geometric reference slope,
  # and averages expected scores over each person's weighted step-group mix.
  base <- sum(vapply(enc$facets, function(fc) {
    values <- if (fc %in% enc$base_facets) facet_estimates[fit$facets$Facet == fc] else
      fit$interactions$Estimate[fit$interactions$Interaction == fc]
    values <- values[is.finite(values)]
    enc$facet_signs[match(fc, enc$facets)] * if (length(values)) mean(values) else 0
  }, numeric(1)))
  alpha <- .mfrm_fair_alpha(fit)
  function(theta, mix) {
    active <- which(mix > 0)
    sum(vapply(active, function(g) {
      k <- seq.int(enc$step_cat_min[g], enc$step_cat_max[g])
      cum <- sc[g, k + 1L]
      lin <- if (enc$slope_formula == 1L) alpha * theta + base else alpha * (theta + base)
      lp <- (k - min(k)) * lin - if (enc$slope_formula == 1L) cum else alpha * cum
      p <- exp(lp - max(lp)); p <- p / sum(p)
      mix[g] * sum(.mfrm_rating_values(enc)[k + 1L] * p)
    }, numeric(1)))
  }
}


# Build per-person step-group mixes, attainable Fair(M) bounds, and the
# Fair(M) expectation curve once per call.
.mfrm_person_fair_bounds <- function(fit, blocked) {
  enc <- fit$encoding
  active_rows <- which(enc$weight > 0)
  by_person <- split(active_rows, factor(enc$person0[active_rows] + 1L, levels = seq_along(blocked)))
  raw_mixes <- lapply(seq_along(blocked), function(i) {
    if (blocked[i] || !length(by_person[[i]])) return(NA_real_)
    .mfrm_fair_mix(enc, by_person[[i]])
  })
  # Hexadecimal doubles preserve distinct weights even a single bit apart.
  keys <- vapply(raw_mixes, function(w) paste(sprintf("%a", w), collapse = ","), "")
  group <- match(keys, unique(keys))
  uniq_mixes <- raw_mixes[!duplicated(keys)]
  bounds_lo <- numeric(length(uniq_mixes))
  bounds_hi <- numeric(length(uniq_mixes))
  for (g in seq_along(uniq_mixes)) {
    mix <- uniq_mixes[[g]]
    if (any(!is.finite(mix))) {
      bounds_lo[g] <- bounds_hi[g] <- NA_real_
    } else {
      active <- which(mix > 0)
      grades <- .mfrm_rating_values(enc)
      bounds_lo[g] <- sum(mix[active] * grades[enc$step_cat_min[active] + 1L])
      bounds_hi[g] <- sum(mix[active] * grades[enc$step_cat_max[active] + 1L])
    }
  }
  expected <- .mfrm_person_fair_curve(fit)
  list(
    min = bounds_lo[group],
    max = bounds_hi[group],
    mixes = uniq_mixes,
    group = group,
    raw_mixes = raw_mixes,
    bounds_lo = bounds_lo,
    bounds_hi = bounds_hi,
    curve = expected,
    inverse = function(ct) {
      vapply(seq_along(uniq_mixes), function(g) {
        mix <- uniq_mixes[[g]]
        if (any(!is.finite(mix))) return(NA_real_)
        if (ct <= bounds_lo[g] || ct >= bounds_hi[g]) return(NA_real_)
        width <- 8
        while (width < 1e6 && (expected(-width, mix) > ct || expected(width, mix) < ct)) width <- width * 2
        tryCatch(stats::uniroot(function(th) expected(th, mix) - ct,
                                c(-width, width), tol = 1e-9)$root,
                 error = function(e) NA_real_)
      }, numeric(1))[group]
    }
  )
}

# Invert the observed-plan curves once per distinct mix and cut. Each call
# returns a vector in person order, including any withheld scores.
.mfrm_fair_thresholds <- function(fit, blocked) {
  .mfrm_person_fair_bounds(fit, blocked)$inverse
}
