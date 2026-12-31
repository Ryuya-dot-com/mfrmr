# Keep the normal critical value unrounded through plotting, as in confint().
.mfrm_z95 <- stats::qnorm(.975)

# ==============================================================================
# Unified Color-Vision-Safe ggplot2 `plot()` Methods for `mfrmr`
# Supports Okabe-Ito, Viridis, and Strict Monochrome + Redundant Shape/Linetype
# ==============================================================================

.mfrm_build_theme <- function(base_size) {
  ggplot2::theme_bw(base_size = base_size) +
    ggplot2::theme(
      panel.background = ggplot2::element_rect(fill = "#FFFFFF", colour = NA),
      plot.background = ggplot2::element_rect(fill = "#FFFFFF", colour = NA),
      panel.grid.minor = ggplot2::element_blank(),
      panel.grid.major = ggplot2::element_line(colour = "#EBEBEB", linewidth = 0.35),
      strip.background = ggplot2::element_rect(fill = "#F5F5F5", colour = "#CCCCCC"),
      strip.text = ggplot2::element_text(face = "bold", colour = "#222222"),
      legend.background = ggplot2::element_rect(fill = "#FFFFFF", colour = NA),
      legend.key = ggplot2::element_rect(fill = "#FFFFFF", colour = NA),
      legend.position = "bottom",
      plot.margin = ggplot2::margin(8, 10, 8, 8)
    )
}

# Build the fixed 11-point theme once per session. Never retain user settings or plots.
.mfrm_gg_theme <- local({
  default <- NULL
  function(base_size = 11) {
    if (!identical(base_size, 11)) return(.mfrm_build_theme(base_size))
    if (is.null(default)) default <<- .mfrm_build_theme(11)
    default
  }
})

.mfrm_cvd_palette <- function(n, palette = c("okabe_ito", "viridis", "monochrome")) {
  palette <- match.arg(palette)
  if (n <= 0L) return(character(0))
  if (identical(palette, "monochrome")) {
    if (n == 1L) return("#222222")
    return(grDevices::gray(seq(0.12, 0.65, length.out = n)))
  }
  if (identical(palette, "viridis")) {
    if (n == 1L) return("#21918C")
    return(grDevices::hcl.colors(n, palette = "viridis", rev = FALSE))
  }
  oi <- c(
    "#0072B2", "#D55E00", "#009E73", "#CC79A7",
    "#E69F00", "#56B4E9", "#000000", "#F0E442"
  )
  if (n <= length(oi)) oi[seq_len(n)] else grDevices::colorRampPalette(oi)(n)
}

.mfrm_cvd_shapes <- function(n) {
  sh <- c(16L, 17L, 15L, 18L, 3L, 4L, 8L, 1L, 2L, 0L)
  rep(sh, length.out = max(1L, n))[seq_len(n)]
}

.mfrm_cvd_linetypes <- function(n) {
  lt <- c("solid", "dashed", "dotdash", "twodash", "longdash", "dotted")
  rep(lt, length.out = max(1L, n))[seq_len(n)]
}

.mfrm_normalize_ref_bands <- function(reference_bands) {
  if (is.null(reference_bands)) return(list())
  if (is.numeric(reference_bands) && !is.list(reference_bands)) {
    return(list(.mfrm_validate_mnsq_range(reference_bands, "`reference_bands`")))
  }
  if (!is.list(reference_bands)) {
    stop("`reference_bands` must be a length-2 numeric vector or a list of length-2 numeric vectors.", call. = FALSE)
  }
  lapply(reference_bands, .mfrm_validate_mnsq_range, label = "`reference_bands`")
}

# A separation can displace every free location in the same centering
# constraint. Determine the origin on the full fit, even after filtering a
# facet or loading a saved diagnostic table in a different row order.
.mfrm_pathway_locations <- function(fit, rows, readiness) {
  mask <- .mfrm_boundary_origin_rows(fit, fit$facets)
  held <- mask$unest | mask$shifted
  note <- NULL
  if (any(held)) {
    keys <- .mfrm_composite_key(list(fit$facets, rows), c("Facet", "Level"))
    hide <- keys[[2L]] %in% keys[[1L]][held]
    if (any(hide)) {
      rows$Estimate[hide] <- NA_real_
      note <- sprintf("Locations withheld (unidentified measure or origin): %d of %d.",
                      sum(hide), nrow(rows))
    }
  }
  if (.mfrm_failed_calibration(fit, readiness))
    note <- c(note, "Calibration failed. Descriptive points only. Defer judgments.")
  else if (!isTRUE(readiness$ready) && any(is.finite(rows$Estimate)))
    note <- c(note, "Calibration requires review. Check local support before use.")
  list(rows = rows, note = note)
}

.mfrm_pathway_notice <- function(p, note) {
  if (!length(note)) return(p)
  caption <- paste(note, collapse = "\n")
  attr(p, "mfrm_notes") <- c(attr(p, "mfrm_notes", exact = TRUE), caption)
  p + ggplot2::labs(caption = caption)
}

.mfrm_empty_mnsq_plot <- function(data, levels, statistics) {
  p <- ggplot2::ggplot(data) + ggplot2::theme_void() +
    ggplot2::annotate("text", x = 0, y = 0, label = "No reportable measure and fit pair.")
  note <- paste("No elements have both a finite measure and a finite",
                paste(statistics, collapse = " or "), "MnSq on the selected basis.")
  message(note)
  attr(p, "mfrm_notes") <- paste(note, "Elements:", paste(unique(levels), collapse = ", "))
  p
}

.mfrm_mnsq_labels <- function(x, bounds, data = NULL, size = 2.9) {
  list(
    ggplot2::geom_text(ggplot2::aes(label = .data$Level), data = data,
      nudge_x = .02 * diff(range(c(x, bounds, 1))), hjust = 0,
      size = size, colour = "#222222", check_overlap = TRUE),
    ggplot2::scale_x_continuous(expand = ggplot2::expansion(mult = c(.05, .13)))
  )
}

# Keep the three redundant encodings in one key, including on a narrow page.
.mfrm_screen_legend <- function(columns = 2L) {
  key <- ggplot2::guide_legend(ncol = columns)
  list(ggplot2::guides(colour = key, shape = key, linetype = key),
       ggplot2::theme(legend.title.position = "top", legend.byrow = TRUE,
                      legend.key.spacing.y = grid::unit(1, "pt")))
}

.mfrm_gg_pathway <- function(facets_df, mnsq_range = c(0.70, 1.30), palette = "okabe_ito", base_size = 11,
                             fit_statistic = c("infit", "outfit", "both"),
                             fit_method = c("auto", "posterior", "plugin", "both"),
                             zstd_limit = NULL,
                             reference_bands = NULL,
                             method_label = NULL, ready = TRUE) {
  fit_statistic <- match.arg(fit_statistic)
  fit_method <- match.arg(fit_method)
  mnsq_range <- .mfrm_validate_mnsq_range(mnsq_range)
  ref_list <- .mfrm_normalize_ref_bands(reference_bands)
  if (!is.null(zstd_limit)) {
    zstd_limit <- .mfrm_validate_zstd_limit(zstd_limit, joint = TRUE)
  }
  statistics <- if (fit_statistic == "both") c("Infit", "Outfit") else tools::toTitleCase(fit_statistic)
  compare <- identical(fit_method, "both")
  if (compare) {
    has_post <- "PostInfitMnSq" %in% names(facets_df) &&
      (identical(method_label, "MML") || any(is.finite(facets_df$PostInfitMnSq)))
    if (!has_post) {
      stop("`fit_method = 'both'` requires an MML calibration with posterior-integrated fit indices.", call. = FALSE)
    }
  }
  methods <- if (compare) c("posterior", "plugin") else .mfrm_resolve_fit_method(facets_df, method_label, fit_method)
  # Workflow diagnostics may store posterior values in the ordinary
  # columns. Points and connectors must use the same restored basis.
  display <- stats::setNames(lapply(methods, function(m) .mfrm_fit_display(facets_df, m)), methods)
  parts <- list()
  omitted <- character()
  for (statistic in statistics) for (basis in methods) {
    selected <- display[[basis]]
    values <- selected[[paste0(statistic, "MnSq")]]
    z <- selected[[paste0(statistic, "ZSTD")]]
    keep <- is.finite(facets_df$Estimate) & is.finite(values)
    part <- as.data.frame(selected[keep, , drop = FALSE])
    part$FitMnSq <- values[keep]
    part$FitZSTD <- z[keep]
    part$Statistic <- rep(statistic, sum(keep))
    part$FitBasis <- rep(basis, sum(keep))
    parts[[length(parts) + 1L]] <- part
    if (!all(keep)) omitted <- c(omitted, sprintf(
      "%s (%s): %d of %d elements have a finite measure and MnSq.",
      statistic, basis, sum(keep), length(keep)))
  }
  df <- do.call(rbind, parts)
  if (fit_statistic == "both") df$Statistic <- factor(df$Statistic, levels = statistics)
  se_use <- df$RealSE %||% rep(NA_real_, nrow(df))
  se_use[!ready | !is.finite(se_use) | se_use < 0] <- NA_real_
  se_use[df[["Fixed"]] %in% TRUE] <- NA_real_
  df$Low <- df$Estimate - .mfrm_z95 * se_use
  df$High <- df$Estimate + .mfrm_z95 * se_use
  if (!nrow(df)) return(.mfrm_empty_mnsq_plot(df, facets_df$Level, statistics))

  if (compare) {
    basis_lvls <- c("Posterior-integrated", "Plug-in")
    df$FitBasis <- factor(df$FitBasis, levels = methods, labels = basis_lvls)
    cols <- stats::setNames(.mfrm_cvd_palette(2L, palette), basis_lvls)
    shapes <- stats::setNames(c(16L, 17L), basis_lvls)
    ltypes <- stats::setNames(c("solid", "dashed"), basis_lvls)

    seg_list <- lapply(statistics, function(statistic) {
      v_plug <- display$plugin[[paste0(statistic, "MnSq")]]
      v_post <- display$posterior[[paste0(statistic, "MnSq")]]
      ok <- is.finite(facets_df$Estimate) & is.finite(v_plug) & is.finite(v_post)
      if (!any(ok)) return(NULL)
      data.frame(Facet = facets_df$Facet[ok], Level = facets_df$Level[ok],
                 Estimate = facets_df$Estimate[ok], X0 = v_plug[ok], X1 = v_post[ok],
                 Statistic = statistic, stringsAsFactors = FALSE)
    })
    seg_df <- do.call(rbind, Filter(Negate(is.null), seg_list))

    p <- ggplot2::ggplot(df, ggplot2::aes(x = .data$FitMnSq, y = .data$Estimate)) +
      ggplot2::geom_vline(xintercept = 1.0, linetype = "solid", colour = "#999999", linewidth = 0.35) +
      ggplot2::geom_vline(xintercept = mnsq_range, linetype = "dashed", colour = "#666666", linewidth = 0.4) +
      ggplot2::geom_hline(yintercept = 0.0, linetype = "dotted", colour = "#888888", linewidth = 0.35)
    for (rb in ref_list) {
      p <- p + ggplot2::geom_vline(xintercept = rb, linetype = "dotdash", colour = "#888888", linewidth = 0.35)
    }
    if (!is.null(seg_df) && nrow(seg_df) > 0L) {
      if (fit_statistic == "both") seg_df$Statistic <- factor(seg_df$Statistic, levels = statistics)
      p <- p + ggplot2::geom_segment(
        data = seg_df,
        ggplot2::aes(x = .data$X0, xend = .data$X1, y = .data$Estimate, yend = .data$Estimate),
        colour = "#888888", linewidth = 0.45, inherit.aes = FALSE
      )
    }
    label_rows <- df[!duplicated(df[c("Facet", "Level", "Statistic")]), , drop = FALSE]
    # Keep the CI on its original fit basis and the label beyond both points.
    rightmost <- df[order(df$FitMnSq, decreasing = TRUE), , drop = FALSE]
    rightmost <- rightmost[!duplicated(rightmost[c("Facet", "Level", "Statistic")]), , drop = FALSE]
    p <- p + list(
      ggplot2::geom_errorbar(
        data = label_rows,
        ggplot2::aes(ymin = .data$Low, ymax = .data$High, colour = .data$FitBasis, linetype = .data$FitBasis),
        width = 0.0, linewidth = 0.5, alpha = 0.75, na.rm = TRUE
      ),
      ggplot2::geom_point(ggplot2::aes(colour = .data$FitBasis, shape = .data$FitBasis), size = 2.9),
      .mfrm_mnsq_labels(df$FitMnSq, mnsq_range, rightmost),
      ggplot2::scale_colour_manual(values = cols, drop = FALSE),
      ggplot2::scale_shape_manual(values = shapes, drop = FALSE),
      ggplot2::scale_linetype_manual(values = ltypes, drop = FALSE),
      ggplot2::labs(colour = "Fit Basis", shape = "Fit Basis", linetype = "Fit Basis",
                    x = if (length(statistics) == 1L) paste(statistics, "Mean-Square (MnSq)") else "Mean-Square (MnSq)",
                    y = "Measure (Logits)"),
      .mfrm_gg_theme(base_size = base_size)
    )
    if (fit_statistic == "both" && nrow(df)) {
      p <- p + ggplot2::facet_grid(Facet ~ Statistic, drop = FALSE)
    } else if (length(unique(df$Facet)) > 1L) {
      p <- p + ggplot2::facet_wrap(~ Facet)
    }
    ref_note <- if (length(ref_list)) {
      paste("Dot-dash lines mark secondary reference bounds:",
            paste(vapply(ref_list, function(r) .mfrm_screen_band(r), character(1)), collapse = ", "))
    }
    attr(p, "mfrm_notes") <- c(
      sprintf("Dashed vertical lines mark primary MnSq bounds %s.", .mfrm_screen_band(mnsq_range)),
      ref_note,
      omitted,
      "Segments connect plug-in and posterior MnSq only where both are available. Symbols identify the calculation method."
    )
    return(p)
  }

  use_post <- identical(methods, "posterior")
  if (!ready) {
    bands <- "Review required"
    df$FitBand <- bands
    shapes <- 4L
    ltypes <- "solid"
    leg_title <- "Calibration"
  } else if (is.null(zstd_limit)) {
    df$FitBand <- ifelse(
      df$FitMnSq > mnsq_range[2L], "Above Upper Bound (MnSq > Upper)",
      ifelse(df$FitMnSq < mnsq_range[1L], "Below Lower Bound (MnSq < Lower)", "Within Bounds")
    )
    bands <- c("Within Bounds", "Below Lower Bound (MnSq < Lower)", "Above Upper Bound (MnSq > Upper)")
    leg_title <- "MnSq Band (No ZSTD Filter)"
    shapes <- stats::setNames(c(16L, 15L, 17L), bands)
    ltypes <- stats::setNames(c("solid", "dashed", "dotdash"), bands)
  } else {
    z_fin <- is.finite(df$FitZSTD)
    z_pass <- z_fin & (abs(df$FitZSTD) >= zstd_limit)
    out_mnsq <- df$FitMnSq < mnsq_range[1L] | df$FitMnSq > mnsq_range[2L]
    df$FitBand <- ifelse(
      df$FitMnSq > mnsq_range[2L] & z_pass, "Above Upper Fit Bound",
      ifelse(df$FitMnSq < mnsq_range[1L] & z_pass, "Below Lower Fit Bound",
             ifelse(out_mnsq & !z_fin, "Outside MnSq (ZSTD Unavailable)",
                    ifelse(out_mnsq, "Outside MnSq (|ZSTD| < Limit)", "No flag")))
    )
    if (any(!z_fin)) {
      bands <- c("No flag", "Outside MnSq (|ZSTD| < Limit)", "Outside MnSq (ZSTD Unavailable)",
                 "Below Lower Fit Bound", "Above Upper Fit Bound")
      shapes <- stats::setNames(c(16L, 1L, 3L, 15L, 17L), bands)
      ltypes <- stats::setNames(c("solid", "dotted", "twodash", "dashed", "dotdash"), bands)
    } else {
      bands <- c("No flag", "Outside MnSq (|ZSTD| < Limit)", "Below Lower Fit Bound", "Above Upper Fit Bound")
      shapes <- stats::setNames(c(16L, 1L, 15L, 17L), bands)
      ltypes <- stats::setNames(c("solid", "dotted", "dashed", "dotdash"), bands)
    }
    leg_title <- "Fit Screening (MnSq + ZSTD)"
  }
  df$FitBand <- factor(df$FitBand, levels = bands)
  cols <- stats::setNames(.mfrm_cvd_palette(length(bands), palette), bands)
  # Shorten only the printed key. Retain the full classifications in p$data.
  labels <- if (!ready) bands else if (is.null(zstd_limit)) {
    c("Within bounds", "MnSq < lower", "MnSq > upper")
  } else {
    limit <- .mfrm_screen_number(zstd_limit, 1L)
    c("No flag", paste("Outside MnSq, |ZSTD| <", limit),
      if (any(!z_fin)) "Outside MnSq, ZSTD unavailable",
      paste("Low MnSq, |ZSTD| >=", limit), paste("High MnSq, |ZSTD| >=", limit))
  }
  names(labels) <- bands

  basis_tag <- if (use_post) "Posterior-integrated" else "Plug-in"
  x_lbl <- if (length(statistics) == 1L) {
    sprintf("%s Mean-Square (MnSq; %s)", statistics, basis_tag)
  } else {
    sprintf("Mean-Square (MnSq; %s)", basis_tag)
  }

  p <- ggplot2::ggplot(df, ggplot2::aes(x = .data$FitMnSq, y = .data$Estimate)) +
    ggplot2::geom_vline(xintercept = 1.0, linetype = "solid", colour = "#999999", linewidth = 0.35) +
    ggplot2::geom_vline(xintercept = mnsq_range, linetype = "dashed", colour = "#666666", linewidth = 0.4) +
    ggplot2::geom_hline(yintercept = 0.0, linetype = "dotted", colour = "#888888", linewidth = 0.35)
  for (rb in ref_list) {
    p <- p + ggplot2::geom_vline(xintercept = rb, linetype = "dotdash", colour = "#888888", linewidth = 0.35)
  }
  p <- p + list(
    ggplot2::geom_errorbar(
      ggplot2::aes(ymin = .data$Low, ymax = .data$High, colour = .data$FitBand, linetype = .data$FitBand),
      width = 0.0, linewidth = 0.55, alpha = 0.8, na.rm = TRUE, show.legend = any(is.finite(df$Low))
    ),
    ggplot2::geom_point(
      ggplot2::aes(colour = .data$FitBand, shape = .data$FitBand),
      size = 2.9, show.legend = TRUE
    ),
    .mfrm_mnsq_labels(df$FitMnSq, mnsq_range),
    ggplot2::scale_colour_manual(values = cols, labels = labels, drop = FALSE),
    ggplot2::scale_shape_manual(values = shapes, labels = labels, drop = FALSE),
    ggplot2::scale_linetype_manual(values = ltypes, labels = labels, drop = FALSE),
    ggplot2::labs(colour = leg_title, shape = leg_title, linetype = leg_title,
                  x = x_lbl, y = "Measure (Logits)"),
    .mfrm_gg_theme(base_size = base_size),
    .mfrm_screen_legend(if (is.null(zstd_limit)) 3L else 2L)
  )
  if (fit_statistic == "both" && nrow(df)) {
    p <- p + ggplot2::facet_grid(Facet ~ Statistic, drop = FALSE)
  } else if (length(unique(df$Facet)) > 1L) {
    p <- p + ggplot2::facet_wrap(~ Facet)
  }
  ref_note <- if (length(ref_list)) {
    paste("Dot-dash lines mark secondary reference bounds:",
          paste(vapply(ref_list, function(r) .mfrm_screen_band(r), character(1)), collapse = ", "))
  }
  z_note <- if (!ready) {
    "Point estimates are descriptive. Review calibration before screening."
  } else if (is.null(zstd_limit)) {
    "Pathway bands classify by MnSq bounds alone; pass `zstd_limit = 2.0` (or use `plot(wf, type = 'raters')`) to apply the joint MnSq + ZSTD workflow rule."
  } else {
    sprintf("Joint screening rule requires MnSq outside %s and |ZSTD| >= %s.", .mfrm_screen_band(mnsq_range), .mfrm_screen_number(zstd_limit, 1L))
  }
  z_na_note <- if (ready && !is.null(zstd_limit) && any(!is.finite(df$FitZSTD))) {
    "Elements with unavailable ZSTD (NA) outside MnSq bounds are marked 'Outside MnSq (ZSTD Unavailable)' rather than satisfying the joint MnSq + ZSTD rule."
  }
  attr(p, "mfrm_notes") <- c(
    sprintf("Fit basis: %s. Dashed vertical reference lines mark MnSq bounds %s.", basis_tag, .mfrm_screen_band(mnsq_range)),
    ref_note,
    z_note,
    z_na_note,
    omitted,
    "Error bars show normal 95% Real-SE intervals (plug-in Infit basis) when available."
  )
  p
}

