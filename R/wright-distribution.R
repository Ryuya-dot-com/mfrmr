# Map retained ratings to people by ID, independently of the order of either table.
.mfrm_wright_groups <- function(fit, person_group) {
  enc <- fit$encoding
  if (is.null(names(person_group))) {
    if (!is.character(person_group) || length(person_group) != 1L || is.na(person_group) ||
        !person_group %in% names(enc$retained_data))
      stop("Use a retained column name or a vector named by person ID for person_group.", call. = FALSE)
    value <- enc$retained_data[[person_group]]
    id <- enc$person_levels[enc$person0 + 1L]
  } else {
    value <- person_group
    id <- trimws(names(value))
    if (anyNA(id) || any(!nzchar(id)) || anyDuplicated(id) || !any(id %in% fit$person$Person))
      stop("Supply unique person IDs matching the fitted people in person_group.", call. = FALSE)
  }
  if (!is.atomic(value) || !is.null(dim(value)))
    stop("person_group must supply a single value per person.", call. = FALSE)
  label <- trimws(as.character(value))
  known <- !is.na(value) & nzchar(label)
  id <- id[known]
  label <- label[known]
  if (any(label != label[match(id, id)]))
    stop("Conflicting person_group values. Each person must belong to only one group.", call. = FALSE)
  group <- label[match(fit$person$Person, id)]
  keys <- sort(unique(group[!is.na(group)]), method = "radix")
  if (anyNA(group)) {
    keys <- make.unique(c(keys, "(Missing)"))
    group[is.na(group)] <- tail(keys, 1L)
  }
  factor(group, levels = keys)
}

