# Labels have no effect on the likelihood, grade order or facet signs.
.mfrm_direction <- function(x, levels, lo, hi) {
  if (is.null(x)) return(NULL)
  fields <- c("construct", "low_label", "high_label")
  if (!is.list(x) || is.data.frame(x) || anyDuplicated(names(x)) ||
      !all(fields %in% names(x)) || any(!names(x) %in% c(fields, "decision")))
    stop("Supply direction as a named list with construct, low_label, high_label and optional decision.", call. = FALSE)
  if (is.null(levels) && (is.null(lo) || is.null(hi)))
    stop("Declare both rating_min and rating_max or all rating_levels with direction. Observed endpoints can change across samples.", call. = FALSE)
  out <- lapply(x[fields], function(s) {
    if (!is.character(s) || length(s) != 1L || !is.null(dim(s)) || is.na(s) ||
        !nzchar(trimws(s)) || grepl("[[:cntrl:]<>]", s))
      stop("Use nonempty, single-line plain text for each direction label.", call. = FALSE)
    unname(trimws(s))
  })
  if (identical(out$low_label, out$high_label))
    stop("Use distinct low_label and high_label values for direction.", call. = FALSE)
  rule <- x[["decision"]] %||% "none"
  if (!is.character(rule) || length(rule) != 1L || !is.null(dim(rule)) ||
      !rule %in% c("none", "higher", "lower"))
    stop("Use direction$decision = 'none', 'higher' or 'lower'.", call. = FALSE)
  out$decision <- unname(rule)
  out
}

# Preserve the original decision even when the active labels are later lost.
# Unlabelled legacy fits keep their existing higher-passes convention.
.mfrm_attach_direction <- function(fit, direction) {
  .mfrm_check_direction(fit)
  if (!is.null(direction)) {
    fit$direction <- direction
    fit$rubric_at_fit <- direction
  }
  fit
}

.mfrm_check_direction <- function(fit) {
  original <- fit[["rubric_at_fit"]]
  if (!is.null(original) && !identical(original, fit[["direction"]]))
    stop("The saved direction is missing or has changed. Restore the original fit or refit with the intended rubric.",
         call. = FALSE)
  invisible(NULL)
}

.mfrm_lower_pass <- function(fit) {
  .mfrm_check_direction(fit)
  rule <- fit[["direction"]]$decision %||% "higher"
  if (identical(rule, "none"))
    stop("This rubric has direction$decision = 'none'. Omit cut_scores or explicitly choose 'higher' or 'lower' for a justified decision rule.", call. = FALSE)
  identical(rule, "lower")
}

.mfrm_direction_text <- function(x, grades, sign = NULL) {
  if (is.null(x)) return(NULL)
  c(sprintf("%s. %s = %s. %s = %s.", x$construct, min(grades), x$low_label, max(grades), x$high_label),
    paste0("Higher person measures point toward the high endpoint (", x$high_label, ")."),
    if (length(sign) == 1L && is.finite(sign))
      sprintf("A higher rater estimate predicts %s ratings (%s), other effects held constant.",
              if (sign < 0) "lower" else "higher", if (sign < 0) x$low_label else x$high_label),
    switch(x$decision,
      none = "No pass/fail rule. Rating order alone does not imply quality.",
      higher = "At a specified cut, Fair(M) at or above the cut passes.",
      lower = "At a specified cut, Fair(M) at or below the cut passes."))
}

# Explicit role assignments survive extraction, reattachment and serialization.
# Use name matching only if the calibration did not record a scorer.
.mfrm_rater_name <- function(fit, rater = NULL, required_by = NULL) {
  role <- fit[["workflow_rater"]]
  saved <- fit$encoding[["rating_records"]]$rater %||% role
  if (!is.null(saved) && ((!is.null(role) && !identical(role, saved)) ||
                          (!is.null(rater) && !identical(rater, saved))))
    stop("The fitted rater role ('", saved, "') and the selected rater facet must agree. ",
         "Check rating_records$rater and rater_facet.", call. = FALSE)
  rater %||% saved %||% infer_default_rater_facet(fit$encoding$base_facets, required_by)
}

