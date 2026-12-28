
print.mfrm_bundle <- function(x, ...) {
    cat(sprintf("<%s>\n", class(x)[1L]))
    if (is.data.frame(x$table))
        print(utils::head(x$table, 20L), row.names = FALSE)
    else if (is.data.frame(x$stacked))
        print(utils::head(x$stacked, 20L), row.names = FALSE)
    invisible(x)
}


summary.mfrm_bundle <- function(object, ...) object

print_bundle_section <- function(title, table, digits = 3, round_numeric = TRUE) {
    if (is.null(table) || !is.data.frame(table) || nrow(table) == 0)
        return(invisible(NULL))
    cat("\n", title, "\n", sep = "")
    if (isTRUE(round_numeric)) {
        print(round_numeric_df(as.data.frame(table), digits = digits), row.names = FALSE)
    }
    else {
        print(as.data.frame(table), row.names = FALSE)
    }
    invisible(NULL)
}

.mfrm_bias_screen_note <- function(bias) {
    if (!"NTested" %in% names(bias$table)) return(NULL)
    pw <- bias$pairwise
    tested <- sum(is.finite(pw$pValue))
    c(if (NROW(pw)) sprintf("%d of %d pairwise contrasts tested.", tested, nrow(pw)),
      if (tested || any(is.finite(bias$table$pValue)))
          "With few ratings per cell, even substantial bias can go undetected. Check cell counts and interval widths."
      else "No local tests were available. Check InferenceReason before interpreting the estimates.")
}

summary.mfrm_bias <- function(object, digits = 3, top_n = 10, p_cut = 0.05, ...) {
    if (!is.list(object) || is.null(object$table) || nrow(object$table) == 0) {
        stop("`object` must be non-empty output from estimate_bias().")
    }
    digits <- .mfrm_validate_count(digits, "digits", lower = 0L)
    top_n <- .mfrm_validate_count(top_n, "top_n", lower = 0L)
    if (!is.numeric(p_cut) || is.object(p_cut) || !is.null(dim(p_cut)) ||
        length(p_cut) != 1L || !is.finite(p_cut) || p_cut < 0 || p_cut > 1)
        stop("`p_cut` must be one finite probability between 0 and 1.", call. = FALSE)
    bt <- object$table
    b_vals <- if ("BiasSize" %in% names(bt))
        bt$BiasSize
    else bt$Estimate
    p_vals <- bt$pValue
    family <- bt$Pair %||% bt$Interaction %||% rep("all", nrow(bt))
    p_adj <- stats::ave(p_vals, family, FUN = function(p) stats::p.adjust(p, "holm"))
    p_bonf <- stats::ave(p_vals, family, FUN = function(p) stats::p.adjust(p, "bonferroni"))
    pair_lbl <- if ("Pair" %in% names(bt))
        paste(unique(bt$Pair), collapse = ", ")
    else paste(unique(bt$Interaction), collapse = ", ")
    finite <- abs(b_vals[is.finite(b_vals)])
    overview <- tibble::tibble(FacetPair = pair_lbl, InteractionOrder = 2L, InteractionMode = object$method %||%
        "local", Cells = nrow(bt), Points = sum(is.finite(b_vals)), ScreenAvailable = sum(is.finite(p_vals)),
        ScreenUnavailable = sum(!is.finite(p_vals)), MeanAbsBias = if (length(finite)) mean(finite) else NA_real_,
        MaxAbsBias = if (length(finite)) max(finite) else NA_real_, ScreenPositive = if (all(is.na(p_vals)))
            NA_integer_
        else sum(p_vals <= p_cut, na.rm = TRUE), ScreeningCut = p_cut, BonferroniScreenPositive = if (all(is.na(p_vals)))
            NA_integer_
        else sum(p_bonf <= p_cut, na.rm = TRUE), HolmScreenPositive = if (all(is.na(p_adj)))
            NA_integer_
        else sum(p_adj <= p_cut, na.rm = TRUE))
    ord_idx <- order(-abs(b_vals))
    top_rows <- tibble::as_tibble(bt[utils::head(ord_idx, top_n), , drop = FALSE])
    out <- list(overview = overview, summary = object$summary %||% tibble::tibble(), pairwise = utils::head(object$pairwise %||%
        data.frame(), top_n), lrt = object$lrt, chi_sq = tibble::tibble(), final_iteration = tibble::tibble(),
        top_rows = top_rows, sign_note = object$sign_note, p_adjust = object$p_adjust,
        notes = c(.mfrm_adjustment_note(bt), .mfrm_bias_screen_note(object),
            if ("LowSupport" %in% names(bt) && any(bt$LowSupport %in% TRUE))
                sprintf("Low-support interaction cell(s) (< 15 effective persons): %d of %d. Interpret cell Wald tests cautiously.",
                        sum(bt$LowSupport %in% TRUE), nrow(bt)),
            if (!is.null(object$test_label)) paste("Pairwise contrast test:", object$test_label) else "Joint interaction parameterization.",
            if (!is.null(object$readiness)) paste("Numerical inference:", object$readiness$status, paste(object$readiness$reason_codes,
                collapse = "; "))), digits = digits)
    class(out) <- "summary.mfrm_bias"
    return(out)
}