# One horizontal scale for every group. The logit grid, bandwidth and histogram
# boundaries are selected from all finite estimates before separating groups.
.mfrm_wright_grouped_distribution <- function(pt, group, bins, lines, smooth, palette, right, span, group_layout) {
  grouped <- !is.null(group)
  samples <- if (grouped) split(pt, group, drop = TRUE) else list(All = pt)
  n <- lengths(samples)
  k <- length(n)
  overlay <- k > 1L && group_layout == "overlay"
  origins <- if (overlay) right else right - 1.34 * (k - seq_len(k))
  # Avoid the pale end of Viridis for narrow lines on white.
  ink <- if (palette == "viridis")
    grDevices::hcl.colors(101, "viridis")[round(seq(15, 62, length.out = k))] else
    .mfrm_cvd_palette(k, palette)
  bars <- curves <- vector("list", k)
  notes <- character()
  peak <- 0
  if (!is.null(bins)) {
    width <- bins$Upper[1L] - bins$Lower[1L]
    breaks <- c(bins$Lower, tail(bins$Upper, 1L))
    if (!is.null(lines)) first <- floor(min(pt) * lines + .5)
  }
  if (smooth && length(unique(pt)) > 1L) {
    bw <- stats::bw.nrd0(pt)
    window <- if (is.null(bins)) range(pt) + c(-3, 3) * bw else range(breaks)
  }
  for (i in seq_len(k)) {
    values <- samples[[i]]
    if (!is.null(bins)) {
      b <- bins
      if (k > 1L) {
        b$Count <- if (is.null(lines)) graphics::hist(values, breaks = breaks, plot = FALSE)$counts else
          tabulate(floor(values * lines + .5) - first + 1L, nrow(b))
      }
      if (grouped) b$Group <- names(n)[i]
      b$Density <- b$Count / (n[i] * width)
      b$Height <- if (grouped) b$Density else b$Count
      peak <- max(peak, b$Height)
      bars[[i]] <- b
    }
    if (!smooth) next
    if (length(unique(values)) < 2L) {
      notes <- c(notes, paste0(if (grouped) paste0(names(n)[i], " - "),
        "Density omitted because fewer than two distinct estimates were available."))
      next
    }
    den <- stats::density(values, bw = bw, from = window[1L], to = window[2L])
    line <- data.frame(Logit = den$x, Density = den$y)
    if (grouped) line$Group <- names(n)[i]
    line$Height <- if (grouped) den$y else den$y * n[i] * width
    curves[[i]] <- line
    peak <- max(peak, line$Height)
  }
  if (!grouped) peak <- ceiling(peak)
  layers <- list(ggplot2::geom_vline(xintercept = origins, colour = "grey72", linewidth = .3))
  # Draw the curves last so that no histogram obscures another group's curve.
  foreground <- list()
  legend <- NULL
  if (overlay) {
    legend <- stats::setNames(ink, sprintf("%s (n = %d)", names(n), n))
    types <- .mfrm_cvd_linetypes(k)
  }
  for (i in seq_len(k)) {
    zero <- if (overlay) right else origins[i]
    b <- bars[[i]]
    line <- curves[[i]]
    if (!is.null(b)) {
      b$Left <- zero - span * b$Height / peak
      mapping <- ggplot2::aes(ymin = .data$Lower, ymax = .data$Upper, xmin = .data$Left)
      if (overlay) {
        b$Key <- names(legend)[i]
        mapping$colour <- ggplot2::aes(colour = .data$Key)$colour
        bar <- ggplot2::geom_rect(mapping, data = b, xmax = zero, linewidth = .32,
          fill = grDevices::adjustcolor(ink[i], alpha.f = if (smooth) .14 else .23))
      } else {
        bar <- ggplot2::geom_rect(mapping, data = b, xmax = zero, colour = "white",
          fill = ink[i], alpha = if (smooth) .34 else .78, linewidth = .3)
      }
      layers <- c(layers, list(bar))
    }
    if (!is.null(line)) {
      line$XPos <- zero - span * line$Height / peak
      if (overlay) {
        line$Key <- names(legend)[i]
        curve <- ggplot2::geom_path(ggplot2::aes(x = .data$XPos, y = .data$Logit,
          colour = .data$Key), data = line, linetype = types[i], linewidth = .95)
      } else {
        curve <- ggplot2::geom_path(ggplot2::aes(x = .data$XPos, y = .data$Logit),
          data = line, colour = ink[i], linewidth = .95)
      }
      foreground <- c(foreground, list(curve))
    } else if (is.null(b)) {
      point <- if (overlay) ggplot2::geom_point(
        ggplot2::aes(y = .data$Logit, colour = .data$Key), x = zero,
        data = data.frame(Logit = samples[[i]][1L], Group = names(n)[i], Key = names(legend)[i])) else
        ggplot2::annotate("point", x = zero, y = samples[[i]][1L], colour = ink[i])
      foreground <- c(foreground, list(point))
    }
  }
  labels <- positions <- NULL
  for (i in seq_along(origins)) {
    zero <- origins[i]
    positions <- c(positions, zero)
    labels <- c(labels, "0")
    if (peak > 0) {
      positions <- c(positions, zero - span)
      labels <- c(labels, format(signif(peak, 3)))
    }
    if (grouped && !overlay) {
      positions <- c(positions, zero - span / 2)
      labels <- c(labels, sprintf("\n%s (n = %d)", names(n)[i], n[i]))
    }
  }
  label <- paste(if (grouped) "Within-group density per logit" else "Person count",
                 sprintf("(N = %d)", length(pt)))
  units <- if (!is.null(bins)) paste("Bin width", format(signif(width, 4)), "logits")
  has_curve <- any(lengths(curves) > 0L)
  if (has_curve) {
    units <- c(units, paste("Bandwidth", format(signif(bw, 3)), "logits"))
    if (!grouped) notes <- c(notes, "The density curve is scaled by N times bin width.")
  }
  if (length(units)) label <- paste(label, paste(units, collapse = "  |  "), sep = "\n")
  if (grouped) notes <- c(notes, "Groups describe person estimates on the fitted scale. No DFF test is performed.")
  list(layers = c(layers, foreground), legend = legend,
       positions = positions, labels = labels, label = label, notes = notes,
       left = origins[1L] - right + .4, range = if (is.null(bins) && has_curve) window)
}
