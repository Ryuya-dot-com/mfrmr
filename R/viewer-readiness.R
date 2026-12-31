# Keep the downloaded R script self-contained. Use its existing summary when possible.
.mfrm_viewer_readiness <- function(fit) {
  if (inherits(fit, "mfrm_fit")) fit <- summary(fit)
  intervals <- fit[["person_intervals"]]
  checks <- intervals$checks
  codes <- function(x) unique(as.character(x[!is.na(x) & nzchar(x)]))
  common <- codes(fit[["readiness"]]$reason_codes)
  # A person can have a local exception even when the general checks pass.
  individual <- codes(intervals$by_person$InferenceReason)
  personal <- codes(c(intervals$reason_codes, checks$Reason, intervals$hold_codes,
                      unlist(strsplit(individual, "; ", fixed = TRUE))))
  reasons <- c(common, personal)
  empty <- character(length(reasons))
  out <- data.frame(Scope = rep(c("Calibration", "Person intervals"),
                                 c(length(common), length(personal))),
                    Code = reasons, Meaning = empty, Action = empty, Section = empty,
                    stringsAsFactors = FALSE)
  if (!nrow(out)) return(out)

  guide <- list(
    population_assumption_linked = c("Design",
      "Some comparisons rely on assumptions about how abilities vary in the population.",
      "Check shared assignments and the assumed ability distribution. Review the status of the specific comparison."),
    conditional_location_rank_deficient = c("Design",
      "The assignments do not separate all effects after accounting for each person's ability.",
      "Check which levels always occur together and which people link different levels."),
    population_location_rank_deficient = c("Design",
      "The model cannot separate all population and facet effects.",
      "Check how people were assigned across groups and which values were fixed."),
    disconnected_design = c("Design",
      "The assignments form separate groups with no verified common scale.",
      "Check for shared work. Keep comparisons within linked groups until a common scale is justified."),
    structural_nonidentification = c("Design",
      "Different combinations of estimates fit these ratings equally well.",
      "Check for levels that always occur together or combinations that were never assigned."),
    unmatched_anchor = c("Data audit",
      "A value intended to fix the scale did not match any retained level.",
      "Match the anchor labels to the levels left after omissions."),
    repeated_rating_cells_require_review = c("Data audit",
      "More than one rating has the same person and facet labels.",
      "Check for duplicate imports and identify separate rating occasions."),
    factor_score_input = c("Data audit",
      "R treated scores as category labels. Their numeric meaning needs checking.",
      "Compare the labels with the rubric and recover the original numeric marks before refitting."),
    nonunit_observation_weights_inference_unvalidated = c("Methods",
      "Some ratings have weights other than one. Their effect on interval accuracy is uncertain.",
      "Check the purpose of the weights and how they were assigned."),
    unobserved_step_category = c("Category curves",
      "An unused grade leaves at least one threshold undetermined.",
      "Compare grade counts for each set of thresholds with the rubric. Keep permitted grades even when unused."),
    structural_likelihood_boundary = c("Fit",
      "Some estimates can keep moving toward an extreme as the fit improves.",
      "Check combinations with only minimum or maximum grades against the original marks."),
    structural_boundary_not_checked = c("Fit",
      "The check for a finite solution could not be completed.",
      "Find out why the boundary check was skipped and repeat it before using intervals."),
    structural_information_unavailable = c("Fit",
      "The fit could not establish reliable standard errors for the calibration.",
      "Review convergence, extreme scores and effects that may be hard to separate."),
    population_variance_not_resolved = c("Measures",
      "The fit cannot reliably establish how much abilities vary across people.",
      "Check the spread of scores and whether the model fits better than one with zero ability variance."),
    scale_weakly_identified = c("Methods",
      "The ratings give little evidence about the unit of the measurement scale.",
      "Review the fixed values, the spread of scores and how discrimination was estimated."),
    solver_error = c("Fit", "The estimation procedure reported an error.",
      "Read the error message and check the data and model settings before refitting."),
    optimizer_not_converged = c("Fit", "Estimation stopped before the model met its convergence criteria.",
      "Check for sparse assignments and extreme scores before refitting."),
    nonfinite_calibration = c("Fit", "At least one model estimate or the log likelihood is missing or infinite.",
      "Review the fit warnings and check grade limits and sparse combinations before refitting."),
    quadrature_sensitivity_not_stable = c("Methods",
      "The results changed too much when the accuracy of numerical integration was increased.",
      "Compare estimates and standard errors using more integration points on the same ratings."),
    cml_score_selection = c("Methods",
      "The rule for extra ratings uses first scores. Ordinary CML omits this rule.",
      "Check the assignment rule and all first ratings before choosing an estimator."),
    cml_quota_selection = c("Methods",
      "The rule for extra ratings uses a quota. Ordinary CML omits this rule.",
      "Check eligibility, the quota and all first ratings before choosing an estimator."),

    # Use the recorded action for person checks, including the selection rule in force.
    roster_unknown = c("Data audit",
      "Without the assignment list, people or ratings missing from the file can go unnoticed."),
    unplanned_ratings = c("Data audit", "Some ratings have no matching assignment."),
    repeated_cells = c("Data audit", "Some assignments appear more than once."),
    missing_process_unknown = c("Data audit", "It is unclear whether scores affected which ratings were kept."),
    missing_record_conflict = c("Data audit", "Some assigned ratings are absent despite a declaration of complete records."),
    score_dependent_missing = c("Data audit", "The declared process allows scores to affect which ratings are kept.",
      "Compare the full assignment list with retained ratings. Recover any scores lost because of their value."),
    dependence_unknown = c("Methods", "It is unclear whether one rating influenced another."),
    local_dependence = c("Methods", "A shared impression was reported across ratings of the same work."),
    sharing_unknown = c("Data audit", "The rule for assigning additional ratings is unknown."),
    selection_history_unverified = c("Data audit", "The records cannot confirm who was selected for extra ratings."),
    selection_history_conflict = c("Data audit", "The selection records are incomplete or conflict with the assignments."),
    initial_ratings_unavailable = c("Data audit", "Some original first ratings are unavailable."),
    initial_rater_ambiguous = c("Data audit", "The records do not establish separate first and additional raters for everyone."),
    selection_rule_unverified = c("Data audit", "The rule for selecting people for another rating could not be verified."),
    selection_rule_conflict = c("Data audit", "Some recorded decisions disagree with the cutoff for the first total score."),
    assignment_roster_conflict = c("Data audit", "The assignment list differs from the one used to fit the model."),
    rating_record_review_changed = c("Data audit", "The stored rating records and their original review disagree."),

    person_quadrature_not_verified = c("Methods",
      "Numerical accuracy is unverified for some person estimates. Those people have no interval.",
      "Refit using automatic integration or verify the estimates with more integration points."),
    no_usable_ratings = c("Data audit", "Some people have no usable ratings.",
      "Compare the assignment list with omitted rows and recover missing ratings where possible."),
    fixed_by_design = c("Measures", "Some abilities were fixed in advance. They have no estimated interval.",
      "Check which abilities were fixed and how their values were chosen."),
    extreme_person_score = c("Measures", "Some people received only the lowest or only the highest possible grades.",
      "Verify their scores and rubric limits. Keep their totals visible when reporting missing intervals."),
    nonfinite_person_measure = c("Measures", "Some person estimates are missing or infinite.",
      "Check the affected scores and the method used to estimate ability."),
    conditional_interval_unavailable = c("Measures", "Some person estimates lack a usable standard error.",
      "Check the affected estimates and their standard errors before reporting intervals."),
    no_information = c("Measures", "Some ratings provide too little information for weighted likelihood scoring.",
      "Check the affected people's ratings and the range of grades available to them."),
    no_root = c("Measures", "The weighted likelihood scoring equation yielded no solution for some people.",
      "Check their scores and the fitted rating curves."),
    not_converged = c("Measures", "Weighted likelihood scoring did not converge for some people.",
      "Check the scoring status and ratings for those people."),
    multiple_maxima = c("Measures", "Weighted likelihood scoring found several possible ability estimates.",
      "Review the affected ratings and fitted curves before interpreting these scores."),
    no_finite_calibration = c("Fit", "The model has no finite calibration.",
      "Check for combinations with only minimum or maximum grades."),
    unidentified_prediction = c("Design", "Equally good fits give different predictions.",
      "Check which assignments link the levels used in the prediction."),
    step_locations_not_verified = c("Category curves", "The grade thresholds could not be verified.",
      "Compare grade counts with the full rubric for each set of thresholds.")
  )
  for (i in seq_len(nrow(out))) {
    code <- out$Code[i]
    item <- guide[[code]]
    j <- match(code, checks$Reason)
    action <- as.character(checks$Action[j])
    if (!length(action) || is.na(action) || !nzchar(action)) {
      action <- if (is.null(item))
        "Look up the recorded code in the model diagnostics before using the affected results." else
        "Check the original ratings, assignments and selection decisions."
    }
    if (is.null(item)) item <- c("Methods", "This check needs further review.")
    out$Section[i] <- item[1L]
    out$Meaning[i] <- item[2L]
    out$Action[i] <- if (length(item) > 2L) item[3L] else action
    if (out$Scope[i] == "Calibration") next
    if (is.na(j) && !code %in% c(intervals$reason_codes, intervals$hold_codes))
      out$Meaning[i] <- paste("Individual exception.", out$Meaning[i])
    else if (isTRUE(checks$Status[j] %in% "withheld") || code %in% intervals$hold_codes)
      out$Meaning[i] <- paste("Intervals withheld.", out$Meaning[i])
    else if (isTRUE(checks$Status[j] %in% "review"))
      out$Meaning[i] <- paste("Review needed.", out$Meaning[i])
  }
  out
}
