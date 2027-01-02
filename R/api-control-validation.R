.mfrm_finite_scalar <- function(x) {
  is.numeric(x) && !is.complex(x) && is.null(dim(x)) && length(x) == 1L && is.finite(x)
}

# Validate before coercion so recorded controls are the controls actually used.
.mfrm_validate_numerics <- function(quad_points, maxit, reltol, slope_prior_sd = NULL,
                                  facet_prior_sd = NULL, xtreme = 0) {
  if (!.mfrm_finite_scalar(xtreme) || is.object(xtreme) || xtreme < 0)
    stop("`xtreme` must be one finite nonnegative number. Use 0 for no adjustment.", call. = FALSE)
  for (nm in c("quad_points", "maxit")) {
    x <- get(nm)
    lower <- if (nm == "quad_points") 5L else 1L
    if (!.mfrm_finite_scalar(x) || x < lower || x > .Machine$integer.max || x != floor(x))
      stop("`", nm, "` must be a finite integer of at least ", lower, ".", call. = FALSE)
  }
  if (!.mfrm_finite_scalar(reltol) || reltol <= 0)
    stop("`reltol` must be finite and positive.", call. = FALSE)
  for (nm in c("slope_prior_sd", "facet_prior_sd")) {
    x <- get(nm)
    if (!is.null(x) && (!.mfrm_finite_scalar(x) || x <= 0))
      stop("`", nm, "` must be NULL or a finite positive scalar.", call. = FALSE)
  }
  invisible(NULL)
}

