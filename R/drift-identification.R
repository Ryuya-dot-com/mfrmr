# A shift in severity + fixed facets - population mean leaves all response
# probabilities unchanged if it vanishes at the observed assignments.
# Centered steps sum to zero, so neither PCM nor RSM adds a location column.
# Use the fitted constraint map, before adding any rater or drift priors.
.drift_location_design <- function(layout, n_wave) {
    k <- layout$n_beta_tilde
    loc <- seq_len(k + layout$n_facet_tilde)
    free <- c(seq_len(layout$n_beta_free + layout$n_facet_free),
              if (layout$est_pop_mean) layout$pop_mean_free_idx)
    p <- length(free)
    out <- list(columns = p, rank = p)
    if (!p || (!layout$has_facets && length(unique(layout$loc_idx0)) == k)) return(out)
    C <- if (is.null(layout$C)) diag(p) else layout$C[loc, free, drop = FALSE]
    cell <- unique(matrix(layout$loc_idx0 + 1L, ncol = layout$n_loc_blocks, byrow = TRUE))
    X <- C[cell[, 1L], , drop = FALSE]
    for (j in seq_along(layout$f_names))
        X <- X + C[cell[, j + 1L], , drop = FALSE]
    if (layout$est_pop_mean) X[, p] <- X[, p] - 1
    decomp <- svd(X, nu = 0L, nv = p)
    out$rank <- sum(decomp$d > max(decomp$d) * 1e-10)
    if (out$rank == p) return(out)
    null <- decomp$v[, seq_len(p) > out$rank, drop = FALSE]
    out$aliased <- free[.drift_alias(null)]
    shifts <- C %*% null
    beta <- if (layout$time_mode == "static") rep(seq_len(k), each = n_wave) else seq_len(k)
    out$severity <- shifts[beta, , drop = FALSE]
    out$facets <- shifts[-seq_len(k), , drop = FALSE]
    out$mean <- if (layout$est_pop_mean) null[p, ] else numeric(ncol(null))
    out
}

.drift_alias <- function(shifts) rowSums(shifts^2) > 1e-16

.drift_precision_note <- function(x) {
    mode <- x$settings$drift_mode
    if (identical(mode, "static"))
        return("The static model fixes change at zero by assumption.")
    if (is.null(mode) || !mode %in% c("markov_hetero", "markov_homo", "independent")) return(NULL)
    paste(if (identical(mode, "independent"))
              "Independent waves retain normal severity priors."
          else "Empirical Bayes intervals describe model-based uncertainty.",
          "Change intervals concern fitted waves and do not forecast the next increment.",
          "Lower severity raises expected scores for the same performance.",
          "Verify actual occasion records before drawing conclusions about time.",
          "Shrinkage toward zero can reduce coverage for a large fixed change.",
          "For a planned two-wave RSM comparison with stable references, see ?mfrm_change_design for joint CML.")
}

.drift_design_note <- function(x) {
    reason <- x$checks$LocationIssue
    notes <- c(
        if (identical(reason, "location_design_unknown"))
            "The saved fit lacks the assignment check. Refit the original ratings before interpreting location estimates or changes.",
        if (identical(reason, "location_confounded"))
            paste("The observed assignments confound location effects.",
                  "Check ChangeIdentified for each rater and occasion.",
                  "Unidentified locations or changes are prior-dependent predictions. Cross tasks within rater and wave or supply justified anchors."),
        if (identical(x$checks$RecordIssue, "local_dependence"))
            "Drift inference withheld (local_dependence). The model does not account for halo across criteria. Treat point estimates as descriptive."
    )
    if (length(notes)) paste(notes, collapse = " ")
}

