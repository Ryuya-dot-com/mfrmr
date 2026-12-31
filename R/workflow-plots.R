# ==============================================================================
# Diagnostic ggplot2 visualizations for `tidymfrm`
# Supports Okabe-Ito, Viridis, and Strict Monochrome + Redundant Shape/Linetype
# ==============================================================================

.tidymfrm_flag_styles <- function(palette = c("okabe_ito", "viridis", "monochrome"),
                                  label_effect = FALSE) {
  palette <- match.arg(palette)
  lvls <- c(
    "No flag",
    "No fit flag (location N/A)",
    "Markedly Severe",
    "Markedly Lenient",
    "Outside MnSq (ZSTD Unavailable)",
    "Below Lower Fit Bound",
    "Above Upper Fit Bound",
    "Review required"
  )
  if (label_effect) lvls <- .mfrm_rating_flag(lvls)
  cols <- if (identical(palette, "monochrome")) {
    c("#333333", "#333333", "#111111", "#666666", "#444444", "#777777", "#000000", "#555555")
  } else if (identical(palette, "viridis")) {
    vc <- grDevices::hcl.colors(7L, palette = "viridis")
    c(vc[1L], vc[1L], vc[-1L])
  } else {
    c("#0072B2", "#0072B2", "#E69F00", "#56B4E9", "#CC79A7", "#009E73", "#D55E00", "#666666")
  }
  list(
    colours = stats::setNames(cols, lvls),
    shapes = stats::setNames(c(16L, 16L, 17L, 15L, 3L, 18L, 8L, 4L), lvls),
    linetypes = stats::setNames(c("solid", "solid", "dashed", "dotdash", "dotted", "twodash", "longdash", "dotted"), lvls)
  )
}

