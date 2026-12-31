# Workflows store counts outside settings. Rejoin them on every read,
# including for saved workflows, without duplicating the support table.
.tidymfrm_dff_summary <- function(dg) {
  settings <- dg[["dff_settings"]]
  if (!is.null(dg[["dff_support"]])) settings[["support"]] <- dg[["dff_support"]]
  .mfrm_dff_summary(dg[["dff"]], dg[["dff_eligibility"]], settings)
}

# A saved table can retain tests and rating counts without the original
# selection rule, adjustment or number of distinct people.
.tidymfrm_dff_migration_note <- function(dg) {
  e <- dg[["dff_eligibility"]]
  if (is.null(dg[["dff"]]) && is.null(e)) return(NULL)
  st <- dg[["dff_settings"]]
  people <- if ("GroupsTotal" %in% names(e)) {
    dg[["dff_support"]][["Persons"]]
  } else if (all(c("PersonsRef", "PersonsFocal") %in% names(e))) {
    c(e$PersonsRef, e$PersonsFocal)
  }
  missing <- c(
    if (is.na(st[["group"]] %||% NA_character_)) "group column",
    if (is.na(st[["method"]] %||% NA_character_)) "screening method",
    if (!is.finite(e[["MinObs"]][1L] %||% NA_integer_)) "minimum ratings per group",
    if (is.na(st[["p_adjust"]] %||% NA_character_)) "adjustment rule",
    if (!length(people) || anyNA(people)) "person counts"
  )
  if (length(missing)) paste0(
    "The saved DFF result lacks ", paste(missing, collapse = ", "),
    ". Rerun DFF screening with step_mfrm_diagnose() on the original ratings ",
    "using the documented group, method, minimum and adjustment."
  )
}