.mfrm_gg_screen_ranges <- function(df, primary, bands, basis, statistic, palette, base_size, readiness) {
  bounds <- unique(rbind(primary, do.call(rbind, .mfrm_normalize_ref_bands(bands))))
  rows <- list()
  for (method in basis) {
    selected <- .mfrm_on_fit_basis(df, method)
    metrics <- switch(statistic, infit = "Infit", outfit = "Outfit", either = c("Infit", "Outfit"))
    values <- lapply(metrics, function(metric) selected[[paste0(metric, "MnSq")]])
    all_finite <- Reduce(`&`, lapply(values, is.finite))
    complete <- readiness$ready & all_finite
    for (j in seq_len(nrow(bounds))) {
      limits <- bounds[j, ]
      statuses <- lapply(values, .mfrm_fit_status, bounds = limits, ready = readiness$ready)
      either_is <- function(status) Reduce(`|`, lapply(statuses, `==`, status))
      below <- either_is("below")
      above <- either_is("above")
      known <- below | above | complete
      evaluated <- c(sum(below | complete), sum(above | complete))
      rows[[length(rows) + 1L]] <- data.frame(LowerBound = limits[1L], UpperBound = limits[2L],
        Primary = j == 1L, FitBasis = method, Statistic = statistic, Unit = "individual rating",
        RuleDirection = c("Below", "Above"), FlaggedCount = ifelse(evaluated > 0L, c(sum(below), sum(above)), NA_integer_),
        OutsideCount = if (any(known)) sum(below | above) else NA_integer_, OutsideEvaluated = sum(known),
        TotalElements = evaluated, UnavailableMnSqCount = nrow(df) - evaluated, MissingStatisticCount = sum(!all_finite),
        Reason = paste(readiness$reason_codes, collapse = " | "))
    }
  }
  tab <- do.call(rbind, rows)
  range_labels <- function(digits) {
    paste(format(bounds[, 1L], digits = digits, trim = TRUE), "to",
          format(bounds[, 2L], digits = digits, trim = TRUE))
  }
  labels <- range_labels(15L)
  if (anyDuplicated(labels)) labels <- range_labels(17L)
  labels[1L] <- paste(labels[1L], "(primary)")
  tab$Range <- factor(rep(rep(labels, each = 2L), length(basis)), levels = labels)
  p <- ggplot2::ggplot(tab, ggplot2::aes(.data$Range, .data$FlaggedCount,
    colour = .data$RuleDirection, shape = .data$RuleDirection)) + list(
    ggplot2::geom_point(position = ggplot2::position_dodge(width = .35), size = 2.5, na.rm = TRUE),
    ggplot2::scale_colour_manual(values = .mfrm_cvd_palette(2L, palette)),
    ggplot2::scale_shape_manual(values = c(17L, 16L)),
    ggplot2::scale_y_continuous(breaks = function(limits) {
      ticks <- pretty(limits)
      ticks[ticks >= 0 & ticks == floor(ticks)]
    }),
    ggplot2::labs(colour = NULL, shape = NULL,
                  x = "MnSq screening range", y = "Flagged elements"), ggplot2::theme_bw(base_size)
  )
  if (all(is.na(tab$FlaggedCount))) {
    p <- p + ggplot2::annotate("text", x = 1, y = 0, label = "No evaluable MnSq", hjust = 0)
  }
  if (length(basis) > 1L) p <- p + ggplot2::facet_wrap(~ FitBasis)
  attr(p, "sensitivity_table") <- tab
  attr(p, "mfrm_notes") <- c(paste("Individual-rating MnSq:", statistic, paste(basis, collapse = ", ")),
    "Limits are inclusive. OutsideCount counts each element once, including elements outside on both sides.",
    readiness$reason_codes)
  p
}

.mfrm_gg_fit_sensitivity <- function(facets_df, mnsq_range, zstd_limit = NULL,
                                     fit_statistic = NULL, fit_method = "auto", half_widths = NULL,
                                     palette = "okabe_ito", base_size = 11, method_label = NULL,
                                     reference_bands = NULL, readiness) {
  fit_method <- match.arg(fit_method, c("auto", "posterior", "plugin", "both"))
  mnsq_range <- .mfrm_validate_mnsq_range(mnsq_range %||% c(0.70, 1.30))
  if (!is.null(reference_bands) && (!is.null(half_widths) || !is.null(zstd_limit)))
    stop("Choose reference_bands for MnSq counts or half_widths and zstd_limit for the joint-rule curve.", call. = FALSE)
  if (is.null(half_widths) && is.null(zstd_limit)) {
    basis <- if (fit_method == "both") c(.mfrm_resolve_fit_method(facets_df, method_label, "posterior"), "plugin") else
      .mfrm_resolve_fit_method(facets_df, method_label, fit_method)
    return(.mfrm_gg_screen_ranges(facets_df, mnsq_range, reference_bands %||% list(c(.7, 1.3), c(.5, 1.5)),
      basis, match.arg(fit_statistic %||% "either", c("infit", "outfit", "either")), palette, base_size, readiness))
  }
  fit_statistic <- match.arg(fit_statistic %||% "infit", c("infit", "outfit"))
  half_widths <- half_widths %||% seq(.15, .55, by = .01)
  zstd_limit <- .mfrm_validate_zstd_limit(zstd_limit %||% 2, joint = TRUE)
  if (!is.numeric(half_widths) || is.factor(half_widths) || length(unique(half_widths)) < 2L ||
      any(!is.finite(half_widths)) || any(half_widths <= 0 | half_widths >= 1)) {
    stop("`half_widths` must contain at least two distinct finite numbers strictly between 0 and 1 (for symmetric bounds `[1 - d, 1 + d]`).",
         call. = FALSE)
  }
  half_widths <- sort(unique(as.double(half_widths)))
  stat_nm <- tools::toTitleCase(fit_statistic)
  has_post <- (paste0("Post", stat_nm, "MnSq") %in% names(facets_df)) &&
    (identical(method_label, "MML") || any(is.finite(facets_df[[paste0("Post", stat_nm, "MnSq")]])))

  bases <- if (identical(fit_method, "both")) {
    if (!has_post) stop("`fit_method = 'both'` requires an MML calibration with posterior-integrated fit indices.", call. = FALSE)
    c("Posterior-integrated", "Plug-in")
  } else if (identical(fit_method, "auto") && (is.null(method_label) || identical(method_label, "MML")) && has_post) {
    c("Posterior-integrated", "Plug-in")
  } else {
    fm <- .mfrm_resolve_fit_method(facets_df, method_label, fit_method)
    if (identical(fm, "posterior")) "Posterior-integrated" else "Plug-in"
  }

  rule_lvls <- c("Above Upper (MnSq + |ZSTD|)", "Below Lower (MnSq + |ZSTD|)", "Total Outside (MnSq only)")
  rows <- list()
  for (b_lbl in bases) {
    selected <- .mfrm_on_fit_basis(facets_df, if (b_lbl == "Posterior-integrated") "posterior" else "plugin")
    m_vec <- selected[[paste0(stat_nm, "MnSq")]]
    z_vec <- selected[[paste0(stat_nm, "ZSTD")]]
    ok <- readiness$ready & is.finite(m_vec)
    m_v <- m_vec[ok]
    z_v <- z_vec[ok]
    z_cond <- ifelse(is.finite(z_v), abs(z_v) >= zstd_limit, NA)
    n_tot <- length(m_v)
    n_missing <- sum(!ok)
    for (d in half_widths) {
      lo <- 1.0 - d
      hi <- 1.0 + d
      # Use the supplied endpoints when the symmetric grid represents that band.
      if (max(abs(c(lo, hi) - mnsq_range)) <= 2 * .Machine$double.eps) {
        lo <- mnsq_range[1L]
        hi <- mnsq_range[2L]
      }
      n_hi_z <- sum((m_v > hi) & z_cond)
      n_lo_z <- sum((m_v < lo) & z_cond)
      n_any  <- sum(m_v < lo | m_v > hi)
      n_hi_na <- sum((m_v > hi) & !is.finite(z_v))
      n_lo_na <- sum((m_v < lo) & !is.finite(z_v))
      rows[[length(rows) + 1L]] <- data.frame(
        HalfWidth = rep(d, 3L),
        LowerBound = rep(lo, 3L),
        UpperBound = rep(hi, 3L),
        FitBasis = rep(b_lbl, 3L),
        RuleDirection = rule_lvls,
        FlaggedCount = if (n_tot) c(n_hi_z, n_lo_z, n_any) else rep(NA_integer_, 3L),
        UnavailableMnSqCount = rep(n_missing, 3L),
        UnresolvedZSTDCount = c(n_hi_na, n_lo_na, 0L),
        TotalElements = rep(n_tot, 3L),
        stringsAsFactors = FALSE
      )
    }
  }
  sens_df <- do.call(rbind, rows)
  has_counts <- any(is.finite(sens_df$FlaggedCount))
  sens_df$FitBasis <- factor(sens_df$FitBasis, levels = bases)
  sens_df$RuleDirection <- factor(sens_df$RuleDirection, levels = rule_lvls)

  anchors <- sens_df[round(sens_df$HalfWidth, 4) %in% round(c(0.20, 0.30, 0.40, 0.50), 4), , drop = FALSE]
  cols <- stats::setNames(.mfrm_cvd_palette(3L, palette), rule_lvls)
  ltypes <- stats::setNames(c("solid", "dashed", "dotdash"), rule_lvls)
  shapes <- stats::setNames(c(17L, 15L, 16L), rule_lvls)
  active_hw <- if (abs((mnsq_range[1L] + mnsq_range[2L]) / 2 - 1.0) < 1e-6) (mnsq_range[2L] - 1.0) else NULL

  p <- ggplot2::ggplot(sens_df, ggplot2::aes(
    x = .data$HalfWidth, y = .data$FlaggedCount,
    colour = .data$RuleDirection, linetype = .data$RuleDirection
  )) +
    ggplot2::geom_vline(xintercept = c(0.20, 0.50), linetype = "dotted", colour = "#888888", linewidth = 0.35) +
    ggplot2::geom_step(linewidth = 0.75, direction = "hv", na.rm = TRUE)
  if (!is.null(active_hw)) {
    p <- p + ggplot2::geom_vline(xintercept = active_hw, linetype = "dashed", colour = "#555555", linewidth = 0.45)
  }
  if (nrow(anchors) > 0L) {
    p <- p + ggplot2::geom_point(
      data = anchors,
      ggplot2::aes(shape = .data$RuleDirection),
      size = 2.4,
      na.rm = TRUE
    )
  }
  p <- p + list(
    ggplot2::scale_colour_manual(values = cols, drop = FALSE),
    ggplot2::scale_linetype_manual(values = ltypes, drop = FALSE),
    ggplot2::scale_shape_manual(values = shapes, drop = FALSE),
    ggplot2::scale_y_continuous(
      limits = if (!has_counts) c(0, 1),
      breaks = if (has_counts) function(lim) unique(floor(pretty(c(0, max(1, lim[2L])))))
    ),
    ggplot2::labs(
      colour = "Screening Rule", shape = "Screening Rule", linetype = "Screening Rule",
      x = sprintf("Symmetric %s MnSq Half-Width d around 1.00 (Bounds [1 - d, 1 + d])", stat_nm),
      y = "Flagged Element Count"
    ),
    .mfrm_gg_theme(base_size = base_size),
    .mfrm_screen_legend(3L)
  )
  if (length(bases) > 1L) {
    p <- p + ggplot2::facet_wrap(~ FitBasis)
  }
  attr(p, "sensitivity_table") <- sens_df
  attr(p, "mfrm_notes") <- c(
    sprintf("Evaluates symmetric %s MnSq intervals [1 - d, 1 + d] with |ZSTD| >= %s.", stat_nm, .mfrm_screen_number(zstd_limit, 1L)),
    "Reference half-widths mark d = 0.20 ([0.80, 1.20]), d = 0.30 ([0.70, 1.30]), and d = 0.50 ([0.50, 1.50]).",
    if (any(sens_df$UnavailableMnSqCount > 0L))
      "Counts cover elements with finite MnSq. UnavailableMnSqCount gives the number excluded.",
    if (any(sens_df$UnresolvedZSTDCount > 0L))
      "Joint MnSq + |ZSTD| counts are NA where an element outside [1 - d, 1 + d] has unavailable ZSTD (see `UnresolvedZSTDCount` in `sensitivity_table`).",
    "Select screening bounds from substantive stakes and rating design prior to inspection; do not tune thresholds post hoc to suppress flags."
  )
  p
}

.mfrm_plot_cut_scores <- function(cuts) {
  cuts <- .mfrm_cut_input(cuts, "fair")
  if (is.null(cuts)) return(NULL)
  if (!is.numeric(cuts) || is.object(cuts) || !is.null(dim(cuts)) || any(!is.finite(cuts)))
    stop("Supply finite numeric Fair average values in cut_scores, or NULL to hide cutoff lines.", call. = FALSE)
  unique(as.double(cuts))
}

