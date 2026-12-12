# Match raters who scored BOTH criteria on the same performance. Each
# performance contributes unit mass to both correlations, regardless of panel size.
.mfrm_pair_design <- function(enc, rater, criterion, unit) {
  d <- as.data.frame(enc$retained_data)
  keys <- unique(c(enc$person_col, unit, setdiff(enc$base_facets, c(rater, criterion))))
  id <- function(cols) dplyr::group_indices(dplyr::group_by(d[cols], dplyr::across(dplyr::everything())))
  work <- id(keys)
  slot <- id(c(keys, rater))
  levels <- sort(unique(as.character(d[[criterion]])), method = "radix")
  if (length(levels) < 2L) return(list())
  rows <- split(which(enc$weight > 0), factor(as.character(d[[criterion]][enc$weight > 0]), levels = levels))
  lapply(utils::combn(levels, 2L, simplify = FALSE), function(pair) {
    a <- rows[[pair[1L]]]
    b <- rows[[pair[2L]]]
    repeated <- unique(c(work[a[duplicated(slot[a])]], work[b[duplicated(slot[b])]]))
    m <- match(slot[a], slot[b])
    ok <- !is.na(m) & !work[a] %in% repeated
    a <- a[ok]
    b <- b[m[ok]]
    n <- tabulate(work[a])[work[a]]
    use <- n >= 2L
    a <- a[use]
    n <- n[use]
    list(pair = pair, a = a, b = b[use], n = n, group = match(work[a], unique(work[a])),
         persons = length(unique(d[[enc$person_col]][a])), repeated = length(repeated))
  })
}

.mfrm_paired_residuals <- function(plan, z, scores, ready) {
  pairs <- lapply(plan, function(p) {
    x <- z[p$a]
    y <- z[p$b]
    same <- other <- NA_real_
    status <- if (!ready) "review_required" else if (p$persons < 3L) "too_few_matched_persons" else
      if (any(!is.finite(x) | !is.finite(y))) "nonfinite_residuals" else
      if (length(unique(scores[p$a])) < 2L || length(unique(scores[p$b])) < 2L) "constant_scores" else
      if (length(unique(x)) < 2L || length(unique(y)) < 2L) "constant_residuals" else "descriptive"
    if (status == "descriptive") {
      w <- 1 / p$n
      x <- x - stats::weighted.mean(x, w)
      y <- y - stats::weighted.mean(y, w)
      den <- sqrt(sum(w * x^2) * sum(w * y^2))
      # Marginal means and variances are unchanged by crossing rater slots.
      total <- rowsum(y, p$group, reorder = FALSE)[p$group, 1L]
      same <- sum(w * x * y) / den
      other <- sum(w * x * (total - y) / (p$n - 1)) / den
    }
    data.frame(CriterionA = p$pair[1], CriterionB = p$pair[2],
      MatchedPersons = p$persons, MatchedUnits = length(unique(p$group)),
      RepeatedUnits = p$repeated, SamePairs = length(p$a), OtherPairs = sum(p$n - 1),
      SameRater = same, OtherRater = other, Gap = same - other, Status = status)
  })
  pairs <- if (length(pairs)) do.call(rbind, pairs) else data.frame()
  n <- sum(is.finite(pairs$Gap))
  gap <- data.frame(Pairs = nrow(pairs), UsablePairs = n,
    Gap = if (n && n == nrow(pairs)) mean(pairs$Gap) else NA_real_,
    Reason = if (!nrow(pairs)) "fewer_than_two_criteria" else if (n < nrow(pairs))
      "incomplete_criterion_pairs" else "")
  list(residual_pairs = pairs, residual_gap = gap)
}
