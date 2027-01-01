table_note <- function(...) tags$p(class = "table-note", tags$em("Note."), ...)

grid_table <- function(x, columns = names(x), foot = NULL) {
  x <- as.data.frame(x[columns], stringsAsFactors = FALSE)
  total <- nrow(x)
  if (total > 500L) x <- utils::head(x, 500L)
  if (!missing(columns)) {
    labels <- c(facet = "Facet", term = "Level", scale = "Scale", step = "Step", estimate = "Estimate",
                interval.se = "SE", conf.low = "95% lower", conf.high = "95% upper",
                inference_status = "Status", inference_reason = "Reason", relative_slope = "Relative slope",
                fit_basis = "Basis", infit_mnsq = "Infit", outfit_mnsq = "Outfit", element_status = "Status")
    labels <- c(labels, fair_m = "Fair(M)", real.se = "Real SE", std.error = "Model SE",
                plugin_infit_mnsq = "Infit MnSq", plugin_outfit_mnsq = "Outfit MnSq",
                plugin_infit_zstd = "Infit Zstd", plugin_outfit_zstd = "Outfit Zstd",
                infit_zstd = "Infit Zstd", outfit_zstd = "Outfit Zstd",
                person_interval_status = "Unit intervals", calibration_status = "Calibration")
    columns <- unname(labels[columns])
  }
  fields <- lapply(x, function(v) {
    shown <- if (is.numeric(v) && !is.integer(v)) sprintf("%.3f", v) else as.character(v)
    shown[is.na(v)] <- "\u2014"
    shown
  })
  for (name in intersect(c("p", "Holm p"), names(x))) {
    if (is.numeric(x[[name]])) fields[[name]][which(x[[name]] < .001)] <- "< .001"
  }
  tab <- if (requireNamespace("knitr", quietly = TRUE) && nrow(x)) {
    shown <- list2DF(fields)
    HTML(knitr::kable(shown, format = "html", escape = TRUE, row.names = FALSE,
                      align = ifelse(vapply(x, is.numeric, logical(1)), "r", "l"),
                      col.names = columns))
  } else {
    tags$table(tags$thead(tags$tr(lapply(columns, tags$th))),
               tags$tbody(lapply(seq_len(nrow(x)), function(i)
                 tags$tr(lapply(seq_along(fields), function(j)
                   tags$td(class = if (is.numeric(x[[j]])) "numeric", fields[[j]][[i]]))))))
  }
  tagList(div(class = "scroll", tabindex = "0", tab),
          if (length(foot)) table_note(foot),
          if (total > nrow(x)) table_note(sprintf("Showing the first %d of %d rows. Use the R script for the full table.", nrow(x), total)))
}

