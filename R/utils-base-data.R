# Internal base-R data-wrangling helpers replacing dplyr and tidyr.
# All helpers are internal (not exported), NA-safe, and order-preserving.

.mfrm_ungroup <- function(data) {
    if (inherits(data, "grouped_df")) {
        cls <- setdiff(class(data), "grouped_df")
        if (!length(cls)) cls <- "data.frame"
        class(data) <- cls
        attr(data, "groups") <- NULL
    }
    data
}

# Prepare a temporary sort key so base radix sorting accepts unmarked non-ASCII
# character vectors (e.g., Japanese strings read by read.csv() with "unknown"
# encoding) without mutating the caller's values or encodings.
.mfrm_radix_prep <- function(x) {
    if (!is.character(x) || !length(x)) return(x)
    xp <- enc2utf8(x)
    unk <- !is.na(xp) & Encoding(xp) == "unknown"
    if (any(unk)) {
        non_ascii <- grepl("[^\\x01-\\x7f]", xp[unk], useBytes = TRUE)
        if (any(non_ascii)) {
            idx <- which(unk)[non_ascii]
            ok_utf8 <- validUTF8(xp[idx])
            if (any(ok_utf8)) Encoding(xp[idx[ok_utf8]]) <- "UTF-8"
            if (any(!ok_utf8)) Encoding(xp[idx[!ok_utf8]]) <- "bytes"
        }
    }
    if (any(Encoding(xp) == "bytes")) {
        non_na <- !is.na(xp)
        if (any(non_na)) Encoding(xp[non_na]) <- "bytes"
    }
    xp
}

.mfrm_order_radix <- function(..., na.last = TRUE, decreasing = FALSE) {
    args <- lapply(list(...), .mfrm_radix_prep)
    if (!length(args)) return(integer(0))
    do.call(order, c(args, list(na.last = na.last, decreasing = decreasing, method = "radix")))
}

.mfrm_sort_radix <- function(x, decreasing = FALSE, na.last = NA) {
    if (!length(x)) return(x)
    if (is.na(na.last)) {
        x <- x[!is.na(x)]
        if (!length(x)) return(x)
        ord <- .mfrm_order_radix(x, na.last = TRUE, decreasing = decreasing)
        return(x[ord])
    }
    ord <- .mfrm_order_radix(x, na.last = na.last, decreasing = decreasing)
    x[ord]
}

.mfrm_replace_na <- function(x, value) {
    if (length(x) > 0L) x[is.na(x)] <- value
    x
}

.mfrm_typed_na <- function(template, n) {
    if (is.factor(template)) {
        return(factor(rep(NA_character_, n), levels = levels(template), ordered = is.ordered(template)))
    }
    if (is.integer(template)) return(rep(NA_integer_, n))
    if (is.double(template)) return(rep(NA_real_, n))
    if (is.logical(template)) return(rep(NA, n))
    if (is.character(template)) return(rep(NA_character_, n))
    if (is.complex(template)) return(rep(NA_complex_, n))
    out <- template[rep(NA_integer_, n)]
    out
}

.mfrm_bind_rows <- function(dfs, as_tibble = NULL) {
    keep <- vapply(dfs, function(d) is.data.frame(d) && ncol(d) > 0L, logical(1))
    dfs <- dfs[keep]
    if (!length(dfs)) {
        if (isTRUE(as_tibble)) return(tibble::tibble())
        return(data.frame())
    }
    if (is.null(as_tibble)) as_tibble <- inherits(dfs[[1L]], "tbl_df")
    all_cols <- unique(unlist(lapply(dfs, names), use.names = FALSE))
    templates <- list()
    for (col in all_cols) {
        for (d in dfs) {
            if (col %in% names(d)) {
                templates[[col]] <- d[[col]]
                break
            }
        }
    }
    # Normalize each frame to plain data.frame with all columns in union order
    normalized <- lapply(dfs, function(d) {
        nr <- nrow(d)
        cols <- vector("list", length(all_cols))
        names(cols) <- all_cols
        for (col in all_cols) {
            if (col %in% names(d)) {
                cols[[col]] <- d[[col]]
            } else {
                cols[[col]] <- .mfrm_typed_na(templates[[col]], nr)
            }
        }
        as.data.frame(cols, stringsAsFactors = FALSE, check.names = FALSE)
    })
    out <- do.call(rbind, normalized)
    rownames(out) <- NULL
    if (isTRUE(as_tibble)) tibble::as_tibble(out) else out
}

