# Fixed pairs have a scheduled population even before any ratings exist.
# Keep their conditional comparison counts separate from general graph results.
.mfrm_check_pair_plan <- function(plan, data, person, facets, score, rater_facet,
                                  rating_min, rating_max, rating_levels = NULL) {
  if (!is.null(rating_levels)) {
    rating_min <- 0L
    rating_max <- length(rating_levels) - 1L
  }
  if (is.null(rater_facet)) rater_facet <- "Rater"
  if (!is.null(data) && (is.null(rating_min) || is.null(rating_max))) {
    stop("Set both rating_min and rating_max to the declared rubric bounds when supplying observed ratings (for example, rating_min = 0, rating_max = 2 or rating_min = 1, rating_max = 5).",
         call. = FALSE)
  }
  if (!is.null(rating_min)) rating_min <- .mfrm_validate_rating_bound(rating_min, "rating_min")
  if (!is.null(rating_max)) rating_max <- .mfrm_validate_rating_bound(rating_max, "rating_max")
  for (key in list(person, rater_facet, score)) {
    if (!is.character(key) || length(key) != 1L || !is.null(dim(key)) || is.na(key) || !nzchar(trimws(key)))
      stop("Use a single column name for each of person, rater_facet and score.", call. = FALSE)
  }
  ids <- c(RatingID = "RatingID", Person = unname(person), Group = "Group", Activity = "Activity",
           Task = "Task", Criterion = "Criterion", Rater = unname(rater_facet))
  if (anyDuplicated(c(ids, score, "Expected")))
    stop("Give each schedule field and the score its own column.", call. = FALSE)
  if (!is.null(facets) && (!is.character(facets) || length(facets) != 2L ||
                           !setequal(facets, c("Criterion", rater_facet))))
    stop("Omit facets with pair_plan, or name the rater and Criterion columns.", call. = FALSE)
  select <- function(x, fields, source) {
    if (!is.data.frame(x)) stop(source, " must be a data frame.", call. = FALSE)
    missing <- setdiff(fields, names(x))
    if (length(missing)) stop("Missing columns in ", source, " (", paste(missing, collapse = ", "),
                              "). Check the fixed-pair template in ?check_mfrm_connectivity.", call. = FALSE)
    .mfrm_check_columns(x, fields, source)
    x <- as.data.frame(x)[unname(fields)]
    names(x) <- names(fields)
    for (key in names(ids))
      x[[key]] <- .mfrm_id_labels(x[[key]], paste(source, ids[[key]]))
    x
  }
  if (is.null(data) && is.data.frame(plan) && score %in% names(plan) && any(!is.na(plan[[score]])))
    stop("pair_plan contains scores. Supply the ratings as data and the original schedule as pair_plan.",
         call. = FALSE)
  planned <- if ("Expected" %in% names(plan)) c(ids, Expected = "Expected") else ids
  plan <- select(plan, planned, "pair_plan")
  if (!is.null(data)) data <- select(data, c(ids, Score = unname(score)), "data")
  if (!is.null(data) && !is.null(rating_levels))
    data$Score <- .mfrm_rating_codes(data$Score, rating_levels)
  out <- .mfrm_ga_assignment(plan, data, rating_max, rating_min)
  if (!is.null(rating_levels)) {
    out$rating_min <- min(rating_levels)
    out$rating_max <- max(rating_levels)
    out$rating_levels <- rating_levels
    if (!is.null(data)) out$observed$categories$Score <- rating_levels[out$observed$categories$Score + 1L]
  }
  structure(out, class = "mfrm_pair_design")
}

