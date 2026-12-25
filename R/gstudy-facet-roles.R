# Form the same prespecified score in every person-by-random-facet cell.
# This linear combination retains cross-level covariances, including those
# due to interactions with persons. It does not set variance terms to zero.
.mfrm_fixed_cells <- function(data, person, facets, scores, roles, fixed_weights) {
    fixed <- facets[roles == "fixed"]
    random <- facets[roles == "random"]
    ids <- c(person, random, fixed)
    cols <- c(ids, scores)
    if (!is.data.frame(data) || !nrow(data) || anyDuplicated(names(data)) ||
        !is.character(person) || length(person) != 1L || !is.character(scores) || !length(scores) ||
        anyNA(cols) || any(!nzchar(trimws(cols))) || anyDuplicated(cols) || !all(cols %in% names(data)))
        stop("Supply distinct person, facet and score columns in a nonempty data frame.", call. = FALSE)
    data <- as.data.frame(data)[cols]
    if (anyNA(data))
        stop(sprintf("Fixed facets require complete identifiers and scores, even with missing = 'omit' (%d row(s) contain NA). ",
                     sum(!stats::complete.cases(data))),
             "Alternatives: (1) use `method = 'reml'` (supports fixed facets with missing, unbalanced, nested, and replicated designs), ",
             "(2) filter to complete crossed cells before calling `mfrm_g_study()`, ",
             "(3) drop `facet_roles` and use `method = 'urgenova'` (all-random Henderson Method 1), or ",
             "(4) use `fit_mfrm()` / `fair_average_table()` for fixed-facet adjustment on incomplete ratings.",
             call. = FALSE)
    if (!all(vapply(data[scores], function(y) is.numeric(y) && !is.object(y) &&
                    is.null(dim(y)) && all(is.finite(y)), logical(1))))
        stop("Fixed facets require finite numeric scores.", call. = FALSE)

    levels_by_id <- lapply(data[ids], function(x) {
        if (!is.null(dim(x)) || !(is.factor(x) || (!is.object(x) &&
            (is.character(x) || is.logical(x) || is.numeric(x)))) ||
            (is.numeric(x) && any(!is.finite(x))) || any(!nzchar(trimws(as.character(x)))))
            stop("Factor identifiers must be finite, nonmissing, nonblank labels.", call. = FALSE)
        if (is.character(x)) sort(unique(x), method = "radix") else sort(unique(x))
    })
    expected_cells <- prod(lengths(levels_by_id))
    n_dup <- sum(duplicated(data[ids]))
    if (n_dup > 0L || expected_cells != nrow(data)) {
        n_miss <- max(0L, as.integer(expected_cells - (nrow(data) - n_dup)))
        stop(sprintf("Fixed facets require a complete crossed design with exactly one row per cell. Check gaps, duplicates and nesting (observed %d rows vs %.0f expected cells; %d duplicate row(s), %d missing cell(s)). ",
                     nrow(data), expected_cells, n_dup, n_miss),
             "Alternatives: (1) use `method = 'reml'` (supports fixed facets with missing, unbalanced, nested, and replicated designs), ",
             "(2) filter or aggregate to a complete crossed subset with one row per cell, ",
             "(3) drop `facet_roles` and use `method = 'urgenova'` (all-random Henderson Method 1), or ",
             "(4) use `fit_mfrm()` / `fair_average_table()` for fixed-facet adjustment on unbalanced ratings.",
             call. = FALSE)
    }
    if (!is.null(fixed_weights) && (!is.list(fixed_weights) || is.data.frame(fixed_weights) ||
        is.null(names(fixed_weights)) || anyDuplicated(names(fixed_weights)) ||
        !all(names(fixed_weights) %in% fixed)))
        stop("Name each entry in `fixed_weights` by a fixed facet column.", call. = FALSE)

    w <- rep(1, nrow(data))
    by_facet <- list()
    for (f in fixed) {
        labels <- as.character(levels_by_id[[f]])
        a <- fixed_weights[[f]]
        if (!f %in% names(fixed_weights))
            a <- setNames(rep(1 / length(labels), length(labels)), labels)
        if (!is.numeric(a) || is.object(a) || !is.null(dim(a)) || any(!is.finite(a)) ||
            any(a < 0) || abs(sum(a) - 1) > 1e-10 || anyDuplicated(labels) ||
            anyDuplicated(names(a)) || !setequal(names(a), labels))
            stop("For fixed facet '", f, "', name every observed level once and use finite nonnegative weights summing to one.",
                 call. = FALSE)
        by_facet[[f]] <- a[labels]
        w <- w * a[as.character(data[[f]])]
    }
    # Sorting by integer level codes also makes summation independent of input order.
    idx <- do.call(order, unname(Map(match, data[ids], levels_by_id)))
    size <- prod(lengths(by_facet))
    cells <- data[idx[seq(1, nrow(data), by = size)], c(person, random), drop = FALSE]
    y <- as.matrix(data[scores]) * w
    cells[scores] <- as.data.frame(rowsum(y[idx, , drop = FALSE], rep(seq_len(nrow(cells)), each = size)),
                                  optional = TRUE)
    rownames(cells) <- NULL
    list(data = cells, weights = by_facet, size = size)
}

