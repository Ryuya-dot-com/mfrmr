viewer_descriptives <- function(ratings, person, facets, score, grades) {
  scores <- ratings[[score]]
  units <- ratings[[person]]
  rows <- seq_along(scores)
  index <- match(scores, grades)
  if (!length(rows)) stop("No ratings remain to summarize.")
  if (anyNA(index)) stop("A retained score is outside the declared rubric.")

  summarize <- function(groups) {
    estimates <- t(vapply(groups, function(i) {
      x <- scores[i]
      q <- if (length(i) == 1L) rep(unname(x), 5L) else stats::quantile(x, names = FALSE)
      c(Mean = mean(x), SD = stats::sd(x), Min = q[1], Q1 = q[2],
        Median = q[3], Q3 = q[4], Max = q[5])
    }, numeric(7L)))
    data.frame(Ratings = lengths(groups),
               Units = vapply(groups, function(i) length(unique(units[i])), integer(1L)),
               estimates, row.names = NULL)
  }

  by_facet <- lapply(facets, function(f) {
    groups <- split(rows, as.character(ratings[[f]]))
    data.frame(Facet = f, Level = names(groups), summarize(groups))
  })
  counts <- tabulate(index, nbins = length(grades))
  list(overall = summarize(list(rows)),
       by_facet = do.call(rbind, by_facet),
       frequencies = data.frame(Score = grades, Ratings = counts,
                                Percent = 100 * counts / length(rows)))
}
