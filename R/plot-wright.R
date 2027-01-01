.mfrm_wright_yardstick <- function(yardstick) {
  if (is.null(yardstick)) return(NULL)
  if (is.numeric(yardstick)) yardstick <- list(lines = yardstick)
  if (!is.list(yardstick) || is.null(names(yardstick)) || anyDuplicated(names(yardstick)) ||
      !all(names(yardstick) %in% c("lines", "range")))
    stop("Use yardstick = lines per logit, or list(lines = ..., range = c(low, high)).", call. = FALSE)
  lines <- yardstick[["lines"]]
  if (!is.numeric(lines) || length(lines) != 1L || !is.finite(lines) || lines <= 0 || !is.finite(1 / lines))
    stop("Yardstick lines must be a finite positive number of rows per logit.", call. = FALSE)
  window <- yardstick[["range"]]
  if (!is.null(window) && (!is.numeric(window) || length(window) != 2L ||
      any(!is.finite(window)) || window[1] >= window[2]))
    stop("Supply an increasing finite pair for the yardstick range.", call. = FALSE)
  list(lines = lines, range = window)
}

.mfrm_wright_bins <- function(pt, binwidth, lines) {
  if (!is.null(lines)) {
    # Assign half-row ties to the higher ruler mark, including negative measures.
    row <- floor(pt * lines + 0.5)
    limits <- range(row)
    if (!is.finite(diff(limits)) || diff(limits) > 10000 || any(abs(limits) >= 2^52))
      stop("Choose fewer yardstick lines per logit for this range.", call. = FALSE)
    centers <- seq(limits[1], limits[2])
    return(data.frame(Lower = (centers - 0.5) / lines, Upper = (centers + 0.5) / lines,
      Count = tabulate(as.integer(row - limits[1] + 1), length(centers)), Center = centers / lines))
  }
  breaks <- "Sturges"
  if (!is.null(binwidth)) {
    first <- floor(min(pt) / binwidth)
    last <- max(first + 1, ceiling(max(pt) / binwidth))
    if (!is.finite(last - first) || last <= first || last - first > 10000 ||
        any(abs(c(first, last)) >= 2^52))
      stop("Choose a larger binwidth for the observed ability range.", call. = FALSE)
    breaks <- seq(first, last) * binwidth
  }
  h <- graphics::hist(pt, breaks = breaks, plot = FALSE)
  data.frame(Lower = head(h$breaks, -1L), Upper = tail(h$breaks, -1L), Count = h$counts, Center = h$mids)
}

.mfrm_wright_fair_ticks <- function(fit, y, reference_plan, ready, bands = FALSE, ruler = TRUE) {
  if (!ready$ready)
    return(list(note = paste("Fair average withheld:", paste(ready$reason_codes, collapse = ", "))))
  enc <- fit$encoding
  if (is.null(reference_plan)) {
    # Stored person Fair(M) uses the original calibration even if facet estimates were shrunk later.
    curve <- .mfrm_person_fair_curve(fit, fit$facets$MLEEstimate %||% fit$facets$Estimate)
    mix <- .mfrm_fair_mix(enc)
    names(mix) <- enc$step_owners
    score <- function(th) curve(th, mix)
    pooled <- length(mix) > 1L
    label <- if (pooled) "Fair average\n(pooled mix)" else "Fair average"
    reference <- if (pooled) "Rating-weighted step-group mix" else "Person Fair(M)"
    note <- "Fair average is the expected rating at this person ability with facets at their calibration means."
    if (pooled) note <- paste(note, "Step-group weights are pooled across ratings. Individual Fair(M) can differ when assignments differ.")
    if (length(enc$slope_facets)) note <- paste(note, "Discrimination is set to its observation-weighted geometric mean.")
  } else {
    score <- function(th) .mfrm_reference_expected(fit, reference_plan, th)
    label <- "Fair average\n(reference plan)"
    reference <- "Specified reference plan"
    note <- "Fair average is the weighted expected rating under the same specified reference plan at every person ability."
  }
  limits <- vapply(y, score, numeric(1))
  if (any(!is.finite(limits)) || limits[1] >= limits[2])
    return(list(note = "Fair average unavailable: no resolvable score variation in the displayed logit range."))
  inverse <- function(v) stats::uniroot(function(th) score(th) - v, y,
    f.lower = limits[1] - v, f.upper = limits[2] - v, tol = 1e-9)$root
  out <- list(note = note)
  if (bands) {
    grades <- .mfrm_rating_values(fit)
    midpoints <- head(grades, -1L) / 2 + tail(grades, -1L) / 2
    cuts <- midpoints
    cuts <- cuts[cuts > limits[1] & cuts < limits[2]]
    edges <- c(y[1], vapply(cuts, inverse, numeric(1)), y[2])
    out$bands <- data.frame(Bottom = head(edges, -1L), Top = tail(edges, -1L),
                            Score = grades[findInterval(limits[1], midpoints) + seq_len(length(edges) - 1L)])
    out$expected <- if (is.null(reference_plan)) function(z) vapply(z, score, numeric(1)) else score
  }
  if (!ruler) return(out)
  scores <- unique(round(pretty(limits, n = 5), 2))
  scores <- scores[scores > limits[1] & scores < limits[2]]
  if (!length(scores)) {
    out$note <- paste(note, "No interior fair-average tick at hundredth-of-a-point resolution in the displayed range.")
    return(out)
  }
  theta <- vapply(scores, inverse, numeric(1))
  # A very wide window can compress several score labels into a single printed line.
  keep <- 1L
  for (i in seq_along(theta)[-1L])
    if (theta[i] - theta[tail(keep, 1L)] >= .06 * diff(y)) keep <- c(keep, i)
  ticks <- data.frame(FairAverage = scores[keep], Logit = theta[keep], Reference = reference)
  if (is.null(reference_plan)) attr(ticks, "step_weights") <- mix else attr(ticks, "reference_plan") <- reference_plan
  out$ticks <- ticks
  out$label <- label
  out
}