.mfrm_fixed_gstudy <- function(data, person, facets, scores, roles, fixed_weights,
                               method, weights, grid, truncate_negative) {
    columns <- unname(facets)
    roles <- roles[columns]
    random <- facets[roles == "random"]
    if (!length(random))
        stop("At least one random facet is required. With all facets fixed, these cells cannot identify repeat-measurement error.",
             call. = FALSE)
    if (any(c("TotalRatingsPerPerson", "Scenario") %in% c(random, names(random))))
        stop("Rename the reserved column 'TotalRatingsPerPerson' or 'Scenario'.", call. = FALSE)
    if (method == "urgenova" && !is.null(grid))
        grid <- .mfrm_design_grid(grid, unname(random))
    cells <- .mfrm_fixed_cells(data, person, columns, scores, roles, fixed_weights)
    g <- mfrm_g_study(cells$data, scores = scores, person = person, facets = random, method = method,
                      weights = weights, d_study_grid = grid, truncate_negative = truncate_negative)
    g$design$facet_roles <- roles
    g$design$fixed_weights <- cells$weights
    g$design$ratings_per_cell <- cells$size
    g$design$source_rows <- nrow(data)
    fixed <- vapply(names(cells$weights), function(f) {
        a <- cells$weights[[f]]
        paste0(f, " (", paste(names(a), format(a, digits = 6, trim = TRUE), sep = "=", collapse = ", "), ")")
    }, character(1))
    g$design$score_convention <- paste0("Random facets: ", paste(random, collapse = ", "),
        ". Fixed levels and weights: ", paste(fixed, collapse = ", "), ". ",
        nrow(data), " source rows form ", nrow(cells$data), " weighted cells.")
    if (method != "urgenova") {
        # A requested plan can start with any count. Report the source study
        # at its actual counts, even when that plan is absent from the grid.
        if (!is.null(grid)) {
            observed <- .mfrm_d_study_moments(g, weights = g$weights)$coefficients
            first <- observed[observed$Kind == "Composite", , drop = FALSE]
            g$g_study_summary <- .mfrm_gstudy_metrics(first$UniverseVariance, first$RelativeErrorVariance,
                                                      first$AbsoluteErrorVariance)
        }
        g$univariate <- .mfrm_fixed_counts(g$univariate, g)
    }
    g$d_study <- .mfrm_fixed_counts(g$d_study, g)
    g
}

.mfrm_fixed_counts <- function(tab, g) {
    if (is.null(g$design$ratings_per_cell)) return(tab)
    counts <- unname(g$design$count_columns %||% g$facets)
    tab$TotalRatingsPerPerson <- g$design$ratings_per_cell * apply(as.matrix(tab[counts]), 1L, prod)
    tab
}
