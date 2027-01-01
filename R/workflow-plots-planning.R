# All D-study displays compare the same unrounded, available projections.
# An override belongs to the plot, never to the fitted object.
.mfrm_d_plot_data <- function(ds, x, view, target_g, target_phi) {
  if (!is.character(view) || length(view) != 1L || !view %in% c("split", "G", "Phi", "overlay"))
    stop("`view` must be one of 'split', 'G', 'Phi' or 'overlay'.", call. = FALSE)
  if (!NROW(ds)) stop("Supply a D-study grid before plotting projections.", call. = FALSE)
  targets <- .mfrm_gstudy_targets(x, target_g, target_phi)
  ds <- .mfrm_apply_d_targets(ds, targets)
  reference <- .mfrm_reference_only(x) & c(G = is.null(target_g), Phi = is.null(target_phi))
  keys <- if (view %in% c("G", "Phi")) view else c("G", "Phi")
  do.call(rbind, lapply(keys, function(key) {
    met <- ds[[paste0("MeetsTarget", key)]]
    value <- ds[[key]]
    value[is.na(met)] <- NA_real_
    sem <- if (key == "G") ds[["RelSEM"]] %||% ds[["RelativeSEM"]] else
      ds[["AbsSEM"]] %||% ds[["AbsoluteSEM"]]
    out <- data.frame(PlanRow = seq_len(nrow(ds)), Key = key, ReferenceOnly = unname(reference[[key]]),
               Metric = if (key == "G") "G (Relative)" else "Phi (Absolute)",
               Coefficient = value, SEM = sem %||% NA_real_, Target = targets[[key]], Met = met,
               Reason = ds[[paste0(key, "Status")]] %||% ifelse(is.na(met), "Unavailable", "Available"))
    out$FacetSampling <- .mfrm_facet_sampling(x[["gstudy"]] %||% x)
    out$TotalRatingsPerPerson <- ds[["TotalRatingsPerPerson"]]
    if (!is.null(x[["d_interval"]])) {
      out$Lower <- ds[[paste0(key, "Lower")]]
      out$Upper <- ds[[paste0(key, "Upper")]]
      out$Decision <- ds[[paste0(key, "Decision")]]
      out$IntervalStatus <- ds[[paste0(key, "IntervalStatus")]]
    }
    out
  }))
}

# Leave the pale yellow end of viridis out on a white background.
.mfrm_d_colours <- function(n, palette) {
  if (palette != "viridis" || n < 2L) return(.mfrm_cvd_palette(n, palette))
  grDevices::hcl.colors(101L, "viridis")[round(seq(8, 68, length.out = n))]
}

.mfrm_d_target_layers <- function(df, view, base_size) {
  refs <- unique(df[c("Metric", "Key", "Target", "ReferenceOnly")])
  overlay <- view == "overlay"
  if (overlay && (!anyDuplicated(refs$Target) || length(unique(refs$ReferenceOnly)) > 1L)) {
    prefix <- paste(refs$Key, ifelse(refs$ReferenceOnly, "reference", "target"))
  } else {
    if (overlay) refs <- refs[1L, , drop = FALSE]
    prefix <- ifelse(refs$ReferenceOnly, "Reference", "Target")
  }
  refs$Label <- paste(prefix, vapply(refs$Target, format, character(1),
                                     digits = 15, nsmall = 2, trim = TRUE))
  refs$Offset <- ifelse(refs$Target > .9, 1.4, -.4)
  if (overlay && nrow(refs) == 2L) {
    refs$Offset[order(refs$Target)] <- c(1.4, -.4)
    if (min(refs$Target) < .1) refs$Offset[which.min(refs$Target)] <- -.4
    if (max(refs$Target) > .9) refs$Offset[which.max(refs$Target)] <- 1.4
  }
  # Keep the left label area clear of the high end of increasing curves.
  # At either boundary, two close targets have to use the same vertical offset.
  refs$Right <- overlay & refs$Key == "Phi" & anyDuplicated(refs$Offset) > 0L
  list(
    ggplot2::geom_hline(data = refs, ggplot2::aes(yintercept = .data$Target),
                        linetype = "dotted", colour = "#52636B", linewidth = .55),
    ggplot2::geom_text(data = refs, inherit.aes = FALSE,
      ggplot2::aes(x = ifelse(.data$Right, Inf, -Inf), y = .data$Target, label = .data$Label,
                   hjust = ifelse(.data$Right, 1.05, -.05), vjust = .data$Offset),
      colour = "#294453", fontface = "bold", size = base_size * .28),
    ggplot2::scale_y_continuous(limits = c(0, 1), breaks = seq(0, 1, .2),
                                expand = ggplot2::expansion(add = .025)),
    .mfrm_gg_theme(base_size),
    ggplot2::theme(strip.background = ggplot2::element_blank(),
                   strip.text = ggplot2::element_text(face = "bold", hjust = 0),
                   panel.spacing = grid::unit(12, "pt"))
  )
}