.mfrm_gg_cut_sensitivity <- function(fit_obj, cut_scores = NULL, cut_grid = NULL,
                                     palette = "okabe_ito", base_size = 11,
                                     min_obs_for_decision = 2L) {
  cut_scores <- .mfrm_plot_cut_scores(cut_scores)
  rmin <- min(.mfrm_rating_values(fit_obj))
  rmax <- max(.mfrm_rating_values(fit_obj))
  span <- rmax - rmin
  cut_grid <- .mfrm_cut_input(cut_grid, "fair", "cut_grid")
  if (is.null(cut_grid)) {
    lo <- rmin + 0.04 * span
    hi <- rmax - 0.04 * span
    cut_grid <- seq(lo, hi, length.out = 41L)
    if (!is.null(cut_scores)) {
      valid_cs <- cut_scores[cut_scores >= rmin & cut_scores <= rmax]
      cut_grid <- sort(unique(c(cut_grid, valid_cs)))
    }
  } else {
    if (!is.numeric(cut_grid) || is.factor(cut_grid) || length(cut_grid) < 1L || any(!is.finite(cut_grid))) {
      stop("`cut_grid` must be a non-empty finite numeric vector of candidate Fair(M) cutoffs.", call. = FALSE)
    }
    cut_grid <- sort(unique(as.double(cut_grid)))
  }
  readiness <- summary(fit_obj)$readiness
  dec <- as.data.frame(.tidymfrm_cut_decisions(fit_obj, cut_grid, readiness = readiness,
    min_obs_for_decision = min_obs_for_decision))
  if (all(dec$PassAvailable == 0L)) {
    if (!isTRUE(fit_obj$converged))
      stop("Pass rates unavailable. Calibration did not converge. Keep all decisions pending.", call. = FALSE)
    support <- .mfrm_score_support(fit_obj)
    stop("Pass rates unavailable. No person is eligible at these cutoffs. ",
         if (any(dec$InsufficientExposureCount > 0L))
           paste0("Check min_obs_for_decision = ", min_obs_for_decision, ". "),
         if (any(support$blocked)) .mfrm_score_message(support$reason, fit_obj$interactions)
         else "Check person totals and the scoring method.",
         " Keep decisions pending. See ?mfrmr_messages.", call. = FALSE)
  }

  # Keep denominators visible in a saved figure even when notes are hidden.
  total <- nrow(fit_obj$person)
  p1_lbl <- sprintf("Pass rate (%%) among %s of %d persons", .tidymfrm_cut_count(dec$DecisionEligible), total)
  available <- unique(c(dec$Available_ModelSE, dec$Available_RealSE))
  p2_lbl <- if (length(available) > 1L)
    "Borderline count (5%-95% screen)\nAvailability varies by cutoff or SE"
  else if (available == 0L) "Borderline count unavailable (no cutoff probabilities)"
  else sprintf("Borderline count (5%%-95%% screen) among %d of %d persons", available, total)
  s_lvls <- c(if (.mfrm_lower_pass(fit_obj)) "Pass Rate (Fair(M) <= Cut)" else "Pass Rate (Fair(M) >= Cut)", "Borderline (ModelSE)", "Borderline (RealSE)")
  long_df <- rbind(
    data.frame(Panel = p1_lbl, CutFairM = dec$CutFairM, Series = s_lvls[1L],
               Value = dec$PassRatePct, stringsAsFactors = FALSE),
    data.frame(Panel = p2_lbl, CutFairM = dec$CutFairM, Series = s_lvls[2L],
               Value = as.double(dec$Borderline90_ModelSE), stringsAsFactors = FALSE),
    data.frame(Panel = p2_lbl, CutFairM = dec$CutFairM, Series = s_lvls[3L],
               Value = as.double(dec$Borderline90_RealSE), stringsAsFactors = FALSE)
  )
  long_df$Panel <- factor(long_df$Panel, levels = c(p1_lbl, p2_lbl))
  long_df$Series <- factor(long_df$Series, levels = s_lvls)

  cols <- stats::setNames(.mfrm_cvd_palette(3L, palette), s_lvls)
  ltypes <- stats::setNames(c("solid", "dashed", "dotdash"), s_lvls)
  shapes <- stats::setNames(c(16L, 17L, 15L), s_lvls)

  mark_idx <- unique(round(seq(1, nrow(dec), length.out = min(7L, nrow(dec)))))
  mark_cuts <- dec$CutFairM[mark_idx]
  pts_df <- long_df[long_df$CutFairM %in% mark_cuts & is.finite(long_df$Value), , drop = FALSE]

  p <- ggplot2::ggplot(long_df, ggplot2::aes(
    x = .data$CutFairM, y = .data$Value,
    colour = .data$Series, linetype = .data$Series
  )) +
    ggplot2::geom_line(linewidth = 0.8, na.rm = TRUE)
  if (nrow(pts_df) > 0L) {
    p <- p + ggplot2::geom_point(
      data = pts_df,
      ggplot2::aes(shape = .data$Series),
      size = 2.3, na.rm = TRUE
    )
  }
  if (length(cut_scores)) {
    p <- p + ggplot2::geom_vline(
      xintercept = cut_scores,
      linetype = "dashed", colour = "#555555", linewidth = 0.45
    )
  }
  p <- p + list(
    ggplot2::facet_wrap(~ Panel, ncol = 1L, scales = "free_y"),
    ggplot2::scale_colour_manual(values = cols, drop = FALSE),
    ggplot2::scale_linetype_manual(values = ltypes, drop = FALSE),
    ggplot2::scale_shape_manual(values = shapes, drop = FALSE),
    ggplot2::labs(colour = "Decision Metric", shape = "Decision Metric", linetype = "Decision Metric",
                  x = "Candidate Fair(M) Cutoff (Rubric Scale)", y = "Percentage / Examinee Count"),
    .mfrm_gg_theme(base_size = base_size)
  )

  attr(p, "cut_table") <- dec
  attr(p, "mfrm_notes") <- c(
    sprintf("Minimum number of positive-weight ratings per person for a decision: %d.", min_obs_for_decision),
    if (identical(dec$ProbabilityBasis[1L], "conditional_posterior")) {
      "Pass rate is descriptive (Fair(M) >= Cut). Borderline counts tally examinees with 0.05 < P(theta >= theta_cut | y) < 0.95 from the conditional MML posterior distribution (Model vs misfit-inflated Real scale)."
    } else {
      "Pass rate is descriptive (Fair(M) >= Cut). The model screen uses a signed profile likelihood ratio or a discrete one-sided boundary tail for extreme totals. Values strictly between 0.05 and 0.95 trigger review. These are not posterior probabilities."
    },
    if (length(cut_scores))
      sprintf("Vertical dashed lines mark declared Fair(M) cutoffs: %s.",
              paste(format(cut_scores, trim = TRUE), collapse = ", ")),
    .tidymfrm_cut_note(dec, fit_obj),
    .mfrm_jml_extreme_note(fit_obj),
    if (!readiness$ready) .mfrm_review_action(readiness$reason_codes, fit_obj$interactions)
  )
  if (.mfrm_lower_pass(fit_obj)) attr(p, "mfrm_notes") <- gsub(">=", "<=", attr(p, "mfrm_notes", exact = TRUE), fixed = TRUE)
  p
}

.mfrm_gg_ccc <- function(step_cum, steps_df, rating_min, step_cat_min, step_cat_max,
                         slopes_df = NULL, step_facet = NULL, slope_formula = 0L,
                         palette = "okabe_ito", base_size = 11, rating_levels = NULL) {
  C <- ncol(step_cum)
  n_sg <- nrow(step_cum)
  sg_names <- unique(steps_df$ScaleLevel)
  if (length(sg_names) != n_sg) sg_names <- paste0("Group_", seq_len(n_sg))
  cat_labels <- as.character(rating_levels %||% (rating_min + seq(0L, C - 1L)))
  theta_grid <- seq(-4.5, 4.5, length.out = 121L)

  rows <- vector("list", n_sg)
  slope <- numeric(n_sg)
  for (g in seq_len(n_sg)) {
    a_g <- 1.0
    if (!is.null(slopes_df) && nrow(slopes_df) > 0L && !is.null(step_facet)) {
      sl_hit <- slopes_df[slopes_df$Facet == step_facet & slopes_df$Level == sg_names[g], , drop = FALSE]
      if (any(slopes_df$Facet == step_facet)) {
        if (nrow(sl_hit) != 1L || !is.finite(sl_hit$Estimate[1L]))
          stop("Cannot draw a category curve without its fitted discrimination.", call. = FALSE)
        a_g <- sl_hit$Estimate[1L]
      }
    }
    slope[g] <- a_g
    ev <- .mfrm_eval_row_predictions(
      eta_vec = theta_grid,
      step_cum = step_cum,
      step_group0 = rep(g - 1L, length(theta_grid)),
      step_cat_min = step_cat_min,
      step_cat_max = step_cat_max,
      rating_min = rating_min,
      alpha_vec = if (!is.null(slopes_df) && nrow(slopes_df) > 0L) rep(a_g, length(theta_grid)) else NULL,
      theta_vec = theta_grid,
      base_eta_vec = numeric(length(theta_grid)),
      slope_formula = slope_formula
    )
    df_g <- expand.grid(ThetaIdx = seq_along(theta_grid), CatIdx = seq_len(C), KEEP.OUT.ATTRS = FALSE)
    df_g$ScaleGroup <- sg_names[g]
    df_g$LinearMeasure <- theta_grid[df_g$ThetaIdx]
    df_g$Category <- factor(cat_labels[df_g$CatIdx], levels = cat_labels)
    df_g$Probability <- as.numeric(ev$probs)
    rows[[g]] <- df_g
  }
  ccc_df <- do.call(rbind, rows)
  # Subsample points along theta so distinct point shapes reinforce linetypes
  pts_df <- ccc_df[ccc_df$ThetaIdx %in% seq(1L, length(theta_grid), by = 15L), , drop = FALSE]

  cols <- stats::setNames(.mfrm_cvd_palette(C, palette), cat_labels)
  ltypes <- stats::setNames(.mfrm_cvd_linetypes(C), cat_labels)
  shapes <- stats::setNames(.mfrm_cvd_shapes(C), cat_labels)

  st_lines <- steps_df[is.finite(steps_df$Estimate), , drop = FALSE]
  st_lines$ScaleGroup <- st_lines$ScaleLevel
  # Under ability-only discrimination, the adjacent log odds are alpha * theta - step.
  st_lines$Crossing <- st_lines$Estimate
  if (slope_formula == 1L) st_lines$Crossing <- st_lines$Estimate / slope[match(st_lines$ScaleGroup, sg_names)]

  p <- ggplot2::ggplot(
    ccc_df,
    ggplot2::aes(x = .data$LinearMeasure, y = .data$Probability,
                 colour = .data$Category, linetype = .data$Category)
  ) + list(
    ggplot2::geom_line(linewidth = 0.8),
    ggplot2::geom_point(
      data = pts_df,
      ggplot2::aes(shape = .data$Category),
      size = 2.0
    ),
    ggplot2::geom_vline(
      data = st_lines,
      ggplot2::aes(xintercept = .data$Crossing),
      linetype = "dotted", colour = "#666666", linewidth = 0.4
    ),
    ggplot2::scale_colour_manual(values = cols),
    ggplot2::scale_linetype_manual(values = ltypes),
    ggplot2::scale_shape_manual(values = shapes),
    ggplot2::scale_y_continuous(limits = c(0, 1), breaks = seq(0, 1, by = 0.25)),
    ggplot2::labs(colour = "Category", shape = "Category", linetype = "Category",
                  x = "Latent Measure Relative to Element Location (Logits)",
                  y = "Category Response Probability"),
    .mfrm_gg_theme(base_size = base_size)
  )
  if (n_sg > 1L) p <- p + ggplot2::facet_wrap(~ ScaleGroup)
  attr(p, "mfrm_notes") <- c("Dotted lines mark equal probabilities for adjacent categories on this relative scale.",
    if (!is.null(slopes_df) && nrow(slopes_df) > 0L)
      "Curves use the step group's discrimination when fitted. Other discriminations are set to one. Use newdata for specific rating contexts.",
    "Categories are redundantly encoded by colour, linetype, and marker shape.")
  p
}

.mfrm_withheld_panel <- function(message, rows = NULL) {
  p <- ggplot2::ggplot(rows) + ggplot2::theme_void() +
    ggplot2::annotate("text", x = 0, y = 0, label = message, size = 3.5)
  attr(p, "mfrm_notes") <- message
  p
}

.mfrm_gg_person_fit <- function(fit_obj, palette = "okabe_ito", base_size = 11, pfi = NULL) {
  hold <- .mfrm_person_fit_hold(fit_obj)
  if (length(hold))
    return(.mfrm_withheld_panel(paste("Person-fit screening withheld for", paste(hold, collapse = "; "))))
  if (is.null(pfi)) pfi <- .mfrm_compute_person_fit(fit_obj)
  df <- as.data.frame(pfi)
  df <- df[is.finite(df$OutfitMnSq) & is.finite(df$ReportValue), , drop = FALSE]
  lvls <- c("Not flagged", "Outfit > 1.50", "Person-fit flag", "Both flagged")
  st_chr <- ifelse(df$OutfitMnSq > 1.50 & df$ReportFlag, "Both flagged",
    ifelse(df$ReportFlag, "Person-fit flag", ifelse(df$OutfitMnSq > 1.50, "Outfit > 1.50", "Not flagged")))
  df$Status <- factor(st_chr, levels = lvls)
  cols <- stats::setNames(.mfrm_cvd_palette(4L, palette), lvls)
  shapes <- stats::setNames(c(16L, 17L, 15L, 8L), lvls)
  p <- ggplot2::ggplot(df, ggplot2::aes(x = .data$OutfitMnSq, y = .data$ReportValue)) + list(
    ggplot2::geom_vline(xintercept = 1.50, linetype = "dashed", colour = "#666666", linewidth = 0.45),
    ggplot2::geom_hline(yintercept = c(-1, 1) * stats::qnorm(.975), linetype = "dotdash", colour = "#666666", linewidth = 0.45),
    ggplot2::geom_point(ggplot2::aes(colour = .data$Status, shape = .data$Status), size = 2.6, alpha = 0.9),
    ggplot2::scale_colour_manual(values = cols, drop = FALSE),
    ggplot2::scale_shape_manual(values = shapes, drop = FALSE),
    ggplot2::labs(colour = "Person Fit", shape = "Person Fit",
                  x = "Person Outfit Mean-Square (MnSq)", y = "Reported person-fit index (lz* or lz)"),
    .mfrm_gg_theme(base_size = base_size)
  )
  attr(p, "mfrm_notes") <- c(
    "Uses the same ReportIndex, ReportValue and two-sided normal-reference flags as summary(compute_person_fit_indices(fit)).",
    "These screening cutoffs do not provide calibrated false-positive rates. Outfit > 1.50 is shown separately.",
    unique(pfi$ReportCaveat))
  p
}

.mfrm_gg_residual_qq <- function(fit_obj, palette = "okabe_ito", base_size = 11) {
  z_vec <- stats::residuals(fit_obj, type = "pearson")
  z_vec <- sort(z_vec[is.finite(z_vec)])
  n <- length(z_vec)
  if (n < 2L) stop("Insufficient finite standardized residuals for Q-Q plot.", call. = FALSE)
  pp <- (seq_len(n) - 0.5) / n
  theo <- stats::qnorm(pp)
  se_env <- sqrt(pp * (1.0 - pp) / n) / pmax(1e-8, stats::dnorm(theo))
  lvls <- c("|z| < 2.0", "|z| >= 2.0")
  df <- data.frame(
    Theoretical = theo,
    Observed = z_vec,
    EnvLow = theo - .mfrm_z95 * se_env,
    EnvHigh = theo + .mfrm_z95 * se_env,
    Band = factor(ifelse(abs(z_vec) >= 2.0, "|z| >= 2.0", "|z| < 2.0"), levels = lvls)
  )
  cols <- stats::setNames(.mfrm_cvd_palette(2L, palette), lvls)
  shapes <- stats::setNames(c(16L, 17L), lvls)

  p <- ggplot2::ggplot(df, ggplot2::aes(x = .data$Theoretical, y = .data$Observed)) + list(
    ggplot2::geom_ribbon(
      ggplot2::aes(ymin = .data$EnvLow, ymax = .data$EnvHigh),
      fill = "#CCCCCC", alpha = 0.28, colour = "#888888", linetype = "dotted", linewidth = 0.35
    ),
    ggplot2::geom_abline(intercept = 0.0, slope = 1.0, linetype = "dashed", colour = "#555555", linewidth = 0.45),
    ggplot2::geom_point(ggplot2::aes(colour = .data$Band, shape = .data$Band), size = 1.9, alpha = 0.85),
    ggplot2::scale_colour_manual(values = cols, drop = FALSE),
    ggplot2::scale_shape_manual(values = shapes, drop = FALSE),
    ggplot2::labs(colour = "Residual Tail", shape = "Residual Tail",
                  x = "Theoretical Standard Normal Quantiles", y = "Standardized Response Residuals (z)"),
    .mfrm_gg_theme(base_size = base_size)
  )
  attr(p, "mfrm_notes") <- "Dotted band shows pointwise 95% normal order-statistic reference envelope; colour and shape distinguish |z| >= 2.0."
  p
}

.mfrm_gg_slopes <- function(fit, palette = "viridis", base_size = 11) {
  if (!NROW(fit$slopes))
    stop("`type = 'slopes'` requires a fitted GMFRM (`model = 'GPCM'`) with estimated discrimination parameters.", call. = FALSE)
  readiness <- .mfrm_test_readiness(fit)
  df <- .mfrm_slope_display(fit, readiness)
  review <- identical(.mfrm_joint_wald(fit, readiness), "review")
  # A finite optimizer value alone does not identify a family of slopes.
  shown <- is.finite(df$FamilyGM) & is.finite(df$Estimate) & df$Estimate > 0
  df$Estimate[!shown] <- NA_real_
  df$Elem <- factor(df$Level, levels = rev(unique(df$Level)))
  df$Low <- df$High <- NA_real_
  eligible <- shown & is.finite(df$ModelSE)
  if ((readiness$ready || review) && any(eligible)) {
    ci <- stats::confint(fit, component = "slopes")
    eligible <- eligible & is.finite(ci[, 1L]) & is.finite(ci[, 2L])
    df$Low[eligible] <- ci[eligible, 1L]
    df$High[eligible] <- ci[eligible, 2L]
  }
  bars <- is.finite(df$Low) & is.finite(df$High)
  notes <- .mfrm_slope_note(fit, readiness)
  if (!any(shown)) {
    p <- .mfrm_withheld_panel("Discrimination estimates withheld", df)
  } else {
    colour <- .mfrm_cvd_palette(1L, palette)
    refs <- unique(df[shown, c("Facet", "FamilyGM"), drop = FALSE])
    p <- ggplot2::ggplot(df, ggplot2::aes(x = .data$Estimate, y = .data$Elem)) +
      ggplot2::geom_vline(data = refs, ggplot2::aes(xintercept = .data$FamilyGM),
                          linetype = "dashed", colour = "#526171", linewidth = .5) +
      ggplot2::labs(x = "Discrimination (alpha)", y = NULL) +
      .mfrm_gg_theme(base_size) +
      ggplot2::theme(panel.grid.major.x = ggplot2::element_blank(),
                     panel.border = ggplot2::element_blank(),
                     axis.line.x = ggplot2::element_line(colour = "#475569"))
    if (any(bars)) {
      rows <- df[bars, , drop = FALSE]
      p <- p + ggplot2::geom_segment(data = rows,
        ggplot2::aes(x = .data$Low, xend = .data$High, yend = .data$Elem),
        colour = colour, linewidth = .7) +
        ggplot2::geom_point(data = rows, colour = colour, size = 2.8)
    }
    if (any(shown & !bars))
      p <- p + ggplot2::geom_point(data = df[shown & !bars, , drop = FALSE],
        colour = "#526171", shape = 1L, size = 2.8, stroke = .85)
    if (any(!shown))
      p <- p + ggplot2::geom_text(data = df[!shown, , drop = FALSE],
        x = stats::median(df$Estimate[shown]), label = "Withheld", colour = "#526171", size = 3)
    if (length(unique(df$Facet)) > 1L)
      p <- p + ggplot2::facet_wrap(~ Facet, scales = "free_y")
  }
  # Put the interpretation and any hold in the figure itself, including
  # static exports and widgets created without optional notes.
  fixed <- df$InferenceStatus %in% "fixed_by_design"
  visible <- c(
    if (any(shown)) "Compare slopes within each facet. The dashed line marks its geometric mean.",
    if (any(shown)) "The unit affects slope size. Larger slopes do not imply better ratings.",
    if (all(bars)) "Bars show 95% model intervals."
    else if (any(bars)) sprintf("95%% model intervals available for %d of %d slopes.", sum(bars), nrow(df))
    else if (!readiness$ready && length(readiness$reason_codes))
      paste0("Intervals unavailable (", paste(readiness$reason_codes, collapse = ", "), ").")
    else "Intervals unavailable.",
    if (any(shown & !bars)) "Open circles show estimates without intervals.",
    if (any(shown & fixed)) "Some slopes are fixed by design.",
    if (any(!shown)) "Estimates without a usable family reference are withheld.",
    if (review) "For review only. The scale is weakly identified (scale_weakly_identified).",
    if (any(bars)) "Interval coverage can be lower in sparse panels."
  )
  p <- p + ggplot2::labs(caption = paste(strwrap(visible, width = 76L), collapse = "\n")) +
    ggplot2::theme(plot.caption = ggplot2::element_text(hjust = 0, size = ggplot2::rel(.82),
                                                       colour = "#475569"),
                   plot.caption.position = "plot")
  attr(p, "mfrm_notes") <- unique(c(visible, notes))
  attr(p, "mfrm_visible_notes") <- visible
  p
}