.tidymfrm_plot_raters <- function(raters_df, mnsq_range = c(0.70, 1.30), zstd_limit = 2.0,
                                  fit_method = NULL, reference_bands = NULL,
                                  palette = "okabe_ito", base_size = 11, method_label = NULL,
                                  fit_statistic = c("infit", "outfit", "both"),
                                  readiness = NULL, readiness_scope = "strict",
                                  locations = raters_df$Estimate, label_effect = FALSE) {
  fit_statistic <- match.arg(fit_statistic)
  mnsq_range <- .mfrm_validate_mnsq_range(mnsq_range)
  zstd_limit <- .mfrm_validate_zstd_limit(zstd_limit, joint = TRUE)
  was_review <- raters_df$DiagnosticFlag %in% "Review required"
  eb_shrunk <- "MLEEstimate" %in% names(raters_df)
  if (fit_statistic != "infit" || identical(fit_method, "both")) {
    # Workflow actions describe Infit on the diagnosed basis only.
    raters_df$DiagnosticFlag <- raters_df$RecommendedAction <- raters_df$ScreenFlagged <- NULL
    raters_df$MnSqFlagged <- raters_df$JointFitFlagged <- NULL
    raters_df$MnSqReason <- raters_df$JointFitReason <- NULL
    if (eb_shrunk) raters_df$RealSE <- NA_real_
    raters_df$Estimate <- locations
    p <- .mfrm_gg_pathway(raters_df, mnsq_range = mnsq_range, palette = palette,
                          base_size = base_size, fit_statistic = fit_statistic,
                          fit_method = fit_method %||% "plugin", reference_bands = reference_bands,
                          zstd_limit = zstd_limit, method_label = method_label, ready = !any(was_review))
    attr(p, "mfrm_notes") <- c(attr(p, "mfrm_notes", exact = TRUE),
      if (eb_shrunk) "Intervals unavailable: empirical_bayes_facet_shrinkage.",
      unique(raters_df$InferenceReason[nzchar(raters_df$InferenceReason)]))
    return(p)
  }
  ref_list <- .mfrm_normalize_ref_bands(reference_bands)
  fm <- if (!is.null(fit_method)) {
    .mfrm_resolve_fit_method(raters_df, method_label, fit_method)
  } else if ("FitBasis" %in% names(raters_df) && length(raters_df$FitBasis) > 0L && !is.na(raters_df$FitBasis[1L])) {
    raters_df$FitBasis[1L]
  } else {
    "plugin"
  }
  use_post <- identical(fm, "posterior")
  raters_cls <- .mfrm_classify_raters(
    raters_df,
    fit_method_resolved = fm,
    mnsq_range = mnsq_range,
    zstd_limit = zstd_limit,
    ready = readiness$ready %||% (!all(was_review) || !length(was_review)),
    inference_reason = readiness$reason_codes,
    readiness_scope = readiness_scope,
    local_readiness = readiness$local
  )
  if (any(was_review)) {
    raters_cls$DiagnosticFlag[was_review] <- "Review required"
    raters_cls$RecommendedAction[was_review] <- raters_df$RecommendedAction[was_review]
  }
  raters_cls$ScreenFlagged <- .tidymfrm_rater_flags(raters_cls)
  screen_note <- c(.tidymfrm_rater_note(raters_cls),
                   .mfrm_fit_rule_note(.mfrm_fit_rule_counts(raters_cls, fm, mnsq_range, zstd_limit)))
  # A missing absolute origin does not invalidate a within-panel fit screen.
  # Apply the display mask only after reconstructing the screening counts.
  raters_cls$Estimate <- locations
  df <- raters_cls[is.finite(raters_cls$Estimate) & is.finite(raters_cls$InfitMnSq), , drop = FALSE]
  df$PlotInfit <- df$InfitMnSq
  df$FitZSTD <- df$InfitZSTD
  df$RealLow <- df$Estimate - .mfrm_z95 * df$RealSE
  df$RealHigh <- df$Estimate + .mfrm_z95 * df$RealSE
  if (!nrow(df)) {
    p <- .mfrm_empty_mnsq_plot(df, raters_cls$Level, "Infit")
    attr(p, "mfrm_notes") <- c(attr(p, "mfrm_notes", exact = TRUE), screen_note, unique(raters_cls$InferenceReason))
    return(p)
  }

  unavailable <- df$DiagnosticFlag == "Review required" | eb_shrunk | !is.finite(df$RealSE) | df$RealSE < 0
  if ("Fixed" %in% names(df)) unavailable <- unavailable | df$Fixed %in% TRUE
  df$RealLow[unavailable] <- df$RealHigh[unavailable] <- NA_real_

  # Both ggplot and Plotly use the mapped data for legend keys. A change
  # to legend labels alone leaves the old strings in the interactive view.
  if (label_effect) df$DiagnosticFlag <- .mfrm_rating_flag(df$DiagnosticFlag)
  st <- .tidymfrm_flag_styles(palette = palette, label_effect = label_effect)

  p <- ggplot2::ggplot(df, ggplot2::aes(x = .data$PlotInfit, y = .data$Estimate)) +
    ggplot2::geom_vline(xintercept = 1.0, linetype = "solid", colour = "#999999", linewidth = 0.35) +
    ggplot2::geom_vline(xintercept = mnsq_range, linetype = "dashed", colour = "#666666", linewidth = 0.4) +
    ggplot2::geom_hline(yintercept = 0.0, linetype = "dotted", colour = "#888888", linewidth = 0.35)
  for (rb in ref_list) {
    p <- p + ggplot2::geom_vline(xintercept = rb, linetype = "dotdash", colour = "#888888", linewidth = 0.35)
  }
  p <- p + list(
    ggplot2::geom_errorbar(
      ggplot2::aes(ymin = .data$RealLow, ymax = .data$RealHigh,
                   colour = .data$DiagnosticFlag, linetype = .data$DiagnosticFlag),
      width = 0.0, linewidth = 0.55, alpha = 0.8, na.rm = TRUE
    ),
    ggplot2::geom_point(
      ggplot2::aes(colour = .data$DiagnosticFlag, shape = .data$DiagnosticFlag),
      size = 3.0
    ),
    .mfrm_mnsq_labels(df$PlotInfit, mnsq_range, size = 3),
    ggplot2::scale_colour_manual(values = st$colours),
    ggplot2::scale_shape_manual(values = st$shapes),
    ggplot2::scale_linetype_manual(values = st$linetypes),
    ggplot2::labs(
      colour = "Diagnostic Status", shape = "Diagnostic Status", linetype = "Diagnostic Status",
      x = if (use_post) "Posterior Infit Mean-Square (MnSq)" else "Plug-in Infit Mean-Square (MnSq)",
      y = paste(if ("Sign" %in% names(df) && isTRUE(all(df$Sign > 0))) "Rater Leniency" else "Rater Severity",
                if (all(unavailable)) "(Logits)" else "(Logits, 95% Real-SE CI)")
    ),
    .mfrm_gg_theme(base_size = base_size)
  )
  if (length(unique(df$DiagnosticFlag)) > 1L) p <- p + .mfrm_screen_legend()

  ref_note <- if (length(ref_list)) {
    paste("Dot-dash lines mark secondary reference bounds:",
          paste(vapply(ref_list, function(r) .mfrm_screen_band(r), character(1)), collapse = ", "))
  }
  attr(p, "mfrm_notes") <- c(
    sprintf("Fit basis: %s. Dashed vertical lines indicate Infit MnSq screening bounds %s (joint workflow flags also require |ZSTD| >= %s).",
            if (use_post) "Posterior-integrated" else "Plug-in", .mfrm_screen_band(mnsq_range), .mfrm_screen_number(zstd_limit, 1L)),
    ref_note,
    screen_note, .mfrm_location_note(raters_cls),
    "Status is redundantly encoded via colour, point shape, and error-bar linetype. RealSE intervals use plug-in Infit MnSq.",
    if (any(!is.finite(raters_cls$Estimate)))
      paste("Raters omitted because the measure is unavailable:", paste(raters_cls$Level[!is.finite(raters_cls$Estimate)], collapse = ", ")),
    if (any(!is.finite(raters_cls$InfitMnSq)))
      paste("Raters omitted because Infit MnSq is unavailable:", paste(raters_cls$Level[!is.finite(raters_cls$InfitMnSq)], collapse = ", ")),
    if (any(!is.finite(df$FitZSTD))) "Raters with unavailable ZSTD (NA) outside MnSq bounds are marked 'Outside MnSq (ZSTD Unavailable)' rather than satisfying joint MnSq + ZSTD screening.",
    if (eb_shrunk) "Intervals unavailable: empirical_bayes_facet_shrinkage.",
    unique(df$InferenceReason[nzchar(df$InferenceReason)])
  )
  p
}