# Endpoint gaps retain their existing model prediction intervals, with no
# screening. Aliasing at observed endpoints is a separate design failure.
.drift_check_locations <- function(x) {
    a <- x$input$location_design
    st <- x$severity_table
    ft <- x$facet_table
    rd <- x$rater_drift_table
    base <- match(st$Rater, rd$Rater)
    first <- which(st$WaveIndex == 1L)[base]
    anchored <- st$Anchored %||% rep(FALSE, nrow(st))
    dynamic <- !identical(x$settings$drift_mode, "static")
    support <- (st$Observed | anchored) & (st$Observed[first] | anchored[first])
    post <- st$WaveIndex > 1L
    unknown <- is.null(a) && any(ft$Constraint != "fixed_anchor")
    sev <- change <- rep(FALSE, nrow(st))
    facet <- rep(FALSE, nrow(ft))
    mean_alias <- FALSE
    if (unknown) {
        sev <- !anchored
        change <- dynamic & post
        facet <- ft$Constraint != "fixed_anchor"
        mean_alias <- isTRUE(x$settings$est_pop_mean)
    } else if (!is.null(a$severity)) {
        sev <- .drift_alias(a$severity)
        change <- .drift_alias(a$severity - a$severity[first, , drop = FALSE])
        facet <- .drift_alias(a$facets)
        mean_alias <- any(abs(a$mean) > 1e-8)
    }
    st$SeverityIdentified <- !sev
    st$ChangeIdentified <- !change
    st$ChangeReason <- ifelse(dynamic & post & !support, "unobserved_endpoint", "")
    ft$LocationIdentified <- !facet
    x$checks$MeanIdentified <- !mean_alias
    x$checks$LocationColumns <- a$columns %||% NA_integer_
    x$checks$LocationRank <- a$rank %||% NA_integer_
    x$checks$AliasedChanges <- sum(post & support & change)
    sev <- sev & st$Observed
    change <- change & support
    issue <- if (unknown) "location_design_unknown" else if (any(c(sev, change, facet, mean_alias)))
        "location_confounded" else ""
    x$checks$LocationIssue <- issue
    x$model_summary$AliasedChanges <- x$checks$AliasedChanges
    st$ChangeReason[change] <- issue
    if (nzchar(issue)) {
        st$ConditionalSE[sev] <- st$TotalSE[sev] <- NA_real_
        st$ChangeConditionalSE[change] <- st$ChangeSE[change] <- st$AbsZ[change] <- NA_real_
        ft$ConditionalSE[facet] <- ft$TotalSE[facet] <- NA_real_
        idx <- cbind(base[sev], st$WaveIndex[sev])
        x$matrices$se_beta_cond[idx] <- x$matrices$se_beta_total[idx] <- NA_real_
        fair_alias <- if (unknown) rep(TRUE, nrow(st)) else
            .drift_alias(sweep(a$severity, 2L, a$mean))
        if (any(fair_alias[!post])) x$person_table$FairM_Wave1 <- NA_real_
        if (any(fair_alias)) x$person_table$FairM_PanelMean <- NA_real_
        if (mean_alias) {
            if (NROW(x$population_table))
                x$population_table$ConditionalSE[1L] <- x$population_table$TotalSE[1L] <- NA_real_
            x$person_table$ThetaPSD <- NA_real_
            x$model_summary$EAPReliability <- NA_real_
            x$checks$person_record_hold <- x$checks$person_record_hold %||% issue
        }
        if (dynamic) {
            rd$NetDriftSE[change[st$WaveIndex == max(st$WaveIndex)]] <- NA_real_
            rd$MaxAbsZ[unique(base[change])] <- NA_real_
            # A drift SD with no supported differences derives from the prior.
            pending <- !seq_len(nrow(rd)) %in% base[post & support & !change]
            if (identical(x$settings$drift_mode, "markov_homo")) pending[] <- all(pending)
            rd$LogSigmaSE[pending] <- NA_real_
            if (is.matrix(x$vcov_hyper)) x$vcov_hyper[pending, ] <- x$vcov_hyper[, pending] <- NA_real_
        }
        for (nm in c("vcov_conditional", "vcov_total")) {
            if (!is.matrix(x[[nm]])) next
            bad <- a$aliased
            if (unknown) {
                # Centered step coordinates and population SD are not locations.
                keep <- grepl("^(step:|population:log_sd$)", rownames(x[[nm]]))
                bad <- setdiff(seq_len(nrow(x[[nm]])), which(keep))
            }
            x[[nm]][bad, ] <- x[[nm]][, bad] <- NA_real_
        }
    }
    rd$NetDriftReason <- st$ChangeReason[st$WaveIndex == max(st$WaveIndex)]
    x$model_summary$LocationIssue <- issue
    x$severity_table <- st
    x$rater_drift_table <- rd
    x$facet_table <- ft
    x
}