note <- function(...) div(class = "notice", ...)
reading_help <- function(title) {
  text <- switch(title,
    Ratings = "Use one row per rating. The unit receives a measure. The score is the mark assigned on that occasion. Replace personal names with anonymous IDs before import.",
    Facets = "Select conditions you want to estimate, such as rater, task or criterion. Repeated columns with several levels appear first. Counts use all input rows. Check constant columns, unique row labels, missing IDs and spaces. Numeric codes can represent levels. The selected Unit ID and Score are excluded automatically.",
    "Rating scale" = "For half points, gaps or unequal steps, list every allowed grade, including unused ones. A mean across raters or a continuous measurement needs a different analysis. Use the original individual ratings.",
    Model = "RSM shares step thresholds. PCM allows a different set for each level of a facet. Select a model using the rubric and assignment design. A common score range alone does not imply common thresholds.",
    "Assignment network" = "Check what each edge or matrix cell represents. Two raters may share a participant but hear different recordings. A connected graph can still contain confounded effects.",
    "Which effects can be separated?" = "If every participant belongs to one group, a location for each participant can absorb the group difference. Consider the effect you need before changing the model.",
    "Descriptive statistics" = "These are the ratings as recorded. A low average may reflect harder assignments or differences between units. Compare predicted ratings for comparable work.",
    "Facet locations" = "A location contrast measures a difference in logits. To compare expected scores, also check which thresholds and discriminations apply to each level.",
    "Unit measures" = "A higher location predicts higher scores under the same conditions. Check interval status for each unit. Calibration can converge while individual uncertainty still needs review.",
    "Table 7 \u00b7 Measures and fit" = "Fair(M) is a model-based expected mark on the rubric. It can differ from the observed mean. Mean squares near one indicate residual variation close to the model prediction.",
    "Wright map" = "The vertical axis is in logits. Read units and facets in their own columns. Step offsets refer to adjacent categories. When steps or discrimination differ, compare category curves at the same ability.",
    "Category characteristic curves" = "At a given ability, compare the heights of the curves. The highest curve identifies the most probable score for the selected conditions. An intersection represents equal probabilities.",
    "Bias analysis" = "Choose a target and a context. For example, select rater and criterion to investigate whether a rater scores a particular criterion unexpectedly harshly or leniently.",
    "Table 13 \u00b7 Local bias" = "Check the direction in the note. This table compares a combination with its fitted expectation. Inspect the adjusted p-value and the status before interpreting a shift.",
    "Table 14 \u00b7 Pairwise bias" = "This compares two local shifts for the same target. Read the difference as context 1 minus context 2. A large p-value leaves equivalence unresolved.",
    "Fit and rating counts" = "Infit emphasizes informative ratings. Outfit is more sensitive to unexpected ratings far from the unit measure. Values above one indicate more variation than predicted. Review the design and ratings before excluding a level.",
    "Step thresholds" = "Each step compares adjacent categories. Disordered steps can reflect sparse use of a category. Check the counts and the rubric before combining grades.")
  if (is.null(text)) return(NULL)
  tags$details(class = "reading-help",
    tags$summary("?", title = paste("Help for", title), "aria-label" = paste("Help for", title)),
    tags$p(text))
}

block <- function(title, ...) tags$section(class = "sheet",
  div(class = "with-help", h3(title), reading_help(title)), div(class = "inside", ...))

descriptive_view <- function(p) {
  a <- p$params
  d <- viewer_descriptives(p$ratings, a$person, a$facets, a$score, p$grades)
  d$frequencies$Score <- as.character(d$frequencies$Score)
  block("Descriptive statistics",
    tags$h4("All retained ratings"),
    grid_table(d$overall, foot = paste(
      nrow(p$ratings), "ratings retained,", p$rows - nrow(p$ratings), "missing scores excluded.",
      "Each rating counts once. Units with more ratings contribute more. SD is the sample standard deviation.")),
    tags$h4("By facet level"),
    grid_table(d$by_facet, foot = paste("These are unadjusted scores on the original scale.",
      "Each facet summarizes the same ratings. A dash for SD means fewer than two ratings.",
      "Q1 and Q3 are the 25th and 75th percentiles.")),
    tags$h4("Score frequencies"),
    grid_table(d$frequencies, foot = paste("Percent uses all retained ratings.",
      "The table includes every permitted grade. Means and quartiles may fall between grades.")))
}

metric <- function(label, value, detail) div(class = "metric", tags$span(label), tags$strong(value), tags$small(detail))
number <- function(x) format(x, big.mark = ",", trim = TRUE)
model_label <- function(a) if (a$model == "GPCM") "GMFRM" else a$model

metrics <- function(p) {
  a <- p$params
  div(class = "metrics",
      metric("Ratings", number(nrow(p$ratings)),
        paste(if (!is.null(p$roster)) sprintf("%d planned / %d absent /", nrow(p$roster), p$audit$counts["absent"]),
              number(p$rows - nrow(p$ratings)), "missing scores in file")),
      metric("Units", number(p$retained), paste("of", number(p$persons), "in", a$person)),
      metric("Facets", length(a$facets), paste(a$facets, collapse = ", ")),
      metric("Score range", paste(min(p$grades), "\u2013", max(p$grades)),
             paste(length(p$grades), "declared grades")))
}

