# Only a common response and rubric cell establishes a direct rater link.
.mfrm_double_scoring <- function(data, person, facets, rater, response_id, scoring_occasion) {
  single <- function(x) is.character(x) && length(x) == 1L && !is.na(x) &&
    is.null(dim(x)) && nzchar(trimws(x))
  if (!is.data.frame(data) || anyDuplicated(names(data)) ||
      !single(person) || !single(rater) || !is.character(facets) || !is.null(dim(facets)) ||
      anyNA(facets) || any(!nzchar(trimws(facets))) || anyDuplicated(c(person, facets)) ||
      !rater %in% facets)
    stop("Supply a data frame with unique column names, a person ID and distinct facets including rater_facet.", call. = FALSE)
  if (!single(response_id) || response_id == rater)
    stop("Supply response_id naming the response within each person, distinct from the rater.", call. = FALSE)
  context <- setdiff(facets, c(rater, response_id))
  response <- unique(c(person, response_id))
  unit <- c(response, context)
  if (!is.null(scoring_occasion) && (!single(scoring_occasion) ||
      scoring_occasion %in% c(unit, rater)))
    stop("scoring_occasion must name a separate column outside the facets and response IDs.", call. = FALSE)
  keys <- c(unit, rater, scoring_occasion)
  if (!all(keys %in% names(data)))
    stop("Missing scoring ID column(s): ", paste(setdiff(keys, names(data)), collapse = ", "), call. = FALSE)
  d <- as.data.frame(data[keys], optional = TRUE)
  for (col in keys) {
    v <- d[[col]]
    if (!is.atomic(v) || !is.null(dim(v)) || is.complex(v) || anyNA(v) ||
        (is.numeric(v) && any(!is.finite(v))))
      stop("Supply complete, finite scoring IDs in ", col, ".", call. = FALSE)
    s <- trimws(as.character(v))
    if (is.numeric(v) && length(unique(v)) != length(unique(s)))
      stop("Distinct numeric IDs in ", col, " share a printed label. Supply character IDs.", call. = FALSE)
    if (anyNA(s) || any(!nzchar(s))) stop("Blank scoring ID in ", col, ".", call. = FALSE)
    d[[col]] <- s
  }
  resp <- .mfrm_group_id(d, response)
  cell <- if (length(context)) .mfrm_group_id(d, unit) else resp
  names_r <- .mfrm_sort_radix(unique(d[[rater]]))
  nr <- length(names_r)
  ri <- match(d[[rater]], names_r)
  first <- function(x) match(seq_len(max(0L, x)), x)
  ir <- first(resp)
  ic <- first(cell)
  parent <- resp[ic]
  entry <- .mfrm_group_id(data.frame(cell, ri))
  ie <- first(entry)
  distinct <- !duplicated(entry)
  reads <- !duplicated(cbind(resp, ri))
  counts <- tabulate(cell[distinct], length(ic))
  common <- counts == nr & nr > 1L
  n_shared <- tabulate(parent[counts > 1L], length(ir))
  all_read <- tabulate(parent[common], length(ir)) > 0L
  responses <- data.frame(Person = d[[person]][ir], Response = d[[response_id]][ir],
                          Rows = tabulate(resp, length(ir)), Raters = tabulate(resp[reads], length(ir)),
                          Cells = tabulate(parent, length(ir)), SharedCells = n_shared, Common = all_read)
  repeats <- tabulate(cell[!distinct], length(ic))
  duplicates <- rescores <- rep.int(NA_integer_, length(ic))
  if (!is.null(scoring_occasion)) {
    repeated <- duplicated(cbind(cell, ri, match(d[[scoring_occasion]], unique(d[[scoring_occasion]]))))
    duplicates <- tabulate(cell[repeated], length(ic))
    rescores <- repeats - duplicates
  }
  cells <- data.frame(Person = d[[person]][ic], Response = d[[response_id]][ic],
                      Rows = counts + repeats, Raters = counts, RepeatRows = repeats,
                      Rescores = rescores, DuplicateRows = duplicates)
  for (col in context) cells[[paste0("Context.", col)]] <- d[[col]][ic]
  # Keep the rater behind every repeated cell visible for follow-up.
  records <- cells[cell[ie], c("Person", "Response", if (length(context)) paste0("Context.", context)), drop = FALSE]
  rownames(records) <- NULL
  records$Rater <- names_r[ri[ie]]
  records$Rows <- tabulate(entry, length(ie))
  records$RepeatRows <- records$Rows - 1L
  records$DuplicateRows <- if (is.null(scoring_occasion)) rep.int(NA_integer_, length(ie)) else
    tabulate(entry[repeated], length(ie))
  records$Rescores <- records$RepeatRows - records$DuplicateRows
  edges <- data.frame(Person = cell[ie], Rater = records$Rater)
  group <- function(e) {
    ids <- stats::setNames(rep.int(NA_integer_, nr), names_r)
    if (nrow(e)) {
      z <- mfrm_bipartite_components(e, "Rater", "cell", include_membership = TRUE)$membership
      ids[names(z)] <- z
      ids[] <- match(ids, unique(ids[!is.na(ids)]))
    }
    ids
  }
  membership <- group(edges)
  without <- NULL
  if (any(all_read)) {
    # Remove every criterion of a common response together.
    rest <- group(edges[!all_read[parent[edges$Person]], , drop = FALSE])
    without <- list(n_common = sum(all_read), n_remaining = sum(!all_read),
                    n_components = length(unique(rest[!is.na(rest)])), membership = rest)
  }
  pairs <- .mfrm_scoring_pairs(edges, parent, names_r)
  partners <- tabulate(match(c(pairs$RaterA, pairs$RaterB), names_r), nr)
  linked <- counts[cell] > 1L
  shared <- unique(cbind(resp[linked], ri[linked]))
  raters <- data.frame(Rater = names_r, Rows = tabulate(ri, nr),
                       Responses = tabulate(ri[reads], nr), SharedResponses = tabulate(shared[, 2L], nr),
                       Partners = partners, Component = unname(membership))
  overview <- data.frame(Rows = nrow(d), Persons = length(unique(d[[person]])),
    Responses = nrow(responses), Cells = nrow(cells), Raters = nr, Assignments = sum(reads),
    SharedResponses = sum(n_shared > 0L), SharedCells = sum(counts > 1L),
    DirectPairs = nrow(pairs), PossiblePairs = choose(nr, 2L), Components = length(unique(membership)),
    CommonResponses = sum(all_read), RepeatRows = sum(repeats),
    Rescores = if (is.null(scoring_occasion)) NA_integer_ else sum(rescores),
    DuplicateRows = if (is.null(scoring_occasion)) NA_integer_ else sum(duplicates),
    MaxPairShare = if (nrow(pairs)) max(pairs$SharedResponses) / sum(pairs$SharedResponses) else NA_real_)
  list(overview = overview, responses = responses, raters = raters, pairs = pairs,
       cells = cells, records = records, without_common = without)
}

