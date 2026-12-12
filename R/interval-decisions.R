# Attach explanations at the same point where each public table is assembled.
.mfrm_contrast_output <- function(intervals, tolerance = NULL) {
  if (!is.data.frame(intervals) || anyDuplicated(names(intervals)) ||
      !all(c("Lower", "Upper", "Status") %in% names(intervals)))
    stop("Supply a contrast result or a table with Lower, Upper and Status.", call. = FALSE)
  lower <- intervals$Lower
  upper <- intervals$Upper
  # CSV readers can assign logical type to an entirely missing numeric column.
  if (is.logical(lower) && is.null(dim(lower)) && all(is.na(lower))) lower <- as.numeric(lower)
  if (is.logical(upper) && is.null(dim(upper)) && all(is.na(upper))) upper <- as.numeric(upper)
  status <- intervals$Status
  if (!is.numeric(lower) || !is.null(dim(lower)) || !is.numeric(upper) || !is.null(dim(upper)) ||
      !(is.character(status) || is.factor(status)) || !is.null(dim(status)))
    stop("Supply numeric interval limits and character or factor status codes.", call. = FALSE)
  provided <- status %in% "provided"
  reason <- as.character(status)
  reason[is.na(reason) | !nzchar(reason)] <- "missing_status"
  if ("Provided" %in% names(intervals)) {
    if (!is.logical(intervals$Provided) || !is.null(dim(intervals$Provided)))
      stop("Provided must be a logical availability flag.", call. = FALSE)
    withheld <- provided & !intervals$Provided %in% TRUE
    reason[withheld] <- "interval_unavailable"
    provided[withheld] <- FALSE
  }
  valid <- provided & is.finite(lower) & is.finite(upper) & lower <= upper
  reason[provided & !valid] <- "invalid_interval"
  intervals$IntervalScope <- rep("Pointwise (unadjusted)", nrow(intervals))
  if (is.null(tolerance)) {
    intervals$Note <- .mfrm_contrast_note(reason)
    return(intervals)
  }
  if (!is.numeric(tolerance) || !is.null(dim(tolerance)) ||
      !length(tolerance) %in% 1:2 || any(!is.finite(tolerance)))
    stop("Supply a finite tolerance or a pair of tolerance limits.", call. = FALSE)
  if (length(tolerance) == 1L) tolerance <- c(-tolerance, tolerance)
  if (tolerance[1L] > 0 || tolerance[2L] < 0)
    stop("The lower tolerance limit must be <= 0 and the upper limit >= 0.", call. = FALSE)
  inside <- valid & lower >= tolerance[1L] & upper <= tolerance[2L]
  above <- valid & lower > tolerance[2L]
  below <- valid & upper < tolerance[1L]

  decision <- rep("hold", nrow(intervals))
  decision[inside] <- "equivalent"
  decision[above | below] <- "review"
  reason[valid] <- "overlaps_tolerance_boundary"
  reason[inside] <- "inside_tolerance"
  reason[above] <- "above_tolerance"
  reason[below] <- "below_tolerance"
  # Keep the explanation last for both newly fitted and saved contrasts.
  intervals$Note <- NULL
  intervals$ToleranceLower <- rep(unname(tolerance[1L]), nrow(intervals))
  intervals$ToleranceUpper <- rep(unname(tolerance[2L]), nrow(intervals))
  intervals$Decision <- decision
  intervals$DecisionReason <- reason
  intervals$Note <- .mfrm_contrast_note(reason)
  intervals
}

.mfrm_contrast_note <- function(reason) {
  labels <- c(
    provided = "",
    scale_weakly_identified = "The GMFRM scale is weakly identified. The interval is for review only. Tolerance decisions remain on hold.",
    unobserved_contrast_level = "A level required for this comparison has no retained ratings.",
    unidentified_contrast = "The rating design does not identify this contrast.",
    cross_subset_link_unverified = "A common scale for the compared subsets could not be verified.",
    no_finite_contrast_mle = "The observed scores do not give a finite maximum-likelihood estimate for this contrast.",
    fixed_by_design = "This difference is fixed by the model constraints and has no sampling interval.",
    covariance_unavailable = "The sampling covariance needed for this interval is unavailable.",
    nonpositive_or_unavailable_variance = "A positive sampling variance could not be established.",
    contrast_invariant_covariance_unverified = "The contrast is invariant, but its sampling covariance could not be verified.",
    boundary_check_unavailable = "The finite-solution check could not be completed.",
    sandwich_requires_MML = "This calibration supports model-based covariance for contrasts. Sandwich covariance requires MML.",
    legacy_postprocessed_estimates = "Refit the original ratings to obtain intervals for these postprocessed estimates.",
    refit_error = "The calibration could not be refitted. See Detail.",
    lost_facet_level = "A facet level has no retained ratings. The original calibration design cannot be preserved.",
    invalid_interval = "The interval limits are missing, nonfinite or out of order.",
    missing_status = "The availability of this interval was not recorded.",
    interval_unavailable = "This interval was marked unavailable.",
    inside_tolerance = "The entire interval is within the tolerance band.",
    above_tolerance = "The entire interval is above the upper tolerance limit.",
    below_tolerance = "The entire interval is below the lower tolerance limit.",
    overlaps_tolerance_boundary = "The interval includes values both inside and outside the tolerance band."
  )
  note <- unname(labels[reason])
  other <- is.na(note)
  note[other] <- paste0("Interval unavailable (", gsub("_", " ", gsub("/", ", ", reason[other], fixed = TRUE), fixed = TRUE), ").")
  note
}