# A first-occurrence index is an exact code for the columns visited so far.
# Pair it with the next column in base n, then compress before adding another.
# Bound n so the intermediate codes are exactly representable as doubles.
.mfrm_cell_duplicates <- function(x, all_rows = FALSE) {
  n <- nrow(x)
  fallback <- function() {
    d <- duplicated(x)
    if (all_rows) d | duplicated(x, fromLast = TRUE) else d
  }
  if (n < 2L || n > 2^26 || ncol(x) < 2L) return(fallback())
  if (!identical(class(x), "data.frame")) return(fallback())
  key <- NULL
  for (j in seq_len(ncol(x))) {
    z <- x[[j]]
    if (is.factor(z)) z <- as.numeric(z)
    if (is.object(z) || !is.null(dim(z)) ||
        !typeof(z) %in% c("integer", "double", "character", "logical")) return(fallback())
    id <- match(z, z)
    key <- if (j == 1L) id else (match(key, key) - 1) * n + id
  }
  d <- duplicated(key)
  if (all_rows) d <- d | duplicated(key, fromLast = TRUE)
  d
}

# Build collision-free string keys across one or more data frames for `cols`.
.mfrm_composite_key <- function(df_list, cols) {
    lens <- vapply(df_list, nrow, integer(1))
    total <- sum(lens)
    if (total == 0L) return(lapply(lens, function(n) character(0)))
    if (length(cols) == 0L) {
        return(lapply(lens, function(n) rep.int("1", n)))
    }
    parts <- vector("list", length(cols))
    for (j in seq_along(cols)) {
        col <- cols[j]
        col_vals <- lapply(df_list, function(d) {
            v <- d[[col]]
            if (is.factor(v)) as.character(v) else v
        })
        # Combine with type-safe concatenation
        all_v <- do.call(c, col_vals)
        u <- unique(all_v)
        parts[[j]] <- match(all_v, u)
    }
    combined <- if (length(parts) == 1L) {
        as.character(parts[[1L]])
    } else {
        do.call(paste, c(parts, list(sep = " ")))
    }
    offsets <- cumsum(c(0L, lens))
    out <- vector("list", length(df_list))
    for (i in seq_along(df_list)) {
        if (lens[i] == 0L) {
            out[[i]] <- character(0)
        } else {
            out[[i]] <- combined[(offsets[i] + 1L):offsets[i + 1L]]
        }
    }
    out
}

# Integer group IDs 1..G in sorted key order (matching dplyr::group_by sort order; NA == NA).
.mfrm_group_id <- function(df, cols = names(df)) {
    nr <- nrow(df)
    if (nr == 0L) return(integer(0))
    if (length(cols) == 0L) return(rep.int(1L, nr))
    k <- .mfrm_composite_key(list(df), cols)[[1L]]
    first_idx <- which(!duplicated(k))
    ord <- do.call(.mfrm_order_radix, c(lapply(cols, function(col) df[[col]][first_idx]), list(na.last = TRUE)))
    sorted_keys <- k[first_idx[ord]]
    match(k, sorted_keys)
}

# Unique sorted group keys paired with integer row-index vectors preserving within-group order.
.mfrm_group_indices_list <- function(df, cols) {
    nr <- nrow(df)
    key_df <- as.data.frame(df[, cols, drop = FALSE], stringsAsFactors = FALSE, check.names = FALSE)
    if (nr == 0L) {
        return(list(keys = key_df[0L, , drop = FALSE], rows = list()))
    }
    if (length(cols) == 0L) {
        return(list(keys = data.frame(row.names = 1L), rows = list(seq_len(nr))))
    }
    gid <- .mfrm_group_id(key_df, cols)
    first_pos <- match(seq_len(max(gid)), gid)
    keys <- key_df[first_pos, , drop = FALSE]
    rownames(keys) <- NULL
    rows <- unname(split(seq_len(nr), gid))
    list(keys = keys, rows = rows)
}