design_view <- function(p, d, graph = NULL, live = TRUE, selected = NULL) {
  a <- p$params
  x <- d$overlap
  choices <- network_choices(d)
  tagList(
    div(class = "twocol",
      block("Assignment network",
        if (live) pick("network", "Show connections", stats::setNames(seq_along(choices),
                        vapply(choices, function(v) v$label, "")), selected),
        if (live) uiOutput("network_view") else graph),
      block("Assignment checks",
    rater_groups(d),
    tags$p(tags$b(d$groups, if (d$groups == 1) " connected group across all columns" else " disconnected groups across all columns"),
      if (!is.na(d$rank)) paste0(" \u00b7 Location design rank ", d$rank, " of ", d$columns)),
    if (d$groups == 1L && any(d$identification$Findings == "Disconnected groups"))
      note("Shared levels in other columns connect this graph. These pairs still have separate groups: ",
           paste(d$identification$Effects[d$identification$Findings == "Disconnected groups"], collapse = ", "), "."),
    if (d$groups > 1L) note("Groups have no shared scale from these links alone. Avoid ranking across groups."),
    if (isTRUE(d$deficit > 0)) note("Some effects cannot be separated. Review which facets vary within units."),
    if (p$sample) tags$p("This simulated example has no separate response ID. The network can show shared units only. To check identical work, import a CSV with a response ID.")
    else if (is.null(x)) tags$p("A shared unit may have different responses. Open Check shared performances to select a rater and a response ID.")
    else tagList(
      if (identical(p$overlap$response_id, a$person))
        note("The response ID is the unit ID. This assumes one performance per unit. Choose a distinct ID if different versions exist."),
      tags$p(tags$b(paste(number(x$direct), "of", number(x$possible), "rater pairs")),
             paste0("scored at least one identical response (", p$overlap$rater_facet, ").")),
      tags$p(sprintf("Groups linked by unit (%s) %d. Groups linked by response (%s) %d.",
                     a$person, x$persons, p$overlap$response_id, x$groups)),
      tags$details(tags$summary("Raters in each response group"),
        tags$p("A group can include indirect links. Assignments count distinct rater and response combinations."),
        grid_table(x$membership)),
      tags$details(tags$summary("Ratings and units per rater"), grid_table(x$counts)),
      tags$details(tags$summary("Shared responses by rater pair"),
        tags$p("Only pairs with at least one response in common are listed."),
        grid_table(x$pairs)),
      if (x$groups > 1L) note("No common response links these groups. Cross-group comparisons rely on model assumptions. Add shared work for direct comparisons.")),
    if (length(p$unused)) note("Unused scores include ", paste(p$unused, collapse = ", "), ". Keep all permitted categories."),
    if (p$duplicate) note(number(p$duplicate), " extra ratings repeat a unit and facet combination. Check for duplicates and dependence."),
    lapply(d$warnings, note),
    tags$p(class = "muted", "Only rows with usable scores count. Check the roster for missing records."))),
    block("Which effects can be separated?",
      div(class = "diagnosis", grid_table(d$identification,
        foot = paste("The network shows one projection. The location check uses all selected facets.",
                     "Connectivity does not establish identification. A full rank does not verify thresholds or discrimination.")))))
}