.mfrm_wright_tiles <- function(bins, ability, score, right, scale) {
  # Sorted observations reproduce hist()'s boundary tolerance and the
  # yardstick's half-row rule without making a second bin assignment.
  bin <- rep(seq_len(nrow(bins)), bins$Count)
  i <- order(ability)
  i <- i[order(bin, score[i], na.last = TRUE)]
  position <- sequence(bins$Count)
  data.frame(Lower = bins$Lower[bin], Upper = bins$Upper[bin],
             BinCount = bins$Count[bin], FairAverage = score[i],
             Left = right - scale * position, Right = right - scale * (position - 1L))
}

.mfrm_wright_fill <- function(fit, plan, palette) {
  title <- if (is.null(plan)) "Person Fair average" else "Fair average (reference plan)"
  limits <- range(.mfrm_rating_values(fit))
  if (palette == "monochrome")
    ggplot2::scale_fill_gradient(name = title, limits = limits, low = "grey85", high = "grey15",
                                na.value = "black")
  else ggplot2::scale_fill_viridis_c(name = title, limits = limits, begin = .06, end = .94,
                                    na.value = "grey80")
}

.mfrm_wright_elements <- function(fit, newdata, readiness, fc) {
  fc <- fc[is.finite(fc$Estimate), , drop = FALSE]
  st <- fit$steps[fit$steps$Supported & fit$steps$Identified & is.finite(fit$steps$Estimate), , drop = FALSE]
  enc <- fit$encoding
  step_title <- "Step offsets"
  notes <- "Step offsets are adjacent-category parameters relative to the element location."
  if (!is.null(newdata)) {
    if (!is.data.frame(newdata) || nrow(newdata) != 1L || !all(enc$base_facets %in% names(newdata)))
      stop("Supply one row with all fitted facets for Wright map crossings.", call. = FALSE)
    context <- newdata[enc$base_facets]
    offset <- stats::predict(fit, newdata = context, type = "link", theta = 0)
    if (!is.null(enc$step_design)) {
      cross <- mfrm_step_thresholds(fit, context)$table
      st <- st[seq_len(nrow(cross)), , drop = FALSE]
      st$ScaleLevel <- if (is.na(cross$Group[1L])) "Projected" else enc$step_owners[cross$Group[1L]]
      st$Estimate <- cross$Step
    } else if (enc$model_code == 1L)
      st <- st[st$ScaleLevel == as.character(context[[enc$step_facet]]), , drop = FALSE]
    divisor <- 1
    if (isTRUE(enc$slope_formula == 1L)) {
      for (facet in enc$slope_facets) {
        sl <- fit$slopes[fit$slopes$Facet == facet, ]
        divisor <- divisor * sl$Estimate[match(as.character(context[[facet]]), sl$Level)]
      }
    }
    st$Estimate <- (st$Estimate - offset) / divisor
    step_title <- "Ability crossings"
    notes <- paste("Adjacent categories have equal probability at the displayed ability for",
                   paste(names(context), vapply(context, as.character, character(1)), sep = " = ", collapse = ", "))
    if (!readiness$ready) {
      st <- st[FALSE, ]
      notes <- c(notes, paste("Crossings withheld:", paste(readiness$reason_codes, collapse = ", ")))
    }
  }
  facets <- levels <- unique(as.character(fc$Facet))
  points <- data.frame(Panel = fc$Facet, Element = fc$Level, Label = as.character(fc$Level), Logit = fc$Estimate,
                       XPos = match(fc$Facet, levels) + 1L)
  if (nrow(st)) {
    label <- if (enc$model_code == 1L) paste(st$ScaleLevel, st$Step, sep = ":") else st$Step
    transition <- paste(st$FromCategory, "to", st$ToCategory)
    if (enc$model_code == 1L && is.null(newdata)) transition <- paste(st$ScaleLevel, transition)
    points <- rbind(points, data.frame(Panel = step_title, Element = label, Label = transition, Logit = st$Estimate,
                                       XPos = length(levels) + 2L))
    levels <- c(levels, step_title)
  }
  list(points = points, levels = levels, facets = facets, notes = notes)
}