print.summary.mfrm_bias <- function(x, ...) {
    digits <- as.integer(x$digits %||% 3L)
    if (!is.finite(digits))
        digits <- 3L
    cat("Many-Facet Measurement Bias Summary\n")
    if (!is.null(x$overview) && nrow(x$overview) > 0) {
        ov <- round_numeric_df(as.data.frame(x$overview), digits = digits)[1, , drop = FALSE]
        cut <- .mfrm_screen_number(x$overview$ScreeningCut[1L], 3L)
        cat(sprintf("  Interaction facets: %s | Cells: %s\n", ov$FacetPair, ov$Cells))
        if ("InteractionOrder" %in% names(ov) && "InteractionMode" %in% names(ov)) {
            cat(sprintf("  Order: %s | Mode: %s\n", ov$InteractionOrder, ov$InteractionMode))
        }
        cat(sprintf("  Mean |Bias|: %s | Max |Bias|: %s | Screen-positive (p <= %s): %s\n", ov$MeanAbsBias,
            ov$MaxAbsBias, cut, ov$ScreenPositive))
        if ("LRScreenPositive" %in% names(ov)) {
            cat(sprintf("  GPCM profile-LR screen-positive (p <= %s): %s\n", cut,
                ov$LRScreenPositive))
        }
        if (all(c("BonferroniScreenPositive", "HolmScreenPositive") %in% names(ov))) {
            cat(sprintf("  Bonferroni screen-positive: %s | Holm screen-positive: %s (within facet pair, cut = %s, total cells = %s)\n",
                ov$BonferroniScreenPositive, ov$HolmScreenPositive, cut, ov$Cells))
        }
    }
    if (!is.null(x$sign_note) && nzchar(x$sign_note)) {
        cat("  Sign convention:", x$sign_note, "\n")
    }
    cells <- x$top_rows
    pairs <- x$pairwise
    if ("NTested" %in% names(cells)) {
        cat(sprintf("  %s of %s cells tested. pAdj uses %s within each facet pair, separately for cells and contrasts.\n",
                    ov$ScreenAvailable, ov$Cells, x$p_adjust %||% "the selected method"))
        cat("  Lower95 and Upper95 give individual unadjusted t intervals.\n")
        compact <- function(tab, fields) {
            if (!NROW(tab)) return(tab)
            if (any(tab$CrossedExpected %in% TRUE)) {
                check <- c("ObsScore", "ExpScore", "AdjustedScore", "CrossedExpected",
                           "CrossedExpected1", "CrossedExpected2")
                fields <- c(fields, intersect(check, names(tab)))
            }
            if (any(nzchar(tab$InferenceReason))) fields <- c(fields, "InferenceReason")
            tab[fields]
        }
        tail_fields <- c("Lower95", "Upper95", "df", "pValue", "pAdj", "NTested")
        cells <- compact(cells, c("Pair", "LevelA", "LevelB", "TargetSign", "ObsExpAvg", "BiasSize", "BiasSE", tail_fields))
        pairs <- compact(pairs, c("Pair", "TargetLevel", "Context1", "Context2", "Contrast", "ContrastSE", tail_fields))
    }
    print_bundle_section("Largest cell effects", cells, digits)
    print_bundle_section("Pairwise contrasts", pairs, digits)
    print_bundle_section("Joint interaction likelihood-ratio test", x$lrt, digits)
    if (length(x$notes) > 0) {
        cat("\nNotes\n")
        for (line in x$notes) cat(" - ", line, "\n", sep = "")
    }
    invisible(x)
}