.mfrm_qc_labels <- function(x) {
  wide <- nchar(x, type = "width") > 18L
  if (any(wide)) {
    id <- x[wide]
    x[wide] <- paste0(strtrim(id, 4L), "...", substring(id, nchar(id) - 4L))
    if (anyDuplicated(x)) x[wide] <- paste0("#", which(wide), " ", x[wide])
  }
  x
}

# Label categorical positions without changing the numerical scales for ability or Q-Q.
.mfrm_qc_panels <- function(strips, ticks) {
  force(ticks)
  facet <- ggplot2::facet_wrap(~ Panel, scales = "free", drop = FALSE, ncol = 2L,
                               labeller = ggplot2::as_labeller(strips))
  ggplot2::ggproto(NULL, facet,
    init_scales = function(layout, x_scale = NULL, y_scale = NULL, params) {
      scales <- ggplot2::FacetWrap$init_scales(layout, x_scale, y_scale, params)
      if (!is.null(x_scale) && inherits(x_scale$breaks, "waiver") &&
          inherits(x_scale$labels, "waiver")) {
        for (panel in names(ticks)) {
          i <- layout$SCALE_X[match(panel, layout$Panel)]
          if (is.na(i)) next
          labs <- .mfrm_qc_labels(ticks[[panel]])
          scales$x[[i]]$breaks <- seq_along(labs)
          scales$x[[i]]$labels <- labs
          scales$x[[i]]$guide <- ggplot2::guide_axis(
            angle = if (length(labs) > 4L || any(nchar(labs) > 8L)) 40 else 0,
            check.overlap = TRUE)
        }
      }
      scales
    })
}

.mfrm_gg_qc <- function(fit_obj, basis, palette = "viridis", base_size = 11) {
  fc <- .mfrm_on_fit_basis(fit_obj$facets, basis)
  fc <- fc[is.finite(fc$InfitMnSq), , drop = FALSE]
  pt <- .mfrm_on_fit_basis(.mfrm_checked_persons(fit_obj), basis)
  pt <- pt[is.finite(pt$Estimate) & is.finite(pt$OutfitMnSq), , drop = FALSE]
  st <- fit_obj$steps[is.finite(fit_obj$steps$Estimate), , drop = FALSE]
  z <- stats::residuals(fit_obj, type = "pearson")
  row <- which(is.finite(z))
  row <- row[order(z[row])]
  zr <- z[row]
  enc <- fit_obj$encoding
  input <- (enc$retained_rows %||% rep(NA_integer_, length(z)))[row]

  panels <- c("1. Facet Infit MnSq", "2. Person Outfit MnSq",
              "3. Step Thresholds (Logits)", "4. Residual Q-Q")
  lvls <- c("Within Reference", "Flagged")
  points <- function(panel, x, y, target, flag) {
    n <- length(y)
    data.frame(Panel = factor(rep(panels[panel], n), levels = panels),
               X = x, Y = y,
               Target = as.character(target)[seq_len(n)],
               Status = lvls[1L + flag], Person = rep(NA_character_, n),
               RetainedRow = rep(NA_integer_, n), InputRow = rep(NA_integer_, n))
  }
  d1 <- points(1L, seq_len(nrow(fc)), fc$InfitMnSq, paste(fc$Facet, fc$Level, sep = " / "),
               fc$InfitMnSq < 0.70 | fc$InfitMnSq > 1.30)
  d2 <- points(2L, pt$Estimate, pt$OutfitMnSq, pt$Person, pt$OutfitMnSq > 1.50)
  d2$Person <- as.character(pt$Person)
  # Never compare the last step of one scale with the first of the next.
  previous <- stats::ave(seq_len(nrow(st)), st$ScaleLevel,
                         FUN = function(i) c(NA_integer_, head(i, -1L)))
  transition <- st$Step
  if (nrow(st) && all(c("FromCategory", "ToCategory") %in% names(st)))
    transition <- paste(st$FromCategory, st$ToCategory, sep = " to ")
  d3 <- points(3L, seq_len(nrow(st)), st$Estimate,
               paste(st$ScaleLevel, transition, sep = " / "),
               !is.na(previous) & st$Estimate < st$Estimate[previous])
  pp <- (seq_along(zr) - 0.5) / max(1L, length(zr))
  d4 <- points(4L, stats::qnorm(pp), zr,
               ifelse(is.na(input), paste("Retained row", row), paste("Row", input)),
               .mfrm_residual_flags(zr))
  d4$RetainedRow <- row
  d4$InputRow <- input
  d4$Person <- as.character(enc$person_levels[enc$person0[row] + 1L])
  all_qc <- rbind(d1, d2, d3, d4)
  all_qc$Status <- factor(all_qc$Status, levels = lvls)

  # Keep the full labels in Target even when some tick labels must be skipped.
  facet_labels <- as.character(fc$Level)
  if (anyDuplicated(facet_labels)) facet_labels <- d1$Target
  step_labels <- if (length(unique(st$ScaleLevel)) > 1L)
    paste(st$ScaleLevel, sub(" to ", "-", transition, fixed = TRUE)) else transition
  ticks <- stats::setNames(list(facet_labels, step_labels), panels[c(1L, 3L)])
  mode <- if (basis == "posterior") "Posterior" else "Plug-in"
  rules <- c(paste(mode, "MnSq outside 0.70-1.30"), paste(mode, "MnSq > 1.50"),
             "Drop within scale", "|z| >= 2")
  counts <- table(all_qc$Panel, all_qc$Status)
  n <- rowSums(counts)
  n[3L] <- sum(!is.na(previous))
  summary <- ifelse(n, sprintf("%d of %d", counts[, 2L], n), "No data")
  if (!n[3L] && nrow(st)) summary[3L] <- "No comparable pairs"
  person_axis <- if (is.null(fit_obj[["direction"]])) "ability" else fit_obj$direction$construct
  titles <- c("Infit by facet level", sprintf("Person Outfit by %s (logits)", person_axis),
              "Step threshold (logits) by transition", "Pearson residual (z) by normal quantile")
  strips <- stats::setNames(paste0(titles, "\n", rules, "   |   ", summary), panels)

  limits <- data.frame(Panel = factor(panels[c(1, 1, 2, 4, 4)], levels = panels),
                       Limit = c(.70, 1.30, 1.50, -2, 2))
  diagonal <- data.frame(Panel = factor(panels[4L], levels = panels), A = 0, B = 1)
  paired <- !is.na(previous)
  links <- d3[paired, , drop = FALSE]
  links$PrevX <- d3$X[previous[paired]]
  links$PrevY <- d3$Y[previous[paired]]
  # Label the largest Outfit and the two tails without obscuring dense clusters.
  extreme <- rbind(d2[which.max(d2$Y), ], d4[which.min(d4$Y), ], d4[which.max(d4$Y), ])
  extreme <- unique(extreme[extreme$Status == "Flagged", , drop = FALSE])
  extreme$Label <- .mfrm_qc_labels(extreme$Target)
  extreme$Align <- ifelse(extreme$Y > 0, -.25, 1.25)
  cols <- stats::setNames(if (palette == "okabe_ito") .mfrm_cvd_palette(2L, palette)
                          else .mfrm_cvd_palette(5L, palette)[c(3, 1)], lvls)
  shapes <- stats::setNames(c(16L, 17L), lvls)
  labels <- c("Other points", "Review ratings and category use")

  p <- ggplot2::ggplot(all_qc, ggplot2::aes(x = .data$X, y = .data$Y)) + list(
    ggplot2::geom_hline(data = limits, ggplot2::aes(yintercept = .data$Limit),
                        colour = "#777777", linetype = "dashed", linewidth = .4),
    ggplot2::geom_abline(data = diagonal, ggplot2::aes(intercept = .data$A, slope = .data$B),
                         colour = "#808080", linewidth = .45),
    ggplot2::geom_segment(data = links, ggplot2::aes(xend = .data$PrevX, yend = .data$PrevY),
                          colour = "#808080", linewidth = .45),
    ggplot2::geom_point(ggplot2::aes(colour = .data$Status, shape = .data$Status),
                        size = 2.1, alpha = .88),
    ggplot2::geom_label(data = extreme,
                        ggplot2::aes(label = .data$Label, vjust = .data$Align),
                        hjust = "inward", size = base_size * .25,
                        label.padding = grid::unit(.04, "lines"),
                        linetype = 0, fill = "white"),
    .mfrm_qc_panels(strips, ticks),
    ggplot2::scale_colour_manual(values = cols, labels = labels, limits = lvls),
    ggplot2::scale_shape_manual(values = shapes, labels = labels, limits = lvls),
    ggplot2::scale_y_continuous(expand = ggplot2::expansion(mult = .27)),
    ggplot2::labs(colour = NULL, shape = NULL, x = NULL, y = NULL),
    .mfrm_gg_theme(base_size = base_size),
    ggplot2::theme(strip.background = ggplot2::element_blank(),
                   strip.text = ggplot2::element_text(size = ggplot2::rel(.83)),
                   panel.grid.major.x = ggplot2::element_blank(),
                   axis.text.x = ggplot2::element_text(size = ggplot2::rel(.73)))
  )
  attr(p, "mfrm_notes") <- c(
    sprintf("Fit basis (%s) applies to facet Infit and person Outfit. Screens are descriptive.", basis),
    sprintf("Finite Infit: %d of %d facet levels. Finite ability and Outfit: %d of %d persons.",
            nrow(fc), nrow(fit_obj$facets), nrow(pt), nrow(fit_obj$person)),
    "Check Target in the plot data for all flags. Verify the original scores before taking action."
  )
  p
}

.mfrm_apply_plot_notes <- function(p, show_notes = FALSE) {
  if (!isTRUE(show_notes)) return(p)
  if (inherits(p, "mfrm_plot_pages")) {
    for (i in seq_along(p)) p[[i]] <- .mfrm_apply_plot_notes(p[[i]], TRUE)
    return(p)
  }
  if (!inherits(p, "ggplot")) return(p)
  notes <- attr(p, "mfrm_notes", exact = TRUE)
  notes <- unique(trimws(as.character(notes[!is.na(notes) & nzchar(trimws(notes))])))
  notes <- setdiff(notes, c(p$labels$caption, attr(p, "mfrm_visible_notes", exact = TRUE)))
  if (!length(notes)) return(p)
  cap <- paste(vapply(notes, function(s) paste(strwrap(s, width = 95L), collapse = "\n"), character(1)),
               collapse = "\n")
  p + ggplot2::labs(caption = paste(c(p$labels$caption, cap), collapse = "\n")) +
    ggplot2::theme(plot.caption = ggplot2::element_text(hjust = 0, size = ggplot2::rel(0.82), colour = "#475569"))
}

