# Count paths that use a single observed column at a time. Join each rater
# to the first rater at a level, avoiding a quadratic table of rater pairs.
.mfrm_rater_paths <- function(enc, rater_facet, membership = FALSE) {
  active <- which(enc$facet_dummy[seq_along(enc$base_facets)] == 0L)
  r <- match(rater_facet, enc$base_facets)
  if (!length(r) || !r %in% active) return(NULL)
  rater <- enc$facet_mat0[, r] + 1L
  labels <- enc$facet_levels[[r]]
  through <- c(0L, setdiff(active, r))
  tables <- groups <- vector("list", length(through))
  for (k in seq_along(through)) {
    f <- through[k]
    name <- if (f == 0L) enc$person_col else enc$base_facets[f]
    id <- if (f == 0L) enc$person0 else enc$facet_mat0[, f]
    distinct <- !.mfrm_cell_duplicates(data.frame(level = id, rater = rater))
    counts <- tabulate(id[distinct] + 1L)
    first <- rater[match(id, id)]
    other <- which(distinct & first != rater)
    parent <- seq_along(labels)
    if (length(other)) {
      pairs <- unique(cbind(first[other], rater[other]))
      size <- rep.int(1L, length(parent))
      for (i in seq_len(nrow(pairs))) {
        a <- pairs[i, 1L]
        b <- pairs[i, 2L]
        while (a != parent[a]) a <- parent[a]
        while (b != parent[b]) b <- parent[b]
        if (a == b) next
        if (size[a] < size[b]) {
          parent[a] <- b
          size[b] <- size[b] + size[a]
        } else {
          parent[b] <- a
          size[a] <- size[a] + size[b]
        }
      }
      while (any(parent != parent[parent])) parent <- parent[parent]
    }
    roots <- unique(parent[rater])
    tables[[k]] <- data.frame(Through = name, Levels = length(counts),
                              SharedLevels = sum(counts > 1L), CommonToAll = sum(counts == length(labels)),
                              Groups = length(roots))
    if (membership)
      groups[[k]] <- data.frame(Through = name, Rater = labels, Group = match(parent, roots))
  }
  list(overview = do.call(rbind, tables), membership = if (membership) do.call(rbind, groups))
}

# Report observed separation even when a common origin is supplied externally.
.mfrm_path_note <- function(links) {
  if (is.null(links) || nrow(links) < 2L || !any(links$Groups > 1L)) return(NULL)
  together <- links$Through[links$Groups == 1L]
  apart <- links[links$Groups > 1L, , drop = FALSE]
  if (length(together))
    return(paste0("Raters form one group through ", paste(together, collapse = ", "),
                  " and ", paste(sprintf("%d groups through %s", apart$Groups, apart$Through),
                                   collapse = ", "), "."))
  "No single column links all raters."
}

.mfrm_path_advice <- function(links, rank) {
  if (is.null(links) || nrow(links) < 2L || !any(links$Groups > 1L)) return(NULL)
  split <- links$Through[-1L][links$Groups[-1L] > 1L]
  if (length(split))
    return(paste0("Rater severity is confounded with ", paste(split, collapse = ", "),
      " across groups. Arrange overlap on the same levels across groups."))
  if (rank$fixed_persons > 0L)
    return("Check which groups have fixed abilities on the same scale.")
  "To compare rater groups, arrange shared scripts or review common ability anchors."
}
