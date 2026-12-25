# Keep the observed-score analysis and the calibration on independent axes.
.tidymfrm_plot_facet_precision <- function(x, palette, base_size, facet = NULL,
                                            level = 0.95, se_type = c("model", "real", "sandwich"),
                                            per_page = NULL, page = NULL, ask = TRUE) {
  gt <- x$gtheory
  fit <- x$fit
  if (is.null(fit)) stop("Run step_mfrm_measure() before plotting facet precision.", call. = FALSE)
  if (is.null(gt)) stop("Run step_mfrm_gtheory() before plotting facet precision. ",
                        x$gtheory_reason, call. = FALSE)
  se_type <- match.arg(se_type)
  fc <- .mfrm_parameter_table(fit, "facets", se_type, level)
  vc <- gt$variance_components
  ci <- stats::confint(gt, component = "variance_components", level = level)
  roles <- gt$design$facet_roles %||% stats::setNames(rep("random", length(gt$facets)), gt$facets)
  fixed <- names(roles)[roles == "fixed"]
  source <- if (identical(gt$input_source, "supplied G-Study data")) "separate data" else
    if (length(fixed)) paste("fixed:", paste(fixed, collapse = ", ")) else "observed scores"
  unit <- if (isTRUE(fit$encoding$slope_formula == 1L)) "response logits" else "logits"
  panels <- c(sprintf("G-study variance (score units^2)\n%s, n = %d", source, gt$n_obs),
              sprintf("Facet locations (%s)\n%s / %s, n = %d", unit, fit$model, fit$method, fit$n_obs))
  g <- data.frame(Term = vc$Component, Estimate = vc$Estimate,
                  RawEstimate = vc$RawEstimate, SE = vc$SE, Lower = ci[, 1L], Upper = ci[, 2L],
                  Status = unname(attr(ci, "status", exact = TRUE)), Truncated = vc$Truncated)
  fc$Role <- unname(roles[fc$Group])
  note <- c(
    "Henderson intervals use Satterthwaite or truncated Wald approximations. Raw values show negative estimates before truncation.",
    gt$design$score_convention,
    if (!is.null(gt$input_source)) paste("G-study input:", gt$input_source, "/ scores:", paste(gt$scores, collapse = ", ")))
  .mfrm_precision_plot(g, fc, panels, facet, level, se_type, palette, base_size, note,
                       per_page, page, ask)
}

#' @rdname plot.mfrm_fit
#' @param level Confidence level for the variance and location intervals.
#' @param se_type Model or person-clustered sandwich standard errors.
#' @export
plot.mfrm_testlet <- function(x, type = "facet_precision", facet = NULL,
                              palette = c("okabe_ito", "viridis", "monochrome"),
                              base_size = 11, ..., level = 0.95,
                              se_type = c("model", "sandwich"), show_notes = FALSE,
                              per_page = NULL, page = NULL, ask = TRUE) {
  rlang::check_dots_empty()
  match.arg(type, "facet_precision")
  x <- .testlet_review_saved(x)
  if (missing(palette) && !is.null(per_page)) palette <- "viridis"
  palette <- match.arg(palette)
  se_type <- match.arg(se_type)
  vc <- .testlet_variance_intervals(x, level, se_type)
  fc <- stats::confint(x, parm = "facets", level = level, se_type = se_type)
  g <- data.frame(Term = sub("^TestletVariance:", "Within person / ", vc$Component),
                  Estimate = vc$Estimate, RawEstimate = NA_real_, SE = vc$SE,
                  Lower = vc$Lower, Upper = vc$Upper, Status = vc$Status, Truncated = FALSE)
  g$Term[g$Term == "PersonVariance"] <- "Between persons"
  fc$Group <- fc$Facet
  fc$Role <- NA_character_
  fc$Status <- "Estimated"
  if (!isTRUE(x$readiness$ready)) {
    fc$Status[] <- paste("Review:", paste(x$readiness$reason_codes, collapse = ", "))
  }
  fc$Status[x$facets$Anchored] <- "Fixed by constraint"
  fc[fc$Status != "Estimated", c("SE", "Lower", "Upper")] <- NA_real_
  unit_lbl <- if (identical(x$slope_type, "ability_only")) "response logits" else "logits"
  panels <- c("Latent variance (logits^2)\nPerson and nested blocks",
              sprintf("Facet locations (%s)\n%s / testlet MML, n = %d", unit_lbl, x$model, x$n_obs))
  note <- "Each block is nested within a person. Its variance describes shared shifts inside that block. Variance limits are bounded below by zero."
  stages <- .testlet_stages(x)
  if (!is.null(stages)) {
    g$Blocks <- c(x$n_person, stages$Blocks)
    g$RepeatedBlocks <- c(NA_integer_, stages$RepeatedBlocks)
    g$AtMinimum <- c(NA, stages$AtMinimum)
    note <- c(note, sprintf("%s: %d of %d blocks contain multiple ratings.",
                           stages$Block, stages$RepeatedBlocks, stages$Blocks))
  }
  p <- .mfrm_precision_plot(g, fc, panels, facet, level, se_type, palette, base_size, note,
                            per_page, page, ask)
  .mfrm_apply_plot_notes(p, show_notes)
}