# Use the audited screening table, including excluded levels. Never infer a
# decision from a rounded p-value or treat a missing count as zero.
.mfrm_dff_review <- function(screen, eligibility, persons, support = NULL) {
  if (!NROW(screen)) return(NULL)
  status <- screen$Status
  decision <- c(excluded = "Excluded", unavailable = "Withheld", tested = "Tested",
                not_flagged = "No difference detected", flagged = "Flagged for review")
  evidence <- rep("Counts unavailable in this result.", nrow(screen))
  cml_counts <- function(ratings, people) {
    sprintf(", CML support %d ratings from %d %s", ratings, people, ifelse(people == 1, "person", "people"))
  }
  if (all(c("ObsRef", "ObsFocal", "ReferenceGroup", "FocalGroup") %in% names(eligibility))) {
    e <- eligibility[match(screen$Level, eligibility$Level), , drop = FALSE]
    describe <- function(group, ratings, people, info_ratings, info_people) {
      label <- sprintf("%s (%d ratings", group, ratings)
      label <- paste0(label, ifelse(is.finite(people %||% NA_integer_),
                                    sprintf(", %d people", people), ", person count unavailable"))
      if (length(info_people) && length(info_ratings))
        label <- paste0(label, cml_counts(info_ratings, info_people))
      if (NROW(persons) && all(c("MatchedPersons", "UsablePersons") %in% names(persons))) {
        rows <- persons[persons$Group %in% group, , drop = FALSE]
        r <- rows[match(screen$Level, rows$Level), , drop = FALSE]
        ok <- status != "excluded" & is.finite(r$MatchedPersons) & is.finite(r$UsablePersons)
        label[ok] <- paste0(label[ok], sprintf(", %d matched, %d in strata with score variation",
                            r$MatchedPersons[ok], r$UsablePersons[ok]))
      }
      paste0(label, ")")
    }
    evidence <- paste(describe(e$ReferenceGroup, e$ObsRef, e[["PersonsRef"]],
                               e[["InformativeObsRef"]], e[["InformativePersonsRef"]]),
                      describe(e$FocalGroup, e$ObsFocal, e[["PersonsFocal"]],
                               e[["InformativeObsFocal"]], e[["InformativePersonsFocal"]]), sep = " / ")
    excluded <- status == "excluded"
    if (any(excluded) && "MinObs" %in% names(e))
      evidence[excluded] <- paste(evidence[excluded], sprintf("Minimum per group = %d ratings.", e$MinObs[excluded]))
  } else if ("GroupsTotal" %in% names(eligibility) && NROW(support)) {
    e <- eligibility[match(screen$Level, eligibility$Level), , drop = FALSE]
    evidence <- vapply(seq_len(nrow(screen)), function(i) {
      lv <- screen$Level[i]
      sl <- support[support$Level == lv, , drop = FALSE]
      if (!nrow(sl)) return("Counts unavailable in this result.")
      parts <- vapply(seq_len(nrow(sl)), function(j) {
        lbl <- sprintf("%s (%d ratings, %d people", sl$Group[j], sl$Ratings[j], sl$Persons[j])
        if (all(c("InformativeRatings", "InformativePersons") %in% names(sl)))
          lbl <- paste0(lbl, cml_counts(sl$InformativeRatings[j], sl$InformativePersons[j]))
        if (NROW(persons) && all(c("MatchedPersons", "UsablePersons") %in% names(persons))) {
          pr <- persons[persons$Level == lv & persons$Group == sl$Group[j], , drop = FALSE]
          if (nrow(pr) == 1L && status[i] != "excluded" &&
              is.finite(pr$MatchedPersons) && is.finite(pr$UsablePersons)) {
            lbl <- paste0(lbl, sprintf(", %d matched, %d usable", pr$MatchedPersons, pr$UsablePersons))
          }
        }
        paste0(lbl, ")")
      }, character(1))
      txt <- paste(parts, collapse = " / ")
      if (status[i] == "excluded" && "MinObs" %in% names(e)) {
        txt <- paste(txt, sprintf("Minimum per group = %d ratings.", e$MinObs[i]))
      }
      txt
    }, character(1))
  }
  checks <- vapply(seq_len(nrow(screen)), function(i) {
    why <- screen$Reason[i]
    if (status[i] == "excluded") {
      if (identical(why, "designated_anchor"))
        return("Held invariant as a designated anchor level. Excluded from testing and multiplicity adjustment.")
      if (why %in% c("no_reference_ratings", "no_focal_ratings", "no_selected_ratings"))
        return("At least one group has no retained ratings here. Check group labels, assignments and omitted ratings.")
      if (identical(why, "single_group_only"))
        return("Only one group has retained ratings for this level. Check assignments across groups.")
      return("At least one group fell below the minimum. Check the assignments and omitted ratings against the original records.")
    }
    if (status[i] == "unavailable") {
      if (grepl("population_location_constrained", why))
        return("The fitted mean model cannot absorb re-centering after a split. Review whether a free population intercept is appropriate.")
      if (grepl("saved_.*(refit|review)", why))
        return("Rerun the comparison on the original ratings to recover the required checks.")
      if (grepl("below_informative_min_obs|no_informative_person_group|single_person_group", why) &&
          "InformativePersons" %in% names(support))
        return("Check totals and assignments after selecting groups. Each group needs at least two people and the minimum number of ratings that inform the split.")
      if (grepl("repeated_person_level", why))
        return("The repeated-rating policy withheld the comparison for all levels. Check repeated IDs and the unit of analysis.")
      if (grepl("structural_likelihood_boundary|unobserved_step_category", why))
        return("Review calibration first. Check extreme scores and unused categories before comparing groups.")
      if (identical(why, "no_common_rating_plan"))
        return("No rating plan was shared across groups for this level. Compare the assigned raters and criteria with the retained ratings for each group.")
      if (identical(why, "no_common_strata"))
        return("The groups shared a rating plan but had no overlapping totals within a shared plan. Check the retained ratings and totals by plan.")
      if (identical(why, "no_within_stratum_variation")) {
        n <- screen$SharedStrata[i]
        detail <- if (length(n) && is.finite(n)) sprintf("Scores did not vary within any of the %d shared strata.", n) else
          "No score variation within shared strata."
        return(paste(detail, "Review category use among people with the same plan and total. A group difference remains unknown."))
      }
      if (identical(why, "mh_group_strata_disconnected"))
        return("Groups are not connected through shared plan-and-total strata with score variation. Inspect pairwise MH overlap or use a model-based method.")
      if (grepl("logistic_no_score_variation|logistic_rank_deficient|insufficient_degrees_of_freedom", why))
        return("Check score variation and the number of independent observations in each group.")
      if (grepl("logistic_", why))
        return("Review group overlap and sparse score categories before interpreting the logistic comparison.")
      return("Inspect the screening reason and calibration checks before comparing groups.")
    }
    action <- switch(status[i],
      flagged = "Check the direction, size and scoring context of the difference before acting.",
      not_flagged = "Check precision and group overlap. Non-detection does not establish equivalence.",
      "Check the test and adjustment settings before interpreting the result.")
    if (all(c("GroupsTotal", "GroupsEligible") %in% names(eligibility))) {
      j <- match(screen$Level[i], eligibility$Level)
      if (isTRUE(eligibility$GroupsEligible[j] < eligibility$GroupsTotal[j]))
        action <- paste(sprintf("Only %d of %d groups were eligible. Limit conclusions to those groups.",
                                eligibility$GroupsEligible[j], eligibility$GroupsTotal[j]), action)
    }
    if (isTRUE(screen[["SandwichReason"]][i] == "single_person_facet"))
      action <- paste("The sandwich test depends on one person and is withheld. Check the shared assignments.", action)
    if (isTRUE(screen[["SandwichReason"]][i] == "saved_sandwich_needs_refit"))
      action <- paste("Rerun the DFF analysis to check sandwich support.", action)
    if (isTRUE(screen$UsableStrata[i] == 1L))
      action <- paste("Only one stratum informed the MH comparison. Check the number of people in it.", action)
    action
  }, character(1))
  data.frame(Level = screen$Level, Decision = unname(decision[status]),
             Evidence = evidence, NextCheck = checks, stringsAsFactors = FALSE)
}
