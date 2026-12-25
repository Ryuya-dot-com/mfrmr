# ==============================================================================
# Diagnostic ggplot2 visualizations for `tidymfrm`
# Supports Okabe-Ito, Viridis, and Strict Monochrome + Redundant Shape/Linetype
# ==============================================================================

.tidymfrm_flag_styles <- function(palette = c("okabe_ito", "viridis", "monochrome")) {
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
                                  fit_statistic = c("infit", "outfit", "both")) {
  fit_statistic <- match.arg(fit_statistic)
  mnsq_range <- .mfrm_validate_mnsq_range(mnsq_range)
  zstd_limit <- .mfrm_validate_zstd_limit(zstd_limit, joint = TRUE)
  was_review <- raters_df$DiagnosticFlag %in% "Review required"
  eb_shrunk <- "MLEEstimate" %in% names(raters_df)
  if (fit_statistic != "infit" || identical(fit_method, "both")) {
    # Workflow actions describe Infit on the diagnosed basis only.
    raters_df$DiagnosticFlag <- raters_df$RecommendedAction <- raters_df$ScreenFlagged <- NULL
    if (eb_shrunk) raters_df$RealSE <- NA_real_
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
    ready = !all(was_review) || !length(was_review)
  )
  if (any(was_review)) {
    raters_cls$DiagnosticFlag[was_review] <- "Review required"
    raters_cls$RecommendedAction[was_review] <- raters_df$RecommendedAction[was_review]
  }
  raters_cls$ScreenFlagged <- .tidymfrm_rater_flags(raters_cls)
  screen_note <- .tidymfrm_rater_note(raters_cls)
  df <- raters_cls[is.finite(raters_cls$Estimate) & is.finite(raters_cls$InfitMnSq), , drop = FALSE]
  if (!nrow(df)) {
    p <- .mfrm_empty_mnsq_plot(df, raters_cls$Level, "Infit")
    attr(p, "mfrm_notes") <- c(attr(p, "mfrm_notes", exact = TRUE), screen_note, unique(raters_cls$InferenceReason))
    return(p)
  }
  df$PlotInfit <- df$InfitMnSq
  df$FitZSTD <- df$InfitZSTD
  df$RealLow <- df$Estimate - 1.96 * df$RealSE
  df$RealHigh <- df$Estimate + 1.96 * df$RealSE

  unavailable <- df$DiagnosticFlag == "Review required" | eb_shrunk | !is.finite(df$RealSE) | df$RealSE < 0
  df$RealLow[unavailable] <- df$RealHigh[unavailable] <- NA_real_

  st <- .tidymfrm_flag_styles(palette = palette)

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

.tidymfrm_plot_dstudy <- function(gt, palette = "okabe_ito", base_size = 11) {
  ds <- as.data.frame(gt$d_study)
  facet_cols <- gt$facets
  fixed <- character()
  primary_f <- facet_cols[1L]
  secondary_f <- if (length(facet_cols) >= 2L) facet_cols[2L] else NULL
  if (length(facet_cols) >= 3L) {
    for (fc3 in facet_cols[-c(1L, 2L)]) {
      u3 <- sort(unique(ds[[fc3]]))
      count <- u3[ceiling(length(u3) / 2)]
      ds <- ds[ds[[fc3]] == count, , drop = FALSE]
      fixed <- c(fixed, paste(fc3, "=", count))
    }
  }

  grp_chr <- if (!is.null(secondary_f)) paste0(secondary_f, " = ", ds[[secondary_f]]) else "Single-facet design"
  long_df <- rbind(
    data.frame(PrimaryN = ds[[primary_f]], SecondaryGroup = grp_chr,
               Metric = "G (Relative)", Coefficient = ds$G, stringsAsFactors = FALSE),
    data.frame(PrimaryN = ds[[primary_f]], SecondaryGroup = grp_chr,
               Metric = "Phi (Absolute)", Coefficient = ds$Phi, stringsAsFactors = FALSE)
  )
  grp_lvls <- unique(long_df$SecondaryGroup)
  long_df$SecondaryGroup <- factor(long_df$SecondaryGroup, levels = grp_lvls)
  cols <- stats::setNames(.mfrm_cvd_palette(length(grp_lvls), palette = palette), grp_lvls)
  shapes <- stats::setNames(.mfrm_cvd_shapes(length(grp_lvls)), grp_lvls)
  targets <- unname(gt$targets[c("G", "Phi")])

  p <- ggplot2::ggplot(
    long_df,
    ggplot2::aes(
      x = .data$PrimaryN,
      y = .data$Coefficient,
      colour = .data$SecondaryGroup,
      shape = .data$SecondaryGroup,
      linetype = .data$Metric
    )
  ) + list(
    ggplot2::geom_hline(yintercept = targets[1L], linetype = "dotted", colour = "#666666", linewidth = 0.45),
    ggplot2::geom_line(linewidth = 0.8, na.rm = TRUE),
    ggplot2::geom_point(size = 2.4, na.rm = TRUE),
    ggplot2::scale_colour_manual(values = cols),
    ggplot2::scale_shape_manual(values = shapes),
    ggplot2::scale_linetype_manual(values = c("G (Relative)" = "solid", "Phi (Absolute)" = "dashed")),
    ggplot2::scale_y_continuous(limits = c(0, 1), breaks = seq(0, 1, by = 0.2)),
    ggplot2::labs(
      colour = secondary_f %||% "Design", shape = secondary_f %||% "Design", linetype = "Coefficient",
      x = sprintf("Sample Size for %s", primary_f),
      y = "Generalizability / Dependability"
    ),
    .mfrm_gg_theme(base_size = base_size)
  )

  if (targets[1L] != targets[2L]) p <- p + ggplot2::geom_hline(
    yintercept = targets[2L], linetype = "dotdash", colour = "#666666", linewidth = 0.45)
  attr(p, "mfrm_notes") <- c(
    "G-Study and D-Study coefficients operate on the observed score scale (Brennan, 2001).",
    if (targets[1L] == targets[2L]) sprintf("Dotted line marks the shared G and Phi target %.2f.", targets[1L]) else
      sprintf("Dotted line marks G target %.2f. Dot-dash line marks Phi target %.2f.", targets[1L], targets[2L]),
    if (length(fixed)) paste("Displayed slice fixes", paste(fixed, collapse = ", ")),
    if (anyNA(ds$G) || anyNA(ds$Phi)) paste("Unavailable in this slice:",
      paste(unique(c(ds$GStatus[is.na(ds$G)], ds$PhiStatus[is.na(ds$Phi)])), collapse = ", "))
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
    ggplot2::labs(x = "Person ability (logits)", y = "Category probability"),
    .mfrm_gg_theme(base_size)
  )
  check <- summary(fit)$readiness
  attr(p, "mfrm_notes") <- c(
    note, "Curves use fitted steps, facet locations and all discrimination families for the stated rating contexts.",
    "These are conditional point predictions. Contexts can differ in severity, thresholds and discrimination.",
    if (!check$ready) paste("Review calibration:", paste(check$reason_codes, collapse = ", "))
  )
  p
}

#' Plot End-to-End Many-Facet Measurement, Generalizability, and Rater Diagnostics
#'
#' Produces diagnostic `ggplot2` figures from a
#' [mfrm_analysis()] workflow object. Every multi-group aesthetic pairs `colour`
#' (`"okabe_ito"`, `"viridis"`, or `"monochrome"`) with distinct point `shape`
#' and `linetype` encodings. Plots omit titles, subtitles and captions by default.
#' Use `draw = FALSE` to edit a static plot before printing it.
#' Interpretation notes remain available in `attr(p, "mfrm_notes")`.
#'
#' @param x A `tidymfrm` object.
#' @param type Plot type:
#'   - `"pathway"`: Facet measures against `Infit` or `Outfit`. Pass
#'     `fit_statistic = "both"` for separate panels and `facet = "Rater"` to select raters.
#'     On MML fits, `fit_method = "both"` connects plug-in and posterior-integrated
#'     mean squares for each element. Use `reference_bands = list(c(.50, 1.50))`
#'     to add secondary reference lines.
#'   - `"wright"`: Leftward person histogram, density or frequency stars, facet locations
#'     and steps. By default (`person_fill = "fair_average"` for `"histogram"` and
#'     `"dots"`), each histogram tile is coloured by expected rating; facet and step
#'     markers always use dark neutral shapes without colour encoding. Pass
#'     `person_fill = "constant"` for solid bars.
#'     Use `person_display = "dots"` to show abilities at their fitted locations.
#'     Fair average fill then shades the background in rounded score bands.
#'     With Fair average fill, add `fair_average = TRUE` for the numeric ruler.
#'     Use `compact = TRUE` for a narrow figure with counts in place of element labels.
#'     Add `density_overlay = TRUE` to overlay a density curve on a histogram,
#'     `person_group` (a single column name from the retained rating data or a
#'     vector named by person ID; unnamed vectors raise an error) with `group_layout`
#'     (`"overlay"` or `"columns"`) to split examinees by group, and
#'     `highlight_raters` with `rater_display` (`"location"`, `"infit"`, `"outfit"`,
#'     `"precision"`, or `"dff"`) to annotate the selected rater facet.
#'     The same options apply to the Wright map in a dashboard.
#'     Pass `person_display = "stars", persons_per_star = 3, yardstick = 2`
#'     for two rows per logit. The right-hand Fair average ruler accepts a `reference_plan`.
#'     See [plot.mfrm_fit()] for its reference conditions and bin boundaries.
#'   - `"raters"`: Rater measures against Infit (default), Outfit or both.
#'     After diagnosis the default shows the workflow flags. Use `fit_statistic = "outfit"`
#'     or `"both"` for statistic-specific screens. The same selection applies to the dashboard.
#'     With `fit_method = "both"` on MML fits the symbols distinguish methods.
#'   - `"steps"` / `"category_curves"`: Category characteristic curves (CCCs) and Andrich step thresholds.
#'   - `"dff_review"`: Person counts, contrasts, unadjusted Wald intervals,
#'     and screening decisions for all rater levels.
#'   - `"dff_contrast"`: Contrast forest plot of DFF results (two-group contrasts
#'     or multi-group pairwise follow-ups; accepts `level` to filter elements).
#'   - `"dff_pairwise"`: Multi-group (3+ groups) DFF pairwise contrast forest plot
#'     with optional `level` filtering and pagination (`per_page`, `page`, `ask`).
#'   - `"anchors"`: One-step anchor displacement with conditional Wald confidence
#'     intervals, reference band (`displacement_band`, default `0.50` logits), and
#'     interval level (`level`, default `0.95`). With only 1 or 2 anchors on a
#'     facet, a caption warns that drift can be absorbed or split across anchors.
#'   - `"dff_support"`: Person and score counts by rater and group after DFF
#'     diagnosis. Pass `level` to select raters. For this and `"facet_precision"`,
#'     use `per_page` to paginate, `page` to select one page, and `ask = FALSE`
#'     to print continuously.
#'   - `"facet_precision"`: G-study variance components (squared score units) and fitted
#'     facet locations (logits) on separate axes. Use `facet` to filter locations,
#'     `level` for both intervals and `se_type` for location SEs. A fixed G-study
#'     facet may still have freely estimated locations. Open points lack intervals.
#'   - `"dstudy"`: D-Study generalizability (\eqn{G}) and dependability (\eqn{\Phi}{Phi}) curves across sample sizes.
#'   - `"dstudy_frontier"`: Best point projection achievable at or below each evaluated rating count, with separate G and Phi targets.
#'   - `"gstudy"`: Observed-plan coefficients by subscore and for the weighted composite.
#'   - `"persons"`: Person logit ability vs rubric-scale `Fair(M)`. Horizontal
#'     intervals use Real SE for ability. Set `level` to change the default 0.95.
#'     For this plot and `"cut_sensitivity"`, explicit `cut_scores` replace stored
#'     lines. Use `cut_scores = NULL` to hide them.
#'   - `"person_fit"`: Person Outfit against the reported person-fit index (lz* or lz).
#'   - `"residual_qq"`: Normal Q-Q plot of standardized Pearson observation residuals.
#'   - `"slopes"`: Forest plot of GPCM discrimination slopes (`model = "GPCM"`).
#'   - `"drift"`: Dynamic Markov rater severity trajectories across rating waves (`occasion`).
#'   - `"qc"`: Four-panel model quality-control summary.
#'   - `"dashboard"`: Four-panel workflow overview combining `"wright"`, `"raters"`, `"steps"`, and `"dstudy"` (or `"persons"`).
#' @param palette DFF support and paged plots default to viridis. Other plots use `"okabe_ito"` (default), `"viridis"`, or `"monochrome"`
#'   (strict `R == G == B` grayscale with distinct shapes and linetypes).
#' @param base_size Base font size in pts (default `11`).
#' @param draw Logical; if `TRUE` (default), renders on the active graphics device;
#'   if `FALSE`, returns the `ggplot` (or dashboard) without drawing.
#' @param ... Additional arguments passed to underlying \ifelse{latex}{\code{graphics::plot()}}{\code{\link[graphics:plot]{graphics::plot()}}} methods.
#' @param interactive Return an optional Plotly widget for Wright maps, category curves, rater/pathway and fit-sensitivity plots.
#' @param show_notes Logical; if `TRUE`, displays `attr(p, "mfrm_notes")` as a caption or below a Plotly widget.
#' @param newdata For a Wright map supply one calibrated context for adjacent-category crossings. For `type = "category_curves"` or `"steps"`, a data frame with
#'   all model facet columns and one row per rating context. Conditional
#'   predictions span ability -4 to 4. With no context, curves follow the
#'   fitted model plot. A dashboard uses one row for both maps and curves.
#' @return An interactive call returns a Plotly widget. Static calls return a `ggplot` object (with `attr(, "mfrm_notes")`), or for `type = "dashboard"`,
#'   a `tidymfrm_dashboard` named list of four `ggplot` panels.
#' @examples
#' # Saved JML calibration of example_core; see fit_mfrm() for estimation.
#' saved <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))
#' ratings <- load_mfrmr_data(saved$dataset)
#' wf <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score",
#'                     fit = saved$fit) |>
#'   step_mfrm_diagnose()
#' p_wright <- plot(wf, type = "wright", palette = "okabe_ito", draw = FALSE)
#' p_vir <- plot(wf, type = "raters", palette = "viridis", draw = FALSE)
#' p_both <- plot(wf, type = "raters", fit_statistic = "both", draw = FALSE)
#' p_mono <- plot(wf, type = "steps", palette = "monochrome", draw = FALSE)
#' planned <- step_mfrm_gtheory(wf, g_facet_roles = c(Rater = "random", Criterion = "fixed"))
#' plot(planned, type = "facet_precision", facet = "Rater", draw = FALSE)
#' attr(p_wright, "mfrm_notes")
#' p_wright + ggplot2::labs(title = "Writing assessment", caption = "First session")
#' @export
plot.tidymfrm <- function(x,
                          type = c("wright", "raters", "steps", "category_curves", "dstudy", "persons",
                                   "person_fit", "residual_qq", "slopes", "drift", "qc", "dashboard",
                                   "dstudy_frontier", "gstudy", "pathway", "fit_sensitivity", "cut_sensitivity",
                                   "facet_precision", "dff_support", "dff_review",
                                   "dff_contrast", "dff_pairwise", "anchors"),
                          palette = c("okabe_ito", "viridis", "monochrome"),
                          base_size = 11,
                          draw = TRUE,
                          ..., newdata = NULL, interactive = FALSE, show_notes = FALSE) {
  x <- .tidymfrm_refresh(x)
  type <- match.arg(type)
  dots <- list(...)
  if (type %in% c("persons", "cut_sensitivity") && !"cut_scores" %in% names(dots))
    dots$cut_scores <- x$diagnostics$decisions$CutFairM
  palette_missing <- missing(palette)
  if (palette_missing && (type %in% c("dff_support", "dff_review", "dff_contrast", "dff_pairwise") ||
      (type == "facet_precision" && !is.null(dots$per_page)) ||
      (type == "wright" && (isTRUE(dots$density_overlay) || !is.null(dots$person_group) ||
       !is.null(dots$rater_display) || !is.null(dots$highlight_raters))))) palette <- "viridis"
  palette <- match.arg(palette)
  if (isTRUE(interactive) && !type %in% .mfrm_interactive_types)
    stop("Interactive plots support: ", paste(.mfrm_interactive_types, collapse = ", "), ".", call. = FALSE)

  if (type == "dashboard") {
    if (is.null(x$fit)) stop("Run `step_mfrm_measure()` before plotting a dashboard.", call. = FALSE)
    types <- c(wright = "wright", raters = "raters", steps = "steps",
               fourth = if (!is.null(x$gtheory)) "dstudy" else "persons")
    wright_keys <- setdiff(.mfrm_wright_allowed_args, "newdata")
    rater_keys <- c("fit_statistic", "fit_method", "mnsq_range", "zstd_limit", "reference_bands")
    person_keys <- c("cut_scores", "level")
    allowed_dash <- unique(c(wright_keys, rater_keys, person_keys))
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
    dash <- structure(
      lapply(types, function(panel) {
        args <- list(x = x, type = panel,
                     palette = if (panel == "wright") wright_palette else palette,
                     base_size = base_size * 0.9,
                     draw = FALSE, show_notes = show_notes)
        if (panel == "raters") args <- c(args, rater_args)
        if (panel %in% c("wright", "steps")) args$newdata <- newdata
        if (panel == "persons") args <- c(args, dots[intersect(names(dots), person_keys)])
        if (panel == "wright") args <- c(args, wright_args)
        do.call(plot.tidymfrm, args)
      }),
      class = "tidymfrm_dashboard"
    )
    if (isTRUE(draw)) print(dash)
    return(invisible(dash))
  }

  if (type != "wright") {
    allowed_dots <- switch(
      type,
      pathway = ,
      raters = c("facet", "fit_statistic", "mnsq_range", "fit_method", "zstd_limit", "reference_bands"),
      fit_sensitivity = c("facet", "fit_statistic", "mnsq_range", "zstd_limit", "fit_method", "half_widths", "reference_bands"),
      cut_sensitivity = c("cut_scores", "cut_grid"),
      qc = "fit_method",
      persons = c("fit_method", "level", "cut_scores"),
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
        .tidymfrm_plot_raters(
          x$diagnostics$raters,
          mnsq_range = dots$mnsq_range %||% x$diagnostics$mnsq_range,
          zstd_limit = dots$zstd_limit %||% x$diagnostics$zstd_limit %||% 2.0,
          fit_method = dots$fit_method %||% x$diagnostics$fit_method,
          fit_statistic = dots$fit_statistic %||% "infit", method_label = x$fit$method,
          reference_bands = dots$reference_bands,
          palette = palette,
          base_size = base_size
        )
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
      .tidymfrm_plot_dstudy(x$gtheory, palette = palette, base_size = base_size)
    },
    dstudy_frontier = {
      if (is.null(x$gtheory)) stop("Run step_mfrm_gtheory() before plotting D-Study plans.", call. = FALSE)
      .tidymfrm_plot_frontier(x$gtheory, palette, base_size)
    },
    facet_precision = .tidymfrm_plot_facet_precision(x, palette, base_size, ...),
    dff_support = .mfrm_plot_dff_support(x$diagnostics[["dff_support"]], palette, base_size, ...),
    dff_contrast = graphics::plot(.tidymfrm_as_dff(x), type = "contrast",
                                  palette = palette, base_size = base_size, ...),
    dff_pairwise = graphics::plot(.tidymfrm_as_dff(x), type = "pairwise",
                                  palette = palette, base_size = base_size, ...),
    dff_review = {
      dg <- x$diagnostics
      screen <- .mfrm_dff_summary(dg$dff, dg$dff_eligibility, dg$dff_settings)
      .mfrm_plot_dff_review(screen, dg$dff, dg$dff_eligibility, dg$dff_settings$sign_note,
                            palette, base_size, ...)
    },
    gstudy = {
      if (is.null(x$gtheory)) stop("Run step_mfrm_gtheory() before plotting G-Study coefficients.", call. = FALSE)
      .tidymfrm_plot_gstudy(x$gtheory, palette, base_size)
    },
    persons = {
      if (is.null(x$fit)) stop("Run `step_mfrm_measure()` before `type = 'persons'`.", call. = FALSE)
      if (is.null(dots$fit_method)) dots$fit_method <- x$diagnostics$fit_method
      do.call(graphics::plot, c(list(x = x$fit, type = "persons", palette = palette,
                                     base_size = base_size), dots))
    }
  )
  if (isTRUE(interactive)) return(.mfrm_plotly(p, type, show_notes = show_notes))
  p <- .mfrm_apply_plot_notes(p, show_notes = show_notes)
  if (isTRUE(draw)) print(p)
  if (isTRUE(draw) || (type %in% c("dff_support", "dff_review", "dff_contrast", "dff_pairwise", "facet_precision") && !is.null(dots$per_page)))
    invisible(p) else p
}

#' @export
print.tidymfrm_dashboard <- function(x, ...) {
  grid::grid.newpage()
  vp_layout <- grid::grid.layout(nrow = 2L, ncol = 2L)
  grid::pushViewport(grid::viewport(layout = vp_layout))
  positions <- list(c(1L, 1L), c(1L, 2L), c(2L, 1L), c(2L, 2L))
  for (i in seq_along(x)) {
    pos <- positions[[i]]
    print(x[[i]], vp = grid::viewport(layout.pos.row = pos[1L], layout.pos.col = pos[2L]))
  }
  grid::popViewport()
  invisible(x)
}
