






























































































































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
                 "audit.R", "exercises.R", "report.R", "variables.R", "reading.R", "reproduction.R", "notebook.R", "app.R"))
    sys.source(file.path(path, file), envir = env)
  app <- shiny::shinyApp(env$ui, env$server, options = list(
    host = "127.0.0.1", port = port, launch.browser = launch.browser))
  if (!run) return(app)
  invisible(shiny::runApp(app, host = "127.0.0.1", port = port, launch.browser = launch.browser))
}
