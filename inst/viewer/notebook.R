quarto_available <- function() {
  nzchar(Sys.which("quarto")) &&
    all(vapply(c("knitr", "rmarkdown", "base64enc", "htmltools", "withr"),
               requireNamespace, logical(1L), quietly = TRUE))
}

quarto_source <- function(r) {
  # Keep the editable analysis in one chunk. The rendered download uses the
  # code that knitr actually ran, including changes made after export.
  paste(r"---(---
title: "Many-facet rating analysis"
format:
  html:
    embed-resources: true
    toc: true
    toc-title: "In this report"
    theme: cosmo
    fig-align: center
    html-math-method: plain
execute:
  echo: false
  message: false
---

```{r setup, include=FALSE}
knitr::opts_chunk$set(results = "asis", fig.width = 7, fig.height = 5)
notices <- character()
knitr::knit_hooks$set(warning = function(x, options) {
  notices <<- c(notices, sub("^## Warning: ", "", trimws(x)))
  ""
})
```

```{r analysis, include=FALSE})---", r$code, r"---(```

```{r display, include=FALSE}
# Use raw HTML blocks with escaped cell and paragraph text. This also
# keeps literal Markdown, shortcodes and backticks in imported labels.
block <- function(x) {
  x <- gsub("{", "&#123;", x, fixed = TRUE)
  x <- gsub("`", "&#96;", x, fixed = TRUE)
  cat(knitr::raw_html(x), "\n\n")
}
paragraph <- function(text) {
  text <- as.character(text)
  for (s in unique(text[!is.na(text) & nzchar(text)]))
    block(paste0("<p>", htmltools::htmlEscape(s), "</p>"))
}
tabulate_rows <- function(x, columns = names(x)) {
  if (!NROW(x)) return(invisible(NULL))
  x <- as.data.frame(x)[, columns, drop = FALSE]
  n <- nrow(x)
  if (n > 500L) {
    paragraph(sprintf("Showing 500 of %d rows. Run the attached R script for all rows.", n))
    x <- utils::head(x, 500L)
  }
  labels <- c(term = "Level", facet = "Facet", estimate = "Estimate", interval.se = "SE",
    conf.low = "95% lower", conf.high = "95% upper", inference_status = "Status",
    inference_reason = "Reason", person_interval_status = "Unit intervals",
    infit_mnsq = "Infit", outfit_mnsq = "Outfit", fit_basis = "Basis",
    pValue = "p", pAdj = "Holm p", BiasSize = "Shift", ContrastSE = "SE")
  if (!missing(columns)) {
    for (key in intersect(c("pValue", "pAdj"), names(x)))
      x[[key]] <- format.pval(x[[key]], digits = 3, eps = 0.001)
    at <- which(names(x) %in% names(labels))
    names(x)[at] <- labels[names(x)[at]]
  }
  tab <- knitr::kable(x, format = "html", escape = TRUE, digits = 3,
                      row.names = FALSE, table.attr = 'class="table table-sm"')
  block(paste0('<div tabindex="0" style="overflow-x:auto">', tab, '</div>'))
}
figure <- function(plot) {
  print(plot)
  paragraph(attr(plot, "mfrm_notes", exact = TRUE))
}
info <- mfrmr::glance(fit)
details <- summary(fit)
facets <- mfrmr::tidy(fit)
interval <- c("estimate", "interval.se", "conf.low", "conf.high", "inference_status", "inference_reason")
script <- paste(knitr::knit_code$get("analysis"), collapse = "\n")
encoded <- base64enc::base64encode(charToRaw(enc2utf8(script)))
download <- paste0('<a class="btn btn-primary" download="analysis.R" href="data:text/plain;charset=utf-8;base64,',
                   encoded, '">Save R script with embedded data</a>')
```

## First Read

```{r}
paragraph(sprintf("%s fitted by %s used %d ratings from %d units.", info$model_label,
                  info$method, info$n_obs, info$n_person))
tabulate_rows(data.frame(Converged = info$converged, Calibration = info$inference_status,
  "Unit intervals" = info$person_interval_status, "Scoring method" = info$score_method,
  check.names = FALSE))
if (!isTRUE(info$converged))
  paragraph("Estimation did not converge. Review the warnings and refit before interpreting estimates.")
counts <- data_audit$counts
paragraph(sprintf("%d missing scores were excluded. %d extra input rows repeat IDs.",
                  counts["missing"], counts["duplicates"]))
if (!is.null(roster)) paragraph(sprintf("The plan shows %d absent assignments and %d excess rows.",
                                       counts["absent"], counts["unplanned"]))
if (identical(info$person_interval_status, "withheld"))
  paragraph("Do not use withheld intervals for individual decisions.")
if (nrow(review)) {
  tabulate_rows(review, c("Scope", "Meaning", "Action", "Section", "Code"))
} else paragraph("Check each reported comparison and interval for exceptions before using it.")
if (!is.null(bias))
  paragraph(sprintf("Local bias tests are available for %d of %d cells. Check adjusted p-values in each table separately.",
                    sum(is.finite(bias$table$pValue)), nrow(bias$table)))
for (item in comparisons) {
  cmp <- summary(item)
  weights <- item$weights[1, ]
  paragraph(paste(cmp$Facet, names(weights)[weights == 1], "minus", names(weights)[weights == -1],
    sprintf("(%d shared units).", cmp$SharedPersons),
    if (isTRUE(is.finite(cmp$SharedResponses)))
      sprintf("Shared responses: %d. A shared unit can have different responses.", cmp$SharedResponses)
    else "Shared responses were not assessed.",
    cmp$Interpretation,
    if (isTRUE(cmp$SharedPersons == 0 && cmp$WithinPersonSupport))
      "The connection is indirect. Check the linking assignments." else "",
    if (!identical(cmp$Status, "provided")) "Do not interpret the missing interval as equality." else ""))
}
paragraph(notices)
```

## Reproduce this analysis

The R script includes the input ratings, any supplied assignment plan and the analysis history. It reruns the final settings. Check all columns for identifying information before sharing this report or the script.

```{r}
block(download)
```

## Data audit

An empty score occupies an input row. A missing assignment can only be counted against a plan. Check repeated IDs against the original records for multiple readings or duplicate imports.

```{r}
tabulate_rows(data_audit$summary)
if (is.null(roster)) paragraph("No assignment plan was supplied.")
if (!is.null(roster)) paragraph(if (is.null(fit$encoding$rating_records$plan))
  "The plan was used only to audit the input. It could not be applied to the unit interval checks."
  else "The model also checked the plan against retained ratings.")
if (nrow(data_audit$absent)) {
  paragraph("Planned assignments with no matching input row")
  tabulate_rows(data_audit$absent)
}
rows <- data_audit$rows
flagged <- rows$Status != "Retained" | rows[["Repeated IDs"]] |
  !rows$Plan %in% c("Matched", "Counts match", "Not checked")
if (any(flagged)) {
  paragraph("Input rows to review")
  tabulate_rows(rows[flagged, , drop = FALSE])
}
```

## Design

A shared unit may have submitted different work. Check the response IDs and the effects that can be separated before comparing levels across groups.

```{r}
tabulate_rows(identification)
if (!is.null(overlap)) {
  tabulate_rows(overlap$pair_counts)
  tabulate_rows(overlap$components)
  tabulate_rows(overlap$shared)
}
if (!is.null(network)) figure(network)
```

## Descriptive statistics

Each retained rating contributes once to the overall summary. Each facet summarizes the same ratings in the original score units.

```{r}
tabulate_rows(descriptives$overall)
tabulate_rows(descriptives$by_facet)
tabulate_rows(descriptives$frequencies)
tabulate_rows(details$panel_size)
```

## Measures

At fixed facet levels, a higher unit measure predicts higher ratings. Locations and their standard errors are in logits. Check the interval status for each row.

### Facet locations

```{r}
if (length(details$location_note)) {
  paragraph(details$location_note)
  paragraph("Use predict(fit, newdata, theta = ...) in the saved R analysis to compare expected ratings.")
} else paragraph("For the same ability and other facet levels, a higher location predicts a lower score.")
tabulate_rows(facets, c("facet", "term", interval))
if (length(comparisons)) {
  cat("\n\n### Selected comparisons\n\n")
  if (length(comparisons) > 1L)
    paragraph("The 95% intervals are pointwise, with no adjustment for multiple comparisons. Report which comparisons you planned in advance.")
  for (item in comparisons) {
    cmp <- summary(item)
    weights <- item$weights[1, ]
    paragraph(paste(cmp$Facet, names(weights)[weights == 1], "minus", names(weights)[weights == -1], "in logits"))
    tabulate_rows(cmp, c("Estimate", "SE", "Lower", "Upper", "Status", "SharedPersons", "SharedResponses"))
    paragraph(c(cmp$Interpretation, cmp$NextCheck, cmp$Note))
  }
}
```

### Unit measures

```{r}
tabulate_rows(mfrmr::tidy(fit, component = "persons"), c("term", interval, "person_interval_status"))
```

### Wright map

```{r, fig.height=7}
if (!is.null(wright_plot)) figure(wright_plot)
```

## Category curves

The curves give the probability of each grade in the selected rating context. Keep every permitted grade even when a rater never used it.

```{r}
if (!is.null(category_curves_plot)) {
  paragraph(unique(category_curves_plot$data$RatingContext))
  figure(category_curves_plot)
}
tabulate_rows(mfrmr::tidy(fit, component = "steps"), c("scale", "step", interval))
if (fit$model == "GPCM") tabulate_rows(mfrmr::tidy(fit, component = "slopes"))
if (NROW(details$category_use)) {
  paragraph(paste("Category use by rater for facet", links$graph$rater))
  tabulate_rows(details$category_use)
}
```

## Fit

Mean squares above one indicate more variation than predicted. Check ratings and assignments before attributing the pattern to a rater.

Report the basis alongside Infit and Outfit. For MML diagnostics, the posterior basis averages over plausible measures for each unit. In the viewer, FACETS-style Table 7 uses one estimate per unit (plug-in), so its values can differ.

```{r}
tabulate_rows(facets, c("facet", "term", "fit_basis", "infit_mnsq", "outfit_mnsq", "element_status"))
if (!is.null(pathway_plot)) figure(pathway_plot)
if (!is.null(residual_qq_plot)) figure(residual_qq_plot)
```

```{r}
if (!is.null(bias)) {
  cat("\n\n## Local bias\n\n")
  paragraph("Positive shifts indicate lower expected ratings for that target in that context. Tests hold calibration and unit estimates fixed. Holm adjustment applies separately to each table. Individual 95% intervals are unadjusted.")
  test <- c("Lower95", "Upper95", "pValue", "pAdj", "InferenceStatus", "InferenceReason")
  tabulate_rows(bias$table, c("FacetA", "LevelA", "FacetB", "LevelB", "ActiveRows", "BiasSize", "BiasSE", test))
  if (NROW(bias$pairwise)) {
    paragraph("Differences compare context 1 minus context 2 for the same target, in logits.")
    tabulate_rows(bias$pairwise, c("TargetLevel", "Context1", "Context2", "Contrast", "ContrastSE", test))
  }
  if (!is.null(bias_plot)) figure(bias_plot)
}
```

## Methods and limitations

```{r}
paragraph(c(details$methods_specification, details$inference_scope, details$person_intervals$scope))
paragraph(paste(R.version.string, "with mfrmr", as.character(utils::packageVersion("mfrmr"))))
```

## Analysis history

The history records choices for this input, including earlier attempts. The tables and figures above reflect the analysis run in this document.

```{r}
tabulate_rows(analysis_history)
```)---", sep = "\n")
}

render_notebook <- function(r, file) {
  if (!quarto_available())
    stop("HTML rendering requires the Quarto command line tool, knitr and rmarkdown.")
  path <- tempfile("mfrmr-quarto-")
  if (!dir.create(path, mode = "0700")) stop("Could not create a temporary folder.")
  on.exit(unlink(path, recursive = TRUE))
  source <- file.path(path, "analysis.qmd")
  writeLines(enc2utf8(quarto_source(r)), source, useBytes = TRUE)
  log <- file.path(path, "render.log")
  status <- withr::with_envvar(c(R_LIBS = paste(.libPaths(), collapse = .Platform$path.sep),
                                 QUARTO_R = R.home("bin")),
    system2(Sys.which("quarto"), c("render", shQuote(source)), stdout = log, stderr = log))
  if (status != 0L) {
    reason <- utils::tail(readLines(log, warn = FALSE, encoding = "UTF-8"), 20L)
    stop("Quarto could not render this analysis.\n", paste(reason, collapse = "\n"), call. = FALSE)
  }
  if (!file.copy(file.path(path, "analysis.html"), file, overwrite = TRUE))
    stop("Could not save the rendered HTML.")
  invisible(file)
}