round_numeric_df <- function(df, digits = 3L) {
    if (!is.data.frame(df) || nrow(df) == 0)
        return(df)
    out <- .mfrm_report_probabilities(df, digits)
    numeric_cols <- vapply(out, is.numeric, logical(1))
    out[numeric_cols] <- lapply(out[numeric_cols], round, digits = digits)
    out
}

clean_summary_lines <- function(lines, max_n = Inf) {
    if (length(lines) == 0)
        return(character(0))
    lines <- trimws(as.character(lines))
    lines <- lines[!is.na(lines) & nzchar(lines)]
    lines <- unique(lines)
    if (is.finite(max_n) && length(lines) > max_n) {
        lines <- lines[seq_len(max_n)]
    }
    lines
}

mfrm_console_width <- function() {
    width <- getOption("width", 80L)
    if (length(width) != 1L || !is.numeric(width) || is.na(width) || !is.finite(width)) {
        width <- 80L
    }
    min(100L, max(50L, as.integer(width)))
}


print_bullet_section <- function(title, lines, prefix = " - ") {
    lines <- clean_summary_lines(lines)
    if (length(lines) == 0)
        return(invisible(NULL))
    cat("\n", title, "\n", sep = "")
    console_width <- mfrm_console_width()
    content_width <- max(30L, console_width - nchar(prefix))
    continuation <- paste(rep(" ", nchar(prefix)), collapse = "")
    for (line in lines) {
        wrapped <- strwrap(line, width = content_width)
        if (length(wrapped) == 0L)
            next
        cat(prefix, wrapped[1], "\n", sep = "")
        if (length(wrapped) > 1L) {
            for (part in wrapped[-1L]) cat(continuation, part, "\n", sep = "")
        }
    }
    invisible(NULL)
}

summary_note_display_table <- function(notes, preparation = FALSE) {
    notes <- as.data.frame(notes %||% data.frame(), stringsAsFactors = FALSE)
    if (nrow(notes) == 0L)
        return(notes)
    keep <- intersect(if (preparation)
        c("Stage", "Severity", "Condition", "Count", "Affected", "RecommendedAction")
    else c("Area", "Severity", "Condition", "Categories", "Message", "RecommendedAction"), names(notes))
    if (length(keep) == 0L)
        return(notes)
    notes[, keep, drop = FALSE]
}

print_note_section <- function(notes, title = "Caveats", preparation = FALSE) {
    notes <- summary_note_display_table(notes, preparation = preparation)
    if (nrow(notes) == 0L)
        return(invisible(NULL))
    cat("\n", title, "\n", sep = "")
    print(notes, row.names = FALSE)
    invisible(NULL)
}

print.mfrm_fair_average <- function(x, ..., digits = 3, n = 20L) {
    if (length(n) != 1L || !is.numeric(n) || !is.finite(n) || n < 1 || n != as.integer(n))
        stop("n must be a positive integer.", call. = FALSE)
    x <- .mfrm_refresh_fair_table(x)
    cat("Fair Average scores\n")
    notice <- .mfrm_fair_notice(x)
    if (length(notice)) cat(notice, "\n")
    if (!is.null(x$reference_scores)) {
        print_bundle_section("Common reference plan", utils::head(x$reference_scores, n), digits)
        cat("Intervals, when present, condition on the calibration and reference plan.\n")
    }
    print_bundle_section("Observed-design Fair(M) and measures", utils::head(x$stacked, n), digits)
    invisible(x)
}

print.mfrm_bias <- function(x, ...) {
    print(summary(x, ...))
    invisible(x)
}