# Changing a level can change the entire response curve. A binary scale
# has a single fixed step, even if a threshold facet was requested.
.mfrm_threshold_facets <- function(fit) {
  enc <- fit$encoding
  if (!isTRUE(enc$n_cat == 2L)) c(enc[["step_facet"]], names(enc$step_design$cells))
}

.mfrm_varying_facets <- function(fit) {
  unique(c(.mfrm_threshold_facets(fit), fit$encoding$slope_facets))
}

.mfrm_location_guidance <- function(fit) {
  steps <- .mfrm_threshold_facets(fit)
  slopes <- fit$encoding$slope_facets
  if (!length(steps) && !length(slopes)) return(NULL)
  paste(c(if (length(steps)) paste0("Thresholds can vary by ", paste(steps, collapse = " and "), "."),
          if (length(slopes)) paste0("Discrimination can vary by ", paste(slopes, collapse = " and "), "."),
          "For these facets, locations alone cannot rank expected ratings. The order can change with ability.",
          "Compare predictions at the same ability and the same levels of the other facets."), collapse = " ")
}

.mfrm_direction_note <- function(fit, rater = NULL) {
  if (is.null(fit[["direction"]])) return(NULL)
  enc <- fit$encoding
  rater <- .mfrm_rater_name(fit, rater)
  j <- match(rater, enc$base_facets)
  note <- .mfrm_direction_text(fit$direction, .mfrm_rating_values(enc), enc$facet_signs[j])
  if (length(note) == 4L && rater %in% .mfrm_varying_facets(fit))
    note[3L] <- "Rater locations alone cannot rank expected ratings. Compare predictions at the same ability and scoring conditions."
  note
}

.mfrm_allowed_grades <- function(n, groups, low, high) {
  allowed <- rep(FALSE, n)
  for (k in groups) allowed[seq.int(low[k] + 1L, high[k] + 1L)] <- TRUE
  allowed
}

# Pool only across ladders assigned to this rater. A grade forbidden on
# every assigned ladder must not be counted as unused.
.mfrm_use_by_rater <- function(raters, id, score, grades, source,
                               group = NULL, low = 0L, high = length(grades) - 1L,
                               steps = NULL, detail = FALSE) {
  if (!length(raters)) return(NULL)
  n <- length(grades)
  idx <- split(seq_along(id), factor(id, levels = seq_along(raters)))
  labels <- as.character(grades)
  limits <- function(x) paste(labels[range(which(x))], collapse = " to ")
  has_steps <- NROW(steps) && all(c("Supported", "Identified") %in% names(steps))
  if (has_steps) {
    ok <- !steps$Supported | steps$Identified %in% TRUE
    check <- colSums(matrix(!ok, nrow = n - 1L)) > 0L
  }
  result <- lapply(seq_along(idx), function(i) {
    rows <- idx[[i]]
    if (!length(rows)) return(NULL)
    groups <- if (is.null(group)) 1L else unique(group[rows])
    allowed <- .mfrm_allowed_grades(n, groups, low, high)
    counts <- tabulate(score[rows] + 1L, nbins = n)
    used <- counts > 0L
    unused <- allowed & !used
    if (detail) return(list(Rater = rep(raters[i], n), Grade = grades,
      Allowed = allowed, Count = counts, Status = ifelse(!allowed, "Outside rubric",
      ifelse(unused, "Unused", "Observed")), RangeSource = rep(source, n)))
    list(Rater = raters[i], Ratings = length(rows), RangeSource = source,
      Allowed = if (sum(allowed) == diff(range(which(allowed))) + 1L) limits(allowed)
                else paste(labels[allowed], collapse = ", "),
      Observed = limits(used), Used = sum(used), Permitted = sum(allowed),
      Unused = if (any(unused)) paste(labels[unused], collapse = ", ") else "None",
      Steps = if (!has_steps) "Not fitted" else if (any(check[groups])) "Review" else "Identified")
  })
  result <- Filter(Negate(is.null), result)
  if (!length(result)) return(NULL)
  fields <- names(result[[1L]])
  list2DF(stats::setNames(lapply(fields, function(field)
    unlist(lapply(result, "[[", field), use.names = FALSE)), fields))
}

