.mfrm_interactive_types <- c("wright", "category_curves", "steps", "raters", "pathway", "fit_sensitivity", "slopes")

# ggplotly keeps evaluated R formulas in attrs. Retain them while editing the
# widget, but serialize only the built traces and layout for the browser.
.mfrm_widget <- function(p) {
  widget <- plotly::ggplotly(p, tooltip = "text")
  widget$preRenderHook <- .mfrm_widget_hook(widget$preRenderHook)
  widget
}

.mfrm_widget_hook <- function(build) {
  force(build)
  function(widget) {
    if (is.function(build)) widget <- build(widget)
    widget$x$attrs <- NULL
    widget
  }
}

.mfrm_plotly <- function(p, type, show_notes = FALSE) {
  if (!type %in% .mfrm_interactive_types)
    stop("Interactive plots support: ", paste(.mfrm_interactive_types, collapse = ", "), ".", call. = FALSE)
  if (!requireNamespace("plotly", quietly = TRUE))
    stop("Install the optional 'plotly' package for interactive plots.", call. = FALSE)
  notes <- attr(p, "mfrm_notes", exact = TRUE)
  labelled <- !is.null(attr(p, "mfrm_direction", exact = TRUE))
  # Explicit groups keep row-specific hover labels from splitting connected lines.
  for (i in seq_along(p$layers)) {
    layer <- p$layers[[i]]
    d <- if (is.data.frame(layer$data)) layer$data else p$data
    if (!is.data.frame(d) || !nrow(d)) next
    fields <- if (type == "slopes" && inherits(layer$geom, "GeomPoint")) {
      c("Facet", "Level", "Estimate", "FamilyGM", "RelativeSlope",
        if (all(is.finite(d$Low))) c("Low", "High"), "InferenceStatus")
    } else if (inherits(layer$geom, "GeomRect")) {
      c("Group", "Lower", "Upper", "Count", "BinCount", "FairAverage")
    } else if (inherits(layer$geom, "GeomText") && "Mark" %in% names(d)) {
      c("Lower", "Upper", "Count")
    } else if (inherits(layer$geom, "GeomText") && "FairAverage" %in% names(d)) {
      c("FairAverage", "Logit", "Reference")
    } else if (inherits(layer$geom, "GeomText") && "LabelY" %in% names(d)) {
      c("Panel", "Element", "Logit")
    } else if (inherits(layer$geom, "GeomPolygon")) {
      c("Logit", "Density")
    } else if (type == "wright" && inherits(layer$geom, "GeomPath") && "Density" %in% names(d)) {
      c("Group", "Logit", "Density")
    } else if (type == "wright" && "Selected" %in% names(d)) {
      c("Panel", "Element", "Logit", "Statistic", "FitBasis", "FitMnSq", "Status",
        if (any(nzchar(d$Reason))) "Reason", "Lower", "Upper")
    } else if (inherits(layer$geom, c("GeomPoint", "GeomLine", "GeomStep"))) {
      intersect(c(if (type == "wright") "Group", "Panel", "Element", "Logit", "ScaleAverage", "Reference", "ScaleGroup", "RatingContext", "LinearMeasure", "theta",
        "Category", "Probability", "Facet", "Level", "Estimate", "FitBasis", "Statistic", "FitMnSq",
        "PlotInfit", "FitZSTD", "DiagnosticFlag", "FitBand", "HalfWidth", "RuleDirection", "FlaggedCount",
        "Range", "TotalElements", "UnavailableMnSqCount", "UnresolvedZSTDCount"), names(d))
    }
    fields <- intersect(fields, names(d))
    if (type == "wright" && inherits(layer$geom, "GeomPoint") && !"Panel" %in% names(d))
      fields <- c(fields, intersect(c("PosteriorSD", "ModelSE"), names(d)))
    if (!length(fields)) next
    text <- lapply(fields, function(f) {
      v <- d[[f]]
      if (is.numeric(v)) v <- format(signif(v, 5), trim = TRUE)
      label <- switch(f, FamilyGM = "Facet geometric mean", RelativeSlope = "Ratio to facet mean",
        Low = "95% lower limit", High = "95% upper limit", PlotInfit = "Infit MnSq", FitMnSq = "MnSq", FitZSTD = "ZSTD",
        PosteriorSD = "EAP posterior SD (logits)", ModelSE = "Model SE (logits)",
        ScaleAverage = "Fair average on shared scale",
        theta = if (labelled) "Person measure" else "Person ability",
        FairAverage = "Fair average", Lower = "Lower logit", Upper = "Upper logit",
        gsub("([a-z])([A-Z])", "\\1 \\2", f))
      value <- paste0(label, ": ", .tidymfrm_escape_html(as.character(v)))
      if (f %in% c("PosteriorSD", "ModelSE")) value[!is.finite(d[[f]])] <- "Precision unavailable"
      value
    })
    d$.hover <- do.call(paste, c(text, sep = "<br>"))
    groups <- intersect(c("Category", "Panel", "RuleDirection", "FitBasis", "Facet", "Statistic"), names(d))
    d$.hover_group <- if (length(groups)) interaction(d[groups], drop = TRUE) else 1L
    mapping <- layer$mapping
    mapping$text <- ggplot2::aes(text = .data$.hover)$text
    if (inherits(layer$geom, c("GeomLine", "GeomPath", "GeomStep", "GeomPolygon")))
      mapping$group <- ggplot2::aes(group = .data$.hover_group)$group
    if (inherits(layer$geom, "GeomRect")) {
      d$.hover_group <- if ("FairAverage" %in% names(d)) seq_len(nrow(d)) else d$Lower
      mapping$group <- ggplot2::aes(group = .data$.hover_group)$group
    }
    layer$mapping <- mapping
    layer$data <- d
  }
  w <- .mfrm_widget(p)
  # ggplotly drops captions. Wright maps attach theirs to the axis below.
  # Rubric labels and calibration holds remain visible without show_notes.
  if (type != "wright" && length(p$labels$caption))
    w <- htmlwidgets::prependContent(w, htmltools::tags$p(p$labels$caption))
  if (type %in% c("raters", "pathway")) {
    for (i in seq_along(w$x$data))
      if (identical(w$x$data[[i]]$mode, "text")) w$x$data[[i]]$textposition <- "middle right"
  }
  if (type == "wright") {
    keys <- attr(p, "mfrm_wright_legend", exact = TRUE)
    extra <- !is.null(attr(p, "mfrm_wright_raters", exact = TRUE))
    if (length(keys)) {
      title <- w$x$layout$xaxis$title$text
      if (extra) title <- .tidymfrm_escape_html(title)
      w$x$layout$xaxis$title$text <- gsub("\n", "<br>", title)
      w$x$layout$legend$y <- if (extra) -.28 else -.21
      w$x$layout$margin$b <- if (extra) 145 else 115
    }
    ticks <- w$x$layout$xaxis$ticktext
    group <- startsWith(ticks, "\n")
    if (any(group)) {
      ticks[group] <- paste0("<br>", .tidymfrm_escape_html(substring(ticks[group], 2L)))
      w$x$layout$xaxis$ticktext <- ticks
    }
    bands <- attr(p, "mfrm_fair_bands", exact = TRUE)
    if (!is.null(bands)) attr(w, "mfrm_fair_bands") <- bands
    if (length(p$labels$caption)) {
      # ggplotly drops captions. Keep the meaning of the background visible.
      lines <- unlist(strsplit(c(p$labels$x, p$labels$caption), "\n", fixed = TRUE))
      w$x$layout$xaxis$title$text <- paste(lines, collapse = "<br>")
      w$x$layout$margin$b <- max(50 + 22 * (length(lines) - 1L), w$x$layout$margin$b)
    }
    # ggplotly omits geom_text hjust; keep the frequency symbols to the left of the ruler.
    for (i in seq_along(w$x$data)) {
      tr <- w$x$data[[i]]
      if (length(keys)) {
        if (extra && identical(tr$mode, "lines") && !any(nzchar(tr$text)))
          w$x$data[[i]]$hoverinfo <- "skip"
        key <- tr$legendgroup %||% ""
        if (extra && !key %in% keys) key <- sub("^\\((.*),1\\)$", "\\1", key)
        if (key %in% keys) {
          w$x$data[[i]]$name <- .tidymfrm_escape_html(key)
          w$x$data[[i]]$legendgroup <- key
        } else {
          w$x$data[[i]]$showlegend <- FALSE
        }
      }
      if (identical(tr$mode, "text") && any(startsWith(as.character(tr$hovertext), "Lower logit: ")))
        w$x$data[[i]]$textposition <- "middle left"
      if (identical(tr$mode, "text") && any(grepl("^(Fair average|Panel): ", tr$hovertext)))
        w$x$data[[i]]$textposition <- "middle right"
    }
  }
  extra <- setdiff(notes, c(p$labels$caption, attr(p, "mfrm_visible_notes", exact = TRUE)))
  if (isTRUE(show_notes) && length(extra))
    w <- htmlwidgets::appendContent(w, htmltools::tags$ul(lapply(extra, htmltools::tags$li)))
  if (type == "fit_sensitivity") attr(w, "sensitivity_table") <- attr(p, "sensitivity_table", exact = TRUE)
  attr(w, "mfrm_fair_average") <- attr(p, "mfrm_fair_average", exact = TRUE)
  attr(w, "mfrm_notes") <- notes
  w
}
