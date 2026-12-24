# Validate before coercion so recorded controls are the controls actually used.
.mfrm_validate_numerics <- function(quad_points, maxit, reltol, slope_prior_sd = NULL,
                                  facet_prior_sd = NULL, xtreme = 0) {
  scalar <- function(x) is.numeric(x) && !is.complex(x) && is.null(dim(x)) && length(x) == 1L && is.finite(x)
  if (!scalar(xtreme) || is.object(xtreme) || xtreme < 0)
    stop("`xtreme` must be one finite nonnegative number. Use 0 for no adjustment.", call. = FALSE)
  for (nm in c("quad_points", "maxit")) {
    x <- get(nm)
    lower <- if (nm == "quad_points") 5L else 1L
    if (!scalar(x) || x < lower || x > .Machine$integer.max || x != floor(x))
      stop("`", nm, "` must be a finite integer of at least ", lower, ".", call. = FALSE)
  }
  if (!scalar(reltol) || reltol <= 0)
    stop("`reltol` must be finite and positive.", call. = FALSE)
  for (nm in c("slope_prior_sd", "facet_prior_sd")) {
    x <- get(nm)
    if (!is.null(x) && (!scalar(x) || x <= 0))
      stop("`", nm, "` must be NULL or a finite positive scalar.", call. = FALSE)
  }
  invisible(NULL)
}

.mfrm_validate_interval_level <- function(level) {
  if (!is.numeric(level) || is.complex(level) || !is.null(dim(level)) || length(level) != 1L || !is.finite(level) || level <= 0 || level >= 1)
    stop("`level` must be a finite number strictly between zero and one.", call. = FALSE)
}

.mfrm_resolve_level <- function(level, alias = NULL, alias_name = "conf.level",
                                level_supplied = FALSE, alias_supplied = FALSE) {
  if (isTRUE(alias_supplied) && !is.null(alias)) {
    warning(warningCondition(
      sprintf("`%s` is deprecated in mfrmr 0.4.8; use `level` instead.", alias_name),
      class = "mfrm_deprecated_arg",
      call = NULL
    ))
    if (isTRUE(level_supplied) && !isTRUE(all.equal(level, alias))) {
      stop("Supply the same value when both `level` and `", alias_name, "` are provided.", call. = FALSE)
    }
    return(alias)
  }
  level
}

.mfrm_match_missing <- function(missing, choices = c("error", "omit")) {
  if (length(missing) == 1L && is.character(missing) && identical(missing, "fail")) {
    warning(warningCondition(
      "`missing = 'fail'` is deprecated in mfrmr 0.4.8; use `missing = 'error'` instead.",
      class = "mfrm_deprecated_arg",
      call = NULL
    ))
    return("error")
  }
  match.arg(missing, choices)
}

.mfrm_validate_rating_bound <- function(value, name) {
  if (!is.numeric(value) || is.object(value) || is.complex(value) || !is.null(dim(value)) ||
      length(value) != 1L || !is.finite(value) || value != round(value) ||
      abs(value) > .Machine$integer.max) {
    stop("`", name, "` must be one finite integer rubric score.", call. = FALSE)
  }
  as.double(value)
}

.mfrm_validate_count <- function(value, name, lower = 1L) {
  if (!is.numeric(value) || is.complex(value) || !is.null(dim(value)) ||
      length(value) != 1L || !is.finite(value) || value != floor(value) ||
      value < lower || value > .Machine$integer.max) {
    stop("`", name, "` must be a finite integer of at least ", lower, ".", call. = FALSE)
  }
  as.integer(value)
}

.mfrm_extract_weights <- function(data, weight = NULL) {
  if (is.null(weight)) return(rep(1.0, nrow(data)))
  w <- data[[weight]]
  if (is.factor(w) || is.object(w) || is.complex(w) || !is.null(dim(w)) ||
      (!is.numeric(w) && !all(is.na(w)))) {
    stop("The weight column must contain plain numeric observation weights; factor or character weights are not coerced.", call. = FALSE)
  }
  as.double(w)
}

