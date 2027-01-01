# Keep the exact comparison rows (and their pre-specified family) across displays.
.mfrm_group_plot_args <- c("group_contrasts", "view", "level", "se_type", "per_page", "page", "ask")

.mfrm_group_plot <- function(fit, palette, base_size, group_contrasts = NULL,
                             view = c("forest", "support", "sensitivity"), level = .95,
                             se_type = c("model", "sandwich", "both"), rater_facet = NULL,
                             per_page = NULL, page = NULL, ask = TRUE) {
  if (is.null(fit)) stop("Fit a latent regression before requesting group contrasts.", call. = FALSE)
  view <- match.arg(view)
  se_type <- match.arg(se_type)
  both <- se_type == "both"
  if (both && view != "forest")
    stop("Use se_type = 'both' with the forest view.", call. = FALSE)
  if (view == "support" && (!is.null(per_page) || !is.null(page)))
    stop("The support view shows both observed ranges on a single page.", call. = FALSE)
  compute <- function(method) .mfrm_requested_groups(fit, group_contrasts, level, method, rater_facet)
  x <- compute(if (both) "model" else se_type)
  if (view == "support") return(.mfrm_group_support_plot(x, palette, base_size))
  .mfrm_group_forest(x, palette, base_size, if (both) compute("sandwich"),
                     view == "sensitivity", per_page, page, ask)
}

.mfrm_group_support_plot <- function(x, palette, base_size) {
  s <- attr(x, "support", exact = TRUE)
  pts <- attr(x, "points", exact = TRUE)
  covariate <- attr(x, "basis", exact = TRUE)$Covariate
  pts$Outside <- .mfrm_outside_overlap(pts$X, s$Minimum, s$Maximum)
  pts$Position <- ifelse(pts$Outside, "Outside overlap", "In overlap")
  s$Row <- c(3, 2)
  cols <- .mfrm_cvd_palette(4, palette)[c(1L, 2L)]
  p <- ggplot2::ggplot(pts, ggplot2::aes(x = .data$X)) + list(
    ggplot2::geom_segment(data = s, inherit.aes = FALSE, linewidth = 1.6, colour = cols[2L],
      ggplot2::aes(x = .data$Minimum, xend = .data$Maximum, y = .data$Row, yend = .data$Row)),
    ggplot2::geom_point(data = s, ggplot2::aes(x = .data$Minimum, y = .data$Row), colour = cols[2L], size = 3),
    ggplot2::geom_point(data = s, ggplot2::aes(x = .data$Maximum, y = .data$Row), colour = cols[2L], size = 3),
    ggplot2::geom_point(ggplot2::aes(y = 1, shape = .data$Position), colour = cols[1L], size = 3, stroke = 1.1),
    ggplot2::scale_shape_manual(values = c("In overlap" = 16, "Outside overlap" = 4)),
    ggplot2::scale_y_continuous(breaks = 1:3, limits = c(.6, 3.4),
      labels = c("Requested", rev(sprintf("%s (n = %d)", s$Group, s$Persons)))),
    ggplot2::labs(x = paste(covariate, "  (observed ranges and requested values)"), y = NULL, shape = NULL),
    .mfrm_gg_theme(base_size)
  )
  attr(p, "mfrm_notes") <- c("Ranges count people. A value inside both ranges may have little local support.",
    "Check the counts at each point. Any positive weight outside the overlap precludes standardization.")
  p
}