spec_view <- function(p) {
  a <- p$params
  counts <- table(factor(p$ratings[[a$person]]))
  levels <- vapply(a$facets, function(key) length(unique(p$ratings[[key]])), integer(1))
  block("Model and assumptions",
    tags$p(tags$b(model_label(a)), " \u00b7 ", model_notes[[a$model]]),
    tags$p(tags$b(a$method), " \u00b7 ", method_notes[[a$method]]),
    tags$p(if (min(counts) == max(counts)) sprintf("Each unit has %d ratings.", min(counts)) else
             sprintf("Ratings per unit range from %d to %d.", min(counts), max(counts)),
           "Levels per facet \u00b7", paste(a$facets, levels, collapse = ", ")),
    if (length(a$step_facet)) tags$p("Thresholds vary by ", a$step_facet, ". ",
      if (length(a$slope_facet)) paste("Discrimination varies by", a$slope_facet)),
    if (a$model == "RSM") tags$p("Use PCM if the scoring steps should vary by a facet. Consider GMFRM if discrimination should also vary."),
    tags$p(class = "muted", "At fixed facet levels, higher unit measures predict higher scores.",
      if (a$model == "RSM") "A higher facet location predicts a lower score under the same conditions."
      else "Read locations together with the thresholds and discrimination that apply to each level."))
}

write_report <- function(file, result, p) {
  page <- tags$html(lang = "en", tags$head(tags$meta(charset = "UTF-8"),
    tags$meta(name = "viewport", content = "width=device-width, initial-scale=1"),
    tags$meta("http-equiv" = "Content-Security-Policy", content = "default-src 'none'; img-src data:; style-src 'unsafe-inline'"),
    tags$title("Many-facet analysis"), includeCSS(file.path(viewer_path,"assets","viewer.css"))),
    tags$body(tags$main(class = "report", h1("Many-facet analysis"), tags$p("mfrmr ", engine),
                        metrics(p), results_view(result, p))))
  # as.character() extracts the head for Shiny. Keep it in the standalone file.
  writeLines(enc2utf8(c("<!doctype html>", htmltools::doRenderTags(page))), file, useBytes = TRUE)
}

comparison_view <- function(cmp) {
  z <- cmp$table
  values <- z[c("Estimate", "SE", "Lower", "Upper", "Status", "SharedPersons", "SharedResponses")]
  names(values) <- c("Difference", "SE", "95% lower", "95% upper", "Status", "Shared units", "Shared responses")
  tagList(
    tags$p(tags$b(cmp$label), "(logits).", comparison_reading(cmp)),
    tags$p(tags$b(z$Interpretation), if (isFALSE(z$WithinPersonSupport))
      "The assignments alone cannot support this difference after accounting for unit ability."),
    grid_table(values[names(values) != "Status"]),
    tags$details(tags$summary("Technical details"), tags$p(z$Status), tags$p(z$LinkBasis)),
    if (!identical(z$Status, "provided")) note("Inference is withheld. A missing interval does not imply no difference."),
    tags$p(z$NextCheck), tags$p(z$Note), lapply(cmp$warnings, note),
    tags$p(class = "muted", "The pointwise 95% interval uses the fitted covariance and assumes conditional independence. It does not adjust for multiple comparisons. Treat comparisons chosen after inspecting estimates as exploratory."))
}

# Build the R recipe immediately. Render each measurement image once on
# display or HTML export and reuse it only within the current fit.
deferred_view <- function(view) htmltools::tagFunction(function() view)

figure_result <- function(value, alt, height = 5, width = 9, defer = FALSE) {
  warnings <- character()
  unavailable <- function(e) note(paste0(alt, " unavailable. ", conditionMessage(e)))
  capture <- function(w) {
    warnings <<- c(warnings, conditionMessage(w))
    invokeRestart("muffleWarning")
  }
  render <- function(plot, text, messages) {
    image <- NULL
    if (!is.null(plot)) {
      path <- tempfile(fileext = ".png")
      on.exit(unlink(path))
      ggplot2::ggsave(path, plot, device = grDevices::png, width = width, height = height,
                      dpi = 132, bg = "white", units = "in", limitsize = TRUE)
      image <- tags$img(class = "figure", alt = alt,
                        src = base64enc::dataURI(file = path, mime = "image/png"))
    }
    tagList(image, if (length(text)) table_note(text), lapply(unique(c(messages, warnings)), note))
  }
  tryCatch(withCallingHandlers({
    out <- value
    plot <- out$plot
    out$plot <- NULL
    out$view <- if (defer) {
      deferred_view(tryCatch(withCallingHandlers(render(plot, out$note, out$warnings), warning = capture),
                     error = unavailable))
    } else render(plot, out$note, out$warnings)
    out
  }, warning = capture), error = function(e) list(view = unavailable(e), code = NULL))
}