.mfrm_plot_context_curves <- function(fit, newdata, palette, base_size) {
  facets <- fit$encoding$base_facets
  if (!is.data.frame(newdata) || !nrow(newdata) || !all(facets %in% names(newdata))) {
    stop("Provide one row per rating context in newdata with every model facet column.", call. = FALSE)
  }
  contexts <- unique(newdata[facets])
  held <- fit$steps$Supported & !fit$steps$Identified
  omitted <- unique(fit$steps$ScaleLevel[held])
  note <- if (length(omitted)) paste("Unidentified step thresholds withheld for", paste(omitted, collapse = ", "))
  if (length(omitted)) {
    owner <- if (!is.null(fit$encoding$step_design))
      fit$encoding$step_owners[.mfrm_step_pairs(fit$encoding, contexts)$group] else
      if (fit$encoding$model_code == 1L) contexts[[fit$step_facet]] else rep("Common", nrow(contexts))
    contexts <- contexts[!owner %in% omitted, , drop = FALSE]
    if (!nrow(contexts)) {
      p <- ggplot2::ggplot() + ggplot2::theme_void()
      attr(p, "mfrm_notes") <- note
      return(p)
    }
  }
  labels <- make.unique(vapply(seq_len(nrow(contexts)), function(i) {
    paste(paste(facets, vapply(contexts, function(col) as.character(col[i]), character(1))), collapse = " / ")
  }, character(1)))
  theta <- seq(-4, 4, length.out = 121L)
  index <- rep(seq_len(nrow(contexts)), each = length(theta))
  nd <- contexts[index, , drop = FALSE]
  ability <- rep(theta, times = nrow(contexts))
  probs <- stats::predict(fit, newdata = nd, type = "probs", theta = ability)
  df <- data.frame(theta = ability, ContextID = index,
                   RatingContext = factor(labels[index], levels = labels),
                   Category = rep(colnames(probs), each = nrow(probs)),
                   Probability = as.vector(probs))
  df$Category <- factor(df$Category, levels = colnames(probs))
  p <- ggplot2::ggplot(df, ggplot2::aes(x = .data$theta, y = .data$Probability, colour = .data$Category,
                                       linetype = .data$Category)) + list(
    ggplot2::geom_line(linewidth = .8),
    ggplot2::facet_wrap(~ RatingContext, labeller = ggplot2::label_wrap_gen(width = 28)),
    ggplot2::scale_colour_manual(values = .mfrm_cvd_palette(ncol(probs), palette)),
    ggplot2::scale_linetype_manual(values = .mfrm_cvd_linetypes(ncol(probs))),
    ggplot2::scale_y_continuous(limits = c(0, 1)),
    ggplot2::labs(x = if (is.null(fit[["direction"]])) "Person ability (logits)" else "Person measure (logits)",
                  y = "Category probability"),
    .mfrm_gg_theme(base_size)
  )
  check <- .mfrm_workflow_overview(fit)$readiness
  attr(p, "mfrm_notes") <- c(
    note, "Curves use fitted steps, facet locations and all discrimination families for the stated rating contexts.",
    "These are conditional point predictions. Contexts can differ in severity, thresholds and discrimination.",
    if (!check$ready) paste("Review calibration:", paste(check$reason_codes, collapse = ", "))
  )
  p
}






















































































































































