.mfrm_left_join <- function(x, y, by) {
    is_tbl <- inherits(x, "tbl_df")
    x_df <- as.data.frame(x, stringsAsFactors = FALSE, check.names = FALSE)
    y_df <- as.data.frame(y, stringsAsFactors = FALSE, check.names = FALSE)
    extra_cols <- setdiff(names(y_df), by)
    if (!length(extra_cols)) {
        rownames(x_df) <- NULL
        return(if (is_tbl) tibble::as_tibble(x_df) else x_df)
    }
    if (nrow(x_df) == 0L) {
        for (col in extra_cols) x_df[[col]] <- .mfrm_typed_na(y_df[[col]], 0L)
        rownames(x_df) <- NULL
        return(if (is_tbl) tibble::as_tibble(x_df) else x_df)
    }
    keys <- .mfrm_composite_key(list(x_df, y_df), by)
    kx <- keys[[1L]]
    ky <- keys[[2L]]
    if (!anyDuplicated(ky)) {
        m <- match(kx, ky)
        out <- cbind(x_df, y_df[m, extra_cols, drop = FALSE])
    } else {
        y_idx_map <- split(seq_len(nrow(y_df)), ky)
        x_rep <- integer(0)
        y_rep <- integer(0)
        matched_lists <- y_idx_map[kx]
        lens <- vapply(matched_lists, function(v) if (is.null(v)) 1L else length(v), integer(1))
        x_rep <- rep.int(seq_len(nrow(x_df)), lens)
        y_rep <- unlist(lapply(matched_lists, function(v) if (is.null(v)) NA_integer_ else v), use.names = FALSE)
        out <- cbind(x_df[x_rep, , drop = FALSE], y_df[y_rep, extra_cols, drop = FALSE])
    }
    rownames(out) <- NULL
    if (is_tbl) tibble::as_tibble(out) else out
}

.mfrm_semi_join <- function(x, y, by) {
    is_tbl <- inherits(x, "tbl_df")
    x_df <- as.data.frame(x, stringsAsFactors = FALSE, check.names = FALSE)
    y_df <- as.data.frame(y, stringsAsFactors = FALSE, check.names = FALSE)
    if (nrow(x_df) == 0L || nrow(y_df) == 0L) {
        out <- x_df[0L, , drop = FALSE]
        rownames(out) <- NULL
        return(if (is_tbl) tibble::as_tibble(out) else out)
    }
    keys <- .mfrm_composite_key(list(x_df, y_df), by)
    keep <- keys[[1L]] %in% keys[[2L]]
    out <- x_df[keep, , drop = FALSE]
    rownames(out) <- NULL
    if (is_tbl) tibble::as_tibble(out) else out
}

.mfrm_anti_join <- function(x, y, by) {
    is_tbl <- inherits(x, "tbl_df")
    x_df <- as.data.frame(x, stringsAsFactors = FALSE, check.names = FALSE)
    y_df <- as.data.frame(y, stringsAsFactors = FALSE, check.names = FALSE)
    if (nrow(x_df) == 0L || nrow(y_df) == 0L) {
        rownames(x_df) <- NULL
        return(if (is_tbl) tibble::as_tibble(x_df) else x_df)
    }
    keys <- .mfrm_composite_key(list(x_df, y_df), by)
    keep <- !(keys[[1L]] %in% keys[[2L]])
    out <- x_df[keep, , drop = FALSE]
    rownames(out) <- NULL
    if (is_tbl) tibble::as_tibble(out) else out
}

.mfrm_inner_join <- function(x, y, by) {
    is_tbl <- inherits(x, "tbl_df")
    kept <- .mfrm_semi_join(x, y, by)
    out <- .mfrm_left_join(kept, y, by)
    if (is_tbl) tibble::as_tibble(out) else as.data.frame(out, stringsAsFactors = FALSE, check.names = FALSE)
}
