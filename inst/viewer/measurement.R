viewer_measurement <- function(fit, type, context = NULL) {
  type <- match.arg(type, c("wright", "category_curves", "pathway", "residual_qq"))
  args <- list(quote(graphics::plot), quote(fit), type = type, palette = "viridis", base_size = 12)
  if (type == "category_curves") {
    facets <- fit$encoding$base_facets
    if (!is.data.frame(context) || nrow(context) != 1L || !all(facets %in% names(context)))
      stop("Select one rating context with a level for every fitted facet.", call. = FALSE)
    context <- context[facets]
    values <- vapply(context, as.character, "", USE.NAMES = FALSE)
    # Keep imported column names (including backticks) as string literals in the script.
    args$newdata <- substitute(stats::setNames(ROW, FACETS), list(
      ROW = as.call(c(list(quote(data.frame)), as.list(values))), FACETS = facets))
  }
  expr <- substitute(PLOT + ggplot2::theme(
    panel.border = ggplot2::element_blank(), panel.grid.major = ggplot2::element_blank(),
    strip.background = ggplot2::element_blank(), axis.line = ggplot2::element_line(linewidth = 0.35)
  ), list(PLOT = as.call(args)))
  warnings <- character()
  measurement_plot <- withCallingHandlers(eval(expr), warning = function(w) {
    warnings <<- c(warnings, conditionMessage(w))
    invokeRestart("muffleWarning")
  })
  notes <- unique(attr(measurement_plot, "mfrm_notes", exact = TRUE))
  # The browser shows static figures and has no workflow object.
  notes <- sub("Read the labels in the interactive map or the coefficient table for",
               "Check the tables for", notes, fixed = TRUE)
  notes[startsWith(notes, "Pathway bands classify")] <-
    "The screening bands use the mean square alone."
  notes <- sub("([^.!?])$", "\\1.", notes)
  code <- c(paste0("measurement_plot <- ", paste(deparse(expr), collapse = "\n")),
            'print(unique(attr(measurement_plot, "mfrm_notes", exact = TRUE)))')
  if (type == "category_curves") {
    # The engine may return no layers or only missing probabilities for a held context.
    check <- quote(if (!any(is.finite(measurement_plot$data$Probability))) {
      measurement_plot <- ggplot2::ggplot() + ggplot2::theme_void() +
        ggplot2::annotate("text", x = 0, y = 0,
          label = "Category curves withheld.\nCheck category use and calibration.")
    })
    eval(check)
    code <- c(code, deparse(check))
    if (!any(is.finite(measurement_plot$data$Probability)))
      warnings <- c("Category curves withheld. Check category use and calibration.", warnings)
  }
  guide <- switch(type,
    wright = "Read unit measures and facet locations vertically. Compare levels within the same facet and linked group.",
    category_curves = paste0("The selected rating context is ",
      paste(facets, values, sep = " = ", collapse = ", "), "."),
    pathway = "Use departures from an Infit mean square of 1 to guide a review of ratings and assignments.",
    residual_qq = "Compare the ordered Pearson residuals with the diagonal. Discrete scores and repeated ratings can affect the pattern.")
  if (type == "category_curves" && fit$model %in% c("RSM", "PCM") &&
      any(is.finite(measurement_plot$data$Probability))) {
    shift <- -stats::predict(fit, newdata = context, type = "link", theta = 0)
    if (is.finite(shift)) guide <- paste(guide,
      sprintf(paste("Adjacent categories are equally likely at the step threshold plus the sum",
                    "of the selected facet locations (%+.3f logits)."), shift))
  }
  if (!isTRUE(fit$converged)) guide <- "Check convergence and refit before interpreting these results."
  list(plot = measurement_plot, note = paste(c(guide, notes), collapse = " "),
       warnings = unique(warnings),
       code = paste(c(code, paste0(type, "_plot <- measurement_plot"),
                      "if (interactive()) print(measurement_plot)"), collapse = "\n"))
}
