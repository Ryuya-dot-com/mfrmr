#' Explore a rating design in a local browser
#'
#' Import long-format ratings, inspect assignment overlap, choose a model,
#' fit it and save a report, R script and Quarto document.
#'
#' @param port A whole number from 1 to 65535, or `NULL` for an available port.
#' @param launch.browser Open a browser when starting the server.
#'   If false, open the address displayed in the R console.
#' @param run Run the app now. The default runs it in an interactive R
#'   session and returns an app object in a script.
#' @return With `run = FALSE`, a Shiny application object. With `run = TRUE`,
#'   the result of running the application, invisibly, when it stops.
#' @details
#' Install the optional package `shiny` to use this function. The server
#' listens on this computer only. Stop it by interrupting R. Closing the
#' browser tab alone does not stop the server.
#'
#' Under **Example**, choose a question about rater severity, incomplete
#' assignments, half-point grades or local bias. Select **Fit model** to
#' open the relevant results. In **Local bias**, also select **Run bias
#' analysis**. Open **Check your interpretation** to review the example.
#' **Reset example** restores the original settings and clears the results.
#' **Example CSV** saves the simulated ratings as a template. The R script
#' for each example includes the simulated data. Other exercises illustrate
#' disconnected teams, confounded effects, repeated rows, unused grades,
#' extreme scores and reversed scoring. Some designs deliberately stop
#' before fitting. Review the assignment checks and practice answer.
#'
#' To use your own ratings, select **Import CSV** and supply a UTF-8 file
#' with one rating per row.
#' Use anonymous IDs before import. Reports retain the supplied labels.
#' Select the unit and score columns. The remaining facet choices show
#' input level counts or flags for constant, unique or incomplete columns.
#' Select conditions that belong in the analysis. If two raters hear different recordings
#' of one script, give each recording its own ID within the script.
#'
#' For 2 to 100 consecutive integer grades, enter both endpoints. For
#' decimal or uneven grades, choose **List all scores** and enter the
#' complete rubric, for example `0, 0.5, 1, 2`. Include unused categories.
#' Use individual ratings. An average of multiple ratings is a different
#' observation. A grade outside the rubric stops the analysis.
#'
#' Descriptive statistics summarize retained ratings in the original
#' units, overall and by level of each facet. Each rating counts once.
#' SD is the sample standard deviation. The frequency table includes
#' unused grades. Open a question mark for interpretation help.
#'
#' Choose an RSM or PCM with MML, JML or CML. For a GMFRM the viewer
#' supports MML with one threshold facet and one discrimination facet.
#' For RSM and PCM, choose two levels of one facet to inspect their
#' location contrast and its inference status. Select **Keep comparison**
#' before switching to save multiple contrasts. Kept contrasts expire
#' on refitting. Each interval is pointwise and unadjusted for multiplicity.
#' The current and kept comparisons are included in the HTML report,
#' Quarto document and R script.
#' Review the groups, individual workloads and pair counts separately.
#' The viewer does not select a model, score new people or make decisions.
#'
#' The assignment graph shows one projection at a time. Check the table
#' below it for effects that cannot be separated. A full location rank
#' does not establish that thresholds and slopes can be estimated.
#' Inspect the Wright map, category curves for an observed rating context,
#' measures and fit. To explore local bias, select a target and a different
#' context facet and run the analysis. Review the inference status and
#' Holm-adjusted p-values separately for cells and pairwise differences.
#'
#' The report includes the selected plots and up to 500 rows per table.
#' Under **Use an assignment plan**, import a CSV with one row per planned
#' assignment and the same ID columns, including any selected response ID.
#' **Data audit** separates missing scores from absent assignments and
#' counts repeated IDs. Download the full rows to check individual records.
#' **First Read** explains convergence, calibration, individual intervals
#' and the checks needed before reporting a comparison or local bias.
#'
#' **Analysis history** records settings and actions for this input.
#' A new file, example or reset clears it. Save before switching.
#' The R script and Quarto document rerun the final analysis, including
#' current and kept comparisons and the current bias analysis. Both include the history,
#' input and any supplied plan, including unused columns. HTML files
#' contain the data too. Anonymize all columns before import.
#' **Save report (HTML)** saves current results. **Render Quarto HTML**
#' reruns the analysis locally using the Quarto CLI, knitr and rmarkdown.
#' With the optional package `openxlsx`, download FACETS-style
#' tables after running a bias analysis or fitting a single-facet model.
#' @seealso [fit_mfrm()], [check_mfrm_connectivity()], [estimate_bias()],
#'   [export_facets_tables()], [plot.mfrm_fit()]
#' @examples
#' if (requireNamespace("shiny", quietly = TRUE)) {
#'   app <- mfrmr_viewer(run = FALSE)
#'   stopifnot(inherits(app, "shiny.appobj"))
#' }
#' if (interactive()) mfrmr_viewer()
#' @export
mfrmr_viewer <- function(port = NULL, launch.browser = interactive(), run = interactive()) {
  if (!is.null(port) && (!is.numeric(port) || length(port) != 1L ||
      !is.finite(port) || port < 1 || port > 65535 || port != trunc(port)))
    stop("Use NULL or a whole-number port between 1 and 65535.", call. = FALSE)
  for (flag in list(run, launch.browser))
    if (!is.logical(flag) || length(flag) != 1L || is.na(flag))
      stop("run and launch.browser must each be TRUE or FALSE.", call. = FALSE)
  if (!requireNamespace("shiny", quietly = TRUE) || utils::packageVersion("shiny") < "1.7.0")
    stop("Install shiny (>= 1.7.0) to use mfrmr_viewer().", call. = FALSE)
  path <- system.file("viewer", package = "mfrmr", mustWork = TRUE)
  env <- new.env(parent = asNamespace("shiny"))
  env$viewer_path <- path
  env$.mfrm_viewer_readiness <- .mfrm_viewer_readiness
  env$.mfrm_rating_scale <- .mfrm_rating_scale
  env$.mfrm_grade_tol <- .mfrm_grade_tol
  env$.mfrm_grade_index <- .mfrm_grade_index
  for (file in c("identification.R", "measurement.R", "bias.R", "descriptives.R", "analysis.R",
                 "audit.R", "exercises.R", "report.R", "reading.R", "reproduction.R", "notebook.R", "app.R"))
    sys.source(file.path(path, file), envir = env)
  app <- shiny::shinyApp(env$ui, env$server, options = list(
    host = "127.0.0.1", port = port, launch.browser = launch.browser))
  if (!run) return(app)
  invisible(shiny::runApp(app, host = "127.0.0.1", port = port, launch.browser = launch.browser))
}
