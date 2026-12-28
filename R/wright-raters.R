# Only the calibrated rater column is annotated. Keep the fitted locations,
# intervals and screening decisions on their own scales.
.mfrm_wright_raters <- function(fit, facet, opts, dg, palette, locations, failed) {
  focus <- opts$highlight_raters
  if (is.null(opts$rater_display) && is.null(focus)) return(NULL)
  mode <- match.arg(opts$rater_display %||% "location",
                    c("location", "infit", "outfit", "precision", "dff"))
  facet <- facet %||% fit[["workflow_rater"]] %||% infer_default_rater_facet(fit$encoding$base_facets)
  if (!is.character(facet) || length(facet) != 1L || !facet %in% fit$encoding$base_facets)
    stop("Select a single fitted rater facet with facet.", call. = FALSE)
  fc <- locations[locations$Facet == facet, , drop = FALSE]
  if (!is.null(focus) && (!is.atomic(focus) || !is.null(dim(focus)) || !length(focus) || anyNA(focus) ||
                          !all(focus %in% fc$Level[is.finite(fc$Estimate)])))
    stop("Choose highlight_raters from the finite estimates of the selected facet.", call. = FALSE)
  d <- data.frame(Element = as.character(fc$Level), Logit = fc$Estimate)
  d$Selected <- is.null(focus) | d$Element %in% focus
  notes <- character()
  styles <- c(Selected = 21)
  label <- facet
  if (mode %in% c("infit", "outfit")) {
    basis <- .mfrm_resolve_fit_method(fc, fit$method, opts$fit_method %||% dg$fit_method %||% "auto")
    bounds <- .mfrm_validate_mnsq_range(opts$mnsq_range %||% dg$mnsq_range %||% c(.7, 1.3))
    stat <- tools::toTitleCase(mode)
    field <- paste0(if (basis == "posterior") "Post", stat, "MnSq")
    d$FitMnSq <- fc[[field]] %||% NA_real_
    d$FitBasis <- basis
    d$Statistic <- stat
    d$Status <- ifelse(!is.finite(d$FitMnSq), "Unavailable",
      ifelse(d$FitMnSq < bounds[1L], "Below", ifelse(d$FitMnSq > bounds[2L], "Above", "Within")))
    styles <- c(Below = 25, Within = 21, Above = 24, Unavailable = 4)
    label <- sprintf("%s %s MnSq [%s, %s] (%s)", facet, stat, bounds[1L], bounds[2L], basis)
    notes <- "MnSq bands describe one fit statistic. They do not apply a joint ZSTD rule."
  } else if (mode == "precision") {
    level <- opts$level %||% .95
    se <- match.arg(opts$se_type %||% "model", c("model", "real", "sandwich"))
    ci <- .mfrm_parameter_table(fit, "facets", se, level)
    ci <- ci[ci$Group == facet, , drop = FALSE]
    i <- match(d$Element, ci$Level)
    d$Lower <- ci$Lower[i]
    d$Upper <- ci$Upper[i]
    d$Reason <- ci$Status[i]
    d$Status <- ifelse(d$Reason == "Fixed by constraint", "Fixed",
      ifelse(!is.finite(d$Lower) | !is.finite(d$Upper), "Withheld",
        ifelse(d$Reason == "Estimated", "CI shown", "Review")))
    styles <- c("CI shown" = 21, Review = 24, Fixed = 22, Withheld = 4)
    label <- sprintf("%s locations (%g%% CI, %s)", facet, level * 100, .mfrm_se_label(fit, "facets", se))
    notes <- "Intervals are for individual locations. Use a contrast to compare two raters."
  } else if (mode == "dff") {
    result <- .tidymfrm_dff_summary(dg)
    ov <- result$overview
    s <- result$screening
    if (!NROW(s) || is.null(dg$dff_eligibility) || !identical(ov$Facet, facet) ||
        anyDuplicated(s$Level) || !setequal(d$Element, s$Level))
      stop("Use a workflow with step_mfrm_diagnose(dff_group = ...) for this rater facet.", call. = FALSE)
    if (is.na(ov$Group) || is.na(ov$Method) || is.na(ov$Adjustment))
      stop("Rerun DFF screening to verify the group, method and adjustment for the Wright map.", call. = FALSE)
    i <- match(d$Element, s$Level)
    d$Status <- .mfrm_dff_decision(s$Status[i])
    d$Reason <- s$Reason[i]
    styles <- c(Flagged = 24, "No flag" = 21, Withheld = 23, Excluded = 4, Tested = 22)
    adjust <- if (!ov$ElementsTested) "no tests" else if (identical(ov$Adjustment, "none")) "unadjusted" else
      sprintf("%s over %d tests", if (identical(ov$Adjustment, "holm")) "Holm" else ov$Adjustment, ov$AdjustmentN)
    label <- if (identical(ov$Design, "multigroup")) {
      sprintf("%s DFF (%s, %d groups: %s, %s, %s)", facet, ov$Group,
              ov$GroupCount, ov$Groups, .mfrm_dff_method_label(ov$Method), adjust)
    } else {
      sprintf("%s DFF (%s, %s vs %s, %s, %s)", facet, ov$Group,
              ov$Reference, ov$Focal, .mfrm_dff_method_label(ov$Method), adjust)
    }
    notes <- "Markers show saved DFF decisions. Their heights are overall rater locations, not DFF contrasts."
  } else {
    d$Status <- "Selected"
  }
  hold <- !is.finite(d$Logit) | failed
  if (any(hold)) {
    for (field in intersect(c("FitMnSq", "Lower", "Upper"), names(d))) d[[field]][hold] <- NA_real_
    d$Status[hold] <- "Withheld"
    if (failed) {
      styles <- c(Withheld = 4)
      label <- paste(facet, "screening withheld")
      notes <- "Calibration failed. No rater screening or intervals are available."
      d$Reason <- "Calibration failed"
    }
  }
  if (any(!is.finite(d$Logit)))
    notes <- c(notes, paste("No finite rater location:", paste(d$Element[!is.finite(d$Logit)], collapse = ", ")))
  if (!is.null(focus)) label <- paste0(label, "  |  ", sum(d$Selected), " of ", nrow(d), " highlighted")
  if (!any(is.finite(d$Logit))) label <- paste(facet, "locations withheld")
  ink <- if (palette == "viridis") grDevices::hcl.colors(length(styles) + 1L, "viridis")[seq_along(styles)] else
    .mfrm_cvd_palette(length(styles), palette)
  names(ink) <- names(styles)
  list(facet = facet, mode = mode, data = d, styles = styles, ink = ink, label = label, notes = notes)
}