.mfrm_d_scope_caption <- function(p, df) {
  label <- paste0(df$FacetSampling[1L], if (!"Decision" %in% names(df)) ". Point projections only.")
  p + ggplot2::labs(caption = paste(c(strwrap(label, width = 70L), p$labels$caption), collapse = "\n"))
}

.mfrm_d_plot_notes <- function(df) {
  refs <- unique(df[c("Key", "Target")])
  c("D-study projections use the observed score scale.",
    if ("G" %in% df$Key) .mfrm_plan_comparison_note,
    if (any(df$ReferenceOnly)) .mfrm_reference_note,
    paste("Dotted reference lines show",
          paste(refs$Key, format(refs$Target, digits = 15, trim = TRUE, nsmall = 2), collapse = ", ")),
    if (anyNA(df$Coefficient)) paste("Unavailable projections:",
      paste(unique(df$Reason[is.na(df$Coefficient)]), collapse = ", ")))
}

.tidymfrm_plot_dstudy <- function(gt, palette, base_size, view = "split",
                                  target_g = NULL, target_phi = NULL) {
  ds <- .mfrm_gstudy_plans(gt)
  facets <- .mfrm_plan_facets(gt)
  fixed <- character()
  for (fc in facets[-c(1L, 2L)]) {
    counts <- sort(unique(ds[[fc]]))
    count <- counts[ceiling(length(counts) / 2)]
    ds <- ds[ds[[fc]] == count, , drop = FALSE]
    fixed <- c(fixed, paste(fc, "=", count))
  }
  df <- .mfrm_d_plot_data(ds, gt, view, target_g, target_phi)
  df$PrimaryN <- ds[[facets[1L]]][df$PlanRow]
  secondary <- if (length(facets) > 1L) facets[2L]
  group <- if (is.null(secondary)) "Single-facet design" else
    paste0(secondary, " = ", ds[[secondary]][df$PlanRow])
  groups <- unique(group)
  df$SecondaryGroup <- factor(group, levels = groups)
  # Keep the original standalone plot data columns available to extensions.
  df$Group <- df$SecondaryGroup
  df$Coef <- df$Coefficient
  cols <- stats::setNames(.mfrm_d_colours(length(groups), palette), groups)
  shapes <- stats::setNames(.mfrm_cvd_shapes(length(groups)), groups)
  line <- if (view == "overlay") ggplot2::aes(linetype = .data$Metric)
  p <- ggplot2::ggplot(df, ggplot2::aes(x = .data$PrimaryN, y = .data$Coefficient,
    colour = .data$SecondaryGroup, shape = .data$SecondaryGroup,
    group = interaction(.data$SecondaryGroup, .data$Metric)))
  layers <- list(
    .mfrm_d_target_layers(df, view, base_size),
    if ("Lower" %in% names(df))
      ggplot2::geom_linerange(ggplot2::aes(ymin = .data$Lower, ymax = .data$Upper),
        linewidth = .65, alpha = .68, na.rm = TRUE, show.legend = FALSE),
    if (anyDuplicated(df[c("SecondaryGroup", "Metric")]))
      ggplot2::geom_line(mapping = line, linewidth = .85, na.rm = TRUE),
    if (view == "overlay")
      ggplot2::scale_linetype_manual(values = c("G (Relative)" = "solid", "Phi (Absolute)" = "dashed"))
    else ggplot2::facet_wrap(~ Metric, nrow = 1)
  )
  unavailable <- setdiff(df$Metric, df$Metric[is.finite(df$Coefficient)])
  if (length(unavailable)) {
    note <- data.frame(Metric = unavailable, PrimaryN = stats::median(df$PrimaryN),
                       Label = if (view == "overlay") paste(unavailable, "unavailable") else
                         "No projections available", Height = c(.45, .35)[seq_along(unavailable)])
    layers$unavailable <- ggplot2::geom_text(data = note, inherit.aes = FALSE, colour = "#52636B",
      ggplot2::aes(x = .data$PrimaryN, y = .data$Height, label = .data$Label), size = base_size * .26)
  }
  counts <- sort(unique(df$PrimaryN))
  if (length(counts) > 8L) counts <- counts[round(seq(1, length(counts), length.out = 6))]
  layers$points <- list(
    ggplot2::geom_point(size = 2.5, na.rm = TRUE),
    ggplot2::scale_x_continuous(breaks = counts, expand = ggplot2::expansion(
      mult = c(if (view == "overlay") .18 else .1, .05), add = .06)),
    ggplot2::labs(colour = secondary, shape = secondary, linetype = NULL,
                  x = paste(facets[1L], "count"), y = "Projected coefficient"),
    .mfrm_dstudy_legend(cols, shapes, secondary)
  )
  if ("Lower" %in% names(df)) {
    label <- if (gt$d_interval == "mls") "individual MLS" else "simultaneous mean-square"
    missing_ci <- sum(!is.finite(df$Lower))
    layers$intervals <- ggplot2::labs(caption = paste0(format(100 * gt$d_level), "% ", label,
      " intervals", if (missing_ci) paste0(" (", missing_ci, " unavailable)")))
  }
  p <- .mfrm_d_scope_caption(p + layers, df)
  attr(p, "mfrm_notes") <- c(.mfrm_d_plot_notes(df),
    if ("Lower" %in% names(df)) "A line crossing the target leaves attainment uncertain. Check the decision column.",
    if (length(fixed)) paste("Displayed slice fixes", paste(fixed, collapse = ", ")),
    if ("Kind" %in% names(ds)) paste("Score displayed", ds$Score[1L]))
  p
}