# Use the same spacing rule for persons and for crowded facet columns.
# Input is sorted. Keep all vertical positions, including ties.
.mfrm_wright_stack <- function(z, span, compact) {
  gap <- .03 * min(1, sqrt(90 / length(z)))
  lane <- seq_along(z)
  if (span > 0 && diff(range(z)) >= gap * span) {
    last <- numeric()
    for (i in seq_along(z)) {
      j <- match(TRUE, z[i] - last >= gap * span, nomatch = length(last) + 1L)
      last[j] <- z[i]
      lane[i] <- j
    }
  }
  width <- max(lane)
  step <- min(.094, .76 / max(1L, width - 1L))
  list(lane = lane, step = step, width = width,
       size = min((if (compact) 14 else 30) / max(width, 9), 85 * gap))
}

.mfrm_wright_labels <- function(points, y, stack, compact) {
  if (!nrow(points)) return(list())
  visible <- points$Logit >= y[1] & points$Logit <= y[2]
  spread <- points$Panel %in% stack
  if (length(stack)) points$Size <- 2.7
  for (panel in stack) {
    rows <- which(visible & points$Panel == panel)
    if (!length(rows)) next
    i <- rows[order(points$Logit[rows], points$Element[rows])]
    s <- .mfrm_wright_stack(points$Logit[i], diff(y), compact)
    # Fill lanes alternately to the right and left of the column centre.
    points$XPos[i] <- points$XPos[i] + (-1)^s$lane * (s$lane %/% 2L) * s$step
    points$Size[i] <- s$size
  }
  labels <- points[visible & !spread, , drop = FALSE]
  labels$LabelY <- labels$Logit
  gap <- .055 * diff(y)
  for (rows in split(seq_len(nrow(labels)), labels$Panel)) {
    if (length(rows) < 2L || gap == 0 || (length(rows) - 1L) * gap > diff(y)) next
    i <- rows[order(labels$Logit[rows])]
    spacing <- (seq_along(i) - 1L) * gap
    # Fit ordered label positions with minimum spacing; dots stay at their measured logits.
    packed <- stats::isoreg(labels$Logit[i] - spacing)$yf
    labels$LabelY[i] <- pmax(y[1], pmin(y[2] - max(spacing), packed)) + spacing
  }
  shifted <- labels[abs(labels$LabelY - labels$Logit) > gap / 10, , drop = FALSE]
  mapping <- ggplot2::aes(x = .data$XPos, y = .data$Logit, colour = .data$Panel, shape = .data$Panel)
  if (length(stack)) mapping$size <- ggplot2::aes(size = .data$Size)$size
  list(
    if (nrow(shifted)) ggplot2::geom_segment(data = shifted, ggplot2::aes(
      x = .data$XPos, xend = .data$XPos + .085, y = .data$Logit, yend = .data$LabelY),
      colour = "grey65", linewidth = .3),
    if (length(stack)) ggplot2::geom_point(mapping, data = points, stroke = 0)
    else ggplot2::geom_point(mapping, data = points, size = 2.7),
    if (length(stack)) ggplot2::scale_size_identity(),
    if (nrow(labels)) ggplot2::geom_text(data = labels, ggplot2::aes(x = .data$XPos + .095, y = .data$LabelY,
      label = .data$Label), hjust = 0, size = 3, check_overlap = TRUE)
  )
}

