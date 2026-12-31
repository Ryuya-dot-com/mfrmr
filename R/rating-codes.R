# Bound the tolerance in rubric units. At very large offsets an integer
# category must never be merged into its neighbour.
.mfrm_grade_tol <- function(x, levels) {
  pmin(1e-8, 8 * .Machine$double.eps * pmax(abs(x), min(1, max(abs(levels)))))
}

# A category sum determines the grade sum for any panel only on an affine rubric.
.mfrm_grade_step <- function(levels) {
  step <- (levels[length(levels)] - levels[1L]) / (length(levels) - 1L)
  implied <- levels[1L] + (seq_along(levels) - 1L) * step
  if (!is.finite(step) || any(abs(implied - levels) > .mfrm_grade_tol(levels, levels)))
    return(NA_real_)
  step
}

# Labels are finite and sorted. Only a unique match within roundoff is usable.
.mfrm_grade_index <- function(x, levels) {
  pos <- match(x, levels)
  left <- which(is.na(pos) & is.finite(x))
  if (!length(left)) return(pos)
  y <- x[left]
  i <- findInterval(y, levels)
  lo <- pmax(1L, i)
  hi <- pmin(length(levels), i + 1L)
  tol <- .mfrm_grade_tol(y, levels)
  below <- abs(y - levels[lo]) <= tol
  above <- abs(y - levels[hi]) <= tol
  if (any(below & above & lo != hi))
    stop("Ambiguous numeric category. Use distinct ordered grade labels.", call. = FALSE)
  pos[left[below]] <- lo[below]
  pos[left[above]] <- hi[above]
  pos
}

.mfrm_rating_scale <- function(rating_levels, rating_min = NULL, rating_max = NULL,
                               missing_codes = NULL, category_support = NULL) {
  codes <- numeric()
  if (!is.null(missing_codes) && !isFALSE(missing_codes)) {
    codes <- suppressWarnings(as.double(.mfrm_missing_rule(missing_codes)$codes))
    codes <- unique(codes[is.finite(codes)])
  }
  if (is.null(rating_levels)) {
    # Match the integer acceptance rule in ingestion. A sentinel is global,
    # so a collision in even one declared ladder is ambiguous.
    possible <- round(codes[.mfrm_integer_grade(codes)])
    if (length(possible)) {
      lo <- if (!is.null(rating_min)) .mfrm_validate_rating_bound(rating_min, "rating_min")
      hi <- if (!is.null(rating_max)) .mfrm_validate_rating_bound(rating_max, "rating_max")
      inside <- if (length(lo) && length(hi)) possible >= lo & possible <= hi else possible %in% c(lo, hi)
      if (any(inside))
        stop("A missing code overlaps the declared rating range. Choose a code outside the scale or mark missing ratings as NA.", call. = FALSE)
      if (!is.null(category_support) && any(vapply(possible, function(k)
          any(k >= category_support$Min & k <= category_support$Max), logical(1))))
        stop("A missing code overlaps category_support. Choose a code outside all declared scales.", call. = FALSE)
    }
    return(NULL)
  }
  if (!is.null(rating_min) || !is.null(rating_max))
    stop("Use rating_levels alone, without rating_min or rating_max.", call. = FALSE)
  if (!is.numeric(rating_levels) || is.object(rating_levels) || !is.null(dim(rating_levels)) ||
      length(rating_levels) < 2L || any(!is.finite(rating_levels)) ||
      any(diff(as.double(rating_levels)) <= 2 * .mfrm_grade_tol(rating_levels[-1L], rating_levels)))
    stop("Supply at least two distinct, strictly increasing finite numeric rating_levels.", call. = FALSE)
  if (anyDuplicated(as.character(rating_levels)) || !is.finite(diff(range(as.double(rating_levels)))))
    stop("Use distinct printable grade labels on a smaller scale in rating_levels.", call. = FALSE)
  if (!is.null(missing_codes) && !isFALSE(missing_codes)) {
    # A score-only conversion must not recode any identifiers.
    probe <- .mfrm_recode_fit_input(data.frame(value = rating_levels), character(), character(),
                                    "value", missing_codes)
    if (any(!is.na(.mfrm_grade_index(codes, rating_levels))) || anyNA(probe$value))
      stop("A missing code overlaps rating_levels.", call. = FALSE)
  }
  as.double(rating_levels)
}

.mfrm_rating_values <- function(x) {
  x$rating_levels %||% seq.int(x$rating_min, x$rating_max %||% (x$rating_min + x$n_cat - 1L))
}

.mfrm_rating_codes <- function(score, rating_levels, missing_codes = NULL) {
  rating_levels <- .mfrm_rating_scale(rating_levels, missing_codes = missing_codes)
  if (is.null(rating_levels)) stop("Supply rating_levels.", call. = FALSE)
  if (!is.null(missing_codes) && !isFALSE(missing_codes)) {
    .mfrm_score_values(score)
    score <- .mfrm_recode_fit_input(data.frame(value = score, stringsAsFactors = FALSE),
                                   character(), character(), "value", missing_codes)$value
  }
  x <- .mfrm_score_values(score)
  pos <- .mfrm_grade_index(x, rating_levels)
  blank <- if (is.character(score)) !nzchar(trimws(score)) else FALSE
  bad <- which(is.na(pos) & ((!is.na(score) & !blank) | is.nan(x)))
  if (length(bad))
    stop("Score outside rating_levels at row ", bad[1L], ". Check the rubric or missing codes.", call. = FALSE)
  pos - 1L
}

# Endpoints supplied by the user refer to grades even when they look like indices.
.mfrm_code_endpoints <- function(table, fields, rating_levels) {
  if (is.null(rating_levels) || !is.data.frame(table)) return(table)
  for (field in intersect(fields, names(table))) {
    if (!is.numeric(table[[field]])) stop("Supply numeric grades for ", field, ".", call. = FALSE)
    table[[field]] <- .mfrm_rating_codes(table[[field]], rating_levels)
  }
  table
}

.mfrm_original_ratings <- function(enc) {
  d <- enc$retained_data
  if (!is.null(enc$rating_levels)) d[[enc$score_col]] <- enc$rating_levels[enc$score0 + 1L]
  d
}
