mfrm_single_person_caution <- function(prep) {
    if (!identical(as.integer(prep$n_person), 1L))
        return(character())
    paste("Only one Person remains. Calibration depends on that response vector and the assumed within-Person conditional independence.",
        "Any returned model-information interval is an unqualified normal approximation; its finite-sample coverage is not established.",
        "One Person cannot supply independent-Person sandwich uncertainty or empirical evidence of between-Person variation.")
}

mfrm_preparation_note <- function(stage, condition, severity = "info", count = NA_integer_, affected = "",
    message = "", action = "") {
    data.frame(Stage = as.character(stage %||% ""), Condition = as.character(condition %||% ""), Severity = as.character(severity %||%
        "info"), Count = suppressWarnings(as.integer(count %||% NA_integer_)), Affected = paste(as.character(affected %||%
        ""), collapse = ", "), Message = as.character(message %||% ""), RecommendedAction = as.character(action %||%
        ""), stringsAsFactors = FALSE)
}

bind_mfrm_preparation_notes <- function(notes) {
    notes <- notes[!vapply(notes, is.null, logical(1))]
    if (length(notes) == 0L) {
        return(data.frame(Stage = character(0), Condition = character(0), Severity = character(0), Count = integer(0),
            Affected = character(0), Message = character(0), RecommendedAction = character(0), stringsAsFactors = FALSE))
    }
    do.call(rbind, notes)
}

mfrm_validate_facet_names <- function(facets) {
    reserved <- intersect(facets, c("Person", "Score", "Weight", "score_k", "theta", "steps", "interactions",
        "log_slopes", "beta", "log_sigma2"))
    if (length(reserved)) {
        stop("Facet columns cannot use reserved internal names: ", paste(reserved, collapse = ", "),
            ". Rename these facet columns before analysis; affected saved fits require refitting from the original data.",
            call. = FALSE)
    }
    invisible(NULL)
}

validate_mfrm_single_person_support <- function(n_person, allow_single_person = FALSE) {
    if (n_person < 2L && !isTRUE(allow_single_person)) {
        stop("This fitting route requires at least two persons (got ", n_person, "). ", "One-Person calibration is supported only for full RSM/PCM JML, CML or fixed-population MML. ",
            "The selected route retains a software support limit, not a general mathematical impossibility claim.",
            call. = FALSE)
    }
    invisible(NULL)
}