.mfrm_group_forest <- function(x, palette, base_size, second = NULL, sensitivity = FALSE,
                               per_page = NULL, page = NULL, ask = TRUE) {
  info <- attr(x, "basis", exact = TRUE)
  n <- nrow(x)
  target <- ifelse(x$Target == "same_x", paste(info$Covariate, "=", x$X),
                   ifelse(x$Target == "standardized", "Common weights", "Own group means"))
  target[x$Primary] <- paste0(target[x$Primary], " (primary)")
  # No coordinates (even zero) for a withheld comparison. The row label carries the reason.
  make_rows <- function(z, series, single) {
    data.frame(z, Index = seq_len(n), Series = series, SinglePerson = single)
  }
  if (sensitivity) {
    s <- attr(x, "sensitivity", exact = TRUE)
    if (is.null(s))
      stop("Sensitivity needs a completed split refit. Supply anchor_levels and anchor_reason.", call. = FALSE)
    anchors <- attr(x, "raters", exact = TRUE)
    first <- x
    first$Estimate <- s$AllShared
    first$Status <- s$AllSharedStatus
    d <- rbind(make_rows(first, "All shared", s$AllSharedSinglePerson),
               make_rows(x, "Specified", s$SpecifiedSinglePerson))
    d$Lower <- d$Upper <- d$SE <- NULL
    d$Difference <- rep(s$Difference, 2)
    interval <- paste0("Descriptive only (", x$SEType[1L], " SE checks)")
    note <- c(paste("Specified invariant raters", paste(anchors$Rater[anchors$Invariant], collapse = ", ")),
              "Changes use the same ratings. No test or interval for the change is available.")
  } else {
    rows <- function(z) make_rows(z, if (z$SEType[1] == "model") "Model" else "Person sandwich",
                                  attr(z, "single_person", exact = TRUE))
    d <- rows(x)
    if (!is.null(second)) d <- rbind(d, rows(second))
    family <- if (info$Adjustment == "bonferroni")
      sprintf("Bonferroni (m = %d)", info$FamilySize) else "pointwise"
    interval <- paste0(100 * x$Level[1L], "% ", family, " intervals")
    note <- c("Intervals condition on the observed rater panel. An interval crossing zero does not establish equivalence.",
              if (info$Refitted) "This comparison uses the specified invariant raters and a split refit.")
  }
  series <- unique(d$Series)
  reasons <- c(extrapolation = "outside overlap", single_person_link = "one linking person",
               single_person_regression = "one-person dependence", no_shared_rater = "no common rater",
               covariance_unavailable = "covariance unavailable")
  reason <- ifelse(d$Status %in% names(reasons), reasons[d$Status], gsub("_", " ", d$Status))
  status <- ifelse(d$Status != "provided", paste("Withheld,", reason),
                   ifelse(d$SinglePerson, "Relies on one person", ""))
  if (length(series) == 2L) {
    a <- status[seq_len(n)]
    b <- status[n + seq_len(n)]
    status <- ifelse(a == b, a,
      paste0(ifelse(nzchar(a), paste0(series[1L], "  ", a), ""),
             ifelse(nzchar(a) & nzchar(b), "\n", ""),
             ifelse(nzchar(b), paste0(series[2L], "  ", b), "")))
  }
  labels <- paste0(target, ifelse(nzchar(status), paste0("\n", status), ""))
  d$Row <- -d$Index
  if (length(series) == 2L)
    d$Row <- d$Row + ifelse(d$Series == series[1L], .14, -.14)
  d$Series <- factor(d$Series, levels = series)
  limits <- range(c(0, d$Estimate, d$Lower, d$Upper), finite = TRUE)
  if (!any(is.finite(d$Estimate))) limits <- c(-1, 1)
  p <- ggplot2::ggplot(d, ggplot2::aes(x = .data$Estimate, y = .data$Row,
                                          colour = .data$Series, shape = .data$Series)) + list(
    ggplot2::geom_vline(xintercept = 0, linetype = 2, colour = "grey45"),
    (if (sensitivity) ggplot2::geom_point(size = 2.6, na.rm = TRUE) else
       ggplot2::geom_pointrange(ggplot2::aes(xmin = .data$Lower, xmax = .data$Upper),
                                orientation = "y", na.rm = TRUE)),
    ggplot2::scale_x_continuous(limits = limits),
    ggplot2::scale_y_continuous(breaks = -seq_len(n), labels = labels, expand = ggplot2::expansion(add = .52)),
    ggplot2::scale_colour_manual(values = .mfrm_cvd_palette(4, palette)[seq_along(series)]),
    ggplot2::scale_shape_manual(values = c(16, 17)[seq_along(series)]),
    ggplot2::labs(x = paste0(x$Focal[1L], " minus ", x$Reference[1L], "  (logits)\n", interval),
                  colour = NULL, shape = NULL, y = NULL),
    .mfrm_gg_theme(base_size)
  )
  attr(p, "mfrm_notes") <- c(note, if (any(x$Target == "standardized"))
    "Common weights use one distribution. Own group means include group composition.")
  .mfrm_plot_pages(p, d$Index, per_page, page, ask, unit = "Comparisons")
}
