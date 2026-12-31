.mfrm_dff_decision <- function(status) {
  unname(c(excluded = "Excluded", unavailable = "Withheld", tested = "Tested",
           not_flagged = "No flag", flagged = "Flagged")[status])
}

.mfrm_dff_method_label <- function(method) {
  switch(method, mml_lrt = "MML LRT", cml_lrt = "CML LRT", mh = "MH",
         raju_welch = "RajuSA-Welch", logistic = "Logistic", method)
}

# Start with all screened levels. The test table can be empty or in a different order.
.mfrm_plot_dff_review <- function(screened, tb, eligibility, sign_note, palette, base_size,
                                  top_n = .Machine$integer.max, level = NULL,
                                  per_page = NULL, page = NULL, ask = TRUE, show_matching = FALSE) {
  if (!isTRUE(show_matching) && !isFALSE(show_matching))
    stop("show_matching must be TRUE or FALSE.", call. = FALSE)
  ov <- screened$overview
  multi <- identical(ov$Design, "multigroup") || "GroupsTotal" %in% names(eligibility)
  if (!multi && !all(c("Level", "PersonsRef", "PersonsFocal") %in% names(eligibility)))
    stop("Rerun DFF screening to save person counts for the review plot.", call. = FALSE)
  if (is.na(ov$Method) || is.na(ov$Adjustment))
    stop("Rerun DFF screening to verify the method and adjustment for the review plot.", call. = FALSE)
  adjust <- if (!ov$ElementsTested) "No tests" else if (identical(ov$Adjustment, "none")) {
    "Unadjusted p"
  } else sprintf("%s adjustment (%d tests)", if (identical(ov$Adjustment, "holm")) "Holm" else
                   ov$Adjustment, ov$AdjustmentN)
  if (multi) {
    if (show_matching)
      stop("show_matching applies only to two-group MH results.", call. = FALSE)
    d <- screened$screening
    at <- match(d$Level, eligibility$Level)
    tb <- as.data.frame(tb)
    i <- match(d$Level, tb$Level)
    d$GrpTxt <- sprintf("%d/%d", eligibility$GroupsObserved[at], eligibility$GroupsTotal[at])
    d$MinObsTxt <- as.character(eligibility$ObsMin[at])
    if ("InformativeObsMin" %in% names(eligibility))
      d$MinObsTxt <- as.character(eligibility$InformativeObsMin[at])
    max_abs <- if ("MaxAbsContrast" %in% names(tb)) tb$MaxAbsContrast[i] else rep(NA_real_, nrow(d))
    max_pair <- if ("MaxPair" %in% names(tb)) tb$MaxPair[i] else rep(NA_character_, nrow(d))
    d$Value <- ifelse(is.finite(max_abs),
      ifelse(!is.na(max_pair) & nzchar(max_pair),
             sprintf("%.2f (%s)", round(max_abs, 2) + 0, max_pair),
             sprintf("%.2f", round(max_abs, 2) + 0)), "-")
    d$pAdj <- (tb$pAdj %||% NA_real_)[i]
    d$P <- ifelse(!is.finite(d$pAdj), "-", ifelse(d$pAdj < .001, "<.001", sprintf("%.3f", d$pAdj)))
    near <- is.finite(d$pAdj) & d$P == "0.050" & d$pAdj != .05
    d$P[near] <- ifelse(d$pAdj[near] < .05, "<.050", ">.050")
    d$Decision <- .mfrm_dff_decision(d$Status)
    if (!is.null(level)) {
      if (!length(level) || !all(level %in% d$Level))
        stop("Choose level from the saved DFF elements.", call. = FALSE)
      d <- d[match(unique(level), d$Level), , drop = FALSE]
    }
    total <- nrow(d)
    d <- utils::head(d, .mfrm_validate_count(top_n, "top_n"))
    d$Row <- factor(d$Level, levels = rev(d$Level))
    cols <- c(1, 2, 3.6, 5.1, 6.2)
    headers <- c("Groups", "Min n", "Max |Diff| (Pair)",
                 if (identical(ov$Adjustment, "none")) "p" else "Adj. p", "Decision")
    if ("InformativeObsMin" %in% names(eligibility)) headers[2L] <- "Min CML ratings"
    text_size <- base_size / 3.5
    colours <- if (palette == "viridis") grDevices::hcl.colors(9, "viridis")[c(4, 1, 3, 3, 3)] else
      .mfrm_cvd_palette(3, palette)[c(1, 2, 3, 3, 3)]
    states <- c("not_flagged", "flagged", "unavailable", "excluded", "tested")
    method <- .mfrm_dff_method_label(ov$Method)
    p <- ggplot2::ggplot(d, ggplot2::aes(y = .data$Row)) +
      ggplot2::geom_text(ggplot2::aes(label = .data$GrpTxt), x = cols[1], size = text_size) +
      ggplot2::geom_text(ggplot2::aes(label = .data$MinObsTxt), x = cols[2], size = text_size) +
      ggplot2::geom_text(ggplot2::aes(label = .data$Value), x = cols[3], size = text_size) +
      ggplot2::geom_text(ggplot2::aes(label = .data$P), x = cols[4], size = text_size) +
      ggplot2::geom_text(ggplot2::aes(label = .data$Decision, colour = .data$Status),
                         x = cols[5], size = text_size, fontface = "bold") +
      ggplot2::scale_colour_manual(values = stats::setNames(colours, states)) +
      ggplot2::scale_x_continuous(limits = c(0.4, 6.9), breaks = cols, labels = headers,
                                  position = "top", expand = c(0, 0)) +
      ggplot2::labs(y = NULL, x = sprintf("%s   |   %s (%d groups: %s; omnibus)\n%s",
                                          method, ov$Facet, ov$GroupCount, ov$Groups, adjust)) +
      ggplot2::theme_classic(base_size = base_size) +
      ggplot2::theme(legend.position = "none", axis.ticks = ggplot2::element_blank(),
        axis.line.y = ggplot2::element_blank(),
        axis.text.y = ggplot2::element_text(colour = "grey15"),
        axis.text.x.top = ggplot2::element_text(face = "bold", colour = "grey15", margin = ggplot2::margin(b = 5)),
        axis.title.x = ggplot2::element_text(size = ggplot2::rel(.88), margin = ggplot2::margin(t = 7)))
    attr(p, "mfrm_notes") <- c(sign_note, .mfrm_dff_counts(ov),
                                unique(d$Reason[!is.na(d$Reason) & nzchar(d$Reason)]))
    return(.mfrm_plot_pages(p, seq_len(nrow(d)), per_page, page, ask, total))
  }
  tb <- as.data.frame(tb)
  d <- screened$screening
  at <- match(d$Level, eligibility$Level)
  d$PersonsRef <- eligibility$PersonsRef[at]
  d$PersonsFocal <- eligibility$PersonsFocal[at]
  # For MH, the number of people contributing can be smaller than the number rated.
  mh <- screened$mh_persons
  if (show_matching && !identical(ov$Method, "mh"))
    stop("show_matching requires an MH result.", call. = FALSE)
  show_used <- NROW(mh) > 0L && any(is.finite(mh$UsablePersons))
  show_cml <- all(c("InformativePersonsRef", "InformativePersonsFocal") %in% names(eligibility))
  for (side in c("Ref", "Focal")) {
    rated <- d[[paste0("Persons", side)]]
    label <- as.character(rated)
    if (show_cml) label <- paste0(eligibility[[paste0("InformativePersons", side)]][at], "/", rated)
    if (show_matching || show_used) {
      group <- if (side == "Ref") ov$Reference else ov$Focal
      g <- mh[mh$Group %in% group, , drop = FALSE]
      k <- match(d$Level, g$Level)
      used <- g$UsablePersons[k]
      if (show_matching) {
        matched <- g$MatchedPersons[k]
        excluded <- d$Status == "excluded"
        if (!all(c("Persons", "MatchedPersons", "UsablePersons") %in% names(g)) ||
            anyNA(k) || anyDuplicated(g$Level) ||
            !isTRUE(all(g$Persons[k] == rated, is.na(matched) == excluded, is.na(used) == excluded,
                        (used >= 0 & used <= matched & matched <= rated) | excluded)))
          stop("Rerun MH screening to save matching counts for every level and group.", call. = FALSE)
        # UsableRef and UsableFocal in the screening table count ratings, not people.
        d[[paste0("MatchedPersons", side)]] <- matched
        d[[paste0("UsablePersons", side)]] <- used
      }
      if (show_used) label <- paste0(ifelse(is.finite(used), used, "-"), "/", rated)
    }
    d[[paste0(side, "N")]] <- label
  }
  i <- match(d$Level, tb$Level)
  se <- if (any(is.finite(tb[["SandwichSE"]]))) "SandwichSE" else "SE"
  d$Est <- (tb$Contrast %||% NA_real_)[i]
  d$SE_use <- (tb[[se]] %||% NA_real_)[i]
  d$Low <- d$Est - .mfrm_z95 * d$SE_use
  d$High <- d$Est + .mfrm_z95 * d$SE_use
  d$pAdj <- (tb$pAdj %||% NA_real_)[i]
  d$Decision <- .mfrm_dff_decision(d$Status)
  why <- c(no_reference_ratings = "No ref. ratings", no_focal_ratings = "No focal ratings",
           no_selected_ratings = "No ratings", below_min_obs = "Below minimum",
           no_common_rating_plan = "No shared plan", no_common_strata = "No shared total",
           no_within_stratum_variation = "No variation", repeated_person_level = "Repeated ratings",
           population_location_constrained = "Check mean model",
           saved_split_refits_need_review = "Check refits", saved_mh_needs_refit = "Refit needed",
           saved_logistic_needs_refit = "Refit needed")
  reason <- unname(why[d$Reason])
  if (show_matching) {
    repeated <- grepl("repeated_person_level", d$Reason, fixed = TRUE)
    reason[repeated] <- why["repeated_person_level"]
    reason[is.na(reason) & d$Status == "unavailable"] <- "Check screening"
  }
  number <- function(x) sprintf("%.2f", round(x, 2) + 0)
  d$Value <- ifelse(is.finite(d$Low) & is.finite(d$High),
    sprintf("%s [%s, %s]", number(d$Est), number(d$Low), number(d$High)),
    ifelse(is.finite(d$Est), paste(number(d$Est), "[no CI]"), "-"))
  explain <- !is.na(reason) & !is.finite(d$Low)
  d$Value[explain] <- ifelse(is.finite(d$Est[explain]),
    paste(number(d$Est[explain]), reason[explain]), reason[explain])
  correction <- (tb[["CrossedExpected"]] %||% FALSE)[i] %in% TRUE
  d$Decision[correction] <- paste(d$Decision[correction], "*")
  d$P <- ifelse(!is.finite(d$pAdj), "-", ifelse(d$pAdj < .001, "<.001", sprintf("%.3f", d$pAdj)))
  # A rounded p near .05 should not appear to contradict its saved decision.
  near <- is.finite(d$pAdj) & d$P == "0.050" & d$pAdj != .05
  d$P[near] <- ifelse(d$pAdj[near] < .05, "<.050", ">.050")
  if (!is.null(level)) {
    if (!length(level) || !all(level %in% d$Level))
      stop("Choose level from the saved DFF elements.", call. = FALSE)
    d <- d[match(unique(level), d$Level), , drop = FALSE]
  }
  total <- nrow(d)
  d <- utils::head(d, .mfrm_validate_count(top_n, "top_n"))
  d$Row <- factor(d$Level, levels = rev(d$Level))

  # Reserve text columns on the same axis so rows and limits stay aligned across pages.
  has_points <- any(is.finite(d$Est))
  bounds <- range(c(0, d$Est, d$Low, d$High), finite = TRUE)
  if (!diff(bounds)) bounds <- c(-1, 1)
  span <- diff(bounds)
  ticks <- pretty(bounds, n = 4L)
  ticks <- ticks[ticks >= bounds[1] & ticks <= bounds[2]]
  cols <- bounds[1] + span * c(-.47, -.19, .5, 1.48, 1.98, 2.43)
  headers <- c("Ref. n", "Focal n", if (has_points) "Contrast" else "",
               if (has_points) "Estimate [95% CI]" else "Reason",
               if (identical(ov$Adjustment, "none")) "p" else "Adj. p", "Decision")
  if (show_matching) {
    stages <- bounds[1] + span * c(-1.61, -1.24, -.76, -.28)
    if (has_points && any(!is.finite(d$Low))) headers[4] <- "Estimate / reason"
    headers <- c("Group", "Rated", "Matched", "Usable", headers[-(1:2)])
  }
  method <- .mfrm_dff_method_label(ov$Method)
  groups <- sprintf("%s   |   Reference %s, focal %s", ov$Facet, ov$Reference, ov$Focal)
  direction <- if (!has_points) "No estimates" else if (identical(ov$Method, "mh")) {
    sub(" Positive means.*", "", sign_note %||% "Score points")
  } else sprintf("Focal - reference (%s)", ov$ContrastUnit)
  minimum <- if (is.finite(ov$MinObs)) sprintf("Minimum %d ratings per group.", ov$MinObs) else
    "Minimum ratings per group unavailable."
  detail <- if (any(is.finite(d$Low))) {
    sprintf("Unadjusted 95%% Wald intervals (%s). Decisions use the saved tests.",
            if (se == "SandwichSE") "sandwich SE" else "SE")
  } else paste(minimum, "No intervals available.")
  if (show_matching) {
    detail <- paste0(detail, "\nPeople matched on plan and total. Usable strata also require score variation.",
                     "\nA dash in a count column means matching was not assessed.",
                     if (any(is.finite(d$Low))) paste("", minimum))
  } else if (show_used) detail <- paste0(detail, "\nGroup n = contributing / rated. A dash means matching was not assessed.")
  if (show_cml) detail <- paste0(detail, "\nGroup n = people informing the CML split / people rated.")
  if (any(correction)) detail <- paste0(detail, "\n* Check the endpoint correction.")
  text_size <- base_size / 3.5
  colours <- if (palette == "viridis") grDevices::hcl.colors(9, "viridis")[c(4, 1, 3, 3, 3)] else
    .mfrm_cvd_palette(3, palette)[c(1, 2, 3, 3, 3)]
  states <- c("not_flagged", "flagged", "unavailable", "excluded", "tested")
  p <- ggplot2::ggplot(d, ggplot2::aes(y = .data$Row)) +
    ggplot2::geom_blank(ggplot2::aes(x = 0)) +
    (if (has_points) ggplot2::geom_vline(xintercept = 0, linetype = "dashed", colour = "grey55", linewidth = .35)) +
    ggplot2::geom_errorbar(ggplot2::aes(xmin = .data$Low, xmax = .data$High, colour = .data$Status),
                           orientation = "y", width = 0, linewidth = .65, na.rm = TRUE) +
    ggplot2::geom_point(ggplot2::aes(x = .data$Est, shape = .data$Status, colour = .data$Status),
                        size = 2.6, na.rm = TRUE) +
    (if (show_matching) .mfrm_matching_layers(d, stages, span, text_size, palette) else list(
      ggplot2::geom_text(ggplot2::aes(label = .data$RefN), x = cols[1], size = text_size),
      ggplot2::geom_text(ggplot2::aes(label = .data$FocalN), x = cols[2], size = text_size))) +
    ggplot2::geom_text(ggplot2::aes(label = .data$Value), x = cols[4], size = text_size) +
    ggplot2::geom_text(ggplot2::aes(label = .data$P), x = cols[5], size = text_size) +
    ggplot2::geom_text(ggplot2::aes(label = .data$Decision, colour = .data$Status),
                       x = cols[6], size = text_size, fontface = "bold") +
    ggplot2::scale_colour_manual(values = stats::setNames(colours, states)) +
    ggplot2::scale_shape_manual(values = stats::setNames(c(16, 17, 4, 4, 16), states)) +
    ggplot2::scale_x_continuous(limits = bounds[1] + span * c(if (show_matching) -1.77 else -.61, 2.74),
      breaks = ticks, expand = c(0, 0), sec.axis = ggplot2::dup_axis(name = NULL,
        breaks = if (show_matching) c(stages, cols[-(1:2)]) else cols, labels = headers)) +
    ggplot2::labs(y = NULL, x = paste(paste(method, groups, direction, sep = "   |   "),
                                     paste(adjust, detail, sep = "   |   "), sep = "\n")) +
    ggplot2::theme_classic(base_size = base_size) +
    ggplot2::theme(legend.position = "none", axis.ticks = ggplot2::element_blank(),
      axis.line.y = ggplot2::element_blank(),
      axis.text.x.bottom = if (!has_points) ggplot2::element_blank(),
      axis.text.y = ggplot2::element_text(colour = "grey15"),
      axis.text.x.top = ggplot2::element_text(face = "bold", colour = "grey15", margin = ggplot2::margin(b = 5)),
      axis.title.x = ggplot2::element_text(size = ggplot2::rel(.88), margin = ggplot2::margin(t = 7)))
  attr(p, "mfrm_notes") <- c(sign_note, .mfrm_dff_counts(ov), .mfrm_adjustment_note(tb),
                              unique(d$Reason[!is.na(d$Reason) & nzchar(d$Reason)]))
  .mfrm_plot_pages(p, seq_len(nrow(d)), per_page, page, ask, total)
}