as.data.frame.mfrm_pair_design <- function(x, row.names = NULL, optional = FALSE,
    component = c("comparisons", "records", "persons", "pairs", "raters", "rotation"), ...) {
  if (...length()) .mfrm_unused_arguments("as.data.frame()", ...names(), "Select a table with component.")
  component <- match.arg(component)
  extract <- function(z, stage) {
    tab <- switch(component,
      comparisons = z$comparisons,
      persons = z$locations$persons,
      pairs = z$locations$groups,
      raters = z$locations$raters,
      rotation = z$rotation)
    if (component == "rotation" && is.null(tab))
      stop("Rerun check_mfrm_connectivity() with the original pair_plan to check rotation.", call. = FALSE)
    if (component == "pairs") tab$Switched <- z$groups$Switched
    if (component == "persons") names(tab)[2:3] <- c("IndividualBlock", "ConversationBlock")
    data.frame(Stage = stage, tab, row.names = NULL)
  }
  if (component == "records") out <- x$records else {
    out <- extract(x$planned, "Planned")
    if (!is.null(x$observed)) out <- rbind(out, extract(x$observed, "Observed"))
  }
  if (!is.null(row.names)) row.names(out) <- row.names
  out
}

# Count the same contrasts at both stages. Block numbers can change after a
# reassignment, so intersect partitions by ID rather than by block label.
.mfrm_pair_stability <- function(object) {
  before <- object$planned$locations
  after <- object$observed$locations
  compare <- function(x, y, column = "Block") {
    a <- x[[column]]
    b <- y[[column]][match(x[[1L]], y[[1L]])]
    pairs <- function(z) if (anyNA(z)) NA_real_ else sum(choose(tabulate(z), 2))
    kept <- if (anyNA(a) || anyNA(b)) NA_real_ else pairs(.mfrm_group_id(data.frame(a, b)))
    c(Planned = pairs(a), Retained = kept, Lost = pairs(a) - kept,
      Gained = pairs(b) - kept, AddedRoster = pairs(y[[column]]) - pairs(b))
  }
  counts <- rbind(Individual = compare(before$persons, after$persons, "Individual"),
                  Conversation = compare(before$persons, after$persons, "Conversation"),
                  Pair = compare(before$groups, after$groups),
                  Rater = compare(before$raters, after$raters))
  data.frame(Target = rownames(counts), counts, row.names = NULL)
}

summary.mfrm_pair_design <- function(object, ...) {
  if (...length()) .mfrm_unused_arguments("summary()", ...names(), "Use as.data.frame() for individual tables.")
  z <- object$observed
  tasks <- data.frame(Stage = "Planned", object$planned$tasks)
  if (!is.null(z)) tasks <- rbind(tasks, data.frame(Stage = "Observed", z$tasks))
  structure(list(tasks = tasks, comparisons = as.data.frame(object),
                 stability = if (!is.null(z)) .mfrm_pair_stability(object),
                 review = if (is.null(z)) object$planned$review else object$review,
                 rotation = if (!is.null(object$planned$rotation))
                   as.data.frame(object, component = "rotation")),
            class = "summary.mfrm_pair_design")
}

.mfrm_print_rotation <- function(tab) {
  if (is.null(tab)) return(invisible(NULL))
  cat("\nRater switches between tasks\n")
  print(tab, row.names = FALSE)
  if (any(tab$Separation == "Not checked"))
    cat("Check that both raters each scored one partner per task, with one score per person per task\n",
        "and one criterion per task. See ?check_mfrm_connectivity.\n", sep = "")
  if (any(tab$Separation == "Detected"))
    cat('Find affected pairs with subset(as.data.frame(x, component = "pairs"), Stage == "Observed" & Switched).\n')
}

print.summary.mfrm_pair_design <- function(x, ...) {
  print(x$tasks, row.names = FALSE)
  .mfrm_print_rotation(x$rotation)
  cat("\nComparisons identifiable from assignments alone\n")
  print(x$comparisons, row.names = FALSE)
  if (!is.null(x$stability)) {
    cat("\nChanges in identifiable comparisons on the scheduled roster\n")
    print(x$stability, row.names = FALSE)
  }
  cat("Conversation comparisons apply to the scheduled partners and activity.\n",
      "A later conversation or a different partner requires additional evidence.\n", sep = "")
  if (length(x$review)) cat(x$review, sep = "\n")
  if (any(x$comparisons$Identifiable < x$comparisons$Total, na.rm = TRUE))
    cat('For each stage and target, compare IDs only in the same block.\n',
        'Use as.data.frame(x, component = "persons"), "pairs" or "raters" to find the IDs.\n', sep = "")
  invisible(x)
}