count_view <- function(d) {
  block("Category use", grid_table(d$counts, foot =
    "Each row counts retained ratings for a level. The same rating contributes to each of its facets. Zero counts keep the declared scale intact."))
}

bias_controls <- function(a) {
  ids <- a$facets
  block("Bias analysis",
    tags$p("Check whether a target level behaves differently in a particular context, such as a rater scoring one criterion."),
    if (length(ids) < 2L) note("Local bias requires two distinct facets. A single facet still supports comparisons of its main locations in an RSM or PCM.")
    else tagList(
      div(class = "pair", pick("target", "Target facet", ids, ids[1]),
          pick("context", "Context facet", ids, ids[2])),
      actionButton("screen", "Run bias analysis", class = "primary"),
      tags$p(class = "muted", "The report and script include the most recent analysis for this pair. Changing either facet clears it."),
      uiOutput("bias_result")))
}

bias_view <- function(b) {
  if (is.null(b)) return(NULL)
  if (is.null(b$table)) return(b$view)
  size <- function(x) tags$p(class = "table-size",
    sprintf("%d rows \u00b7 %d columns", nrow(x), ncol(x)),
    " \u00b7 Scroll down and across inside the table to check Holm p and status.")
  tagList(
    block("Table 13 \u00b7 Local bias", b$view,
          div(class = "bias-cells", size(b$table),
            grid_table(b$table, foot = "A local departure is conditional on the fitted calibration. It does not establish a cause. Dashes indicate unavailable results."))),
    block("Table 14 \u00b7 Pairwise bias",
          if (nrow(b$pairwise)) div(class = "bias-pairs", size(b$pairwise), grid_table(b$pairwise, foot = paste(
            "The difference is the local shift in context 1 minus the shift in context 2 for the same target.",
            sprintf("A positive difference indicates %s relative to the model in context 1 than in context 2.", b$direction),
            "The intervals are pointwise. Check the adjusted p-values and the inference status.")))
          else note("No target was observed in two comparable contexts.")))
}

context_picker <- function(p) {
  x <- curve_contexts(p)
  labels <- do.call(paste, c(unname(as.list(x)), list(sep = " / ")))
  pick("curve_row", paste("Rating context", paste(names(x), collapse = " / "), sep = " \u00b7 "),
       stats::setNames(seq_len(nrow(x)), labels))
}

practice_answer <- function(id, r, b) {
  if (length(examples[[id]]$answer))
    return(tags$details(tags$summary("Check your interpretation"), tags$p(examples[[id]]$answer)))
  if (!isTRUE(r$info$converged)) return(NULL)
  answer <- switch(id,
    core = {
      if (!identical(r$fit$model, "RSM")) return(NULL)
      x <- r$facets[r$facets$facet == "Rater", ]
      y <- x$estimate[match(c("R01", "R04"), x$term)]
      if (all(is.finite(y))) sprintf(
        "R01 is at %.3f and R04 at %.3f logits. In this RSM the higher location for %s predicts lower marks for comparable work. Use a direct contrast to assess the difference.",
        y[1], y[2], c("R01", "R04")[which.max(y)])
    },
    operational = paste("R01 and R04 are linked through other raters but share no people.",
      "Six planned ratings are absent from the file. Missing scores in the viewer count only rows present in the file."),
    half = paste("The four grades have category indices 0 to 3. Changing the labels preserves the order and the fitted probabilities.",
      "The mean rating is expressed in half-point grades, while facet locations are in logits."),
    bias = {
      if (!identical(b$pair, c("Rater", "Criterion")) || is.null(b$table)) return(NULL)
      x <- b$table[b$table$Target == "R04" & b$table$Context == "Accuracy", ]
      if (nrow(x) == 1L && isTRUE(x$Inference == "ready") && is.finite(x[["Holm p"]]))
        sprintf(paste("For R04 on Accuracy, p = %.3f and Holm p = %.3f across the cell tests.",
          "A planted effect can be hard to detect after adjustment. Table 14 asks a different question about differences between contexts."),
          x$p, x[["Holm p"]])
    })
  if (length(answer)) tags$details(tags$summary("Check your interpretation"), tags$p(answer))
}