.mfrm_wright_markers <- function(points, raters) {
  rows <- points[points$Panel == raters$facet, , drop = FALSE]
  if (!nrow(rows)) return(list(layers = list(), labels = rows, keys = character(),
                              limits = numeric(), x = numeric()))
  d <- raters$data[match(rows$Element, raters$data$Element), , drop = FALSE]
  d$Panel <- raters$facet
  d$XPos <- rows$XPos
  # Separate the context points so their hover targets cannot mask the selection.
  d$XPos[!d$Selected] <- d$XPos[!d$Selected] - .41
  layers <- list()
  if (any(!d$Selected))
    layers <- list(ggplot2::geom_point(data = d[!d$Selected, ],
      ggplot2::aes(x = .data$XPos, y = .data$Logit), size = 1.6, colour = "grey77"))
  labels <- rows[d$Selected, , drop = FALSE]
  d <- d[d$Selected, , drop = FALSE]
  # Give nearby markers separate tracks, keeping the measured logit fixed.
  if (nrow(d) > 1L) {
    i <- order(d$Logit)
    if (raters$mode == "precision") {
      d$XPos[i] <- d$XPos[i] + seq(-.28, .02, length.out = nrow(d))
    } else {
      gap <- .05 * diff(range(points$Logit, 0))
      cluster <- cumsum(c(TRUE, diff(d$Logit[i]) > gap))
      for (j in split(i, cluster)) if (length(j) > 1L)
        d$XPos[j] <- d$XPos[j] + seq(-min(.28, .13 * (length(j) - 1L)), .02, length.out = length(j))
    }
  }
  if (raters$mode == "precision") {
    ok <- is.finite(d$Lower) & is.finite(d$Upper)
    if (any(ok)) layers <- c(layers, list(ggplot2::geom_segment(data = d[ok, ],
      ggplot2::aes(x = .data$XPos, xend = .data$XPos, y = .data$Lower, yend = .data$Upper),
      colour = "#576574", linewidth = .65)))
  }
  keys <- intersect(names(raters$styles), d$Status)
  for (key in keys) {
    layers <- c(layers, list(ggplot2::geom_point(data = d[d$Status == key, ],
      ggplot2::aes(x = .data$XPos, y = .data$Logit, fill = .data$Status),
      shape = raters$styles[[key]], size = 3.1, stroke = .55, colour = "#202934")))
  }
  layers <- c(layers, list(ggplot2::scale_fill_manual(name = NULL, values = raters$ink,
    breaks = keys, guide = ggplot2::guide_legend(ncol = min(3L, length(keys))))))
  list(layers = layers, labels = labels, keys = keys, limits = c(d$Lower, d$Upper), x = d$XPos)
}
