# Use the same residual aggregation for the observed fit and every simulated refit.
.mfrm_residual_pcas <- function(enc, residual, mode, max_factors) {
  if (mode == "none") return(NULL)
  cols <- enc$base_facets
  if (any(c("Person", "StdResidual") %in% cols))
    stop("Person and StdResidual are reserved facet names for residual PCA.", call. = FALSE)
  obs <- data.frame(Person = enc$person_levels[enc$person0 + 1L],
                    enc$retained_data[cols], StdResidual = residual, check.names = FALSE)
  list(overall = if (mode != "facet") compute_pca_overall(obs, cols, max_factors),
       facet = if (mode != "overall") compute_pca_by_facet(obs, cols, max_factors))
}

.mfrm_pca_targets <- function(pcs) {
  results <- c(if (!is.null(pcs$overall)) list(pcs$overall), pcs$facet)
  facets <- c(if (!is.null(pcs$overall)) "", names(pcs$facet))
  data.frame(Scope = ifelse(nzchar(facets), "facet", "overall"), Facet = facets,
    Eigenvalue = vapply(results, function(z) z$pca$values[1L] %||% NA_real_, numeric(1)),
    Reason = vapply(results, function(z) z$error %||% "", character(1)),
    row.names = NULL, stringsAsFactors = FALSE)
}