results_view <- function(result, p, live = FALSE, selected = NULL) {
  a <- p$params
  common <- c("estimate", "interval.se", "conf.low", "conf.high", "inference_status", "inference_reason")
  plugin <- c("std.error", "real.se", "fair_m", "plugin_infit_mnsq", "plugin_outfit_mnsq",
              "plugin_infit_zstd", "plugin_outfit_zstd")
  chart <- function(id) if (live) uiOutput(id) else result$charts[[id]]$view
  design <- design_view(p, result$design, chart("network_view"), live, selected)
  posterior <- any(result$facets$fit_basis == "posterior", na.rm = TRUE)
  measures <- tagList(
    block("Facet locations",
      tags$p("Compare locations in logits within the same facet and linked group.",
        if (length(result$location_note)) result$location_note
        else "For the same ability and other facet levels, a higher location predicts a lower score."),
      if (length(result$location_note)) tags$p("Use ", jump("Category curves"),
        " to compare probabilities. For expected ratings, use ", tags$code("predict(fit, newdata, theta = ...)"),
        " in the saved R analysis."),
      if ("population_assumption_linked" %in% result$review$Code)
        note("Do not subtract locations across separate groups. Check the specific comparison and its support."),
      grid_table(result$facets, c("facet", "term", common),
        "SE is the standard error for the interval. Dashes denote unavailable values. Check the status and reason before using a 95% interval.")),
    if (live && a$model != "GPCM") div(id = "comparison-controls", block("Compare two levels",
      tags$p("Downloads include the current comparison. Keep a comparison before switching to include both. Select None to omit the current comparison."),
      pick("compare_facet", "Comparison facet", c("None" = "", a$facets)),
      uiOutput("levels"), uiOutput("difference"),
      div(class = "downloads", actionButton("keep", "Keep comparison"), actionButton("clear", "Clear kept comparisons")),
      uiOutput("kept_list"))),
    if (!live) lapply(result$comparisons, function(cmp) block("Comparison of two levels", comparison_view(cmp))),
    div(id = "unit-table", block("Unit measures",
      if (NROW(result$checks)) tagList(
        tags$h4("How to review unit intervals"),
        grid_table(result$checks, foot = paste(
          "Check the supplied records against the original assignment decisions.",
          "Sharing refers to the selection of work for extra ratings. The overlap graph alone cannot establish how it was selected."))),
      grid_table(result$units, c("term", common, "person_interval_status"),
        paste("Unit ID is", a$person, "and the measure is in logits. Review unit interval status separately from calibration.")))),
    block("Table 7 \u00b7 Measures and fit",
      tags$p(tags$b("FACETS-style reporting. "),
        "Infit and Outfit here use one estimated measure per unit (plug-in). ",
        if (posterior) "For MML model diagnostics, use the Fit tab. It accounts for uncertainty in each unit measure, so values can differ."),
      tags$h4("Facet levels"),
      grid_table(result$facets, c("facet", "term", "estimate", plugin, "inference_status", "inference_reason")),
      tags$h4(paste("Units", a$person, sep = " \u00b7 ")),
      if (!identical(result$info$person_interval_status, "ready"))
        note("Model SE and Real SE are descriptive here. Do not use them to construct a withheld interval or bypass a unit review."),
      grid_table(result$units, c("term", "estimate", plugin, "calibration_status", "person_interval_status"),
        "Measures and SEs are in logits. Fair(M) is in score units.")))
  curves <- tagList(
    block("Category characteristic curves",
      if (live) context_picker(p), chart("category_curves")),
    block("Step thresholds",
      grid_table(result$steps, c("scale", "step", common),
        if (length(p$grades) == 2L) "The binary threshold is fixed at zero." else
          paste("The first step is from", p$grades[1L], "to", p$grades[2L], "on the declared scale."))),
    if (!is.null(result$slopes)) block("Discrimination",
      grid_table(result$slopes, c("facet", "term", "relative_slope", common),
          "Relative slopes use the facet geometric mean as reference. Intervals refer to the original slopes.")),
    count_view(result$design),
    if (NROW(result$category_use)) block("Category use by rater",
      tags$p("Rater facet", result$design$links$graph$rater),
      grid_table(result$category_use)))
  fit <- tagList(
    block("Fit and rating counts",
      if (posterior) tags$p(tags$b("MML model diagnostics. "),
        "The posterior basis averages over plausible measures for each unit. Table 7 uses one measure per unit. When reporting Infit or Outfit, state which basis you used."),
      grid_table(result$facets, c("facet", "term", "fit_basis", "infit_mnsq", "infit_zstd",
                                 "outfit_mnsq", "outfit_zstd", "element_status"),
        "Inspect departures of mean squares from 1 alongside the ratings and assignment design."),
      grid_table(result$panel, foot = "Persons counts units with the indicated number of retained ratings.")),
    block("Fit pathway", chart("pathway")),
    block("Residual Q-Q plot", chart("residual_qq")))
  methods <- tagList(spec_view(p),
    block("Methods and limitations",
      tags$p(if (p$sample) paste("Simulated example", examples[[p$example]]$label, sep = " / ") else "Imported CSV", " \u00b7 Unit ", a$person,
        " \u00b7 Score ", a$score, " \u00b7 Facets ", paste(a$facets, collapse = ", "),
        if (nzchar(p$missing)) paste(" / Missing code", p$missing)),
      if (length(a$rating_levels)) tags$p(paste("Declared grades in order", paste(p$grades, collapse = ", ")),
        ". The model uses category indices starting at zero. Observed marks and Fair(M) use original grades."),
      tags$p("Person and examinee refer to the selected measurement unit. Check repeated ratings and assignment decisions before interpreting uncertainty."),
      if (a$method == "MML") tags$details(tags$summary("What are person-level sandwich SEs?"),
        tags$p("Ratings of the same unit may be related. A sandwich standard error groups ratings by unit to allow for this dependence. It still needs enough independent units. Use the R script to investigate sensitivity before relying on a narrow interval.")),
      tags$p(result$methods), tags$p(result$scope)))
  wright <- block("Wright map", chart("wright"))
  sections <- list("First Read" = first_read(result, p, live), Measures = measures,
                   Design = design, "Data audit" = audit_view(p, live),
                   Descriptives = descriptive_view(p), "Wright map" = wright,
                   "Category curves" = curves,
                   "Bias analysis" = if (live) bias_controls(a) else bias_view(result$bias),
                   Fit = fit, Methods = methods, "Analysis history" =
                     if (live) uiOutput("history_view") else history_view(result$history))
  panels <- lapply(names(sections), function(title) {
    content <- div(id = paste0("view-", gsub(" ", "-", title)), sections[[title]])
    if (live) tabPanel(title, content) else content
  })
  tagList(essential(result, a),
    if (live) do.call(tabsetPanel, c(list(id = "section",
      selected = if (p$sample) examples[[p$example]]$tab else "First Read"), panels))
    else tagList(panels, block("Reproduce this analysis",
      tags$p("Includes all input columns and the supplied plan. Share only with authorized recipients."),
      replay_link(result$code))))
}
