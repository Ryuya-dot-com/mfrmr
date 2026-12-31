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
    # A saved decision already has its original limits and reason.
    if ("DecisionReason" %in% names(intervals))
      reason[valid] <- as.character(intervals$DecisionReason[valid])
    return(.mfrm_contrast_explain(intervals, reason))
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
  intervals$ToleranceLower <- rep(unname(tolerance[1L]), nrow(intervals))
  intervals$ToleranceUpper <- rep(unname(tolerance[2L]), nrow(intervals))
  intervals$Decision <- decision
  intervals$DecisionReason <- reason
  .mfrm_contrast_explain(intervals, reason)
}

# Describe the existing decision. Only an eligible interval can overlap a
# tolerance limit. A narrow interval can straddle a single limit, too.
.mfrm_contrast_explain <- function(intervals, reason) {
  reason[is.na(reason) | !nzchar(reason)] <- "missing_status"
  key <- reason
  i <- which(reason == "overlaps_tolerance_boundary")
  if (length(i) && all(c("ToleranceLower", "ToleranceUpper") %in% names(intervals))) {
    left <- intervals$Lower[i] < intervals$ToleranceLower[i]
    right <- intervals$Upper[i] > intervals$ToleranceUpper[i]
    key[i] <- ifelse(left & right, "both_limits", ifelse(left, "lower_limit", "upper_limit"))
  }
  key[grepl("(^|/)optimizer_not_converged(/|$)", reason)] <- "optimizer_not_converged"
  key[grepl("(^|/)population_variance_not_resolved(/|$)", reason)] <- "population_variance_not_resolved"
  key[grepl("(^|/)structural_likelihood_boundary(/|$)", reason)] <- "fit_boundary"
  key[grepl("(^|/)unobserved_step_category(/|$)", reason)] <- "unobserved_step_category"
  key[reason == "inference_not_ready/population_assumption_linked"] <- "population_link"
  if ("WithinPersonSupport" %in% names(intervals))
    key[key == "population_link" & intervals$WithinPersonSupport %in% TRUE] <- "population_review"
  key[key %in% c("contrast_invariant_covariance_unverified", "nonpositive_or_unavailable_variance")] <-
    "covariance_unavailable"
  descriptions <- list(
    provided = c("Interval available", ""),
    local_dependence = c("Dependent ratings", "Review shared impressions. Obtain independent ratings or model the dependence."),
    rating_record_review_changed = c("Records changed", "Refit with the original assignment records."),
    population_link = c("Population link required", "Review the population model and rating assignments."),
    population_review = c("Calibration on hold", "This contrast has within-person support. Review the full calibration."),
    single_person_facet = c("Depends on one person", "Sandwich interval withheld. Seek additional independent links."),
    inside_tolerance = c("Within tolerance", ""),
    above_tolerance = c("Above tolerance", "Review the positive direction of the contrast."),
    below_tolerance = c("Below tolerance", "Review the negative direction of the contrast."),
    both_limits = c("Spans both limits", "Check interval width and the cost of additional ratings."),
    lower_limit = c("Includes lower limit", "Compare both endpoints with the lower tolerance limit."),
    upper_limit = c("Includes upper limit", "Compare both endpoints with the upper tolerance limit."),
    unidentified_contrast = c("Not identified", "Review assignments and shared criteria. Do not infer equality."),
    fixed_by_design = c("Fixed by design", "Check the imposed values. No sampling interval applies."),
    no_finite_contrast_mle = c("No finite estimate", "Inspect extreme scores and the direction of separation."),
    fit_boundary = c("Fit at boundary", "Check which contrasts change along the boundary direction."),
    unobserved_step_category = c("Unused category", "Check the rubric, missing codes and counts by step group."),
    population_variance_not_resolved = c("Variance unresolved", "Check the population variance at zero and the precision of log SD."),
    optimizer_not_converged = c("Fit did not converge", "Review optimizer diagnostics and check for a likelihood boundary."),
    boundary_check_unavailable = c("Boundary unchecked", "Refit the original ratings and verify the finite solution."),
    covariance_unavailable = c("Covariance unverified", "Check the information matrix for this contrast."),
    cross_subset_link_unverified = c("Link unverified", "Check the common scale across subsets."),
    scale_weakly_identified = c("Weak scale", "Review the scale before using these limits."),
    invalid_interval = c("Invalid interval", "Check for missing, infinite or reversed limits."),
    unobserved_contrast_level = c("Level unobserved", "Check which ratings were retained."),
    other = c("Interval unavailable", "Check the recorded status and calibration diagnostics.")
  )
  key[!key %in% names(descriptions)] <- "other"
  # Regenerate these columns together when the tolerance changes or an
  # earlier result with only Note is read back.
  intervals[c("Interpretation", "NextCheck", "Note")] <- NULL
  intervals$Interpretation <- unname(vapply(descriptions, `[[`, "", 1L)[key])
  check <- unname(vapply(descriptions, `[[`, "", 2L)[key])
  # Keep pair-specific ID checks separate from shared calibration advice.
  if (all(c("SharedPersons", "SharedResponses") %in% names(intervals))) {
    same <- which(intervals$SharedPersons > 0 & intervals$SharedResponses == intervals$SharedPersons)
    if (length(same)) check[same] <- trimws(paste(check[same],
      "Equal overlap counts do not verify identical work. Check that response IDs distinguish versions within each person."))
  }
  context <- .mfrm_contrast_context(intervals)
  intervals$NextCheck <- trimws(paste(check, context))
  intervals$Note <- .mfrm_contrast_note(reason)
  single <- which(intervals$SinglePerson %in% TRUE & intervals$Status == "provided")
  if (length(single)) intervals$Note[single] <- trimws(paste(intervals$Note[single],
    "Identification depends on one person. The interval relies on the fitted model."))
  intervals
}