.tidymfrm_plot_frontier <- function(gt, palette, base_size, view = "split",
                                    target_g = NULL, target_phi = NULL) {
  ds <- .mfrm_gstudy_plans(gt)
  df <- .mfrm_d_plot_data(ds, gt, view, target_g, target_phi)
  df$Metric <- ifelse(df$Key == "G", "G (relative)", "Phi (absolute)")
  df$Ratings <- ds$TotalRatingsPerPerson[df$PlanRow]
  facets <- .mfrm_plan_facets(gt)
  df$Allocation <- vapply(df$PlanRow, function(i) {
    paste(paste(facets, unlist(ds[i, facets], use.names = FALSE)), collapse = " x ")
  }, character(1))
  available <- df[is.finite(df$Coefficient), , drop = FALSE]
  available$Attainment <- ifelse(available$Met, "Point meets target", "Point below target")
  if ("Decision" %in% names(available))
    available$Attainment <- available$Decision
  frontier <- do.call(rbind, lapply(split(available, available$Metric), function(sub) {
    ordered <- sub[order(sub$Ratings, -sub$Coefficient), , drop = FALSE]
    best <- ordered[!duplicated(ordered$Ratings), , drop = FALSE]
    best[c(TRUE, diff(cummax(best$Coefficient)) > 0), , drop = FALSE]
  }))
  first_met <- available[available$Met, , drop = FALSE]
  first_met <- first_met[order(first_met$Ratings, -first_met$Coefficient), , drop = FALSE]
  first_met <- first_met[!duplicated(first_met$Metric), , drop = FALSE]

  overlay <- view == "overlay"
  colours <- stats::setNames(.mfrm_d_colours(length(unique(df$Metric)), palette), unique(df$Metric))
  if (!overlay) colours[] <- .mfrm_cvd_palette(1L, palette)
  p <- ggplot2::ggplot(df, ggplot2::aes(x = .data$Ratings, y = .data$Coefficient, group = .data$Metric))
  layers <- list(
    .mfrm_d_target_layers(df, view, base_size),
    ggplot2::labs(x = "Ratings per person", y = "Projected coefficient"),
    ggplot2::aes(colour = .data$Metric),
    ggplot2::scale_colour_manual(values = colours, name = NULL, guide = if (overlay) "legend" else "none"),
    if (!overlay) ggplot2::facet_wrap(~ Metric, nrow = 1)
  )
  if (nrow(available)) {
    layers$points <- list(
      ggplot2::geom_point(data = available, ggplot2::aes(shape = .data$Attainment), size = 2.2),
      ggplot2::scale_shape_manual(values = c("Point below target" = 1, "Point meets target" = 16,
        Supported = 16, Below = 1, Uncertain = 2, Unavailable = 4)),
      ggplot2::labs(shape = if ("Decision" %in% names(available)) "Interval evidence" else NULL)
    )
  }
  empty_panels <- setdiff(df$Metric, available$Metric)
  if (length(empty_panels) && (!overlay || !nrow(available))) {
    if (overlay) empty_panels <- empty_panels[1L]
    empty <- data.frame(Metric = empty_panels, Ratings = stats::median(df$Ratings), Coefficient = 0.45)
    layers$empty <- ggplot2::geom_text(data = empty, label = "No projections available", colour = "#666666")
  }
  if ("Decision" %in% names(df)) {
    first_met <- first_met[0L, , drop = FALSE]
    layers$caption <- ggplot2::labs(caption = "The frontier follows point projections. Symbols show interval evidence.")
  }
  if (NROW(frontier)) {
    layers$frontier <- ggplot2::geom_step(data = frontier, linewidth = .9, na.rm = TRUE)
    if (!"Decision" %in% names(df))
      layers$best <- ggplot2::geom_point(data = frontier, shape = 18, size = 2.6)
  }
  if (nrow(first_met)) {
    first_met$Offset <- ifelse(first_met$Coefficient > .9, 1.6, -.6)
    if (overlay && nrow(first_met) == 2L) {
      first_met$Offset[order(first_met$Coefficient)] <- c(2.4, -1.4)
      first_met$Offset[first_met$Coefficient > .9] <- 1.6
      first_met$Offset[first_met$Coefficient < .1] <- -.6
      first_met$Allocation <- paste(first_met$Key, first_met$Allocation)
    }
    first_met$Align <- if (diff(range(df$Ratings)) == 0) .5 else
      (first_met$Ratings - min(df$Ratings)) / diff(range(df$Ratings))
    layers$labels <- ggplot2::geom_label(data = first_met, show.legend = FALSE,
      ggplot2::aes(label = .data$Allocation, vjust = .data$Offset, hjust = .data$Align), size = 2.8)
  }
  p <- .mfrm_d_scope_caption(p + layers, df)
  attr(p, "mfrm_notes") <- c(
    .mfrm_d_plot_notes(df),
    "Each circle is a candidate allocation. The step line marks improvements in the best projection among plans at or below that rating count.",
    if (!"Decision" %in% names(df)) "Labels identify the best projection at the first evaluated rating count that meets each target. Differences are point projections.",
    paste("Unplotted projections:", nrow(df) - nrow(available)),
    if (length(gt$nesting)) paste(names(gt$nesting), "counts are per", gt$nesting),
    if (length(gt$scores) > 1L) paste("Composite weights", paste(gt$scores, signif(gt$weights, 3), collapse = ", "))
  )
  p
}