.mfrm_validate_estimation_options <- function(model, method, integration, shrinkage, slope_prior_sd) {
  if (integration != "fixed" && method != "MML")
    stop("Automatic or adaptive quadrature applies only to MML.", call. = FALSE)
  if (method == "CML" && shrinkage == "laplace")
    stop("CML does not support Laplace facet regularization.", call. = FALSE)
  if (model != "GPCM" && !is.null(slope_prior_sd))
    stop("`slope_prior_sd` requires a GMFRM with estimated slopes.", call. = FALSE)
}

# Keys must be safe even when a lookup table contains just one of two
# distinct numbers that would print as the same label.
.mfrm_id_labels <- function(x, source) {
  if (!is.null(dim(x)) || is.list(x) || is.complex(x))
    stop(source, " must contain one ID per row. Supply a vector of labels.", call. = FALSE)
  labels <- as.character(x)
  if (is.double(x)) {
    rows <- which(!is.na(x) & !duplicated(x))
    printed <- labels[rows]
    if (!is.object(x) || identical(class(x), "AsIs")) {
      mark <- getOption("OutDec")
      if (!identical(mark, ".")) printed <- sub(mark, ".", printed, fixed = TRUE)
      parsed <- suppressWarnings(as.double(printed))
      values <- unclass(x)[rows]
      bad <- which(!is.finite(parsed) | abs(values) >= 2^53 | parsed != values)
    } else {
      # A class can supply its own nonnumeric labels (e.g. calendar dates).
      bad <- which(duplicated(printed))
    }
    if (length(bad))
      stop("Unsafe numeric ID in ", source, " at row ", rows[bad[1L]],
           ". Converting it to a label can lose precision and merge distinct IDs. ",
           "Import the original IDs as character strings in all matching tables.", call. = FALSE)
  }
  labels
}

.mfrm_normalize_ids <- function(data, ids) {
  trimmed <- integer(length(ids))
  names(trimmed) <- ids
  for (id in ids) {
    raw <- data[[id]]
    original <- .mfrm_id_labels(raw, paste0("`", id, "`"))
    label <- trimws(original)
    blank <- which(!is.na(label) & !nzchar(label))
    if (length(blank)) stop("Blank ", id, " ID at row ", blank[1L], ".", call. = FALSE)
    trimmed[id] <- sum(label != original, na.rm = TRUE)
    if (trimmed[id]) {
      if (is.factor(raw)) {
        levels(raw) <- trimws(levels(raw))
        data[[id]] <- raw
      } else data[[id]] <- label
    }
  }
  list(data = data, trimmed = trimmed)
}

# Reject semantic classes before conversion can expose dates, durations or
# the signed storage of a foreign integer type as ordinary ratings.
.mfrm_score_values <- function(x) {
  if (is.factor(x))
    stop("The score column must contain numeric rating values. Convert factor labels to numeric scores before calibration.", call. = FALSE)
  if (is.object(x) || !is.null(dim(x)) ||
      !typeof(x) %in% c("integer", "double", "character", "logical"))
    stop("The score column must be a plain vector of numeric rating values. Check dates, times and encoded integers before converting scores.", call. = FALSE)
  suppressWarnings(as.double(x))
}

.mfrm_check_columns <- function(data, columns, source = "the data") {
  dupes <- intersect(columns, names(data)[duplicated(names(data))])
  if (length(dupes))
    stop("Selected columns include duplicate names in ", source, ": ", paste(dupes, collapse = ", "),
         ". Rename columns so each name is unique.", call. = FALSE)
}