#' Plot Many-Facet Rasch Models and Diagnostics with Color-Vision-Safe ggplot2
#'
#' Unified `ggplot2` visualization entry point for fitted MFRM models, G-Studies,
#' D-Studies, pairwise bias analyses, DFF screens, test information curves, and
#' rater drift trajectories. Where available, shapes and line types supplement colour.
#'
#' @param x A fitted `mfrm_fit`, `mfrm_gtheory`, `mfrm_bias`, `mfrm_dff`,
#'   `mfrm_information`, or `mfrm_drift` object.
#' @param per_page Optional number of DFF elements or facet locations per page.
#' @param page Optional page number, starting at one. Requires `per_page`.
#' @param ask Prompt between pages on interactive devices when printing.
#' @param level Optional element labels for DFF support, in display order.
#' @param type Use `"category_use"` for a rater-by-grade count grid.
#'   Set `facet` if the rater column cannot be inferred. A zero means allowed
#'   but unused. An x means unavailable under every assigned ladder.
#'   See [mfrm_analysis()] for an example with endpoint labels.
#'   For DFF, choose `"contrast"` or `"support"`. Other plot types include (`"wright"`, `"pathway"`, `"steps"`, `"persons"`, `"raters"`, etc.).
#'   For `"group_contrasts"` use the named `group_contrasts` request in
#'   [mfrm_group_contrasts()] with `view = "forest"`, `"support"` or `"sensitivity"`.
#'   For `"persons"` with cutoffs, check pending rings and `attr(p, "person_decisions")`.
#'   If calibration did not converge, all decisions remain pending and the
#'   pass-rate sensitivity plot is unavailable.
#'   For `"qc"`, inspect `Target` in the flagged rows of `p$data`.
#' @param palette DFF, paged plots, persons, slopes, QC and group comparisons default to viridis. Other plots use `"okabe_ito"` (default), `"viridis"`, or `"monochrome"`.
#' @param facet Optional facet name to filter `"pathway"` or `"raters"`.
#'   For rater diagnostics, category use and Wright map rater annotations,
#'   this choice must agree with the recorded scorer (`rating_records$rater`
#'   or a saved workflow role).
#' @param base_size Base font size in pts (default `11`).
#' @param ... For Wright maps choose `person_display` ("histogram", "dots", "density", or "stars"),
#'   `persons_per_star` (default 3 in star mode), `binwidth`, or `yardstick`
#'   (rows per logit or a list with lines and range). Bars extend left from zero.
#'   With `person_fill = "fair_average"` (default for standard `"histogram"` and `"dots"`;
#'   `"constant"` when `density_overlay`, `person_group`, `highlight_raters`, or
#'   `rater_display` is active), each histogram tile shows one person's
#'   Fair average. Only the person tiles use the colour scale. Facet and step markers always use dark neutral shapes without colour encoding. Pass `person_fill = "constant"` for solid bars. A supplied `reference_plan`
#'   applies to the colours and the ruler. With `person_display = "dots"`,
#'   exact abilities are shown against optional bands of rounded Fair average
#'   on the ruler's reference scale. These bands do not denote pass marks.
#'   The right-hand ruler is hidden when fill shows Fair averages and shown
#'   otherwise. Use `fair_average = TRUE` or `FALSE` to override this choice.
#'   Use `compact = TRUE` to show counts in place of individual element labels.
#'   Additional Wright map options: `density_overlay = TRUE` overlays a smooth
#'   density curve on a histogram; `person_group` splits examinees by group
#'   using either a single column name from the retained rating data or a vector
#'   named by person ID (unnamed vectors raise an error), with
#'   `group_layout = "overlay"` (default) or `"columns"`;
#'   `highlight_raters` highlights selected levels of the rater facet; and
#'   `rater_display` selects `"location"` (default), `"infit"`, `"outfit"`,
#'   `"precision"`, or `"dff"` (on a `tidymfrm` workflow with DFF diagnosis).
#'   Unrecognized Wright map arguments raise an error.
#'   In `type = "persons"`, `level` sets the nominal Real-SE interval level for ability.
#'   The ruler and bands share the pooled step-group mix or a supplied
#'   `reference_plan` as in [fair_average_table()]. See `attr(p, "mfrm_fair_average")` for displayed ticks.
#'   With `type = "cut_sensitivity"`, use `cut_grid` in rubric units.
#'   `min_obs_for_decision` defaults to two positive-weight ratings on
#'   a direct fit. A workflow inherits its diagnostic setting unless
#'   overridden. Check `attr(p, "cut_table")$DecisionEligible` for the denominator.
#' @param interactive Return a Plotly widget for a Wright map, category curves, slopes, rater/pathway or fit-sensitivity plot.
#' @param fit_statistic Mean-square statistic displayed on pathway and rater plots.
#'   Use `"both"` to display Infit and Outfit in separate panels.
#' @param show_notes Logical; if `TRUE`, displays `attr(p, "mfrm_notes")` as a caption or below a Plotly widget.
#' @return A ggplot or, with `interactive = TRUE`, a Plotly widget with interpretation notes in `attr(p, "mfrm_notes")`.
#' @export
plot.mfrm_fit <- function(x, type = c("wright", "pathway", "steps", "category_curves", "persons", "raters",
    "person_fit", "residual_qq", "slopes", "qc", "fit_sensitivity", "cut_sensitivity", "anchors",
    "group_contrasts", "category_use"),
    palette = c("okabe_ito", "viridis", "monochrome"), facet = NULL,
    base_size = 11, ..., fit_statistic = c("infit", "outfit", "both"), interactive = FALSE, show_notes = FALSE) {
    .mfrm_validate_fit(x)
    type <- match.arg(type)
    dots <- list(...)
    if (missing(palette) && type %in% c("group_contrasts", "qc", "persons", "slopes")) palette <- "viridis"
    if (missing(palette) && type == "wright" &&
        (isTRUE(dots$density_overlay) || !is.null(dots$person_group) ||
         !is.null(dots$rater_display) || !is.null(dots$highlight_raters))) palette <- "viridis"
    palette <- match.arg(palette)
    if (isTRUE(interactive)) {
        if (!type %in% .mfrm_interactive_types)
            stop("Interactive plots support: ", paste(.mfrm_interactive_types, collapse = ", "), ".", call. = FALSE)
        p <- if (missing(fit_statistic)) plot.mfrm_fit(x, type, palette, facet, base_size, ...) else
            plot.mfrm_fit(x, type, palette, facet, base_size, ..., fit_statistic = fit_statistic)
        return(.mfrm_plotly(p, type, show_notes = show_notes))
    }
    interval_ready <- TRUE
    plot_notes <- character()
    if (identical(type, "wright")) {
        p <- .mfrm_wright_view(x, palette, base_size, facet, dots)
        rater <- if (!is.null(dots$rater_display) || !is.null(dots$highlight_raters)) facet
        return(.mfrm_apply_plot_notes(.mfrm_orient_plot(p, x, type, rater), show_notes))
    }
    allowed_dots <- switch(
        type,
        pathway = ,
        raters = c("mnsq_range", "fit_method", "zstd_limit", "reference_bands"),
        fit_sensitivity = c("mnsq_range", "zstd_limit", "fit_method", "half_widths", "reference_bands"),
        cut_sensitivity = c("cut_scores", "cut_grid", "min_obs_for_decision"),
        steps = ,
        category_curves = "newdata",
        qc = "fit_method",
        persons = c("fit_method", "level", "cut_scores", "min_obs_for_decision"),
        anchors = c("displacement_band", "level"),
        group_contrasts = .mfrm_group_plot_args,
        character(0)
    )
    .mfrm_check_plot_dots(dots, allowed_dots, sprintf("plot(..., type = '%s')", type))
    if (type == "category_use") {
        p <- .mfrm_rubric_plot(x, facet, base_size)
        return(.mfrm_apply_plot_notes(.mfrm_orient_plot(p, x, type, facet), show_notes))
    }
    if (type == "group_contrasts") {
        p <- do.call(.mfrm_group_plot, c(list(fit = x, palette = palette, base_size = base_size), dots))
        return(.mfrm_apply_plot_notes(p, show_notes))
    }
    if (type %in% c("steps", "category_curves")) {
        if (!is.null(facet)) stop("For category curves supply contexts in newdata instead of facet.", call. = FALSE)
        if (.mfrm_failed_calibration(x, .mfrm_readiness(x)))
            stop("Category curves are unavailable after a failed calibration. Check convergence and refit.", call. = FALSE)
    }
    if (type %in% c("qc", "person_fit", "residual_qq") && .mfrm_failed_calibration(x, .mfrm_readiness(x)))
        return(.mfrm_withheld_panel("Diagnostics withheld.\nCalibration failed. Check convergence."))
    if (type %in% c("qc", "steps", "category_curves")) {
        x <- .mfrm_refresh_steps(x)
        held <- x$steps$Supported & !x$steps$Identified
        withheld_groups <- unique(x$steps$ScaleLevel[held])
        if (length(withheld_groups)) {
            plot_notes <- paste("Unidentified step thresholds withheld for",
                                    paste(withheld_groups, collapse = ", "))
        }
    }
    if (type %in% c("pathway", "raters", "persons")) {
        readiness <- .mfrm_readiness(x)
        interval_ready <- readiness$ready
        if (!interval_ready) {
            plot_notes <- paste0("Intervals unavailable: ", paste(readiness$reason_codes, collapse = ", "),
                ". Points are descriptive estimates requiring review.")
            for (component in c("person", "facets", "slopes")) {
                if (is.data.frame(x[[component]]))
                  for (se in intersect(c("ModelSE", "RealSE"), names(x[[component]]))) x[[component]][[se]] <- NA_real_
            }
        }
    }
    with_plot_notes <- function(p) {
        attr(p, "mfrm_notes") <- c(attr(p, "mfrm_notes", exact = TRUE), plot_notes)
        .mfrm_apply_plot_notes(.mfrm_orient_plot(p, x, type, if (type == "raters") facet),
                               show_notes = show_notes)
    }
    if (type %in% c("pathway", "raters")) {
        fc <- .mfrm_report_facet_locations(x)
        if ("MLEEstimate" %in% names(fc)) {
            fc$ModelSE <- fc$RealSE <- NA_real_
            if (interval_ready)
                plot_notes <- c(plot_notes, "Intervals unavailable: empirical_bayes_facet_shrinkage.")
        }
        if (identical(type, "raters")) {
            facet <- .mfrm_rater_name(x, facet, "facet")
            if (!length(facet) || any(!facet %in% fc$Facet))
                stop("Select `facet` from the fitted columns: ", paste(unique(fc$Facet), collapse = ", "), ".", call. = FALSE)
        }
        if (!is.null(facet))
            fc <- fc[fc$Facet %in% facet, , drop = FALSE]
        view <- .mfrm_pathway_locations(x, fc, readiness)
        p <- .mfrm_gg_pathway(
            view$rows,
            mnsq_range = dots$mnsq_range %||% c(0.70, 1.30),
            palette = palette,
            base_size = base_size,
            fit_statistic = match.arg(fit_statistic),
            fit_method = dots$fit_method %||% "auto",
            zstd_limit = dots$zstd_limit,
            reference_bands = dots$reference_bands,
            method_label = x$method, ready = interval_ready
        )
        return(with_plot_notes(.mfrm_pathway_notice(p, view$note)))
    }
    if (identical(type, "fit_sensitivity")) {
        fc <- x$facets
        if (!is.null(facet))
            fc <- fc[fc$Facet %in% facet, , drop = FALSE]
        fs_arg <- if (!missing(fit_statistic)) fit_statistic[1L]
        return(with_plot_notes(.mfrm_gg_fit_sensitivity(
            fc,
            mnsq_range = dots$mnsq_range,
            zstd_limit = dots$zstd_limit,
            fit_statistic = fs_arg,
            fit_method = dots$fit_method %||% "auto",
            half_widths = dots$half_widths, reference_bands = dots$reference_bands,
            readiness = .mfrm_readiness(x),
            palette = palette,
            base_size = base_size,
            method_label = x$method
        )))
    }
    if (identical(type, "cut_sensitivity")) {
        return(with_plot_notes(.mfrm_gg_cut_sensitivity(
            x,
            cut_scores = dots$cut_scores,
            cut_grid = dots$cut_grid,
            min_obs_for_decision = dots[["min_obs_for_decision"]] %||% 2L,
            palette = palette,
            base_size = base_size
        )))
    }
    if (identical(type, "anchors")) {
        disp <- .mfrm_displacement_report(x)
        if (is.null(disp) || !nrow(disp)) {
            stop("No anchored facet elements found in this fit. Supply `anchors` to fit_mfrm() before calling plot(fit, type = 'anchors').",
                 call. = FALSE)
        }
        if (!is.null(facet)) {
            disp <- disp[disp$Facet %in% facet, , drop = FALSE]
            if (!nrow(disp)) {
                stop("No anchored elements found for the requested `facet`.", call. = FALSE)
            }
        }
        return(with_plot_notes(.mfrm_gg_anchors(
            disp,
            displacement_band = dots$displacement_band %||% 0.50,
            level = dots$level %||% 0.95,
            palette = palette,
            base_size = base_size
        )))
    }
    if (type %in% c("steps", "category_curves")) {
        if (!is.null(x$encoding$step_design) && is.null(dots$newdata))
            dots$newdata <- x$encoding$step_design$cells
        if (!is.null(dots$newdata)) return(with_plot_notes(.mfrm_plot_context_curves(x, dots$newdata, palette, base_size)))
        owners <- x$encoding$step_owners
        keep <- !owners %in% withheld_groups
        # A supported ladder alone cannot establish its discrimination.
        slopes <- .mfrm_slope_display(x)
        if (NROW(slopes)) {
            missing <- slopes$Facet %in% x$encoding$step_facet & !is.finite(slopes$Estimate)
            if (any(missing)) {
                keep <- keep & !owners %in% slopes$Level[missing]
                plot_notes <- c(plot_notes, paste("Unidentified discrimination withheld for",
                                                  paste(slopes$Level[missing], collapse = ", ")))
            }
        }
        if (!any(keep)) {
            empty <- data.frame(ThetaIdx = integer(), CatIdx = integer(), ScaleGroup = character(),
                                LinearMeasure = numeric(), Category = character(), Probability = numeric())
            # A held curve has no data layers, even when notes are hidden.
            p <- ggplot2::ggplot(empty) + ggplot2::theme_void(base_size = base_size) +
                ggplot2::labs(caption = "Category curves withheld. Check step and discrimination identification.")
            return(with_plot_notes(p))
        }
        p <- .mfrm_gg_ccc(x$step_cumulative[keep, , drop = FALSE],
            x$steps[x$steps$ScaleLevel %in% owners[keep], , drop = FALSE], x$rating_min,
            x$encoding$step_cat_min[keep], x$encoding$step_cat_max[keep],
            rating_levels = x$rating_levels, slopes_df = slopes, step_facet = x$encoding$step_facet, slope_formula = x$encoding$slope_formula %||%
                0L, palette = palette, base_size = base_size)
        return(with_plot_notes(p))
    }
    if (identical(type, "person_fit")) {
        return(with_plot_notes(.mfrm_gg_person_fit(x, palette = palette, base_size = base_size)))
    }
    if (identical(type, "residual_qq")) {
        return(with_plot_notes(.mfrm_gg_residual_qq(x, palette = palette, base_size = base_size)))
    }
    if (identical(type, "slopes")) {
        return(with_plot_notes(.mfrm_gg_slopes(x, palette = palette, base_size = base_size)))
    }
    fm <- .mfrm_resolve_fit_method(x$facets, x$method, dots$fit_method %||% "auto")
    if (identical(type, "qc")) {
        return(with_plot_notes(.mfrm_gg_qc(x, fm, palette = palette, base_size = base_size)))
    }
    level <- dots$level %||% .95
    .mfrm_validate_interval_level(level)
    cuts <- .mfrm_plot_cut_scores(dots$cut_scores)
    minimum <- .tidymfrm_min_obs_for_decision(dots[["min_obs_for_decision"]] %||% 2L)
    failed <- .mfrm_failed_calibration(x, readiness)
    if (failed || all(.mfrm_person_quadrature_blocked(x))) {
        notice <- paste0(if (!failed) "Person EAP precision unverified." else
                         if (isTRUE(x$converged)) "Calibration failed." else "Calibration did not converge.",
                         "\nFair scores and fit flags withheld.",
                         if (length(cuts)) "\nAll decisions pending.")
        rows <- data.frame(Person = x$person$Person, FairM = NA_real_, Low = NA_real_, High = NA_real_,
                           Pending = TRUE, DecisionSummary = notice)
        p <- .mfrm_withheld_panel(notice, rows)
        if (length(cuts)) {
            dec <- .tidymfrm_cut_decisions(x, cuts, readiness, minimum, by_person = TRUE)
            decisions <- attr(dec, "person_decisions", exact = TRUE)
            attr(dec, "person_decisions") <- NULL
            decisions$Plotted <- FALSE
            attr(p, "cut_table") <- as.data.frame(dec)
            attr(p, "person_decisions") <- decisions
        }
        return(with_plot_notes(p))
    }
    pt <- .mfrm_fit_display(.mfrm_fair_person_output(x, readiness = readiness), fm)
    keep <- is.finite(pt$Estimate) & is.finite(pt$FairM)
    pt <- pt[keep, , drop = FALSE]
    if (!nrow(pt))
        stop("No finite person measures with usable Fair averages. Check the calibration and rating design.", call. = FALSE)
    ci <- if (interval_ready)
        stats::confint(x, component = "person", se_type = "real", level = level)[keep, , drop = FALSE]
    else matrix(NA_real_, nrow(pt), 2L)
    pt$Low <- ci[, 1L]
    pt$High <- ci[, 2L]
    missing_se <- !is.finite(pt$Low) | !is.finite(pt$High)
    bands <- c("Infit MnSq <= 1.30", "Infit MnSq > 1.30")
    missing_infit <- !is.finite(pt$InfitMnSq)
    if (any(missing_infit)) bands <- c(bands, "Infit unavailable")
    pt$Band <- factor(ifelse(missing_infit, "Infit unavailable",
                             ifelse(pt$InfitMnSq > 1.30, bands[2L], bands[1L])), levels = bands)
    if (length(cuts)) {
        dec <- .tidymfrm_cut_decisions(x, cuts, readiness, minimum, by_person = TRUE)
        decisions <- attr(dec, "person_decisions", exact = TRUE)
        attr(dec, "person_decisions") <- NULL
        decisions$Plotted <- rep(keep, nrow(dec))
        # A ring marks a person pending at one or more of the displayed cuts.
        pt$Pending <- pt$Person %in% decisions$Person[decisions$Decision == "Pending"]
        if (nrow(dec) <= 3L) {
            counts <- ifelse(dec$DecisionEligible > 0L,
                             sprintf("%d/%d pass", dec$PassCount, dec$DecisionEligible),
                             "no eligible persons")
            cut_labels <- sprintf("Cut %s   %s   %d pending", as.character(dec$CutFairM), counts, dec$PendingCount)
            if (isTRUE(x$converged) && any(pt$Pending)) {
                span <- diff(range(.mfrm_rating_values(x$encoding)))
                above <- vapply(dec$CutFairM, function(cut) {
                    pending <- decisions$Decision == "Pending" & decisions$CutFairM == cut
                    sum(pt$Person %in% decisions$Person[pending] &
                        .mfrm_cut_pass(pt$FairM, cut, span, lower = .mfrm_lower_pass(x)), na.rm = TRUE)
                }, integer(1))
                cut_labels <- sprintf(if (.mfrm_lower_pass(x)) "%s (%d at/below)" else "%s (%d at/above)", cut_labels, above)
            }
        } else {
            # Keep the plot visible in a dashboard even with a dense cutoff grid.
            cut_labels <- sprintf("%d cutoffs   %s eligible   %s pending", nrow(dec),
                                  .tidymfrm_cut_count(dec$DecisionEligible),
                                  .tidymfrm_cut_count(dec$PendingCount))
        }
        if (nrow(dec) == 1L) {
            scale <- if (is.finite(dec$CutLogit))
                sprintf("Dotted line at %.4f logits", dec$CutLogit) else "No common finite logit cut"
            screen <- if (!dec$Available_ModelSE) "Model screen unavailable" else
                sprintf("90%% model screen   %d/%d near cut", dec$Borderline90_ModelSE, dec$Available_ModelSE)
            cut_labels <- c(cut_labels, scale, screen)
        }
        pt$DecisionSummary <- paste(c(
            sprintf("%d/%d plotted   Minimum %d %s%s", nrow(pt), length(keep), minimum,
                    if (minimum == 1L) "rating" else "ratings", if (any(pt$Pending)) "   Ring = pending" else ""),
            cut_labels,
            switch(dec$PersonIntervalStatus[1L], review = "Verify records before using intervals",
                   conditional = "Intervals conditional on stated records",
                   withheld = "Person intervals withheld", "Scoring records not assessed"),
            if (any(!missing_se) && nrow(dec) == 1L) "Bar overlap does not define the screen"
        ), collapse = "\n")
    }
    # Avoid the pale end of viridis for thin intervals on a white panel.
    ncols <- if (palette == "viridis") 2L * length(bands) - 1L else length(bands)
    cols <- stats::setNames(.mfrm_cvd_palette(ncols, palette)[seq_along(bands)], bands)
    p <- ggplot2::ggplot(pt, ggplot2::aes(x = .data$Estimate, y = .data$FairM, colour = .data$Band)) + list(
        ggplot2::geom_errorbar(ggplot2::aes(xmin = .data$Low, xmax = .data$High, linetype = .data$Band),
                               orientation = "y", width = 0, alpha = 0.65, linewidth = 0.45, na.rm = TRUE),
        ggplot2::geom_point(ggplot2::aes(shape = .data$Band), size = 2.3),
        ggplot2::scale_colour_manual(values = cols, drop = FALSE),
        ggplot2::scale_shape_manual(values = c(16L, 17L, 4L), drop = FALSE),
        ggplot2::scale_linetype_manual(values = c("solid", "dashed", "dotted"), drop = FALSE),
        ggplot2::labs(colour = "Person Fit", shape = "Person Fit", linetype = "Person Fit",
                      x = if (all(missing_se)) "Person Measure (Logits)" else
                        paste0("Person Measure (Logits, ", format(100 * level, trim = TRUE), "% Real-SE interval)"),
                      y = "Fair Average Score Fair(M)"),
        .mfrm_gg_theme(base_size = base_size)
    )
    if (length(cuts)) {
        p <- p + ggplot2::geom_hline(
            yintercept = cuts,
            linetype = "dashed", colour = "#555555", linewidth = 0.45
        ) + ggplot2::facet_wrap(~ DecisionSummary)
        if (nrow(dec) == 1L && is.finite(dec$CutLogit))
            p <- p + ggplot2::geom_vline(xintercept = dec$CutLogit,
                                         linetype = "dotted", colour = "#333333", linewidth = 0.45)
        if (any(pt$Pending))
            p <- p + ggplot2::geom_point(data = pt[pt$Pending, , drop = FALSE],
                                         shape = 1, size = 4.6, stroke = 0.7, colour = "#222222")
        attr(p, "cut_table") <- as.data.frame(dec)
        attr(p, "person_decisions") <- decisions
    }
    attr(p, "mfrm_notes") <- c(
        sprintf("Finite person measure and Fair(M) pairs plotted for %d of %d persons.", nrow(pt), length(keep)),
        .mfrm_person_hold_note(x),
        if (length(cuts)) c(
            sprintf("Minimum positive-weight rating count per person: %d. Decision totals include people without plotted coordinates.", minimum),
            if (any(pt$Pending)) "Rings mark pending decisions and may overlap. Pending cases are excluded from the pass rate.",
            if (isTRUE(x$converged) && any(pt$Pending) && nrow(dec) <= 3L) if (.mfrm_lower_pass(x)) "The count in parentheses includes plotted pending cases at or below that line." else "The count in parentheses includes plotted pending cases resolved at or above that line.",
            if (nrow(dec) > 3L) "Check the cut_table attribute for counts at each cutoff.",
            .tidymfrm_cut_note(dec, x)
        ),
        sprintf("Person Infit (%s) determines colour, point shape and interval linetype. Real SE uses plug-in Infit.", fm),
        if (any(!missing_se)) "Horizontal intervals use a normal approximation with Real SE on the ability scale. They do not quantify uncertainty in the Fair average.",
        if (any(missing_infit)) sprintf("Infit unavailable for %d of %d plotted persons.", sum(missing_infit), nrow(pt)),
        if (any(missing_se)) sprintf("Real-SE intervals unavailable for %d of %d plotted persons.", sum(missing_se), nrow(pt))
    )
    with_plot_notes(p)
}

