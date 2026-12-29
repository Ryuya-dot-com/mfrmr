viewer_audit <- function(raw, ratings, person, facets, score, work = NULL, roster = NULL) {
  ids <- unique(c(person, facets, work))
  if (!is.null(roster)) {
    if (!is.data.frame(roster) || !nrow(roster) || anyDuplicated(names(roster)))
      stop("Supply an assignment plan with at least one row and unique column names.")
    absent_ids <- setdiff(ids, names(roster))
    if (length(absent_ids))
      stop("The assignment plan is missing ", paste(absent_ids, collapse = ", "), ".")
    for (id in ids) {
      v <- as.character(roster[[id]])
      if (anyNA(v) || any(!nzchar(v) | v == "NA" | v != trimws(v)))
        stop("Check assignment plan column '", id, "' for blank IDs, NA or surrounding spaces.")
    }
  }

  # prepare_ratings preserves source row names even when identical IDs repeat.
  input <- seq_len(nrow(raw))
  kept <- match(row.names(ratings), row.names(raw))
  if (anyNA(kept) || !all(vapply(ids, function(id)
      identical(raw[[id]][kept], ratings[[id]]), logical(1))))
    stop("Retained ratings do not align with the input rows.")

  # Encode labels jointly before combining columns, as in .mfrm_composite_key.
  parts <- lapply(ids, function(id) {
    x <- c(as.character(raw[[id]]), as.character(roster[[id]]))
    match(x, unique(x))
  })
  key <- do.call(paste, parts)
  group <- match(key, unique(key))
  given <- group[input]
  supplied <- tabulate(given, nbins = max(group))
  planned <- rep.int(NA_integer_, length(supplied))
  plan <- rep.int("Not checked", length(input))
  absent <- raw[0, ids, drop = FALSE]
  line <- gaps <- integer()
  unplanned <- NA_integer_
  if (!is.null(roster)) {
    requested <- group[-input]
    planned <- tabulate(requested, nbins = length(supplied))
    difference <- supplied - planned
    unplanned <- sum(pmax(difference, 0L))
    plan <- ifelse(supplied[given] == 1L, "Matched", "Counts match")
    plan[difference[given] < 0L] <- "Shortfall for these IDs"
    plan[difference[given] > 0L] <- "Surplus for these IDs"
    plan[planned[given] == 0L] <- "Unplanned"

    # Preserve each shortfall, but never guess which repeated slot was missed.
    ord <- order(requested, method = "radix")
    sorted <- requested[ord]
    occurrence <- seq_along(ord) - match(sorted, sorted) + 1L
    line <- sort(ord[occurrence > supplied[sorted]])
    gaps <- requested[line]
    absent <- roster[line, ids, drop = FALSE]
    line[supplied[gaps] > 0L] <- NA_integer_
  }
  fields <- raw[c(ids, score)]
  reserved <- c("Input row", "Plan row", "Status", "Repeated IDs", "Inputs for IDs",
                "Planned for IDs", "Plan")
  names(fields) <- make.unique(c(reserved, names(fields)))[-seq_along(reserved)]
  names(absent) <- names(fields)[seq_along(ids)]
  rows <- data.frame("Input row" = input, fields,
                     Status = ifelse(input %in% kept, "Retained", "Excluded (missing score)"),
                     "Repeated IDs" = supplied[given] > 1L,
                     "Inputs for IDs" = supplied[given], "Planned for IDs" = planned[given],
                     Plan = plan, row.names = NULL, check.names = FALSE)
  absent <- data.frame("Plan row" = line, absent, "Inputs for IDs" = supplied[gaps],
                       "Planned for IDs" = planned[gaps], row.names = NULL, check.names = FALSE)
  counts <- c(input = nrow(raw), retained = nrow(ratings), missing = nrow(raw) - nrow(ratings),
              duplicates = sum(duplicated(given)), planned = sum(planned),
              absent = if (is.null(roster)) NA_integer_ else nrow(absent), unplanned = unplanned)
  summary <- data.frame(Measure = c("Input rows", "Retained ratings", "Excluded missing scores",
                                    "Extra input rows with repeated IDs", "Planned assignments",
                                    "Planned assignments without an input row",
                                    "Input rows in excess of the plan"),
                        Rows = unname(counts))
  list(summary = summary, rows = rows, absent = absent, counts = counts)
}