plot.tidymfrm <- function(x,
                          type = c("wright", "raters", "steps", "category_curves", "dstudy", "persons",
                                   "person_fit", "residual_qq", "slopes", "drift", "qc", "dashboard",
                                   "dstudy_frontier", "gstudy", "pathway", "fit_sensitivity", "cut_sensitivity",
                                   "facet_precision", "dff_support", "dff_review",
                                   "dff_contrast", "dff_pairwise", "anchors", "group_contrasts", "category_use"),
                          palette = c("okabe_ito", "viridis", "monochrome"),
                          base_size = 11,
                          draw = TRUE,
                          ..., newdata = NULL, interactive = FALSE, show_notes = FALSE) {
  x <- .tidymfrm_refresh(x, report = FALSE)
  type <- match.arg(type)
  .mfrm_workflow_plot(x, type, if (!missing(palette)) match.arg(palette),
                      base_size, draw, ..., newdata = newdata,
                      interactive = interactive, show_notes = show_notes)
}

# Only the panels of this dashboard or report share the refreshed workflow.
.mfrm_workflow_plot <- function(x, type, palette, base_size = 11, draw = FALSE, ...,
                                newdata = NULL, interactive = FALSE, show_notes = FALSE) {
  if (!is.null(newdata) && !type %in% c("dashboard", "wright", "steps", "category_curves"))
    stop("newdata is supported only for Wright maps, category curves and dashboards.", call. = FALSE)
  if (!is.null(x[["screen_reason"]]) &&
      type %in% c("raters", "fit_sensitivity", "qc", "dashboard", "wright", "pathway"))
    stop(x[["screen_reason"]], call. = FALSE)
  dots <- list(...)
  if (type %in% c("persons", "cut_sensitivity")) {
    held <- x$diagnostics[["withheld_cuts"]]
    if (!"cut_scores" %in% names(dots)) dots$cut_scores <- held %||% x$diagnostics$decisions$CutFairM
    if (length(held) && is.null(dots[["min_obs_for_decision"]]) &&
        (type == "cut_sensitivity" || length(dots$cut_scores)))
      stop(.mfrm_missing_decision_rule, call. = FALSE)
  }
  palette_missing <- is.null(palette)
  if (palette_missing && (type %in% c("dff_support", "dff_review", "dff_contrast", "dff_pairwise",
                                     "group_contrasts", "persons", "slopes", "qc", "dashboard", "dstudy", "dstudy_frontier") ||
      (type == "facet_precision" && !is.null(dots$per_page)) ||
      (type == "wright" && (isTRUE(dots$density_overlay) || !is.null(dots$person_group) ||
       !is.null(dots$rater_display) || !is.null(dots$highlight_raters))))) palette <- "viridis"
  if (is.null(palette)) palette <- "okabe_ito"
  if (isTRUE(interactive) && !type %in% .mfrm_interactive_types)
    stop("Interactive plots support: ", paste(.mfrm_interactive_types, collapse = ", "), ".", call. = FALSE)

  d_keys <- c("view", "target_g", "target_phi")
  if (type == "dashboard") {
    if (is.null(x$fit)) stop("Run `step_mfrm_measure()` before plotting a dashboard.", call. = FALSE)
    types <- c(wright = "wright", raters = "raters", steps = "steps",
               fourth = if (!is.null(x$gtheory)) "dstudy" else "persons")
    wright_keys <- setdiff(.mfrm_wright_allowed_args, "newdata")
    rater_keys <- c("fit_statistic", "fit_method", "mnsq_range", "zstd_limit", "reference_bands")
    person_keys <- c("cut_scores", "level", "min_obs_for_decision")
    allowed_dash <- unique(c(wright_keys, rater_keys, person_keys, if (!is.null(x$gtheory)) d_keys))
    .mfrm_check_plot_dots(dots, allowed_dash, "plot(..., type = 'dashboard')")
    rater_args <- dots[intersect(names(dots), rater_keys)]
    wright_args <- dots[intersect(names(dots), wright_keys)]
    wright_palette <- if (palette_missing &&
        (isTRUE(dots$density_overlay) || !is.null(dots$person_group) ||
         !is.null(dots$rater_display) || !is.null(dots$highlight_raters))) {
      "viridis"
    } else {
      palette
    }
    draw_panel <- if (.mfrm_standard_summary(x$fit)) .mfrm_workflow_plot else plot.tidymfrm
    panel_plot <- function(panel, map_args = wright_args) {
      if (panel == "steps" && .mfrm_failed_calibration(x$fit, .mfrm_readiness(x$fit))) {
        return(.mfrm_withheld_panel("Category curves withheld.\nCalibration failed. Check convergence."))
      }
      args <- list(x = x, type = panel, draw = FALSE, base_size = base_size * .9,
                   palette = if (panel == "wright") wright_palette else palette)
      if (panel == "raters") args <- c(args, rater_args)
      if (panel == "dstudy") args <- c(args, dots[intersect(names(dots), d_keys)])
      if (panel %in% c("wright", "steps")) args$newdata <- newdata
      if (panel == "persons") args <- c(args, dots[intersect(names(dots), person_keys)])
      if (panel == "wright") args <- c(args, map_args)
      p <- do.call(draw_panel, args)
      if (panel == "dstudy") {
        # Reserve room for the reference labels in a half-width panel.
        axis <- p$scales$get_scales("x")
        axis$expand <- ggplot2::expansion(mult = c(.38, .05), add = .06)
      }
      if (isTRUE(show_notes)) {
        caption <- c(p$labels$caption, "See the individual panel for full notes.")
        if (is.character(p$labels$y))
          p <- p + ggplot2::labs(y = sub(" (", "\n(", p$labels$y, fixed = TRUE))
        p <- .mfrm_apply_plot_notes(p, TRUE)
        attr(p, "compact_caption") <- paste(caption, collapse = "\n")
      }
      p
    }
    dash <- structure(lapply(types, panel_plot), class = "tidymfrm_dashboard")
    # A dashboard can be printed on several devices. Preserve the full-sized
    # Wright panel and honour an explicit layout choice on every device.
    if (!"compact" %in% names(wright_args)) {
      notes <- attr(dash$wright, "mfrm_notes", exact = TRUE)
      warned <- notes[startsWith(notes, "Fair average colours withheld:")]
      attr(dash, "compact_wright") <- withCallingHandlers(
        panel_plot("wright", c(wright_args, list(compact = TRUE))),
        warning = function(w) {
          if (any(startsWith(conditionMessage(w), warned))) tryInvokeRestart("muffleWarning")
        })
    }
    if (isTRUE(draw)) print(dash)
    return(invisible(dash))
  }

  if (type != "wright") {
    allowed_dots <- switch(
      type,
      pathway = ,
      raters = c("facet", "fit_statistic", "mnsq_range", "fit_method", "zstd_limit", "reference_bands"),
      fit_sensitivity = c("facet", "fit_statistic", "mnsq_range", "zstd_limit", "fit_method", "half_widths", "reference_bands"),
      cut_sensitivity = c("cut_scores", "cut_grid", "min_obs_for_decision"),
      qc = "fit_method",
      dstudy = ,
      dstudy_frontier = d_keys,
      persons = c("fit_method", "level", "cut_scores", "min_obs_for_decision"),
      group_contrasts = .mfrm_group_plot_args,
      anchors = c("facet", "displacement_band", "level"),
      facet_precision = c("facet", "level", "se_type", "per_page", "page", "ask"),
      dff_support = c("top_n", "level", "per_page", "page", "ask"),
      dff_contrast = ,
      dff_pairwise = c("top_n", "level", "per_page", "page", "ask"),
      dff_review = c("top_n", "level", "per_page", "page", "ask", "show_matching"),
      character(0)
    )
    .mfrm_check_plot_dots(dots, allowed_dots, sprintf("plot(..., type = '%s')", type))
  }

  p <- switch(
    type,
    category_use = {
      if (is.null(x$fit)) stop("Run step_mfrm_measure() before plotting category use.", call. = FALSE)
      .mfrm_rubric_plot(x$fit, x$spec$rater_facet, base_size)
    },
    pathway = {
      if (is.null(x$fit)) stop("Run step_mfrm_measure() before plotting a pathway.", call. = FALSE)
      pw_args <- c(list(x = x$fit, type = "pathway", palette = palette, base_size = base_size), dots)
      if (is.null(pw_args$fit_method) && !is.null(x$diagnostics$fit_method)) {
        pw_args$fit_method <- x$diagnostics$fit_method
      }
      if (is.null(pw_args$mnsq_range) && !is.null(x$diagnostics$mnsq_range)) {
        pw_args$mnsq_range <- x$diagnostics$mnsq_range
      }
      do.call(graphics::plot, pw_args)
    },
    wright = {
      if (is.null(x$fit)) stop("Run `step_mfrm_measure()` before `type = 'wright'`.", call. = FALSE)
      .mfrm_validate_fit(x$fit)
      dots$newdata <- newdata
      .mfrm_wright_view(x$fit, palette, base_size, dots$facet %||% x$spec$rater_facet, dots, x$diagnostics)
    },
    raters = {
      if (!is.null(dots$facet) && !identical(dots$facet, x$spec$rater_facet))
        stop("This workflow uses `rater_facet = '", x$spec$rater_facet,
             "'`. To plot a different facet, call plot() on the fitted model with `facet`.", call. = FALSE)
      dots$facet <- NULL
      if (!is.null(x$diagnostics$raters)) {
        view <- .mfrm_pathway_locations(x$fit, x$diagnostics$raters, x$diagnostics$readiness)
        panel <- .tidymfrm_plot_raters(
          x$diagnostics$raters, locations = view$rows$Estimate,
          mnsq_range = dots$mnsq_range %||% x$diagnostics$mnsq_range,
          zstd_limit = dots$zstd_limit %||% x$diagnostics$zstd_limit %||% 2.0,
          fit_method = dots$fit_method %||% x$diagnostics$fit_method,
          fit_statistic = dots$fit_statistic %||% "infit", method_label = x$fit$method,
          readiness = x$diagnostics$readiness, readiness_scope = x$diagnostics$readiness_scope,
          label_effect = !is.null(x$fit[["direction"]]),
          reference_bands = dots$reference_bands,
          palette = palette,
          base_size = base_size
        )
        .mfrm_pathway_notice(panel, view$note)
      } else if (!is.null(x$fit)) {
        do.call(graphics::plot, c(list(x = x$fit, type = "raters", facet = x$spec$rater_facet,
                                      palette = palette, base_size = base_size), dots))
      } else {
        stop("Run `step_mfrm_measure()` before `type = 'raters'`.", call. = FALSE)
      }
    },
    fit_sensitivity = {
      if (is.null(x$fit)) stop("Run `step_mfrm_measure()` before `type = 'fit_sensitivity'`.", call. = FALSE)
      f_use <- if ("facet" %in% names(dots)) dots$facet else x$spec$rater_facet
      fc_use <- x$fit$facets
      if (!is.null(f_use)) fc_use <- fc_use[fc_use$Facet %in% f_use, , drop = FALSE]
      .mfrm_gg_fit_sensitivity(
        fc_use,
        mnsq_range = dots$mnsq_range %||% x$diagnostics$mnsq_range,
        zstd_limit = dots$zstd_limit %||% (if (!is.null(dots$half_widths)) x$diagnostics$zstd_limit),
        fit_statistic = dots$fit_statistic,
        fit_method = dots$fit_method %||% x$diagnostics$fit_method %||% "auto",
        half_widths = dots$half_widths, reference_bands = dots$reference_bands,
        readiness = .mfrm_readiness(x$fit),
        palette = palette,
        base_size = base_size,
        method_label = x$fit$method
      )
    },
    cut_sensitivity = {
      if (is.null(x$fit)) stop("Run `step_mfrm_measure()` before `type = 'cut_sensitivity'`.", call. = FALSE)
      .mfrm_gg_cut_sensitivity(
        x$fit,
        cut_scores = dots$cut_scores,
        cut_grid = dots$cut_grid,
        min_obs_for_decision = dots[["min_obs_for_decision"]] %||%
          x$diagnostics[["min_obs_for_decision"]] %||% 2L,
        palette = palette,
        base_size = base_size
      )
    },
    steps = ,
    category_curves = {
      if (is.null(x$fit)) stop("Run `step_mfrm_measure()` before `type = 'steps'`.", call. = FALSE)
      graphics::plot(x$fit, type = type, palette = palette, base_size = base_size, newdata = newdata, ...)
    },
    person_fit = ,
    residual_qq = ,
    slopes = ,
    anchors = ,
    qc = {
      if (is.null(x$fit)) stop("Run `step_mfrm_measure()` before plotting.", call. = FALSE)
      if (identical(type, "qc") && is.null(dots$fit_method))
        dots$fit_method <- x$diagnostics$fit_method
      do.call(graphics::plot, c(list(x = x$fit, type = type, palette = palette, base_size = base_size), dots))
    },
    drift = {
      dr <- x[["drift"]]
      if (is.null(dr)) {
        msg <- x[["drift_reason"]] %||% "Supply `occasion` in `mfrm_analysis()` / `step_mfrm_measure()` before `type = 'drift'`."
        stop(msg, call. = FALSE)
      }
      graphics::plot(dr, palette = palette, base_size = base_size, ...)
    },
    dstudy = {
      if (is.null(x$gtheory)) stop("Run `step_mfrm_gtheory()` before `type = 'dstudy'`.", call. = FALSE)
      .tidymfrm_plot_dstudy(x$gtheory, palette = palette, base_size = base_size, ...)
    },
    dstudy_frontier = {
      if (is.null(x$gtheory)) stop("Run step_mfrm_gtheory() before plotting D-Study plans.", call. = FALSE)
      .tidymfrm_plot_frontier(x$gtheory, palette, base_size, ...)
    },
    facet_precision = .tidymfrm_plot_facet_precision(x, palette, base_size, ...),
    dff_support = .mfrm_plot_dff_support(x$diagnostics[["dff_support"]], palette, base_size, ...),
    dff_contrast = graphics::plot(.tidymfrm_as_dff(x), type = "contrast",
                                  palette = palette, base_size = base_size, ...),
    dff_pairwise = graphics::plot(.tidymfrm_as_dff(x), type = "pairwise",
                                  palette = palette, base_size = base_size, ...),
    dff_review = {
      dg <- x$diagnostics
      screen <- .tidymfrm_dff_summary(dg)
      .mfrm_plot_dff_review(screen, dg$dff, dg$dff_eligibility, dg$dff_settings$sign_note,
                            palette, base_size, ...)
    },
    gstudy = {
      if (is.null(x$gtheory)) stop("Run step_mfrm_gtheory() before plotting G-Study coefficients.", call. = FALSE)
      .tidymfrm_plot_gstudy(x$gtheory, palette, base_size)
    },
    group_contrasts = do.call(.mfrm_group_plot, c(list(fit = x$fit, rater_facet = x$spec$rater_facet,
                                                       palette = palette, base_size = base_size), dots)),
    persons = {
      if (is.null(x$fit)) stop("Run `step_mfrm_measure()` before `type = 'persons'`.", call. = FALSE)
      if (is.null(dots$fit_method)) dots$fit_method <- x$diagnostics$fit_method
      dots$min_obs_for_decision <- dots$min_obs_for_decision %||% x$diagnostics$min_obs_for_decision %||% 2L
      do.call(graphics::plot, c(list(x = x$fit, type = "persons", palette = palette,
                                     base_size = base_size), dots))
    }
  )
  if (type %in% c("persons", "cut_sensitivity") && NROW(x$planned_coverage)) {
    dec <- .tidymfrm_cut_roster(attr(p, "cut_table", exact = TRUE), x$planned_coverage)
    attr(p, "cut_table") <- dec
    attr(p, "mfrm_notes") <- c(attr(p, "mfrm_notes", exact = TRUE), .tidymfrm_cut_roster_note(dec))
  }
  if (!type %in% c("gstudy", "dstudy", "dstudy_frontier"))
    p <- .mfrm_orient_plot(p, x$fit, type, x$spec$rater_facet)
  if (isTRUE(interactive)) return(.mfrm_plotly(p, type, show_notes = show_notes))
  p <- .mfrm_apply_plot_notes(p, show_notes = show_notes)
  if (isTRUE(draw)) print(p)
  if (isTRUE(draw) || (type %in% c("group_contrasts", "dff_support", "dff_review", "dff_contrast", "dff_pairwise", "facet_precision") && !is.null(dots$per_page)))
    invisible(p) else p
}

