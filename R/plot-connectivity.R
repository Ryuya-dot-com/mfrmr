# Use one vertical band per component. Order the left nodes by their
# neighbours so units with the same assignment are adjacent.
.mfrm_graph_raters <- function(edges) {
  nodes <- unique(edges[c("Rater", "Component")])
  nodes[.mfrm_order_radix(nodes$Component, nodes$Rater), , drop = FALSE]
}

.mfrm_graph_columns <- function(view) {
  e <- view$edges
  right <- .mfrm_graph_raters(e)
  j <- match(e$Rater, right$Rater)
  left <- unique(e[c("Person", "Component")])
  mean_rank <- tapply(j, e$Person, mean)
  left <- left[.mfrm_order_radix(left$Component, mean_rank[left$Person], left$Person), ]
  sizes <- pmax(view$components$Persons, view$components$FacetLevels)
  offsets <- c(0, cumsum(sizes + 1L))
  column <- function(ids, comp, side) {
    y <- stats::ave(seq_along(ids), comp, FUN = function(z)
      (seq_along(z) - .5) / length(z))
    data.frame(Label = ids, Side = side, Component = comp, X = side - 1,
               Y = -(offsets[comp] + sizes[comp] * y),
               Bridge = side == 1L & ids %in% view$bridges)
  }
  nodes <- rbind(column(left$Person, left$Component, 1L), column(right$Rater, right$Component, 2L))
  i <- match(e$Person, left$Person)
  links <- data.frame(From = e$Person, To = e$Rater, X = 0, Y = nodes$Y[i],
                      Xend = 1, Yend = nodes$Y[nrow(left) + j], Component = e$Component)
  list(nodes = nodes, links = links)
}

.mfrm_graph_circle <- function(view) {
  nodes <- .mfrm_graph_raters(view$edges)
  n <- nrow(nodes)
  angle <- (seq_len(n) - 1L) * (2 * pi / n) + if (n == 2L) pi / 2 else 0
  nodes <- data.frame(Label = nodes$Rater, Component = nodes$Component,
                      X = sin(angle), Y = cos(angle), Bridge = FALSE)
  if (n == 1L) nodes$Y <- 0
  pairs <- .mfrm_graph_pairs(view$edges)
  i <- match(pairs$RaterA, nodes$Label)
  j <- match(pairs$RaterB, nodes$Label)
  links <- data.frame(From = pairs$RaterA, To = pairs$RaterB, Shared = pairs$Shared,
                      X = nodes$X[i], Y = nodes$Y[i], Xend = nodes$X[j], Yend = nodes$Y[j],
                      Component = nodes$Component[i])
  list(nodes = nodes, links = links)
}

.mfrm_graph_design <- function(x) {
  sub <- NULL
  d <- x$design_rank
  if (!is.null(d)) {
    # Projected groups can differ from the groups in the full design.
    rank <- if (is.na(d$full_rank)) "Rank not assessed" else sprintf("Rank %d/%d", d$rank, d$columns)
    label <- if (isTRUE(d$fixed_persons > 0L)) "Fixed abilities" else "Full design"
    if (length(d$anchored_facets))
      label <- if (isTRUE(d$fixed_persons > 0L)) "Fixed abilities and facet anchors" else "Facet anchors"
    full <- sprintf("%s  |  %d group%s  |  %s",
                    if (is.na(d$full_rank)) "Full design" else label,
                    x$n_subsets,
                    if (x$n_subsets == 1L) "" else "s", rank)
    sub <- c(full, if (is.na(d$full_rank)) "See summary for the reason." else
      if (!d$full_rank) "Some effects cannot be separated." else
      if (d$columns == 0L) "No free location effects." else "No rank deficit detected.")
    paths <- x$rater_links
    if (!is.null(paths) && nrow(paths) > 1L && any(paths$Groups > 1L)) {
      counts <- paste(paths$Through, paths$Groups, collapse = "  |  ")
      sub <- c(sub, if (nchar(counts, type = "width") <= 38L)
        paste("Rater groups by", counts) else "See summary for rater groups by facet.")
    }
  }
  sub
}