prepare_mfrm_data <- function(data, person_col, facet_cols, score_col, rating_min = NULL, rating_max = NULL,
    weight_col = NULL, keep_original = TRUE, missing_codes = NULL, repeated_ratings = c("review", "independent"),
    allow_single_person = FALSE, allow_constant_scores = FALSE, rating_levels = NULL) {
    repeated_ratings <- match.arg(repeated_ratings)
    if (!is.data.frame(data))
        stop("`data` must be a data.frame.", call. = FALSE)
    if (length(facet_cols) == 0) {
        stop("No facet columns were specified. ", "Supply at least one column name via 'facets' from the long-format rating table ",
            "(e.g., facets = c('Rater', 'Task')).", call. = FALSE)
    }
    preparation_notes <- list()
    emit_preparation_messages <- isTRUE(getOption("mfrmr.show_preparation_messages", FALSE))
    add_preparation_note <- function(stage, condition, severity = "info", count = NA_integer_, affected = "",
        message = "", action = "") {
        preparation_notes[[length(preparation_notes) + 1L]] <<- mfrm_preparation_note(stage = stage,
            condition = condition, severity = severity, count = count, affected = affected, message = message,
            action = action)
        invisible(NULL)
    }
    if (!is.null(rating_levels) && !isTRUE(keep_original))
        stop("Use rating_levels with preserved categories, not collapse.", call. = FALSE)
    rating_min_supplied <- !is.null(rating_min) || !is.null(rating_levels)
    rating_max_supplied <- !is.null(rating_max) || !is.null(rating_levels)
    core <- .mfrm_prepare_ratings_core(
        data = data, person = person_col, facets = facet_cols, score = score_col,
        weight = weight_col, rating_min = rating_min, rating_max = rating_max,
        rating_min_declared = rating_min_supplied, rating_max_declared = rating_max_supplied,
        missing_codes = missing_codes, repeated_ratings = repeated_ratings,
        validate_reserved_facets = TRUE,
        allow_single_category = isTRUE(allow_constant_scores),
        span_mode = "warn",
        check_span = isTRUE(keep_original),
        caller = "describe_mfrm_data()", rating_levels = rating_levels
    )
    required <- c(person_col, facet_cols, score_col, weight_col)
    source <- core$source
    data <- core$recoded
    missing_audit <- core$missing_audit
    if (is.data.frame(missing_audit) && nrow(missing_audit) > 0L) {
        replaced_n <- sum(suppressWarnings(as.integer(missing_audit$Replaced)), na.rm = TRUE)
        if (replaced_n > 0L) {
            replaced_cols <- missing_audit$Column[suppressWarnings(as.integer(missing_audit$Replaced)) > 0L]
            add_preparation_note(stage = "missing_code_recode", condition = "declared_missing_codes_replaced",
                severity = "review", count = replaced_n, affected = paste(replaced_cols, collapse = ", "),
                message = paste0("Replaced ", replaced_n, " declared missing-code value(s) with NA before row filtering."),
                action = "Inspect `describe_mfrm_data(...)$missing_recoding` before reporting exclusions.")
        }
    }
    cols <- c(person_col, facet_cols, score_col, weight_col)
    input <- core$input
    row_events <- core$row_events
    df_all <- input$data[, cols, drop = FALSE]
    names(df_all)[match(person_col, names(df_all))] <- "Person"
    names(df_all)[match(score_col, names(df_all))] <- "Score"
    if (!is.null(weight_col)) names(df_all)[match(weight_col, names(df_all))] <- "Weight"
    df_all$Score <- input$score
    df_all$Weight <- input$weights
    raw_person_id <- as.character(data[[person_col]])
    raw_facet_id <- lapply(data[facet_cols], as.character)
    input_rows <- nrow(df_all)
    trimmed_person_diff_n <- sum(raw_person_id != df_all$Person, na.rm = TRUE)
    if (trimmed_person_diff_n > 0L) {
        trim_msg <- paste0("Trimmed leading/trailing whitespace from `", person_col, "` ", "in ", trimmed_person_diff_n,
            " row(s). Affected IDs were treated ", "as the trimmed value; pre-clean them upstream if you need the ",
            "original spelling.")
        add_preparation_note(stage = "id_normalization", condition = "trimmed_person_ids", severity = "info",
            count = trimmed_person_diff_n, affected = person_col, message = trim_msg, action = "Pre-clean ID whitespace upstream if the original spelling must be preserved.")
        if (isTRUE(emit_preparation_messages)) {
            message(trim_msg)
        }
    }
    for (facet in facet_cols) {
        trimmed_facet_diff_n <- sum(raw_facet_id[[facet]] != df_all[[facet]], na.rm = TRUE)
        if (trimmed_facet_diff_n > 0L) {
            add_preparation_note(stage = "id_normalization", condition = "trimmed_facet_ids", severity = "info",
                count = trimmed_facet_diff_n, affected = facet, message = paste0("Trimmed leading/trailing whitespace from `",
                  facet, "` in ", trimmed_facet_diff_n, " row(s)."), action = "Pre-clean facet labels upstream if whitespace is meaningful.")
        }
    }
    omitted_input_rows <- core$omitted_input_rows
    omitted_data <- df_all[!core$keep, , drop = FALSE]
    df <- df_all[core$keep, , drop = FALSE]
    rows_dropped <- nrow(omitted_data)
    row_retention <- data.frame(Stage = c("input_selected_columns", "after_missing_and_weight_filter"),
        Rows = c(input_rows, nrow(df)), DroppedRows = c(0L, rows_dropped), DroppedReason = c("", "missing values or non-positive weights"),
        stringsAsFactors = FALSE)
    if (rows_dropped > 0L) {
        missing_id <- !stats::complete.cases(omitted_data[c("Person", facet_cols)])
        missing_score <- !missing_id & is.na(omitted_data$Score)
        counts <- c(`missing Person or facet ID` = sum(missing_id), `missing score after preparation` = sum(missing_score),
            `missing or non-positive weight` = sum(!missing_id & !missing_score))
        present <- counts > 0L
        detail <- paste(sprintf("%s (%d)", names(counts)[present], counts[present]), collapse = ", ")
        drop_msg <- paste0("Dropped ", rows_dropped, " row(s) before estimation. ", "Reasons by row are ",
            detail, ".")
        add_preparation_note(stage = "row_filter", condition = "missing_or_nonpositive_weight_rows_dropped",
            severity = "review", count = rows_dropped, affected = paste(c(required), collapse = ", "),
            message = drop_msg, action = "Check the affected rows against the original data and planned assignments.")
        if (isTRUE(emit_preparation_messages)) {
            message(drop_msg)
        }
    }
    if (nrow(df) > 0L) {
        key_cols <- c("Person", facet_cols)
        dup_mask <- duplicated(df[, key_cols, drop = FALSE]) | duplicated(df[, key_cols, drop = FALSE],
            fromLast = TRUE)
        n_dup <- sum(dup_mask)
        if (n_dup > 0L && identical(repeated_ratings, "independent")) {
            add_preparation_note(stage = "design_check", condition = "independent_repeated_ratings_declared",
                severity = "info", count = n_dup, affected = paste(key_cols, collapse = ", "), message = "Repeated Person-by-facet ratings are retained as separate conditionally independent events, as explicitly declared by the analyst.",
                action = "This declaration does not verify independence or distinguish accidental copies. Use a dependence model when ratings remain associated after conditioning on the model.")
        }
        else if (n_dup > 0L) {
            n_dup_cells <- nrow(unique(df[dup_mask, key_cols, drop = FALSE]))
            duplicate_msg <- paste0("Detected ", n_dup, " row(s) across ", n_dup_cells, " duplicated Person x ",
                "(", paste(facet_cols, collapse = ", "), ") combination. MFRM ", "requires review of repeated ratings; correct accidental copies, model ",
                "dependence, or explicitly declare repeated_ratings = 'independent' ", "when conditional independence is justified. Continuing ",
                "with the rows as supplied.")
            add_preparation_note(stage = "design_check", condition = "duplicate_person_facet_cells",
                severity = "warning", count = n_dup, affected = paste(c("Person", facet_cols), collapse = ", "),
                message = duplicate_msg, action = "Review repeated events: correct accidental copies, model dependence, or explicitly declare conditional independence.")
            warning(duplicate_msg, call. = FALSE)
        }
    }
    if (core$rounded_n > 0L) {
        add_preparation_note(stage = "score_coercion", condition = "score_roundoff_normalized", severity = "info",
            count = core$rounded_n, affected = score_col, message = "Normalized retained scores within 1e-6 of an integer to the nearest category code.",
            action = "Inspect the source scores; genuine fractional responses require explicit recoding.")
    }
    df$Score <- core$raw_y
    observed_score_values <- sort(unique(df$Score))
    rating_min <- core$rating_min
    rating_max <- core$rating_max
    rating_min_source <- core$rating_min_source
    rating_max_source <- core$rating_max_source
    rating_range_source <- core$rating_range_source
    inferred_rating_message <- paste0("Rating range inferred from observed scores: ", paste(c(if (!rating_min_supplied) paste0("rating_min = ",
        rating_min), if (!rating_max_supplied) paste0("rating_max = ", rating_max)), collapse = ", "),
        ". Supply `rating_min`/`rating_max` explicitly if the declared scale ", "differs from the observed range.")
    if (!rating_min_supplied || !rating_max_supplied) {
        add_preparation_note(stage = "score_support", condition = "rating_range_inferred",
            severity = "info", count = 1L, affected = score_col,
            message = inferred_rating_message,
            action = "Supply `rating_min` and `rating_max` explicitly when the rubric permits unobserved endpoint categories.")
    }
    if (!is.null(core$span_warning)) {
        add_preparation_note(stage = "score_support", condition = "suspected_undeclared_missing_code_or_wide_scale",
            severity = "warning", count = 1L, affected = score_col,
            message = core$span_warning,
            action = "Confirm whether extreme gapped values are missing-value codes (`missing_codes = TRUE`) or supply `rating_min` and `rating_max` explicitly.")
    }
    original_rating_min <- rating_min
    original_rating_max <- rating_max
    explicit_rating_range <- rating_min_supplied || rating_max_supplied
    expected_vals <- seq(rating_min, rating_max)
    if (isTRUE(keep_original)) .mfrm_warn_score_gap(df$Score, core$retained_rows)
    preserve_score_support <- isTRUE(keep_original)
    if (!isTRUE(keep_original)) {
        score_vals <- sort(unique(df$Score))
        observed_contiguous <- identical(score_vals, seq(min(score_vals), max(score_vals)))
        boundary_only_gap <- isTRUE(explicit_rating_range) && observed_contiguous && all(score_vals %in%
            expected_vals)
        if (!identical(score_vals, expected_vals) && !isTRUE(boundary_only_gap)) {
            recoded_vals <- seq(rating_min, rating_min + length(score_vals) - 1L)
            suspected_missing_codes <- intersect(score_vals, c(-1L, 99L, 999L))
            sentinel_note <- if (length(suspected_missing_codes) > 0L && (is.null(missing_codes) || isFALSE(missing_codes))) {
                paste0(" Value(s) ", paste(suspected_missing_codes, collapse = ", "), " are commonly used as missing-value codes in FACETS, SPSS, or SAS exports. ",
                  "If they mean missing data here, prepare the data with `missing_codes = TRUE` or an explicit code vector.")
            }
            else {
                ""
            }
            recode_msg <- paste0("Observed `Score` categories were non-consecutive (", paste(score_vals,
                collapse = ", "), ") and were recoded internally to a contiguous scale (", paste(recoded_vals,
                collapse = ", "), ") because `keep_original = FALSE`. Inspect `describe_mfrm_data(...)$score_support$score_map` ",
                "before interpreting category labels, or set `keep_original = TRUE` ", "to preserve the declared score support.",
                sentinel_note)
            add_preparation_note(stage = "score_support", condition = "score_categories_recoded", severity = "warning",
                count = length(score_vals), affected = score_col, message = recode_msg, action = if (length(suspected_missing_codes) >
                  0L && (is.null(missing_codes) || isFALSE(missing_codes))) {
                  "Confirm whether common sentinel values represent missing data; then set `missing_codes`, `keep_original`, and the rating range explicitly."
                }
                else {
                  "Inspect `describe_mfrm_data(...)$score_support$score_map` and document the mapping, or preserve the intended support explicitly."
                })
            warning(recode_msg, call. = FALSE)
            df$Score <- match(df$Score, score_vals) + rating_min - 1
            rating_max <- rating_min + length(score_vals) - 1
            expected_vals <- seq(rating_min, rating_max)
        }
        else if (isTRUE(boundary_only_gap)) {
            preserve_score_support <- TRUE
        }
    }
    if (isTRUE(preserve_score_support)) {
        score_map <- tibble::tibble(OriginalScore = seq(rating_min, rating_max), InternalScore = seq(rating_min,
            rating_max))
    }
    else {
        score_map <- tibble::tibble(OriginalScore = observed_score_values, InternalScore = seq(rating_min, rating_max))
    }
    if (!is.null(rating_levels)) {
        score_map$OriginalScore <- as.double(rating_levels)
        original_rating_min <- min(rating_levels)
        original_rating_max <- max(rating_levels)
    }
    df$score_k <- df$Score - rating_min
    unused_score_categories <- setdiff(seq(rating_min, rating_max), sort(unique(df$Score)))
    n_cat <- rating_max - rating_min + 1L
    bad_score_k <- !is.finite(df$score_k) | df$score_k < 0L | df$score_k >= n_cat
    if (any(bad_score_k)) {
        bad_scores <- sort(unique(df$Score[bad_score_k]))
        stop("`Score` contains value(s) outside the declared category range [", rating_min, ", ", rating_max,
            "]: ", paste(utils::head(bad_scores, 10), collapse = ", "), if (length(bad_scores) > 10L)
                ", ..."
            else "", ". Check `rating_min`/`rating_max` or recode the score column before fitting.",
            call. = FALSE)
    }
    df$Person <- factor(df$Person, levels = .mfrm_sort_radix(unique(df$Person)))
    for (fc in facet_cols) df[[fc]] <- factor(df[[fc]], levels = .mfrm_sort_radix(unique(df[[fc]])))
    facet_names <- facet_cols
    facet_levels <- lapply(facet_names, function(f) levels(df[[f]]))
    names(facet_levels) <- facet_names
    n_person <- length(levels(df$Person))
    validate_mfrm_single_person_support(n_person, allow_single_person = allow_single_person)
    if (n_person == 1L)
        add_preparation_note(stage = "design_check", condition = "single_person_calibration", severity = "info",
            count = 1L, affected = levels(df$Person), message = mfrm_single_person_caution(list(n_person = n_person)),
            action = "Review the independent rating events, identification and boundary checks; do not interpret numerical availability as population-level validation.")
    single_level <- facet_names[vapply(facet_levels, length, integer(1)) <= 1L]
    if (length(single_level) > 0L) {
        single_level_msg <- paste0("Facet(s) with only a single observed level: ", paste(shQuote(single_level),
            collapse = ", "), ". They will be fixed at 0 by the sum-to-zero constraint and cannot ",
            "inform the fit.")
        add_preparation_note(stage = "design_check", condition = "single_level_facet", severity = "review",
            count = length(single_level), affected = paste(single_level, collapse = ", "), message = single_level_msg,
            action = "Remove the facet from the model or collect at least two observed levels if the facet should be estimated.")
        if (isTRUE(emit_preparation_messages)) {
            message(single_level_msg)
        }
    }
    preparation_notes <- bind_mfrm_preparation_notes(preparation_notes)
    list(data = df, n_obs = nrow(df), repeated_ratings = repeated_ratings, weighted_n = sum(df$Weight,
        na.rm = TRUE), n_person = length(levels(df$Person)), rating_min = rating_min, rating_max = rating_max,
        original_rating_min = original_rating_min, original_rating_max = original_rating_max, rating_range_source = rating_range_source,
        rating_min_source = rating_min_source, rating_max_source = rating_max_source, rating_range_message = if (!rating_min_supplied ||
            !rating_max_supplied) {
            inferred_rating_message
        } else {
            ""
        }, score_map = score_map, unused_score_categories = unused_score_categories, facet_names = facet_names,
        levels = c(list(Person = levels(df$Person)), facet_levels), weight_col = if (!is.null(weight_col)) weight_col else NULL,
        keep_original = isTRUE(keep_original), row_retention = row_retention, omitted_data = omitted_data,
        omitted_input_rows = omitted_input_rows, row_events = row_events, preparation_notes = preparation_notes, source_columns = list(person = person_col,
            facets = facet_cols, score = score_col, weight = if (!is.null(weight_col)) weight_col else NULL),
        missing_recoding = missing_audit)
}