print.mfrm_pair_design <- function(x, ...) {
  cat(sprintf("Fixed pairs %d | People %d | Scheduled ratings %d\n",
              nrow(x$planned$groups), nrow(x$planned$members), sum(x$planned$tasks$Ratings)))
  gaps <- sum(x$records$Status == "planned_gap")
  if (gaps) cat(sprintf("Planned gaps %d (excluded from scheduled ratings)\n", gaps))
  z <- x$planned
  if (!is.null(x$observed)) {
    z <- x$observed
    status <- x$records$Status
    cat(sprintf("Scored %d | Missing records %d | Blank scores %d | Rater changes %d vs schedule\n",
                sum(status == "rated"), sum(status == "missing_record"),
                sum(status == "missing_score"), sum(x$records$Reassigned)))
  }
  if (!is.null(x$planned$rotation))
    .mfrm_print_rotation(as.data.frame(x, component = "rotation"))
  cat("\nComparisons identifiable from assignments alone\n")
  print(z$comparisons, row.names = FALSE)
  review <- if (is.null(x$observed)) z$review else x$review
  if (length(review)) {
    cat(review, sep = "\n")
    cat('Use as.data.frame(x, component = "records") to find the rating IDs.\n')
  }
  invisible(x)
}

plot.mfrm_pair_design <- function(x, ..., base_size = 11) {
  if (...length()) .mfrm_unused_arguments("plot()", ...names(), "Use plot(x) to compare fixed-pair assignments.")
  if (!is.numeric(base_size) || is.object(base_size) || length(base_size) != 1L ||
      !is.finite(base_size) || base_size <= 0)
    stop("base_size must be a positive number.", call. = FALSE)
  d <- as.data.frame(x)
  d$Target <- factor(d$Target, levels = rev(unique(d$Target)))
  d$Stage <- factor(d$Stage, levels = unique(d$Stage))
  d$Label <- ifelse(d$Total == 0, "No contrasts", ifelse(is.na(d$Identifiable), "Not checked",
                    paste(d$Identifiable, "/", d$Total)))
  separated <- identical(x$observed$rotation$Separation, "Detected")
  if (separated) {
    i <- d$Stage == "Observed" & d$Target == "Rater"
    d$Label[i] <- paste0(d$Label[i], "*")
  }
  d$Percent <- ifelse(d$Total > 0, 100 * d$Identifiable / d$Total, NA_real_)
  ggplot2::ggplot(d, ggplot2::aes(y = .data$Target)) + list(
    ggplot2::geom_col(ggplot2::aes(x = .data$Percent, fill = .data$Stage),
                      width = .56, orientation = "y", na.rm = TRUE),
    ggplot2::geom_text(ggplot2::aes(label = .data$Label), x = 104, hjust = 0,
                       size = base_size / 3.4),
    ggplot2::facet_wrap(~ Stage, ncol = 1),
    ggplot2::scale_fill_viridis_d(begin = .2, end = .62, guide = "none"),
    ggplot2::scale_y_discrete(labels = c(Individual = "Individual ability", Conversation = "Conversation",
                                        Pair = "Shared pair effect", Rater = "Rater severity")),
    ggplot2::scale_x_continuous(breaks = seq(0, 100, 25), expand = c(0, 0)),
    ggplot2::coord_cartesian(xlim = c(0, 100), clip = "off"),
    ggplot2::labs(x = "Comparisons identifiable from assignments (%)", y = NULL,
      caption = if (separated)
        "* Separation in switched pairs.\nWithhold the rater severity comparison."),
    .mfrm_gg_theme(base_size),
    ggplot2::theme(plot.margin = ggplot2::margin(8, 9 * base_size, 8, 8))
  )
}