.tidymfrm_dashboard_panels <- function(x, cell) {
  if (cell[1L] >= 5.5 && cell[2L] >= 3.6) return(x)
  x$wright <- attr(x, "compact_wright", exact = TRUE) %||% x$wright
  panels <- lapply(x, function(p) {
    size <- min(p$theme$text$size %||% 10, max(8, min(cell * c(2.4, 3.5))))
    wrap <- function(label, inches) {
      if (!is.character(label)) return(label)
      lines <- strsplit(label, "\n", fixed = TRUE)[[1L]]
      width <- max(12, floor(120 * inches / size))
      long <- nchar(lines) > width
      lines[long] <- sub(" (", "\n(", lines[long], fixed = TRUE)
      paste(strwrap(unlist(strsplit(lines, "\n", fixed = TRUE)), width = width), collapse = "\n")
    }
    p + ggplot2::labs(x = wrap(p$labels$x, cell[1L] - .6),
                      y = wrap(p$labels$y, cell[2L] - .35),
                      caption = attr(p, "compact_caption", exact = TRUE) %||% p$labels$caption) +
      ggplot2::theme(
        text = ggplot2::element_text(size = size),
        axis.text = ggplot2::element_text(size = ggplot2::rel(.9)),
        legend.text = ggplot2::element_text(size = ggplot2::rel(.9)),
        legend.box = "vertical", legend.margin = ggplot2::margin(),
        legend.spacing = grid::unit(1, "pt"), legend.box.spacing = grid::unit(3, "pt"),
        legend.key.size = grid::unit(12, "pt"), legend.key.spacing.x = grid::unit(4, "pt"),
        plot.margin = ggplot2::margin(4, 6, 4, 4)
      )
  })
  # Modify only the cloned scales created by adding the theme above.
  axis <- panels$wright$scales$get_scales("x")
  if (is.character(axis$labels))
    axis$labels <- sub("^(Step|Ability|Fair) (offsets|crossings|average)", "\\1\n\\2", axis$labels)
  if (length(unique(panels$raters$data[["Statistic"]])) > 1L) {
    axis <- panels$raters$scales$get_scales("x")
    axis$expand <- ggplot2::expansion(mult = c(.05, .24))
  }
  panels
}


print.tidymfrm_dashboard <- function(x, ...) {
  grid::grid.newpage()
  panels <- .tidymfrm_dashboard_panels(x, grDevices::dev.size("in") / 2)
  vp_layout <- grid::grid.layout(nrow = 2L, ncol = 2L)
  grid::pushViewport(grid::viewport(layout = vp_layout))
  on.exit(grid::popViewport())
  positions <- list(c(1L, 1L), c(1L, 2L), c(2L, 1L), c(2L, 2L))
  for (i in seq_along(panels)) {
    pos <- positions[[i]]
    print(panels[[i]], vp = grid::viewport(layout.pos.row = pos[1L], layout.pos.col = pos[2L]))
  }
  invisible(x)
}