plot.mfrm_connectivity <- function(x, type = c("assignment", "raters", "components", "facets",
                                               "heatmap", "overlap"),
                                   unit = c("person", "response"), facets = NULL,
                                   palette = c("viridis", "okabe_ito", "monochrome"),
                                   labels = NULL, base_size = 11, ..., interactive = FALSE,
                                   raters = NULL, collapse = FALSE) {
  if (!is.null(x$double_scoring) && is.null(x$n_obs))
    stop("For a score-free audit, inspect double_scoring$pairs and double_scoring$raters. Supply scored rows for model plots.", call. = FALSE)
  type <- match.arg(type)
  unit <- match.arg(unit)
  palette <- match.arg(palette)
  if (length(list(...))) stop("Unused connectivity plot arguments.", call. = FALSE)
  if (xor(type == "facets", !is.null(facets)))
    stop("Supply two facets only with type = 'facets'.", call. = FALSE)
  if (!is.null(labels) && (!is.logical(labels) || length(labels) != 1L || is.na(labels)))
    stop("labels must be TRUE, FALSE or NULL.", call. = FALSE)
  if (!is.numeric(base_size) || length(base_size) != 1L || !is.finite(base_size) || base_size <= 0)
    stop("base_size must be a positive number.", call. = FALSE)
  if (!is.logical(interactive) || length(interactive) != 1L || is.na(interactive))
    stop("interactive must be TRUE or FALSE.", call. = FALSE)
  circle <- type == "raters"
  tiles <- type %in% c("heatmap", "overlap")
  if (!is.null(raters) && !circle && !tiles)
    stop("Use raters only with 'raters', 'heatmap' or 'overlap'.", call. = FALSE)
  if (!is.logical(collapse) || length(collapse) != 1L || is.na(collapse) ||
      (collapse && type != "heatmap"))
    stop("collapse must be logical and can only be enabled for 'heatmap'.", call. = FALSE)
  view <- .mfrm_graph_view(x, unit, facets, raters, bridges = !circle && !tiles)
  design <- .mfrm_graph_design(x)
  shared <- if (unit == "person") "Shared persons" else "Shared responses"
  if (tiles) {
    total <- length(unique(x$graph$data[[x$graph$rater]]))
    scope <- sprintf("Raters %d of %d  |  %s %d  |  Assignments %d  |  Groups shown %d",
                     sum(view$components$FacetLevels), total,
                     if (unit == "person") "Persons" else "Responses",
                     sum(view$components$Persons), nrow(view$edges), nrow(view$components))
    if (!is.null(raters)) scope <- paste(scope, "(subset selected)")
    caption <- paste(c(scope, design), collapse = "\n")
    return(.mfrm_graph_tiles(view, type, shared, collapse, labels, palette, base_size, caption, interactive))
  }
  layout <- if (circle) .mfrm_graph_circle(view) else .mfrm_graph_columns(view)
  nodes <- layout$nodes
  links <- layout$links
  n_comp <- nrow(view$components)
  by_component <- type == "components" || circle
  group_labels <- if (by_component) paste("Group", seq_len(n_comp)) else view$sides
  nodes$Group <- factor(if (by_component) nodes$Component else nodes$Side,
                        levels = seq_along(group_labels), labels = group_labels)
  nodes$Symbol <- if (circle) 21L else ifelse(nodes$Bridge, 23L, ifelse(nodes$Side == 1L, 21L, 22L))
  nodes$Kind <- if (circle) view$sides[2L] else view$sides[nodes$Side]
  nodes$Show <- if (!is.null(labels)) labels else if (circle) nrow(nodes) <= 24L else
    tabulate(nodes$Side)[nodes$Side] <= 24L | nodes$Bridge
  nodes$Hjust <- if (circle) .5 else ifelse(nodes$Side == 1L, 1, 0)
  nodes$LabelX <- if (circle) nodes$X * 1.24 else ifelse(nodes$Side == 1L, -.05, 1.05)
  nodes$LabelY <- if (circle && nrow(nodes) == 1L) .2 else if (circle) nodes$Y * 1.2 else nodes$Y
  title <- switch(type,
    assignment = "Observed assignments", raters = paste("Rater network by", tolower(shared)),
    components = "Connected groups of raters", facets = "Observed facet connections")
  sub <- sprintf("%s and %s  |  %s %d  |  Groups %d", view$sides[1L], view$sides[2L],
                 if (type == "facets") "Links" else "Assignments", nrow(view$edges), n_comp)
  if (!is.null(raters)) {
    total <- length(unique(x$graph$data[[x$graph$rater]]))
    sub <- sprintf("Raters %d of %d  |  %s %d  |  Assignments %d  |  Groups shown %d",
                   sum(view$components$FacetLevels), total,
                   if (unit == "person") "Persons" else "Responses",
                   sum(view$components$Persons), nrow(view$edges), n_comp)
  }
  sub <- c(sub, design)
  note <- if (any(nodes$Bridge)) "A diamond marks a unit whose removal separates raters."
  if (circle && !nrow(links)) note <- "No rater pair shares a unit."
  if (type == "components") {
    removal <- .mfrm_common_note(.mfrm_without_common(view$edges), unit)
    if (length(removal)) note <- paste(c(note, strwrap(removal, width = 62L)), collapse = "\n")
  }
  edges <- width_scale <- NULL
  if (nrow(links)) {
    map <- ggplot2::aes(x = .data$X, y = .data$Y, xend = .data$Xend, yend = .data$Yend)
    if (circle) map$linewidth <- ggplot2::aes(linewidth = .data$Shared)$linewidth
    edges <- ggplot2::geom_segment(map, data = links, colour = "#526779", alpha = .62)
    if (circle) {
      breaks <- sort(unique(links$Shared))
      if (length(breaks) > 5L) breaks <- breaks[round(seq(1, length(breaks), length.out = 5L))]
      width_scale <- ggplot2::scale_linewidth_continuous(name = shared, breaks = breaks, range = c(.6, 2.8))
    }
  }
  colours <- .mfrm_cvd_palette(length(group_labels), palette)
  p <- ggplot2::ggplot(nodes) + list(
    edges, width_scale,
    ggplot2::geom_point(ggplot2::aes(x = .data$X, y = .data$Y,
      fill = .data$Group, shape = .data$Symbol), size = if (circle) 4.5 else 3.3,
      colour = "#23323E", stroke = .55),
    ggplot2::scale_shape_identity(),
    ggplot2::scale_fill_manual(name = NULL, values = colours, labels = group_labels,
      guide = if (by_component && (n_comp == 1L || n_comp > 8L)) "none" else
        ggplot2::guide_legend(override.aes = list(shape = if (by_component) 21L else c(21L, 22L)))),
    ggplot2::labs(title = title, subtitle = paste(sub, collapse = "\n"), caption = note),
    ggplot2::theme_void(base_size = base_size),
    ggplot2::theme(legend.position = "bottom", plot.title.position = "plot",
      plot.title = ggplot2::element_text(face = "bold", margin = ggplot2::margin(b = 4)),
      plot.subtitle = ggplot2::element_text(margin = ggplot2::margin(b = 8)),
      plot.margin = ggplot2::margin(10, 14, 10, 14), plot.background = ggplot2::element_rect(fill = "white", colour = NA)),
    if (any(nodes$Show)) ggplot2::geom_text(ggplot2::aes(x = .data$LabelX, y = .data$LabelY, label = .data$Label,
      hjust = .data$Hjust), data = nodes[nodes$Show, ], size = base_size * .31, colour = "#172331"),
    if (circle) ggplot2::coord_fixed(xlim = c(-1.48, 1.48), ylim = c(-1.25, 1.25)),
    if (!circle) ggplot2::scale_x_continuous(limits = c(-.35, 1.35)),
    if (!circle) ggplot2::scale_y_continuous(expand = ggplot2::expansion(mult = .055, add = .15))
  )
  if (!interactive) return(p)
  if (!requireNamespace("plotly", quietly = TRUE))
    stop("Install the optional 'plotly' package for interactive plots.", call. = FALSE)
  # Add hover labels only to the widget. Keep the static plot editable.
  for (i in seq_along(p$layers)) {
    layer <- p$layers[[i]]
    if (inherits(layer$geom, "GeomText")) next
    hover <- if (inherits(layer$geom, "GeomPoint")) {
      paste0(nodes$Kind, ": ", nodes$Label, " | Group ", nodes$Component,
             ifelse(nodes$Bridge, " | Bridge", ""))
    } else {
      paste0(links$From, " - ", links$To, if (circle) paste0(" | ", shared, ": ", links$Shared))
    }
    d <- if (inherits(layer$geom, "GeomPoint")) nodes else links
    d$.hover <- .tidymfrm_escape_html(hover)
    layer$data <- d
    layer$mapping$text <- ggplot2::aes(text = .data$.hover)$text
  }
  widget <- .mfrm_widget(p)
  # ggplotly drops the subtitle and horizontal justification of node IDs.
  lines <- .tidymfrm_escape_html(sub)
  if (isFALSE(x$design_rank$full_rank))
    lines[3L] <- paste0("<b>", lines[3L], "</b>")
  widget$x$layout$title$text <- paste0("<b>", title, "</b><br><sup>",
                                        paste(lines, collapse = "<br>"), "</sup>")
  widget$x$layout$margin$t <- max(72 + 20 * (length(sub) - 1L), widget$x$layout$margin$t)
  for (i in seq_along(widget$x$data)) {
    trace <- widget$x$data[[i]]
    # Some ggplotly versions recycle a single fill incorrectly for mixed
    # point shapes. Match by position because IDs can recur on both sides.
    if (identical(trace$mode, "markers") && anyNA(trace$marker$color)) {
      rows <- match(paste(trace$x, trace$y), paste(nodes$X, nodes$Y))
      trace$marker$color <- colours[as.integer(nodes$Group[rows])]
      widget$x$data[[i]] <- trace
    }
    if (identical(trace$mode, "text")) {
      if (!circle)
        trace$textposition <- ifelse(trace$x < .5, "middle left", "middle right")
      trace$hoverinfo <- "skip"
      widget$x$data[[i]] <- trace
    }
  }
  widget
}