.tidymfrm_plot_gstudy <- function(gt, palette, base_size) {
  composite <- length(gt$scores) > 1L
  combined <- data.frame(Score = if (composite) "Composite" else gt$scores[1L],
                         gt$g_study_summary[c("G", "Phi", "GStatus", "PhiStatus")])
  sub <- gt$univariate
  if (composite) {
    sub$Score <- paste("Subscore", sub$Score)
    combined <- rbind(combined, sub[names(combined)])
  }
  df <- rbind(
    data.frame(Score = combined$Score, Metric = "G (relative)", Coefficient = combined$G, Reason = combined$GStatus),
    data.frame(Score = combined$Score, Metric = "Phi (absolute)", Coefficient = combined$Phi, Reason = combined$PhiStatus)
  )
  df$Score <- factor(df$Score, levels = rev(combined$Score))
  p <- ggplot2::ggplot(df, ggplot2::aes(x = .data$Coefficient, y = .data$Score,
                                       colour = .data$Metric, shape = .data$Metric)) + list(
    ggplot2::geom_point(position = ggplot2::position_dodge(width = .45), size = 3, na.rm = TRUE),
    ggplot2::scale_colour_manual(values = .mfrm_cvd_palette(2L, palette)),
    ggplot2::scale_shape_manual(values = c(16, 17)),
    ggplot2::scale_x_continuous(limits = c(0, 1), breaks = seq(0, 1, .2)),
    ggplot2::labs(x = "Coefficient at observed assignment counts", y = NULL, colour = NULL, shape = NULL),
    .mfrm_gg_theme(base_size)
  )
  unavailable <- df[!is.finite(df$Coefficient), , drop = FALSE]
  attr(p, "mfrm_notes") <- c(
    .mfrm_plan_comparison_note,
    "Points use the observed assignment. G addresses relative standing and Phi a fixed standard.",
    if (composite) paste("Composite weights", paste(gt$scores, signif(gt$weights, 3), collapse = ", ")),
    if (composite) "Composite coefficients use cross-score covariances. Evaluate each subscore before reporting it separately.",
    if (nrow(unavailable)) paste(unavailable$Score, unavailable$Metric, unavailable$Reason, sep = " - ")
  )
  p
}
