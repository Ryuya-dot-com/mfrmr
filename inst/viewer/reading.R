jump <- function(section, label = section) {
  tags$a(class = "jump", "data-jump" = section,
         href = paste0("#view-", gsub(" ", "-", section)), label)
}

audit_view <- function(p, live = FALSE) {
  x <- p$audit
  block("Data audit",
    tags$p("Match by ", paste(unique(c(p$params$person, p$params$facets, p$overlap$response_id)), collapse = ", "),
           ". Row numbers exclude the header. Repeated IDs can be separate ratings. No rows are removed for repetition."),
    grid_table(x$summary, foot = p$plan_note),
    if (live) div(class = "downloads",
      downloadButton("audit_csv", "All input rows (CSV)", icon = NULL),
      if (!is.null(p$roster)) tagList(
        downloadButton("absent_csv", "Absent assignments (CSV)", icon = NULL),
        downloadButton("plan_csv", "Assignment plan (CSV)", icon = NULL))),
    if (nrow(x$absent)) tagList(tags$h4("Absent assignments"),
      grid_table(x$absent, foot = "For indistinguishable repeated IDs with partial returns, the exact missed plan row is unknown.")),
    if (x$counts["missing"]) tagList(tags$h4("Excluded missing scores"),
      grid_table(x$rows[x$rows$Status != "Retained", , drop = FALSE])),
    if (x$counts["duplicates"] || isTRUE(x$counts["unplanned"] > 0))
      tagList(tags$h4("Repeated or surplus rows"),
        grid_table(x$rows[x$rows[["Repeated IDs"]] | x$rows$Plan %in% c("Unplanned", "Surplus for these IDs"), , drop = FALSE])),
    tags$details(tags$summary("Review input rows"), grid_table(x$rows,
      foot = "Matched means a row was received, even when its score was missing. An excess row may be a repeat or an assignment outside the plan.")))
}

rater_groups <- function(d) {
  n <- d$links$rater_linkage$n_components
  if (isTRUE(n > 1L))
    note(sprintf("Raters form %d groups when linked by shared units. Other columns may still connect the full graph.", n))
}

essential <- function(r, a) {
  i <- r$info
  block(paste("Essential", model_label(a), "/", a$method),
    div(class = "fitline",
      tags$b(class = if (isTRUE(i$converged)) "available" else "review-needed",
             if (isTRUE(i$converged)) "Converged" else "Not converged"),
      tags$b(class = if (isTRUE(i$inference_ready)) "available" else "review-needed",
             if (isTRUE(i$inference_ready)) "Calibration inference available" else "Review calibration inference"),
      tags$b(class = "review-needed", switch(as.character(i$person_interval_status), withheld = "Unit intervals withheld",
                    ready = "Check individual intervals", "Review unit intervals"))),
    if (!isTRUE(i$converged)) note("Do not report estimates from this fit. Check the ratings and model settings."),
    rater_groups(r$design),
    if ("population_assumption_linked" %in% r$review$Code)
      note("Some groups cannot be compared using assignments alone. A difference in ability between groups could look like a facet difference. Check each comparison before drawing conclusions."),
    tags$p(jump("First Read", "First Read"), " explains what you can report and what still needs checking."),
    tags$details(tags$summary("Technical details"),
      tags$p(sprintf("Log likelihood %.2f. Calibration %s. Unit intervals %s.", i$logLik,
                     i$inference_status, i$person_interval_status)),
      if (nrow(r$review)) grid_table(r$review[c("Scope", "Code", "Meaning")]),
      lapply(r$warnings, note)))
}

comparison_reading <- function(cmp) {
  z <- cmp$table
  direction <- if (identical(z$Status, "provided") && is.finite(z$Estimate) && z$Estimate != 0) {
    higher <- if (z$Estimate > 0) cmp$first else cmp$second
    paste(higher, if (isTRUE(cmp$varying))
      "has the higher location. Thresholds can vary between these levels. Compare expected ratings at the same ability and the same levels of all other facets."
      else if (isTRUE(cmp$rater)) "is estimated to be stricter."
      else "has the higher location and predicts lower scores under comparable conditions.",
      if (isTRUE(z$Lower <= 0 && z$Upper >= 0))
        "The interval includes zero. A difference is unresolved." else "Check the interval before interpreting the direction.")
  }
  shared <- if (isTRUE(z$SharedPersons == 0))
    paste("No unit was rated at both levels.", if (isTRUE(z$WithinPersonSupport))
      "Support is indirect through other levels. Check the connecting assignments."
      else "The assignments alone do not identify this difference.")
  else sprintf("Both levels include %d of the same units.", z$SharedPersons)
  responses <- if (!isTRUE(is.finite(z$SharedResponses)))
    "Shared responses were not assessed."
  else if (z$SharedResponses == 0) "No identical response was rated at both levels."
  else sprintf("Identical responses at both levels: %d.", z$SharedResponses)
  paste(c(direction, shared, responses), collapse = " ")
}