.mfrm_sandwich_provided <- function(tab) {
  tab[["Interval"]] == "sandwich Wald" & tab[["Status"]] == "provided"
}

# Keep the stored tolerance decision when displaying a saved comparison.
.mfrm_refresh_sandwich_note <- function(tab) {
  i <- which(.mfrm_sandwich_provided(tab) & !grepl(.mfrm_sandwich_note(), tab$NextCheck, fixed = TRUE))
  if (length(i)) tab$NextCheck[i] <- paste(tab$NextCheck[i], .mfrm_sandwich_note())
  tab
}

.mfrm_contrast_context <- function(intervals) {
  check <- rep("", nrow(intervals))
  add <- function(where, text) {
    i <- which(where)
    if (length(i)) check[i] <<- trimws(paste(check[i], text))
  }
  basis <- intervals[["LinkBasis"]]
  add(intervals$SinglePerson %in% TRUE & intervals$Status == "provided",
      "Identification depends on one person. Check model assumptions and seek independent links.")
  if (!is.null(basis)) {
    add(grepl("fixed abilities|calibration anchors", basis),
        "Verify anchor sources and sensitivity. Intervals omit anchor uncertainty.")
    if ("WithinPersonSupport" %in% names(intervals)) {
      add(!intervals$WithinPersonSupport,
          "With free person locations, the design and constraints cannot identify this contrast.")
      add(intervals$WithinPersonSupport & intervals$SharedPersons == 0,
          "No person links both sides directly. Check indirect links, constraints and population assumptions.")
      add(intervals$WithinPersonSupport & intervals$SharedPersons > 0 &
          intervals$SharedPersons < intervals$ComparedPersons,
          "Person overlap is partial. Compare plausible population means for the assigned groups.")
      add(intervals$WithinPersonSupport & intervals$SharedPersons == intervals$ComparedPersons,
          "Check sensitivity to the population assumptions even with full person overlap.")
    } else add(grepl("population model", basis),
               "Check sensitivity to the population assumptions.")
  }
  if (all(c("SharedPersons", "SharedResponses") %in% names(intervals))) {
    add(intervals$SharedPersons > 0 & is.na(intervals$SharedResponses),
        "Shared performances unverified. Check task and response IDs.")
    add(intervals$SharedPersons > 0 & intervals$SharedResponses == 0,
        "The shared persons have no shared performances. Check the task assignments.")
  }
  if ("SelectionStatus" %in% names(intervals)) {
    add(intervals$SelectionStatus == "review", paste("Review assignment.", intervals$SelectionReason[1L]))
  } else if ("CMLNonExtremeSharedPersons" %in% names(intervals)) {
    add(intervals$Status == "provided",
        "Check whether first scores determined second readings. Ordinary CML can be biased.")
  }
  if (all(c("WithinPersonSupport", "MatchedBlocks", "SharedPersons") %in% names(intervals)))
    add(intervals$Status == "provided" & intervals$Interval == "model Wald" &
        intervals$MatchedBlocks > intervals$SharedPersons,
        "Check dependence across criteria within persons. Compare person-level sandwich SEs.")
  add(.mfrm_sandwich_provided(intervals), .mfrm_sandwich_note())
  check
}

.mfrm_contrast_note <- function(reason) {
  labels <- c(
    provided = "",
    scale_weakly_identified = "The GMFRM scale is weakly identified. The interval is for review only. Tolerance decisions remain on hold.",
    unobserved_contrast_level = "A level required for this comparison has no retained ratings.",
    unidentified_contrast = "The rating design does not identify this contrast. Different values fit equally well. Do not interpret the sign or size.",
    cross_subset_link_unverified = "A common scale for the compared subsets could not be verified.",
    no_finite_contrast_mle = "The observed scores do not give a finite maximum-likelihood estimate for this contrast.",
    fixed_by_design = "This difference is fixed by the model constraints and has no sampling interval.",
    covariance_unavailable = "The sampling covariance needed for this interval is unavailable.",
    nonpositive_or_unavailable_variance = "A positive sampling variance could not be established.",
    contrast_invariant_covariance_unverified = "The contrast is invariant, but its sampling covariance could not be verified.",
    boundary_check_unavailable = "The finite-solution check could not be completed.",
    sandwich_requires_MML = "This calibration supports model-based covariance for contrasts. Sandwich covariance requires MML.",
    single_person_facet = "Removing one person loses identification. Independent replication is insufficient for a sandwich interval.",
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
