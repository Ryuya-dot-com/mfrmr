# Names are data, never DOM identifiers. The table and the compact selectors
# both edit the same Shiny inputs, including column names containing commas.
variable_overview <- function(x) {
  lapply(x, function(column) {
    raw <- as.character(column)
    absent <- is.na(raw) | trimws(raw) %in% c("", "NA")
    values <- unique(raw[!absent])
    # Repeated numeric sets can be either ratings or codes. Never infer a scale.
    marks <- if (length(values) >= 2L && length(values) <= 100L && length(values) < sum(!absent)) {
      numeric_values <- suppressWarnings(as.numeric(values))
      if (all(is.finite(numeric_values))) sort(unique(numeric_values))
    }
    list(count = length(values), missing = sum(absent),
         marks = marks,
         preview = paste(strtrim(utils::head(values, 3L), 24L), collapse = ", "))
  })
}

variable_table <- function(fields, person, score, facets, work) {
  columns <- names(fields)
  div(class = "scroll variables", tabindex = "0",
    tags$table(tags$thead(tags$tr(lapply(c("Variable", "Distinct", "Missing", "Sample", "Role"),
                                          function(x) tags$th(scope = "col", x)))),
      tags$tbody(lapply(seq_along(fields), function(i) {
        id <- columns[i]
        f <- fields[[i]]
        role <- if (identical(id, person)) "person" else if (identical(id, score)) "score" else
          if (id %in% facets) "facet" else "unused"
        options <- c("Unused" = "unused", "Unit ID" = "person", "Score" = "score", "Facet" = "facet")
        if (identical(id, work)) names(options)[1L] <- "Response ID"
        tags$tr(tags$th(scope = "row", id,
                  if (identical(id, work)) tags$small("Response ID")),
          tags$td(f$count), tags$td(f$missing), tags$td(class = "sample-values", f$preview),
          tags$td(tags$select(class = paste("form-control role-picker", role),
            id = paste0("variable-", i), `data-column` = id, `aria-label` = paste("Role for", id),
            lapply(seq_along(options), function(k)
              tags$option(value = options[k], selected = if (role == options[k]) "selected",
                          names(options)[k])))))
      }))))
}

# Numeric IDs and separate score columns can share a scale. Ask instead of
# deciding which interpretation is correct, including columns used as facets.
other_score_columns <- function(data, p) {
  ids <- setdiff(names(data), c(p$params$person, p$params$score, p$overlap$response_id))
  code <- trimws(p$missing)
  number <- suppressWarnings(as.numeric(code))
  matches <- vapply(data[ids], function(col) {
    text <- trimws(as.character(col))
    text <- text[!is.na(text) & !text %in% c("", "NA", code)]
    values <- suppressWarnings(as.numeric(unique(text)))
    if (any(!is.finite(values))) return(FALSE)
    if (is.finite(number)) values <- values[abs(values - number) > .mfrm_grade_tol(values, number)]
    length(values) > 0L && !anyNA(.mfrm_grade_index(values, p$grades))
  }, TRUE)
  ids[matches]
}

layout_help <- function() {
  tags$details(class = "layout-help",
    tags$summary("Are your criteria in separate columns?"),
    tags$p("Keep the unit, rater and task IDs on each row. If each criterion has its own score column, reshape the file in R or a spreadsheet before import."),
    grid_table(data.frame(Person = c("P01", "P01"), Rater = "R01", Task = "T1",
                          Criterion = c("Accuracy", "Fluency"), Score = c(3L, 4L))),
    tags$p("Here, Accuracy and Fluency are values of Criterion. Select Criterion as a facet and Score as the only score column."))
}

# Give one next action. Completion here only describes the inputs, never inference.
setup_guide <- function(fields, input, p, d, others, confirmed, result) {
  step <- function(index, title, text, target = NULL, label = NULL) {
    div(class = "setup-guide",
      div(class = "guide-stages", `aria-label` = "Setup progress",
        lapply(seq_along(stages), function(i)
          tags$span(class = if (i < index) "done" else if (i == index) "here",
                    `aria-current` = if (i == index) "step", stages[i]))),
      h2(title), tags$p(text, if (!is.null(target))
        tags$a(class = "jump", href = paste0("#", target), `data-setup` = target, label)))
  }
  stages <- c("Import", "Variables", "Scale", "Design")
  if (is.null(fields))
    return(step(1, "Start with one rating per row", "Choose a CSV or select Example to explore simulated ratings."))
  if (is.null(p)) return(NULL)
  missing <- c(if (!isTRUE(input$person %in% names(fields))) "Unit ID",
               if (!isTRUE(input$score %in% names(fields))) "Score",
               if (!length(input$facets)) "at least one Facet")
  if (length(missing)) {
    marks <- Filter(Negate(is.null), lapply(fields, function(f) f$marks))
    same <- names(marks)[duplicated(marks) | duplicated(marks, fromLast = TRUE)]
    return(tagList(
      step(2, "Assign the columns", paste0("Still needed: ", paste(missing, collapse = ", "), ".")),
      if (length(same)) note(tags$b("Check for separate score columns."),
        paste("Columns with matching sets of numeric values include", paste0(paste(same, collapse = ", "), ".")),
        "If they hold scores for different criteria, reshape them into Criterion and Score before import. If they are codes, assign their actual roles.")))
  }
  if (inherits(p, "error") || inherits(d, "error")) {
    msg <- conditionMessage(if (inherits(p, "error")) p else d)
    if (grepl("rater facet and a separate response", msg, fixed = TRUE))
      return(step(2, "Complete the overlap check", msg, "shared", "Check shared performances"))
    if (grepl("score|grade|minimum|maximum", msg, ignore.case = TRUE))
      return(step(3, "Check the rating scale", msg, "scale", "Rating scale"))
    return(step(4, "Review the inputs", msg))
  }
  if (length(others) && !confirmed)
    return(step(3, "Is there one score per row?", "Another column could also contain ratings.",
                "score-check", "Review columns"))
  if (is.null(d)) return(NULL)
  if (inherits(result, "error"))
    return(step(4, "Estimation stopped", conditionMessage(result)))
  alert <- isTRUE(d$deficit > 0) || isTRUE(d$groups > 1)
  step(4, if (alert) "Review which effects can be separated" else "Check the assignment design",
       if (alert) "Some comparisons may need extra assumptions."
       else sprintf("Check the links before fitting %s with %s.", model_label(p$params), p$params$method),
       "assignment", "Assignment network")
}