.mfrm_scoring_pairs <- function(edges, parent, raters) {
  if (!nrow(edges)) return(data.frame(RaterA = character(), RaterB = character(),
                                     SharedResponses = integer(), SharedCells = integer()))
  pairs <- .mfrm_graph_pairs(edges)
  shared <- pairs$Shared
  if (nrow(pairs) && anyDuplicated(parent)) {
    # Intersect cells before counting responses to avoid disjoint criteria.
    r <- match(edges$Rater, raters)
    by_cell <- split(r, factor(edges$Person, levels = seq_along(parent)))
    by_rater <- split(edges$Person, factor(r, levels = seq_along(raters)))
    a <- match(pairs$RaterA, raters)
    b <- match(pairs$RaterB, raters)
    for (i in unique(a)) {
      cells <- by_rater[[i]]
      panel <- by_cell[cells]
      other <- unlist(panel, use.names = FALSE)
      ids <- rep.int(parent[cells], lengths(panel))
      use <- other > i & !duplicated(cbind(ids, other))
      shared[a == i] <- tabulate(other[use], length(raters))[b[a == i]]
    }
  }
  data.frame(RaterA = pairs$RaterA, RaterB = pairs$RaterB,
             SharedResponses = shared, SharedCells = pairs$Shared)
}

.mfrm_print_double_scoring <- function(d) {
  a <- d$overview
  cat(sprintf("Same-criterion double scoring: %d of %d responses | %d of %d rater pairs | %d component(s)\n",
              a$SharedResponses, a$Responses, a$DirectPairs, a$PossiblePairs, a$Components))
  if (a$RepeatRows > 0L) {
    if (is.na(a$Rescores)) cat("Repeated rows:", a$RepeatRows, "| Supply scoring_occasion to distinguish rescoring.\n")
    else cat("Rescores:", a$Rescores, "| Extra rows on the same occasion:", a$DuplicateRows, "\n")
  }
  if (!is.null(d$without_common)) {
    w <- d$without_common
    cat(sprintf("Without %d common response(s): %d component(s), %d rater(s) with no rows left.\n",
                w$n_common, w$n_components, sum(is.na(w$membership))))
  }
}