before_reporting <- function(p, items, b, current = NULL) {
  if (is.null(p) || inherits(p, "error")) return(NULL)
  a <- p$params
  block("Before reporting",
    tags$h4("Comparisons"),
    if (inherits(current, "error")) note("Current selection excluded. ", conditionMessage(current)),
    if (a$model == "GPCM") tags$p("Level contrasts are unavailable for GMFRM here.")
    else tagList(if (!length(items)) tags$p("No comparison selected."),
      if (length(items)) grid_table(do.call(rbind, lapply(items, function(cmp) {
        z <- cmp$table
        data.frame(Comparison = cmp$label, Difference = z$Estimate, SE = z$SE, "95% lower" = z$Lower,
                   "95% upper" = z$Upper, "Shared units" = z$SharedPersons,
                   "Shared responses" = z$SharedResponses, check.names = FALSE)
      })), foot = paste("Differences are in logits. Intervals are pointwise.",
                       paste0("Unit ID is ", a$person, "."),
                       if (length(p$overlap$response_id))
                         paste0("Response ID is ", p$overlap$response_id, ". Zero means no identical responses were shared.")
                       else "No response ID was supplied.",
                       "A shared unit can have different responses. A dash means the result is unavailable.")),
      lapply(items, function(cmp) tags$p(tags$b(paste0(cmp$label, ".")), comparison_reading(cmp),
        if (identical(cmp$table$Status, "provided"))
          "The pointwise interval is unadjusted for multiple comparisons. State how you chose this pair."
        else "No reportable interval. Do not infer equality.", cmp$table$Interpretation)),
      jump("Measures", "Compare two levels")),
    tags$p(tags$b("Local bias. "),
      if (length(a$facets) < 2L) "Requires two distinct facets."
      else if (is.null(b)) "No current analysis. An empty screen is not evidence of no bias."
      else if (is.null(b$table)) "Analysis unavailable. Inspect the selected facets."
      else paste(paste(b$pair, collapse = " by "), sprintf("has %d of %d cells ready for inference.",
        sum(b$table$Inference == "ready", na.rm = TRUE), nrow(b$table)),
        "Check Holm p and the status of each pair separately. A departure does not establish a cause."),
      if (length(a$facets) > 1L) jump("Bias analysis")),
    tags$p("Report the scoring model, estimator, scale and assignment limits. Preserve the reasons for unavailable intervals.",
           jump("Methods"), jump("Analysis history")))
}

first_read <- function(r, p, live) {
  i <- r$info
  reasons <- function(scope) {
    x <- r$review[r$review$Scope == scope, ]
    lapply(seq_len(nrow(x)), function(j)
      tags$p(class = "review", tags$b(x$Meaning[j]), x$Action[j], jump(x$Section[j])))
  }
  counts <- p$audit$counts
  tagList(block("First Read",
    tags$p(tags$b("Estimation. "), if (isTRUE(i$converged))
      "The algorithm reached a solution. Check model fit and the evidence for each claim separately."
      else "The algorithm did not reach a stable solution. Revisit the settings.", jump("Fit")),
    tags$p(tags$b("Input. "), counts["missing"], "missing scores excluded.",
      if (is.na(counts["absent"])) "No plan to check for absent rows." else
        sprintf("%d absent assignments and %d excess rows.", counts["absent"], counts["unplanned"]),
      if (counts["duplicates"]) sprintf("%d extra rows repeat IDs.", counts["duplicates"]),
      jump("Data audit")),
    tags$h4("Calibration"),
    tags$p(if (isTRUE(i$inference_ready))
      "Check the individual entries for facet locations and thresholds before quoting their intervals."
      else "A fitted location is not enough to justify an interval. Check the specific effect or comparison.",
      jump("Measures"), jump("Category curves", "Step thresholds"), jump("Design")),
    reasons("Calibration"),
    tags$h4(paste("Unit intervals", p$params$person, sep = " / ")),
    tags$p(if (identical(i$person_interval_status, "withheld"))
      "Do not use the withheld intervals for individual decisions."
      else "Check assignment and dependence before using uncertainty for individual units.",
      jump("Measures", "Unit measures")),
    reasons("Person intervals")),
    if (live) uiOutput("sharing") else before_reporting(p, r$comparisons, r$bias))
}

history_view <- function(history, live = FALSE) {
  block("Analysis history",
    tags$p("This record starts with the current input or example reset. It includes earlier attempts. The script and Quarto document rerun the final settings and selected analyses only."),
    if (live) downloadButton("history_csv", "All steps (CSV)", icon = NULL),
    grid_table(history, foot = "Times are in UTC. Saving files does not change the analysis."))
}