.mfrm_wright_dots <- function(persons, y, fair, fit, palette, right, plan, compact, ready) {
  layers <- list()
  notes <- "One dot per finite ability. Horizontal position separates nearby estimates."
  caption <- NULL
  bands <- fair$bands
  if (!is.null(bands)) {
    n <- fit$rating_max - fit$rating_min + 1L
    colours <- if (palette == "monochrome") grDevices::gray(seq(.96, .74, length.out = n)) else
      grDevices::adjustcolor(grDevices::hcl.colors(n, "viridis"), alpha.f = .17)
    layers$bands <- ggplot2::geom_rect(data = bands, ggplot2::aes(ymin = .data$Bottom, ymax = .data$Top),
      xmin = .47, xmax = right + .055, fill = colours[match(bands$Score, .mfrm_rating_values(fit))],
      colour = NA, inherit.aes = FALSE)
    if (nrow(bands) > 1L) layers$edges <- ggplot2::annotate("segment", x = .47, xend = right + .055,
      y = bands$Bottom[-1L], yend = bands$Bottom[-1L], colour = "grey60", linewidth = .3)
    labels <- bands[bands$Top - bands$Bottom >= .04 * diff(y), , drop = FALSE]
    layers$scores <- ggplot2::geom_text(data = labels,
      ggplot2::aes(y = (.data$Bottom + .data$Top) / 2, label = .data$Score),
      x = .55, size = 3, colour = "grey20", fontface = "bold")
    ref <- if (!is.null(plan)) "reference plan" else if (fit$encoding$n_step_groups > 1L) "pooled mix" else "common scale"
    caption <- if (ref == "pooled mix")
      "Bands show rounded pooled expectations. Individual Fair averages can differ." else
      paste0("Bands show Fair averages rounded to the nearest score (", ref, ").")
    if (compact) caption <- paste(strwrap(caption, width = 40L), collapse = "\n")
    notes <- c(notes, caption, "Edges are half-point crossings of the expected rating, not category thresholds or pass marks.")
  }
  # Pack from the right, moving dots only horizontally. Exact ties stay at their fitted logit.
  rows <- which(is.finite(persons$Estimate) & persons$Estimate >= y[1] & persons$Estimate <= y[2])
  rows <- rows[order(persons$Estimate[rows])]
  z <- persons$Estimate[rows]
  if (length(z)) {
    s <- .mfrm_wright_stack(z, diff(y), compact)
    dots <- data.frame(Logit = z, XPos = right - (s$lane - 1L) * s$step)
    if (ready) {
      eap <- identical(fit$score_method, "EAP")
      precision <- if (eap) persons$PosteriorSD else persons$ModelSE
      if (length(precision) == nrow(persons)) {
        precision[!is.finite(precision) | precision <= 0] <- NA_real_
        precision[persons$ScoreMethod %in% "fixed_anchor"] <- NA_real_
        dots[[if (eap) "PosteriorSD" else "ModelSE"]] <- precision[rows]
      }
    }
    if (!is.null(bands)) {
      u <- unique(z)
      dots$ScaleAverage <- fair$expected(u)[match(z, u)]
      dots$Reference <- ref
    }
    ink <- if (palette == "monochrome") "grey15" else "#126660"
    layers$dots <- ggplot2::geom_point(data = dots, ggplot2::aes(x = .data$XPos, y = .data$Logit),
      colour = ink, size = s$size, stroke = 0)
    if (s$width > 24L) notes <- c(notes, "Dense dot rows can overlap. Use a histogram to read counts.")
  }
  total <- nrow(fit$person)
  count <- if (length(z) == total) sprintf("Person (n = %d)", total) else
    sprintf("Person (%d of %d shown)", length(z), total)
  if (compact) count <- if (length(z) == total) sprintf("Person\n(n = %d)", total) else
    sprintf("Person\n(%d of %d)", length(z), total)
  list(layers = layers, notes = notes, axis_x = 1, axis_labels = count,
       label = caption)
}

.mfrm_wright_distribution <- function(pt, person_display, binwidth, ruler, persons_per_star,
                                      score, fill_scale, ink, right) {
  layers <- list()
  stars <- person_display == "stars"
  notes <- character()
  limits <- pt
  span <- 0.94
  axis_x <- 1
  axis_labels <- if (stars) "+Person" else "Person"
  person_label <- sprintf("Person measure (N = %d)", length(pt))
  if (length(pt) && person_display != "density") {
    bins <- .mfrm_wright_bins(pt, binwidth, ruler$lines)
    limits <- range(bins$Lower, bins$Upper)
    width <- format(signif(bins$Upper[1] - bins$Lower[1], 4))
    peak <- max(bins$Count)
    bins$Left <- right - span * bins$Count / peak
    if (!stars) {
      if (!is.null(score)) {
        tiles <- .mfrm_wright_tiles(bins, pt, score, right, span / peak)
        layers$tiles <- ggplot2::geom_rect(data = tiles, ggplot2::aes(ymin = .data$Lower, ymax = .data$Upper,
          xmin = .data$Left, xmax = .data$Right, fill = .data$FairAverage),
          colour = if (peak > 40) NA else "white", linewidth = .22)
        layers$fill <- fill_scale
      } else {
        layers$bars <- ggplot2::geom_rect(data = bins, ggplot2::aes(ymin = .data$Lower, ymax = .data$Upper,
          xmin = .data$Left), xmax = right, fill = ink,
          colour = "white", linewidth = 0.3)
      }
      ticks <- unique(c(0, if (peak >= 4) floor(peak / 2), peak))
      axis_x <- right - span * ticks / peak
      axis_labels <- as.character(ticks)
      person_label <- sprintf("Person count (N = %d; bin width %s logits)", length(pt), width)
    } else {
      marks <- bins[bins$Count > 0, ]
      whole <- marks$Count %/% persons_per_star
      remainder <- marks$Count %% persons_per_star
      # Reserve the same remainder column on every row so the star tallies align on the right.
      rest <- ifelse(remainder > 0, paste0("+", remainder), "")
      tally <- if (max(whole) > 12L) {
        notes <- c(notes, "Large tallies use a multiplier (e.g., 20 x *).")
        ifelse(whole > 0, paste(whole, "x *"), "")
      } else {
        strrep("*", as.integer(whole))
      }
      marks$Mark <- paste0(tally, " ", rest, strrep("\u00a0", max(nchar(rest)) - nchar(rest)))
      layers$marks <- ggplot2::geom_text(data = marks, ggplot2::aes(y = .data$Center, label = .data$Mark),
        x = right - .035, colour = ink, family = "mono", fontface = "bold", size = 3.6, hjust = 1)
      axis_x <- right - .2
      person_label <- sprintf("N = %d; * = %s %s; +n = remainder; bin width %s logits",
        length(pt), format(persons_per_star), if (persons_per_star == 1) "person" else "persons", width)
    }
  } else if (length(unique(pt)) >= 2L) {
    den <- stats::density(pt)
    limits <- range(den$x)
    area <- data.frame(Logit = c(den$x[1], den$x, tail(den$x, 1)), Density = c(0, den$y, 0))
    area$XPos <- right - span * area$Density / max(den$y)
    layers$area <- ggplot2::geom_polygon(data = area, ggplot2::aes(x = .data$XPos, y = .data$Logit),
                                   fill = ink, alpha = .45)
    axis_x <- c(right, right - span)
    axis_labels <- format(signif(c(0, max(den$y)), 3))
    person_label <- sprintf("Person density (N = %d; bandwidth %s logits)", length(pt), format(signif(den$bw, 3)))
  } else if (length(pt)) {
    layers$point <- ggplot2::annotate("point", x = 1, y = pt[1L], colour = ink)
    notes <- c(notes, "Density requires distinct abilities. A point marks the common estimate.")
  }
  list(layers = layers, notes = notes, limits = limits, axis_x = axis_x, axis_labels = axis_labels, label = person_label)
}