.mfrm_category_use <- function(fit, rater = NULL, detail = FALSE) {
  if (is.null(fit)) return(NULL)
  e <- fit$encoding
  rater <- .mfrm_rater_name(fit, rater)
  if (!length(rater)) return(NULL)
  # A saved calibration can lack retained marks. Empty counts would
  # incorrectly describe every permitted grade as unused.
  score <- e[["score0"]]
  if (!length(score) || length(score) != NROW(e$facet_mat0) || anyNA(score)) {
    if (detail) stop("Retained scores are unavailable. Refit from the original ratings to inspect category use.", call. = FALSE)
    return(NULL)
  }
  j <- match(rater, e$base_facets)
  if (length(j) != 1L || is.na(j)) stop("Specify a fitted rater facet.", call. = FALSE)
  .mfrm_use_by_rater(e$facet_levels[[j]], e$facet_mat0[, j] + 1L, score,
    .mfrm_rating_values(e), .mfrm_rating_range_source(fit), e$step_group0 + 1L,
    e$step_cat_min, e$step_cat_max, fit$steps, detail)
}

.mfrm_use_note <- function(tab) {
  if (!NROW(tab)) return(NULL)
  c(if (any(tab$RangeSource != "declared", na.rm = TRUE))
      "At least one endpoint was inferred. Declare the full rubric before comparing samples.",
    if (any(tab$Used < tab$Permitted))
      "Unused grades were allowed. Keep the rubric fixed and check shared assignments before comparing raters.",
    if (any(tab$Steps == "Review"))
      "Some permitted steps are unidentified even if optimization converged. Inspect fit$steps and fit$readiness$reason_codes.")
}

.mfrm_print_rubric <- function(notes, tab, n = 6L) {
  if (length(notes)) cat(strwrap(notes, width = 82L), sep = "\n")
  if (NROW(tab) && (length(notes) || any(tab$Used < tab$Permitted) || any(tab$Steps == "Review"))) {
    cat("Category use by rater (retained rows)\n")
    print(utils::head(tab, n), row.names = FALSE)
    if (nrow(tab) > n) cat("Showing", n, "of", nrow(tab), "raters. See summary(x)$category_use.\n")
    msg <- .mfrm_use_note(tab)
    if (length(msg)) cat(strwrap(msg, width = 82L), sep = "\n")
  }
}

.mfrm_workflow_direction <- function(wf) {
  sp <- wf$spec
  if (!is.null(wf$fit)) return(.mfrm_direction_note(wf$fit, sp$rater_facet))
  .mfrm_direction_text(sp[["direction"]], sp$rating_levels %||% c(sp$rating_min, sp$rating_max))
}