.mfrm_validate_interval_level <- function(level) {
  if (!.mfrm_finite_scalar(level) || level <= 0 || level >= 1)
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
  if (!.mfrm_finite_scalar(value) || value != floor(value) ||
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

.mfrm_validate_estimation_options <- function(model, method, integration, shrinkage, slope_prior_sd,
                                              slope_facet, slope_reference, slope_type,
                                              population_formula, person_data, person_id, population_sd) {
  if (integration != "fixed" && method != "MML")
    stop("Automatic or adaptive quadrature applies only to MML.", call. = FALSE)
  if (method == "CML" && shrinkage == "laplace")
    stop("CML does not support Laplace facet regularization.", call. = FALSE)
  if (model != "GPCM" && !is.null(slope_prior_sd))
    stop("`slope_prior_sd` requires a GMFRM with estimated slopes.", call. = FALSE)
  if (model != "GPCM" && (!is.null(slope_facet) || !is.null(slope_reference) ||
                          slope_type != "full_predictor"))
    stop("`slope_facet`, `slope_reference` and `slope_type = 'ability_only'` require ",
         "`model = 'GPCM'` (GMFRM). RSM and PCM use unit slopes.", call. = FALSE)
  if (method != "MML" && (!is.null(population_formula) || !is.null(person_data) ||
                          !is.null(person_id) || !is.null(population_sd)))
    stop("`population_formula`, `person_data`, `person_id` and `population_sd` require ",
         "`method = 'MML'`. Remove population settings for ", method, ".", call. = FALSE)
}

# Keys must be safe even when a lookup table contains just one of two
# distinct numbers that would print as the same label.
.mfrm_id_labels <- function(x, source) {
  if (!is.null(dim(x)) || is.list(x) || is.complex(x))
    stop(source, " must contain one ID per row. Supply a vector of labels.", call. = FALSE)
  if (is.double(x)) {
    rows <- which(!is.na(x) & !duplicated(x))
    if (!is.object(x) || identical(class(x), "AsIs")) {
      # A numeric key must be invariant to scipen, OutDec and integer storage.
      values <- unclass(x)[rows]
      values[values == 0] <- 0  # canonicalize negative zero
      printed <- sprintf("%.15g", values)
      parsed <- suppressWarnings(as.double(printed))
      bad <- which(!is.finite(parsed) | abs(values) >= 2^53 | parsed != values)
      labels <- printed[match(x, values)]
    } else {
      # A class can supply its own nonnumeric labels (e.g. calendar dates).
      labels <- as.character(x)
      bad <- which(duplicated(labels[rows]))
    }
    if (length(bad))
      stop("Unsafe numeric ID in ", source, " at row ", rows[bad[1L]],
           ". Converting it to a label can lose precision and merge distinct IDs. ",
           "Import the original IDs as character strings in all matching tables.", call. = FALSE)
  } else labels <- as.character(x)
  labels
}

.mfrm_normalize_ids <- function(data, ids, warn = FALSE) {
  trimmed <- integer(length(ids))
  names(trimmed) <- ids
  for (id in ids) {
    raw <- data[[id]]
    # Plain integers and logicals have no whitespace or blank labels.
    if (!is.object(raw) && is.null(dim(raw)) && (is.integer(raw) || is.logical(raw))) next
    original <- .mfrm_id_labels(raw, paste0("`", id, "`"))
    if (is.double(raw) && (!is.object(raw) || identical(class(raw), "AsIs"))) {
      # Numeric keys have already passed the round-trip check.
      data[[id]] <- original
      next
    }
    # Check repeated printable ASCII keys once. Other labels still go
    # through trimws() with their original ordering, encodings and classes.
    if (is.character(original) && !is.object(original) &&
        !any(grepl("^$|[^!-~]", unique(original), perl = TRUE, useBytes = TRUE))) next
    label <- trimws(original)
    blank <- which(!is.na(label) & !nzchar(label))
    if (length(blank)) stop("Blank ", id, " ID at row ", blank[1L],
                            ". Supply nonmissing, nonblank labels.", call. = FALSE)
    trimmed[id] <- sum(label != original, na.rm = TRUE)
    if (trimmed[id]) {
      if (is.factor(raw)) {
        levels(raw) <- trimws(levels(raw))
        data[[id]] <- raw
      } else data[[id]] <- label
    }
  }
  if (warn && any(trimmed > 0L))
    warning("Trimmed whitespace in rating IDs: ", paste(names(trimmed)[trimmed > 0L], collapse = ", "),
            ".", call. = FALSE)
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

.mfrm_integer_grade <- function(y) abs(y - round(y)) <= 1e-8 & abs(y) <= .Machine$integer.max

.mfrm_ingest_ratings <- function(data, person, facets, score, weight = NULL, rating_levels = NULL) {
  ids <- c(person, facets)
  .mfrm_check_columns(data, c(ids, score, weight))
  input <- .mfrm_normalize_ids(data, ids)
  data <- input$data
  raw <- data[[score]]
  y <- if (is.null(rating_levels)) .mfrm_score_values(raw) else .mfrm_rating_codes(raw, rating_levels)
  invalid <- is.nan(y) | is.infinite(y)
  if (anyNA(y)) invalid <- invalid | (is.na(y) & !is.na(raw) & nzchar(trimws(as.character(raw))))
  bad <- which(invalid)
  if (length(bad)) stop("Invalid score in `", score, "`: ", length(bad), " row(s), first at row ", bad[1L],
                         " ('", raw[bad[1L]], "'). Supply finite integer scores.", call. = FALSE)
  if (any(!.mfrm_integer_grade(y), na.rm = TRUE))
    stop("Observed scores must be integer-valued categories within R's integer range. ",
         "For ordered decimal grades, supply the full rubric in rating_levels.", call. = FALSE)
  if (!is.numeric(raw) || !is.null(rating_levels)) data[[score]] <- y
  w <- .mfrm_extract_weights(data, weight)
  bad <- which(w < 0 | is.infinite(w) | is.nan(w))
  if (length(bad)) stop("Invalid observation weight at row ", bad[1L], " (", w[bad[1L]], "). Weights must be finite and nonnegative.", call. = FALSE)
  keep <- !is.na(y) & !is.na(w) & w > 0 & stats::complete.cases(data[ids])
  list(data = data, keep = keep, score = y, weights = w, trimmed = input$trimmed)
}

# Independence is an assumption about occasions, never inferred from score
# agreement. Use normalized IDs and only rows entering this person's likelihood.
.mfrm_review_scoring_repeats <- function(out, data, ids, policy, warn = TRUE) {
  if (identical(policy, "independent") || !nrow(data)) return(out)
  repeated <- .mfrm_cell_duplicates(data[ids])
  if (!any(repeated)) return(out)
  held <- out$Person %in% data[[ids[1L]]][repeated]
  if (warn)
    warning("Repeated rating cells in incoming data. Scores withheld for ", sum(held),
            " person(s). Check the rating occasions and the calibration's repeated_ratings setting.",
            call. = FALSE)
  fields <- setdiff(names(out), c("Person", "ObsCount", "InCalibration", "Status"))
  for (field in fields) out[[field]][held] <- NA_real_
  if (is.null(out$Status)) out$Status <- rep(NA_character_, nrow(out))
  reason <- "repeated_rating_cells_require_review"
  other <- held & !is.na(out$Status) & out$Status != "converged"
  out$Status[held & !other] <- reason
  out$Status[other] <- paste(out$Status[other], reason, sep = "; ")
  out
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
  cells <- if (all(input$keep) && identical(class(input$data), "data.frame"))
    input$data[ids] else input$data[kept, ids, drop = FALSE]
  repeats <- .mfrm_cell_duplicates(cells)
  add(kept[repeats], NA_character_,
      if (identical(repeat_policy, "independent")) "independent_repeat" else "repeated_cell")
  if (!length(events)) return(list2DF(list(InputRow = integer(), Column = character(),
                                          Reason = character(), Retained = logical())))
  out <- do.call(rbind, events)
  out <- out[order(out$InputRow, out$Reason, out$Column), , drop = FALSE]
  rownames(out) <- NULL
  out
}

.mfrm_rating_rows <- function(data, person, facets, score, weight = NULL) {
  .mfrm_ingest_ratings(data, person, facets, score, weight)$keep
}

.mfrm_missing_rule <- function(x) {
  if (isTRUE(x) || (is.character(x) && length(x) == 1L && identical(tolower(x), "default")))
    return(list(score_only = TRUE, scope = "default_score_only",
                codes = c("99", "999", "-1", "N", "NA", "n/a", ".", "")))
  only <- is.list(x)
  if (only) {
    if (!identical(names(x), "score") || !is.atomic(x$score) || !is.null(dim(x$score)) ||
        !length(x$score) || anyNA(x$score))
      stop("For score-only missing codes use missing_codes = list(score = c(99, 999)).", call. = FALSE)
    x <- x$score
  }
  if (is.numeric(x)) {
    # Use the same spelling as plain numeric IDs where it is lossless.
    short <- sprintf("%.15g", x)
    more <- which(as.double(short) != x)
    short[more] <- sprintf("%.17g", x[more])
    x <- short
  }
  list(score_only = only, scope = if (only) "explicit_score_only" else "explicit_all_model_columns",
       codes = as.character(x))
}

.mfrm_recode_fit_input <- function(data, person, facets, score, missing_codes, warn_ids = FALSE) {
  if (is.null(missing_codes) || isFALSE(missing_codes)) {
    attr(data, "mfrm_missing_recoding") <- NULL
    return(data)
  }
  rule <- .mfrm_missing_rule(missing_codes)
  recode_cols <- c(person, facets, score)
  applied_cols <- if (rule$score_only) score else recode_cols
  recoded <- recode_missing_codes(data, columns = applied_cols, codes = rule$codes, score_column = score)
  applied_audit <- attr(recoded, "mfrm_missing_recoding", exact = TRUE)
  missing_audit <- data.frame(
    Column = recode_cols,
    Replaced = 0L,
    Scope = ifelse(
      recode_cols %in% applied_cols,
      rule$scope,
      "identifier_preserved_by_default"
    ),
    stringsAsFactors = FALSE
  )
  if (is.data.frame(applied_audit) && nrow(applied_audit) > 0L) {
    matched <- match(applied_audit$Column, missing_audit$Column)
    keep <- !is.na(matched)
    missing_audit$Replaced[matched[keep]] <- as.integer(applied_audit$Replaced[keep])
  }
  if (warn_ids && !rule$score_only) {
    lost <- setdiff(missing_audit$Column[missing_audit$Replaced > 0L], score)
    if (length(lost)) {
      fields <- vapply(lost, function(id) {
        selected <- !is.na(data[[id]]) & is.na(recoded[[id]])
        labels <- unique(as.character(data[[id]][selected]))
        paste0(id, " [", paste(utils::head(labels, 5L), collapse = ", "),
               if (length(labels) > 5L) ", ...", "] (", sum(selected), if (sum(selected) == 1L) " row)" else " rows)")
      }, "")
      warning("Explicit missing codes remove IDs: ", paste(fields, collapse = "; "),
              ". To keep these IDs, use missing_codes = list(score = ...) for scores only.", call. = FALSE)
    }
  }
  attr(recoded, "mfrm_missing_recoding") <- missing_audit
  recoded
}

.mfrm_check_category_span <- function(scores, rmin, rmax,
                                      rmin_declared = FALSE,
                                      rmax_declared = FALSE,
                                      input_rows = NULL,
                                      missing_codes = NULL,
                                      mode = c("error", "warn"),
                                      caller = "fit_mfrm()",
                                      max_undeclared_sparse_cat = 25L,
                                      max_declared_sparse_cat = 50L) {
  mode <- match.arg(mode)
  n_cat <- as.double(rmax) - as.double(rmin) + 1.0
  scores_int <- as.integer(round(scores))
  obs_vals <- sort(unique(scores_int))
  n_obs_cat <- length(obs_vals)
  max_gap <- if (n_obs_cat >= 2L) max(diff(as.double(obs_vals))) else 0
  obs_density <- if (n_cat > 0) n_obs_cat / n_cat else 1

  sentinel_pool <- c(-9999L, -999L, -99L, -9L, -1L, 99L, 999L, 9999L)
  gapped_sentinels <- integer(0)
  if (n_obs_cat >= 2L) {
    cand <- intersect(obs_vals, sentinel_pool)
    for (v in cand) {
      nearest <- min(abs(as.double(obs_vals[obs_vals != v]) - as.double(v)))
      if (nearest >= 5) gapped_sentinels <- c(gapped_sentinels, v)
    }
  }

  undeclared <- !isTRUE(rmin_declared) || !isTRUE(rmax_declared)
  cond_undeclared <- undeclared && (
    length(gapped_sentinels) > 0L ||
      (n_cat > max_undeclared_sparse_cat && (max_gap >= 5 || obs_density < 0.5))
  )
  cond_declared <- isTRUE(rmin_declared) && isTRUE(rmax_declared) &&
    is.finite(max_declared_sparse_cat) &&
    n_cat > max_declared_sparse_cat && obs_density < 0.25

  if (!cond_undeclared && !cond_declared) return(invisible(NULL))

  sentinel_txt <- ""
  if (length(gapped_sentinels) > 0L) {
    parts <- vapply(gapped_sentinels, function(v) {
      hits <- which(scores_int == v)
      row_note <- if (!is.null(input_rows) && length(input_rows) == length(scores_int)) {
        sprintf(", first input row %d", input_rows[hits[1L]])
      } else ""
      sprintf("%d (%d row(s)%s)", v, length(hits), row_note)
    }, character(1))
    sentinel_txt <- paste0(
      " Suspected undeclared missing-value code(s): ", paste(parts, collapse = ", "), "."
    )
  }

  action_txt <- if (grepl("testlet|drift", caller)) {
    " Replace missing scores with NA before fitting and check the declared rating scale."
  } else if (cond_declared) {
    paste0(
      " If these values are missing-value codes, supply `missing_codes = TRUE` or `missing_codes = list(score = 99)` for score-only recoding.",
      " If a genuinely wide, sparse rubric is intended, raise `control = list(max_categories = ...)`."
    )
  } else {
    paste0(
      " If these values represent missing data, supply `missing_codes = TRUE` or `missing_codes = list(score = 99)`",
      " (or replace them with `NA` before calling ", caller, ").",
      " If a wide rubric is genuinely intended, supply both `rating_min` and `rating_max` explicitly."
    )
  }

  msg <- sprintf(
    paste0(
      "%s %s before estimation: inferred/declared scale [%d, %d] spans %d categories ",
      "with only %d observed category value(s) (max gap %d).%s%s"
    ),
    caller, if (identical(mode, "error")) "halted" else "detected an issue",
    as.integer(round(rmin)), as.integer(round(rmax)), as.integer(round(n_cat)),
    as.integer(n_obs_cat), as.integer(round(max_gap)), sentinel_txt, action_txt
  )

  if (identical(mode, "error")) {
    stop(errorCondition(msg, class = "mfrm_category_span"))
  }
  warning(msg, call. = FALSE)
  invisible(msg)
}

.mfrm_validate_max_categories <- function(x) {
  if (is.null(x)) return(50L)
  if (!is.numeric(x) || is.complex(x) || is.object(x) || !is.null(dim(x)) || length(x) != 1L || is.na(x)) {
    stop("`max_categories` must be a single positive integer or `Inf`.", call. = FALSE)
  }
  if (is.infinite(x) && x > 0) return(Inf)
  if (!is.finite(x) || x < 2 || x != floor(x) || x > .Machine$integer.max) {
    stop("`max_categories` must be an integer >= 2 or `Inf`.", call. = FALSE)
  }
  as.integer(x)
}

# Single shared ratings preparation core used by both prepare_mfrm_data()
# (describe_mfrm_data()) and .mfrm_encode_dataset() (fit_mfrm(),
# check_mfrm_connectivity(), and mfrm_batch_fit()).
.mfrm_prepare_ratings_core <- function(data,
                                       person,
                                       facets,
                                       score,
                                       weight = NULL,
                                       rating_min = NULL,
                                       rating_max = NULL,
                                       rating_min_declared = !is.null(rating_min),
                                       rating_max_declared = !is.null(rating_max),
                                       category_support = NULL,
                                       step_owner = NULL,
                                       missing_codes = NULL,
                                       repeated_ratings = c("review", "independent"),
                                       validate_reserved_facets = FALSE,
                                       allow_single_category = TRUE,
                                       span_mode = c("error", "warn"),
                                       check_span = TRUE,
                                       max_declared_sparse_cat = 50L,
                                       caller = "fit_mfrm()", rating_levels = NULL) {
  rating_levels <- .mfrm_rating_scale(rating_levels, rating_min, rating_max, missing_codes, category_support)
  if (!is.null(rating_levels)) {
    rating_min <- 0L
    rating_max <- length(rating_levels) - 1L
    rating_min_declared <- rating_max_declared <- TRUE
  }
  repeated_ratings <- match.arg(repeated_ratings)
  span_mode <- match.arg(span_mode)
  if (!is.data.frame(data) || nrow(data) == 0L) {
    stop("`data` must be a non-empty data.frame.", call. = FALSE)
  }
  data <- .mfrm_ungroup(data)
  valid_name <- function(x) {
    is.character(x) && !is.object(x) && length(x) == 1L && !is.na(x) && nzchar(trimws(x))
  }
  if (!valid_name(person)) {
    stop("`person` must be a single column name.", call. = FALSE)
  }
  if (!is.character(facets) || is.object(facets) || length(facets) < 1L || anyNA(facets) ||
      any(!nzchar(trimws(facets)))) {
    stop("`facets` must be a non-empty character vector of distinct non-person facet column names.", call. = FALSE)
  }
  if (!valid_name(score)) {
    stop("`score` must be a single column name.", call. = FALSE)
  }
  if (!is.null(weight) && !valid_name(weight)) {
    stop("`weight` must be NULL or a single numeric column name.", call. = FALSE)
  }
  required <- c(person, facets, score, weight)
  if (anyDuplicated(required)) {
    dup_names <- unique(required[duplicated(required)])
    stop("The 'person', 'score', 'weight', and 'facets' arguments must name distinct columns; duplicate(s): ",
         paste(dup_names, collapse = ", "), ".", call. = FALSE)
  }
  if (isTRUE(validate_reserved_facets)) mfrm_validate_facet_names(facets)
  miss_cols <- setdiff(required, names(data))
  if (length(miss_cols) > 0L) {
    stop("Missing column(s) in `data`: ", paste(miss_cols, collapse = ", "), ".", call. = FALSE)
  }

  source <- data
  recoded <- .mfrm_recode_fit_input(data, person, facets, score, missing_codes, warn_ids = TRUE)
  missing_audit <- attr(recoded, "mfrm_missing_recoding", exact = TRUE)
  input <- .mfrm_ingest_ratings(recoded, person, facets, score, weight, rating_levels)
  row_events <- .mfrm_row_events(source, recoded, input, c(person, facets), score, weight, repeated_ratings)

  keep <- input$keep
  retained_rows <- which(keep)
  omitted_input_rows <- which(!keep)
  if (!length(retained_rows)) {
    stop("No complete finite rating rows remain after omitting missing values and zero-weight rows.", call. = FALSE)
  }
  kept_data <- input$data[keep, , drop = FALSE]
  y_kept <- input$score[keep]
  w_kept <- input$weights[keep]
  if (!is.finite(sum(w_kept))) {
    stop("The sum of retained weights exceeds finite numeric range. Choose a representable weighting scheme explicitly; weights are not rescaled automatically.",
         call. = FALSE)
  }
  rounded_n <- sum(y_kept != round(y_kept))
  raw_y <- as.integer(round(y_kept))
  if (!isTRUE(allow_single_category) && length(unique(raw_y)) < 2L) {
    stop("Only one score category found in the data (Score = ", unique(raw_y), "). ",
         "This calibration interface currently requires at least two distinct response categories.",
         call. = FALSE)
  }

  rmin_declared <- isTRUE(rating_min_declared)
  rmax_declared <- isTRUE(rating_max_declared)
  rmin <- if (!is.null(rating_min)) rating_min else min(raw_y)
  rmax <- if (!is.null(rating_max)) rating_max else max(raw_y)
  cs_covers_all <- FALSE
  if (!is.null(category_support)) {
    if (is.null(rating_min)) rmin <- min(rmin, min(as.double(category_support$Min)))
    if (is.null(rating_max)) rmax <- max(rmax, max(as.double(category_support$Max)))
    if (is.null(step_owner)) {
      cs_covers_all <- TRUE
    } else if ("Level" %in% names(category_support)) {
      obs_owners <- unique(as.character(kept_data[[step_owner]]))
      cs_owners <- unique(as.character(category_support$Level))
      cs_covers_all <- length(obs_owners) > 0L && all(obs_owners %in% cs_owners)
    }
  }
  rmin_cs <- !is.null(category_support) && cs_covers_all && min(as.double(category_support$Min)) <= min(raw_y)
  rmax_cs <- !is.null(category_support) && cs_covers_all && max(as.double(category_support$Max)) >= max(raw_y)
  rmin_source <- if (rmin_declared || rmin_cs) "declared" else "observed"
  rmax_source <- if (rmax_declared || rmax_cs) "declared" else "observed"
  rating_range_source <- if (rmin_source == "declared" && rmax_source == "declared") {
    "declared"
  } else if (rmin_source == "observed" && rmax_source == "observed") {
    "observed"
  } else {
    "partly_declared"
  }

  rmin <- .mfrm_validate_rating_bound(rmin, "rating_min")
  rmax <- .mfrm_validate_rating_bound(rmax, "rating_max")
  if (rmax <= rmin || as.double(rmax) - as.double(rmin) >= .Machine$integer.max) {
    stop("`rating_min` and `rating_max` must define a supported integer span with `rating_max > rating_min`.", call. = FALSE)
  }
  # With only one supplied bound, retained grades establish a minimum
  # supported span. The undeclared tail remains unknown.
  if (is.null(rating_levels) && xor(is.null(rating_min), is.null(rating_max)) &&
      !is.null(missing_codes) && !isFALSE(missing_codes))
    .mfrm_rating_scale(NULL, rmin, rmax, missing_codes)
  outside <- which(raw_y < rmin | raw_y > rmax)
  if (length(outside)) {
    stop("Observed scores fall outside [`rating_min`, `rating_max`]: ", raw_y[outside[1L]],
         " at input row ", retained_rows[outside[1L]], ".", call. = FALSE)
  }

  span_warning <- NULL
  if (isTRUE(check_span)) {
    span_warning <- .mfrm_check_category_span(
      scores = raw_y, rmin = rmin, rmax = rmax,
      rmin_declared = rmin_declared || rmin_cs,
      rmax_declared = rmax_declared || rmax_cs,
      input_rows = retained_rows,
      missing_codes = missing_codes,
      mode = span_mode,
      caller = caller,
      max_declared_sparse_cat = max_declared_sparse_cat
    )
  }

  list(
    data = kept_data,
    raw_y = raw_y,
    w_vec = w_kept,
    keep = keep,
    retained_rows = retained_rows,
    omitted_input_rows = omitted_input_rows,
    input = input,
    source = source,
    recoded = recoded,
    row_events = row_events,
    missing_audit = missing_audit,
    rounded_n = rounded_n,
    rating_min = as.integer(round(rmin)),
    rating_max = as.integer(round(rmax)),
    rating_min_declared = rmin_declared,
    rating_max_declared = rmax_declared,
    rating_min_source = rmin_source,
    rating_max_source = rmax_source,
    rating_range_source = rating_range_source,
    span_warning = span_warning
  )
}

.mfrm_warn_score_gap <- function(scores, input_rows, rating_levels = NULL) {
  values <- sort(unique(scores))
  gaps <- which(diff(values) > 1)
  if (length(gaps)) {
    counts <- tabulate(match(scores, values), nbins = length(values))
    edges <- unique(c(gaps, gaps + 1L))
    singles <- values[edges[counts[edges] == 1L]]
    label <- function(x) if (is.null(rating_levels)) x else rating_levels[x + 1L]
    detail <- if (length(singles)) paste0(" Single ratings next to a gap: ",
      paste0(label(singles), " at input row ", input_rows[match(singles, scores)], collapse = ", "), ".")
    warning("Missing intermediate score categories. Preserved rubric codes. Observed score (count): ",
            paste0(label(values), " (", counts, ")", collapse = ", "), ".", detail, call. = FALSE)
  }
}