#' @rdname plot.mfrm_fit
#' @export
plot.mfrm_diagnostics <- function(x,
                                  facet = NULL,
                                  palette = c("okabe_ito", "viridis", "monochrome"),
                                  base_size = 11,
                                  ..., type = c("pathway", "residual_pca", "fit_sensitivity"), show_notes = FALSE) {
  palette <- match.arg(palette)
  type <- match.arg(type)
  dots <- list(...)
  if (type == "residual_pca") {
    .mfrm_check_plot_dots(dots, character(), "plot(..., type = 'residual_pca')")
    if (length(facet) > 1L) stop("Choose one facet for the residual PCA plot.", call. = FALSE)
    result <- if (is.null(facet)) x$residual_pca_overall else x$residual_pca_by_facet[[facet]]
    if (is.null(result)) stop("Request residual PCA in diagnose_mfrm() for the plotted grouping.", call. = FALSE)
    if (!is.null(result$error)) stop(result$error, call. = FALSE)
    loadings <- as.matrix(result$pca$loadings)
    d <- data.frame(Level = rownames(loadings), Loading = loadings[, 1L])
    if (!is.null(result$pca$contribution)) d$Contribution <- result$pca$contribution[, 1L]
    d$Level <- stats::reorder(d$Level, d$Loading)
    p <- ggplot2::ggplot(d, ggplot2::aes(x = .data$Loading, y = .data$Level)) + list(
      ggplot2::geom_vline(xintercept = 0, color = "grey65"),
      ggplot2::geom_point(shape = 16, color = .mfrm_cvd_palette(1L, palette), size = 2.8),
      ggplot2::labs(x = "Loading on first residual contrast", y = facet),
      .mfrm_gg_theme(base_size = base_size)
    )
    readiness <- .mfrm_readiness(x$fit)
    review <- NULL
    if (!isTRUE(readiness$ready)) {
      review <- paste("Fit requires review:", paste(readiness$reason_codes, collapse = ", "))
      message(review)
    }
    eigenvalue <- sprintf("First contrast eigenvalue: %.3f.", result$pca$values[1L])
    ref <- .mfrm_reference_check(x$pca_reference$summary)
    if (NROW(ref)) {
      row <- ref[ref$Facet == (facet %||% ""), , drop = FALSE]
      if (nrow(row) == 1L && is.finite(row$Upper95)) {
        eigenvalue <- sprintf(
          "First contrast eigenvalue: %.3f. 95%% reference limit: %.3f (%d/%d usable refits).",
          row$Eigenvalue, row$Upper95, row$Usable, row$Attempted)
      } else if (nrow(row) == 1L) {
        eigenvalue <- sprintf("%s Reference limit withheld (%d/%d usable refits). %s",
                              eigenvalue, row$Usable, row$Attempted, row$Reason)
      }
    }
    overlap <- crossprod(is.finite(as.matrix(result$residual_matrix)) * 1L)
    attr(p, "mfrm_notes") <- c(
      review, eigenvalue,
      sprintf("Pairwise shared persons: %d\u2013%d.",
              min(overlap[upper.tri(overlap)]), max(overlap[upper.tri(overlap)])),
      "Exploratory PCA of averaged standardized residuals. Contrast signs are arbitrary.",
      result$warning
    )
    return(.mfrm_apply_plot_notes(p, show_notes = show_notes))
  }
  allowed <- c("mnsq_range", "fit_statistic", "fit_method", "zstd_limit", "reference_bands",
               if (type == "fit_sensitivity") "half_widths")
  .mfrm_check_plot_dots(dots, allowed, "plot.mfrm_diagnostics()")
  readiness <- .mfrm_readiness(x$fit)
  ms <- as.data.frame(x$measures)
  if ("Infit" %in% names(ms) && !"InfitMnSq" %in% names(ms)) ms$InfitMnSq <- ms$Infit
  if ("Outfit" %in% names(ms) && !"OutfitMnSq" %in% names(ms)) ms$OutfitMnSq <- ms$Outfit
  if ("PostInfit" %in% names(ms) && !"PostInfitMnSq" %in% names(ms)) ms$PostInfitMnSq <- ms$PostInfit
  if ("PostOutfit" %in% names(ms) && !"PostOutfitMnSq" %in% names(ms)) ms$PostOutfitMnSq <- ms$PostOutfit
  ms <- ms[ms$Facet != .mfrm_screen_person_key(x$fit$encoding, ms), , drop = FALSE]
  if (!is.null(facet)) ms <- ms[ms$Facet %in% facet, , drop = FALSE]
  if (identical(type, "fit_sensitivity")) {
    return(.mfrm_apply_plot_notes(.mfrm_gg_fit_sensitivity(
      ms,
      mnsq_range = dots$mnsq_range %||% x$mnsq_range,
      zstd_limit = dots$zstd_limit,
      fit_statistic = dots$fit_statistic,
      fit_method = dots$fit_method %||% .mfrm_saved_fit_basis(x),
      half_widths = dots$half_widths, reference_bands = dots$reference_bands,
      readiness = readiness,
      palette = palette,
      base_size = base_size,
      method_label = x$fit$method
    ), show_notes = show_notes))
  }
  eb_shrunk <- "MLEEstimate" %in% names(x$fit$facets)
  if (!readiness$ready || eb_shrunk) ms$ModelSE <- ms$RealSE <- NA_real_
  view <- .mfrm_pathway_locations(x$fit, ms, readiness)
  p <- .mfrm_gg_pathway(
    view$rows,
    mnsq_range = dots$mnsq_range %||% x$mnsq_range %||% c(0.70, 1.30),
    palette = palette,
    base_size = base_size,
    fit_statistic = dots$fit_statistic %||% "infit",
    fit_method = dots$fit_method %||% .mfrm_saved_fit_basis(x),
    zstd_limit = dots$zstd_limit,
    reference_bands = dots$reference_bands,
    method_label = x$fit$method, ready = readiness$ready
  )
  if (!readiness$ready) attr(p, "mfrm_notes") <- c(attr(p, "mfrm_notes", exact = TRUE),
    paste("Intervals unavailable:", paste(readiness$reason_codes, collapse = "; ")))
  else if (eb_shrunk) attr(p, "mfrm_notes") <- c(attr(p, "mfrm_notes", exact = TRUE),
    "Intervals unavailable: empirical_bayes_facet_shrinkage.")
  p <- .mfrm_pathway_notice(p, view$note)
  .mfrm_apply_plot_notes(.mfrm_orient_plot(p, x$fit, type), show_notes = show_notes)
}

# Keep the facet name in the legend title. Repeating it for every count
# can push the last count off the device even with just three curves.
.mfrm_dstudy_legend <- function(cols, shapes, facet) {
  key <- if (is.null(facet)) "none" else ggplot2::guide_legend(ncol = min(5L, length(cols)))
  labels <- if (is.null(facet)) names(cols) else substring(names(cols), nchar(facet) + 4L)
  list(ggplot2::scale_colour_manual(values = cols, labels = labels, guide = key),
       ggplot2::scale_shape_manual(values = shapes, labels = labels, guide = key),
       ggplot2::theme(legend.box = "vertical", legend.margin = ggplot2::margin(),
                      legend.spacing = grid::unit(2, "pt")))
}

.mfrm_gstudy_plot_henderson <- function(x, palette, base_size) {
  x <- .mfrm_refresh_gstudy(x)
  vc <- x$variance_components
  vc$CompOrder <- factor(vc$Component, levels = rev(vc$Component))
  vc$Role <- factor(ifelse(vc$ContainsPerson, "Universe / Relative", "Facet Main / Absolute"),
                    levels = c("Universe / Relative", "Facet Main / Absolute"))
  cols <- stats::setNames(.mfrm_cvd_palette(2L, palette), levels(vc$Role))
  p <- ggplot2::ggplot(vc, ggplot2::aes(x = .data$PercentVariance, y = .data$CompOrder)) + list(
    ggplot2::geom_segment(
      ggplot2::aes(x = 0, xend = .data$PercentVariance, y = .data$CompOrder, yend = .data$CompOrder,
                   colour = .data$Role, linetype = .data$Role),
      linewidth = 0.8
    ),
    ggplot2::geom_point(ggplot2::aes(colour = .data$Role, shape = .data$Role), size = 3.0),
    ggplot2::scale_colour_manual(values = cols, drop = FALSE),
    ggplot2::scale_shape_manual(values = c(16L, 17L), drop = FALSE),
    ggplot2::scale_linetype_manual(values = c("solid", "dashed"), drop = FALSE),
    ggplot2::labs(colour = "Variance Role", shape = "Variance Role", linetype = "Variance Role",
                  x = "Percentage of Total Variance (%)", y = NULL),
    .mfrm_gg_theme(base_size = base_size)
  )
  attr(p, "mfrm_notes") <- paste0("G-Study variance components estimated via ", x$method, ".")
  p
}

#' @rdname plot.mfrm_fit
#' @export
plot.mfrm_bias <- function(x,
                           type = c("forest", "pairwise"),
                           top_n = 20L,
                           palette = c("okabe_ito", "viridis", "monochrome"),
                           base_size = 11,
                           ..., show_notes = FALSE) {
  rlang::check_dots_empty()
  type <- match.arg(type)
  palette <- match.arg(palette)
  pairwise <- identical(type, "pairwise")
  tb <- if (pairwise) x$pairwise else x$table
  estimates <- if (pairwise) tb$Contrast else tb$BiasSize %||% tb$Estimate %||% tb$Bias
  omitted <- !is.finite(estimates)
  omitted_note <- if (any(omitted)) {
    reason <- unique(tb$InferenceReason[omitted])
    paste0("Rows without a finite estimate: ", sum(omitted),
           if (length(reason)) paste0(" (", paste(reason, collapse = "; "), ")"), ".")
  }
  if (!NROW(tb) || all(omitted)) {
    what <- if (pairwise) "pairwise contrasts" else "bias cells"
    label <- if (NROW(tb)) paste("No estimable", what) else paste("No", what, "available")
    message(paste(c(label, omitted_note), collapse = ". "))
    p <- ggplot2::ggplot() + ggplot2::theme_void()
    attr(p, "mfrm_notes") <- c(label, omitted_note, x$sign_note)
    return(.mfrm_apply_plot_notes(p, show_notes = show_notes))
  }
  joint <- identical(x$method, "joint")
  tb$Est <- estimates
  if (pairwise) {
    tb$SE <- tb$ContrastSE
    target <- tb$TargetFacet
    tb$Label <- paste0(target, " ", tb$TargetLevel, " (", tb$ContextFacet, " ", tb$Context1, " - ", tb$Context2, ")")
    axis <- "Context 1 minus context 2 (logits), unadjusted 95% Welch t interval"
  } else {
    tb$SE <- tb$BiasSE %||% tb$ModelSE %||% tb$SE
    target <- tb$FacetA
    tb$Label <- paste0(target, " ", tb$LevelA, " x ", tb$FacetB, " ", tb$LevelB)
    axis <- if (joint) "Interaction (logits), unadjusted 95% Wald interval" else
      "Local bias (logits), unadjusted 95% cell t interval"
  }
  if (!is.null(tb$PositiveDirection)) {
    tb$Direction <- paste0(target, ": positive = ", tolower(tb$PositiveDirection))
  }
  tb <- tb[!omitted, , drop = FALSE]
  tb <- utils::head(tb[order(-abs(tb$Est / tb$SE)), , drop = FALSE], as.integer(top_n))
  if (any(tb$CrossedExpected %in% TRUE)) {
    mark <- tb$CrossedExpected %in% TRUE
    tb$Label[mark] <- paste0(tb$Label[mark], " [check correction]")
  }
  tb$Label <- factor(tb$Label, levels = rev(unique(tb$Label)))
  if (!pairwise) tb$Cell <- tb$Label
  margin <- if (joint) stats::qnorm(0.975) * tb$SE else .mfrm_local_margin95(tb$SE, tb$df)
  tb$Low <- tb$Est - margin
  tb$High <- tb$Est + margin
  pv <- tb$pAdj %||% tb$pValue
  adjustment <- if (is.null(tb$pAdj) || identical(x$p_adjust, "none")) "Unadjusted p" else
    if (is.null(x$p_adjust)) "Reported pAdj" else paste(switch(x$p_adjust, holm = "Holm",
      bonferroni = "Bonferroni", x$p_adjust), "adjusted p")
  flagged <- paste(adjustment, "< .05")
  tb$Status <- factor(ifelse(is.na(pv), "Unavailable", ifelse(pv < 0.05, flagged, "Not Flagged")),
                      levels = c("Not Flagged", flagged, "Unavailable"))
  cols <- stats::setNames(.mfrm_cvd_palette(3L, palette), levels(tb$Status))
  reasons <- unique(tb$InferenceReason[!is.na(tb$InferenceReason) & nzchar(tb$InferenceReason)])
  if (!joint && any(!is.finite(tb$df) | tb$df <= 0))
    reasons <- c(reasons, "A t interval requires positive degrees of freedom.")
  reasons <- c(omitted_note, .mfrm_adjustment_note(tb), reasons)
  if (length(reasons)) message(paste(reasons, collapse = "\n"))
  p <- ggplot2::ggplot(tb, ggplot2::aes(x = .data$Est, y = .data$Label)) + list(
    ggplot2::geom_vline(xintercept = 0, linetype = "dotted", colour = "#666666"),
    ggplot2::geom_errorbar(
      ggplot2::aes(xmin = .data$Low, xmax = .data$High, colour = .data$Status, linetype = .data$Status),
      orientation = "y", width = 0.0, linewidth = 0.6, na.rm = TRUE
    ),
    ggplot2::geom_point(ggplot2::aes(colour = .data$Status, shape = .data$Status), size = 2.8),
    ggplot2::scale_colour_manual(values = cols, drop = FALSE),
    ggplot2::scale_shape_manual(values = c(16L, 17L, 4L), drop = FALSE),
    ggplot2::scale_linetype_manual(values = c("solid", "dashed", "dotted"), drop = FALSE),
    ggplot2::labs(colour = "Screening", shape = "Screening", linetype = "Screening",
                  x = axis, y = NULL),
    .mfrm_gg_theme(base_size = base_size)
  )
  attr(p, "mfrm_notes") <- unique(c(tb$Direction, if (pairwise) x$test_label %||% x$df_method,
                                     x$sign_note, reasons, .mfrm_bias_screen_note(x)))
  .mfrm_apply_plot_notes(p, show_notes = show_notes)
}

# Split the plotted rows after ordering and scale selection. Index zero
# denotes context (variance components) repeated on every page.
.mfrm_plot_pages <- function(p, index, per_page, page, ask, total = max(index), unit = "Levels") {
  if (!isTRUE(ask) && !isFALSE(ask))
    stop("Use TRUE or FALSE for ask.", call. = FALSE)
  if (!length(index)) stop("No levels available to plot.", call. = FALSE)
  n <- max(index)
  if (is.null(per_page)) {
    if (!is.null(page)) stop("Specify per_page when selecting a page.", call. = FALSE)
    if (n < total) p <- p + ggplot2::labs(caption = sprintf("Showing %d of %d levels", n, total))
    return(p)
  }
  size <- .mfrm_validate_count(per_page, "per_page")
  count <- ceiling(n / size)
  if (!is.null(page)) {
    page <- .mfrm_validate_count(page, "page")
    if (page > count) stop("Choose a page between 1 and ", count, ".", call. = FALSE)
  }
  shared <- which(index == 0L)
  rows <- which(index > 0L)
  blocks <- split(rows, ceiling(index[rows] / size))
  plots <- lapply(page %||% seq_len(count), function(i) {
    label <- sprintf("Page %d of %d    |    %s %d-%d of %d", i, count, unit,
                     1 + (i - 1) * size, min(n, i * size), n)
    if (n < total) label <- sprintf("%s selected (%d total)", label, total)
    out <- p + ggplot2::labs(caption = label)
    out$data <- p$data[c(shared, blocks[[i]]), , drop = FALSE]
    out
  })
  if (length(plots) == 1L) return(plots[[1L]])
  structure(plots, class = "mfrm_plot_pages", ask = ask)
}

#' @export
print.mfrm_plot_pages <- function(x, ...) {
  # Ask only between pages, using the device active at print time.
  previous <- grDevices::devAskNewPage(FALSE)
  device <- grDevices::dev.cur()
  on.exit({
    active <- grDevices::dev.cur()
    devices <- grDevices::dev.list()
    if (identical(devices[match(device, devices)], device)) {
      if (!identical(active, device)) grDevices::dev.set(device)
      grDevices::devAskNewPage(previous)
      if (!identical(active, device)) grDevices::dev.set(active)
    }
  })
  wait <- isTRUE(attr(x, "ask", exact = TRUE)) && grDevices::dev.interactive() &&
    !isTRUE(getOption("knitr.in.progress"))
  for (i in seq_along(x)) {
    if (!identical(grDevices::dev.cur(), device)) break
    if (i == 2L && wait) grDevices::devAskNewPage(TRUE)
    print(x[[i]], ...)
  }
  invisible(x)
}