build_indices <- function(prep, step_facet = NULL, slope_facet = NULL, interaction_specs = NULL, gpcm_spec = NULL) {
    df <- prep$data
    facets_idx <- lapply(prep$facet_names, function(f) as.integer(df[[f]]))
    names(facets_idx) <- prep$facet_names
    step_idx <- if (!is.null(step_facet)) {
        as.integer(df[[step_facet]])
    }
    else {
        NULL
    }
    slope_idx <- if (length(slope_facet) > 1L) {
        if (is.null(gpcm_spec$cells) || !identical(slope_facet, gpcm_spec$slope_facet)) {
            stop("Multiple slope families require their fitted crossing specification.")
        }
        if (!identical(prep$levels[slope_facet], gpcm_spec$component_levels)) {
            stop("Slope indices require the fitted facet level ordering.")
        }
        key <- function(x) do.call(paste, c(unname(lapply(x, as.integer)), sep = ":"))
        index <- match(key(df[slope_facet]), key(gpcm_spec$cells))
        if (anyNA(index))
            stop("Slope indices require crossings in the supplied specification.")
        index
    }
    else if (!is.null(slope_facet)) {
        as.integer(df[[slope_facet]])
    }
    else {
        NULL
    }
    criterion_splits <- if (!is.null(step_idx)) {
        split(seq_len(nrow(df)), step_idx)
    }
    else {
        NULL
    }
    slope_splits <- if (!is.null(slope_idx)) {
        split(seq_len(nrow(df)), slope_idx)
    }
    else {
        NULL
    }
    interaction_idx <- if (length(interaction_specs %||% list()) > 0L) {
        out <- lapply(interaction_specs, function(spec) {
            a_idx <- facets_idx[[spec$facet_a]]
            b_idx <- facets_idx[[spec$facet_b]]
            as.integer(a_idx + (b_idx - 1L) * spec$n_a)
        })
        names(out) <- names(interaction_specs)
        out
    }
    else {
        list()
    }
    list(person = as.integer(df$Person), facets = facets_idx, interactions = interaction_idx, step_idx = step_idx,
        slope_idx = slope_idx, criterion_splits = criterion_splits, slope_splits = slope_splits, score_k = as.integer(df$score_k),
        weight = suppressWarnings(as.numeric(df$Weight)))
}

with_preserved_rng_seed <- function(seed, expr) {
    if (is.null(seed)) {
        return(force(expr))
    }
    had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
    if (had_seed) {
        old_seed <- get(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
    }
    on.exit({
        if (had_seed) {
            assign(".Random.seed", old_seed, envir = .GlobalEnv)
        } else if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
            rm(".Random.seed", envir = .GlobalEnv)
        }
    }, add = TRUE)
    set.seed(as.integer(seed[1]))
    force(expr)
}
