mfrm_d_study <- function(x, design_grid = NULL, ...) {
    UseMethod("mfrm_d_study")
}

mfrm_d_study.default <- function(x, design_grid = NULL, ...) {
    stop("`x` must be a G-study from mfrm_g_study(), or a current mfrm_fit object.",
        call. = FALSE)
}

.mfrm_facet_count_aliases <- function(f) {
    if (is.null(f) || is.na(f) || !nzchar(f)) return(character(0))
    unique(c(f, paste0(f, "s"), if (tolower(f) == "criterion") "Criteria", paste0("n_", f)))
}

mfrm_d_study_count_columns <- function(grid, facets, columns = facets, raw_facets = NULL) {
    if (!is.data.frame(grid) && (!is.list(grid) || is.object(grid)))
        stop("`design_grid` must be a data frame or named list of planned counts.", call. = FALSE)
    grid <- as.data.frame(grid, stringsAsFactors = FALSE, check.names = FALSE)
    if (!nrow(grid))
        stop("`design_grid` must contain at least one design row.", call. = FALSE)
    if (anyNA(names(grid)) || anyDuplicated(names(grid)) || any(!nzchar(trimws(names(grid)))))
        stop("`design_grid` must have unique, nonmissing, nonblank column names.", call. = FALSE)
    candidates <- lapply(seq_along(facets), function(i) {
        aliases <- unique(c(
            .mfrm_facet_count_aliases(facets[i]),
            .mfrm_facet_count_aliases(columns[i]),
            if (!is.null(raw_facets) && length(raw_facets) >= i) .mfrm_facet_count_aliases(raw_facets[i])
        ))
        intersect(aliases, names(grid))
    })
    if (any(lengths(candidates) == 0L))
        stop("`design_grid` is missing count column(s) for random facet(s): ", paste(facets[lengths(candidates) ==
            0L], collapse = ", "), ". Use the facet name (e.g., `", facets[1L], "`), plural (`", paste0(facets[1L], "s"),
            "`), or `n_<facet>`.",
            call. = FALSE)
    if (ncol(grid) != length(facets))
        stop("`design_grid` must contain exactly one count column per random facet; remove extra columns or duplicate aliases.",
            call. = FALSE)
    selected <- rep(NA_character_, length(facets))
    for (i in seq_along(facets)) {
        pending <- which(is.na(selected))
        available <- lapply(candidates[pending], setdiff, selected[!is.na(selected)])
        forced <- which(lengths(available) == 1L)
        if (any(lengths(available) == 0L) || !length(forced))
            stop("`design_grid` count columns must correspond one-to-one to the random facets; use the complete set of facet names or `n_<facet>` names.",
                call. = FALSE)
        j <- forced[1L]
        selected[pending[j]] <- available[[j]]
    }
    grid <- grid[selected]
    names(grid) <- columns
    grid
}