# All elements, including exclusions, are available without retaining the input rows.
.mfrm_plot_dff_support <- function(support, palette, base_size, top_n = 25L, level = NULL,
                                   per_page = NULL, page = NULL, ask = TRUE) {
  s <- .mfrm_require_dff_support(support)
  elements <- unique(s$Level)
  total <- length(elements)
  if (!is.null(level)) {
    if (!length(level) || !all(level %in% elements))
      stop("Choose level from the saved DFF elements.", call. = FALSE)
    elements <- unique(as.character(level))
  }
  n <- if (!is.null(per_page) && missing(top_n)) total else .mfrm_validate_count(top_n, "top_n")
  s <- s[order(match(s$Level, elements), na.last = NA), , drop = FALSE]
  s <- s[s$Level %in% utils::head(elements, n), , drop = FALSE]
  labels <- paste(s$Level, s$Group, sep = " / ")
  labels[s$CountStatus == "below_min_obs"] <- paste0(labels[s$CountStatus == "below_min_obs"], " [below min]")
  labels[s$CountStatus == "no_ratings"] <- paste0(labels[s$CountStatus == "no_ratings"], " [no ratings]")
  scores <- grep("^Score_", names(s), value = TRUE)
  fields <- c("GroupPersons", "Persons", "SharedPersons", "Ratings", scores)
  axis <- c("Group N", "Persons", "Shared", "Ratings", sub("_", " ", scores))
  # Use numeric row positions so slashes or duplicated display labels cannot merge rows.
  cells <- s[rep(seq_len(nrow(s)), times = length(fields)), setdiff(names(s), scores), drop = FALSE]
  cells$Row <- rep(rev(seq_len(nrow(s))), times = length(fields))
  cells$Metric <- factor(rep(axis, each = nrow(s)), levels = axis)
  cells$Count <- as.vector(as.matrix(s[fields]))
  cells$Frequency <- ifelse(cells$Metric %in% axis[1:4], NA_integer_, cells$Count)
  upper <- max(1L, cells$Frequency, na.rm = TRUE)
  cells$Ink <- ifelse(!is.na(cells$Frequency) & cells$Frequency < 0.46 * upper, "white", "#111111")
  fill <- if (palette == "viridis") {
    ggplot2::scale_fill_viridis_c(limits = c(0, upper), na.value = "#F2F2F2", guide = "none")
  } else {
    low <- if (palette == "monochrome") "#222222" else "#004879"
    ggplot2::scale_fill_gradient(low = low, high = "#F5F5F5", limits = c(0, upper),
                                 na.value = "#F2F2F2", guide = "none")
  }
  p <- ggplot2::ggplot(cells, ggplot2::aes(x = .data$Metric, y = .data$Row)) + list(
    ggplot2::geom_tile(ggplot2::aes(fill = .data$Frequency), colour = "white", linewidth = 0.8),
    ggplot2::geom_text(ggplot2::aes(label = .data$Count, colour = .data$Ink),
                       size = base_size, size.unit = "pt"),
    fill, ggplot2::scale_colour_identity(),
    ggplot2::scale_x_discrete(position = "top", expand = c(0, 0)),
    ggplot2::scale_y_continuous(breaks = seq_len(nrow(s)), labels = rev(labels), expand = c(0, 0)),
    ggplot2::labs(x = NULL, y = "Element / group"),
    .mfrm_gg_theme(base_size),
    ggplot2::theme(panel.grid = ggplot2::element_blank(), panel.border = ggplot2::element_blank(),
                   axis.ticks = ggplot2::element_blank())
  )
  if (!is.null(per_page) && length(scores) > 6L)
    p <- p + ggplot2::theme(axis.text.x.top = ggplot2::element_text(angle = 45, hjust = 0))
  attr(p, "mfrm_notes") <- c(
    "Group N counts retained persons. Shared counts those also at another level in this group.",
    sprintf("Minimum of %d ratings per group. Score cells count ratings, not persons.", s$MinObs[1L]),
    if (length(elements) > n) sprintf("Showing the first %d of %d elements.", n, length(elements)))
  .mfrm_plot_pages(p, match(cells$Level, elements), per_page, page, ask, total)
}

#' @rdname plot.mfrm_fit
#' @export
plot.mfrm_dff <- function(x,
                          top_n = 25L,
                          palette = c("okabe_ito", "viridis", "monochrome"),
                          base_size = 11,
                          ..., type = c("contrast", "pairwise", "support", "review"), level = NULL, show_notes = FALSE,
                          per_page = NULL, page = NULL, ask = TRUE, show_matching = FALSE) {
  rlang::check_dots_empty()
  type <- match.arg(type)
  if (missing(palette)) palette <- "viridis"
  if (!is.null(per_page) && missing(top_n)) top_n <- .Machine$integer.max
  palette <- match.arg(palette)
  if (isTRUE(show_matching) && type != "review")
    stop("show_matching applies only to type = 'review'.", call. = FALSE)
  if (type == "support") {
    p <- .mfrm_plot_dff_support(x[["support"]], palette, base_size, top_n, level, per_page, page, ask)
    return(.mfrm_apply_plot_notes(p, show_notes))
  }
  if (type == "review") {
    s <- summary(x)
    p <- .mfrm_plot_dff_review(s, s$table, s$eligibility, s$sign_note, palette, base_size,
                               top_n, level, per_page, page, ask, show_matching)
    return(.mfrm_apply_plot_notes(p, show_notes))
  }
  if (type == "pairwise" && !identical(x$design, "multigroup")) {
    stop("type = 'pairwise' requires a multi-group DFF result (3+ groups); use type = 'contrast' for two-group DFF.",
         call. = FALSE)
  }
  screened <- summary(x)
  is_mg <- identical(x$design, "multigroup") && NROW(screened$pairwise)
  tb <- as.data.frame(if (is_mg) screened$pairwise else screened$table)
  if (any(grepl("saved_logistic_needs_refit", tb$InferenceReason, fixed = TRUE)))
    stop("Rerun analyze_dff() to check logistic separation before plotting contrasts.", call. = FALSE)
  if (any(grepl("saved_mh_needs_refit", tb$InferenceReason, fixed = TRUE)))
    stop("Rerun analyze_dff() to match rating plans before plotting MH contrasts.", call. = FALSE)
  lv_col <- intersect(c("Level", "Element"), names(tb))[1L]
  if (!is.null(level)) {
    keep_lv <- as.character(tb[[lv_col]]) %in% as.character(level)
    if (!any(keep_lv)) {
      stop("No DFF rows matched `level`: ", paste(as.character(level), collapse = ", "), ".", call. = FALSE)
    }
    tb <- tb[keep_lv, , drop = FALSE]
  }
  c_col <- intersect(c("Contrast", "Delta", "Estimate"), names(tb))[1L]
  s_col <- intersect(c("SandwichSE", "SE", "ModelSE"), names(tb))
  se_name <- s_col[1L]
  if (all(is.na(tb[[se_name]])) && length(s_col) >= 2L) se_name <- s_col[2L]
  se_vec <- tb[[se_name]]
  tb$Est <- tb[[c_col]]
  tb$SE_use <- se_vec
  total <- nrow(tb)
  n <- .mfrm_validate_count(top_n, "top_n")
  tb <- utils::head(tb[order(-abs(tb$Est)), , drop = FALSE], n)
  labels <- if (is_mg) {
    reverse <- identical(x$method, "mh") && !isTRUE(x$facet_sign > 0)
    first <- if (reverse) tb$ReferenceGroup else tb$FocalGroup
    second <- if (reverse) tb$FocalGroup else tb$ReferenceGroup
    paste0(as.character(tb[[lv_col]]), " | ", first, " - ", second)
  } else {
    as.character(tb[[lv_col]])
  }
  if (any(tb$CrossedExpected %in% TRUE)) {
    mark <- tb$CrossedExpected %in% TRUE
    labels[mark] <- paste0(labels[mark], " [check correction]")
    message(.mfrm_adjustment_note(tb))
  }
  no_est <- !is.finite(tb$Est)
  no_ci <- !no_est & !is.finite(tb$SE_use)
  labels[no_est] <- paste0(labels[no_est], " [no estimate]")
  labels[no_ci] <- paste0(labels[no_ci], " [no interval]")
  tb$Elem <- factor(labels, levels = rev(unique(labels)))
  tb$Low <- tb$Est - .mfrm_z95 * tb$SE_use
  tb$High <- tb$Est + .mfrm_z95 * tb$SE_use
  flag_v <- if ("Flagged" %in% names(tb)) tb$Flagged else ifelse(is.na(tb$pAdj), NA, tb$pAdj < 0.05)
  flag_label <- .mfrm_dff_flag_label(screened$overview$Adjustment)
  tb$Status <- factor(ifelse(is.na(flag_v), "Unavailable", ifelse(flag_v, flag_label, "No Flag")),
                      levels = c("No Flag", flag_label, "Unavailable"))
  # Keep the decision rule visible even if no level is flagged.
  keys <- levels(tb$Status)
  if (!anyNA(flag_v)) keys <- keys[1:2]
  if (all(is.na(flag_v))) keys <- "Unavailable"
  by_status <- function(x) stats::setNames(x, levels(tb$Status))
  colour_scale <- if (palette == "viridis")
    ggplot2::scale_colour_viridis_d(end = 0.75, breaks = keys, drop = FALSE) else
    ggplot2::scale_colour_manual(values = by_status(.mfrm_cvd_palette(3L, palette)), breaks = keys, drop = FALSE)

  p <- ggplot2::ggplot(tb, ggplot2::aes(x = .data$Est, y = .data$Elem)) + list(
    ggplot2::geom_vline(xintercept = 0, linetype = "dotted", colour = "#666666"),
    ggplot2::geom_errorbar(
      ggplot2::aes(xmin = .data$Low, xmax = .data$High, colour = .data$Status, linetype = .data$Status),
      orientation = "y", width = 0.0, linewidth = 0.6, na.rm = TRUE, show.legend = TRUE
    ),
    ggplot2::geom_point(ggplot2::aes(colour = .data$Status, shape = .data$Status),
                        size = 2.8, na.rm = TRUE, show.legend = TRUE),
    colour_scale,
    ggplot2::scale_shape_manual(values = by_status(c(16L, 17L, 4L)), breaks = keys, drop = FALSE),
    ggplot2::scale_linetype_manual(values = by_status(c("solid", "dashed", "dotted")), breaks = keys, drop = FALSE),
    ggplot2::labs(colour = "DFF Status", shape = "DFF Status", linetype = "DFF Status",
                  x = if (identical(x$method, "mh")) {
                    if (is_mg) {
                      if (isTRUE(x$facet_sign > 0)) "Stratified score difference (Focal - Reference), points"
                      else "Stratified score difference (Reference - Focal), points"
                    } else {
                      groups <- c(x$reference, x$focal)
                      if (isTRUE(x$facet_sign > 0)) groups <- rev(groups)
                      sprintf("Stratified score difference (%s), points", paste(groups, collapse = " - "))
                    }
                  } else if (is_mg) {
                    "DFF Pairwise Contrast (Focal - Reference), logits"
                  } else sprintf("DFF Contrast (%s - %s), logits", x$focal %||% "Focal", x$reference %||% "Reference"),
                  y = if (is_mg) paste0(x$facet %||% "Element", " | Group Pair") else (x$facet %||% "Element")),
    ggplot2::theme_classic(base_size = base_size),
    ggplot2::theme(legend.position = "bottom", legend.title = ggplot2::element_blank())
  )
  if (!is.null(per_page)) {
    bounds <- range(c(0, tb$Est, tb$Low, tb$High), finite = TRUE)
    p <- p + ggplot2::scale_x_continuous(limits = bounds) +
      ggplot2::geom_blank(ggplot2::aes(x = 0))
  }
  attr(p, "mfrm_notes") <- c(sprintf("DFF method: %s.", x$method), x$sign_note,
                              sprintf("Bars show unadjusted 95%% Wald intervals using %s.", se_name),
                              if (is_mg) "Multi-group pairwise flags require both omnibus and multiplicity-adjusted pairwise significance.",
                              if (x$method %in% c("mml_lrt", "cml_lrt"))
                                "Flags use likelihood-ratio tests. The bars do not determine the flags.",
                              .mfrm_dff_counts(screened$overview), .mfrm_adjustment_note(tb),
                              unique(tb$InferenceReason[nzchar(tb$InferenceReason)]))
  p <- .mfrm_plot_pages(p, seq_len(nrow(tb)), per_page, page, ask, total)
  .mfrm_apply_plot_notes(p, show_notes = show_notes)
}

.mfrm_exposure_caption <- function(x) {
  basis <- x$exposure_basis
  if (is.null(basis)) return("Exposure basis unavailable. Recompute before interpreting precision.")
  n <- x$rating_count
  if (is.null(n) && is.data.frame(x$exposures) && ncol(x$exposures) >= 2L)
    n <- sum(x$exposures[[ncol(x$exposures) - 1L]])
  label <- switch(basis,
    unique_contexts = "Reference plan: one per observed combination",
    per_person_average = "Average exposure per person",
    observed_total = "Pooled exposure across all persons",
    rating_plan = "Specified plan for one person",
    "Unknown exposure basis")
  count <- function(v) format(v, digits = 5L, trim = TRUE)
  paste0(label, if (length(n)) paste0(" (", count(n), if (n == 1) " rating)." else " ratings)."),
         if (basis == "unique_contexts" && length(x$observed_mean_count))
           paste0("\nObserved mean per person (weighted): ", count(x$observed_mean_count), "."))
}

#' @rdname plot.mfrm_fit
#' @export
plot.mfrm_information <- function(x,
                                  type = c("information", "ccc", "level_information"),
                                  palette = c("okabe_ito", "viridis", "monochrome"),
                                  base_size = 11,
                                  ..., show_notes = FALSE) {
  type <- match.arg(type)
  palette <- match.arg(palette)
  if (...length())
    stop("Unused plot arguments. Set rating_plan, exposure_basis and by in compute_information(). ",
         "For newdata use plot(fit, type = 'category_curves').", call. = FALSE)
  caption <- function(p, text, extra = NULL) {
    if (!is.null(x[["direction"]])) {
      text <- c(x$direction_note[1L], text)
      p <- p + ggplot2::labs(x = paste(x$direction$construct, "(logits)"))
      attr(p, "mfrm_direction") <- x$direction_note
    }
    lines <- unique(unlist(lapply(strsplit(text, "\n", fixed = TRUE), strwrap, width = 72L)))
    p <- p + ggplot2::labs(caption = paste(lines, collapse = "\n")) +
      ggplot2::theme(plot.caption = ggplot2::element_text(hjust = 0, size = ggplot2::rel(0.82)))
    attr(p, "mfrm_notes") <- c(p$labels$caption, extra)
    .mfrm_apply_plot_notes(p, show_notes = show_notes)
  }
  if (type == "level_information") {
    df <- x$level_information
    if (is.null(df)) stop("Supply by in compute_information() for level information.", call. = FALSE)
    p <- ggplot2::ggplot(df, ggplot2::aes(x = .data$Theta, y = .data$Information)) + list(
      ggplot2::geom_line(colour = .mfrm_cvd_palette(1L, palette)[1L], linewidth = 0.85),
      ggplot2::facet_wrap(~ Level),
      ggplot2::expand_limits(y = 0),
      ggplot2::labs(x = "Person ability (logits)", y = "Information contribution"),
      .mfrm_gg_theme(base_size = base_size)
    )
    return(caption(p, c(paste("Information by", df$Facet[1L]), .mfrm_exposure_caption(x), x$notes)))
  }
  if (identical(type, "ccc")) {
    cc <- x$level_curves %||% x$category_curves
    if (is.null(cc)) stop("Recompute information to obtain category curves.", call. = FALSE)
    paired <- all(c("FacetA", "LevelA", "FacetB", "LevelB") %in% names(cc))
    if (!is.null(x$level_curves)) {
      cc$ScaleLevel <- cc$Level
      note <- c(paste("Exposure-weighted probabilities by", cc$Facet[1L], "at fitted locations."),
                .mfrm_exposure_caption(x), x$notes[-1L])
    } else if (paired) {
      first <- !duplicated(cc$ScaleLevel)
      labels <- make.unique(with(cc[first, ], paste(FacetA, LevelA, "/", FacetB, LevelB)))
      cc$ScaleLevel <- factor(labels[match(cc$ScaleLevel, cc$ScaleLevel[first])], levels = labels)
      note <- "Each observed pair uses its fitted locations and discrimination."
    } else {
      note <- "Reference curves set facet locations to zero."
    }
    cats <- unique(cc$Category)
    cc$Category <- factor(cc$Category, levels = cats)
    cols <- stats::setNames(.mfrm_cvd_palette(length(cats), palette), cats)
    ltypes <- stats::setNames(.mfrm_cvd_linetypes(length(cats)), cats)
    shapes <- stats::setNames(.mfrm_cvd_shapes(length(cats)), cats)
    grid <- unique(cc$Theta)
    pts <- cc[cc$Theta %in% grid[seq(1L, length(grid), by = 15L)], , drop = FALSE]
    p <- ggplot2::ggplot(cc, ggplot2::aes(x = .data$Theta, y = .data$Probability,
                                          colour = .data$Category, linetype = .data$Category)) + list(
      ggplot2::geom_line(linewidth = 0.8),
      ggplot2::geom_point(data = pts, ggplot2::aes(shape = .data$Category), size = 2.0),
      ggplot2::scale_colour_manual(values = cols),
      ggplot2::scale_linetype_manual(values = ltypes),
      ggplot2::scale_shape_manual(values = shapes),
      ggplot2::labs(colour = "Category", shape = "Category", linetype = "Category",
                    x = "Latent Ability Theta (Logits)", y = "Category Probability"),
      .mfrm_gg_theme(base_size = base_size)
    )
    if (paired || !is.null(x$level_curves) || length(unique(cc$ScaleLevel)) > 1L)
      p <- p + ggplot2::facet_wrap(~ ScaleLevel, labeller = ggplot2::label_wrap_gen(width = 32))
    return(caption(p, note))
  }

  ti <- x$test_information %||% x$total
  th_c <- intersect(c("Theta", "theta"), names(ti))[1L]
  in_c <- intersect(c("Information", "information", "TotalInformation"), names(ti))[1L]
  se_c <- intersect(c("SE", "se", "ConditionalSE"), names(ti))[1L]
  df_l <- rbind(
    data.frame(Theta = ti[[th_c]], Value = ti[[in_c]], Curve = "Test Information I(theta)", stringsAsFactors = FALSE),
    data.frame(Theta = ti[[th_c]], Value = ti[[se_c]], Curve = "Conditional SE(theta)", stringsAsFactors = FALSE)
  )
  df_l <- df_l[is.finite(df_l$Value), , drop = FALSE]
  df_l$Curve <- factor(df_l$Curve, levels = c("Test Information I(theta)", "Conditional SE(theta)"))
  cols <- stats::setNames(.mfrm_cvd_palette(2L, palette), levels(df_l$Curve))
  pts <- df_l[seq(1L, nrow(df_l), by = 18L), , drop = FALSE]
  p <- ggplot2::ggplot(df_l, ggplot2::aes(x = .data$Theta, y = .data$Value,
                                          colour = .data$Curve, linetype = .data$Curve)) + list(
    ggplot2::geom_line(linewidth = 0.85),
    ggplot2::geom_point(data = pts, ggplot2::aes(shape = .data$Curve), size = 2.2),
    ggplot2::scale_colour_manual(values = cols),
    ggplot2::scale_linetype_manual(values = c("solid", "dashed")),
    ggplot2::scale_shape_manual(values = c(16L, 17L)),
    ggplot2::facet_wrap(~ Curve, ncol = 1, scales = "free_y"),
    ggplot2::labs(colour = NULL, shape = NULL, linetype = NULL,
                  x = "Person ability (logits)", y = NULL),
    .mfrm_gg_theme(base_size = base_size)
  )
  caption(p, c(.mfrm_exposure_caption(x), x$notes),
          "Test information and conditional SE use separate vertical scales.")
}