.mfrm_check_plot_dots <- function(dots, allowed, method_label) {
  if (!length(dots)) return(invisible(NULL))
  dn <- names(dots)
  bad <- if (is.null(dn)) {
    rep("", length(dots))
  } else {
    dn[!nzchar(dn) | !dn %in% allowed]
  }
  if (length(bad)) {
    hint <- if (length(allowed)) {
      paste0("Valid options: ", paste(allowed, collapse = ", "), ".")
    } else {
      "This plot type does not accept additional options via `...`."
    }
    .mfrm_unused_arguments(method_label, bad, hint)
  }
  invisible(NULL)
}

.mfrm_wright_allowed_args <- c(
  "person_display", "binwidth", "newdata", "persons_per_star", "yardstick",
  "fair_average", "reference_plan", "person_fill", "compact",
  "density_overlay", "person_group", "group_layout",
  "highlight_raters", "rater_display",
  "facet", "fit_method", "mnsq_range", "level", "se_type"
)

.mfrm_wright_view <- function(fit, palette, base_size, facet, dots, diagnostics = NULL) {
  .mfrm_check_plot_dots(dots, .mfrm_wright_allowed_args, "plot(..., type = 'wright')")
  fit <- .mfrm_refresh_steps(fit)
  # Apply the same absolute-location mask to the panel, highlighted
  # markers and hover data. A finite relative contrast need not have an origin.
  readiness <- .mfrm_readiness(fit)
  failed <- .mfrm_failed_calibration(fit, readiness)
  fc <- .mfrm_report_facet_locations(fit)
  raters <- .mfrm_wright_raters(fit, facet, dots, diagnostics, palette, fc, failed)
  p <- .mfrm_gg_wright(
    fit, palette, base_size, readiness, fc,
    person_display = dots$person_display %||% "histogram",
    binwidth = dots$binwidth,
    newdata = dots$newdata,
    persons_per_star = dots$persons_per_star,
    yardstick = dots$yardstick,
    fair_average = dots$fair_average,
    reference_plan = dots$reference_plan,
    person_fill = dots$person_fill,
    compact = dots$compact %||% FALSE,
    density_overlay = dots$density_overlay %||% FALSE,
    person_group = dots$person_group,
    group_layout = dots$group_layout %||% "overlay",
    raters = raters
  )
  notice <- character()
  if (failed) {
    notice <- "Calibration failed. Locations are provisional. Rater screening withheld."
    if (!any(startsWith(attr(p, "mfrm_notes", exact = TRUE), "Fair average colours withheld:")))
      warning(notice, " Review the calibration.", call. = FALSE)
  }
  if (any(!is.finite(fc$Estimate)))
    notice <- c(notice, sprintf("%d facet locations withheld: unavailable estimates or shifted origin.",
                                sum(!is.finite(fc$Estimate))))
  if (length(notice)) {
    if (isTRUE(dots$compact)) notice <- strwrap(notice, width = 40L)
    p <- p + ggplot2::labs(caption = paste(c(p$labels$caption, notice), collapse = "\n"))
    if (failed) attr(p, "mfrm_notes") <- c(attr(p, "mfrm_notes", exact = TRUE),
      paste("Calibration status:", paste(readiness$reason_codes, collapse = ", ")))
  }
  held <- fit$steps$Supported & !fit$steps$Identified
  withheld_groups <- unique(fit$steps$ScaleLevel[held])
  if (length(withheld_groups)) {
    attr(p, "mfrm_notes") <- c(attr(p, "mfrm_notes", exact = TRUE),
      paste("Unidentified step thresholds withheld for", paste(withheld_groups, collapse = ", ")))
  }
  p
}