.mfrm_ingest_ratings <- function(data, person, facets, score, weight = NULL) {
  ids <- c(person, facets)
  .mfrm_check_columns(data, c(ids, score, weight))
  input <- .mfrm_normalize_ids(data, ids)
  data <- input$data
  raw <- data[[score]]
  y <- .mfrm_score_values(raw)
  bad <- which(is.nan(y) | is.infinite(y) | (is.na(y) & !is.na(raw) & nzchar(trimws(as.character(raw)))))
  if (length(bad)) stop("Invalid score in `", score, "`: ", length(bad), " row(s), first at row ", bad[1L],
                         " ('", raw[bad[1L]], "'). Supply finite integer scores.", call. = FALSE)
  if (any(abs(y - round(y)) > 1e-8 | abs(y) > .Machine$integer.max, na.rm = TRUE))
    stop("Observed scores must be integer-valued categories within R's integer range.", call. = FALSE)
  if (!is.numeric(raw)) data[[score]] <- y
  w <- .mfrm_extract_weights(data, weight)
  bad <- which(w < 0 | is.infinite(w) | is.nan(w))
  if (length(bad)) stop("Invalid observation weight at row ", bad[1L], " (", w[bad[1L]], "). Weights must be finite and nonnegative.", call. = FALSE)
  keep <- !is.na(y) & !is.na(w) & w > 0 & stats::complete.cases(data[ids])
  list(data = data, keep = keep, score = y, weights = w, trimmed = input$trimmed)
}

# One event per affected input field or additional person-facet observation.
.mfrm_row_events <- function(source, recoded, input, ids, score, weight, repeat_policy) {
  events <- list()
  add <- function(rows, column, reason) {
    if (length(rows)) events[[length(events) + 1L]] <<- data.frame(
      InputRow = rows, Column = column, Reason = reason, Retained = input$keep[rows])
  }
  for (nm in c(ids, score)) {
    sentinel <- !is.na(source[[nm]]) & is.na(recoded[[nm]])
    add(which(sentinel), nm, "missing_code")
    if (nm %in% ids) {
      add(which(is.na(recoded[[nm]]) & !sentinel), nm, "missing_id")
      if (input$trimmed[[nm]] > 0L)
        add(which(as.character(recoded[[nm]]) != as.character(input$data[[nm]])), nm, "trimmed_id")
    } else add(which(is.na(input$score) & !sentinel), nm, "missing_score")
  }
  if (!is.null(weight)) {
    add(which(is.na(input$weights)), weight, "missing_weight")
    add(which(input$weights == 0), weight, "zero_weight")
    add(which(input$keep & input$weights != 1), weight, "nonunit_weight")
  }
  kept <- which(input$keep)
  repeats <- duplicated(input$data[kept, ids, drop = FALSE])
  add(kept[repeats], NA_character_,
      if (repeat_policy == "independent") "independent_repeat" else "repeated_cell")
  if (!length(events)) return(data.frame(InputRow = integer(), Column = character(),
                                         Reason = character(), Retained = logical()))
  out <- do.call(rbind, events)
  out <- out[order(out$InputRow, out$Reason, out$Column), , drop = FALSE]
  rownames(out) <- NULL
  out
}

.mfrm_rating_rows <- function(data, person, facets, score, weight = NULL) {
  .mfrm_ingest_ratings(data, person, facets, score, weight)$keep
}

.mfrm_warn_score_gap <- function(scores, input_rows) {
  values <- sort(unique(scores))
  gaps <- which(diff(values) > 1)
  if (length(gaps)) {
    counts <- tabulate(match(scores, values), nbins = length(values))
    edges <- unique(c(gaps, gaps + 1L))
    singles <- values[edges[counts[edges] == 1L]]
    detail <- if (length(singles)) paste0(" Single ratings next to a gap: ",
      paste0(singles, " at input row ", input_rows[match(singles, scores)], collapse = ", "), ".")
    warning("Missing intermediate score categories. Preserved rubric codes. Observed score (count): ",
            paste0(values, " (", counts, ")", collapse = ", "), ".", detail, call. = FALSE)
  }
}
