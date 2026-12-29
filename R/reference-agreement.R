.mfrm_check_agreement_grades <- function(x, source) {
  if (is.numeric(x)) {
    bad <- which(is.nan(x) | is.infinite(x))
    if (length(bad))
      stop("Invalid ", source, " score at row ", bad[1L], " (", x[bad[1L]],
           "). Supply finite grades or NA for a missing grade.", call. = FALSE)
  }
}

.mfrm_reference_agreement <- function(data, reference, unit, score, reference_score,
                                     categories, by = character(), labelled = FALSE) {
  if (!is.data.frame(data) || !nrow(data) || !is.data.frame(reference) ||
      anyDuplicated(names(data)) || anyDuplicated(names(reference)) ||
      !is.character(unit) || !length(unit) || anyDuplicated(unit) ||
      !is.character(by) || anyDuplicated(by))
    stop("Supply rating and reference tables, unique unit keys and grouping columns.", call. = FALSE)
  if (length(score) != 1L || !is.character(score) || !score %in% names(data) ||
      length(reference_score) != 1L || !is.character(reference_score) ||
      !reference_score %in% names(reference))
    stop("Select existing observed and reference score columns.", call. = FALSE)
  if (!is.atomic(categories) || !is.null(dim(categories)) ||
      (is.numeric(categories) && any(!is.finite(categories))))
    stop("Supply finite ordered categories as a vector.", call. = FALSE)
  numeric_levels <- if (is.numeric(categories)) as.double(categories)
  categories <- as.character(categories)
  if (length(categories) < 2L || anyNA(categories) || anyDuplicated(categories) || any(!nzchar(categories)))
    stop("Supply distinct ordered categories, from low to high.", call. = FALSE)
  keys <- function(d) {
    k <- lapply(unit, function(nm) .mfrm_change_column(d, nm))
    as.data.frame(stats::setNames(k, paste0("key", seq_along(k))), stringsAsFactors = FALSE)
  }
  index <- function(x, source) {
    if (!is.atomic(x) || !is.null(dim(x))) stop("Grades must be a vector.", call. = FALSE)
    .mfrm_check_agreement_grades(x, source)
    if (is.numeric(x) && length(numeric_levels)) {
      ord <- order(numeric_levels)
      value <- ord[.mfrm_grade_index(as.double(x), numeric_levels[ord])]
    } else value <- match(as.character(x), categories)
    if (any(is.na(value) & !is.na(x)))
      stop("A nonmissing grade is outside the declared categories.", call. = FALSE)
    value
  }
  data <- as.data.frame(data)
  obs <- keys(data)
  ref <- keys(reference)
  if (anyDuplicated(ref)) stop("Use one reference per unit key.", call. = FALSE)
  ref$ref_index <- index(reference[[reference_score]], "reference")
  matched <- .mfrm_left_join(obs, ref, by = names(obs))
  given <- index(data[[score]], "observed")
  error <- matched$ref_index - given
  fields <- c("Planned", "Scored", "Referenced", "Compared", "Matches", "Exact",
              "WithinOne", "Harsher", "MoreLenient", "MeanAbsoluteError", "MeanHarshness")
  if (labelled) fields[c(8L, 9L, 11L)] <- c("BelowReference", "AboveReference", "MeanReferenceMinusObserved")
  if (any(by %in% fields)) stop("A grouping column conflicts with a result column.", call. = FALSE)
  groups <- lapply(by, function(nm) {
    x <- .mfrm_change_column(data, nm)
    match(x, unique(x))
  })
  rows <- if (length(by)) split(seq_len(nrow(data)), do.call(paste, groups)) else list(seq_len(nrow(data)))
  result <- do.call(rbind, lapply(rows, function(i) {
    e <- error[i]
    e <- e[!is.na(e)]
    summary <- data.frame(Planned = length(i), Scored = sum(!is.na(given[i])),
               Referenced = sum(!is.na(matched$ref_index[i])), Compared = length(e),
               Matches = sum(e == 0), Exact = if (length(e)) mean(e == 0) else NA_real_,
               WithinOne = if (length(e)) mean(abs(e) <= 1L) else NA_real_,
               Harsher = sum(e > 0), MoreLenient = sum(e < 0),
               MeanAbsoluteError = if (length(e)) mean(abs(e)) else NA_real_,
               MeanHarshness = if (length(e)) mean(e) else NA_real_)
    names(summary) <- fields
    cbind(data[i[1L], by, drop = FALSE], summary)
  }))
  rownames(result) <- NULL
  result
}