# Keep both groups on the same level row. All bars use the maximum rated
# count across the selection, even when only a single page is requested.
.mfrm_matching_layers <- function(d, stages, span, size, palette) {
  scale <- .235 * span / max(1, d$PersonsRef, d$PersonsFocal)
  colours <- if (palette == "viridis") grDevices::hcl.colors(9, "viridis")[c(3, 5)] else
    .mfrm_cvd_palette(2, palette)
  group <- function(side, label, offset, colour) {
    pos <- ggplot2::position_nudge(y = offset)
    bar <- function(field, x) {
      start <- x - .18 * span
      list(
        ggplot2::geom_segment(ggplot2::aes(x = start, xend = start + scale * .data[[field]],
          yend = .data$Row), position = pos, linewidth = size * .7, colour = colour, na.rm = TRUE),
        ggplot2::geom_text(ggplot2::aes(label = ifelse(is.na(.data[[field]]), "-", .data[[field]])),
          x = x + .21 * span, hjust = 1, size = size, position = pos))
    }
    list(ggplot2::geom_text(x = stages[1], label = label, size = size, position = pos),
         bar(paste0("Persons", side), stages[2]),
         bar(paste0("MatchedPersons", side), stages[3]),
         bar(paste0("UsablePersons", side), stages[4]))
  }
  list(group("Ref", "Ref.", .19, colours[1]), group("Focal", "Focal", -.19, colours[2]))
}
