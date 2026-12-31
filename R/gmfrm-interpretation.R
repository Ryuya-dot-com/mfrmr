# The local step audit and the likelihood boundary both matter. Optimizer
# convergence by itself does not establish a finite, identified calibration.
.mfrm_gmfrm_unidentified <- function(fit, readiness = fit[["readiness"]] %||% .mfrm_readiness(fit)) {
  identical(fit$model, "GPCM") && any(readiness$reason_codes %in% c(
    "structural_likelihood_boundary", "structural_nonidentification", "unobserved_step_category"))
}

# A common multiplier cancels from within-family ratios. A geometric mean
# close to one is not evidence that the fit constrained it to one. Inspect
# the actual affine log-slope basis, including any fixed levels.
.mfrm_slope_display <- function(fit, readiness = .mfrm_readiness(fit)) {
  sl <- fit$slopes
  if (!NROW(sl)) return(sl)
  rd <- .mfrm_test_readiness(fit, readiness)
  enc <- fit$encoding
  sl$FamilyGM <- sl$RelativeSlope <- NA_real_
  sl$ScaleConstraint <- "Unknown"
  sl$InferenceStatus <- rd$status
  sl$InferenceReason <- paste(rd$reason_codes, collapse = "; ")
  fixed <- rep(FALSE, nrow(sl))
  unidentified <- .mfrm_gmfrm_unidentified(fit, rd)
  unusable <- unidentified || any(rd$reason_codes %in% c("optimizer_not_converged",
    "solver_error", "nonfinite_calibration", "population_variance_not_resolved"))
  for (rows in split(seq_len(nrow(sl)), sl$Facet)) {
    facet <- as.character(sl$Facet[rows[1L]])
    i <- match(facet, enc$slope_facets)
    lev <- enc$facet_levels[[match(facet, enc$facets)]]
    ix <- match(sl$Level[rows], lev)
    if (!is.na(i) && !anyNA(ix) && length(enc$slope_B) >= i) {
      B <- enc$slope_B[[i]]
      fixed[rows] <- rowSums(abs(B))[ix] == 0
      sl$ScaleConstraint[rows] <- if (all(abs(colSums(B)) < 1e-10)) {
        paste("GM fixed at", format(signif(exp(mean(enc$slope_d0[[i]])), 5L), trim = TRUE))
      } else if (any(fixed[rows])) "Anchored levels" else "GM free"
    }
    a <- sl$Estimate[rows]
    if (unusable || length(lev) != length(rows) || anyNA(ix) || anyDuplicated(ix) ||
        !all(is.finite(a) & a > 0)) next
    log_gm <- mean(log(a))
    sl$FamilyGM[rows] <- exp(log_gm)
    sl$RelativeSlope[rows] <- exp(log(a) - log_gm)
  }
  sl$InferenceStatus[fixed] <- "fixed_by_design"
  sl$InferenceReason[fixed] <- paste(c("fixed_by_design", rd$reason_codes), collapse = "; ")
  review <- identical(.mfrm_joint_wald(fit, rd), "review")
  withheld <- fixed | (!isTRUE(rd$ready) && !review)
  for (nm in intersect(c("ModelSE", "SandwichSE"), names(sl))) sl[[nm]][withheld] <- NA_real_
  if (unusable) {
    sl$LogEstimate[!fixed] <- sl$Estimate[!fixed] <- NA_real_
  }
  sl
}

.mfrm_slope_note <- function(fit, readiness = .mfrm_readiness(fit)) {
  if (!NROW(fit$slopes)) return(NULL)
  rd <- .mfrm_test_readiness(fit, readiness)
  c("Slopes depend on the fitted unit. Relative slopes divide by the within-facet geometric mean and do not grade quality.",
    if (rd$ready) "Intervals refer to fitted slopes. Coverage can fall below nominal in sparse panels."
    else if (identical(.mfrm_joint_wald(fit, rd), "review"))
      "Review only (scale_weakly_identified). Intervals refer to fitted slopes."
    else sprintf("Inference withheld (%s).", paste(rd$reason_codes, collapse = ", ")))
}