#' @rdname plot.mfrm_fit
#' @export
plot.mfrm_drift <- function(x,
                            type = c("trajectory", "contrasts"),
                            palette = c("okabe_ito", "viridis", "monochrome"),
                            base_size = 11,
                            ..., show_notes = FALSE) {
  rlang::check_dots_empty()
  type <- match.arg(type)
  palette <- match.arg(palette)
  x <- .drift_refresh_object(x)
  ready <- isTRUE(x$checks$NumericalReady) && isTRUE(x$checks$InformationPositive)
  scope <- switch(x$severity_table$ChangeBasis[1L],
      empirical_bayes = "Empirical Bayes estimates for fitted waves only.",
      independent_normal = "Fitted waves use independent normal severity priors.",
      fixed_zero = "The model fixes all changes at zero.", "Fitted waves only.")
  drift_caption <- function(p, bars = FALSE) {
    caution <- if (nzchar(x$checks$RecordIssue))
      "Descriptive only. Declared halo invalidates drift intervals and flags."
    else if (bars && !identical(x$settings$drift_mode, "static"))
      "Bars show 95% total-SE intervals for changes from baseline."
    note <- c(scope, caution, p$labels$caption)
    p + ggplot2::labs(caption = paste(note, collapse = "\n")) +
      ggplot2::theme(plot.caption = ggplot2::element_text(hjust = 0, size = ggplot2::rel(0.82)))
  }
  if (identical(type, "contrasts")) {
    ci <- confint.mfrm_drift(x, parm = "contrasts")
    sev_post <- as.data.frame(x, component = "severity")
    sev_post <- sev_post[sev_post$WaveIndex > 1L, , drop = FALSE]
    raters <- unique(as.character(ci$Rater))
    times <- unique(as.character(ci$Time))
    base_lbl <- if (nrow(ci) > 0L) ci$Baseline[1L] else "Baseline"
    ci$RaterF <- factor(ci$Rater, levels = raters)
    ci$TimeF <- factor(ci$Time, levels = times)
    ci$FlaggedDrift <- sev_post$FlaggedDrift
    ci$NeedsPrediction <- !ci$Observed | !(ci$BaselineObserved | ci$BaselineAnchored) | !ci$ChangeIdentified
    cols <- stats::setNames(.mfrm_cvd_palette(length(raters), palette), raters)
    shapes <- stats::setNames(.mfrm_cvd_shapes(length(raters)), raters)
    ltypes <- stats::setNames(.mfrm_cvd_linetypes(length(raters)), raters)
    dodge <- ggplot2::position_dodge(width = 0.35)
    p <- ggplot2::ggplot(
      ci,
      ggplot2::aes(x = .data$TimeF, y = .data$Estimate, group = .data$RaterF,
                   colour = .data$RaterF, linetype = .data$RaterF, shape = .data$RaterF)
    ) +
      ggplot2::geom_hline(yintercept = 0, linetype = "dotted", colour = "#666666")
    if (any(is.finite(ci$Lower) & is.finite(ci$Upper))) {
      p <- p + ggplot2::geom_errorbar(
        ggplot2::aes(ymin = .data$Lower, ymax = .data$Upper),
        width = 0.0, linewidth = 0.6, position = dodge, na.rm = TRUE
      )
    }
    if (length(times) >= 2L) {
      p <- p + ggplot2::geom_line(linewidth = 0.75, position = dodge)
    }
    p <- p + list(
      ggplot2::geom_point(size = 2.6, position = dodge),
      ggplot2::scale_colour_manual(values = cols),
      ggplot2::scale_linetype_manual(values = ltypes),
      ggplot2::scale_shape_manual(values = shapes),
      ggplot2::labs(colour = "Rater", shape = "Rater", linetype = "Rater",
                    x = sprintf("Occasion / Wave (vs. %s)", base_lbl),
                    y = sprintf("Severity Change from %s (Logits)", base_lbl)),
      .mfrm_gg_theme(base_size = base_size)
    )
    p <- .mfrm_mark_predictions(p, dodge, if (nzchar(x$checks$LocationIssue))
      "Rings mark changes that the observed assignments cannot identify." else
      "Rings mark changes lacking a baseline rating or anchor, or a follow-up rating.")
    has_bars <- any(is.finite(ci$Lower) & is.finite(ci$Upper))
    p <- drift_caption(p, has_bars)
    attr(p, "mfrm_notes") <- c(
      p$labels$caption,
      sprintf("Contrasts show rater severity changes relative to baseline wave '%s'.", base_lbl),
      if (!ready) {
        "Numerical readiness check failed; contrast intervals are withheld."
      } else if (!has_bars && !identical(x$settings$drift_mode, "static")) {
        "Total standard errors are unavailable. Contrast intervals are withheld."
      }
    )
    return(.mfrm_apply_plot_notes(p, show_notes = show_notes))
  }

  sev <- as.data.frame(x, component = "severity")
  r_col <- intersect(c("Rater", "rater"), names(sev))[1L]
  t_col <- intersect(c("Time", "Wave", "time"), names(sev))[1L]
  e_col <- intersect(c("Estimate", "Severity", "estimate"), names(sev))[1L]
  s_col <- intersect(c("SE", "TotalSE", "se"), names(sev))[1L]
  raters <- unique(as.character(sev[[r_col]]))
  times <- unique(as.character(sev[[t_col]]))
  sev$RaterF <- factor(sev[[r_col]], levels = raters)
  sev$TimeF <- factor(sev[[t_col]], levels = times)
  sev$Est <- sev[[e_col]]
  sev$NeedsPrediction <- (!sev$Observed & !(sev$Anchored %||% FALSE)) | !sev$SeverityIdentified
  sev$SE_u <- if (!is.na(s_col)) sev[[s_col]] else 0.0

  cols <- stats::setNames(.mfrm_cvd_palette(length(raters), palette), raters)
  shapes <- stats::setNames(.mfrm_cvd_shapes(length(raters)), raters)
  ltypes <- stats::setNames(.mfrm_cvd_linetypes(length(raters)), raters)

  p <- ggplot2::ggplot(
    sev,
    ggplot2::aes(x = .data$TimeF, y = .data$Est, group = .data$RaterF,
                 colour = .data$RaterF, linetype = .data$RaterF, shape = .data$RaterF)
  ) + list(
    ggplot2::geom_hline(yintercept = 0, linetype = "dotted", colour = "#888888"),
    ggplot2::geom_line(linewidth = 0.8),
    ggplot2::geom_point(size = 2.6),
    ggplot2::scale_colour_manual(values = cols),
    ggplot2::scale_linetype_manual(values = ltypes),
    ggplot2::scale_shape_manual(values = shapes),
    ggplot2::labs(colour = "Rater", shape = "Rater", linetype = "Rater",
                  x = "Occasion / Wave", y = "Dynamic Rater Severity (Logits)"),
    .mfrm_gg_theme(base_size = base_size)
  )
  p <- .mfrm_mark_predictions(p, "identity", if (nzchar(x$checks$LocationIssue))
    "Rings mark severities that the observed assignments cannot identify." else
    "Rings mark waves with neither ratings nor a fixed anchor for that rater.")
  p <- drift_caption(p)
  attr(p, "mfrm_notes") <- c(
    p$labels$caption,
    "Each rater trajectory is encoded simultaneously by colour, linetype, and marker shape.",
    if (!ready) "Numerical readiness check failed; inspect checks before interpreting trajectories."
  )
  .mfrm_apply_plot_notes(p, show_notes = show_notes)
}

# Keep every row in the overlay so position_dodge uses the same rater slots.
.mfrm_mark_predictions <- function(p, position, note) {
  if (!any(p$data$NeedsPrediction)) return(p)
  p + ggplot2::geom_point(ggplot2::aes(alpha = .data$NeedsPrediction),
        shape = 1, size = 4.8, colour = "#333333", position = position, show.legend = FALSE) +
    ggplot2::scale_alpha_manual(values = c("FALSE" = 0, "TRUE" = 1), guide = "none") +
    ggplot2::labs(caption = paste(strwrap(note, width = 60L), collapse = "\n"))
}

.mfrm_gstudy_plot_moments <- function(x,
                                          palette = c("okabe_ito", "viridis", "monochrome"),
                                          base_size = 11,
                                          ...) {
  palette <- match.arg(palette)
  srcs <- names(x$components)
  rows <- lapply(srcs, function(nm) {
    mat <- as.matrix(x$components[[nm]])
    sc <- colnames(mat) %||% paste0("Score", seq_len(ncol(mat)))
    data.frame(Source = nm, Score = sc, Variance = pmax(0.0, diag(mat)), stringsAsFactors = FALSE)
  })
  df <- do.call(rbind, rows)
  sc_lvls <- unique(df$Score)
  df$Source <- factor(df$Source, levels = rev(srcs))
  df$Score <- factor(df$Score, levels = sc_lvls)
  cols <- stats::setNames(.mfrm_cvd_palette(length(sc_lvls), palette), sc_lvls)
  shapes <- stats::setNames(.mfrm_cvd_shapes(length(sc_lvls)), sc_lvls)

  p <- ggplot2::ggplot(df, ggplot2::aes(x = .data$Variance, y = .data$Source,
                                        colour = .data$Score, shape = .data$Score)) + list(
    ggplot2::geom_vline(xintercept = 0, linetype = "dotted", colour = "#888888"),
    ggplot2::geom_point(size = 3.0, position = ggplot2::position_dodge(width = 0.45)),
    ggplot2::scale_colour_manual(values = cols),
    ggplot2::scale_shape_manual(values = shapes),
    ggplot2::labs(colour = "Score", shape = "Score",
                  x = "Estimated Variance Component (Nonnegative-Clipped)", y = "Source of Variation"),
    .mfrm_gg_theme(base_size = base_size)
  )
  attr(p, "mfrm_notes") <- "Diagonal variance components from multivariate G-Study."
  p
}

#' @rdname plot.mfrm_fit
#' @export
plot.mfrm_multivariate_d_study <- function(x,
                                           palette = c("okabe_ito", "viridis", "monochrome"),
                                           base_size = 11,
                                           ..., show_notes = FALSE, view = "split",
                                           target_g = NULL, target_phi = NULL) {
  .mfrm_check_plot_dots(list(...), "draw", "plot.mfrm_multivariate_d_study()")
  if (missing(palette)) palette <- "viridis"
  palette <- match.arg(palette)
  cf <- x$coefficients
  df <- .mfrm_d_plot_data(cf, x, view, target_g, target_phi)
  scenario <- paste0("S", cf$Scenario)
  df$Scenario <- factor(scenario[df$PlanRow], levels = unique(scenario))
  df$Score <- cf$Score[df$PlanRow]
  df$Value <- df$Coefficient
  df$Metric <- factor(df$Metric, levels = unique(df$Metric))
  cols <- stats::setNames(.mfrm_d_colours(nlevels(df$Metric), palette), levels(df$Metric))
  p <- ggplot2::ggplot(df, ggplot2::aes(x = .data$Scenario, y = .data$Value,
    group = .data$Metric, colour = .data$Metric, linetype = .data$Metric, shape = .data$Metric)) +
    .mfrm_d_target_layers(df, view, base_size)
  if (nlevels(df$Scenario) > 1L) p <- p + ggplot2::geom_line(linewidth = .8, na.rm = TRUE)
  p <- p + list(
    ggplot2::geom_point(size = 2.7, na.rm = TRUE),
    ggplot2::scale_colour_manual(values = cols),
    ggplot2::scale_linetype_manual(values = if (view == "overlay") c("solid", "dashed") else c("solid", "solid")),
    ggplot2::scale_shape_manual(values = c(16L, 17L)),
    ggplot2::labs(colour = "Coefficient", shape = "Coefficient", linetype = "Coefficient",
                  x = "D-study scenario", y = "Projected coefficient")
  )
  if (view == "overlay") p <- p + ggplot2::facet_wrap(~ Score)
  else p <- p + ggplot2::facet_grid(Score ~ Metric) + ggplot2::theme(legend.position = "none")
  p <- .mfrm_d_scope_caption(p, df)
  attr(p, "mfrm_notes") <- .mfrm_d_plot_notes(df)
  .mfrm_apply_plot_notes(p, show_notes = show_notes)
}

.mfrm_gg_anchors <- function(disp_df, displacement_band = 0.50, level = 0.95,
                             palette = c("okabe_ito", "viridis", "monochrome"),
                             base_size = 11) {
  palette <- match.arg(palette)
  if (!is.numeric(displacement_band) || length(displacement_band) != 1L ||
      !is.finite(displacement_band) || displacement_band <= 0) {
    stop("`displacement_band` must be a single positive finite number (logits).", call. = FALSE)
  }
  .mfrm_validate_interval_level(level)
  df <- disp_df
  df <- df[is.finite(df$Displacement) & is.finite(df$ConditionalSE), , drop = FALSE]
  if (!nrow(df)) {
    stop("Anchor displacement values are unavailable (check calibration readiness and observed anchor rows).",
         call. = FALSE)
  }
  z <- stats::qnorm((1 + level) / 2)
  df$Lower <- df$Displacement - z * df$ConditionalSE
  df$Upper <- df$Displacement + z * df$ConditionalSE
  band_lbl <- sprintf("|Displacement| <= %.2f", displacement_band)
  flag_lbl <- sprintf("|Displacement| > %.2f", displacement_band)
  df$StatusBand <- factor(
    ifelse(abs(df$Displacement) > displacement_band, flag_lbl, band_lbl),
    levels = c(band_lbl, flag_lbl)
  )
  df$Label <- paste0(df$Level, " (a = ", formatC(df$Target, digits = 2, format = "f"), ")")
  ord <- order(df$Facet, df$Displacement)
  df$Label <- factor(df$Label, levels = unique(df$Label[ord]))
  cols <- stats::setNames(.mfrm_cvd_palette(2L, palette), levels(df$StatusBand))
  p <- ggplot2::ggplot(df, ggplot2::aes(x = .data$Displacement, y = .data$Label,
                                        colour = .data$StatusBand, shape = .data$StatusBand)) + list(
    ggplot2::annotate("rect", xmin = -displacement_band, xmax = displacement_band,
                      ymin = -Inf, ymax = Inf, fill = "#EBEBEB", alpha = 0.45),
    ggplot2::geom_vline(xintercept = 0, linetype = "solid", colour = "#444444", linewidth = 0.45),
    ggplot2::geom_vline(xintercept = c(-displacement_band, displacement_band),
                        linetype = "dashed", colour = "#666666", linewidth = 0.4),
    ggplot2::geom_errorbar(ggplot2::aes(xmin = .data$Lower, xmax = .data$Upper),
                           orientation = "y", width = 0.2, linewidth = 0.55),
    ggplot2::geom_point(size = 2.6),
    ggplot2::scale_colour_manual(values = cols, drop = FALSE),
    ggplot2::scale_shape_manual(values = c(16L, 17L), drop = FALSE),
    ggplot2::labs(
      x = sprintf("One-step anchor displacement (logits, %g%% conditional CI)", level * 100),
      y = "Anchored element",
      colour = "Flag",
      shape = "Flag"
    ),
    .mfrm_gg_theme(base_size = base_size)
  )
  if (length(unique(df$Facet)) > 1L) {
    p <- p + ggplot2::facet_wrap(~ Facet, scales = "free_y", ncol = 1L)
  }
  n_by_facet <- table(df$Facet)
  caution_parts <- character()
  if (any(n_by_facet == 1L)) {
    caution_parts <- c(
      caution_parts,
      "Only 1 anchor on a facet: anchor drift is absorbed into the population mean (displacement appears near 0)."
    )
  }
  if (any(n_by_facet == 2L)) {
    caution_parts <- c(
      caution_parts,
      "Only 2 anchors on a facet: drift in one anchor is split across both and can stay inside the reference band."
    )
  }
  base_note <- sprintf(
    "Positive displacement indicates observed scores pull the element higher than its anchor value (band: +/-%.2f logits).",
    displacement_band
  )
  if (length(caution_parts)) {
    caution_msg <- paste(c("Caution:", caution_parts), collapse = " ")
    p <- p + ggplot2::labs(caption = caution_msg)
    attr(p, "mfrm_notes") <- paste(base_note, caution_msg)
  } else {
    attr(p, "mfrm_notes") <- base_note
  }
  p
}