.mfrm_precision_plot <- function(g, fc, panels, facet, level, se_type, palette, base_size, note,
                                 per_page, page, ask) {
  total <- nrow(fc)
  if (!is.null(facet)) {
    if (!is.character(facet) || !length(facet) || !all(facet %in% fc$Group))
      stop("Select a fitted facet by name.", call. = FALSE)
    fc <- fc[fc$Group %in% facet, , drop = FALSE]
  }
  if (!nrow(fc)) stop("No fitted facet locations to display.", call. = FALSE)
  g$Facet <- g$Level <- g$Role <- NA_character_
  f <- data.frame(Term = paste(fc$Group, fc$Level, sep = " / "),
                  Estimate = fc$Estimate, RawEstimate = NA_real_, SE = fc$SE,
                  Lower = fc$Lower, Upper = fc$Upper, Status = fc$Status, Truncated = FALSE,
                  Facet = fc$Group, Level = fc$Level, Role = fc$Role)
  if (!is.null(g$Blocks)) {
    f$Blocks <- f$RepeatedBlocks <- NA_integer_
    f$AtMinimum <- NA
  }
  d <- rbind(g, f)
  d$Panel <- factor(rep(panels, c(nrow(g), nrow(f))), levels = panels)
  d$Interval <- is.finite(d$Lower) & is.finite(d$Upper)
  d$Status[d$Status == "Estimated" & !d$Interval] <- "Interval unavailable"
  detail <- ifelse(is.finite(d$SE), sprintf("SE %.3f", d$SE), "no SE")
  detail[!d$Interval] <- "no interval"
  detail[d$Status == "Variance boundary"] <- "zero boundary"
  detail[d$Status == "Search upper bound"] <- "upper bound"
  detail[d$Status == "Inference withheld"] <- "withheld"
  detail[d$Status == "Fixed by constraint"] <- "constrained"
  detail[d$Status == "Shrunken estimate; interval unavailable"] <- "shrunken, no interval"
  detail[startsWith(d$Status, "Review:") & d$Interval] <- "review interval"
  if (any(d$Truncated)) detail[d$Truncated] <- paste0("raw ", sprintf("%.3f", d$RawEstimate[d$Truncated]),
                                ifelse(d$Interval[d$Truncated], "", ", no interval"))
  labels <- paste0(d$Term, "\n", ifelse(is.finite(d$Estimate),
                   sprintf("%.3f (%s)", d$Estimate, detail), "unavailable"))
  if (!is.null(g$Blocks)) {
    labels[1L] <- paste0(labels[1L], "\n", g$Blocks[1L], " persons")
    i <- seq_len(nrow(g))[-1L]
    counts <- ifelse(g$RepeatedBlocks[i] == g$Blocks[i], paste(g$Blocks[i], "blocks"),
                     sprintf("%d/%d repeated", g$RepeatedBlocks[i], g$Blocks[i]))
    labels[i] <- paste0(labels[i], "\n", counts, ifelse(g$AtMinimum[i], " (minimum)", ""))
  }
  # Index rows independently of the printed label, including labels containing separators.
  d$Row <- factor(seq_len(nrow(d)), levels = rev(seq_len(nrow(d))))
  colours <- if (!is.null(per_page) && palette == "viridis")
    .mfrm_cvd_palette(5L, palette)[c(1L, 3L)] else .mfrm_cvd_palette(2L, palette)
  p <- ggplot2::ggplot(d, ggplot2::aes(x = .data$Estimate, y = .data$Row, colour = .data$Panel)) + list(
    ggplot2::geom_blank(ggplot2::aes(x = 0)),
    ggplot2::geom_vline(xintercept = 0, colour = "#888888", linetype = 2, linewidth = 0.4),
    ggplot2::geom_segment(data = function(data) data[data$Interval, , drop = FALSE], linewidth = 0.75,
                          ggplot2::aes(x = .data$Lower, xend = .data$Upper, yend = .data$Row)),
    ggplot2::geom_point(ggplot2::aes(shape = .data$Interval), size = 2.6, na.rm = TRUE),
    ggplot2::scale_shape_manual(values = c("TRUE" = 16L, "FALSE" = 1L)),
    ggplot2::scale_colour_manual(values = colours),
    ggplot2::scale_y_discrete(labels = function(i) labels[as.integer(i)]),
    ggplot2::facet_wrap(~ Panel, nrow = 1L, scales = "free"),
    ggplot2::labs(x = paste0("Estimate and ", format(100 * level), "% interval"), y = NULL),
    .mfrm_gg_theme(base_size),
    ggplot2::theme(legend.position = "none", panel.grid.major.y = ggplot2::element_blank(),
                   axis.text.y = ggplot2::element_text(lineheight = 0.95))
  )
  basis <- switch(se_type, model = "Model", real = "Real", sandwich = "Sandwich")
  attr(p, "mfrm_notes") <- c(note,
    paste0(basis, " SE for locations. Open points have no interval. Use a covariance-based contrast to compare levels."),
    if (se_type == "sandwich") .mfrm_sandwich_note(),
    unique(d$Status[startsWith(d$Status, "Review:")]))
  if (!is.null(per_page)) {
    # Train the location axis on all selected levels without adding off-page rows.
    ends <- range(c(0, f$Estimate, f$Lower, f$Upper), finite = TRUE)
    axis <- data.frame(Panel = d$Panel[nrow(d)], End = ends)
    p <- p + ggplot2::geom_blank(ggplot2::aes(x = .data$End), data = axis, inherit.aes = FALSE)
  }
  .mfrm_plot_pages(p, c(rep(0L, nrow(g)), seq_len(nrow(f))), per_page, page, ask,
                   if (is.null(per_page)) nrow(f) else total)
}