.mfrm_gg_wright <- function(fit, palette, base_size, readiness, fc, person_display = "histogram",
                            binwidth = NULL, newdata = NULL, persons_per_star = NULL, yardstick = NULL,
                            fair_average = NULL, reference_plan = NULL, person_fill = NULL, compact = FALSE,
                            density_overlay = FALSE, person_group = NULL, group_layout = "overlay",
                            raters = NULL) {
  if (!is.logical(compact) || length(compact) != 1L || is.na(compact))
    stop("Use compact = TRUE for a narrow Wright map or FALSE for regular labels.", call. = FALSE)
  # Keep "d" as the existing abbreviation for density.
  if (identical(person_display, "d")) person_display <- "density"
  person_display <- match.arg(person_display, c("histogram", "density", "stars", "dots"))
  group_layout <- match.arg(group_layout, c("overlay", "columns"))
  if ((!isTRUE(density_overlay) && !isFALSE(density_overlay)) ||
      (density_overlay && person_display != "histogram"))
    stop("Use density_overlay = TRUE or FALSE with the histogram.", call. = FALSE)
  if (person_display %in% c("stars", "dots") && !is.null(person_group))
    stop("Use person_group with a histogram or density display.", call. = FALSE)
  use_dist_module <- isTRUE(density_overlay) || !is.null(person_group)
  dots <- person_display == "dots"
  if (is.null(person_fill)) {
    person_fill <- if (!use_dist_module && is.null(raters) && person_display %in% c("histogram", "dots")) "fair_average" else "constant"
  }
  person_fill <- match.arg(person_fill, c("constant", "fair_average"))
  shade <- person_fill == "fair_average"
  if (shade && (use_dist_module || (!dots && !is.null(raters))))
    stop("Individual Fair average tiles cannot share the fill scale with grouped distributions, density overlays or rater markers. Use person_fill = 'constant' and fair_average = TRUE for a common ruler.", call. = FALSE)
  if (is.null(fair_average)) fair_average <- !shade
  if (shade && !dots && person_display != "histogram")
    stop("Use person_display = 'histogram' for individual colours or 'dots' for Fair average bands.", call. = FALSE)
  if (dots && !is.null(binwidth))
    stop("Dots show exact abilities. Omit binwidth or use person_display = 'histogram'.", call. = FALSE)
  ruler <- .mfrm_wright_yardstick(yardstick)
  if (!is.logical(fair_average) || length(fair_average) != 1L || is.na(fair_average))
    stop("fair_average must be TRUE or FALSE.", call. = FALSE)
  if (!fair_average && !shade && !is.null(reference_plan))
    stop("Use fair_average = TRUE to display a reference_plan.", call. = FALSE)
  if (!is.null(reference_plan)) reference_plan <- mfrm_fair_reference_plan(fit, reference_plan)
  stars <- person_display == "stars"
  if (!is.null(persons_per_star) && (!stars || !is.numeric(persons_per_star) ||
      length(persons_per_star) != 1L || !is.finite(persons_per_star) || persons_per_star < 1 ||
      persons_per_star != floor(persons_per_star)))
    stop("Use a positive whole persons_per_star with person_display = 'stars'.", call. = FALSE)
  persons_per_star <- persons_per_star %||% 3L
  if (!is.null(binwidth) && (!is.numeric(binwidth) || length(binwidth) != 1L ||
      !is.finite(binwidth) || binwidth <= 0 || person_display == "density" || !is.null(ruler)))
    stop("Use a finite positive binwidth for counts, or choose yardstick lines per logit.", call. = FALSE)
  persons <- .mfrm_checked_persons(fit)
  finite <- is.finite(persons$Estimate)
  pt <- persons$Estimate[finite]
  group <- if (!is.null(person_group)) .mfrm_wright_groups(fit, person_group)[finite]
  elements <- .mfrm_wright_elements(fit, newdata, readiness, fc)
  points <- elements$points
  levels <- elements$levels
  notes <- c(elements$notes, .mfrm_person_hold_note(fit))
  # Reserve colour for person Fair average; facet and step columns use shape and position only.
  colours <- c(
    if (shade) "grey75" else .mfrm_cvd_palette(1L, palette),
    rep("#303030", length(levels))
  )
  right <- 1.42
  score <- fill_scale <- NULL
  if (shade && (!readiness$ready || !length(pt))) {
    why <- if (!length(pt)) "no finite person measures" else paste(readiness$reason_codes, collapse = ", ")
    msg <- paste("Fair average colours withheld:", why)
    warning(msg, ". See ?mfrmr_messages.", call. = FALSE)
    notes <- c(notes, msg)
  } else if (shade && !dots) {
    score <- if (is.null(reference_plan)) persons$FairM[finite] else
      .mfrm_reference_expected(fit, reference_plan, pt)
    score[!is.finite(score)] <- NA_real_
    fill_scale <- .mfrm_wright_fill(fit, reference_plan, palette)
    notes <- c(notes, if (is.null(reference_plan))
      "Each tile represents one person. Fill uses that person's Fair average and individual rating mix."
      else "Each tile represents one person. Fill uses the expected rating under the specified reference plan.")
    if (anyNA(score)) notes <- c(notes, sprintf("Tiles with unavailable Fair averages (%d) appear in %s.",
      sum(is.na(score)), if (palette == "monochrome") "black" else "grey"))
  }
  distribution <- NULL
  if (!dots && use_dist_module && length(pt)) {
    bins <- if (person_display != "density") .mfrm_wright_bins(pt, binwidth, ruler$lines) else NULL
    span <- .92
    distribution <- .mfrm_wright_grouped_distribution(pt, group, bins, ruler$lines,
      isTRUE(density_overlay) || person_display == "density", palette, right, span, group_layout)
    notes <- c(notes, distribution$notes)
    panel <- list(
      layers = distribution$layers,
      notes = character(),
      limits = c(if (!is.null(bins)) c(bins$Lower, bins$Upper), distribution$range),
      axis_x = distribution$positions,
      axis_labels = distribution$labels,
      label = if (!is.null(group) && is.null(names(person_group)))
        paste(person_group, distribution$label, sep = "  |  ") else distribution$label
    )
  } else if (!dots) {
    panel <- .mfrm_wright_distribution(pt, person_display, binwidth, ruler, persons_per_star,
      score, fill_scale, if (shade) "grey75" else colours[1L], right)
  }
  marked <- NULL
  if (!is.null(raters)) {
    marked <- .mfrm_wright_markers(points, raters)
    notes <- c(notes, raters$notes)
    panel_x_extra <- raters$label
  } else {
    panel_x_extra <- NULL
  }
  y <- ruler$range %||% range(c(0, points$Logit, if (dots) pt else panel$limits,
                                if (!is.null(marked)) marked$limits), finite = TRUE)
  if (dots && is.null(ruler$range)) y <- y + c(-1, 1) * max(.06 * diff(y), .05)
  bands <- dots && shade && length(pt) > 0L
  fair <- if (fair_average || bands) .mfrm_wright_fair_ticks(fit, y, reference_plan, readiness, bands, fair_average)
  if (dots) panel <- .mfrm_wright_dots(persons, y, fair, fit, palette, right, reference_plan, compact, readiness$ready)
  # Collect layers in drawing order. A single addition avoids cloning the
  # growing ggplot (and its scales) for every conditional layer.
  layers <- list(ggplot2::geom_hline(yintercept = 0, linetype = "dashed", colour = "grey65", linewidth = .35),
                 panel$layers)
  if (!is.null(panel_x_extra)) panel$label <- paste(panel$label, panel_x_extra, sep = "\n")
  notes <- c(notes, panel$notes)
  if (!is.null(ruler)) {
    bounds <- c(ceiling(y[1] * ruler$lines), floor(y[2] * ruler$lines))
    if (!is.finite(diff(bounds)) || diff(bounds) > 10000 || any(abs(bounds) >= 2^52))
      stop("Choose fewer yardstick lines per logit or a narrower range.", call. = FALSE)
    ticks <- if (bounds[1] <= bounds[2]) seq(bounds[1], bounds[2]) / ruler$lines else numeric()
    edge <- if (dots) right + .055 else right
    layers$edge <- ggplot2::annotate("segment", x = edge, xend = edge, y = y[1], yend = y[2],
      colour = "grey45", linewidth = .35)
    if (length(ticks)) layers$ticks <- ggplot2::annotate("segment", x = edge, xend = edge + .055,
      y = ticks, yend = ticks, colour = "grey45", linewidth = .35)
    notes <- c(notes, sprintf("Yardstick: %s rows per logit. Facet and step points retain their fitted positions.",
                              format(ruler$lines)))
    if (!is.null(ruler$range)) {
      layers$limits <- ggplot2::coord_cartesian(ylim = y, expand = FALSE)
      window_note <- sprintf("Display window [%s, %s] logits; %d finite person estimates outside.",
        format(y[1]), format(y[2]), sum(pt < y[1] | pt > y[2]))
      notes <- c(notes, if (dots) window_note else paste(window_note, "N includes all bins."))
    }
  }
  visible <- points$Logit >= y[1] & points$Logit <= y[2]
  counts <- tabulate(match(points$Panel[visible], levels), nbins = length(levels))
  # At 5.5% spacing at most 19 labels fit. Avoid printing an arbitrary subset.
  stack <- compact | counts > 19L
  if (!is.null(raters)) {
    other_pts <- points[points$Panel != raters$facet, , drop = FALSE]
    layers$labels <- .mfrm_wright_labels(other_pts, y, intersect(levels[stack], unique(other_pts$Panel)), compact)
    layers$markers <- marked$layers
    r_lab <- marked$labels[marked$labels$Logit >= y[1] & marked$labels$Logit <= y[2], , drop = FALSE]
    if (nrow(r_lab)) {
      r_lab$LabelY <- r_lab$Logit
      if (nrow(r_lab) > 1L) {
        gap <- .055 * diff(y)
        i_r <- order(r_lab$Logit)
        spacing <- seq_along(i_r) * gap
        packed <- stats::isoreg(r_lab$Logit[i_r] - spacing)$yf
        r_lab$LabelY[i_r] <- pmax(y[1], pmin(y[2] - max(spacing), packed)) + spacing
      }
      r_lab$Anchor <- marked$x[match(r_lab$Element, marked$labels$Element)]
      shifted <- r_lab[abs(r_lab$LabelY - r_lab$Logit) > .0055 * diff(y) | r_lab$Anchor != r_lab$XPos, , drop = FALSE]
      if (nrow(shifted))
        layers$guides <- ggplot2::geom_segment(data = shifted, ggplot2::aes(
          x = .data$Anchor, xend = .data$XPos + .085, y = .data$Logit, yend = .data$LabelY),
          colour = "grey65", linewidth = .3)
      layers$raters <- ggplot2::geom_text(data = r_lab, ggplot2::aes(x = .data$XPos + .095, y = .data$LabelY,
        label = .data$Label), hjust = 0, size = if (is.null(distribution)) 3 else base_size * .24,
        check_overlap = TRUE)
    }
  } else {
    layers$labels <- .mfrm_wright_labels(points, y, levels[stack], compact)
  }
  panel_labels <- levels
  if (stars || !is.null(ruler)) {
    facets <- elements$facets
    enc <- fit$encoding
    panel_labels[seq_along(facets)] <- paste0(ifelse(enc$facet_signs[match(facets, enc$facets)] < 0, "-", "+"), facets)
  }
  if (any(stack)) {
    totals <- tabulate(match(points$Panel, levels), nbins = length(levels))
    tally <- ifelse(counts == totals, paste("n =", counts), paste(counts, "of", totals))
    panel_labels[stack] <- paste0(panel_labels[stack], if (compact) "\n(" else " (", tally[stack], ")")
    notes <- c(notes, paste("Horizontal spacing separates nearby estimates. Read the labels in the interactive map or the coefficient table for",
                            paste(levels[stack], collapse = ", ")))
  }
  columns <- seq_along(levels) + 1L
  if (fair_average && !is.null(fair$ticks)) {
    x <- length(levels) + 2L
    ink <- if (shade || palette == "monochrome") "#373737" else "#285C62"
    layers$fair <- list(
      ggplot2::annotate("segment", x = x, xend = x, y = y[1], yend = y[2],
        colour = "grey78", linewidth = .4),
      ggplot2::geom_segment(data = fair$ticks, ggplot2::aes(y = .data$Logit, yend = .data$Logit),
        x = x - .06, xend = x + .06, colour = ink, linewidth = .6),
      ggplot2::geom_text(data = fair$ticks, ggplot2::aes(y = .data$Logit, label = format(.data$FairAverage, trim = TRUE, nsmall = 1)),
        x = x + .10, hjust = 0, fontface = "bold", colour = ink, size = 3.3)
    )
    columns <- c(columns, x)
    panel_labels <- c(panel_labels, fair$label)
  }
  key <- distribution$legend
  p <- ggplot2::ggplot() + list(
    layers,
    ggplot2::scale_x_continuous(breaks = c(panel$axis_x, columns), position = if (dots) "top" else "bottom",
      labels = c(panel$axis_labels, panel_labels), limits = c(distribution$left %||% .4, max(1.5, columns + .7))),
    ggplot2::scale_colour_manual(values = c(stats::setNames(colours[-1], levels), key),
      breaks = if (is.null(key)) ggplot2::waiver() else names(key), name = NULL,
      guide = if (is.null(key)) "none" else ggplot2::guide_legend(ncol = min(3L, length(key)))),
    ggplot2::scale_shape_manual(values = stats::setNames(.mfrm_cvd_shapes(length(levels)), levels), guide = "none"),
    ggplot2::labs(x = if (!dots) panel$label, y = "Logits"),
    .mfrm_gg_theme(base_size),
    ggplot2::theme(panel.grid.major.x = ggplot2::element_blank()),
    if (!is.null(distribution) || !is.null(raters))
      ggplot2::theme(legend.position = "bottom", legend.key.width = grid::unit(2.5, "lines")),
    if (dots) ggplot2::labs(caption = panel$label),
    if (dots) ggplot2::scale_y_continuous(n.breaks = 9),
    if (dots) ggplot2::theme(axis.text.x = ggplot2::element_text(face = "bold", colour = "#303030"),
      axis.ticks.x = ggplot2::element_blank(), plot.caption = ggplot2::element_text(hjust = 0)),
    if (shade && !dots) ggplot2::theme(legend.justification = "left"),
    if (shade && !readiness$ready) ggplot2::labs(caption =
      if (compact) "Fair average colours withheld.\nReview the calibration." else
        "Fair average colours withheld. Review the calibration.")
  )
  attr(p, "mfrm_wright_legend") <- c(names(key), if (!is.null(raters)) marked$keys)
  if (!is.null(raters)) attr(p, "mfrm_wright_raters") <- raters$data
  if (fair_average) attr(p, "mfrm_fair_average") <- fair$ticks
  if (bands) attr(p, "mfrm_fair_bands") <- fair$bands
  attr(p, "mfrm_notes") <- c(notes, fair$note, sprintf("Distribution of finite %s person estimates (%d of %d).",
      fit$score_method, length(pt), nrow(fit$person)))
  p
}
