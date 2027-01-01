# Each displayed row represents one unit, or all units assigned to exactly
# the same set of displayed raters. Keys use integer positions, never IDs.
.mfrm_graph_assignments <- function(edges, raters, collapse) {
  units <- unique(edges$Person)
  i <- match(edges$Person, units)
  j <- match(edges$Rater, raters)
  counts <- rep.int(1L, length(units))
  if (collapse) {
    key <- vapply(split(j, i), function(x) paste(sort.int(x), collapse = ","), "")
    group <- match(key, unique(key))
    counts <- tabulate(group)
    keep <- !duplicated(group)[i]
    i <- group[i[keep]]
    j <- j[keep]
    units <- as.character(seq_along(counts))
  }
  centre <- as.numeric(rowsum(j, i)) / tabulate(i)
  rows <- .mfrm_order_radix(centre, -counts, units)
  data.frame(Row = factor(units[i], levels = rev(units[rows])),
             Rater = factor(raters[j], levels = raters), Count = counts[i])
}

.mfrm_graph_tiles <- function(view, type, shared, collapse, labels, palette,
                              base_size, caption, interactive) {
  raters <- .mfrm_graph_raters(view$edges)$Rater
  overlap <- type == "overlap"
  if (overlap) {
    pairs <- .mfrm_graph_pairs(view$edges)
    cells <- data.frame(
      Row = factor(c(pairs$RaterA, pairs$RaterB, raters), levels = rev(raters)),
      Rater = factor(c(pairs$RaterB, pairs$RaterA, raters), levels = raters),
      Count = c(pairs$Shared, pairs$Shared, rep(NA_integer_, length(raters))))
    y <- view$sides[2L]
    upper <- max(c(1L, pairs$Shared))
    note <- paste0(shared, " per pair. Blank cells indicate zero. Grey cells exclude self-pairs.")
    if (upper == 1L && nrow(pairs)) note <- c("Each coloured pair shares one unit.", note)
  } else {
    cells <- .mfrm_graph_assignments(view$edges, raters, collapse)
    y <- view$sides[1L]
    if (collapse) y <- if (shared == "Shared persons") "Persons per rater set" else "Responses per rater set"
    note <- "Colour marks an observed assignment. Blank cells show no retained rating."
  }
  rows <- levels(cells$Row)
  ticks <- if (collapse) cells$Count[match(rows, cells$Row)] else rows
  show_x <- labels %||% (length(raters) <= 60L)
  show_y <- labels %||% (length(rows) <= if (overlap) 60L else 32L)
  appearance <- list(
    ggplot2::scale_x_discrete(expand = ggplot2::expansion(add = .5),
                              labels = if (show_x) raters else NULL),
    ggplot2::scale_y_discrete(expand = ggplot2::expansion(add = .5),
                              labels = if (show_y) ticks else NULL),
    ggplot2::labs(x = view$sides[2L], y = if (collapse && !show_y) "Rater sets" else y,
                  caption = paste(c(note, caption), collapse = "\n")),
    ggplot2::theme_classic(base_size = base_size),
    ggplot2::theme(panel.background = ggplot2::element_rect(fill = "#F4F6F7", colour = NA),
                   axis.ticks = ggplot2::element_blank(),
                   axis.text.x = ggplot2::element_text(angle = if (length(raters) > 12L) 90 else 0),
                   legend.position = "bottom", plot.caption.position = "plot",
                   plot.caption = ggplot2::element_text(hjust = 0, margin = ggplot2::margin(t = 8)),
                   plot.margin = ggplot2::margin(10, 14, 10, 14))
  )
  text <- NULL
  if (overlap) {
    breaks <- if (upper <= 5L) seq_len(upper) else unique(round(seq(1, upper, length.out = 5L)))
    colours <- switch(palette, viridis = grDevices::hcl.colors(9, "viridis", rev = TRUE)[3:9],
                      monochrome = c("#AAAAAA", "#222222"), okabe_ito = c("#56B4E9", "#004569"))
    scale <- ggplot2::scale_fill_gradientn(name = shared, colours = colours, na.value = "#C4CBD0",
                                           limits = c(0, upper), breaks = breaks,
                                           guide = if (upper == 1L) "none" else "colourbar")
    if (interactive) {
      # ggplotly's continuous heatmap drops the grey diagonal and fills a
      # dense rectangle. Keep explicit tiles and give the counts on hover.
      cells$Fill <- scale$map(cells$Count)
      tiles <- list(ggplot2::geom_tile(ggplot2::aes(fill = .data$Fill), width = .96, height = .96),
                    ggplot2::scale_fill_identity())
    } else {
      tiles <- list(ggplot2::geom_tile(ggplot2::aes(fill = .data$Count), width = .96, height = .96), scale)
    }
    if (nrow(pairs) && (labels %||% (length(raters) <= 12L))) {
      values <- cells[!is.na(cells$Count), ]
      values$Ink <- ifelse(values$Count / upper > .35, "white", "#111111")
      text <- list(ggplot2::geom_text(ggplot2::aes(label = .data$Count, colour = .data$Ink),
                                    data = values, size = base_size * .32),
                   ggplot2::scale_colour_identity())
    }
  } else {
    tiles <- ggplot2::geom_tile(fill = .mfrm_cvd_palette(1, palette), width = .96, height = .96)
  }
  p <- ggplot2::ggplot(cells, ggplot2::aes(x = .data$Rater, y = .data$Row)) +
    list(appearance, tiles, if (overlap) ggplot2::coord_fixed(), text)
  if (!interactive) return(p)
  if (!requireNamespace("plotly", quietly = TRUE))
    stop("Install the optional 'plotly' package for interactive plots.", call. = FALSE)
  hover <- if (overlap) {
    ifelse(is.na(cells$Count), "Self-pair excluded",
           paste0(cells$Row, " - ", cells$Rater, " | ", shared, ": ", cells$Count))
  } else {
    paste0(y, ": ", if (collapse) cells$Count else cells$Row, " | ", view$sides[2L], ": ", cells$Rater)
  }
  p$data$.hover <- .tidymfrm_escape_html(hover)
  p$layers[[1L]]$mapping$text <- ggplot2::aes(text = .data$.hover)$text
  widget <- .mfrm_widget(p)
  for (i in seq_along(widget$x$data))
    if (identical(widget$x$data[[i]]$mode, "text")) widget$x$data[[i]]$hoverinfo <- "skip"
  lines <- .tidymfrm_escape_html(c(note, caption))
  widget$x$layout$annotations <- list(list(text = paste(lines, collapse = "<br>"),
    showarrow = FALSE, xref = "paper", yref = "paper", x = 0, y = 0, yshift = -70,
    xanchor = "left", yanchor = "top", align = "left", font = list(size = base_size)))
  widget$x$layout$margin$b <- max(widget$x$layout$margin$b, 80 + 18 * length(lines))
  widget
}
