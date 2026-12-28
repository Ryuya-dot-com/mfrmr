# Cutoffs on different scales can have identical numeric values. Never guess
# the scale from the magnitude or from names used as decision labels.
.mfrm_cut_input <- function(x, unit, arg = "cut_scores", notify = FALSE) {
    if (is.null(x)) return(NULL)
    if (!is.list(x)) {
        if (notify && is.numeric(x)) {
            message("Numeric `", arg, "` uses ", if (unit == "fair") "Fair(M) rubric points" else "ability logits",
                    ". Use `", arg, " = list(", unit, " = ...)` to specify the unit explicitly.")
        }
        return(x)
    }
    if (is.object(x) || !is.null(dim(x)) || length(x) != 1L ||
        !identical(names(x), unit) || is.null(x[[1L]]) || is.list(x[[1L]]) || !length(x[[1L]]))
        stop("Wrong or missing unit for `", arg, "`. Use `list(", unit,
             " = ...)` with one nonempty numeric vector.", call. = FALSE)
    x[[1L]]
}

# A raw sum has a single category-sum conversion for equally spaced rubrics.
# Accept only grid points, including an optional cut one step above the maximum.
.mfrm_sum_cut <- function(x, arg, grades, n) {
    if (!is.list(x) || !identical(names(x), "rubric_sum"))
        return(.mfrm_cut_input(x, "category_sum", arg))
    raw <- .mfrm_cut_input(x, "rubric_sum", arg)
    step <- diff(grades)
    if (!length(step) || any(!is.finite(step)) || any(step <= 0) ||
        any(abs(step / step[1L] - 1) > 1e-10))
        stop("`rubric_sum` requires equally spaced grades. For unequal spacing, specify an explicit category_sum rule.", call. = FALSE)
    if (!is.numeric(raw) || is.complex(raw) || is.object(raw) || !is.null(dim(raw)) || any(!is.finite(raw)))
        stop("`", arg, "` needs finite numeric rubric sums.", call. = FALSE)
    index <- (raw - n * grades[1L]) / step[1L]
    if (any(!is.finite(index)) || any(abs(index - round(index)) > 1e-8))
        stop("`", arg, "` must fall on the rubric-sum grid. Check the number of ratings and the rubric.", call. = FALSE)
    round(index)
}

mfrm_validate_cut_scores <- function(cut_scores, arg = "cut_scores", notify = TRUE) {
    cut_scores <- .mfrm_cut_input(cut_scores, "logit", arg, notify)
    if (is.null(cut_scores))
        return(NULL)
    if (!is.numeric(cut_scores) || is.complex(cut_scores) || is.object(cut_scores) || !is.null(dim(cut_scores)) ||
        !length(cut_scores) || any(!is.finite(cut_scores)) || any(diff(cut_scores) <= 0))
        stop("`", arg, "` must be a finite, strictly increasing numeric vector.", call. = FALSE)
    labels <- names(cut_scores)
    if (!is.null(labels) && (anyNA(labels) || any(!nzchar(trimws(labels))) || anyDuplicated(labels)))
        stop("Names of `cut_scores` must be distinct, nonempty labels.", call. = FALSE)
    cut_scores
}