.mfrm_pca_reference <- function(fit, readiness, observed, mode, reps, seed, patterns = NULL) {
  targets <- function(pcs, gap) {
    tab <- .mfrm_pca_targets(pcs)
    names(tab)[3L] <- "Value"
    if (is.null(gap)) return(tab)
    rbind(tab, data.frame(Scope = "paired", Facet = "", Value = gap$Gap, Reason = gap$Reason))
  }
  tab <- targets(observed, patterns$residual_gap)
  tab$Requested <- reps
  tab$Attempted <- 0L
  tab$Converged <- 0L
  tab$Ready <- 0L
  tab$Usable <- 0L
  tab$Median <- NA_real_
  tab$Upper95 <- NA_real_
  tab$AtLeastObserved <- NA_integer_
  tab$UpperTail <- NA_real_
  tab <- tab[c(setdiff(names(tab), "Reason"), "Reason")]
  enc <- fit$encoding
  reason <- if (!readiness$ready) {
    paste("Calibration requires review:", paste(readiness$reason_codes, collapse = ", "))
  } else if (fit$method != "MML" || !fit$model %in% c("RSM", "PCM") ||
             !is.null(fit$facets$MLEEstimate) || length(enc$interaction_meta)) {
    "Population reference requires an additive MML RSM or PCM without empirical Bayes adjustment."
  }
  # Both statistics use the same fitted samples. Keep their units and results separate.
  output <- function(tab, draws) {
    extract <- function(d, gap) {
      if (!nrow(d)) return(d)
      out <- d[(d$Scope == "paired") == gap, , drop = FALSE]
      names(out)[names(out) == "Value"] <- if (gap) "Gap" else "Eigenvalue"
      if (gap) out <- out[setdiff(names(out), c("Scope", "Facet"))]
      rownames(out) <- NULL
      out
    }
    ans <- list(summary = extract(tab, FALSE), replicates = extract(draws, FALSE),
                seed = seed, rng_kind = RNGkind())
    if (!is.null(patterns)) {
      ans$gap_summary <- extract(tab, TRUE)
      ans$gap_replicates <- extract(draws, TRUE)
    }
    ans
  }
  unavailable <- function(reason) {
    warning("Residual PCA reference unavailable. ", reason, call. = FALSE)
    tab$Reason <- trimws(paste(tab$Reason, reason))
    output(tab, data.frame())
  }
  if (!is.null(reason)) return(unavailable(reason))

  # A failed refit affects every target. A failed correlation matrix affects only its own target.
  one <- function(scores, i) {
    x <- tab[c("Scope", "Facet")]
    x$Replicate <- i
    x$Converged <- x$Ready <- FALSE
    x$Value <- NA_real_
    warnings <- character()
    result <- tryCatch(withCallingHandlers({
      refit <- .mfrm_refit_scores(fit, scores)
      e <- refit$encoding
      x$Converged <- isTRUE(refit$converged)
      x$Ready <- isTRUE(refit$readiness$ready)
      if (x$Ready[1L]) {
        residual <- stats::residuals(refit, type = "pearson")
        gap <- if (!is.null(patterns))
          .mfrm_paired_residuals(patterns$plan, residual, e$score0, TRUE)$residual_gap
        pc <- targets(.mfrm_residual_pcas(e, residual, mode, 1L), gap)
        x$Value <- pc$Value
        x$Reason <- pc$Reason
      } else {
        x$Reason <- paste(refit$readiness$reason_codes, collapse = ", ")
      }
      x
    }, warning = function(w) {
      warnings <<- c(warnings, conditionMessage(w))
      invokeRestart("muffleWarning")
    }), error = function(e) {
      x$Reason <- conditionMessage(e)
      x
    })
    result$Warning <- paste(unique(warnings), collapse = " / ")
    result
  }

  draws <- tryCatch(.mfrm_population_draws(fit, reps, seed, one), error = identity)
  if (inherits(draws, "error")) return(unavailable(conditionMessage(draws)))
  tab$Attempted <- reps
  for (i in seq_len(nrow(tab))) {
    x <- draws[draws$Scope == tab$Scope[i] & draws$Facet == tab$Facet[i], ]
    tab$Converged[i] <- sum(x$Converged)
    tab$Ready[i] <- sum(x$Ready)
    v <- sort(x$Value[is.finite(x$Value)])
    n <- length(v)
    tab$Usable[i] <- n
    if (n) {
      tab$Median[i] <- stats::median(v)
      # A single extreme order statistic is not a stable 95th percentile.
      if (n == reps && n >= .mfrm_reference_minimum && is.finite(tab$Value[i])) {
        tab$Upper95[i] <- v[ceiling(0.95 * (n + 1))]
      } else if (!nzchar(tab$Reason[i])) {
        tab$Reason[i] <- if (n != reps) "Upper95 withheld for incomplete refits." else
          sprintf("Upper95 requires at least %d usable refits and a finite observed value.", .mfrm_reference_minimum)
      }
      if (is.finite(tab$Value[i])) {
        tab$AtLeastObserved[i] <- sum(v >= tab$Value[i])
        tab$UpperTail[i] <- (1 + tab$AtLeastObserved[i]) / (n + 1)
      }
    } else if (!nzchar(tab$Reason[i])) {
      tab$Reason[i] <- "No usable refits. See replicates for reasons."
    }
  }
  missing <- tab$Usable < reps | !is.finite(tab$Value)
  if (any(missing & tab$Scope != "paired"))
    warning("Some residual PCAs were unavailable. See pca_reference for usable counts and reasons.", call. = FALSE)
  if (any(missing & tab$Scope == "paired"))
    warning("Some paired residual comparisons were unavailable. See rating_patterns for details.", call. = FALSE)
  if (!any(missing) && reps < .mfrm_reference_minimum)
    warning("Upper95 requires at least ", .mfrm_reference_minimum,
            " usable refits. Tail frequencies from few simulations are coarse.", call. = FALSE)
  output(tab, draws)
}

# Never present a saved extreme order statistic as a current reference limit.
.mfrm_reference_check <- function(tab) {
  if (!NROW(tab) || !"Upper95" %in% names(tab)) return(tab)
  keep <- if (all(c("Requested", "Usable") %in% names(tab)))
    tab$Usable >= .mfrm_reference_minimum & tab$Usable == tab$Requested else FALSE
  bad <- is.finite(tab$Upper95) & (is.na(keep) | !keep)
  if (any(bad)) {
    tab$Upper95[bad] <- NA_real_
    tab$Reason[bad] <- "Saved Upper95 withheld. Repeat with at least 2000 complete refits."
  }
  tab
}