.mfrm_rubric_plot <- function(fit, rater, base_size) {
  d <- .mfrm_category_use(fit, rater, detail = TRUE)
  if (!NROW(d)) stop("Supply facet with the name of the column identifying raters.", call. = FALSE)
  d$Rater <- factor(d$Rater, levels = rev(unique(d$Rater)))
  d$Category <- factor(d$Grade, levels = unique(d$Grade))
  d$Fill <- ifelse(d$Count > 0L, d$Count, NA_real_)
  d$Label <- ifelse(d$Allowed, as.character(d$Count), "x")
  d$Ink <- ifelse(d$Allowed & d$Count > 0L & d$Count < 0.54 * max(d$Count),
                  "white", "#172839")
  note <- c("Counts are retained ratings. Zero means allowed but unused. An x marks a grade outside the rubric.",
            .mfrm_use_note(.mfrm_category_use(fit, rater)))
  legend <- if (any(!d$Allowed)) "    x = outside the rubric" else ""
  cap <- paste0("0 = allowed but unused", legend, ". Counts are retained ratings.")
  if (any(d$RangeSource != "declared", na.rm = TRUE))
    cap <- paste(cap, "Check inferred endpoints.")
  p <- ggplot2::ggplot(d, ggplot2::aes(x = .data$Category, y = .data$Rater)) + list(
    ggplot2::geom_tile(ggplot2::aes(fill = .data$Fill), width = 0.96, height = 0.93),
    ggplot2::geom_text(ggplot2::aes(label = .data$Label, colour = .data$Ink), size = base_size * .34),
    ggplot2::scale_colour_identity(),
    ggplot2::scale_fill_viridis_c(limits = c(0, max(d$Count)), na.value = "#eef2f4", guide = "none"),
    ggplot2::scale_x_discrete(expand = ggplot2::expansion(add = 0.5)),
    ggplot2::scale_y_discrete(expand = ggplot2::expansion(add = 0.5)),
    ggplot2::labs(x = "Rubric grade", y = "Rater", caption = cap),
    ggplot2::theme_classic(base_size = base_size),
    ggplot2::theme(axis.line = ggplot2::element_blank(), axis.ticks = ggplot2::element_blank(),
      axis.text = ggplot2::element_text(colour = "#172839"),
      plot.caption = ggplot2::element_text(hjust = 0, colour = "#475569"))
  )
  attr(p, "mfrm_notes") <- note
  p
}

.mfrm_orient_plot <- function(p, fit, type, rater = NULL) {
  if (!inherits(p, "ggplot") || is.null(fit[["direction"]]) ||
      !is.null(attr(p, "mfrm_direction", exact = TRUE))) return(p)
  notes <- .mfrm_direction_note(fit, rater)
  if (type %in% c("raters", "pathway")) {
    axis <- sub("^Rater (Severity|Leniency)", "Rater location", p$labels$y)
    if (length(axis)) p <- p + ggplot2::labs(y = axis)
  }
  if (type == "persons")
    p <- p + ggplot2::labs(y = paste(fit$direction$construct, "Fair(M)"))
  if (type == "category_use") p <- p + ggplot2::labs(x = fit$direction$construct)
  lines <- c(notes[1L], if (type %in% c("raters","pathway","wright","drift","dff_contrast",
               "dff_pairwise","facet_precision") && length(notes) == 4L) notes[3L],
             if (type %in% c("persons","cut_sensitivity")) utils::tail(notes, 1L))
  caption <- paste(c(strwrap(lines, width = 78L), p$labels$caption), collapse = "\n")
  p <- p + list(
    ggplot2::labs(caption = caption),
    ggplot2::theme(plot.caption = ggplot2::element_text(hjust = 0, colour = "#475569", size = ggplot2::rel(.8)))
  )
  attr(p, "mfrm_direction") <- notes
  p
}

.mfrm_rating_flag <- function(flag) {
  flag[flag %in% "Markedly Severe"] <- "Lower expected ratings"
  flag[flag %in% "Markedly Lenient"] <- "Higher expected ratings"
  flag
}

.mfrm_unused_step_note <- function(fit) {
  missing <- fit$step_support_audit$unobserved_by_group
  groups <- which(lengths(missing) > 0L)
  if (!length(groups) || !length(names(missing))) return(NULL)
  shown <- utils::head(groups, 6L)
  grades <- .mfrm_rating_values(fit)
  c(vapply(shown, function(g) sprintf("Unused categories for %s include %s.",
    names(missing)[g], paste(grades[missing[[g]] + 1L], collapse = ", ")), character(1), USE.NAMES = FALSE),
    if (length(shown) < length(groups)) "Inspect the remaining groups in fit$step_support_audit$unobserved_by_group.")
}
